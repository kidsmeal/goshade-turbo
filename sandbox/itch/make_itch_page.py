# Renders the itch.io page theme for GoShade Turbo into docs/media/itch/:
#   00 cover, 05/08 gifs: copied in so the folder holds every upload, numbered in page order
#   bg_tile.png        seamless dark tile with faint GOSHADE TURBO text (page background, tile)
#   header.png         logo on transparent, 960 wide (Edit theme > banner image)
#   card_*.png         920-wide body cards (itch body column with screenshots hidden)
#   cards_stacked.png  the cards joined with no gaps
# Headings: ZenDots (OFL, sandbox/logo/fonts/). Small text: Pillow's bundled
# default font. Recipe tiles: docs/media/recipes/, rendered by the plugin.
#   python sandbox/itch/make_itch_page.py
import os
import shutil
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "docs", "media", "itch")
os.makedirs(OUT, exist_ok=True)
ZEN = os.path.join(ROOT, "sandbox", "logo", "fonts", "ZenDots-Regular.ttf")
LOGO = os.path.join(ROOT, "sandbox", "logo", "goshade_turbo_logo.png")
TILES = os.path.join(ROOT, "docs", "media", "recipes")
SHOT = os.path.join(ROOT, "docs", "media", "store", "editor_sprite_holographic.png")

PAGE_BG = (20, 20, 24, 255)
PAGE_INK = (31, 31, 38, 255)
CARD_BG = (28, 28, 33, 255)       # same as the recipe tile background
TEAL = (60, 156, 162)             # sampled from the logo
BLUE = (0, 110, 196)
SHADOW = (5, 13, 31, 255)
INK = (232, 232, 238, 255)
DIM = (150, 150, 162, 255)
W = 920
PAD = 36

RECIPES = ["dissolve", "fire", "flame", "glow", "hologram", "metaball_portal", "outline",
           "sprite_foil", "sprite_holographic", "sprite_oil_slick", "sprite_opal", "sprite_pearl", "water"]


def zen(size):
    return ImageFont.truetype(ZEN, size)


def small(size):
    return ImageFont.load_default(size=size)


def gradient_text(text, font):
    """Text filled with a left-to-right TEAL->BLUE gradient, SHADOW offset 3 px."""
    l, t, r, b = font.getbbox(text)
    w, h = r - l + 3, b - t + 3
    mask = Image.new("L", (w, h), 0)
    ImageDraw.Draw(mask).text((-l, -t), text, font=font, fill=255)
    grad = Image.new("RGBA", (w, h))
    px = grad.load()
    for x in range(w):
        k = x / max(1, w - 1)
        c = tuple(round(TEAL[i] + (BLUE[i] - TEAL[i]) * k) for i in range(3))
        for y in range(h):
            px[x, y] = c + (255,)
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    shadow = Image.new("RGBA", (w, h), SHADOW)
    out.paste(shadow, (3, 3), mask)
    out.paste(grad, (0, 0), mask)
    return out


def card(h):
    return Image.new("RGBA", (W, h), CARD_BG)


