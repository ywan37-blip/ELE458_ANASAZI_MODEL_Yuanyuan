#include "TrustNetwork.h"
#include <algorithm>
#include <cmath>
#include <limits>

namespace
{
	// Sorting helper: order households by id so every run processes them in the same order.
	// (Using a fixed order instead of random shuffling means this module uses no random
	// numbers, so switching it on or off does not disturb the rest of the model's random stream.)
	bool memberById(const TrustNetwork::Member& a, const TrustNetwork::Member& b)
	{
		return a.household->getId().id() < b.household->getId().id();
	}
}

TrustNetwork::TrustNetwork(const TrustParams& params, const std::string& outputDir) : p_(params)
{
	// One output file with one row per year; used to test hypotheses H1 and H2.
	out_.open((outputDir + "/trust.csv").c_str());
	out_ << "year,households,ties,mean_trust,loans,maize_lent,maize_due,maize_repaid,share_repaid,total_debt" << std::endl;
}

TrustNetwork::~TrustNetwork()
{
	out_.close();
}

// Remember that childId split off from parentId. Parent-child and sibling pairs count as kin.
void TrustNetwork::setParent(int childId, int parentId)
{
	parent_[childId] = parentId;
}

// A household has died or been removed: erase every trust value and debt that involves it,
// so nothing refers to an id that no longer exists. Debts owed to or by it are lost.
void TrustNetwork::forget(int id)
{
	parent_.erase(id);
	for (std::map<Pair,double>::iterator it = trust_.begin(); it != trust_.end(); )
	{
		if (it->first.first == id || it->first.second == id) trust_.erase(it++); else ++it;
	}
	for (std::map<Pair,double>::iterator it = debt_.begin(); it != debt_.end(); )
	{
		if (it->first.first == id || it->first.second == id) debt_.erase(it++); else ++it;
	}
}

// Two households are kin if one split from the other (parent-child),
// or if both split from the same parent (siblings).
// A household with no recorded parent (the starting households) has parent -1.
bool TrustNetwork::isKin(int a, int b) const
{
	std::map<int,int>::const_iterator ia = parent_.find(a);
	std::map<int,int>::const_iterator ib = parent_.find(b);
	int pa = (ia == parent_.end()) ? -1 : ia->second;
	int pb = (ib == parent_.end()) ? -1 : ib->second;
	return (pa == b) || (pb == a) || (pa != -1 && pa == pb);
}

// The value trust drifts back to: T_kin for kin, T_0 for other neighbours.
double TrustNetwork::baseline(int lender, int borrower) const
{
	return isKin(lender, borrower) ? p_.tKin : p_.t0;
}

// Create the trust value for a new tie at its baseline. Existing values are left alone.
void TrustNetwork::ensureTrust(int lender, int borrower)
{
	Pair k(lender, borrower);
	if (trust_.find(k) == trust_.end()) trust_[k] = baseline(lender, borrower);
}

// Expected maize margin m_h = S_h + y_h - N:
// stock now + expected harvest from its field - what it must eat.
// Positive = surplus, negative = shortfall.
int TrustNetwork::margin(Household* h) const
{
	Location* f = h->getAssignedField();
	int y = (f != NULL) ? f->getExpectedYield() : 0;
	return h->getMaizeStorage() + y - p_.need;
}

double TrustNetwork::trust(int lender, int borrower) const
{
	std::map<Pair,double>::const_iterator it = trust_.find(Pair(lender, borrower));
	return it == trust_.end() ? -1.0 : it->second;
}

double TrustNetwork::debt(int borrower, int lender) const
{
	std::map<Pair,double>::const_iterator it = debt_.find(Pair(borrower, lender));
	return it == debt_.end() ? 0.0 : it->second;
}

