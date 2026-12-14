"""Draws the 60x84 trading card sprites for the holo card video:
card.png (the holo card), card_left.png and card_right.png (the finale's
side cards), and card_x5.png, card.png at 5x for the plugin preview.

Run from the repo root: `python sandbox/video/holo_card/make_card.py`.
Frame, name bar, art window with a hero, text box and rarity pips. The
heroes are frame 0 of Time Elements characters by finalbossblues, read from
the Capsule Castle checkout (HEROES below); the FAQ allows commercial use
without redistributing the sprites, so the cards appear in videos only.
The frame and font are original.
"""

from pathlib import Path

from PIL import Image, ImageDraw

HERE = Path(__file__).parent
HEROES = HERE.parents[3] / "capsulecastle" / "art" / "characters" / "newheroes"
W, H = 60, 84
HERO_FRAME = 48

EDGE = (24, 20, 36, 255)
TRIM = (216, 168, 64, 255)
TRIM_DARK = (150, 104, 36, 255)
BODY = (58, 42, 92, 255)
BAR = (34, 26, 56, 255)
INK = (240, 232, 214, 255)
PANEL = (214, 204, 182, 255)
PANEL_INK = (92, 80, 70, 255)

# 3x5 glyphs, rows top to bottom, 1 = ink.
FONT = {
    "A": ["010", "101", "111", "101", "101"], "B": ["110", "101", "110", "101", "110"],
    "C": ["011", "100", "100", "100", "011"], "D": ["110", "101", "101", "101", "110"],
    "E": ["111", "100", "110", "100", "111"], "F": ["111", "100", "110", "100", "100"],
    "G": ["111", "100", "101", "101", "111"], "H": ["101", "101", "111", "101", "101"],
    "I": ["111", "010", "010", "010", "111"], "J": ["001", "001", "001", "101", "010"],
    "K": ["101", "101", "110", "101", "101"], "L": ["100", "100", "100", "100", "111"],
    "M": ["101", "111", "111", "101", "101"], "N": ["110", "101", "101", "101", "101"],
    "O": ["111", "101", "101", "101", "111"], "P": ["110", "101", "110", "100", "100"],
    "Q": ["010", "101", "101", "110", "011"], "R": ["110", "101", "110", "101", "101"],
    "S": ["111", "100", "111", "001", "111"], "T": ["111", "010", "010", "010", "010"],
    "U": ["101", "101", "101", "101", "111"], "V": ["101", "101", "101", "101", "010"],
    "W": ["101", "101", "111", "111", "101"], "X": ["101", "101", "010", "101", "101"],
    "Y": ["101", "101", "010", "010", "010"], "Z": ["111", "001", "010", "100", "111"],
    " ": ["000", "000", "000", "000", "000"],
}

# Output file, name bar text, hero sheet, sky top, sky low, ground, ground
# edge, rarity pips.
CARDS = [
    ("card.png", "FIRE DANCER", "FireDancerLegendary.png",
     (60, 28, 64), (232, 126, 76), (70, 40, 44), (120, 70, 60), 3),
    ("card_left.png", "ICE WIZARD", "IceWizardRare.png",
     (32, 60, 112), (150, 200, 232), (196, 212, 230), (236, 244, 250), 2),
    ("card_right.png", "NATURE STING", "NaturesFinalStingLegendary.png",
     (30, 70, 52), (150, 206, 140), (52, 84, 52), (90, 132, 76), 3),
]


def text(draw: ImageDraw.ImageDraw, x: int, y: int, word: str, color) -> None:
    for ch in word:
        for row, bits in enumerate(FONT[ch]):
            for col, bit in enumerate(bits):
                if bit == "1":
                    draw.point((x + col, y + row), fill=color)
        x += 4


def hero(sheet: str) -> Image.Image:
    frame = Image.open(HEROES / sheet).convert("RGBA").crop((0, 0, HERO_FRAME, HERO_FRAME))
    return frame.crop(frame.getbbox())


def draw_card(name: str, sheet: str, sky_top, sky_low, ground, ground_edge, pips: int) -> Image.Image:
    card = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(card)
    # Frame: dark edge with cut corners, gold trim, purple body.
    d.rectangle((1, 0, W - 2, H - 1), fill=EDGE)
    d.rectangle((0, 1, W - 1, H - 2), fill=EDGE)
    d.rectangle((2, 2, W - 3, H - 3), fill=TRIM)
    d.line((2, H - 3, W - 3, H - 3), fill=TRIM_DARK)
    d.line((W - 3, 2, W - 3, H - 3), fill=TRIM_DARK)
    d.rectangle((3, 3, W - 4, H - 4), fill=BODY)
    # Name bar.
    d.rectangle((5, 5, W - 6, 12), fill=BAR)
    text(d, 6, 6, name, INK)
    # Art window: trim, sky gradient, ground, hero standing on the ground.
    ax0, ay0, ax1, ay1 = 5, 14, W - 6, 56
    d.rectangle((ax0 - 1, ay0 - 1, ax1 + 1, ay1 + 1), fill=TRIM)
    for y in range(ay0, ay1 + 1):
        k = (y - ay0) / (ay1 - ay0)
        color = tuple(int(sky_top[i] + (sky_low[i] - sky_top[i]) * k) for i in range(3)) + (255,)
        d.line((ax0, y, ax1, y), fill=color)
    d.rectangle((ax0, ay1 - 8, ax1, ay1), fill=ground + (255,))
    d.line((ax0, ay1 - 8, ax1, ay1 - 8), fill=ground_edge + (255,))
    figure = hero(sheet)
    card.alpha_composite(figure, ((ax0 + ax1 + 1) // 2 - figure.width // 2, ay1 - 3 - figure.height))
    # Text box: placeholder ability text.
    d.rectangle((5, 59, W - 6, 75), fill=PANEL)
    for y, length in ((62, 38), (66, 44), (70, 30)):
        d.line((8, y, 8 + length, y), fill=PANEL_INK)
    # Rarity pips, centered.
    for i in range(pips):
        x = W // 2 - (pips * 5 - 2) // 2 + i * 5
        d.rectangle((x, 78, x + 2, 80), fill=TRIM)
    return card


def main() -> None:
    for filename, name, sheet, sky_top, sky_low, ground, ground_edge, pips in CARDS:
        card = draw_card(name, sheet, sky_top, sky_low, ground, ground_edge, pips)
        card.save(HERE / filename)
        print("wrote", HERE / filename)
        if filename == "card.png":
            # The plugin preview draws its image with linear filtering; a
            # 5x nearest-neighbor copy keeps the pixel edges sharp there.
            card.resize((W * 5, H * 5), Image.NEAREST).save(HERE / "card_x5.png")
            print("wrote", HERE / "card_x5.png")


if __name__ == "__main__":
    main()
