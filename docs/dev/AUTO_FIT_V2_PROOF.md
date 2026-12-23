# Auto Fit v2 renderer proof

Status: **phase 1 proof passed** on the required Godot `4.4` renderer matrix. Production work remains subject to phase review.

## Environment and result

Godot `4.4-stable (official)`, NVIDIA GeForce RTX 5070 Ti Laptop GPU, driver `621.14`. Runs used the disposable `.gantry/auto-fit-proof-r1/project`, isolated `APPDATA` and `LOCALAPPDATA`, and a real GPU session.

| Renderer | Driver | Snap | Exit | Runner summary |
|---|---|---:|---:|---|
| Compatibility | OpenGL 3.3 | off | 0 | `FIT_PROOF SUMMARY fail=0` |
| Mobile | Vulkan | off | 0 | `FIT_PROOF SUMMARY fail=0` |
| Forward+ | Vulkan | off | 0 | `FIT_PROOF SUMMARY fail=0` |
| Compatibility | OpenGL 3.3 | on | 0 | `FIT_PROOF SUMMARY fail=0` |
| Mobile | Vulkan | on | 0 | `FIT_PROOF SUMMARY fail=0` |
| Forward+ | Vulkan | on | 0 | `FIT_PROOF SUMMARY fail=0` |

Logs are `.gantry/auto-fit-proof-r1/r3-<renderer>.log` and `.gantry/auto-fit-proof-r1/r3-<renderer>-snap.log`. No `FAIL`, `ERROR:`, `SCRIPT ERROR`, or parse errors appeared. Earlier `r2-<renderer>[-snap].log`, `*-proof.log`, and `*-proof-snap.log` results are superseded; the `*-proof` runs tested the rejected `null` reset.

## Mapping

The proven mapping is the vertex-derived frame UV and derivative-based affine mapping in `AUTO_FIT_V2_reviewed.md:13-14`, implemented in `proof.gdshader:11,32-39`. No additional addressing mechanism is needed.

The proof shader uses two `vec4` instance uniforms, out of the documented 16 instance-uniform slots. It evaluates derivatives before branches and forwards affine values through the nested tap helper. The tolerance is `0.02` per channel.

- Every visible pixel passed for the plain texture under all flips, padded/cropped equivalence, all six sheet cells, animation frames, atlas layouts and zero-size atlas region.
- Animated atlas checks include centered drawing, an offset, all flips, three margin and trimming layouts, and a non-identity fit rectangle. A raw-UV nested texture tap passed on every atlas pixel.
- The `90` degree rotated node at scale `(2,1)` passed every visible pixel. Source color and alpha passed across the full image.
- Shared-material scene reload retained distinct node values and material identity. Fractional centered offsets passed with snapping both off and on.

The centered atlas logical rectangle is `(21,22,8,8)`. Bounds below are `(x,y,width,height)` in flip order: none, vertical, horizontal, both. All are contained. No flipped-margin exclusion was observed for these cases.

| Margin `(x,y,w,h)` | Region size | None | Vertical | Horizontal | Both |
|---|---|---|---|---|---|
| `(1,1,4,4)` | `(4,4)` | `(22,23,4,4)` | `(22,25,4,4)` | `(24,23,4,4)` | `(24,25,4,4)` |
| `(0,2,3,5)` | `(5,3)` | `(21,24,5,3)` | `(21,25,5,3)` | `(24,24,5,3)` | `(24,25,5,3)` |
| `(3,0,5,3)` | `(3,5)` | `(24,22,3,5)` | `(24,25,3,5)` | `(23,22,3,5)` | `(23,25,3,5)` |

## Reset and persistence

No fit value is written as `null`. An untouched fitted node has no stored fit properties and its getters return the declared defaults. After nondefault values are cleared with default writes, both getters, all rendered pixels and both stored values match the declared defaults before and after save/reload. A nondefault prior frame and rectangle return exactly after simulated undo and reload.

For prior `null`, unrelated shader and Off shader materials without fit uniforms, a fresh node's getters return `null` and save no fit properties. After fitting, clearing and restoring each prior material by reference, getters return the declared defaults and save no fit properties. Reassigning the fitted material exposes the default-valued properties. A hidden nondefault value remains readable in memory but is not saved under those materials; after reload its getters return `null`, and reassigning the fitted material returns defaults.

## Reproduce on Windows

Run from the project root in a fresh PowerShell process. The script creates a uniquely named disposable project under `.gantry`, copies tracked project files plus the proof files, and uses separate `APPDATA` and `LOCALAPPDATA`. It changes only that copy's `project.godot` for the snap run. Use a real GPU session, not `--headless`, for the proof.

