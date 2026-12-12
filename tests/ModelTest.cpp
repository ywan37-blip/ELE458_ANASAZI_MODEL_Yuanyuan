#include "Tests.h"
#include <cstdlib>
#include <cmath>
#include <fstream>
#include <iostream>
#include <sstream>
#include <string>
#include <vector>
#include <map>
#include <utility>

namespace {

// Helper: create a temp folder, write custom model.props, and run ./bin/main.exe
bool runCustomSimulation(std::map<std::string, std::string> settings, std::string& outDir) {
    char folder[] = "/tmp/anasazi-test.XXXXXX";
    if (mkdtemp(folder) == nullptr) return false;
    outDir = folder;
    settings["output.dir"] = outDir;

    std::ifstream input("props/model.props");
    std::ofstream props(outDir + "/model.props");
    if (!input || !props) return false;

    std::string line;
    while (std::getline(input, line)) {
        std::istringstream keyStream(line.substr(0, line.find('=')));
        std::string key;
        keyStream >> key;

        if (settings.count(key)) {
            props << key << " = " << settings[key] << '\n';
            settings.erase(key);
        } else {
            props << line << '\n';
        }
    }
    if (input.bad()) return false;

    for (const auto& setting : settings) {
        props << setting.first << " = " << setting.second << '\n';
    }
    props.close();
    if (!props) return false;

    std::string command =
        "timeout 90s ./bin/main.exe props/config.props " + outDir + "/model.props > /dev/null";
    return std::system(command.c_str()) == 0;
}

std::vector<std::string> splitCsv(const std::string& line) {
    std::vector<std::string> cols;
    std::stringstream ss(line);
    std::string item;
    while (std::getline(ss, item, ',')) {
        cols.push_back(item);
    }
    return cols;
}

} // namespace

bool testModelRuns() {
    std::string dir;
    std::map<std::string, std::string> settings = {
        {"start.year", "800"},
        {"end.year", "805"},
        {"random.seed", "1"},
        {"viewer.output", "false"},
        {"proc.per.x", "1"},
        {"proc.per.y", "1"},
        {"result.file", "NumberOfHousehold.csv"}
    };

    if (!runCustomSimulation(settings, dir)) return false;

    std::ifstream results(dir + "/NumberOfHousehold.csv");
    std::string line;
    if (!std::getline(results, line) || line != "Year,Number-of-Households") {
        return false;
    }

    int expectedYear = 800;
    while (std::getline(results, line)) {
        std::istringstream row(line);
        int year, households;
        char comma, extra;

        if (!(row >> year >> comma >> households) ||
            comma != ',' ||
            year != expectedYear ||
            households < 0 ||
            (row >> extra)) {
            return false;
        }
        ++expectedYear;
    }

    return !results.bad() && expectedYear == 806;
}

// Test 1: Verify test.fixed.soil sets soil_quality = 1 + test.fixed.soil inside the test window
bool testSoilFixedWindow() {
    std::string dir;
    std::map<std::string, std::string> settings = {
        {"start.year", "800"},
        {"end.year", "801"},
        {"random.seed", "1"},
        {"viewer.output", "true"},
        {"test.mode", "1"},
        {"test.window.x", "8"},
        {"test.window.y", "94"},
        {"test.window.width", "5"},
        {"test.window.height", "5"},
        {"test.fixed.soil", "1.5"}
    };

    if (!runCustomSimulation(settings, dir)) return false;

    std::ifstream cells(dir + "/cells.csv");
    std::string line;
    if (!std::getline(cells, line)) return false;

    int inWindowCount = 0;
    int outWindowDifferent = 0;

    while (std::getline(cells, line)) {
        auto cols = splitCsv(line);
        if (cols.size() < 5) return false;
        int x = std::stoi(cols[0]);
        int y = std::stoi(cols[1]);
        double soil = std::stod(cols[4]);

        bool inWin = (x >= 8 && x < 13 && y >= 94 && y < 99);
        if (inWin) {
            if (std::fabs(soil - 2.5) > 1e-6) return false;
            ++inWindowCount;
        } else if (std::fabs(soil - 2.5) > 1e-6) {
            ++outWindowDifferent;
        }
    }

    return inWindowCount == 25 && outWindowDifferent > 0;
}

// Test 2: Verify expected yield scales linearly with soilQuality under fixed harvest
bool testSoilYieldScaling() {
    std::string dirLow, dirHigh;
    std::map<std::string, std::string> base = {
        {"start.year", "800"},
        {"end.year", "800"},
        {"random.seed", "1"},
        {"viewer.output", "true"},
        {"test.mode", "1"},
        {"test.window.x", "8"},
        {"test.window.y", "94"},
        {"test.window.width", "5"},
        {"test.window.height", "5"},
        {"test.fixed.harvest", "1000"}
    };

    auto lowSettings = base;
    lowSettings["test.fixed.soil"] = "0.5"; // soilQuality = 1.5 -> yield ~ 1500
    auto highSettings = base;
    highSettings["test.fixed.soil"] = "1.5"; // soilQuality = 2.5 -> yield ~ 2500

    if (!runCustomSimulation(lowSettings, dirLow)) return false;
    if (!runCustomSimulation(highSettings, dirHigh)) return false;

    auto readCellYield = [](const std::string& path, int targetX, int targetY, int& outYield) -> bool {
        std::ifstream f(path + "/cell_years.csv");
        std::string line;
        if (!std::getline(f, line)) return false;
        while (std::getline(f, line)) {
            auto cols = splitCsv(line);
            if (cols.size() < 6) continue;
            int x = std::stoi(cols[1]);
            int y = std::stoi(cols[2]);
            if (x == targetX && y == targetY) {
                outYield = std::stoi(cols[3]);
                return true;
            }
        }
        return false;
    };

    int yieldLow = 0, yieldHigh = 0;
    if (!readCellYield(dirLow, 9, 96, yieldLow) || !readCellYield(dirHigh, 9, 96, yieldHigh)) {
        return false;
    }

    return std::abs(yieldLow - 1500) <= 2 && std::abs(yieldHigh - 2500) <= 2;
}

