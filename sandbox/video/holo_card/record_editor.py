"""Records the editor frames for video 1 through editor_driver.gd.

Run from the repo root: `python sandbox/video/holo_card/record_editor.py <out dir>`.
Builds a throwaway project copy in <out dir>/project (plugin, card image,
editor_driver.gd as tests/gst_editor_smoke.gd), points APPDATA at
<out dir>/appdata so the user's editor settings and layout stay untouched,
turns on single window mode there so the picker draws inside the captured
frame, then opens the editor with GST_EDITOR_SMOKE set. Frames land in
<out dir>/chaos and <out dir>/build. The editor window shows on screen
while it runs.
"""

import os
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
HERE = Path(__file__).resolve().parent
GODOT = os.environ.get("GODOT", "godot")
SETTINGS = """[gd_resource type="EditorSettings" format=3]

[resource]
interface/editor/single_window_mode = true
"""


def main() -> None:
    out = Path(sys.argv[1]).resolve()
    project = out / "project"
    appdata = out / "appdata"
    for d in (project, appdata, out / "chaos", out / "build"):
        shutil.rmtree(d, ignore_errors=True)
    shutil.copytree(ROOT / "addons", project / "addons")
    shutil.copy2(ROOT / "project.godot", project / "project.godot")
    (project / "sandbox" / "video" / "holo_card").mkdir(parents=True)
    shutil.copy2(HERE / "card_x5.png", project / "sandbox" / "video" / "holo_card" / "card_x5.png")
    (project / "tests").mkdir()
    shutil.copy2(HERE / "editor_driver.gd", project / "tests" / "gst_editor_smoke.gd")
    (appdata / "Godot").mkdir(parents=True)
    for version in ("4.4", "4.6", "4.7"):
        (appdata / "Godot" / f"editor_settings-{version}.tres").write_text(SETTINGS)
    env = dict(os.environ, APPDATA=str(appdata))
    subprocess.run([GODOT, "--headless", "--path", str(project), "--import"], env=env, capture_output=True)
    env["GST_EDITOR_SMOKE"] = "video"
    env["GST_VIDEO_OUT"] = str(out).replace("\\", "/")
    result = subprocess.run([GODOT, "--editor", "--path", str(project)], env=env, capture_output=True, text=True, timeout=900)
    lines = [line for line in (result.stdout + result.stderr).splitlines() if "VIDEO" in line or "ERROR" in line or "SCRIPT" in line]
    print("\n".join(lines[:40]))
    for sub in ("chaos", "build"):
        print(sub, len(list((out / sub).glob("*.png"))), "frames")


if __name__ == "__main__":
    main()
