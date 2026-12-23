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
