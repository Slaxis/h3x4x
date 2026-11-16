# ArenaLevelsStep — the z of an arena (J155): each hex takes the landform of its
# level, from the trench to the mountain, "uma colmeia empilhada de -z_lim ate
# +z_lim". In a sea arena, `"water": "salt"`, the water far from the land sinks to
# the trench, and the water that touches the map's edge is the sea, salt; a body of
# water that doesn't is a lake, fresh, as every water of a river arena.
#
# It writes the map the steps after it read, the climate and the rivers among them:
# the z of each hex in `levels`, the land, the elevation from 0 to 1 and the sea
# level at the shore, and the salt water in `salt`.
class_name ArenaLevelsStep
extends WorldgenStep

const PARAMS: Dictionary = {
	"water": { "type": "string", "default": "fresh" },
}
const ABYSS_FROM: float = 5.0    # hexes from the land where the deep starts to sink
const ABYSS_SLOPE: float = 0.22  # levels it sinks for each hex past that

func apply(hexmap: HexMap, ctx: Dictionary, _rng: RandomNumberGenerator) -> void:
	var field: ArenaField = ctx.get("field")
	if field == null:
		push_error("ArenaLevelsStep: no ArenaField; ArenaGridStep comes first")
		return
	var salty: bool = String(_param(ctx, "water")) == "salt"
	var z: PackedInt32Array = field.z
	for i: int in field.n:
		z[i] = ArenaField.z_of_level(field.level[i])
	field.z = z
	if salty:
		_abyss(field)
	_waters(field, salty)
	var low: float = ArenaField.TARGET[0]
	var high: float = ArenaField.TARGET[ArenaField.TARGET.size() - 1]
	hexmap.sea_level = (0.0 - low) / (high - low)
	for i: int in field.n:
		var c: Vector2i = field.coords[i]
		hexmap.levels[c] = field.z[i]
		hexmap.land[c] = field.z[i] >= 0
		hexmap.island_of[c] = -1
		hexmap.elevation[c] = clampf((field.level[i] - low) / (high - low), 0.0, 1.0)
		if field.salt[i] == 1:
			hexmap.salt[c] = true

func _abyss(field: ArenaField) -> void:
	var z: PackedInt32Array = field.z
	var d: PackedInt32Array = field.hex_distances(func(i: int) -> bool: return z[i] >= 0)
	var e: PackedFloat32Array = field.level
	for i: int in field.n:
		if z[i] <= -2:
			e[i] -= ABYSS_SLOPE * maxf(0.0, float(d[i]) - ABYSS_FROM)
			z[i] = ArenaField.z_of_level(e[i])
	field.level = e
	field.z = z

# The bodies of water: one that touches the map's edge is open, the sea in a salt
# arena; one that doesn't is a lake.
func _waters(field: ArenaField, salty: bool) -> void:
	var salt: PackedByteArray = field.salt
	salt.fill(0)
	if not salty:
		field.salt = salt
		return
	var seen := PackedByteArray()
	seen.resize(field.n)
	for i: int in field.n:
		if field.z[i] >= 0 or seen[i] == 1:
			continue
		var members := PackedInt32Array([i])
		seen[i] = 1
		var open: bool = false
		var head: int = 0
		while head < members.size():
			var at: int = members[head]
			head += 1
			if field.edge[at] <= 0.0:
				open = true
			for nb: int in field.nbrs[at]:
				if field.z[nb] < 0 and seen[nb] == 0:
					seen[nb] = 1
					members.append(nb)
		if open:
			for at: int in members:
				salt[at] = 1
	field.salt = salt
