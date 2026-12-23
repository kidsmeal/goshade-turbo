@tool
class_name GSTStack
extends Resource

## The saved unit of work: an ordered layer stack plus output wiring.

enum CoordSpace {
	UV,
	SCREEN_UV,
	LOCAL,
}

enum FitMode { OFF, AUTO, MANUAL }

@export var fit_mode: FitMode = FitMode.OFF
@export var fit_rect: Rect2 = Rect2(0, 0, 1, 1)
@export var coord_space: CoordSpace = CoordSpace.UV
## Order is stack order. Index 0 is bottom.
@export var layers: Array[GSTLayer] = []
## Color-kind layer id.
@export var output_color: StringName = &""
## Field-kind layer id, or the literal "texture" / "color_alpha" / "none".
## Default &"" means unset: codegen resolves it to "texture" when the stack
## has a "source/texture" layer, else "none". &"none" is a
## distinct, explicit choice, always 1.0 regardless of texture layers.
@export var output_alpha: StringName = &""
## Monotonic. Never reused across add/delete/add.
@export var next_id: int = 0
