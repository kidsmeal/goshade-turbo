"""Cuts video 1 (holo card) into one 1080x1920 30 fps mp4 for TikTok and Shorts.

Run from the repo root after recording the frames:
  godot --path . --rendering-driver opengl3 -s res://sandbox/video/record_frames.gd -- res://sandbox/video/holo_card/holo_card_loop.tscn <frames>/hook
  godot --path . --rendering-driver opengl3 -s res://sandbox/video/record_frames.gd -- res://sandbox/video/holo_card/card_finale.tscn <frames>/finale
  godot --path . --rendering-driver opengl3 -s res://sandbox/video/record_frames.gd -- res://sandbox/video/holo_card/end_card.tscn <frames>/end
  python sandbox/video/holo_card/record_editor.py <editor>
  python sandbox/video/holo_card/assemble.py --frames <frames> --editor <editor> --out video_01.mp4

Segments, in order: chaos (editor frames from record_editor.py, recipes
opened and randomized, under 1 s), hook, build (editor frames, 2x),
finale, end card. Editor frames go through a 9:16 camera that zooms on the control
each frame acts on (focus.json from editor_driver.gd), punches in and shakes
on every new action, and splits the screen during slider drags: Preview on
top, the dragged row below. Text overlays and the end card are drawn here
with Zen Dots; the end card is its own scene.
"""

import argparse
import json
import random
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
ZEN = ROOT / "sandbox" / "logo" / "fonts" / "ZenDots-Regular.ttf"
W, H = 1080, 1920
FPS = 30
BG = (20, 20, 24)
INK = (232, 232, 238)
LINK = (60, 156, 162)
# TikTok draws its buttons on the right edge and the caption over the
# bottom fifth; overlay text stays above y = 1400 and inside x 80..900.
TEXT_Y = 230

HOOK_SECONDS = 2.2
# card_finale.tscn and end_card.tscn cycles; their last frames carry the
# white flash between them.
FINALE_SECONDS = 3.6
FINALE_TEXT_FROM = 0.42
END_SECONDS = 2.4
# Editor frames kept: every CHAOS_STEP-th non-blank chaos frame, every
# BUILD_STEP-th build frame.
CHAOS_STEP = 1
# Chaos: the first CHAOS_FRAMES kept frames; the camera holds CHAOS_HOLD
# frames per cut (one recipe state per cut), pushing in slightly, and
# shakes CHAOS_SHAKE_PX on the cut frame only.
CHAOS_FRAMES = 30
CHAOS_HOLD = 2
CHAOS_SHAKE_PX = 7.0
BUILD_STEP = 2


def font(size: int) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(str(ZEN), size)


def overlay(lines: list[tuple[str, int, tuple]], path: Path, y: int = TEXT_Y) -> None:
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    for text, size, color in lines:
        f = font(size)
        box = d.textbbox((0, 0), text, font=f, stroke_width=8)
        x = (W - (box[2] - box[0])) // 2 - box[0]
        d.text((x, y), text, font=f, fill=color, stroke_width=8, stroke_fill=(10, 10, 14))
        y += (box[3] - box[1]) + 24
    im.save(path)


def ffmpeg(*args: str) -> None:
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", *args], check=True)


ENCODE = ["-c:v", "libx264", "-preset", "slow", "-crf", "17", "-pix_fmt", "yuv420p", "-r", str(FPS)]


def frames_segment(frames: Path, seconds: float, text_png: Path | None, out: Path, text_from: float = 0.0) -> None:
    if text_png is None:
        ffmpeg("-framerate", str(FPS), "-i", str(frames / "f%04d.png"), "-t", str(seconds), *ENCODE, str(out))
        return
    ffmpeg("-framerate", str(FPS), "-i", str(frames / "f%04d.png"), "-i", str(text_png),
           "-filter_complex", f"[0][1]overlay=enable='gte(t,{text_from})'", "-t", str(seconds), *ENCODE, str(out))


def preview_is_blank(preview: Image.Image) -> bool:
    """True when the preview shows only the gray checker: the shader had not
    compiled when the frame was taken."""
    small = preview.convert("HSV").resize((64, 64))
    colored = sum(1 for h, sat, v in small.get_flattened_data() if sat > 50 or v > 235)
    return colored < 64 * 64 * 0.02


