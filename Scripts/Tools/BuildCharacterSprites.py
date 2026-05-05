from pathlib import Path
import json
import math

from PIL import Image, ImageDraw, ImageFilter


ROOT = Path(__file__).resolve().parents[2]
OUT_DIR = ROOT / "Assets" / "Generated" / "Characters"
SIZE = 96
SCALE = 4


def sc(v):
    if isinstance(v, tuple):
        return tuple(int(round(x * SCALE)) for x in v)
    return int(round(v * SCALE))


def points(items):
    return [sc(point) for point in items]


def new_canvas():
    return Image.new("RGBA", (SIZE * SCALE, SIZE * SCALE), (0, 0, 0, 0))


def draw_poly(draw, pts, fill, outline=(6, 8, 9, 230), width=2):
    draw.polygon(points(pts), fill=fill)
    draw.line(points(pts + [pts[0]]), fill=outline, width=sc(width), joint="curve")


def draw_ellipse(draw, box, fill, outline=(6, 8, 9, 220), width=2):
    draw.ellipse(sc(box), fill=fill, outline=outline, width=sc(width))


def add_soft_glow(image, center, radius, color):
    glow = Image.new("RGBA", image.size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(glow, "RGBA")
    cx, cy = sc(center)
    r = sc(radius)
    draw.ellipse((cx - r, cy - r, cx + r, cy + r), fill=color)
    glow = glow.filter(ImageFilter.GaussianBlur(sc(radius * 0.45)))
    image.alpha_composite(glow)


def save_sprite(image, path):
    image = image.resize((SIZE, SIZE), Image.Resampling.LANCZOS)
    image.save(path)


def draw_shadow(draw, y=72, w=48, h=10, alpha=96):
    draw.ellipse(sc((48 - w / 2, y - h / 2, 48 + w / 2, y + h / 2)), fill=(0, 0, 0, alpha))


def draw_slash(image, angle=0.0, color=(120, 220, 255, 120), radius=36):
    overlay = Image.new("RGBA", image.size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(overlay, "RGBA")
    cx, cy = sc((50, 45))
    for i in range(7):
        t = i / 6
        a = -0.85 + 1.7 * t + angle
        r = sc(radius + t * 8)
        x = cx + int(math.cos(a) * r)
        y = cy + int(math.sin(a) * r)
        if i == 0:
            prev = (x, y)
            continue
        draw.line((prev[0], prev[1], x, y), fill=color, width=sc(4))
        prev = (x, y)
    overlay = overlay.filter(ImageFilter.GaussianBlur(sc(0.35)))
    image.alpha_composite(overlay)


def draw_hero(state):
    image = new_canvas()
    draw = ImageDraw.Draw(image, "RGBA")
    if state in {"parry", "dash"}:
        add_soft_glow(image, (48, 50), 32, (50, 160, 220, 54))
    elif state in {"attack", "execution"}:
        add_soft_glow(image, (54, 46), 34, (230, 92, 42, 58))
    draw_shadow(draw, 72, 48, 10, 92)

    lean = 0
    if state == "run":
        lean = -3
    elif state == "dash":
        lean = 8
    elif state == "hurt":
        lean = -5

    cape = [(37 + lean, 38), (24 + lean, 56), (31 + lean, 77), (45 + lean, 68), (56 + lean, 76), (65 + lean, 58), (57 + lean, 39)]
    draw_poly(draw, cape, (16, 26, 42, 238), (4, 7, 10, 230), 2)
    draw_poly(draw, [(30 + lean, 61), (41 + lean, 59), (38 + lean, 78), (27 + lean, 77)], (18, 18, 22, 255), width=1.5)
    draw_poly(draw, [(56 + lean, 59), (67 + lean, 62), (70 + lean, 78), (58 + lean, 78)], (18, 18, 22, 255), width=1.5)
    draw_poly(draw, [(34 + lean, 38), (62 + lean, 37), (67 + lean, 56), (53 + lean, 69), (39 + lean, 68), (29 + lean, 55)], (38, 55, 56, 255), width=2)
    draw_poly(draw, [(40 + lean, 41), (58 + lean, 41), (60 + lean, 54), (49 + lean, 64), (38 + lean, 54)], (72, 94, 86, 245), width=1.5)
    draw_poly(draw, [(33 + lean, 37), (45 + lean, 33), (43 + lean, 44), (32 + lean, 45)], (134, 150, 136, 255), width=1.5)
    draw_poly(draw, [(55 + lean, 33), (68 + lean, 38), (68 + lean, 47), (56 + lean, 44)], (134, 150, 136, 255), width=1.5)
    draw_poly(draw, [(37 + lean, 55), (61 + lean, 55), (60 + lean, 61), (38 + lean, 61)], (42, 27, 17, 255), width=1.2)
    draw_ellipse(draw, (39 + lean, 20, 60 + lean, 39), (31, 38, 43, 255), width=2)
    draw_poly(draw, [(40 + lean, 29), (59 + lean, 29), (55 + lean, 39), (44 + lean, 39)], (13, 15, 17, 255), width=1.5)
    draw_ellipse(draw, (45 + lean, 32, 55 + lean, 42), (188, 146, 96, 255), width=1)
    draw.line(sc((47 + lean, 36, 53 + lean, 36)), fill=(88, 210, 220, 230), width=sc(1.3))

    grip = [(58 + lean, 46), (67 + lean, 42), (70 + lean, 47), (61 + lean, 53)]
    if state == "attack":
        grip = [(58 + lean, 43), (70 + lean, 43), (71 + lean, 49), (58 + lean, 50)]
    elif state == "parry":
        grip = [(57 + lean, 38), (65 + lean, 32), (70 + lean, 36), (62 + lean, 43)]
    elif state == "dash":
        grip = [(62 + lean, 47), (74 + lean, 47), (75 + lean, 53), (63 + lean, 54)]
        draw.line(sc((21, 52, 43, 48)), fill=(84, 188, 230, 88), width=sc(5))
    elif state == "execution":
        grip = [(58 + lean, 40), (68 + lean, 34), (72 + lean, 39), (62 + lean, 46)]
    draw_poly(draw, grip, (218, 156, 52, 255), width=1.2)
    draw_ellipse(draw, (59 + lean, 45, 67 + lean, 53), (188, 146, 96, 255), width=1)

    if state == "hurt":
        image = Image.blend(image, Image.new("RGBA", image.size, (120, 20, 20, 0)), 0.12)
    return image


def enemy_palette(kind):
    return {
        "melee": ((72, 22, 20, 255), (148, 45, 34, 255), (232, 92, 64, 255)),
        "ranged": ((22, 44, 68, 255), (50, 98, 132, 255), (90, 206, 232, 255)),
        "shield": ((42, 45, 52, 255), (108, 112, 124, 255), (236, 190, 84, 255)),
        "dasher": ((74, 18, 48, 255), (166, 42, 98, 255), (255, 98, 194, 255)),
        "boss": ((42, 16, 54, 255), (94, 34, 132, 255), (255, 70, 54, 255)),
    }[kind]


def draw_enemy(kind, state):
    image = new_canvas()
    draw = ImageDraw.Draw(image, "RGBA")
    dark, mid, accent = enemy_palette(kind)
    boss = kind == "boss"
    size = 1.34 if boss else 1.0
    if state in {"windup", "guard"}:
        add_soft_glow(image, (49, 48), 30 * size, (*accent[:3], 52))
    draw_shadow(draw, 73, 50 * size, 11 * size, 95 if not boss else 130)
    cx, cy = 48, 48
    if state == "hurt":
        cx -= 3
    if state == "windup":
        cy -= 2
    rag = [(cx - 12 * size, cy - 7 * size), (cx - 23 * size, cy + 13 * size), (cx - 8 * size, cy + 28 * size), (cx, cy + 18 * size), (cx + 8 * size, cy + 28 * size), (cx + 23 * size, cy + 13 * size), (cx + 12 * size, cy - 7 * size)]
    draw_poly(draw, rag, dark, width=2)
    torso = [(cx - 12 * size, cy - 12 * size), (cx + 13 * size, cy - 13 * size), (cx + 17 * size, cy + 5 * size), (cx + 6 * size, cy + 22 * size), (cx - 8 * size, cy + 21 * size), (cx - 17 * size, cy + 5 * size)]
    draw_poly(draw, torso, mid, width=2)
    draw_poly(draw, [(cx - 6 * size, cy - 6 * size), (cx + 7 * size, cy - 6 * size), (cx + 8 * size, cy + 6 * size), (cx, cy + 14 * size), (cx - 8 * size, cy + 6 * size)], (18, 18, 20, 230), width=1.2)
    draw_ellipse(draw, (cx - 9 * size, cy - 31 * size, cx + 10 * size, cy - 13 * size), dark, width=2)
    draw_poly(draw, [(cx - 8 * size, cy - 23 * size), (cx + 8 * size, cy - 23 * size), (cx + 6 * size, cy - 15 * size), (cx - 6 * size, cy - 15 * size)], (8, 9, 10, 255), width=1)
    eye_color = (255, 214, 68, 255) if state != "hurt" else (255, 72, 54, 255)
    draw.line(sc((cx - 5 * size, cy - 20 * size, cx - 1 * size, cy - 19 * size)), fill=eye_color, width=sc(1.8))
    draw.line(sc((cx + 2 * size, cy - 19 * size, cx + 6 * size, cy - 20 * size)), fill=eye_color, width=sc(1.8))

    if kind == "melee":
        draw_poly(draw, [(cx + 9, cy - 5), (cx + 36, cy - 16), (cx + 39, cy - 11), (cx + 13, cy + 2)], (190, 166, 132, 255), width=1.3)
    elif kind == "ranged":
        draw_poly(draw, [(cx + 14, cy - 24), (cx + 30, cy - 8), (cx + 25, cy + 18), (cx + 18, cy + 14), (cx + 22, cy - 6), (cx + 10, cy - 20)], (118, 68, 36, 255), width=1.2)
        draw.line(sc((cx + 14, cy - 22, cx + 25, cy - 5, cx + 21, cy + 16)), fill=(230, 220, 172, 220), width=sc(1.2))
        draw_poly(draw, [(cx - 20, cy - 5), (cx - 10, cy - 12), (cx - 6, cy + 12), (cx - 18, cy + 16)], (46, 28, 18, 255), width=1)
    elif kind == "shield":
        draw_poly(draw, [(cx - 28, cy - 14), (cx - 10, cy - 19), (cx - 6, cy + 5), (cx - 20, cy + 22), (cx - 33, cy + 5)], (126, 130, 138, 255), width=2)
        draw_poly(draw, [(cx - 27, cy - 10), (cx - 13, cy - 15), (cx - 10, cy + 4), (cx - 20, cy + 17), (cx - 29, cy + 4)], (62, 66, 76, 255), width=1.4)
        draw_ellipse(draw, (cx - 24, cy - 4, cx - 15, cy + 8), accent, width=1)
    elif kind == "dasher":
        draw_poly(draw, [(cx + 9, cy + 1), (cx + 40, cy + 1), (cx + 45, cy + 7), (cx + 12, cy + 9)], (216, 92, 176, 255), width=1.3)
        draw_poly(draw, [(cx - 8, cy - 15), (cx - 30, cy - 22), (cx - 25, cy - 12), (cx - 8, cy - 9)], accent, width=1.2)
        if state == "windup":
            draw.line(sc((cx - 28, cy + 5, cx - 48, cy + 8)), fill=(255, 66, 70, 100), width=sc(4))
    elif kind == "boss":
        draw_poly(draw, [(cx - 16 * size, cy - 30 * size), (cx - 36 * size, cy - 43 * size), (cx - 22 * size, cy - 24 * size), (cx + 22 * size, cy - 24 * size), (cx + 36 * size, cy - 43 * size), (cx + 16 * size, cy - 30 * size)], (170, 142, 96, 255), width=2)
        draw_ellipse(draw, (cx - 7 * size, cy - 8 * size, cx + 7 * size, cy + 10 * size), accent, width=1.5)
        draw_poly(draw, [(cx + 16 * size, cy - 12 * size), (cx + 50 * size, cy - 32 * size), (cx + 59 * size, cy - 24 * size), (cx + 23 * size, cy + 2 * size), (cx + 47 * size, cy - 44 * size), (cx + 76 * size, cy - 38 * size), (cx + 65 * size, cy - 15 * size)], (172, 162, 132, 255), width=1.6)
    if state == "hurt":
        add_soft_glow(image, (cx, cy), 22 * size, (255, 40, 30, 62))
    if state == "stagger":
        add_soft_glow(image, (cx, cy - 8), 28 * size, (255, 196, 42, 72))
    return image


def main():
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    manifest = {"player": [], "enemies": {}}
    for state in ["idle", "run", "attack", "parry", "dash", "hurt", "execution"]:
        filename = f"player_{state}.png"
        save_sprite(draw_hero(state), OUT_DIR / filename)
        manifest["player"].append(filename)
    for kind in ["melee", "ranged", "shield", "dasher", "boss"]:
        manifest["enemies"][kind] = []
        for state in ["idle", "move", "windup", "guard", "hurt", "stagger"]:
            filename = f"{kind}_{state}.png"
            save_sprite(draw_enemy(kind, state), OUT_DIR / filename)
            manifest["enemies"][kind].append(filename)
    (OUT_DIR / "sprites_manifest.json").write_text(json.dumps(manifest, indent=2), encoding="utf-8")


if __name__ == "__main__":
    main()
