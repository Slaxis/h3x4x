# WorldgenStep — base class for a worldgen transformation. Subclasses
# extend this with `class_name X` and override `apply()`. The class
# self-describes its parameter schema via `const PARAMS` so the runner
# can validate at instantiation time.
#
# Each step mutates `hexmap` in-place. `ctx` is a shared Dictionary the
# runner threads through every step (carries laser params, intermediate
# computed fields, the current step's own config dict). `rng` is seeded
# deterministically from the attempt seed (`seed_base + attempt`).
#
# See `docs/worldgen-v2.md` for the contract and step inventory.
class_name WorldgenStep
extends RefCounted

# Subclasses declare their config schema as `const PARAMS = {...}` on
# the subclass itself. Format:
#   {
#     "param_name": {
#       "type": "int" | "float" | "string" | "array" | "dict",
#       "default": <value>,
#       "required": bool (default false),
#       "range": [min, max] (optional, for numeric types),
#     }
#   }
# The base class does NOT declare PARAMS — GDScript can't override
# const in subclasses, so reading the schema goes through reflection
# via `_schema()`, which finds the constant on whichever script
# `get_script()` returns at the leaf level.

# The step's primary entry point. Override in subclasses.
func apply(_hexmap: HexMap, _ctx: Dictionary, _rng: RandomNumberGenerator) -> void:
	pass

# Returns this step's config dict from `ctx`, falling back to defaults
# declared in `PARAMS`. Subclasses use this to read params uniformly.
func _config(ctx: Dictionary) -> Dictionary:
	return ctx.get("step_config", {})

# Looks up a single param with type-checked default. Walks `PARAMS` for
# the type / default, falls back to `fallback` if neither the step
# config nor `PARAMS` carries the key.
func _param(ctx: Dictionary, key: String, fallback: Variant = null) -> Variant:
	var cfg: Dictionary = _config(ctx)
	if cfg.has(key):
		return cfg[key]
	var schema: Dictionary = _schema()
	if schema.has(key):
		var entry: Dictionary = schema[key]
		if entry.has("default"):
			return entry["default"]
	return fallback

# Returns true when this coord is in the currently active region — or
# when no region is active (a "global" step). Every step's loop over
# coords should call this so blueprints can scope the same step to
# different regions without the step needing to know about regions
# itself. See `docs/worldgen-v2.md §Region composition`.
func _in_scope(coord: Vector2i, ctx: Dictionary) -> bool:
	var region_cells: Dictionary = ctx.get("region_cells", {})
	return region_cells.is_empty() or region_cells.has(coord)

# Returns the active region's cell mask, or hexmap.coords iterated as a
# pseudo-mask if no region is active. Useful for steps that want to
# loop over their scope instead of testing each coord — saves the cost
# of iterating cells outside the region just to skip them.
func _scope_cells(hexmap: HexMap, ctx: Dictionary) -> Array:
	var region_cells: Dictionary = ctx.get("region_cells", {})
	if region_cells.is_empty():
		return hexmap.coords
	return region_cells.keys()

# Returns the static PARAMS const via reflection. Subclasses don't need
# to override this — they just declare `const PARAMS = {...}`.
func _schema() -> Dictionary:
	var script: Script = get_script() as Script
	if script == null:
		return {}
	var constants: Dictionary = script.get_script_constant_map()
	var raw: Variant = constants.get("PARAMS", {})
	if raw is Dictionary:
		return raw
	return {}
