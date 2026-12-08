"""Generates launcher icon + splash source PNGs (run: python3 tool/gen_icon.py)."""
from PIL import Image, ImageDraw

GREEN = (14, 124, 102, 255)
S = 1024


def cross(d, size, color, scale):
    c = size / 2
    arm = size * scale / 2
    t = size * scale / 6
    d.rounded_rectangle([c - t, c - arm, c + t, c + arm], radius=t * 0.5, fill=color)
    d.rounded_rectangle([c - arm, c - t, c + arm, c + t], radius=t * 0.5, fill=color)


# full icon (legacy): green rounded square + white cross
img = Image.new("RGBA", (S, S), GREEN)
cross(ImageDraw.Draw(img), S, (255, 255, 255, 255), 0.5)
img.save("assets/icon/icon.png")
# adaptive foreground: transparent, cross within the 66% safe zone
fg = Image.new("RGBA", (S, S), (0, 0, 0, 0))
cross(ImageDraw.Draw(fg), S, (255, 255, 255, 255), 0.42)
fg.save("assets/icon/icon_foreground.png")
# splash logo: white cross on transparent (for green bg) and green for dark
sp = Image.new("RGBA", (S, S), (0, 0, 0, 0))
cross(ImageDraw.Draw(sp), S, (255, 255, 255, 255), 0.5)
sp.save("assets/icon/splash.png")
