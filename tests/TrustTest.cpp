#include <algorithm>
#include <cmath>
#include <cstdlib>
#include <fstream>
#include <functional>
#include <iostream>
#include <map>
#include <set>
#include <sstream>
#include <string>
#include <tuple>
#include <vector>
using namespace std;

namespace {
typedef map<string, double> Row;
const string SHORT_END = "900";      // rule tests simulate 800-900 to stay quick
const int SEEDS = 10;                // seeds for the hypothesis test (full 800-1350 runs)
const double N = 800, TOL = 1.0;                                            // kg
map<string, double> P;                                                      // parameters from model.props
map<string, map<string, int>> broken;                                       // group -> rule -> rows that broke it

void rule(const string& group, const string& name, bool ok) { broken[group][name] += !ok; }
bool near(double a, double b, double tol = TOL) { return fabs(a - b) <= tol; }
string readFile(const string& f) { ifstream in(f); stringstream s; s << in.rdbuf(); return s.str(); }

// Calls f(row) for every row of a CSV file
void eachRow(const string& file, function<void(Row&)> f) {
    ifstream in(file); string line, cell; vector<string> head;
    getline(in, line); stringstream hs(line);
    while (getline(hs, cell, ',')) head.push_back(cell);
    while (getline(in, line)) {
        Row r; stringstream ls(line);
        for (auto& h : head) if (getline(ls, cell, ',')) r[h] = atof(cell.c_str());
        f(r);
    }
}

// Runs the full model with the trust switch on/off and some extra settings; returns the output folder
string runModel(bool trustOn, int seed, map<string, string> set = {}) {
    char folder[] = "/tmp/anasazi-trust.XXXXXX";
    if (mkdtemp(folder) == nullptr) return "";
    string dir = folder, line;
    set["feature.trust.network"] = trustOn ? "true" : "false";
    set["feature.reactive.environment"] = set["feature.soil.fertility"] = set["viewer.output"] = "false";
    set["random.seed"] = to_string(seed);
    if (!set.count("end.year")) set["end.year"] = SHORT_END;
    set["output.dir"] = dir;
    ifstream in("props/model.props"); ofstream out(dir + "/model.props");
    while (getline(in, line)) {
        string key; istringstream(line.substr(0, line.find('='))) >> key;
        if (!set.count(key)) out << line << '\n';
        if (!key.empty() && key[0] != '#' && line.find('=') != string::npos)
            P[key] = atof(line.substr(line.find('=') + 1).c_str());
    }
    for (auto& s : set) out << s.first << " = " << s.second << '\n';
    out.close();
    string command = "timeout 900s ./bin/main.exe props/config.props " + dir + "/model.props > " + dir + "/screen.txt";
    return system(command.c_str()) == 0 ? dir : "";
}

// LOW-LEVEL CHECKS: one trust-on run, every rule in the design checked row by row
void checkLogs() {
    static bool done = false;
    if (done) return;
    done = true;
    string dir = runModel(true, 1);
    map<pair<int, int>, Row> house;                                         // (year, household) -> row
    map<int, double> change;                                                // total maize change per year
    eachRow(dir + "/trust_households.csv", [&](Row& r) {
        double m = r["stock_before"] + r["expected_yield"] - N;            // m_h = S_h + y_h - N
        rule("A", "m_h, D_h and Sigma_h correct", near(r["margin"], m) && near(r["shortfall"], max(0.0, -m)) && near(r["surplus"], max(0.0, m)));
        rule("A", "c_j = theta_j * Sigma_j", r["theta"] >= 0 && r["theta"] <= 1 && near(r["capacity"], r["theta"] * r["surplus"]));
        rule("A", "no stock above 1600 kg", r["stock_after"] <= 1600 + TOL);
        change[r["year"]] += r["stock_after"] - r["stock_before"];
        house[{(int)r["year"], (int)r["household"]}] = r;
    });
    rule("A", "trust_households.csv written (feature implemented?)", !house.empty());
    for (auto& y : change) rule("A", "total maize conserved each year", near(y.second, 0, 10 * TOL));

    set<tuple<int, int, int>> links;                                        // (year, truster, trustee)
    eachRow(dir + "/trust_links.csv", [&](Row& r) {
        double T = r["trust_before"], Tn = r["trust_after"], B = r["debt_old"], rep = B > 0 ? r["repaid"] / B : 0;
        links.insert({(int)r["year"], (int)r["truster"], (int)r["trustee"]});
        rule("C", "trust between 0 and 1", T >= 0 && T <= 1 && Tn >= 0 && Tn <= 1);
        rule("C", "new links start at T_kin / T_0, neighbours within R_n", r["truster"] != r["trustee"] &&
             (!r["is_new"] || near(T, r["is_kin"] ? P["trust.Tkin"] : P["trust.T0"], 1e-6)) && (r["is_kin"] || r["distance"] <= P["trust.Rn"]));
        double expect = T + P["trust.kappa"] * (P["trust.T0"] - T);        // nothing owed: drift only (assumption)
        if (B > 0) expect += P["trust.eta"] * (1 - T) * rep - P["trust.delta"] * T * (1 - rep);
        rule("C", "trust update equation (A8)", rep <= 1 + 1e-6 && near(Tn, min(1.0, max(0.0, expect)), 1e-4));
    });
    rule("C", "trust_links.csv written (feature implemented?)", !links.empty());

    map<pair<int, int>, double> given, got;
    int transfers = 0;
    eachRow(dir + "/trust_transfers.csv", [&](Row& r) {
        int y = r["year"], j = r["lender"], h = r["borrower"]; double g = r["amount"];
        rule("B", "g_jh = min(D_h_rem, T_jh * c_j_rem)", near(g, min(r["shortfall_rem"], r["trust"] * r["capacity_rem"])));
        rule("B", "surplus lends to shortage along a trust link", g > 0 && links.count({y, j, h}) && house[{y, j}]["surplus"] > 0 && house[{y, h}]["shortfall"] > 0);
        rule("B", "debt rises by mu * g_jh", near(r["debt_after"] - r["debt_before"], P["trust.mu"] * g));
        given[{y, j}] += g; got[{y, h}] += g; transfers++;
    });
    rule("B", "some maize was lent", transfers > 0);
    for (auto& x : given) rule("B", "lender gives no more than c_j or its stock", x.second <= house[x.first]["capacity"] + TOL && x.second <= house[x.first]["stock_before"] + TOL);
    for (auto& x : got)   rule("B", "borrower gets no more than D_h", x.second <= house[x.first]["shortfall"] + TOL);
}

// True if every rule in a group passed; prints the ones that did not
bool groupPassed(const string& group) {
    checkLogs();
    bool ok = true;
    for (auto& r : broken[group]) if (r.second) { cout << "  " << r.first << ": " << r.second << " rows wrong\n"; ok = false; }
    return ok;
}
}

