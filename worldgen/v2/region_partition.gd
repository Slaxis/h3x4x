# RegionPartition — base class for the components that DIVIDE the map
# into named regions. The runner calls `partition()` once per attempt,
# in the order regions appear in the blueprint, and stashes the result
# as the region's mask in ctx["region_masks"][region_id].
#
# Each per-region pipeline then runs with its mask exposed as
# ctx["region_cells"] — steps automatically respect the scope via
# WorldgenStep._in_scope(coord, ctx).
#
# A partition is RefCounted (cheap to instantiate per attempt) and
# self-describes its parameter schema via `const PARAMS` on the
# subclass — same convention as WorldgenStep.
#
# See `docs/worldgen-v2.md §Region composition` for the contract.
class_name RegionPartition
extends RefCounted

# Subclasses declare their config schema as `const PARAMS = {...}` on
# the subclass itself. Reading the schema happens via reflection in
# `_schema()` — base class does NOT declare PARAMS (GDScript const
# can't be overridden in subclasses).

# Returns the set of cells (a Dictionary[Vector2i, bool]) belonging to
# this region. Override in subclasses.
func partition(_hexmap: HexMap, _ctx: Dictionary, _rng: RandomNumberGenerator) -> Dictionary:
	return {}

# Reads the current partition's config dict from ctx — the runner
# stashes the JSON entry under ctx["partition_config"] before calling
# partition(). Same plumbing as WorldgenStep._config().
func _config(ctx: Dictionary) -> Dictionary:
	return ctx.get("partition_config", {})

# Param lookup with PARAMS-default fallback. Walks the partition's own
# const PARAMS for the type/default before falling back to `fallback`.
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

func _schema() -> Dictionary:
	var script: Script = get_script() as Script
	if script == null:
		return {}
	var constants: Dictionary = script.get_script_constant_map()
	var raw: Variant = constants.get("PARAMS", {})
	if raw is Dictionary:
		return raw
	return {}
