# ROADMAP

The committed, ordered lane between IDEAS.md (someday, unsorted) and NOW.md (the one active thread). It holds what you have decided to do and roughly in what order, before any of it becomes the live cursor.

One cursor still rules: this file orders many intents, NOW.md points at exactly one. The roadmap is the order, not a second active thread. Add to it with `/claudhd:roadmap <intent>`; activation stays one-at-a-time through triage and NOW.md.

Every item in Next/Later/Shipped/Non-goals carries a stable, generated `r-MMDD-N` id, rendered beside its text (design section 4) - never typed from memory, never reused, checkbox or plain-bullet wording alike. Ids are backfilled onto any id-less line in those sections during init/reconcile without touching its wording (the placeholder lines below are deliberately id-less until that backfill runs, so they never carry a stale example date). `## Now` is not an item list - it is the live cursor's pointer, so its bullet is left untouched no matter what it says. The active thread declares its parent with NOW.md's `from: <id>` link, so unplanned work and stale commitments are both mechanically checkable.

## Now

The intent the active thread is currently serving (usually one, sometimes none). NOW.md holds the actual step-by-step; this is just the roadmap's pointer at what is live - it echoes whichever item below is active (same id, no id of its own), or says nothing is in flight.

- nothing in flight: v0.2 and field taps shipped; next intent not chosen

## Next

Committed and ordered, on-deck after Now. Each is a real intent you mean to build, not a someday-maybe. Carry a one-line "done" so it is ready to activate when its turn comes, not re-litigated.

- [ ] Release v0.2.3 with field taps, before any v0.3 code - done: v0.2.3 tag and zip published on GitHub `r-1214-2`
- [ ] GoShade Turbo v0.3 - export matches preview on a real node, material export plus Apply, display names and thumbnails, exposed param names, source coord blocks, game-effect recipes - done: `docs/dev/V0_3_DESIGN.md` release checklist all ticked `r-1214-1`

## Later

Committed but not soon. Things you know you will do, just not next. Promote to Next when they get close.

- [ ] Layer groups and duplicate with dependencies (out of v0.3, grill 2026-12-14) - done: needs its own design pass against decision 34 `r-1214-3`

## Shipped

Delivered, newest first. Move an intent here when its work lands, with a one-line note of what shipped.

- Field taps: neighbor-sampling filters read generated layers (`docs/dev/FIELD_TAPS_reviewed.md`), 13 phases `1413200`..`e609ad8`, 2026-12-12; unreleased, ships in the next release `r-1213-1`
- GoShade Turbo v0.2 - one schema bump carrying layer ops (duplicate, rename, bypass), texture param plus `source/image`, param links (base plus amount, decisions 29 and 30), user recipes folder (`custom` layer moved to its own round 2026-09-29) - done: `docs/dev/V0_2_DESIGN.md` release checklist all ticked - shipped: decisions 23-30 and 33-35 on 2026-10-11, released v0.2.0 2026-12-08, v0.2.2 2026-12-09 `r-0916-1`
- GoShade Turbo v0.1 - release checklist in `docs/dev/DESIGN.md` all ticked 2026-09-20; tag v0.1.0 at 85c2762 (draft, never published); first published release v0.1.1 at 3dc4f29 with goshade_turbo-0.1.1.zip, 2026-09-24 `r-0907-1`
- Fix the 20 pre-existing `tests/run_codegen_tests.gd` unit failures (`generative/clock` shader compile error plus library-index counts); overruled out of shader tabs phase 8 review round 1 as plan-external baseline - done: `GST tests: 21 file(s), 145 test method(s), 0 failure(s)` on 4.4, 4.6.2, 4.7 (2026-09-15); `run_render_checks: PASS, 81 stack(s) checked` on 4.4 Compatibility; see `docs/dev/EDITOR_SMOKE.md` "Unit failures fixed 2026-09-15" `r-0914-1`

## Non-goals (decided, not "later")

Directions you have deliberately chosen not to take, each with the one-line why, so they stop coming back as ideas.

- Free-form node graph: the stack shape is locked to a linear, typed, downward-referencing list of whole-function layers; no free-form wiring, forward references, inline expression node or canvas - why: converges on Godot VisualShader with a worse skin and loses the stack's canonical order, one-line header, valid-by-construction slots and randomize; owner VisualShader trial 2026-09-21 recorded in `docs/dev/V0_2_DESIGN.md` decision 34 `r-0921-1`
