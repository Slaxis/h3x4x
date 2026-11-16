# WorldgenStep — base class for a worldgen transformation. Subclasses extend
# this with `class_name X` and override `apply()`.
#
# Each step mutates `hexmap` in place. `ctx` is a Dictionary the runner
# threads through every step, carrying the current step's config. `rng` is
# seeded from the attempt (`seed_base + attempt`).
@abstract
class_name WorldgenStep
extends RefCounted

# Subclasses declare their config schema as `const PARAMS = {...}`:
#   {
#     "param_name": {
#       "type": "int" | "float" | "string" | "array" | "dict",
#       "default": <value>,
#     }
#   }
# The base class does NOT declare PARAMS: GDScript can't override a const in
# a subclass, so the schema is read by reflection in `_schema()`.

# The step's entry point: every step writes its own.
@abstract func apply(hexmap: HexMap, ctx: Dictionary, rng: RandomNumberGenerator) -> void

func _config(ctx: Dictionary) -> Dictionary:
	return ctx.get("step_config", {})

# Reads a param from the step's config, then from the top of the template when
# the step declares it (J155), then from the `PARAMS` default, then `fallback`.
func _param(ctx: Dictionary, key: String, fallback: Variant = null) -> Variant:
	var cfg: Dictionary = _config(ctx)
	if cfg.has(key):
		return cfg[key]
	var schema: Dictionary = _schema()
	if schema.has(key):
		var template: Dictionary = ctx.get("template", {})
		if template.has(key):
			return template[key]
		var entry: Dictionary = schema[key]
		if entry.has("default"):
			return entry["default"]
	return fallback

func _schema() -> Dictionary:
	var script: Script = get_script() as Script
	if script == null:
		return {}
	var constants: Dictionary = script.get_script_constant_map()
	var raw: Variant = constants.get("PARAMS", {})
	if raw is Dictionary:
		return raw
	return {}
