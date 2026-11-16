# WorldgenRunner — draws maps from a template until one holds: it runs the
# template's steps, judges the map with its checks and, when one fails, draws
# again from another seed, as Dwarf Fortress rejects its worlds. Stateless:
# `generate()` does the whole pipeline.
#
# A template is a Dictionary, usually a JSON Thing of the def `map_template`:
#   {
#     "id":       String,
#     "regions":  [ { "id": "mid", "at": [0.5, 0.5], "radius": 0.13 }, ... ],
#     "steps":    [ { "class": "BaseElevationStep", <params> }, ... ],
#     "checks":   [ { "class": "WaterPctInRange", <params> }, ... ],
#     "attempts": int, optional: how many maps it may draw,
#   }
#
# A key at the top of the template that a step or a check declares in its PARAMS
# is a default for it, under the entry's own: the knobs an arena shares with its
# heirs live there, since a list of steps joins its ancestor's and can't be
# changed by a heir (J155).
#
# A region is a disk in fractions of the map, so a template draws the same
# shape at any size: `at` is its centre, as shares of the width and the height,
# and `radius` a share of the shorter side. The steps read the cells of each
# region in `ctx["regions"]`, and the map keeps them in `HexMap.regions` (J154).
#
# Determinism: the first attempt seeds its RNG with `seed_base` itself, and the
# next ones with a seed derived from it and the attempt, so the same template,
# seed and size always give the same map, and two seeds never end on one map.
class_name WorldgenRunner

const DEFAULT_MAX_ATTEMPTS: int = 32
# How far a flat-top hex column sits from the next, in rows: 1.5 / sqrt(3).
const COLUMN_STEP: float = 0.866

# Returns:
#   {
#     "hexmap":    HexMap,
#     "seed_used": int (the seed of the attempt that passed, -1 if none did),
#     "attempts":  int (how many maps it drew),
#     "failures":  Array[String] (empty on success),
#     "rejected":  Dictionary (check class -> how many maps it rejected),
#   }
# When every attempt fails, the last map comes back with its failures and a
# `seed_used` of -1: a caller never plays it, and the template's author sees
# what went wrong. A `max_attempts` below 0 takes the template's `attempts`.
static func generate(
	template: Dictionary,
	seed_base: int,
	width: int,
	height: int,
	max_attempts: int = -1,
) -> Dictionary:
	if template.is_empty():
		push_error("WorldgenRunner.generate: empty template")
		return {
			"hexmap":    HexMap.new(),
			"seed_used": -1,
			"attempts":  0,
			"failures":  ["empty template"],
			"rejected":  {},
		}
	if max_attempts < 0:
		max_attempts = int(template.get("attempts", DEFAULT_MAX_ATTEMPTS))
	var steps: Array = template.get("steps", [])
	var checks: Array = template.get("checks", [])
	var regions: Dictionary = regions_of(template, width, height)
	var hexmap: HexMap = null
	var failures: Array[String] = []
	var rejected: Dictionary = {}
	for attempt: int in max_attempts:
		var rng := RandomNumberGenerator.new()
		rng.seed = attempt_seed(seed_base, attempt)
		var ctx: Dictionary = { "regions": regions, "template": template }
		hexmap = _new_hexmap(width, height)
		for id: String in regions:
			var cells: Array[Vector2i] = []
			cells.assign((regions[id] as Dictionary).keys())
			hexmap.regions[id] = cells
		var step_error: String = _run_steps(steps, hexmap, ctx, rng)
		if step_error != "":
			failures = [step_error] as Array[String]
			rejected["steps"] = int(rejected.get("steps", 0)) + 1
		else:
			failures = _run_checks(checks, hexmap, ctx, rejected)
		if failures.is_empty():
			return {
				"hexmap":    hexmap,
				"seed_used": rng.seed,
				"attempts":  attempt + 1,
				"failures":  failures,
				"rejected":  rejected,
			}
	Log.log(WorldgenRunner, "error",
		("Template '%s' could not satisfy its checks in %d attempts. Last failures: %s"
			% [String(template.get("id", "<unknown>")), max_attempts, str(failures)]))
	return {
		"hexmap":    hexmap,
		"seed_used": -1,
		"attempts":  max_attempts,
		"failures":  failures,
		"rejected":  rejected,
	}