# Camera. Chaos: a new random window on the Preview every CHAOS_HOLD frames.
# Build: the Preview on the top half, a camera on the bottom half that
# follows the control in focus.json with FOLLOW per frame; "result" frames
# show the Preview full screen. Every new focus punches in by PUNCH and
# shakes for a few frames.
FOLLOW = 0.45
PUNCH = 0.8
SHAKE_PX = 14.0
SHAKE_DECAY = 0.6
SPLIT_GAP = 12


def control_target(focus: dict) -> tuple[float, float, float]:
    """Bottom-half camera target for a build frame: center and visible source
    height of a window with the bottom half's aspect."""
    x, y, w, h = focus["rect"]
    kind = focus.get("kind")
    if kind == "click":
        return x + w / 2 + 150.0, y + h / 2 + 90.0, 420.0
    if kind == "picker":
        return x + 300.0, y + 260.0, 520.0
    if kind == "list":
        return x + 250.0, y + 110.0, 380.0
    return x + w / 2, y + h / 2, (w + 60.0) * ((H - SPLIT_GAP) // 2) / W


def preview_target(layout: dict, full: bool) -> tuple[float, float, float]:
    px, py, pw, ph = layout["preview"]
    return px + pw / 2, py + ph / 2 - (40.0 if full else 70.0), ph * (1.2 if full else 1.05)


def chaos_target(rng: random.Random, layout: dict, n: int) -> tuple[float, float, float]:
    """The Preview at a random zoom and offset."""
    px, py, pw, ph = layout["preview"]
    return px + pw / 2 + rng.uniform(-50, 50), py + ph / 2 + rng.uniform(-50, 50), rng.uniform(560.0, 780.0)


def window(frame: Image.Image, cx: float, cy: float, vh: float, size: tuple[int, int]) -> Image.Image:
    """Crop a window of aspect size around (cx, cy), vh source pixels tall,
    padding outside the frame with BG, scaled to size."""
    vw = vh * size[0] / size[1]
    box = (int(cx - vw / 2), int(cy - vh / 2), int(cx + vw / 2), int(cy + vh / 2))
    canvas = Image.new("RGB", (box[2] - box[0], box[3] - box[1]), BG)
    inner = (max(box[0], 0), max(box[1], 0), min(box[2], frame.width), min(box[3], frame.height))
    if inner[2] > inner[0] and inner[3] > inner[1]:
        canvas.paste(frame.crop(inner), (inner[0] - box[0], inner[1] - box[1]))
    return canvas.resize(size, Image.BICUBIC)


def editor_frames(src: Path, layout: dict, step: int, chaos: bool, dst: Path) -> None:
    dst.mkdir()
    focus_log = json.loads((src / "focus.json").read_text())
    paths = sorted(src.glob("f*.png"))
    px, py, pw, ph = (int(v) for v in layout["preview"])
    rng = random.Random(11)
    kept = []
    for i, path in enumerate(paths):
        if chaos:
            frame = Image.open(path).convert("RGB")
            if preview_is_blank(frame.crop((px, py, px + pw, py + ph))):
                continue
        kept.append((path, focus_log[i] if i < len(focus_log) else {}))
    kept = kept[::step]
    if chaos:
        kept = kept[:CHAOS_FRAMES]
    half = (W, (H - SPLIT_GAP) // 2)
    cam = None
    shake = 0.0
    punch = 1.0
    last_key = None
    for n, (path, focus) in enumerate(kept):
        frame = Image.open(path).convert("RGB")
        key = (focus.get("kind"), tuple(focus.get("rect", [])))
        changed = key != last_key
        last_key = key
        if chaos:
            hold = n % CHAOS_HOLD
            if hold == 0:
                shot = chaos_target(rng, layout, n // CHAOS_HOLD)
                jx, jy = rng.uniform(-CHAOS_SHAKE_PX, CHAOS_SHAKE_PX), rng.uniform(-CHAOS_SHAKE_PX, CHAOS_SHAKE_PX)
            else:
                jx, jy = 0.0, 0.0
            cx, cy, vh = shot
            window(frame, cx + jx, cy + jy, vh * (1.0 - 0.04 * hold), (W, H)).save(dst / f"f{n:04d}.png")
            continue
        if changed:
            punch = PUNCH
            shake = SHAKE_PX
        jx, jy = rng.uniform(-shake, shake), rng.uniform(-shake, shake)
        if focus.get("kind", "result") == "result":
            # Result moments: the Preview alone, full screen.
            cx, cy, vh = preview_target(layout, True)
            window(frame, cx + jx, cy + jy, vh * punch, (W, H)).save(dst / f"f{n:04d}.png")
            cam = None
        else:
            target = control_target(focus)
            if cam is None:
                cam = list(target)
            cam = [c + (t - c) * FOLLOW for c, t in zip(cam, target)]
            out = Image.new("RGB", (W, H), BG)
            px, py, pv = preview_target(layout, False)
            out.paste(window(frame, px + jx * 0.5, py + jy * 0.5, pv * (1.0 - (1.0 - punch) * 0.5), half), (0, 0))
            out.paste(window(frame, cam[0] + jx, cam[1] + jy, cam[2] * punch, half), (0, half[1] + SPLIT_GAP))
            out.save(dst / f"f{n:04d}.png")
        punch += (1.0 - punch) * 0.5
        shake *= SHAKE_DECAY


def editor_segment(frames: Path, text_png: Path | None, out: Path) -> None:
    if text_png is None:
        ffmpeg("-framerate", str(FPS), "-i", str(frames / "f%04d.png"), *ENCODE, str(out))
    else:
        ffmpeg("-framerate", str(FPS), "-i", str(frames / "f%04d.png"), "-i", str(text_png),
               "-filter_complex", "[0][1]overlay", *ENCODE, str(out))


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--frames", required=True, type=Path, help="folder holding the hook/, finale/ and end/ frame sequences")
    ap.add_argument("--editor", required=True, type=Path, help="record_editor.py output folder")
    ap.add_argument("--out", required=True, type=Path)
    args = ap.parse_args()
    if shutil.which("ffmpeg") is None:
        raise SystemExit("ffmpeg not on PATH")
    layout = json.loads((args.editor / "layout.json").read_text())
    tmp = Path(tempfile.mkdtemp(prefix="video01_"))
    overlay([("Holo card shader", 64, INK), ("in Godot", 64, INK)], tmp / "t_hook.png")
    # On the seam between the Preview and the controls halves.
    overlay([("6 layers", 56, INK), ("no shader code", 56, LINK)], tmp / "t_build.png", y=(H - SPLIT_GAP) // 2 - 75)
    overlay([("Works on", 76, INK), ("any sprite", 76, LINK)], tmp / "t_finale.png", y=150)
    editor_frames(args.editor / "chaos", layout, CHAOS_STEP, True, tmp / "chaos")
    editor_frames(args.editor / "build", layout, BUILD_STEP, False, tmp / "build")
    parts = [tmp / f"p{i}.mp4" for i in range(5)]
    editor_segment(tmp / "chaos", None, parts[0])
    frames_segment(args.frames / "hook", HOOK_SECONDS, tmp / "t_hook.png", parts[1])
    editor_segment(tmp / "build", tmp / "t_build.png", parts[2])
    frames_segment(args.frames / "finale", FINALE_SECONDS, tmp / "t_finale.png", parts[3], FINALE_TEXT_FROM)
    frames_segment(args.frames / "end", END_SECONDS, None, parts[4])
    listing = tmp / "parts.txt"
    listing.write_text("".join(f"file '{p.as_posix()}'\n" for p in parts))
    # A silent stereo track: some upload paths reject video-only files.
    ffmpeg("-f", "concat", "-safe", "0", "-i", str(listing), "-f", "lavfi", "-i", "anullsrc=r=44100:cl=stereo",
           "-shortest", "-c:v", "copy", "-c:a", "aac", "-movflags", "+faststart", str(args.out))
    shutil.rmtree(tmp)
    print("wrote", args.out)


if __name__ == "__main__":
    main()
