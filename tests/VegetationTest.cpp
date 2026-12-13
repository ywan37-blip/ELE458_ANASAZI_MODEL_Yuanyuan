#include "Tests.h"
#include "Location.h"
#include <cmath>
#include <iostream>

// Compare floating-point values
static bool checkVegetation(double actual, double expected)
{
    std::cout << "Expected vegetation: " << expected
              << ", Actual vegetation: " << actual
              << '\n';

    return std::isfinite(actual) &&
           std::abs(actual - expected) < 1e-8;
}

// Create a valley tile with controlled initial conditions
static Location createTile(double vegetation,
                           double soilQuality = 1.0)
{
    repast::AgentId id(0, 0, 0);

    Location tile(id, soilQuality - 1.0, vegetation);

    tile.setZones(5, 3);

    return tile;
}

bool testVegetationInitialisation()
{
    Location tile = createTile(0.5);

    return checkVegetation(tile.vegetation, 0.5);
}

bool testNonValleyVegetation()
{
    repast::AgentId id(0, 0, 0);

    Location tile(id, 0.0, 0.5);

    tile.setZones(0, 0);

    bool emptyZone = checkVegetation(
        tile.vegetation, 0.0
    );

    tile.setZones(99, 0);

    bool outsideValley = checkVegetation(
        tile.vegetation, 0.0
    );

    return emptyZone && outsideValley;
}

bool testVegetationGrowth()
{
    Location tile = createTile(0.5);

    ReactiveParams p;

    p.vegGrowth = 0.5;
    p.vegGrazing = 0.3;
    p.soilAffectsVeg = false;

    tile.growVegetation(1.0, p, 0.0);

    return checkVegetation(tile.vegetation, 0.625);
}

bool testVegetationCarryingCapacity()
{
    Location tile = createTile(1.0);

    ReactiveParams p;

    tile.growVegetation(1.0, p, 0.0);

    return checkVegetation(tile.vegetation, 1.0);
}

bool testVegetationZeroGrowth()
{
    Location tile = createTile(0.5);

    ReactiveParams p;

    p.vegGrowth = 0.0;

    tile.growVegetation(1.0, p, 0.0);

    return checkVegetation(tile.vegetation, 0.5);
}

bool testVegetationWetness()
{
    Location dryTile = createTile(0.5);
    Location wetTile = createTile(0.5);

    ReactiveParams p;

    dryTile.growVegetation(0.8, p, 0.0);
    wetTile.growVegetation(1.4, p, 0.0);

    bool dryCorrect = checkVegetation(
        dryTile.vegetation, 0.600
    );

    bool wetCorrect = checkVegetation(
        wetTile.vegetation, 0.675
    );

    return dryCorrect &&
           wetCorrect &&
           wetTile.vegetation > dryTile.vegetation;
}

bool testVegetationGrazing()
{
    Location tile = createTile(0.5);

    ReactiveParams p;

    p.vegGrowth = 0.5;
    p.vegGrazing = 0.3;

    tile.growVegetation(1.0, p, 1.0);

    return checkVegetation(tile.vegetation, 0.475);
}

bool testVegetationSoilEnabled()
{
    Location tile = createTile(0.5, 0.5);

    ReactiveParams p;

    p.soilAffectsVeg = true;

    tile.growVegetation(1.0, p, 0.0);

    return checkVegetation(tile.vegetation, 0.5625);
}

bool testVegetationSoilDisabled()
{
    Location tile = createTile(0.5, 0.5);

    ReactiveParams p;

    p.soilAffectsVeg = false;

    tile.growVegetation(1.0, p, 0.0);

    return checkVegetation(tile.vegetation, 0.625);
}

bool testVegetationLowerBound()
{
    Location tile = createTile(0.01);

    ReactiveParams p;

    p.vegGrowth = 0.0;
    p.vegGrazing = 0.3;

    tile.growVegetation(1.0, p, 1.0);

    return checkVegetation(tile.vegetation, 0.01);
}

bool testVegetationUpperBound()
{
    Location tile = createTile(0.9);

    ReactiveParams p;

    p.vegGrowth = 2.0;

    tile.growVegetation(1.0, p, 0.0);

    return checkVegetation(tile.vegetation, 1.0);
}