bool testTrustShortages() { return groupPassed("A"); }
bool testTrustTransfers() { return groupPassed("B"); }
bool testTrustUpdates()   { return groupPassed("C"); }

bool testTrustThetaZero() {   // nobody generous -> nothing lent -> same as switched off
    string dir = runModel(true, 1, {{"trust.theta", "0"}});
    int lent = 0; eachRow(dir + "/trust_transfers.csv", [&](Row&) { lent++; });
    return !dir.empty() && lent == 0 && readFile(dir + "/NumberOfHousehold.csv") == readFile(runModel(false, 1) + "/NumberOfHousehold.csv");
}

bool testTrustRepeatable() {  // same seed twice -> identical results
    string a = runModel(true, 1), b = runModel(true, 1);
    return !a.empty() && readFile(a + "/NumberOfHousehold.csv") == readFile(b + "/NumberOfHousehold.csv") &&
           readFile(a + "/trust_transfers.csv") == readFile(b + "/trust_transfers.csv");
}

// HIGH-LEVEL TEST. Hypothesis: with the network on, a smaller share of households is lost each year.
// Slow (2 full runs per seed), so it only runs when asked:  TRUST_HYPOTHESIS=1 make test
bool testTrustHypothesis() {
    if (!getenv("TRUST_HYPOTHESIS")) { cout << "  skipped - run with TRUST_HYPOTHESIS=1 to include it\n"; return true; }
    int better = 0, worse = 0;
    for (int s = 1; s <= SEEDS; s++) {
        double loss[2] = {0, 0};                                            // average % lost per year: [off, on]
        for (int on = 0; on < 2; on++) {
            vector<double> n; eachRow(runModel(on, s, {{"end.year", "1350"}}) + "/NumberOfHousehold.csv", [&](Row& r) { n.push_back(r["Number-of-Households"]); });
            for (size_t t = 1; t < n.size(); t++) if (n[t - 1] > 0) loss[on] += 100 * max(0.0, n[t - 1] - n[t]) / n[t - 1] / (n.size() - 1);
        }
        cout << "  seed " << s << ": % households lost per year off = " << loss[0] << ", on = " << loss[1] << '\n';
        better += loss[1] < loss[0]; worse += loss[1] > loss[0];
    }
    int n = better + worse; double p = 0;                                   // two-sided exact sign test
    for (int i = 0; i <= min(better, worse); i++) p += exp(lgamma(n + 1) - lgamma(i + 1) - lgamma(n - i + 1) - n * log(2.0));
    p = min(1.0, 2 * p);
    cout << "  network on better in " << better << " of " << SEEDS << " seeds, sign test p = " << p << '\n';
    return better > worse && p < 0.05;
}
