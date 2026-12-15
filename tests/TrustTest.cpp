#include <algorithm>
#include <cmath>
#include <cstdlib>
#include <fstream>
#include <functional>
#include <iostream>
#include <map>
#include <sstream>
#include <string>
#include <vector>
using namespace std;

namespace {
typedef map<string, double> Row;
const int SEEDS = 10;                       // seeds for the hypothesis test (full 800-1350 runs)
const double T_KIN = 0.8, T_0 = 0.4;        // starting trust used in these tests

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

// Runs the model (800-900 unless end.year is given) with the trust switch on/off; returns the output folder
string runModel(bool trustOn, int seed, map<string, string> set = {}) {
    char folder[] = "/tmp/anasazi-trust.XXXXXX";
    if (mkdtemp(folder) == nullptr) return "";
    string dir = folder, line;
    set["feature.trust.network"] = trustOn ? "true" : "false";
    set["feature.reactive.environment"] = set["feature.soil.fertility"] = set["viewer.output"] = "false";
    set["random.seed"] = to_string(seed);
    set["output.dir"] = dir;
    set["trust.kin"] = to_string(T_KIN);
    set["trust.neighbour"] = to_string(T_0);
    if (!set.count("end.year")) set["end.year"] = "900";
    ifstream in("props/model.props"); ofstream out(dir + "/model.props");
    while (getline(in, line)) {
        string key; istringstream(line.substr(0, line.find('='))) >> key;
        if (!set.count(key)) out << line << '\n';
    }
    for (auto& s : set) out << s.first << " = " << s.second << '\n';
    out.close();
    string command = "timeout 900s ./bin/main.exe props/config.props " + dir + "/model.props > " + dir + "/screen.txt";
    return system(command.c_str()) == 0 ? dir : "";
}

// Reads trust.csv; prints and returns false if the file is missing or empty
bool readTrust(const string& dir, vector<Row>& rows) {
    eachRow(dir + "/trust.csv", [&](Row& r) { rows.push_back(r); });
    if (rows.empty()) cout << "  no trust.csv in " << (dir.empty() ? "(run failed)" : dir) << '\n';
    return !rows.empty();
}
}

// Every yearly value in trust.csv is possible: trust and share repaid in [0,1], no negatives, repaid <= due
bool testTrustValues() {
    vector<Row> rows;
    if (!readTrust(runModel(true, 1), rows)) return false;
    int bad = 0;
    for (Row& r : rows)
        bad += !(r["mean_trust"] >= 0 && r["mean_trust"] <= 1 && r["share_repaid"] >= 0 && r["share_repaid"] <= 1 &&
                 r["loans"] >= 0 && r["maize_lent"] >= 0 && r["total_debt"] >= 0 && r["maize_repaid"] <= r["maize_due"] + 1);
    if (bad) cout << "  " << bad << " of " << rows.size() << " years have impossible values\n";
    return bad == 0;
}

// Maize is lent, and debt never grows by more than mu x maize lent minus maize repaid
// (it can fall further, when debts of removed households are forgotten)
bool testTrustDebt() {
    const double mu = 1.5;
    vector<Row> rows;
    if (!readTrust(runModel(true, 1, {{"trust.mu", "1.5"}}), rows)) return false;
    double lent = 0, previous = 0; int bad = 0;
    for (Row& r : rows) {
        lent += r["maize_lent"];
        bad += r["total_debt"] > previous + mu * r["maize_lent"] - r["maize_repaid"] + 1;
        previous = r["total_debt"];
    }
    if (lent == 0) cout << "  no maize was lent in any year\n";
    if (bad) cout << "  debt grew by more than mu x lent - repaid in " << bad << " years\n";
    return lent > 0 && bad == 0;
}

// With no repayment reward or penalty (eta = delta = 0), trust starts at T_kin or T_0 and only
// drifts between them, so mean trust must stay between T_0 and T_kin every year
bool testTrustUpdates() {
    vector<Row> rows;
    if (!readTrust(runModel(true, 1, {{"trust.eta", "0"}, {"trust.delta", "0"}}), rows)) return false;
    int bad = 0;
    for (Row& r : rows) bad += r["ties"] > 0 && (r["mean_trust"] < T_0 - 1e-6 || r["mean_trust"] > T_KIN + 1e-6);
    if (bad) cout << "  mean trust outside [T_0, T_kin] in " << bad << " years\n";
    return bad == 0;
}

// Nobody generous (theta = 0): no loans, and the population is identical to the switch-off run
bool testTrustThetaZero() {
    string on = runModel(true, 1, {{"trust.theta", "0"}}), off = runModel(false, 1);
    vector<Row> rows;
    if (!readTrust(on, rows)) return false;
    double loans = 0;
    for (Row& r : rows) loans += r["loans"];
    bool same = readFile(on + "/NumberOfHousehold.csv") == readFile(off + "/NumberOfHousehold.csv");
    if (loans > 0) cout << "  " << loans << " loans made with theta = 0\n";
    if (!same) cout << "  population differs from the switch-off run\n";
    return loans == 0 && same;
}

// Same seed twice gives identical results
bool testTrustRepeatable() {
    string a = runModel(true, 1), b = runModel(true, 1);
    return !a.empty() && !readFile(a + "/trust.csv").empty() &&
           readFile(a + "/trust.csv") == readFile(b + "/trust.csv") &&
           readFile(a + "/NumberOfHousehold.csv") == readFile(b + "/NumberOfHousehold.csv");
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
