# ArenaRimStep — the pools and the border of an arena (J155). The pools: a share of
# the low flat land sinks to shallow water, in clumps, the lagoons between the dunes
# or the baías of the flood. The border: the ring of hexes within its width of the
# map's edge, with a wobble, "na mata atlântica a borda tem q ser deep forest, na
# caatinga caatinga". A border with a landform pulls the ring to it, softly in
# ArenaGridStep or, when `sharp`, here, after the erosion, so no slope softens the
# cliff; a border that names a ground the game paints, `biome`, blocks the ring,
# unless it says `"blocks": false`.
class_name ArenaRimStep
extends WorldgenStep

const PARAMS: Dictionary = {
	"border": { "type": "dict", "default": {} },
	"pools":  { "type": "dict", "default": {} },
}
const POOL_LEVEL: float = -0.45

func apply(_hexmap: HexMap, ctx: Dictionary, rng: RandomNumberGenerator) -> void:
	var field: ArenaField = ctx.get("field")
	if field == null:
		push_error("ArenaRimStep: no ArenaField; ArenaGridStep comes first")
		return
	_pools(field, _param(ctx, "pools"), rng)
	_border(field, _param(ctx, "border"), rng)

func _pools(field: ArenaField, pools: Dictionary, rng: RandomNumberGenerator) -> void:
	if pools.is_empty():
		return
	var noise := FastNoiseLite.new()
	noise.seed = rng.randi()
	noise.frequency = float(pools.get("freq", 0.2))
	var below: float = float(pools.get("below", 1.0))
	var cand := PackedInt32Array()
	var values := PackedFloat32Array()
	for i: int in field.n:
		if field.level[i] >= 0.0 and field.level[i] < below:
			cand.append(i)
			values.append(noise.get_noise_2dv(field.npos[i]))
	if cand.is_empty():
		return
	var sorted: PackedFloat32Array = values.duplicate()
	sorted.sort()
	var cut: float = sorted[clampi(int(float(sorted.size()) * (1.0 - float(pools.get("share", 0.1)))), 0, sorted.size() - 1)]
	var e: PackedFloat32Array = field.level
	for k: int in cand.size():
		if values[k] >= cut:
			e[cand[k]] = POOL_LEVEL
	field.level = e

func _border(field: ArenaField, border: Dictionary, rng: RandomNumberGenerator) -> void:
	if border.is_empty():
		return
	var width: float = float(border.get("width", 0.0))
	var wobble := FastNoiseLite.new()
	wobble.seed = rng.randi()
	wobble.frequency = 0.15
	var sharp: bool = bool(border.get("sharp", false)) and border.has("landform")
	var target: float = ArenaField.target_of(String(border.get("landform", ""))) if sharp else 0.0
	field.rim_blocks = bool(border.get("blocks", border.has("biome")))
	var rim: PackedByteArray = field.rim
	var e: PackedFloat32Array = field.level
	for i: int in field.n:
		if field.edge[i] + wobble.get_noise_2dv(field.pos[i]) * 1.6 < width:
			rim[i] = 1
			if sharp:
				e[i] = target + wobble.get_noise_2dv(field.pos[i] * 2.0) * 0.3
	field.rim = rim
	field.level = e
