# MapGen — strategy interface for archetypal map generators. Each
# concrete subclass owns the *silhouette* of a shape: where the
# continents sit, how tight or loose the noise is allowed to wander,
# and how small a landmass has to be before it's culled as debris.
# HexMapGen receives a MapGen instance and asks it to plan() the
# ellipses + tuning before the common pipeline (noise / sea level /
# climate / hydrology) runs over the field.
#
# Architecture analogy: Civ-style procedural generation (noise +
# percentile sea level + connected-component islands) carries the
# *texture*; AoE-style fixed recipes (concentric triangles for
# Guanabara, ring around an ocean for Noronha, line for Peabiru)
# carry the *archetype*. Each MapGen hands HexMapGen a Plan that
# pre-decides the AoE-side choices for the current shape.
extends RefCounted
class_name MapGen

# Computes the per-shape Plan for a given seed and intensity. Each
# subclass overrides — the base raises an error so a misregistered
# subclass shows up loudly instead of silently making blank worlds.
#
# Parameters:
#   map_seed   — the world seed (string-hash from the WorldNameDef)
#   intensity  — 0 Baixa / 1 Média / 2 Alta (laser INTENSIDADE)
#   rect       — pixel-space bounds of the hex grid; ellipses must
#                be placed inside this rectangle
#
# Returns a Dictionary with:
#   ellipses    Array[{ f1: Vector2, f2: Vector2, a: float, b: float }]
#               — the continents' altitude bumps (see hex_map_gen.gd
#               for the bump formula)
#   noise_amp   float — peaky-noise amplitude as fraction of the
#               continent peak (lower = tighter archetype)
#   min_island  int  — landmasses smaller than this in hexes are
#               sunk into the sea (higher = quieter coastlines)
#   land_ratio  float (optional) — target fraction of total tiles
#               that end up as land. Overrides the laser-temperature
#               default (LAND_RATIOS[temperature_bias]). Lowering it
#               turns a chunky landmass into an archipelago by
#               raising sea level so noise can't fill the moats.
func plan(_map_seed: int, _intensity: int, _rect: Rect2) -> Dictionary:
	push_error("MapGen.plan() must be overridden by the subclass")
	return {}
