# WorldgenRunner — executes a blueprint and verifies its checks, with
# a retry loop on failure. Stateless: a single entry point `generate()`
# does the entire pipeline and returns the result.
#
# Determinism: each attempt seeds its RNG from `(seed_base + attempt)`,
# so the same blueprint + seed_base always produces the same sequence
# of attempts. The successful attempt's exact seed is returned in the
# result so the caller can record it.
#
# Pipeline per attempt:
#   1. Partition the map into named regions (each entry in
#      blueprint.regions runs in declared order — ComplementPartition
#      depends on this).
#   2. Run `globals_before` steps on the whole map (BaseElevation, …).
#   3. For each region, run its pipeline with `ctx["region_cells"]`
#      bound to that region's mask — steps that use `_in_scope()` get
#      automatic scoping.
#   4. Run `globals_after` steps on the whole map (Blend, Smooth,
#      LandWater, Climate, Hydrology, Paint, …).
#   5. Run checks; failure triggers retry with `seed_base + attempt+1`.
#
# After MAX_ATTEMPTS, returns the LAST generated hexmap + failure
# messages so the modder can see what went wrong.
#
# See `docs/worldgen-v2.md §Region composition`.
class_name WorldgenRunner

const DEFAULT_MAX_ATTEMPTS: int = 32

# Generates a HexMap from a blueprint Dictionary (the JSON entry).
# `laser` is the laser params dict from the worldgen UI; passed through
# to every step via `ctx["laser"]`. Returns:
#   {
#     "hexmap":     HexMap,
#     "seed_used":  int (the seed that produced the returned hexmap),
#     "attempts":   int (how many tries it took),
#     "failures":   Array[String] (empty if success; messages if not),
#   }
# `max_attempts` defaults to DEFAULT_MAX_ATTEMPTS but can be lowered
# for tests / debug sessions to avoid spending minutes on retry loops
# when a blueprint is misconfigured.
# Async variant: yields a frame between each attempt so a caller can
# update a loading overlay (Label, progress bar, etc) and the engine
# can repaint. Use this from board.gd / loading scenes; tests and
# headless callers should stick with `generate()`.
# Both `laser` and `map_size` are passed as base-class `Selection` so
# this engine-level runner stays agnostic of game-specific subclasses
# (Laser, MapSize live in game/defs). Steps that need typed accessors
# cast them down — `(ctx["laser"] as Laser).intensity` etc.
#
# map_size is required to be a Selection with `width()` and `height()`
# methods — checked via duck-typing on the boundary.
static func generate_async(
	tree: SceneTree,
	blueprint: Dictionary,
	seed_base: int,
	laser: Selection,
	map_size: Selection,
	max_attempts: int = DEFAULT_MAX_ATTEMPTS,
) -> Dictionary:
	# Sync internals with a per-attempt yield. To avoid duplicating
	# the loop body we call _attempt() in a loop and await
	# tree.process_frame between attempts.
	if blueprint == null or blueprint.is_empty():
		push_error("WorldgenRunner.generate_async: empty blueprint")
		return _empty_result()
	var blueprint_id: String = String(blueprint.get("id", "<unknown>"))
	var w: int = int(map_size.call("width"))
	var h: int = int(map_size.call("height"))
	Log.log(WorldgenRunner, "info",
		("Worldgen starting: blueprint='%s' size=%dx%d seed_base=%d max_attempts=%d"
			% [blueprint_id, w, h, seed_base, max_attempts]))
	var last_failures: Array[String] = []
	var last_hexmap: HexMap = null
	for attempt: int in max_attempts:
		var step_result: Dictionary = _attempt(blueprint, seed_base, attempt, laser, map_size)
		if step_result.get("success", false):
			return step_result
		last_failures = step_result.get("failures", [])
		last_hexmap = step_result.get("hexmap", null)
		# Yield to the engine so the loading overlay (and any other UI)
		# can repaint between attempts. Falls through synchronously if
		# no tree is provided.
		if tree != null:
			await tree.process_frame
	Log.log(WorldgenRunner, "error",
		("Blueprint '%s' could not satisfy checks in %d attempts. Last failures: %s"
			% [blueprint_id, max_attempts, str(last_failures)]))
	return {
		"hexmap":    last_hexmap,
		"seed_used": -1,
		"attempts":  max_attempts,
		"failures":  last_failures,
	}

static func generate(
	blueprint: Dictionary,
	seed_base: int,
	laser: Selection,
	map_size: Selection,
	max_attempts: int = DEFAULT_MAX_ATTEMPTS,
) -> Dictionary:
	if blueprint == null or blueprint.is_empty():
		push_error("WorldgenRunner.generate: empty blueprint")
		return _empty_result()
	var blueprint_id: String = String(blueprint.get("id", "<unknown>"))
	var w: int = int(map_size.call("width"))
	var h: int = int(map_size.call("height"))
	Log.log(WorldgenRunner, "info",
		("Worldgen starting: blueprint='%s' size=%dx%d seed_base=%d max_attempts=%d"
			% [blueprint_id, w, h, seed_base, max_attempts]))
	var last_failures: Array[String] = []
	var last_hexmap: HexMap = null
	for attempt: int in max_attempts:
		var step_result: Dictionary = _attempt(blueprint, seed_base, attempt, laser, map_size)
		if step_result.get("success", false):
			return step_result
		last_failures = step_result.get("failures", [])
		last_hexmap = step_result.get("hexmap", null)
	Log.log(WorldgenRunner, "error",
		("Blueprint '%s' could not satisfy checks in %d attempts. Last failures: %s"
			% [blueprint_id, max_attempts, str(last_failures)]))
	return {
		"hexmap":    last_hexmap,
		"seed_used": -1,
		"attempts":  max_attempts,
		"failures":  last_failures,
	}

