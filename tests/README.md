
# Model Tests

## Running the tests

Run the following command from the project root:

    make test

The test results are printed in the terminal and saved to
`tests/TestResults.csv`.

The CSV contains the run date, test name and PASS/FAIL result.
It is overwritten each time the tests are run.

## Current test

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
