from pathlib import Path
from PIL import Image, ImageOps, ImageDraw

folder = Path("outputs/field_soil_heatmaps")
years = list(range(800, 1351, 25))

columns = 5
rows = (len(years) + columns - 1) // columns

thumb_width = 360
thumb_height = 460
padding = 14
label_height = 36

canvas = Image.new(
    "RGB",
    (
        columns * (thumb_width + padding) + padding,
        rows * (thumb_height + label_height + padding) + padding
    ),
    "white"
)

draw = ImageDraw.Draw(canvas)

for i, year in enumerate(years):
    file = folder / f"field_soil_{year}.png"

    with Image.open(file) as img:
        thumb = ImageOps.contain(
            img.convert("RGB"),
            (thumb_width, thumb_height)
        )

    col = i % columns
    row = i // columns

    x = padding + col * (thumb_width + padding)
    y = padding + row * (
        thumb_height + label_height + padding
    )

    canvas.paste(thumb, (x, y))
    draw.text(
        (x + 10, y + thumb_height + 5),
        str(year),
        fill="black"
    )

output = folder / "field_soil_all_years.png"
canvas.save(output)

print(f"Saved: {output}")