# Runs a single attempt. Returns either a SUCCESS result (success=true,
# hexmap, seed_used, attempts) or a FAILURE marker (success=false,
# hexmap, failures). Shared by both `generate()` and `generate_async()`.
static func _attempt(blueprint: Dictionary, seed_base: int, attempt: int,
                      laser: Selection, map_size: Selection) -> Dictionary:
	var blueprint_id: String = String(blueprint.get("id", "<unknown>"))
	var regions: Array          = blueprint.get("regions", [])
	var globals_before: Array   = blueprint.get("globals_before", [])
	var pipelines: Dictionary   = blueprint.get("pipelines", {})
	var globals_after: Array    = blueprint.get("globals_after", [])
	var checks: Array           = blueprint.get("checks", [])
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_base + attempt
	var hexmap: HexMap = _new_hexmap(int(map_size.call("width")), int(map_size.call("height")))
	var ctx: Dictionary = {
		"laser":         laser,        # typed Laser Selection
		"map_size":      map_size,     # typed MapSize Selection
		"seed_base":     seed_base,
		"seed_used":     rng.seed,
		"attempt":       attempt,
		"blueprint_id":  blueprint_id,
		"region_masks":  {},
	}
	Log.log(WorldgenRunner, "info",
		("  attempt %d (seed=%d): partitioning %d regions, %d/%d/%d steps (before/per-region/after)"
			% [attempt, rng.seed, regions.size(),
			   globals_before.size(), _total_pipeline_steps(pipelines), globals_after.size()]))
	var stage_error: String = _run_attempt(
		hexmap, ctx, rng,
		regions, globals_before, pipelines, globals_after,
	)
	if stage_error != "":
		Log.log(WorldgenRunner, "warning",
			("  attempt %d: stage error — %s" % [attempt, stage_error]))
		return { "success": false, "hexmap": hexmap, "failures": [stage_error] }
	# Region mask summary for the visible loading feedback.
	var sizes: Array[String] = []
	for region_id_v: Variant in ctx.get("region_masks", {}):
		var m: Dictionary = ctx["region_masks"][region_id_v]
		sizes.append("%s=%d" % [String(region_id_v), m.size()])
	Log.log(WorldgenRunner, "info",
		"  attempt %d: regions {%s}, running checks…" % [attempt, ", ".join(sizes)])
	var failures: Array[String] = _run_checks(checks, hexmap, ctx)
	if failures.is_empty():
		Log.log(WorldgenRunner, "info",
			("  attempt %d: OK ✓ (seed=%d, %d checks passed)"
				% [attempt, rng.seed, checks.size()]))
		return {
			"success":   true,
			"hexmap":    hexmap,
			"seed_used": rng.seed,
			"attempts":  attempt + 1,
			"failures":  [],
		}
	Log.log(WorldgenRunner, "info",
		("  attempt %d: %d/%d checks failed → retry. Failures: %s"
			% [attempt, failures.size(), checks.size(), str(failures)]))
	return { "success": false, "hexmap": hexmap, "failures": failures }

# --- internals --------------------------------------------------------------

# Runs a single attempt's pipeline in 4 stages. Returns "" on success
# or an error string. The runner catches it and treats it as a soft
# failure (logged, attempt retried), distinct from check failures.
static func _run_attempt(
	hexmap: HexMap, ctx: Dictionary, rng: RandomNumberGenerator,
	regions: Array, globals_before: Array,
	pipelines: Dictionary, globals_after: Array,
) -> String:
	# 1. Partitions — order matters (ComplementPartition reads earlier ones).
	var err: String = _run_partitions(regions, hexmap, ctx, rng)
	if err != "":
		return err
	# 2. Globals before — global scope (no region_cells in ctx).
	err = _run_steps(globals_before, hexmap, ctx, rng)
	if err != "":
		return err
	# 3. Per-region pipelines. Set/clear region_cells around each.
	for region_def_v: Variant in regions:
		if not region_def_v is Dictionary:
			continue
		var region_def: Dictionary = region_def_v
		var region_id: String = String(region_def.get("id", ""))
		if region_id == "":
			continue
		var pipeline: Array = pipelines.get(region_id, [])
		if pipeline.is_empty():
			continue
		ctx["region_id"]    = region_id
		ctx["region_cells"] = ctx.get("region_masks", {}).get(region_id, {})
		err = _run_steps(pipeline, hexmap, ctx, rng)
		ctx.erase("region_cells")
		ctx.erase("region_id")
		if err != "":
			return err
	# 4. Globals after — global scope again.
	return _run_steps(globals_after, hexmap, ctx, rng)

