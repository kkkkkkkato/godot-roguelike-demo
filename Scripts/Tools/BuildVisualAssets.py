from pathlib import Path
import math
import random

from PIL import Image, ImageDraw, ImageEnhance, ImageFilter


ROOT = Path(__file__).resolve().parents[2]
OUT_DIR = ROOT / "Assets" / "Generated" / "VisualStyle"
KENNEY_TILES = ROOT / "Assets" / "External" / "KenneyTinyDungeon" / "source" / "Tiles"

ROOM_SIZE = (920, 520)
TILE_SIZE = 32


ROOM_TINTS = {
    "battle": (30, 33, 36),
    "elite": (34, 30, 42),
    "reward": (44, 38, 28),
    "support_reward": (40, 38, 30),
    "treasure": (48, 40, 26),
    "shop": (26, 38, 44),
    "curse": (44, 20, 28),
    "challenge": (36, 28, 46),
    "boss": (48, 22, 22),
}


def load_tile(index: int) -> Image.Image:
    tile = Image.open(KENNEY_TILES / f"tile_{index:04d}.png").convert("RGBA")
    return tile.resize((TILE_SIZE, TILE_SIZE), Image.Resampling.NEAREST)


def tint_image(image: Image.Image, tint: tuple[int, int, int], strength: float) -> Image.Image:
    base = image.convert("RGBA")
    overlay = Image.new("RGBA", base.size, (*tint, 255))
    return Image.blend(base, overlay, strength)


