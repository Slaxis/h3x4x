# WorldgenCheck — base class for a worldgen invariant. Subclasses extend
# this with `class_name X` and override `passes()` + `failure_message()`.
# The runner executes ALL checks after the step pipeline finishes; if
# any fail, the runner retries with `seed_base + attempt`.
#
# Checks are read-only: they observe `hexmap` and `ctx` but never
# mutate. The `failure_message()` is the diagnostic shown to the
# blueprint author when the invariant fails, so make it actionable.
@abstract
class_name WorldgenCheck
extends RefCounted

# Subclasses declare their config schema as `const PARAMS = {...}` on
# the subclass itself. The base class does NOT declare PARAMS — GDScript
# can't override const in subclasses, so reading the schema goes through
# reflection via `_schema()`.

# Pure-read invariant test: every check writes its own.
@abstract func passes(hexmap: HexMap, ctx: Dictionary) -> bool

# Diagnostic when `passes()` returns false: every check writes its own.
@abstract func failure_message(hexmap: HexMap, ctx: Dictionary) -> String

# Same plumbing as WorldgenStep — reads the current check's config
# entry from `ctx`. The runner stashes the JSON entry under
# `ctx["check_config"]` before invoking the check.
func _config(ctx: Dictionary) -> Dictionary:
	return ctx.get("check_config", {})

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
