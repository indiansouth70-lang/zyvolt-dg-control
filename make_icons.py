from PIL import Image, ImageDraw

SRC = "file_000000003ec48208af56d581a069948c.png"
SIZE = 1024
LANCZOS = Image.Resampling.LANCZOS


def circle_crop(img):
    """Cut the logo into a smooth circle with transparent corners."""
    w, h = img.size
    s = min(w, h)
    left = (w - s) // 2
    top = (h - s) // 2
    img = img.crop((left, top, left + s, top + s)).convert("RGBA")
    big = Image.new("L", (s * 4, s * 4), 0)
    ImageDraw.Draw(big).ellipse((0, 0, s * 4 - 1, s * 4 - 1), fill=255)
    mask = big.resize((s, s), LANCZOS)
    img.putalpha(mask)
    return img


logo = Image.open(SRC)
print("Logo size:", logo.size)
round_logo = circle_crop(logo)

# 1) Full round icon (older phones)
full = round_logo.resize((SIZE, SIZE), LANCZOS)
full.save("icon_full.png")

# 2) Foreground for adaptive icon (newer phones): smaller logo in the middle,
#    so the phone can cut it into any shape without clipping the logo.
inner = int(SIZE * 0.62)
small = round_logo.resize((inner, inner), LANCZOS)
canvas = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
offset = (SIZE - inner) // 2
canvas.paste(small, (offset, offset), small)
canvas.save("icon_foreground.png")

print("Created icon_full.png and icon_foreground.png")
