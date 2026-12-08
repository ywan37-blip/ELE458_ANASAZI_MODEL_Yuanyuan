#ifndef TRUSTNETWORK
#define TRUSTNETWORK

#include <map>
#include <set>
#include <vector>
#include <string>
#include <fstream>
#include <utility>
#include "Household.h"

// All tunable values of the trust-based resource network.
// They are read from the props file in the AnasaziModel constructor.
// Symbols match the notation slides (A8-A10).
struct TrustParams
{
	double tKin;       // T_kin: starting trust between kin
	double t0;         // T_0: starting trust between non-kin neighbours
	double threshold;  // a lender refuses anyone it trusts less than this (lets repeated defaults stop sharing)
	double theta;      // theta_j: share of its surplus a household offers for lending (same for everyone)
	double mu;         // mu: debt added per kg lent (1.0 = repay exactly what was borrowed)
	double eta;        // eta: how much trust rises when a debt is repaid
	double delta;      // delta: how much trust falls when a debt is not repaid
	double kappa;      // kappa: how fast trust drifts back to its baseline each year
	int radius;        // R_n: households within this many cells count as neighbours
	int need;          // N: maize one household needs per year (800 kg)
	int maxStorage;    // storage cap (1600 kg)
};

// Holds who trusts whom, who owes whom, and who is related to whom,
// and runs one round of lending / repayment / trust updating per year.
//
// Households are identified by their integer id (getId().id()), so the network
// never stores Household pointers between years and cannot end up with a dangling one.
class TrustNetwork
{
public:
	// A household together with where it lives, handed in by the model each year.
	struct Member
	{
		Household* household;
		int x;   // residence x
		int y;   // residence y
	};

	TrustNetwork(const TrustParams& params, const std::string& outputDir);
	~TrustNetwork();

	// Called when a household splits: records that childId came from parentId (kinship).
	void setParent(int childId, int parentId);

	// Called when a household is removed: deletes its trust values, debts and kin record.
	void forget(int id);

	// One yearly exchange round. 'members' = every living household with a field.
	void step(int year, std::vector<Member>& members);

	// Read access, mainly for testing and output.
	double trust(int lender, int borrower) const;  // T_jh (returns -1 if no such tie)
	double debt(int borrower, int lender) const;   // B_hj (0 if nothing owed)

private:
	typedef std::pair<int,int> Pair;

	TrustParams p_;
	std::map<Pair, double> trust_;   // key (lender j, borrower h)  -> T_jh, trust j has in h
	std::map<Pair, double> debt_;    // key (borrower h, lender j)  -> B_hj, kg h owes j
	std::map<int, int> parent_;      // household id -> id of the household it split from
	std::ofstream out_;              // outputs/trust.csv

	bool isKin(int a, int b) const;
	double baseline(int lender, int borrower) const;
	void ensureTrust(int lender, int borrower);
	int margin(Household* h) const;
};

#endif
