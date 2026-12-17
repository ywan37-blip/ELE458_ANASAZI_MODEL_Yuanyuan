
# Model Tests

## Running the tests

Run the following command from the project root:

    make test

The test results are printed in the terminal and saved to
`tests/TestResults.csv`.

The CSV contains the run date, test name and PASS/FAIL result.
It is overwritten each time the tests are run.

## Soil verification

To run the six soil tests alone from the project root:

    SOIL_ONLY=1 make OBJ_DIR=objects/verify test

The separate object directory avoids stale dependency files from another
machine. Use the same `OBJ_DIR` for the full suite, omitting `SOIL_ONLY=1`.
This requires the project's normal Repast HPC, Boost and MPI setup.

The soil-only run writes `tests/SoilResults.csv` and leaves the full
`tests/TestResults.csv` untouched. Each simulation uses its own temporary
properties and output directory. Trust and reactive environment are off
in these tests. The shared `props/model.props` is never edited.

| ID | Check |
| --- | --- |
| SOIL-01 | The 25 unique cells in the fixed window start at 2.5. |
| SOIL-02 | Fixed harvest 1000 yields about 1500 and 2500 for qualities 1.5 and 2.5. |
| SOIL-03 | Farming reduces 1.00 to 0.80 and then 0.60. |
| SOIL-04 | A configured floor of 0.65 stops further degradation. |
| SOIL-05 | Fallow soil recovers from 0.75 by 0.10 per year up to its own initial 1.10. |
| SOIL-06 | With seed 1, check each arable cell each year from 800 through 815 against the soil rule with the switch off and on. |

SOIL-03 to SOIL-05 call `Location::updateSoilQuality` directly. SOIL-06
checks model integration using `cells.csv` and `cell_years.csv`. With the
switch off, soil stays at its initial value. With it on, fields lose 0.35
down to 0.50, fallow cells regain 0.10 up to their initial quality, and
residential cells stay unchanged. Both decreases and increases must occur.
These accelerated rates are for verification only.

## Model smoke test

Model runs: checks whether the model can complete a short
simulation from year 800 to 805.

The test checks that:

- The model exits successfully.
- The household CSV file is created.
- Results are available for every expected year.
- Household numbers are valid and non-negative.

Temporary model properties and outputs are stored in a
separate directory under `/tmp` to avoid overwriting
existing simulation results.

## Adding a new test

1. Write a test function that returns true or false.
2. Declare the function in Tests.h.
3. Add the test name and function to the test list in Tests.cpp.
4. If using a new source file, include it in the test build rule
   in the makefile.
5. Run make test to check the results.