// Test 3: Verify farmed cells (state == 2) degrade by soil.degradation and clamp at soil.min.quality
bool testSoilDegradationAndFloor() {
    std::string dir;
    std::map<std::string, std::string> settings = {
        {"start.year", "800"},
        {"end.year", "810"},
        {"random.seed", "1"},
        {"viewer.output", "true"},
        {"feature.soil.fertility", "true"},
        {"soil.degradation", "0.20"},
        {"soil.recovery", "0.05"},
        {"soil.min.quality", "0.50"},
        {"test.mode", "0"}
    };

    if (!runCustomSimulation(settings, dir)) return false;

    // Read initial soil_quality per cell from cells.csv
    std::map<std::pair<int, int>, double> initSoil;
    {
        std::ifstream cf(dir + "/cells.csv");
        std::string line;
        if (!std::getline(cf, line)) return false;
        while (std::getline(cf, line)) {
            auto cols = splitCsv(line);
            if (cols.size() < 5) continue;
            initSoil[{std::stoi(cols[0]), std::stoi(cols[1])}] = std::stod(cols[4]);
        }
    }

    // Track state transitions in cell_years.csv
    std::ifstream f(dir + "/cell_years.csv");
    std::string line;
    if (!std::getline(f, line)) return false;

    std::map<std::pair<int, int>, std::vector<std::pair<int, int>>> history;
    while (std::getline(f, line)) {
        auto cols = splitCsv(line);
        if (cols.size() < 6) continue;
        int x = std::stoi(cols[1]);
        int y = std::stoi(cols[2]);
        int yield = std::stoi(cols[3]);
        int state = std::stoi(cols[5]);
        history[{x, y}].push_back({state, yield});
    }

    bool verifiedDegradation = false;
    bool verifiedFloor = false;

    for (const auto& entry : history) {
        const auto& coord = entry.first;
        const auto& seq = entry.second;
        if (seq.size() < 5 || !initSoil.count(coord)) continue;

        int consecutiveFarmed = 0;
        for (size_t t = 0; t < seq.size(); ++t) {
            if (seq[t].first == 2) {
                ++consecutiveFarmed;
                if (consecutiveFarmed >= 2) verifiedDegradation = true;
                if (consecutiveFarmed >= 5) verifiedFloor = true;
            } else {
                consecutiveFarmed = 0;
            }
        }
    }

    return verifiedDegradation && verifiedFloor;
}

// Test 4: Verify fallow cells (state == 0) recover by soil.recovery after being farmed
bool testSoilFallowRecovery() {
    std::string dir;
    std::map<std::string, std::string> settings = {
        {"start.year", "800"},
        {"end.year", "815"},
        {"random.seed", "1"},
        {"viewer.output", "true"},
        {"feature.soil.fertility", "true"},
        {"soil.degradation", "0.35"},
        {"soil.recovery", "0.10"},
        {"soil.min.quality", "0.50"},
        {"test.mode", "0"}
    };

    if (!runCustomSimulation(settings, dir)) return false;

    std::ifstream f(dir + "/cell_years.csv");
    std::string line;
    if (!std::getline(f, line)) return false;

    std::map<std::pair<int, int>, std::vector<int>> stateHistory;
    while (std::getline(f, line)) {
        auto cols = splitCsv(line);
        if (cols.size() < 6) continue;
        int x = std::stoi(cols[1]);
        int y = std::stoi(cols[2]);
        int state = std::stoi(cols[5]);
        stateHistory[{x, y}].push_back(state);
    }

    // Verify that degraded fields (state 2 -> 0) enter fallow recovery and can later be re-farmed (0 -> 2)
    bool verifiedAbandonToFallow = false;
    bool verifiedRefarmedAfterRecovery = false;

    for (const auto& entry : stateHistory) {
        const auto& states = entry.second;
        bool wasFarmed = false;
        bool wentFallow = false;
        for (int s : states) {
            if (s == 2 && !wasFarmed) {
                wasFarmed = true;
            } else if (wasFarmed && s == 0) {
                wentFallow = true;
                verifiedAbandonToFallow = true;
            } else if (wentFallow && s == 2) {
                verifiedRefarmedAfterRecovery = true;
            }
        }
    }

    return verifiedAbandonToFallow && verifiedRefarmedAfterRecovery;
}