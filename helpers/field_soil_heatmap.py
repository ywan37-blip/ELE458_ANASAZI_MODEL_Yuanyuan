import csv
import os
import sys
import numpy as np
import matplotlib.pyplot as plt
from pathlib import Path


def find_run(run="", seed=None):
    """Pick one seed's folder from a batch in results/.
    run = "" -> newest batch in results/ (or part of a batch name, e.g. "soil")
    seed = None -> first seed in that batch
    Returns (seed folder, folder to save graphs in)."""
    results = Path(__file__).resolve().parent.parent / "results"
    runs = sorted(p for p in results.iterdir()
                  if p.is_dir() and p.name != "latest" and (p / "run_info.txt").exists()) if results.exists() else []
    if not runs:
        sys.exit(f"No runs in {results} - run the model as a batch first")
    if run:
        matches = [p for p in runs if p.name == run] or [p for p in runs if run in p.name]
        if not matches:
            sys.exit(f'No run matching "{run}" in {results}')
        chosen = matches[-1]
    else:
        chosen = runs[-1]
    seeds = sorted(int(p.name[5:]) for p in chosen.glob("seed_*") if p.is_dir() and p.name[5:].isdigit())
    if not seeds:
        sys.exit(f"No seed folders in {chosen}")
    if seed is None:
        seed = seeds[0]
    elif seed not in seeds:
        sys.exit(f"Seed {seed} is not in {chosen.name} (it has seeds {seeds})")
    print(f"Using run {chosen.name}, seed {seed}")
    return chosen / f"seed_{seed}", chosen / "graphs" / f"seed_{seed}"


# usage:
#   python3 script.py                          newest run, first seed
#   python3 script.py --run soil --seed 3      newest run with "soil" in its name, seed 3
#   python3 script.py <data folder> [<save folder>]   a folder given directly
args = sys.argv[1:]
if args and not args[0].startswith("--"):
    run_folder = Path(args[0])
    save_folder = Path(args[1]) if len(args) > 1 else run_folder
else:
    run_name = args[args.index("--run") + 1] if "--run" in args else ""
    seed_no = int(args[args.index("--seed") + 1]) if "--seed" in args else None
    run_folder, save_folder = find_run(run_name, seed_no)

soil = np.full((120, 80), np.nan)

with open(f"{run_folder}/cells.csv", newline="") as f:
    reader = csv.DictReader(f)

    for row in reader:
        x = int(row["x"])
        y = int(row["y"])
        soil[y, x] = float(row["soil_quality"])


households = []

with open(f"{run_folder}/household.csv", newline="") as f:
    reader = csv.DictReader(f)

    for row in reader:
        households.append(row)

folder = f"{save_folder}/field_soil_heatmaps"
os.makedirs(folder, exist_ok=True)

years = []
field_counts = []
mean_qualities = []

first_year = min(int(row["year"]) for row in households)
last_year = max(int(row["year"]) for row in households)

for year in range(first_year, last_year + 1):

    field_x = []
    field_y = []
    qualities = []

    for row in households:
        if int(row["year"]) == year:
            x = int(row["field_x"])
            y = int(row["field_y"])

            if 0 <= x < 80 and 0 <= y < 120:
                if not np.isnan(soil[y, x]):
                    field_x.append(x)
                    field_y.append(y)
                    qualities.append(soil[y, x])

    if len(qualities) == 0:
        continue

    years.append(year)
    field_counts.append(len(qualities))
    mean_qualities.append(np.mean(qualities))

    if (year - first_year) % 25 != 0:
        continue

    fig, ax = plt.subplots(figsize=(8, 9))

    img = ax.imshow(
        soil,
        origin="lower",
        cmap="YlGn",
        vmin=np.nanmin(soil),
        vmax=np.nanmax(soil)
    )

    ax.scatter(field_x, field_y,
               color="red", s=12, label="Fields")

    ax.set_title(f"Field Locations and Soil Quality - {year}")
    ax.set_xlabel("X coordinate")
    ax.set_ylabel("Y coordinate")
    ax.legend()

    fig.colorbar(img, ax=ax, label="Soil quality")

    plt.savefig(f"{folder}/field_soil_{year}.png", dpi=500)
    plt.close()

    print(f"Saved year {year}")


plt.figure(figsize=(10, 5))

plt.plot(years, mean_qualities, label="Field soil quality")

plt.axhline(np.nanmean(soil),
            color="red", linestyle="--",
            label="All cells average")

plt.xlabel("Year")
plt.ylabel("Mean soil quality")
plt.title("Mean Soil Quality Over Time")
plt.legend()
plt.grid(alpha=0.3)

plt.savefig(f"{folder}/soil_quality_comparison.png", dpi=200)
plt.close()


plt.figure(figsize=(10, 5))

plt.plot(years, field_counts, color="blue")

plt.xlabel("Year")
plt.ylabel("Number of fields")
plt.title("Number of Fields Over Time")
plt.grid(alpha=0.3)

plt.savefig(f"{folder}/field_count_comparison.png", dpi=200)
plt.close()

with open(f"{folder}/soil_quality_summary.csv", "w", newline="") as f:
    writer = csv.writer(f)
    writer.writerow(["year", "number_of_fields", "mean_soil_quality"])

    for i in range(len(years)):
        writer.writerow([
            years[i],
            field_counts[i],
            mean_qualities[i]
        ])

print("All figures and CSV files saved!")
