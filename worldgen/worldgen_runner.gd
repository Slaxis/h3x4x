# WorldgenRunner — runs a blueprint's steps, verifies its checks and retries
# on failure. Stateless: `generate()` does the whole pipeline.
#
# A blueprint is a Dictionary, usually a JSON Thing:
#   {
#     "id":     String,
#     "steps":  [ { "class": "BaseElevationStep", <params> }, ... ],
#     "checks": [ { "class": "WaterPctInRange", <params> }, ... ],
#   }
#
# Determinism: each attempt seeds its RNG from `seed_base + attempt`, so the
# same blueprint, seed and size always give the same map.
class_name WorldgenRunner

const DEFAULT_MAX_ATTEMPTS: int = 32

# Returns:
#   {
#     "hexmap":    HexMap,
#     "seed_used": int (the seed of the attempt that passed, -1 if none did),
#     "attempts":  int (how many tries it took),
#     "failures":  Array[String] (empty on success),
#   }
# When every attempt fails, the last map comes back with its failures, so a
# blueprint author can see what went wrong.
static func generate(
	blueprint: Dictionary,
	seed_base: int,
	width: int,
	height: int,
	max_attempts: int = DEFAULT_MAX_ATTEMPTS,
) -> Dictionary:
	if blueprint.is_empty():
		push_error("WorldgenRunner.generate: empty blueprint")
		return {
			"hexmap":    HexMap.new(),
			"seed_used": -1,
			"attempts":  0,
			"failures":  ["empty blueprint"],
		}
	var steps: Array = blueprint.get("steps", [])
	var checks: Array = blueprint.get("checks", [])
	var hexmap: HexMap = null
	var failures: Array[String] = []
	for attempt: int in max_attempts:
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_base + attempt
		var ctx: Dictionary = {}
		hexmap = _new_hexmap(width, height)
		var step_error: String = _run_steps(steps, hexmap, ctx, rng)
		failures = [step_error] as Array[String] if step_error != "" else _run_checks(checks, hexmap, ctx)
		if failures.is_empty():
			return {
				"hexmap":    hexmap,
				"seed_used": rng.seed,
				"attempts":  attempt + 1,
				"failures":  failures,
			}
	Log.log(WorldgenRunner, "error",
		("Blueprint '%s' could not satisfy its checks in %d attempts. Last failures: %s"
			% [String(blueprint.get("id", "<unknown>")), max_attempts, str(failures)]))
	return {
		"hexmap":    hexmap,
		"seed_used": -1,
		"attempts":  max_attempts,
		"failures":  failures,
	}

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

# Runs every check, so one retry reports them all. Returns the failure
# messages, empty on success.
static func _run_checks(checks: Array, hexmap: HexMap, ctx: Dictionary) -> Array[String]:
	var failures: Array[String] = []
	for entry_v: Variant in checks:
		if not entry_v is Dictionary:
			failures.append("check entry is not a Dictionary: %s" % str(entry_v))
			continue
		var entry: Dictionary = entry_v
		var class_id: String = String(entry.get("class", ""))
		if class_id == "":
			failures.append("check entry missing 'class' field: %s" % str(entry))
			continue
		var script: Script = God.media.script(class_id)
		if script == null:
			failures.append("check class '%s' not found" % class_id)
			continue
		var check: WorldgenCheck = script.new() as WorldgenCheck
		if check == null:
			failures.append("check class '%s' is not a WorldgenCheck" % class_id)
			continue
		ctx["check_config"] = entry
		if not check.passes(hexmap, ctx):
			failures.append(check.failure_message(hexmap, ctx))
	ctx.erase("check_config")
	return failures

static func _new_hexmap(width: int, height: int) -> HexMap:
	var hexmap := HexMap.new()
	hexmap.width = maxi(width, 1)
	hexmap.height = maxi(height, 1)
	hexmap.coords = HexMap.rect_coords(hexmap.width, hexmap.height)
	return hexmap
