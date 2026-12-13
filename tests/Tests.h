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
// HLRE: Veg tests
bool testVegetationRecovery();
bool testVegetationGrowthSensitivity();
bool testVegetationSpinup();
bool testVegetationStability();
bool testReactiveEnvironmentSwitch();

int runTests();
bool testTrustShortages();
bool testTrustTransfers();
bool testTrustUpdates();
bool testTrustThetaZero();
bool testTrustRepeatable();
bool testTrustHypothesis();
bool testModelRuns();
bool testSoilFixedWindow();
bool testSoilYieldScaling();
bool testSoilDegradationAndFloor();
bool testSoilFallowRecovery();

#endif