"""Regenerates every platform's app icon from one drawing.

Run from the project root:  python3 tool/generate_icons.py
Each existing icon file is overwritten at its current pixel size.
"""
import glob
from PIL import Image, ImageDraw

ACCENT = (91, 91, 214, 255)
WHITE = (255, 255, 255, 255)
S = 1024


def draw(rounded: bool, inset: float = 0.0) -> Image.Image:
    """The mark: a white tick on an iris tile.

    `inset` shrinks the tick for maskable/adaptive icons, whose outer edge
    may be cropped by the launcher.
    """
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    if rounded:
        d.rounded_rectangle([0, 0, S - 1, S - 1], radius=int(S * 0.225), fill=ACCENT)
    else:
        d.rectangle([0, 0, S, S], fill=ACCENT)
    k = 1 - inset
    pts = [(0.27, 0.53), (0.44, 0.69), (0.74, 0.34)]
    pts = [((x - 0.5) * k + 0.5, (y - 0.5) * k + 0.5) for x, y in pts]
    pts = [(x * S, y * S) for x, y in pts]
    w = int(S * 0.095 * k)
    d.line(pts, fill=WHITE, width=w, joint="curve")
    for x, y in (pts[0], pts[-1]):
        d.ellipse([x - w / 2, y - w / 2, x + w / 2, y + w / 2], fill=WHITE)
    return img


def write(path: str, source: Image.Image) -> None:
    with Image.open(path) as existing:
        size = existing.size
    out = source.resize(size, Image.LANCZOS)
    if path.endswith(".png") and "ios/" in path:
        out = out.convert("RGB")  # iOS rejects icons with an alpha channel
    out.save(path)
    print(f"{size[0]:>5}px  {path}")


rounded, square, maskable = draw(True), draw(False), draw(False, inset=0.28)

for p in glob.glob("android/app/src/main/res/mipmap-*/ic_launcher.png"):
    write(p, rounded)
for p in glob.glob("ios/Runner/Assets.xcassets/AppIcon.appiconset/*.png"):
    write(p, square)
for p in glob.glob("macos/Runner/Assets.xcassets/AppIcon.appiconset/*.png"):
    write(p, rounded)
for p in glob.glob("web/icons/Icon-maskable-*.png"):
    write(p, maskable)
for p in ["web/icons/Icon-192.png", "web/icons/Icon-512.png", "web/favicon.png"]:
    write(p, rounded)