def heading(im, text, y, size=40):
    g = gradient_text(text, zen(size))
    im.alpha_composite(g, ((W - g.width) // 2, y))
    return y + g.height


def text_lines(im, lines, x, y, size=24, gap=10, color=INK):
    d = ImageDraw.Draw(im)
    f = small(size)
    for line in lines:
        if isinstance(line, tuple):
            d.text((x, y), line[0], font=f, fill=line[1])
        else:
            d.text((x, y), line, font=f, fill=color)
        y += size + gap
    return y


def trim(im):
    """Crops a card to its lowest non-background row plus PAD."""
    bg = Image.new("RGBA", im.size, CARD_BG)
    from PIL import ImageChops
    # RGB: an RGBA getbbox reads the alpha band only, which is 0 everywhere here.
    box = ImageChops.difference(im, bg).convert("RGB").getbbox()
    return im.crop((0, 0, W, min(im.height, box[3] + PAD))) if box else im


def save(im, name):
    if "_card_" in name:
        im = trim(im)
    im.save(os.path.join(OUT, name))
    print("wrote", name, im.size)
    return im


def bg_tile():
    tw, th = 520, 96
    im = Image.new("RGBA", (tw, th), PAGE_BG)
    d = ImageDraw.Draw(im)
    f = zen(22)
    text = "GOSHADE TURBO"
    for row, (y, dx) in enumerate([(14, 0), (62, tw // 2)]):
        for x in (dx - tw, dx, dx + tw):
            d.text((x + 20, y), text, font=f, fill=PAGE_INK)
    return save(im, "01_bg_tile.png")


def header():
    logo = Image.open(LOGO).convert("RGBA")
    h = 150
    logo = logo.resize((round(logo.width * h / logo.height), h), Image.LANCZOS)
    im = Image.new("RGBA", (960, h + 30), (0, 0, 0, 0))
    im.alpha_composite(logo, ((960 - logo.width) // 2, 15))
    return save(im, "02_header.png")


def card_title():
    shot = Image.open(SHOT).convert("RGBA")
    sw = W - 2 * PAD
    shot = shot.resize((sw, round(shot.height * sw / shot.width)), Image.LANCZOS)
    im = card(PAD + 60 + 100 + shot.height + PAD)
    y = heading(im, "2D SHADER EDITOR", PAD)
    y = text_lines(im, ["A Godot 4.4+ editor plugin that builds canvas_item shaders from layers.",
                        "The export is a plain .gdshader file that any CanvasItem can use."],
                   PAD, y + 22, size=24)
    im.alpha_composite(shot, (PAD, y + 14))
    return save(im, "03_card_title.png")


def card_recipes():
    t, g, cols, label = 156, 14, 5, 30
    rows = (len(RECIPES) + cols - 1) // cols
    im = card(PAD + 60 + 24 + rows * (t + label + g) + PAD - g)
    y = heading(im, "13 RECIPES", PAD) + 24
    d = ImageDraw.Draw(im)
    f = small(20)
    x0 = (W - (cols * t + (cols - 1) * g)) // 2
    for i, name in enumerate(RECIPES):
        tile = Image.open(os.path.join(TILES, name + ".png")).convert("RGBA").resize((t, t), Image.LANCZOS)
        x = x0 + (i % cols) * (t + g)
        ty = y + (i // cols) * (t + label + g)
        im.alpha_composite(tile, (x, ty))
        tw = d.textlength(name, font=f)
        d.text((x + (t - tw) / 2, ty + t + 6), name, font=f, fill=DIM)
    return save(im, "04_card_recipes.png")


def card_how():
    steps = [("1", "Pick a recipe, or start from an empty stack."),
             ("2", "Select a layer and drag its sliders. The preview updates live."),
             ("3", "Connect layers through dropdowns. Fields and colors convert."),
             ("4", "Export one .gdshader. Reopening it restores every layer.")]
    im = card(PAD + 60 + 30 + len(steps) * 52 + PAD)
    y = heading(im, "HOW IT WORKS", PAD) + 30
    d = ImageDraw.Draw(im)
    for n, s in steps:
        g = gradient_text(n, zen(30))
        im.alpha_composite(g, (PAD + 20, y))
        d.text((PAD + 80, y + 4), s, font=small(26), fill=INK)
        y += 52
    return save(im, "06_card_how.png")


def card_library():
    rows = [("generative", "16", "noise, gradients, stripes, voronoi, cells, clock"),
            ("sdf", "11", "circle, box, star, polygon, ring, line, unions"),
            ("fieldops", "14", "remap, smoothstep, invert, ease, min, max, mix"),
            ("color", "13", "fill, gradient map, palette, blend modes, hue"),
            ("source", "3", "the sprite's texture, an image, the screen"),
            ("filter", "5", "blur, pixelate, dither, outline, color split")]
    im = card(PAD + 60 + 30 + len(rows) * 46 + PAD)
    y = heading(im, "62 FUNCTIONS", PAD) + 30
    d = ImageDraw.Draw(im)
    for name, n, ex in rows:
        d.text((PAD + 20, y), name, font=small(26), fill=INK)
        d.text((PAD + 190, y), n, font=small(26), fill=TEAL + (255,))
        d.text((PAD + 250, y + 2), ex, font=small(22), fill=DIM)
        y += 46
    return save(im, "07_card_library.png")


def card_new():
    lines = ["Right-click a layer to open the Layer menu.",
             "Link a float or int slider to a layer below it, so noise can drive a value.",
             "Texture params and an image source, set in the native Texture2D field.",
             "Save your own stacks as recipes; they list beside the bundled 13.",
             "The stack list highlights the layers that read the selected layer."]
    im = card(PAD + 60 + 30 + len(lines) * 44 + PAD)
    y = heading(im, "NEW IN 0.2", PAD) + 30
    text_lines(im, lines, PAD + 20, y, size=24, gap=20)
    return save(im, "09_card_new.png")


def card_zip():
    tree = [("addons/goshade_turbo/", INK),
            ("   plugin.cfg   plugin.gd", DIM),
            ("   recipes/        13 bundled recipes", DIM),
            ("   library/        62 function manifests", DIM),
            ("   ui/  codegen/  io/  model/", DIM),
            ("   README.md   LICENSE", DIM)]
    im = card(PAD + 60 + 30 + len(tree) * 40 + 20 + 3 * 40 + PAD)
    y = heading(im, "IN THE ZIP", PAD) + 30
    y = text_lines(im, tree, PAD + 20, y, size=24, gap=16)
    text_lines(im, [("Unzip into your project root.", INK),
                    ("Project Settings > Plugins > GoShade Turbo > Enable.", INK),
                    ("Godot 4.4 or later. Tested on 4.4, 4.6 and 4.7.", DIM)],
               PAD + 20, y + 20, size=24, gap=16)
    return save(im, "10_card_zip.png")


def card_license():
    lines = [("MIT license. Commercial use is allowed.", INK),
             ("The download is free and payment is optional.", INK),
             ("Source and issues: github.com/kidsmeal/goshade-turbo", TEAL + (255,)),
             ("Written by AI coding agents (Claude, Codex).", DIM),
             ("Hand-written exceptions are listed in the README.", DIM)]
    im = card(PAD + 60 + 30 + len(lines) * 42 + PAD)
    y = heading(im, "LICENSE", PAD) + 30
    text_lines(im, lines, PAD + 20, y, size=24, gap=18)
    return save(im, "11_card_license.png")


if __name__ == "__main__":
    bg_tile()
    header()
    cards = [card_title(), card_recipes(), card_how(), card_library(), card_new(), card_zip(), card_license()]
    stacked = Image.new("RGBA", (W, sum(c.height for c in cards)), CARD_BG)
    y = 0
    for c in cards:
        stacked.alpha_composite(c, (0, y))
        y += c.height
    save(stacked, "12_cards_stacked.png")
    for src, name in [(os.path.join(ROOT, "docs", "media", "tune_flame.gif"), "05_tune_flame.gif"),
                      (os.path.join(ROOT, "docs", "media", "vortex_portal.gif"), "08_vortex_portal.gif"),
                      (os.path.join(ROOT, "docs", "media", "store", "itch_cover_630x500.png"), "00_cover_630x500.png")]:
        shutil.copyfile(src, os.path.join(OUT, name))
        print("copied", name)
