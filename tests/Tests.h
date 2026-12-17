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
bool testTrustValues();
bool testTrustDebt();
bool testTrustUpdates();
bool testTrustThetaZero();
bool testTrustRepeatable();
bool testTrustHypothesis();

// Soil fertility
bool testSoilFixedWindow();
bool testSoilYieldScaling();
bool testSoilDegradation();
bool testSoilMinimum();
bool testSoilFallowRecovery();
bool testSoilSwitch();

#endif
