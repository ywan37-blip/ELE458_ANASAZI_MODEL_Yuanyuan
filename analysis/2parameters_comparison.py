import csv
import matplotlib.pyplot as plt

def read_data(filename):
    years = []
    households = []

    with open(filename, "r") as file:
        reader = csv.DictReader(file)

        for row in reader:
            years.append(int(row["Year"]))
            households.append(int(row["Number-of-Households"]))

    return years, households


years_original_data, households_original_data = read_data(
    "experiments/original_data/NumberOfHousehold.csv"
)

years_fertility_data, households_fertility_data = read_data(
    "experiments/fertility_data/NumberOfHousehold.csv"
)


years_harvest_data, households_harvest_data = read_data(
    "experiments/harvest_data/NumberOfHousehold.csv"
)


plt.figure(figsize=(10, 6))

plt.plot(
    years_original_data,
    households_original_data,
    label="Baseline",
    color="blue"
)

plt.plot(
    years_fertility_data,
    households_fertility_data,
    label="Fission Probability = 0.155",
    color="red"
)

plt.plot(
    years_harvest_data,
    households_harvest_data,
    label="Harvest Adjustment = 0.60",
    color="green"
)

plt.xlabel("Year")
plt.ylabel("Number of Households")
plt.title("Anasazi Model: Parameter Sensitivity Analysis")

plt.legend()
plt.grid(True, linestyle="--", alpha=0.3)

plt.tight_layout()

plt.savefig("experiments/2parameters_comparison.png", dpi=200)

plt.show()
