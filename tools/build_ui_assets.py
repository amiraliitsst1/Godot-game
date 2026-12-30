#!/usr/bin/env python3
"""Draws all button, panel and icon textures of the UI (Pillow).
Run from the project root: python3 tools/build_ui_assets.py
"""
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

S = 4  # supersampling
OUT = "assets/ui"
WHITE = (255, 255, 255, 255)


def canvas(w, h):
    return Image.new("RGBA", (w * S, h * S), (0, 0, 0, 0))


def box(rect):
    return [v * S for v in rect]


def mask_round(size, rect, radius):
    m = Image.new("L", size, 0)
    ImageDraw.Draw(m).rounded_rectangle(box(rect), radius * S, fill=255)
    return m


def gradient(size, top, bottom):
    g = Image.new("RGBA", (1, size[1]))
    for y in range(size[1]):
        t = y / max(size[1] - 1, 1)
        g.putpixel((0, y), tuple(int(a + (b - a) * t) for a, b in zip(top, bottom)))
    return g.resize(size)


def paint(img, mask, fill):
    layer = Image.new("RGBA", img.size, (0, 0, 0, 0))
    layer.paste(fill if isinstance(fill, Image.Image) else Image.new("RGBA", img.size, fill), (0, 0), mask)
    img.alpha_composite(layer)


def glass(w, h, radius, top, bottom, rim, pressed=False, pad=8):
    """A raised glass button: drop shadow, body, rim and top highlight."""
    img = canvas(w, h)
    drop = 2 if pressed else 6
    shadow = mask_round(img.size, (pad, pad + drop, w - pad, h - pad + drop - 2), radius)
    shadow = shadow.filter(ImageFilter.GaussianBlur(3 * S))
    paint(img, shadow.point(lambda v: v * 0.55), (0, 0, 0, 255))
    rect = (pad, pad, w - pad, h - pad - 2)
    outer = mask_round(img.size, rect, radius)
    paint(img, outer, rim)
    inner_rect = (rect[0] + 2.5, rect[1] + 2.5, rect[2] - 2.5, rect[3] - 2.5)
    inner = mask_round(img.size, inner_rect, radius - 2.5)
    body = gradient(img.size, top, bottom)
    hole = Image.new("RGBA", img.size, (0, 0, 0, 0))
    img.paste(hole, (0, 0), inner)
    paint(img, inner, body)
    shine = mask_round(img.size, (rect[0] + 7, rect[1] + 5, rect[2] - 7, rect[1] + (h - 2 * pad) * 0.46), radius - 7)
    fade = gradient(img.size, (255, 255, 255, 255), (0, 0, 0, 255)).convert("L")
    fade = fade.point(lambda v: max(0, v * 2 - 255))
    paint(img, ImageChops.multiply(shine, fade).point(lambda v: v * (0.18 if pressed else 0.45)), WHITE)
    return img


