#ifndef TESTS_H
#define TESTS_H


bool testModelRuns();
bool testMSE();

// RE: Veg tests
bool testVegetationInitialisation();
bool testNonValleyVegetation();
bool testVegetationGrowth();
bool testVegetationCarryingCapacity();
bool testVegetationZeroGrowth();
bool testVegetationWetness();
bool testVegetationGrazing();
bool testVegetationSoilEnabled();
bool testVegetationSoilDisabled();
bool testVegetationLowerBound();
bool testVegetationUpperBound();

int runTests();

#endif