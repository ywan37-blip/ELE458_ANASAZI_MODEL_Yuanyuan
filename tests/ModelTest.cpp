#include "Tests.h"
#include "Location.h"
#include <algorithm>
#include <set>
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
        {"feature.trust.network", "false"},
        {"feature.reactive.environment", "false"},
        {"feature.soil.fertility", "false"},
        {"test.fixed.soil.on", "true"},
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

    std::set<std::pair<int, int>> window;
    int outWindowDifferent = 0;

    while (std::getline(cells, line)) {
        auto cols = splitCsv(line);
        if (cols.size() < 5) return false;
        int x = std::stoi(cols[0]);
        int y = std::stoi(cols[1]);
        double soil = std::stod(cols[4]);

        if (!std::isfinite(soil)) return false;
        bool inWin = (x >= 8 && x < 13 && y >= 94 && y < 99);
        if (inWin) {
            if (std::fabs(soil - 2.5) > 1e-6) return false;
            if (!window.emplace(x, y).second) return false;
        } else if (std::fabs(soil - 2.5) > 1e-6) {
            ++outWindowDifferent;
        }
    }

    return !cells.bad() && window.size() == 25 && outWindowDifferent > 0;
}

// Test 2: Verify expected yield scales linearly with soilQuality under fixed harvest
bool testSoilYieldScaling() {
    std::string dirLow, dirHigh;
    std::map<std::string, std::string> base = {
        {"start.year", "800"},
        {"end.year", "800"},
        {"random.seed", "1"},
        {"viewer.output", "true"},
        {"feature.trust.network", "false"},
        {"feature.reactive.environment", "false"},
        {"feature.soil.fertility", "false"},
        {"test.fixed.soil.on", "true"},
        {"test.mode", "1"},
        {"test.window.x", "8"},
        {"test.window.y", "94"},
        {"test.window.width", "5"},
        {"test.window.height", "5"},
        {"test.fixed.harvest.on", "true"},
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
            if (cols[0] == "800" && x == targetX && y == targetY) {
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

    std::cout << "Yield at soil 1.5 and 2.5: " << yieldLow << ", " << yieldHigh << '\n';
    return std::abs(yieldLow - 1500) <= 2 && std::abs(yieldHigh - 2500) <= 2;
}

// SOIL-03 to SOIL-05 exercise the actual Location update without random
// household decisions. The constructor takes an offset from 1.0.
static bool checkQuality(Location& cell, double expected) {
    const double actual = cell.getSoilQuality();
    std::cout << "Expected soil: " << expected << ", actual: " << actual << '\n';
    return std::isfinite(actual) && std::abs(actual - expected) < 1e-8;
}

bool testSoilDegradation() {
    Location cell(repast::AgentId(0, 0, 0), 0.0);
    cell.setState(2);
    for (double expected : {0.80, 0.60}) {
        cell.updateSoilQuality(0.20, 0.05, 0.50);
        if (!checkQuality(cell, expected)) return false;
    }
    return true;
}

bool testSoilMinimum() {
    Location cell(repast::AgentId(0, 0, 0), 0.0);
    cell.setState(2);
    // A non-default floor catches an implementation hard-coded to 0.50.
    for (double expected : {0.80, 0.65, 0.65}) {
        cell.updateSoilQuality(0.20, 0.05, 0.65);
        if (!checkQuality(cell, expected)) return false;
    }
    return true;
}

bool testSoilFallowRecovery() {
    Location cell(repast::AgentId(0, 0, 0), 0.10);
    cell.setState(2);
    cell.updateSoilQuality(0.35, 0.10, 0.50);
    if (!checkQuality(cell, 0.75)) return false;

    cell.setState(0);
    for (double expected : {0.85, 0.95, 1.05, 1.10, 1.10}) {
        cell.updateSoilQuality(0.35, 0.10, 0.50);
        if (!checkQuality(cell, expected)) return false;
    }
    return true;
}

// SOIL-06: check that the switch and rates reach the model's yearly update.
static bool checkSoilRun(bool enabled) {
    const int lastYear = 815;
    std::string dir;
    if (!runCustomSimulation({
        {"start.year", "800"}, {"end.year", std::to_string(lastYear)},
        {"random.seed", "1"}, {"test.mode", "0"}, {"viewer.output", "true"},
        {"feature.trust.network", "false"}, {"feature.reactive.environment", "false"},
        {"feature.soil.fertility", enabled ? "true" : "false"},
        {"soil.degradation", "0.35"}, {"soil.recovery", "0.10"},
        {"soil.min.quality", "0.50"}
    }, dir)) return false;

    std::cout << "Soil " << (enabled ? "ON" : "OFF") << ": " << dir << '\n';
    struct Record {
        double initial, previous;
        int nextYear;
    };
    std::map<std::pair<int, int>, Record> fields;
    std::ifstream cells(dir + "/cells.csv");
    std::string line;
    if (!std::getline(cells, line) || line != "x,y,zone,maize_zone,soil_quality")
        return false;
    while (std::getline(cells, line)) {
        auto c = splitCsv(line);
        if (c.size() != 5) return false;
        // Water-only cells may be omitted in dry years. Arable cells are
        // always exported, so all 16 consecutive observations must exist.
        if (std::stoi(c[3]) < 2) continue;
        const auto key = std::make_pair(std::stoi(c[0]), std::stoi(c[1]));
        const double q = std::stod(c[4]);
        if (!std::isfinite(q) || !fields.emplace(key, Record{q, q, 800}).second)
            return false;
    }
    if (cells.bad() || fields.empty()) return false;

    std::ifstream years(dir + "/cell_years.csv");
    if (!std::getline(years, line) || line != "year,x,y,yield,water,state,soil_quality")
        return false;
    int farmed = 0, decreases = 0, increases = 0;
    // Both input and output values are rounded to six significant digits.
    const double tol = 1.1e-5;
    while (std::getline(years, line)) {
        auto c = splitCsv(line);
        if (c.size() != 7) return false;
        const int year = std::stoi(c[0]), x = std::stoi(c[1]), y = std::stoi(c[2]);
        auto it = fields.find({x, y});
        if (it == fields.end()) continue;
        Record& field = it->second;
        const int state = std::stoi(c[5]);
        const double actual = std::stod(c[6]);
        if (year != field.nextYear || state < 0 || state > 2) return false;

        // doPerTick updates soil before exporting this year's state.
        double expected = enabled ? field.previous : field.initial;
        if (state == 2) {
            ++farmed;
            if (enabled) expected = std::max(0.50, field.previous - 0.35);
        } else if (enabled && state == 0 && field.previous < field.initial) {
            expected = std::min(field.initial, field.previous + 0.10);
        }
        if (!std::isfinite(actual) || std::abs(actual - expected) > tol) {
            std::cerr << "Year " << year << " cell (" << x << "," << y
                      << ") expected " << expected << ", got " << actual << '\n';
            return false;
        }
        if (actual < field.previous - tol) ++decreases;
        if (actual > field.previous + tol) ++increases;
        field.previous = actual;
        ++field.nextYear;
    }
    for (const auto& entry : fields)
        if (entry.second.nextYear != lastYear + 1) return false;

    std::cout << fields.size() << " arable cells, " << decreases
              << " decreases, " << increases << " increases\n";
    if (years.bad() || farmed == 0) return false;
    return enabled ? (decreases > 0 && increases > 0) : (decreases == 0 && increases == 0);
}

bool testSoilSwitch() {
    return checkSoilRun(false) && checkSoilRun(true);
}
