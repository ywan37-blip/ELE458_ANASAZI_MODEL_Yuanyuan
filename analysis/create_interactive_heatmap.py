from pathlib import Path
import base64
import json

folder = Path("outputs/field_soil_heatmaps")
years = list(range(800, 1351, 25))

images = {}

for year in years:
    path = folder / f"field_soil_{year}.png"
    images[str(year)] = base64.b64encode(
        path.read_bytes()
    ).decode("ascii")

html = """
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="UTF-8">
<title>Anasazi Interactive Heatmap</title>
<style>
body {
    font-family: Arial, sans-serif;
    text-align: center;
    background: #f5f5f5;
}
img {
    max-height: 75vh;
    max-width: 95%;
}
button {
    padding: 10px 18px;
    margin: 5px;
    cursor: pointer;
}
input[type=range] {
    width: 70%;
}
</style>
</head>
<body>

<h2>Anasazi Field Locations and Soil Quality</h2>
<h3 id="year">800 AD</h3>

<img id="map" alt="Field and soil quality heatmap">

<div>
    <button onclick="previous()">Previous</button>
    <button onclick="togglePlay()" id="play">Play</button>
    <button onclick="next()">Next</button>
</div>

<input type="range" id="slider"
       min="0" max="22" value="0" step="1">

<script>
const years = YEARS_DATA;
const images = IMAGES_DATA;

let index = 0;
let timer = null;

function update() {
    const year = years[index];
    document.getElementById("year").textContent = year + " AD";
    document.getElementById("map").src =
        "data:image/png;base64," + images[String(year)];
    document.getElementById("slider").value = index;
}

function pause() {
    clearInterval(timer);
    timer = null;
    document.getElementById("play").textContent = "Play";
}

function togglePlay() {
    if (timer !== null) {
        pause();
    } else {
        document.getElementById("play").textContent = "Pause";
        timer = setInterval(() => {
            index = (index + 1) % years.length;
            update();
        }, 800);
    }
}

function next() {
    pause();
    index = Math.min(index + 1, years.length - 1);
    update();
}

function previous() {
    pause();
    index = Math.max(index - 1, 0);
    update();
}

document.getElementById("slider").addEventListener("input", e => {
    pause();
    index = Number(e.target.value);
    update();
});

update();
</script>
</body>
</html>
"""

html = html.replace("YEARS_DATA", json.dumps(years))
html = html.replace("IMAGES_DATA", json.dumps(images))

output = folder / "interactive_heatmap.html"
output.write_text(html, encoding="utf-8")

print("Created:", output)