// One yearly round: ties -> repayment -> lending -> trust update -> output.
void TrustNetwork::step(int year, std::vector<Member>& members)
{
	// Process households in id order so results are repeatable.
	std::sort(members.begin(), members.end(), memberById);

	// Quick lookup from household id to its Member entry.
	std::map<int, Member*> byId;
	for (size_t i = 0; i < members.size(); i++) byId[members[i].household->getId().id()] = &members[i];

	/* ---- 1. Social ties: kin, plus anyone living within R_n cells ---- */
	std::map<int, std::vector<int> > ties;   // household id -> ids of its ties N_h
	std::set<Pair> tieSet;                   // every tie in both directions, for fast lookup
	for (size_t a = 0; a < members.size(); a++)
	{
		for (size_t b = a + 1; b < members.size(); b++)
		{
			int ia = members[a].household->getId().id();
			int ib = members[b].household->getId().id();
			long dx = members[a].x - members[b].x;
			long dy = members[a].y - members[b].y;
			// compare squared distances to avoid a square root
			bool near = (dx * dx + dy * dy) <= (long)p_.radius * p_.radius;
			// kin stay connected however far apart they live; ties are recalculated every
			// year, so households that move automatically get new neighbours
			if (near || isKin(ia, ib))
			{
				ties[ia].push_back(ib);
				ties[ib].push_back(ia);
				tieSet.insert(Pair(ia, ib));
				tieSet.insert(Pair(ib, ia));
				ensureTrust(ia, ib);   // trust is directional: one value each way
				ensureTrust(ib, ia);
			}
		}
	}

	// Counters for this year's output row.
	int loans = 0;        // number of loans made
	long lent = 0;        // kg lent
	long repaid = 0;      // kg repaid
	double due = 0;       // kg that could have been repaid this year

	/* ---- 2. Repayment: households with a surplus pay back what they owe ---- */
	std::map<Pair, double> dueMap;   // (borrower h, lender j) -> amount j could accept back this year
	std::map<Pair, int> paidMap;     // (borrower h, lender j) -> amount h actually paid
	for (size_t i = 0; i < members.size(); i++)
	{
		int hid = members[i].household->getId().id();
		Household* h = members[i].household;

		// Collect everything h owes. debt_ is sorted by (borrower, lender), so all of h's
		// debts sit next to each other starting at lower_bound.
		std::vector<std::pair<int,double> > creditors;
		double total = 0;
		for (std::map<Pair,double>::iterator it = debt_.lower_bound(Pair(hid, std::numeric_limits<int>::min()));
		     it != debt_.end() && it->first.first == hid; ++it)
		{
			if (byId.count(it->first.second) && it->second > 0)
			{
				creditors.push_back(std::make_pair(it->first.second, it->second));
				total += it->second;
			}
		}
		if (creditors.empty()) continue;

		// h can only repay out of its surplus (never below its own food need).
		int avail = std::max(0, margin(h));
		for (size_t c = 0; c < creditors.size(); c++)
		{
			int jid = creditors[c].first;
			double B = creditors[c].second;
			Household* lender = byId[jid]->household;

			// A creditor already near the storage cap cannot take everything back.
			// That is not the debtor's fault, so it is not counted as a default.
			int room = std::max(0, p_.maxStorage - margin(lender));
			double accept = std::min(B, (double)room);
			Pair k(hid, jid);
			if (accept >= 1.0)
			{
				dueMap[k] = accept;
				due += accept;
			}

			// If h can cover everything it owes, pay in full; otherwise split the available
			// maize between creditors in proportion to what each is owed.
			double share = (avail >= total) ? B : B * (double)avail / total;
			int pay = (int)std::floor(share);
			pay = std::min(pay, (int)std::floor(accept));
			pay = std::max(pay, 0);
			if (pay > 0)
			{
				h->addMaize(-pay);        // debtor loses maize
				lender->addMaize(pay);    // creditor gets it back
				debt_[k] -= pay;
				paidMap[k] = pay;
				repaid += pay;
			}
			// Clear the debt once less than 1 kg is left (maize is counted in whole kg).
			if (debt_[k] < 1.0) debt_.erase(k);
		}
	}

	/* ---- 3. Lending: households with a shortfall borrow from trusted ties ---- */

	// Each household's lending capacity c_j = theta * surplus (whole kg).
	// The surplus is the maize left after the lender's own food need is protected.
	std::map<int, int> capRem;   // capacity remaining this round, reduced as it lends
	for (size_t i = 0; i < members.size(); i++)
	{
		int m = margin(members[i].household);
		int sigma = std::max(0, m);
		capRem[members[i].household->getId().id()] = (int)std::floor(p_.theta * sigma);
	}

	for (size_t i = 0; i < members.size(); i++)
	{
		Household* h = members[i].household;
		int hid = h->getId().id();
		int m = margin(h);
		if (m >= 0) continue;   // no shortfall, no need to borrow

		// Ask for 1 kg more than the shortfall: the original model's checkMaize needs
		// stock + yield > N (strictly), and exactly N would still trigger a move.
		int request = -m + 1;

		// Candidate lenders: ties that have capacity left and trust h at least 'threshold'.
		// Stored as (-trust, id) so a plain sort puts the most trusting lender first.
		std::vector<std::pair<double,int> > candidates;
		const std::vector<int>& nb = ties[hid];
		for (size_t c = 0; c < nb.size(); c++)
		{
			int jid = nb[c];
			double t = trust_[Pair(jid, hid)];   // T_jh: j's trust in h
			if (capRem[jid] > 0 && t >= p_.threshold) candidates.push_back(std::make_pair(-t, jid));
		}
		std::sort(candidates.begin(), candidates.end());

		// Work down the list until the request is met or lenders run out.
		for (size_t c = 0; c < candidates.size() && request > 0; c++)
		{
			int jid = candidates[c].second;
			int g = std::min(request, capRem[jid]);                 // g_jh: amount transferred
			int room = std::max(0, p_.maxStorage - margin(h));      // borrower cannot exceed the cap
			g = std::min(g, room);
			if (g <= 0) break;

			byId[jid]->household->addMaize(-g);   // lender hands over maize
			h->addMaize(g);                       // borrower receives it
			debt_[Pair(hid, jid)] += p_.mu * g;   // B_hj grows by mu per kg lent
			capRem[jid] -= g;
			request -= g;
			loans++;
			lent += g;
		}
	}

	/* ---- 4. Trust update (equation on slide A8) ----
	   T' = clip[ T + kappa*(baseline - T) + eta*(1-T)*r - delta*T*(1-r) ]
	   kappa term: trust slowly returns to its baseline.
	   eta term:   repaying (r near 1) raises trust.
	   delta term: not repaying (r near 0) lowers trust.
	   r_hj = repaid / due. The reward and penalty only apply to pairs that owed something
	   at the start of the year. */
	double trustSum = 0;
	int trustCount = 0;
	for (std::map<Pair,double>::iterator it = trust_.begin(); it != trust_.end(); ++it)
	{
		int j = it->first.first, h = it->first.second;   // j = lender, h = borrower
		std::map<Pair,double>::iterator d = dueMap.find(Pair(h, j));
		// Only update pairs that are currently ties or had a debt this year.
		if (tieSet.count(it->first) == 0 && d == dueMap.end()) continue;
		if (!byId.count(j) || !byId.count(h)) continue;

		double T = it->second;
		double Tn = T + p_.kappa * (baseline(j, h) - T);
		if (d != dueMap.end())
		{
			double r = std::min(1.0, (double)paidMap[Pair(h, j)] / d->second);
			Tn += p_.eta * (1.0 - T) * r - p_.delta * T * (1.0 - r);
		}
		it->second = std::max(0.0, std::min(1.0, Tn));   // clip to [0, 1]
		if (tieSet.count(it->first)) { trustSum += it->second; trustCount++; }
	}

	/* ---- 5. Output one row for this year ---- */
	double totalDebt = 0;
	for (std::map<Pair,double>::const_iterator it = debt_.begin(); it != debt_.end(); ++it) totalDebt += it->second;

	// ties/2 because each tie is stored once in each direction.
	// share_repaid is 1 when nothing was due, so the column has no gaps.
	out_ << year << "," << members.size() << "," << tieSet.size() / 2 << ","
	     << (trustCount ? trustSum / trustCount : 0.0) << ","
	     << loans << "," << lent << "," << due << "," << repaid << ","
	     << (due > 0 ? repaid / due : 1.0) << "," << totalDebt << std::endl;
}
