import pandas as pd
import matplotlib.pyplot as plt

# Read simulated data
sim = pd.read_csv("outputs/NumberOfHousehold.csv", header=None)

# Read historical data
real = pd.read_csv("data/target_data.csv", header=None)

# Keep two columns and convert to numbers
sim = sim.iloc[:, :2].copy()
real = real.iloc[:, :2].copy()

sim.columns = ["Year", "Households"]
real.columns = ["Year", "Households"]

for df in (sim, real):
    df["Year"] = pd.to_numeric(df["Year"], errors="coerce")
    df["Households"] = pd.to_numeric(df["Households"], errors="coerce")
    df.dropna(inplace=True)

# Plot Figure 9
plt.plot(sim["Year"], sim["Households"],
         color="blue", label="Simulation")

plt.plot(real["Year"], real["Households"],
         color="red", label="Historical")

plt.xlabel("Year")
plt.ylabel("Number of Households")
plt.title("Anasazi Model")

plt.legend()
plt.grid(alpha=0.3)

# Save the figure
plt.savefig("outputs/baseline_comparison.png", dpi=300,
            bbox_inches="tight")

plt.show()
