import csv
import math
from pathlib import Path

folder = Path("parameter_tests")

experiments = [
    ("Baseline", folder / "baseline_outputs/households_baseline.csv", "#2563eb"),
    ("A: Harvest = 0.65", folder / "experiment_A_outputs/households_A.csv", "#ea580c"),
    ("B: Fertility = 0.15", folder / "experiment_B_outputs/households_B.csv", "#16a34a"),
]

series = []

for name, filename, color in experiments:
    with filename.open(newline="") as f:
        rows = list(csv.DictReader(f))
        data = [
            (int(row["Year"]), int(row["Number-of-Households"]))
            for row in rows
        ]
    if len(data) != 551 or data[0][0] != 800 or data[-1][0] != 1350:
        raise ValueError(f"Incomplete data: {filename}")
    series.append((name, data, color))

W, H = 1120, 650
L, R, T, B = 85, 35, 120, 75
plot_w = W - L - R
plot_h = H - T - B

maximum = max(n for _, data, _ in series for _, n in data)
ymax = max(50, math.ceil(maximum / 50) * 50)

def x(year):
    return L + (year - 800) / 550 * plot_w

def y(households):
    return H - B - households / ymax * plot_h

svg = [
    f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}">',
    '<rect width="100%" height="100%" fill="white"/>',
    '<text x="560" y="38" font-size="25" text-anchor="middle" font-family="Arial" font-weight="bold">Anasazi Parameter Sensitivity Comparison</text>',
    '<text x="560" y="65" font-size="15" text-anchor="middle" fill="#555" font-family="Arial">800-1350 | Random seed = 1 | One parameter changed per experiment</text>',
]

for i, (name, data, color) in enumerate(series):
    lx = 100 + i * 345
    svg.append(f'<line x1="{lx}" y1="93" x2="{lx+33}" y2="93" stroke="{color}" stroke-width="4"/>')
    svg.append(f'<text x="{lx+42}" y="98" font-size="16" font-family="Arial">{name}</text>')

for i in range(6):
    value = round(ymax * i / 5)
    yy = y(value)
    svg.append(f'<line x1="{L}" y1="{yy}" x2="{W-R}" y2="{yy}" stroke="#dddddd"/>')
    svg.append(f'<text x="{L-12}" y="{yy+5}" text-anchor="end" font-size="14" font-family="Arial">{value}</text>')

for year in [800, 900, 1000, 1100, 1200, 1300, 1350]:
    xx = x(year)
    svg.append(f'<text x="{xx}" y="{H-B+26}" text-anchor="middle" font-size="14" font-family="Arial">{year}</text>')

for name, data, color in series:
    points = " ".join(f"{x(year):.2f},{y(n):.2f}" for year, n in data)
    svg.append(f'<polyline points="{points}" fill="none" stroke="{color}" stroke-width="2.5"/>')

svg.append(f'<text x="{W/2}" y="{H-20}" text-anchor="middle" font-family="Arial" font-size="17">Year</text>')
svg.append(f'<text x="23" y="{H/2}" transform="rotate(-90 23 {H/2})" text-anchor="middle" font-family="Arial" font-size="17">Number of Households</text>')
svg.append('</svg>')

output = folder / "household_sensitivity_comparison.svg"
output.write_text("\n".join(svg), encoding="utf-8")

print("Saved:", output)
for name, data, color in series:
    print(name, "| Final:", data[-1][1], "| Peak:", max(n for _, n in data))
