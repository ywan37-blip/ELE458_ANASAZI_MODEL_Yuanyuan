from PIL import Image
from pathlib import Path
import sys

run_folder = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("outputs/baseline")
save_folder = Path(sys.argv[2]) if len(sys.argv) > 2 else run_folder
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
