#include "Tests.h"
#include <cstdlib>
#include <fstream>
#include <iostream>
#include <sstream>
#include <string>
#include <vector>
#include <cmath>
#include <cerrno>
#include <sys/stat.h>

// One row of reactive_environment.csv
struct VegetationRecord
{
    int year;
    double mean;
    double minimum;
};

static const double TOL = 1e-6;


// Run a controlled vegetation experiment
static bool runVegetationExperiment(
    double initial,
    double growth,
    int spinup,
    int endYear,
    bool reactive,
    std::string& dir)
{
    char folder[] = "/tmp/anasazi-vegetation-test.XXXXXX";

    if (mkdtemp(folder) == nullptr)
        return false;

    dir = folder;

    std::string command =
        "timeout 180s ./bin/main.exe "
        "props/config.props props/model.props "
        "start.year=800 "
        "random.seed=1 "
        "feature.soil.fertility=false "
        "feature.trust.network=false "
        "test.mode=0 "
        "viewer.output=false "
        "veg.grazing=0 ";

    command += "end.year=" + std::to_string(endYear);
    command += " veg.start=" + std::to_string(initial);
    command += " veg.growth=" + std::to_string(growth);
    command += " env.spinup.years=" + std::to_string(spinup);

    command += " feature.reactive.environment=";
    command += reactive ? "true" : "false";

    command += " output.dir=" + dir;

    std::cout << "Experiment output: " << dir << '\n';

    return std::system(command.c_str()) == 0;
}


// Read and validate vegetation CSV
static bool readVegetationResults(
    const std::string& dir,
    int endYear,
    std::vector<VegetationRecord>& data)
{
    data.clear();

    std::ifstream file(
        dir + "/reactive_environment.csv"
    );

    std::string line;

    if (!std::getline(file, line) ||
        line != "Year,MeanVegetation,MinVegetation,MeanPrey,TotalPrey,TotalPredators,PreyHunted")
    {
        return false;
    }

    int expectedYear = 800;

    while (std::getline(file, line))
    {
        std::istringstream row(line);

        VegetationRecord record;

        char c1, c2, c3, c4, c5, c6, extra;
        double meanPrey, totalPrey, totalPredators, preyHunted;

        if (!(row >> record.year >> c1
                  >> record.mean >> c2
                  >> record.minimum >> c3
                  >> meanPrey >> c4 >> totalPrey >> c5
                  >> totalPredators >> c6 >> preyHunted)
            || (row >> extra))
        {
            return false;
        }

        // Verify format and chronological order
        if (c1 != ',' || c2 != ',' || c3 != ',' ||
            c4 != ',' || c5 != ',' || c6 != ',' ||
            record.year != expectedYear)
        {
            return false;
        }

        // Verify finite values
        if (!std::isfinite(record.mean) ||
            !std::isfinite(record.minimum) ||
            !std::isfinite(meanPrey) || !std::isfinite(totalPrey) ||
            !std::isfinite(totalPredators) || !std::isfinite(preyHunted))
        {
            return false;
        }

        // Verify physical bounds
        if (record.minimum < 0.01 - TOL ||
            record.mean > 1.0 + TOL ||
            record.minimum > record.mean + TOL)
        {
            return false;
        }

        data.push_back(record);
        ++expectedYear;
    }

    return !file.bad() &&
           !data.empty() &&
           expectedYear == endYear + 1;
}


bool testVegetationRecovery()
{
    std::string dir;
    std::vector<VegetationRecord> data;

    if (!runVegetationExperiment(
            0.2, 0.5, 0, 820, true, dir))
        return false;

    if (!readVegetationResults(dir, 820, data))
        return false;

    double previousMean = 0.2;
    double previousMin = 0.2;

    for (const auto& record : data)
    {
        if (record.mean < previousMean - TOL ||
            record.minimum < previousMin - TOL)
        {
            return false;
        }

        previousMean = record.mean;
        previousMin = record.minimum;
    }

    std::cout << "Final mean biomass: "
              << previousMean << '\n';

    std::cout << "Final minimum biomass: "
              << previousMin << '\n';

    return previousMean >= 0.99 &&
           previousMin >= 0.99;
}