```powershell
$proofEngine = "$env:USERPROFILE/Downloads/Godot_v4.4-stable_win64.exe/Godot_v4.4-stable_win64_console.exe"
$proofRoot = Join-Path (Get-Location) ('.gantry/auto-fit-proof-' + [guid]::NewGuid().ToString('N'))
$proofProject = Join-Path $proofRoot 'project'
New-Item -ItemType Directory -Force $proofProject, "$proofRoot/data", "$proofRoot/local" | Out-Null
git checkout-index --all --prefix="$($proofProject.Replace('\','/'))/"
New-Item -ItemType Directory -Force "$proofProject/tests/fixtures/auto_fit" | Out-Null
Copy-Item tests/run_auto_fit_proof.gd "$proofProject/tests/"
Copy-Item tests/fixtures/auto_fit/proof.gdshader "$proofProject/tests/fixtures/auto_fit/"
$priorAppData = $env:APPDATA
$priorLocalAppData = $env:LOCALAPPDATA
try {
    $env:APPDATA = "$proofRoot/data"
    $env:LOCALAPPDATA = "$proofRoot/local"
    & $proofEngine --headless --path $proofProject --import *> "$proofRoot/import.log"
    foreach ($renderer in 'gl_compatibility', 'mobile', 'forward_plus') {
        & $proofEngine --path $proofProject --rendering-method $renderer -s res://tests/run_auto_fit_proof.gd *> "$proofRoot/$renderer.log"
        Write-Output "$renderer exit=$LASTEXITCODE"
    }
    Add-Content "$proofProject/project.godot" "`n[rendering]`n2d/snap/snap_2d_transforms_to_pixel=true`n"
    foreach ($renderer in 'gl_compatibility', 'mobile', 'forward_plus') {
        & $proofEngine --path $proofProject --rendering-method $renderer -s res://tests/run_auto_fit_proof.gd -- --snap *> "$proofRoot/$renderer-snap.log"
        Write-Output "$renderer snap exit=$LASTEXITCODE"
    }
} finally {
    $env:APPDATA = $priorAppData
    $env:LOCALAPPDATA = $priorLocalAppData
}
```

Inspect every log for `FAIL`, `ERROR:`, `SCRIPT ERROR`, and parse errors. Acceptance requires exit `0`, `FIT_PROOF SUMMARY fail=0`, no such errors, and the assertions described above.

## Phase 9 regression matrix

All runs used an isolated project and data directories on an NVIDIA GeForce
RTX 5070 Ti Laptop GPU. Compatibility used OpenGL; Mobile and Forward+ used
Vulkan. Godot versions were `4.4.stable.official.4c311cbee`,
`4.6.2.stable.official.71f334935` and `4.7.stable.official.5b4e0cb0f`.

Each pair passed the final export runner with `149 case(s)`, exit `0` and
maximum asserted per-channel delta `0.0078`. Each proof runner passed with
snap off and on, `FIT_PROOF SUMMARY fail=0` and exit `0`. Render, recipe
motion, tap probe, Disintegrate and Sprite Glow runners passed with exit `0`.
Disintegrate's maximum error was `0/255`; Sprite Glow passed its independent
`1/255` comparison and pooled benchmark on every pair.

The unit suite on each engine exited `0`: `GST tests: 56 file(s), 624 test
method(s), 0 failure(s)`. This includes the Phase 4 Auto/tap compile case
`test_nested_texel_taps_forward_fit`.

| Godot | Backend | Glow GST / reference median (µs) |
| --- | --- | --- |
| 4.4 | Compatibility | 636.0 / 769.0 |
| 4.4 | Mobile | 676.0 / 791.0 |
| 4.4 | Forward+ | 478.0 / 557.0 |
| 4.6.2 | Compatibility | 501.0 / 585.0 |
| 4.6.2 | Mobile | 475.0 / 552.0 |
| 4.6.2 | Forward+ | 472.5 / 552.0 |
| 4.7 | Compatibility | 498.0 / 576.0 |
| 4.7 | Mobile | 478.5 / 549.0 |
| 4.7 | Forward+ | 473.0 / 549.0 |

Commands used `godot --path <copy> --rendering-method <backend> -s
res://tests/<runner>.gd`. Glow additionally used `--disable-vsync
--resolution 320x200` and `-- --recipe sprite_glow`; Disintegrate used
`-- --recipe disintegrate`. Snap proof added `-- --snap`. Logs and exit codes
are in `.gantry/afv2p9-matrix/` and `.gantry/afv2p9-matrix-summary.log`.
The earlier 4.4 Forward+ export failure used the superseded linear-filter
comparison and is replaced by `export-final-forward_plus.log`.

## Phase 9 atlas edge observation

- Godot `4.4` Compatibility rendered an atlas region extending past its
  backing image with alpha `1.0000` inside and beyond the backing edge.
- Auto fit clipped its bounds to the backing image. The rendered edge pixels
  therefore extended beyond those bounds. Keep atlas regions inside the image.
- All nine engine/backend pairs showed the same `1.0000` alpha samples.
- The sheet/trimmed-atlas fixture uses nearest filtering for its `0.02`
  assertion. On Godot `4.6.2` Compatibility the nearest delta was `0.0000`;
  linear filtering produced `0.3765` for both fitted and unshaded controls.
