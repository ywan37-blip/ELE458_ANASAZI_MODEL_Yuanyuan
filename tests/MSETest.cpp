#include "Tests.h"
#include <cstdlib>
#include <fstream>
#include <iostream>
#include <sstream>
#include <string>
#include <map>
#include <cmath>

bool testMSE()
{
    
    char folder[] = "/tmp/anasazi-mse-test.XXXXXX";

    if (mkdtemp(folder) == nullptr)
        return false;

    std::string dir = folder;

    //short simulation
    std::ifstream input("props/model.props");
    std::ofstream props(dir + "/model.props");

    if (!input || !props)
        return false;

    std::map<std::string, std::string> settings = {
        {"start.year", "800"},
        {"end.year", "805"},
        {"random.seed", "1"},
        {"viewer.output", "false"},
        {"proc.per.x", "1"},
        {"proc.per.y", "1"},
        {"output.dir", dir},
        {"result.file", "NumberOfHousehold.csv"},
        {"test.mode", "0"},
        {"feature.reactive.environment", "false"},
        {"feature.soil.fertility", "false"},
        {"feature.trust.network", "false"}
    };

    std::string line;

    while (std::getline(input, line))
    {
        std::istringstream keyStream(
            line.substr(0, line.find('='))
        );

        std::string key;
        keyStream >> key;

        if (settings.count(key))
        {
            props << key << " = "
                  << settings[key] << '\n';

            settings.erase(key);
        }
        else
        {
            props << line << '\n';
        }
    }

    if (input.bad())
        return false;

    for (const auto& setting : settings)
    {
        props << setting.first << " = "
              << setting.second << '\n';
    }

    props.close();

    if (!props)
        return false;

    // Run simulation
    std::cout << "MSE test output: " << dir << '\n';

    std::string command =
        "timeout 90s ./bin/main.exe props/config.props "
        + dir + "/model.props";

    if (std::system(command.c_str()) != 0)
        return false;

    // Read population data
    std::ifstream historical("data/target_data.csv");

    if (!historical)
        return false;

    std::map<int, int> target;

    while (std::getline(historical, line))
    {
        std::istringstream row(line);

        int year, population;
        char comma, extra;

        if (!(row >> year >> comma >> population)
            || comma != ','
            || population < 0
            || (row >> extra))
        {
            return false;
        }

        if (!target.emplace(year, population).second)
            return false;
    }

    if (historical.bad() || target.empty())
        return false;

    // Open population and error data
    std::ifstream results(
        dir + "/NumberOfHousehold.csv"
    );

    std::ifstream errors(
        dir + "/PopulationError.csv"
    );

    if (!std::getline(results, line) ||
        line != "Year,Number-of-Households")
    {
        return false;
    }

    if (!std::getline(errors, line) ||
        line != "Year,Historical,Simulated,SquaredError")
    {
        return false;
    }

    // Calculate squared errors
    double sum = 0.0;
    int samples = 0;
    int expectedYear = 800;

    while (std::getline(results, line))
    {
        std::istringstream row(line);

        int year, population;
        char comma, extra;

        if (!(row >> year >> comma >> population)
            || comma != ','
            || year != expectedYear
            || population < 0
            || (row >> extra))
        {
            return false;
        }

        if (target.count(year) == 0)
            return false;

        double squaredError = std::pow(
            static_cast<double>(population)
            - target.at(year), 2
        );

        sum += squaredError;
        ++samples;
        ++expectedYear;

        // Verify corresponding PopulationError.csv row
        std::string errorLine;

        if (!std::getline(errors, errorLine))
            return false;

        std::istringstream errorRow(errorLine);

        int errorYear, historicalPop, simulatedPop;
        double reportedError;
        char c1, c2, c3;

        if (!(errorRow >> errorYear >> c1
                       >> historicalPop >> c2
                       >> simulatedPop >> c3
                       >> reportedError)
            || (errorRow >> extra))
        {
            return false;
        }

        if (c1 != ',' || c2 != ',' || c3 != ',' ||
            errorYear != year ||
            historicalPop != target.at(year) ||
            simulatedPop != population ||
            !std::isfinite(reportedError) ||
            std::abs(reportedError - squaredError) > 1e-8)
        {
            return false;
        }
    }

    if (results.bad() || samples != 6 ||
        expectedYear != 806)
    {
        return false;
    }

    // Check additional rows
    if (std::getline(errors, line) || errors.bad())
        return false;

    double expectedMSE = sum / samples;

    // Read the MSE
    std::ifstream mseFile(dir + "/MSE.csv");

    if (!std::getline(mseFile, line) ||
        line != "Seed,StartYear,EndYear,Samples,MSE")
    {
        return false;
    }

    if (!std::getline(mseFile, line))
        return false;

    std::istringstream mseRow(line);

    int seed, startYear, endYear, reportedSamples;
    double reportedMSE;
    char c1, c2, c3, c4, extra;

    if (!(mseRow >> seed >> c1
                 >> startYear >> c2
                 >> endYear >> c3
                 >> reportedSamples >> c4
                 >> reportedMSE)
        || (mseRow >> extra))
    {
        return false;
    }

    if (std::getline(mseFile, line) || mseFile.bad())
        return false;

    // Compare  calculated and reported MSE
    std::cout << "Expected MSE: " << expectedMSE << '\n';
    std::cout << "Reported MSE: " << reportedMSE << '\n';

    return c1 == ',' &&
           c2 == ',' &&
           c3 == ',' &&
           c4 == ',' &&
           seed == 1 &&
           startYear == 800 &&
           endYear == 805 &&
           reportedSamples == samples &&
           std::isfinite(reportedMSE) &&
           std::abs(expectedMSE - reportedMSE) < 1e-8;
}