# Instantiates each region partition via God and runs it. Stashes the
# resulting mask in ctx["region_masks"][region_id]. Returns "" on
# success, error message on failure.
static func _run_partitions(regions: Array, hexmap: HexMap, ctx: Dictionary,
                             rng: RandomNumberGenerator) -> String:
	var region_masks: Dictionary = ctx.get("region_masks", {})
	for region_def_v: Variant in regions:
		if not region_def_v is Dictionary:
			return "region entry is not a Dictionary: %s" % str(region_def_v)
		var region_def: Dictionary = region_def_v
		var region_id: String = String(region_def.get("id", ""))
		if region_id == "":
			return "region entry missing 'id' field: %s" % str(region_def)
		var partition_cfg: Variant = region_def.get("partition", null)
		if not partition_cfg is Dictionary:
			return "region '%s' missing 'partition' Dictionary" % region_id
		var class_name_str: String = String((partition_cfg as Dictionary).get("class", ""))
		if class_name_str == "":
			return "region '%s' partition missing 'class' field" % region_id
		var partition_script: Script = God.media.script(class_name_str)
		if partition_script == null:
			return "region '%s' partition class '%s' not found" % [region_id, class_name_str]
		var partition: RegionPartition = partition_script.new() as RegionPartition
		if partition == null:
			return "region '%s' partition class '%s' is not a RegionPartition" % [region_id, class_name_str]
		# Expose the region's id during partition() so partitions can
		# stash their bookkeeping under a per-region key (avoids the
		# bug where a second LineCutPartition overwrites the first
		# one's `line_cut_distances` etc).
		ctx["partition_config"] = partition_cfg
		ctx["region_id"] = region_id
		region_masks[region_id] = partition.partition(hexmap, ctx, rng)
		ctx.erase("partition_config")
		ctx.erase("region_id")
	ctx["region_masks"] = region_masks
	return ""

# Iterates a step list, instantiating each via God and threading ctx
# through. Returns "" on success, an error message on failure.
static func _run_steps(steps: Array, hexmap: HexMap, ctx: Dictionary,
                        rng: RandomNumberGenerator) -> String:
	for step_entry_v: Variant in steps:
		if not step_entry_v is Dictionary:
			return "step entry is not a Dictionary: %s" % str(step_entry_v)
		var step_entry: Dictionary = step_entry_v
		var class_name_str: String = String(step_entry.get("class", ""))
		if class_name_str == "":
			return "step entry missing 'class' field: %s" % str(step_entry)
		var step_script: Script = God.media.script(class_name_str)
		if step_script == null:
			return "step class '%s' not found" % class_name_str
		var step: WorldgenStep = step_script.new() as WorldgenStep
		if step == null:
			return "step class '%s' is not a WorldgenStep" % class_name_str
		ctx["step_config"] = step_entry
		step.apply(hexmap, ctx, rng)
	ctx.erase("step_config")
	return ""

# Iterates the checks; returns the list of failure messages (empty on
# success). Each check is instantiated fresh per attempt.
static func _run_checks(checks: Array, hexmap: HexMap, ctx: Dictionary) -> Array[String]:
	var failures: Array[String] = []
	for check_entry_v: Variant in checks:
		if not check_entry_v is Dictionary:
			failures.append("check entry is not a Dictionary: %s" % str(check_entry_v))
			continue
		var check_entry: Dictionary = check_entry_v
		var class_name_str: String = String(check_entry.get("class", ""))
		if class_name_str == "":
			failures.append("check entry missing 'class' field: %s" % str(check_entry))
			continue
		var check_script: Script = God.media.script(class_name_str)
		if check_script == null:
			failures.append("check class '%s' not found" % class_name_str)
			continue
		var check: WorldgenCheck = check_script.new() as WorldgenCheck
		if check == null:
			failures.append("check class '%s' is not a WorldgenCheck" % class_name_str)
			continue
		ctx["check_config"] = check_entry
		if check.passes(hexmap, ctx):
			Log.log(WorldgenRunner, "info", "      ✓ %s" % class_name_str)
		else:
			var msg: String = check.failure_message(hexmap, ctx)
			failures.append(msg)
			Log.log(WorldgenRunner, "info", "      ✗ %s" % msg)
	ctx.erase("check_config")
	return failures

static func _total_pipeline_steps(pipelines: Dictionary) -> int:
	var n: int = 0
	for region_id_v: Variant in pipelines:
		var p: Array = pipelines[region_id_v]
		n += p.size()
	return n

static func _new_hexmap(width: int, height: int) -> HexMap:
	var hexmap := HexMap.new()
	hexmap.width = maxi(width, 1)
	hexmap.height = maxi(height, 1)
	hexmap.coords = HexMapGen.rect_coords(hexmap.width, hexmap.height, HexMapGen.ORIENTATION_DEFAULT)
	return hexmap

static func _empty_result() -> Dictionary:
	return {
		"hexmap":    HexMap.new(),
		"seed_used": -1,
		"attempts":  0,
		"failures":  ["empty blueprint"],
	}