def make_room_floor(room_type: str) -> Image.Image:
    rng = random.Random(room_type)
    tint = ROOM_TINTS[room_type]
    w, h = ROOM_SIZE
    image = Image.new("RGBA", ROOM_SIZE, (0, 0, 0, 255))
    noise_small = Image.new("L", (max(w // 4, 1), max(h // 4, 1)))
    noise_pixels = noise_small.load()
    for y in range(noise_small.height):
        for x in range(noise_small.width):
            noise_pixels[x, y] = rng.randrange(78, 178)
    noise = noise_small.resize(ROOM_SIZE, Image.Resampling.BICUBIC).filter(ImageFilter.GaussianBlur(2.6))
    pixels = image.load()
    noise_data = noise.load()
    for y in range(h):
        vertical = y / max(h - 1, 1)
        for x in range(w):
            dx = (x - w * 0.5) / (w * 0.5)
            dy = (y - h * 0.5) / (h * 0.5)
            radial = min((dx * dx + dy * dy) ** 0.5, 1.25)
            n = (noise_data[x, y] - 128) / 128.0
            shade = 1.08 - radial * 0.34 + (0.5 - vertical) * 0.08 + n * 0.08
            r = max(4, min(255, int(tint[0] * shade)))
            g = max(4, min(255, int(tint[1] * shade)))
            b = max(4, min(255, int(tint[2] * shade)))
            pixels[x, y] = (r, g, b, 255)

    draw = ImageDraw.Draw(image, "RGBA")
    accent = {
        "battle": (112, 137, 160),
        "elite": (160, 110, 210),
        "reward": (220, 166, 72),
        "support_reward": (190, 160, 88),
        "treasure": (232, 176, 64),
        "shop": (80, 186, 218),
        "curse": (210, 36, 64),
        "challenge": (166, 104, 220),
        "boss": (228, 58, 42),
    }[room_type]
    platform = (78, 62, w - 78, h - 62)
    draw.rounded_rectangle(platform, radius=30, fill=(*tint, 42), outline=(*accent, 72), width=3)
    draw.rounded_rectangle((platform[0] + 18, platform[1] + 18, platform[2] - 18, platform[3] - 18), radius=22, outline=(255, 255, 255, 18), width=1)
    for _ in range(18):
        x = rng.randrange(96, w - 96)
        y = rng.randrange(86, h - 86)
        length = rng.randrange(42, 160)
        angle = rng.uniform(-0.55, 0.55) + (0.0 if rng.random() < 0.5 else 3.14)
        x2 = x + int(length * math.cos(angle))
        y2 = y + int(length * math.sin(angle))
        draw.line((x, y, x2, y2), fill=(0, 0, 0, rng.randrange(34, 72)), width=rng.choice([1, 1, 2]))
        if rng.random() < 0.5:
            draw.line((x, y - 1, x2, y2 - 1), fill=(255, 255, 255, rng.randrange(8, 18)), width=1)

    if room_type in ["curse", "boss"]:
        stain = (160, 16, 28, 36) if room_type == "boss" else (120, 10, 42, 40)
        for _ in range(8):
            x = rng.randrange(96, w - 96)
            y = rng.randrange(86, h - 86)
            draw.ellipse((x - 42, y - 14, x + 42, y + 14), fill=stain)
    elif room_type in ["reward", "support_reward", "treasure"]:
        for _ in range(18):
            x = rng.randrange(96, w - 96)
            y = rng.randrange(86, h - 86)
            draw.ellipse((x - 2, y - 2, x + 2, y + 2), fill=(230, 178, 72, 86))
    elif room_type == "shop":
        for _ in range(12):
            x = rng.randrange(96, w - 96)
            y = rng.randrange(86, h - 86)
            draw.line((x - 10, y, x + 10, y), fill=(76, 180, 210, 58), width=1)

    vignette = Image.new("L", ROOM_SIZE, 0)
    vdraw = ImageDraw.Draw(vignette)
    vdraw.rectangle((0, 0, w, h), fill=230)
    vignette = vignette.filter(ImageFilter.GaussianBlur(68))
    dark = Image.new("RGBA", ROOM_SIZE, (0, 0, 0, 82))
    image = Image.composite(image, Image.alpha_composite(image, dark), vignette)
    glow = Image.new("RGBA", ROOM_SIZE, (0, 0, 0, 0))
    gdraw = ImageDraw.Draw(glow, "RGBA")
    gdraw.ellipse((w * 0.2, h * 0.13, w * 0.8, h * 0.87), fill=(*accent, 20))
    glow = glow.filter(ImageFilter.GaussianBlur(42))
    image = Image.alpha_composite(image, glow)
    return image


def make_panel(path: Path, size: tuple[int, int], accent: tuple[int, int, int]) -> None:
    w, h = size
    image = Image.new("RGBA", size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(image, "RGBA")
    draw.rounded_rectangle((3, 3, w - 4, h - 4), radius=7, fill=(12, 13, 15, 225), outline=(15, 12, 10, 240), width=3)
    draw.rounded_rectangle((8, 8, w - 9, h - 9), radius=4, fill=(24, 25, 27, 206), outline=(*accent, 125), width=2)
    draw.line((12, 11, w - 13, 11), fill=(210, 170, 96, 70), width=1)
    draw.line((12, h - 12, w - 13, h - 12), fill=(0, 0, 0, 90), width=2)
    for x, y in [(10, 10), (w - 11, 10), (10, h - 11), (w - 11, h - 11)]:
        draw.rectangle((x - 3, y - 3, x + 3, y + 3), fill=(*accent, 190))
        draw.rectangle((x - 1, y - 1, x + 1, y + 1), fill=(245, 218, 150, 170))
    image.save(path)


def make_card_frame(path: Path, accent: tuple[int, int, int]) -> None:
    w, h = 176, 118
    image = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    draw = ImageDraw.Draw(image, "RGBA")
    draw.rounded_rectangle((3, 3, w - 4, h - 4), radius=6, fill=(14, 13, 12, 218), outline=(10, 8, 7, 245), width=3)
    draw.rounded_rectangle((10, 10, w - 11, h - 11), radius=4, fill=(28, 25, 22, 188), outline=(*accent, 185), width=2)
    draw.rectangle((20, 17, w - 21, 30), fill=(*accent, 48))
    draw.line((18, h - 23, w - 19, h - 23), fill=(*accent, 95), width=2)
    for x in [15, w - 16]:
        draw.polygon([(x, 9), (x + 6, 15), (x, 21), (x - 6, 15)], fill=(*accent, 210))
        draw.polygon([(x, h - 10), (x + 6, h - 16), (x, h - 22), (x - 6, h - 16)], fill=(*accent, 210))
    image.save(path)


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    for room_type in ROOM_TINTS:
        make_room_floor(room_type).save(OUT_DIR / f"floor_{room_type}.png")

    make_panel(OUT_DIR / "ui_panel_9slice.png", (96, 96), (139, 103, 58))
    make_panel(OUT_DIR / "boss_panel_9slice.png", (96, 96), (172, 43, 34))
    make_card_frame(OUT_DIR / "reward_frame_weapon.png", (196, 148, 68))
    make_card_frame(OUT_DIR / "reward_frame_card.png", (62, 153, 205))
    make_card_frame(OUT_DIR / "reward_frame_passive.png", (106, 171, 82))
    make_card_frame(OUT_DIR / "reward_frame_curse.png", (176, 36, 57))


if __name__ == "__main__":
    main()