# The seed of one attempt: the seed itself first, then one derived from it and
# the attempt. Attempt k of a seed is never the first map of seed + k, so two
# neighbouring seeds do not end on the same map when the first one fails (J154).
static func attempt_seed(seed_base: int, attempt: int) -> int:
	if attempt == 0:
		return seed_base
	return SeedRng.derive(seed_base, "map attempt %d" % attempt)

# The cells of each region of a template at this size, each with how deep inside
# the region it lies: 1 at the centre, 0 at the rim. Region id -> { Vector2i: depth }.
static func regions_of(template: Dictionary, width: int, height: int) -> Dictionary:
	var out: Dictionary = {}
	var regions: Array = template.get("regions", [])
	if regions.is_empty():
		return out
	var coords: Array[Vector2i] = HexMap.rect_coords(maxi(width, 1), maxi(height, 1))
	var across: float = float(maxi(width - 1, 1)) * COLUMN_STEP
	var down: float = float(maxi(height - 1, 1))
	var side: float = minf(across, down)
	for entry_v: Variant in regions:
		if not entry_v is Dictionary:
			continue
		var entry: Dictionary = entry_v
		var at: Array = entry.get("at", [0.5, 0.5])
		var centre := Vector2(float(at[0]) * across, float(at[1]) * down)
		var reach: float = maxf(float(entry.get("radius", 0.1)) * side, 0.5)
		var cells: Dictionary = {}
		for c: Vector2i in coords:
			var depth: float = 1.0 - Vector2(float(c.x) * COLUMN_STEP, float(HexMap.row_of(c))).distance_to(centre) / reach
			if depth >= 0.0:
				cells[c] = depth
		out[String(entry.get("id", ""))] = cells
	return out

# Instantiates each step by class name and runs it. Returns "" on success, or
# an error message that counts as a failed attempt.
static func _run_steps(steps: Array, hexmap: HexMap, ctx: Dictionary,
						rng: RandomNumberGenerator) -> String:
	for entry_v: Variant in steps:
		if not entry_v is Dictionary:
			return "step entry is not a Dictionary: %s" % str(entry_v)
		var entry: Dictionary = entry_v
		var class_id: String = String(entry.get("class", ""))
		if class_id == "":
			return "step entry missing 'class' field: %s" % str(entry)
		var script: Script = God.media.script(class_id)
		if script == null:
			return "step class '%s' not found" % class_id
		var step: WorldgenStep = script.new() as WorldgenStep
		if step == null:
			return "step class '%s' is not a WorldgenStep" % class_id
		ctx["step_config"] = entry
		step.apply(hexmap, ctx, rng)
	ctx.erase("step_config")
	return ""

# Runs every check, so one retry reports them all, and counts in `rejected` the
# maps each check turned down. Returns the failure messages, empty on success.
static func _run_checks(checks: Array, hexmap: HexMap, ctx: Dictionary, rejected: Dictionary) -> Array[String]:
	var failures: Array[String] = []
	for entry_v: Variant in checks:
		if not entry_v is Dictionary:
			failures.append("check entry is not a Dictionary: %s" % str(entry_v))
			rejected["checks"] = int(rejected.get("checks", 0)) + 1
			continue
		var entry: Dictionary = entry_v
		var class_id: String = String(entry.get("class", ""))
		var failure: String = ""
		var script: Script = God.media.script(class_id) if class_id != "" else null
		var check: WorldgenCheck = script.new() as WorldgenCheck if script != null else null
		if class_id == "":
			failure = "check entry missing 'class' field: %s" % str(entry)
		elif script == null:
			failure = "check class '%s' not found" % class_id
		elif check == null:
			failure = "check class '%s' is not a WorldgenCheck" % class_id
		else:
			ctx["check_config"] = entry
			if not check.passes(hexmap, ctx):
				failure = check.failure_message(hexmap, ctx)
		if failure != "":
			failures.append(failure)
			var key: String = class_id if class_id != "" else "checks"
			rejected[key] = int(rejected.get(key, 0)) + 1
	ctx.erase("check_config")
	return failures

static func _new_hexmap(width: int, height: int) -> HexMap:
	var hexmap := HexMap.new()
	hexmap.width = maxi(width, 1)
	hexmap.height = maxi(height, 1)
	hexmap.coords = HexMap.rect_coords(hexmap.width, hexmap.height)
	return hexmap
