#include "Tests.h"
#include <iostream>
#include <fstream>
#include <string>
#include <ctime>
#include <exception>

struct TestCase {
    std::string name;
    bool (*test)();
};

std::string getCurrentDate() {
    std::time_t now = std::time(nullptr);
    char date[20];

    std::strftime(date, sizeof(date),
                  "%Y-%m-%d", std::localtime(&now));

    return std::string(date);
}

int runTests() {
    // Add new tests here
    TestCase tests[] = {
    {"Model runs", testModelRuns},
    {"MSE calculation", testMSE},

    {"VEG-01 Initialisation", testVegetationInitialisation},
    {"VEG-02 Non-valley", testNonValleyVegetation},
    {"VEG-03 Logistic growth", testVegetationGrowth},
    {"VEG-04 Carrying capacity", testVegetationCarryingCapacity},
    {"VEG-05 Zero growth", testVegetationZeroGrowth},
    {"VEG-06 Wetness", testVegetationWetness},
    {"VEG-07 Grazing", testVegetationGrazing},
    {"VEG-08 Soil enabled", testVegetationSoilEnabled},
    {"VEG-09 Soil disabled", testVegetationSoilDisabled},
    {"VEG-10 Lower bound", testVegetationLowerBound},
    {"VEG-11 Upper bound", testVegetationUpperBound},

    {"HV-01 Biomass recovery", testVegetationRecovery},
    {"HV-01 Biomass recovery", testVegetationRecovery},
    {"HV-02 Growth sensitivity", testVegetationGrowthSensitivity},
    {"HV-03 Ecological spin-up", testVegetationSpinup},
    {"HV-04 Biomass stability", testVegetationStability},
    {"HV-05 Feature switch", testReactiveEnvironmentSwitch}
    };

    int total = sizeof(tests) / sizeof(tests[0]);
    int passed = 0;

    std::ofstream csv("tests/TestResults.csv");

    if (!csv) {
        std::cerr << "Cannot open test results file\n";
        return 1;
    }

    csv << "Date,Test name,Result\n";

    std::string date = getCurrentDate();

    for (int i = 0; i < total; ++i) {
        bool result = false;

        try {
            result = tests[i].test();
        } catch (const std::exception& e) {
            std::cerr << e.what() << '\n';
        } catch (...) {
            std::cerr << "Unknown test error\n";
        }

        std::string status = result ? "PASS" : "FAIL";

        if (result) {
            ++passed;
        }

        std::cout << tests[i].name
                  << ": " << status << '\n';

        csv << date << ","
            << tests[i].name << ","
            << status << '\n';
    }

    csv.close();

    if (!csv) {
        std::cerr << "Cannot save test results\n";
        return 1;
    }

    std::cout << "\nTests passed: "
              << passed << "/" << total << '\n';

    std::cout << "Tests failed: "
              << total - passed << '\n';

    return passed == total ? 0 : 1;
}
