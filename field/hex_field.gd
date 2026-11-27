# HexField — the layers of a hex map in memory (docs/H3X4X.md, field): a table of layer by
# hexel, each layer one value a hexel by the hexel's index on its board, and beside each
# layer the moment each hexel last changed. It knows no rule, no Thing and no screen: a
# match played with no renderer writes it, and a board, a minimap or an AI reads it, each
# asking only what changed since it last looked.
#
# A layer the map never changes after it is drawn, its level or its biome, is `adopt`ed
# from the array that already holds it, and one the match writes is `add`ed empty. A layer
# there is one of for each of many, as what each side sees, is named by `HexField.of`.
class_name HexField
extends RefCounted

## What a layer holds a hexel: a number from 0 to 255, a whole number, a number, or a word.
const BYTE: String = "byte"
const INT: String = "int"
const FLOAT: String = "float"
const TEXT: String = "text"

## A reader that has read nothing yet asks for what changed since this.
const NEVER: int = -1

# One layer: its values, when each hexel last changed, and when any did.
class Layer:
	extends RefCounted
	var kind: String = ""
	var values: Variant = null
	var stamps: PackedInt32Array = PackedInt32Array()
	var latest: int = 0
	var fixed: bool = false

# --- Data ---

## How many hexels the map has.
var count: int = 0
## The moment of the last change: it grows by one with each value that changes.
var clock: int = 0

var _layers: Dictionary = {}   # name -> Layer, in the order they came

# --- Tools ---

## A field of `hexels` hexels, with no layer yet.
static func make(hexels: int) -> HexField:
	var field := HexField.new()
	field.count = maxi(hexels, 0)
	return field

## The name of the layer of one of many: `of("sees", 2)` is what the second sees.
static func of(name: String, index: int) -> String:
	return "%s_%d" % [name, index]

## A new layer of a kind, every hexel at `fill`; false when the kind is none, or the name is taken.
func add(name: String, kind: String, fill: Variant = null) -> bool:
	if name == "" or _layers.has(name):
		return false
	var held := Layer.new()
	held.kind = kind
	match kind:
		BYTE:
			var bytes := PackedByteArray()
			bytes.resize(count)
			bytes.fill(int(fill) if fill != null else 0)
			held.values = bytes
		INT:
			var wholes := PackedInt32Array()
			wholes.resize(count)
			wholes.fill(int(fill) if fill != null else 0)
			held.values = wholes
		FLOAT:
			var numbers := PackedFloat32Array()
			numbers.resize(count)
			numbers.fill(float(fill) if fill != null else 0.0)
			held.values = numbers
		TEXT:
			var words := PackedStringArray()
			words.resize(count)
			words.fill(String(fill) if fill != null else "")
			held.values = words
		_:
			return false
	held.stamps.resize(count)
	_layers[name] = held
	return true

## A layer that is the array someone else already holds, one value a hexel, which nobody
## writes from here on: no copy is made. False when it is no such array, or the name is taken.
func adopt(name: String, values: Variant) -> bool:
	var kind: String = _kind_for(values)
	if name == "" or _layers.has(name) or kind == "" or (values as Variant).size() != count:
		return false
	var held := Layer.new()
	held.kind = kind
	held.values = values
	held.fixed = true
	_layers[name] = held
	return true

## Whether there is a layer of a name, and the names of them all, in the order they came.
func has(name: String) -> bool:
	return _layers.has(name)

func names() -> PackedStringArray:
	return PackedStringArray(_layers.keys())

## The kind of a layer, "" when there is none, and whether it is one nobody writes.
func kind_of(name: String) -> String:
	var held: Layer = _layers.get(name) as Layer
	return "" if held == null else held.kind

func fixed(name: String) -> bool:
	var held: Layer = _layers.get(name) as Layer
	return held != null and held.fixed

## The whole layer, one value a hexel, to read: null when there is none.
func layer(name: String) -> Variant:
	var held: Layer = _layers.get(name) as Layer
	return null if held == null else held.values

## The value of a layer at a hexel; null off the map or with no such layer.
func at(name: String, h: int) -> Variant:
	var held: Layer = _layers.get(name) as Layer
	if held == null or h < 0 or h >= count:
		return null
	return held.values[h]

## Writes a value at a hexel, and marks the moment when it is another: true when it changed.
func put(name: String, h: int, value: Variant) -> bool:
	var held: Layer = _layers.get(name) as Layer
	if held == null or held.fixed or h < 0 or h >= count or held.values[h] == value:
		return false
	held.values[h] = value
	_mark(held, h)
	return true

## Adds to the number at a hexel, and gives what it is now; 0 with no such layer of numbers.
func add_to(name: String, h: int, by: Variant) -> Variant:
	var held: Layer = _layers.get(name) as Layer
	if held == null or held.fixed or held.kind == TEXT or h < 0 or h >= count:
		return 0
	held.values[h] += by
	_mark(held, h)
	return held.values[h]

## Marks a hexel of a layer as changed with its value as it is: something the layer counts
## is another, though there are as many.
func touch(name: String, h: int) -> void:
	var held: Layer = _layers.get(name) as Layer
	if held != null and not held.fixed and h >= 0 and h < count:
		_mark(held, h)

## The moment a layer last changed: 0 for one nobody ever wrote.
func latest(name: String) -> int:
	var held: Layer = _layers.get(name) as Layer
	return 0 if held == null else held.latest

## The hexels of a layer that changed after a moment, in the order of the board: all of
## them for a reader that never read, `NEVER`.
func changed(name: String, since: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	var held: Layer = _layers.get(name) as Layer
	if held == null:
		return out
	if since < 0:
		out.resize(count)
		for h: int in count:
			out[h] = h
		return out
	if held.latest <= since:
		return out
	var stamps: PackedInt32Array = held.stamps
	for h: int in count:
		if stamps[h] > since:
			out.append(h)
	return out

## The hexels that changed after a moment in any of some layers, each once, in the order
## of the board.
func changed_any(layers: PackedStringArray, since: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	if since < 0:
		return changed(layers[0], since) if not layers.is_empty() else out
	var live: Array[Layer] = []
	for name: String in layers:
		var held: Layer = _layers.get(name) as Layer
		if held != null and held.latest > since:
			live.append(held)
	if live.is_empty():
		return out
	for h: int in count:
		for held: Layer in live:
			if held.stamps[h] > since:
				out.append(h)
				break
	return out

# --- Library ---

func _mark(held: Layer, h: int) -> void:
	clock += 1
	held.stamps[h] = clock
	held.latest = clock

# The kind of an array of one value a hexel; "" when it is none of them.
func _kind_for(values: Variant) -> String:
	match typeof(values):
		TYPE_PACKED_BYTE_ARRAY:
			return BYTE
		TYPE_PACKED_INT32_ARRAY:
			return INT
		TYPE_PACKED_FLOAT32_ARRAY:
			return FLOAT
		TYPE_PACKED_STRING_ARRAY:
			return TEXT
	return ""
