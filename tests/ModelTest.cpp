
#include <cstdlib>
#include <fstream>
#include <iostream>
#include <sstream>
#include <string>
#include <map>

bool testModelRuns() {
    // Create a separate directory for test outputs
    char folder[] = "/tmp/anasazi-test.XXXXXX";
    if (mkdtemp(folder) == nullptr) return false;
    std::string dir = folder;

    std::ifstream input("props/model.props");
    std::ofstream props(dir + "/model.props");
    if (!input || !props) return false;

    // Settings for a short simulation
    std::map<std::string, std::string> settings = {
        {"start.year", "800"},
        {"end.year", "805"},
        {"random.seed", "1"},
        {"viewer.output", "false"},
        {"proc.per.x", "1"},
        {"proc.per.y", "1"},
        {"output.dir", dir},
        {"result.file", "NumberOfHousehold.csv"}
    };

    std::string line;
    while (std::getline(input, line)) {
        std::istringstream keyStream(
            line.substr(0, line.find('='))
        );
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
        props << setting.first << " = "
              << setting.second << '\n';
    }

    props.close();
    if (!props) return false;

    // Run the model
    std::cout << "Model output: " << dir << '\n';

    std::string command =
        "timeout 90s ./bin/main.exe props/config.props "
        + dir + "/model.props";

    if (std::system(command.c_str()) != 0) {
        return false;
    }

    // Check the population output
    std::ifstream results(dir + "/NumberOfHousehold.csv");

    if (!std::getline(results, line) ||
        line != "Year,Number-of-Households") {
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
