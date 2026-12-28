"""Draws the app icon (normal, dark, tinted) into the asset catalog: `python scripts/make-icon.py`.
Needs Pillow; run it by hand after changing the drawing, the pictures are committed."""
from pathlib import Path
from PIL import Image, ImageDraw

OUT = Path(__file__).parent.parent / "MusicApp/Assets.xcassets/AppIcon.appiconset"
SIZE, FINE = 1024, 4096  # drawn large, then scaled down for smooth edges


def triangle(draw, points, radius, color):
    """A triangle with round corners, in hundredths of the icon."""
    k = FINE / 100
    scaled = [(x * k, y * k) for x, y in points]
    draw.polygon(scaled, fill=color)
    draw.line(scaled + scaled[:2], fill=color, width=round(radius * 2 * k))
    for x, y in scaled:
        draw.ellipse([x - radius * k, y - radius * k, x + radius * k, y + radius * k], fill=color)


def icon(name, back, front, echo):
    image = Image.new("RGB", (FINE, FINE), back)
    draw = ImageDraw.Draw(image)
    triangle(draw, [(51, 31.5), (78, 50), (51, 68.5)], 4.5, echo)
    triangle(draw, [(27, 27), (60, 50), (27, 73)], 4.5, front)
    image.resize((SIZE, SIZE), Image.LANCZOS).save(OUT / f"{name}.png", optimize=True)


icon("normal", "#36d3b0", "#0c1f1c", "#1f8f78")
icon("dark", "#0b0d0d", "#36d3b0", "#1f7463")
icon("tinted", "#000000", "#f2f2f2", "#7d7d7d")
