from PIL import Image
from pathlib import Path
import sys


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

folder = save_folder / "field_soil_heatmaps"

frames = []

for year in range(800, 1351, 25):
    filename = folder / f"field_soil_{year}.png"
    if not filename.exists():
        continue

    with Image.open(filename) as img:
        frames.append(img.convert("RGB").copy())

if not frames:
    sys.exit(f"No images in {folder} - run field_soil_heatmap.py first")
    
frames[0].save(
    folder / "field_soil_animation.gif",
    save_all=True,
    append_images=frames[1:],
    duration=650,   
    loop=0,        
    optimize=True
)

print("GIF animation created successfully!")
