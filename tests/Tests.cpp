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
        TestCase{"Model runs", testModelRuns},
        TestCase{"Soil fixed window initialization", testSoilFixedWindow},
        TestCase{"Soil yield linear scaling", testSoilYieldScaling},
        TestCase{"Soil degradation and min floor", testSoilDegradationAndFloor},
        TestCase{"Soil fallow recovery and max cap", testSoilFallowRecovery},
        TestCase{"MSE calculation", testMSE},

        TestCase{"VEG-01 Initialisation", testVegetationInitialisation},
        TestCase{"VEG-02 Non-valley", testNonValleyVegetation},
        TestCase{"VEG-03 Logistic growth", testVegetationGrowth},
        TestCase{"VEG-04 Carrying capacity", testVegetationCarryingCapacity},
        TestCase{"VEG-05 Zero growth", testVegetationZeroGrowth},
        TestCase{"VEG-06 Wetness", testVegetationWetness},
        TestCase{"VEG-07 Grazing", testVegetationGrazing},
        TestCase{"VEG-08 Soil enabled", testVegetationSoilEnabled},
        TestCase{"VEG-09 Soil disabled", testVegetationSoilDisabled},
        TestCase{"VEG-10 Lower bound", testVegetationLowerBound},
        TestCase{"VEG-11 Upper bound", testVegetationUpperBound},

        TestCase{"HV-01 Biomass recovery", testVegetationRecovery},
        TestCase{"HV-02 Growth sensitivity", testVegetationGrowthSensitivity},
        TestCase{"HV-03 Ecological spin-up", testVegetationSpinup},
        TestCase{"HV-04 Biomass stability", testVegetationStability},
        TestCase{"HV-05 Feature switch", testReactiveEnvironmentSwitch},

        TestCase{"Trust: yearly values are possible", testTrustValues},
        TestCase{"Trust: maize lent and debt grows by mu", testTrustDebt},
        TestCase{"Trust: trust stays between T_0 and T_kin", testTrustUpdates},
        TestCase{"Trust: theta = 0 lends nothing", testTrustThetaZero},
        TestCase{"Trust: same seed gives same result", testTrustRepeatable},
        TestCase{"Trust: hypothesis (fewer households lost)", testTrustHypothesis}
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