bool testVegetationGrowthSensitivity()
{
    std::string slowDir, normalDir, fastDir;

    std::vector<VegetationRecord> slow;
    std::vector<VegetationRecord> normal;
    std::vector<VegetationRecord> fast;

    if (!runVegetationExperiment(
            0.2, 0.1, 0, 802, true, slowDir))
        return false;

    if (!runVegetationExperiment(
            0.2, 0.5, 0, 802, true, normalDir))
        return false;

    if (!runVegetationExperiment(
            0.2, 1.0, 0, 802, true, fastDir))
        return false;

    if (!readVegetationResults(slowDir, 802, slow) ||
        !readVegetationResults(normalDir, 802, normal) ||
        !readVegetationResults(fastDir, 802, fast))
    {
        return false;
    }

    double lowGrowth = slow.front().mean;
    double normalGrowth = normal.front().mean;
    double highGrowth = fast.front().mean;

    std::cout << "Low growth biomass: "
              << lowGrowth << '\n';

    std::cout << "Normal growth biomass: "
              << normalGrowth << '\n';

    std::cout << "High growth biomass: "
              << highGrowth << '\n';

    return lowGrowth > 0.2 + TOL &&
           normalGrowth > lowGrowth + TOL &&
           highGrowth > normalGrowth + TOL;
}

bool testVegetationSpinup()
{
    std::string noSpinupDir, spinupDir;

    std::vector<VegetationRecord> noSpinup;
    std::vector<VegetationRecord> spinup;

    if (!runVegetationExperiment(
            0.2, 0.5, 0, 802, true, noSpinupDir))
        return false;

    if (!runVegetationExperiment(
            0.2, 0.5, 200, 802, true, spinupDir))
        return false;

    if (!readVegetationResults(
            noSpinupDir, 802, noSpinup) ||
        !readVegetationResults(
            spinupDir, 802, spinup))
    {
        return false;
    }

    double without = noSpinup.front().mean;
    double with = spinup.front().mean;

    std::cout << "Without spin-up: "
              << without << '\n';

    std::cout << "With spin-up: "
              << with << '\n';

    return with > without + TOL &&
           with >= 0.99 &&
           spinup.front().minimum >= 0.99;
}


bool testVegetationStability()
{
    std::string dir;
    std::vector<VegetationRecord> data;

    if (!runVegetationExperiment(
            1.0, 0.5, 0, 805, true, dir))
        return false;

    if (!readVegetationResults(dir, 805, data))
        return false;

    for (const auto& record : data)
    {
        if (std::abs(record.mean - 1.0) > TOL ||
            std::abs(record.minimum - 1.0) > TOL)
        {
            return false;
        }
    }

    std::cout
        << "Biomass remained at carrying capacity\n";

    return true;
}


bool testReactiveEnvironmentSwitch()
{
    std::string enabledDir, disabledDir;

    std::vector<VegetationRecord> enabled;

    if (!runVegetationExperiment(
            0.2, 0.5, 0, 802, true, enabledDir))
        return false;

    if (!runVegetationExperiment(
            0.2, 0.5, 0, 802, false, disabledDir))
        return false;

    // Enabled model must generate valid vegetation output
    if (!readVegetationResults(
            enabledDir, 802, enabled))
        return false;

    // Disabled model must still generate population output
    std::ifstream population(
        disabledDir + "/NumberOfHousehold.csv"
    );

    std::string line;

    if (!std::getline(population, line) ||
        line != "Year,Number-of-Households")
        return false;

    int expectedYear = 800;

    while (std::getline(population, line))
    {
        std::istringstream row(line);

        int year, households;
        char comma;

        if (!(row >> year >> comma >> households) ||
            comma != ',' ||
            year != expectedYear ||
            households < 0)
        {
            return false;
        }

        ++expectedYear;
    }

    if (population.bad() || expectedYear != 803)
        return false;

    // Disabled model must not generate ecological output
    std::string path =
        disabledDir + "/reactive_environment.csv";

    struct stat info;

    bool absent =
        stat(path.c_str(), &info) == -1 &&
        errno == ENOENT;

    std::cout << "Reactive output when disabled: "
              << (absent ? "Absent" : "Unexpected")
              << '\n';

    return absent;
}