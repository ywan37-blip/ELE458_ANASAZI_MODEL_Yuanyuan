import csv
import sys
from pathlib import Path

output_folder = Path(sys.argv[1]) if len(sys.argv) > 1 else Path('outputs')
save_folder = Path(sys.argv[2]) if len(sys.argv) > 2 else output_folder
save_folder.mkdir(parents=True, exist_ok=True)

files = [
    (output_folder / 'NumberOfHousehold.csv', 'Simulated', 'blue'),
    (Path('data') / 'target_data.csv', 'Observed', 'red')
]

data = []

for filename, label, color in files:
    years = []
    houses = []

    with open(filename) as f:
        for row in csv.reader(f):
            if row[0].isdigit():
                years.append(int(row[0]))
                houses.append(float(row[1]))

    data.append((years, houses, label, color))

highest = max(max(item[1]) for item in data)

for number in [1, 2]:
    picture = ['<svg xmlns="http://www.w3.org/2000/svg" width="900" height="600">']
    picture.append('<rect width="900" height="600" fill="white"/>')
    picture.append('<text x="270" y="45" font-size="24">Number of Households (800-1350)</text>')
    picture.append('<path d="M80 80 V500 H850" fill="none" stroke="black"/>')
    picture.append('<text x="430" y="550">Year (AD)</text>')
    picture.append('<text x="12" y="65">Households</text>')

    for year in [800, 900, 1000, 1100, 1200, 1300, 1350]:
        x = 80 + (year - 800) * 770 / 550
        picture.append(f'<text x="{x-18:.0f}" y="525">{year}</text>')

    for i in range(6):
        value = highest * i / 5
        y = 500 - value * 400 / highest
        picture.append(f'<text x="25" y="{y+5:.0f}">{value:.0f}</text>')

    for index, item in enumerate(data[:number]):
        years, houses, label, color = item
        points = []

        for year, house in zip(years, houses):
            x = 80 + (year - 800) * 770 / 550
            y = 500 - house * 400 / highest
            points.append(f'{x:.1f},{y:.1f}')

        picture.append(f'<polyline points="{" ".join(points)}" fill="none" stroke="{color}" stroke-width="2"/>')
        picture.append(f'<text x="650" y="{65+25*index}" fill="{color}">{label}</text>')

    picture.append('</svg>')

    if number == 1:
        name = save_folder / 'households_simulated.svg'
    else:
        name = save_folder / 'households_comparison.svg'
    with open(name, 'w') as f:
        f.write('\n'.join(picture))

    print('Saved:', name)
