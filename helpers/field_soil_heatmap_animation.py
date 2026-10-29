from PIL import Image
from pathlib import Path

folder = Path("outputs/field_soil_heatmaps")
frames = []

for year in range(800, 1351, 25):
    filename = folder / f"field_soil_{year}.png"

    with Image.open(filename) as img:
        frames.append(img.convert("RGB").copy())

frames[0].save(
    folder / "field_soil_animation.gif",
    save_all=True,
    append_images=frames[1:],
    duration=650,   # 650 milliseconds per frame
    loop=0,         # Repeat indefinitely
    optimize=True
)

print("GIF animation created successfully!")
