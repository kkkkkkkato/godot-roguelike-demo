from pathlib import Path
import math

from PIL import Image, ImageDraw, ImageFilter


ROOT = Path(__file__).resolve().parents[2]
OUT_DIR = ROOT / "Assets" / "Generated" / "CombatUI"


def make_canvas(size: int) -> Image.Image:
    return Image.new("RGBA", (size, size), (0, 0, 0, 0))


def glow(size: int, center: tuple[float, float], radius: float, color: tuple[int, int, int, int]) -> Image.Image:
    image = make_canvas(size)
    draw = ImageDraw.Draw(image, "RGBA")
    cx, cy = center
    draw.ellipse((cx - radius, cy - radius, cx + radius, cy + radius), fill=color)
    return image.filter(ImageFilter.GaussianBlur(radius * 0.38))


def draw_ring(name: str, color: tuple[int, int, int, int], size: int = 128, radius: int = 38, width: int = 7) -> None:
    image = glow(size, (size / 2, size / 2), radius * 1.15, (color[0], color[1], color[2], 42))
    draw = ImageDraw.Draw(image, "RGBA")
    c = size / 2
    draw.ellipse((c - radius, c - radius, c + radius, c + radius), outline=color, width=width)
    draw.ellipse((c - radius + width * 1.8, c - radius + width * 1.8, c + radius - width * 1.8, c + radius - width * 1.8), outline=(255, 255, 255, min(color[3], 120)), width=max(1, width // 3))
    image.save(OUT_DIR / f"{name}.png")


def draw_starburst(name: str, color: tuple[int, int, int, int], size: int = 128, points: int = 14) -> None:
    image = glow(size, (size / 2, size / 2), 34, (color[0], color[1], color[2], 52))
    draw = ImageDraw.Draw(image, "RGBA")
    c = size / 2
    for index in range(points):
        angle = math.tau * index / points
        length = 45 if index % 2 == 0 else 28
        x = c + math.cos(angle) * length
        y = c + math.sin(angle) * length
        draw.line((c, c, x, y), fill=color, width=5 if index % 2 == 0 else 3)
    draw.ellipse((c - 12, c - 12, c + 12, c + 12), fill=(255, 255, 255, min(color[3], 170)))
    image.save(OUT_DIR / f"{name}.png")


def draw_slash(name: str, color: tuple[int, int, int, int], size: int = 160) -> None:
    image = make_canvas(size)
    draw = ImageDraw.Draw(image, "RGBA")
    c = size / 2
    pts = []
    for i in range(22):
        t = i / 21
        angle = -0.9 + t * 1.8
        radius = 36 + t * 54
        pts.append((c + math.cos(angle) * radius, c + math.sin(angle) * radius * 0.72))
    for width, alpha in [(18, 38), (10, 92), (4, color[3])]:
        draw.line(pts, fill=(color[0], color[1], color[2], alpha), width=width, joint="curve")
    draw.line(pts, fill=(255, 255, 255, 148), width=2, joint="curve")
    image = image.filter(ImageFilter.GaussianBlur(0.25))
    image.save(OUT_DIR / f"{name}.png")


def draw_warning_cone() -> None:
    size = 160
    image = make_canvas(size)
    draw = ImageDraw.Draw(image, "RGBA")
    c = size / 2
    points = [(c - 18, c - 10), (size - 14, c), (c - 18, c + 10), (c - 4, c)]
    draw.polygon(points, fill=(255, 20, 24, 86))
    draw.line(points + [points[0]], fill=(255, 44, 34, 210), width=4)
    draw.line((c - 10, c, size - 22, c), fill=(255, 238, 212, 140), width=2)
    image = Image.alpha_composite(glow(size, (c + 30, c), 45, (255, 0, 0, 42)), image)
    image.save(OUT_DIR / "fx_red_warning_cone.png")


def icon_base() -> tuple[Image.Image, ImageDraw.ImageDraw]:
    size = 48
    image = make_canvas(size)
    draw = ImageDraw.Draw(image, "RGBA")
    draw.rounded_rectangle((5, 5, 43, 43), radius=10, fill=(14, 17, 20, 225), outline=(255, 255, 255, 28), width=1)
    return image, draw


def save_icon(name: str, draw_func) -> None:
    image, draw = icon_base()
    draw_func(draw)
    image.save(OUT_DIR / f"icon_{name}.png")


def polygon_points(cx, cy, radius, count, rotation=-math.pi / 2):
    return [(cx + math.cos(rotation + math.tau * i / count) * radius, cy + math.sin(rotation + math.tau * i / count) * radius) for i in range(count)]


def build_icons() -> None:
    save_icon("coin", lambda d: (
        d.ellipse((13, 13, 35, 35), fill=(226, 174, 48, 255), outline=(255, 236, 126, 255), width=3),
        d.ellipse((19, 19, 29, 29), outline=(104, 70, 20, 180), width=2)
    ))
    save_icon("key", lambda d: (
        d.ellipse((10, 17, 23, 30), outline=(246, 210, 82, 255), width=4),
        d.line((22, 24, 38, 24), fill=(246, 210, 82, 255), width=5),
        d.line((33, 24, 33, 32), fill=(246, 210, 82, 255), width=3),
        d.line((38, 24, 38, 30), fill=(246, 210, 82, 255), width=3)
    ))
    save_icon("hp", lambda d: d.polygon([(24, 36), (11, 24), (12, 15), (20, 13), (24, 18), (28, 13), (36, 15), (37, 24)], fill=(228, 46, 44, 255), outline=(255, 150, 132, 255)))
    save_icon("heat", lambda d: (
        d.polygon([(24, 38), (14, 28), (18, 18), (23, 9), (28, 20), (33, 16), (35, 27)], fill=(255, 96, 24, 255)),
        d.polygon([(24, 35), (19, 28), (24, 18), (30, 29)], fill=(255, 208, 74, 255))
    ))
    save_icon("weapon", lambda d: (
        d.polygon([(16, 35), (32, 11), (37, 13), (20, 38)], fill=(198, 224, 232, 255), outline=(255, 255, 255, 180)),
        d.line((13, 31, 24, 39), fill=(224, 172, 62, 255), width=4)
    ))
    room_specs = {
        "battle": ((180, 190, 198, 255), lambda d: d.polygon(polygon_points(24, 24, 14, 6), fill=(96, 110, 120, 255), outline=(220, 232, 240, 180))),
        "treasure": ((242, 184, 54, 255), lambda d: d.rounded_rectangle((13, 17, 35, 34), radius=3, fill=(155, 96, 28, 255), outline=(244, 190, 64, 255), width=3)),
        "shop": ((70, 190, 224, 255), lambda d: d.polygon([(13, 34), (35, 34), (35, 20), (31, 14), (17, 14), (13, 20)], fill=(42, 92, 112, 255), outline=(94, 214, 240, 255))),
        "curse": ((226, 42, 72, 255), lambda d: d.polygon([(24, 10), (37, 24), (24, 38), (11, 24)], fill=(92, 16, 34, 255), outline=(238, 54, 84, 255), width=3)),
        "elite": ((178, 104, 234, 255), lambda d: d.polygon(polygon_points(24, 24, 15, 5), fill=(78, 46, 112, 255), outline=(196, 132, 244, 255), width=3)),
        "boss": ((244, 64, 48, 255), lambda d: d.polygon([(12, 35), (15, 15), (23, 25), (31, 15), (36, 35)], fill=(100, 22, 24, 255), outline=(250, 72, 54, 255), width=3)),
    }
    for name, (_, func) in room_specs.items():
        save_icon(f"room_{name}", func)
    save_icon("reward_card", lambda d: d.rounded_rectangle((15, 10, 33, 38), radius=3, fill=(34, 88, 112, 255), outline=(80, 206, 234, 255), width=3))
    save_icon("reward_passive", lambda d: d.ellipse((13, 13, 35, 35), fill=(56, 116, 70, 255), outline=(114, 220, 126, 255), width=3))
    save_icon("reward_curse", lambda d: d.polygon([(24, 10), (36, 20), (31, 37), (17, 37), (12, 20)], fill=(96, 18, 38, 255), outline=(238, 52, 86, 255), width=3))


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    draw_ring("fx_hit_ring", (120, 230, 255, 210), radius=32, width=6)
    draw_starburst("fx_hit_spark", (132, 232, 255, 220), points=12)
    draw_starburst("fx_crit_burst", (255, 212, 58, 240), points=18)
    draw_ring("fx_parry_ring", (255, 220, 46, 235), radius=42, width=8)
    draw_ring("fx_dodge_ring", (68, 210, 255, 215), radius=36, width=6)
    draw_ring("fx_execution_ring", (255, 72, 32, 235), radius=46, width=9)
    draw_slash("fx_execution_slash", (255, 76, 36, 230))
    draw_slash("fx_crit_slash", (255, 224, 68, 220))
    draw_warning_cone()
    build_icons()


if __name__ == "__main__":
    main()