def save(img, name):
    img.resize((img.width // S, img.height // S), Image.LANCZOS).save(f"{OUT}/{name}.png")


def shape(img, points, color=WHITE, dy=0):
    d = ImageDraw.Draw(img)
    d.polygon([(x * S, (y + dy + 3) * S) for x, y in points], fill=(0, 0, 0, 110))
    d.polygon([(x * S, (y + dy) * S) for x, y in points], fill=color)


def caption(img, center_x, baseline, text):
    font = ImageFont.truetype("assets/fonts/Vazirmatn-Bold.ttf", 24 * S, layout_engine=ImageFont.Layout.RAQM)
    ImageDraw.Draw(img).text((center_x * S, baseline * S), text, font=font, fill=WHITE, anchor="ms",
                             direction="rtl", language="fa")


def controls():
    dark, dark2 = (48, 62, 84, 190), (10, 15, 26, 205)
    rim = (200, 220, 245, 150)
    for pressed in (False, True):
        suffix = "_pressed" if pressed else ""
        top = (40, 170, 255, 235) if pressed else dark
        bottom = (8, 74, 160, 235) if pressed else dark2
        edge = (150, 230, 255, 255) if pressed else rim
        for name, flip in (("left", 1), ("right", -1)):
            img = glass(170, 170, 46, top, bottom, edge, pressed)
            chevron = [(101, 45), (60, 84), (101, 123), (116, 108), (90, 84), (116, 60)]
            shape(img, [(85 - flip * (85 - x) - flip * 3, y) for x, y in chevron], dy=2 if pressed else 0)
            save(img, f"btn_{name}{suffix}")

        # Gas: a tall green pedal with rubber grips.
        img = glass(132, 220, 34, (90, 255, 170, 240) if pressed else (40, 190, 120, 205),
                    (6, 120, 76, 240) if pressed else (6, 60, 48, 215),
                    (190, 255, 220, 255) if pressed else (120, 240, 180, 170), pressed)
        d = ImageDraw.Draw(img)
        for i in range(5):
            y = 44 + i * 25 + (2 if pressed else 0)
            d.rounded_rectangle(box((34, y, 98, y + 11)), 5 * S, fill=(235, 255, 244, 235))
        caption(img, 66, 193 + (2 if pressed else 0), "گاز")
        save(img, f"btn_accel{suffix}")

        # Brake: a wide red pedal.
        img = glass(170, 170, 40, (255, 110, 110, 240) if pressed else (210, 62, 68, 205),
                    (150, 14, 30, 240) if pressed else (78, 8, 22, 215),
                    (255, 205, 205, 255) if pressed else (255, 140, 140, 170), pressed)
        d = ImageDraw.Draw(img)
        for i in range(3):
            y = 46 + i * 29 + (2 if pressed else 0)
            d.rounded_rectangle(box((40, y, 130, y + 14)), 7 * S, fill=(255, 238, 238, 235))
        caption(img, 85, 146 + (2 if pressed else 0), "ترمز")
        save(img, f"btn_brake{suffix}")


def top_buttons():
    for name in ("pause", "gear"):
        img = glass(76, 76, 22, (50, 64, 88, 200), (10, 15, 26, 215), (200, 220, 245, 150))
        glyph = icon_canvas(name).resize((40 * S, 40 * S), Image.LANCZOS)
        img.alpha_composite(glyph, (18 * S, 17 * S))
        save(img, f"btn_{name}")


def icon_canvas(name):
    img = canvas(64, 64)
    d = ImageDraw.Draw(img)

    def rr(r, rad=3, fill=WHITE):
        d.rounded_rectangle(box(r), rad * S, fill=fill)

    def poly(p, fill=WHITE):
        d.polygon([(x * S, y * S) for x, y in p], fill=fill)

    def arrow(cx, up):
        k = 1 if up else -1
        poly([(cx, 32 - 26 * k), (cx - 13, 32 - 10 * k), (cx + 13, 32 - 10 * k)])
        rr((cx - 5, min(32 - 11 * k, 32 + 24 * k), cx + 5, max(32 - 11 * k, 32 + 24 * k)), 2)

    if name == "pause":
        rr((14, 8, 27, 56), 4)
        rr((37, 8, 50, 56), 4)
    elif name == "play":
        poly([(16, 8), (56, 32), (16, 56)])
    elif name == "gear":
        import math
        pts = []
        for i in range(8):
            for off, r in ((-0.26, 22), (-0.16, 30), (0.16, 30), (0.26, 22)):
                a = i * math.pi / 4 + off
                pts.append((32 + r * math.cos(a), 32 + r * math.sin(a)))
        poly(pts)
        d.ellipse(box((22, 22, 42, 42)), fill=(0, 0, 0, 0))
    elif name == "home":
        poly([(32, 6), (60, 32), (4, 32)])
        rr((13, 29, 51, 57), 3)
        rr((26, 40, 38, 57), 2, (0, 0, 0, 0))
    elif name == "one_way":
        arrow(17, True)
        arrow(47, True)
    elif name == "two_way":
        arrow(17, False)
        arrow(47, True)
    elif name == "check":
        d.line([(10 * S, 34 * S), (26 * S, 49 * S), (55 * S, 17 * S)], fill=WHITE, width=9 * S, joint="curve")
    return img


def panels():
    save(glass(128, 128, 30, (34, 47, 70, 244), (10, 15, 27, 248), (130, 175, 230, 130)), "panel")
    for name, top, bottom, rim in (
            ("blue", (56, 150, 245, 255), (16, 66, 150, 255), (165, 215, 255, 220)),
            ("orange", (255, 160, 60, 255), (178, 70, 12, 255), (255, 214, 160, 220)),
            ("dark", (66, 80, 106, 245), (24, 32, 50, 250), (170, 195, 230, 150))):
        save(glass(128, 96, 24, top, bottom, rim), f"ui_{name}")
        low = tuple(int(c * 0.72) for c in bottom[:3]) + (255,)
        save(glass(128, 96, 24, low, top, rim, True), f"ui_{name}_pressed")
    knob = canvas(52, 52)
    d = ImageDraw.Draw(knob)
    d.ellipse(box((2, 5, 50, 52)), fill=(0, 0, 0, 90))
    d.ellipse(box((2, 2, 50, 50)), fill=(235, 244, 255, 255))
    d.ellipse(box((15, 15, 37, 37)), fill=(32, 120, 230, 255))
    save(knob, "knob")


if __name__ == "__main__":
    controls()
    top_buttons()
    panels()
    for icon in ("play", "gear", "home", "one_way", "two_way", "check"):
        save(icon_canvas(icon), f"icon_{icon}")
