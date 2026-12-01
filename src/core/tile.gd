class_name MahjongTile
extends RefCounted
## Pure-logic 136-tile Riichi Mahjong tile representation.
##
## Tile ID: 0..135
## Tile Type (34 kinds): id / 4
##   0..8   : 1m..9m (Manzu)
##   9..17  : 1p..9p (Pinzu)
##   18..26 : 1s..9s (Souzu)
##   27..30 : 1z..4z (East, South, West, North)
##   31..33 : 5z..7z (Haku/White, Hatsu/Green, Chun/Red)
##
## Red Fives (Aka-Dora):
##   id == 16 -> 0m (Red 5m)
##   id == 52 -> 0p (Red 5p)
##   id == 88 -> 0s (Red 5s)

const RED_5M_ID := 16
const RED_5P_ID := 52
const RED_5S_ID := 88

const TERMINALS_AND_HONORS: Array[int] = [0, 8, 9, 17, 18, 26, 27, 28, 29, 30, 31, 32, 33]
const TERMINALS: Array[int] = [0, 8, 9, 17, 18, 26]
const GREEN_TYPES: Array[int] = [19, 20, 21, 23, 25, 32] # 2s, 3s, 4s, 6s, 8s, Hatsu

static func type_of(tile_id: int) -> int:
	return tile_id >> 2

static func is_red_five(tile_id: int) -> bool:
	return tile_id == RED_5M_ID or tile_id == RED_5P_ID or tile_id == RED_5S_ID

static func suit_of_type(t: int) -> int:
	if t < 9:
		return 0 # Manzu
	if t < 18:
		return 1 # Pinzu
	if t < 27:
		return 2 # Souzu
	return 3 # Honors

static func num_of_type(t: int) -> int:
	if t < 27:
		return (t % 9) + 1
	return (t - 27) + 1

static func is_honor(t: int) -> bool:
	return t >= 27

static func is_wind(t: int) -> bool:
	return t >= 27 and t <= 30

static func is_dragon(t: int) -> bool:
	return t >= 31 and t <= 33

static func is_terminal(t: int) -> bool:
	return t < 27 and ((t % 9) == 0 or (t % 9) == 8)

static func is_yaochuu(t: int) -> bool:
	return t >= 27 or (t % 9) == 0 or (t % 9) == 8

static func is_simple(t: int) -> bool:
	return not is_yaochuu(t)

static func is_green(t: int) -> bool:
	return t in GREEN_TYPES

static func type_code(t: int) -> String:
	var s := suit_of_type(t)
	var n := num_of_type(t)
	match s:
		0: return "%dm" % n
		1: return "%dp" % n
		2: return "%ds" % n
		_: return "%dz" % n

static func code_of(tile_id: int, aka_enabled: bool = true) -> String:
	if aka_enabled:
		if tile_id == RED_5M_ID:
			return "0m"
		if tile_id == RED_5P_ID:
			return "0p"
		if tile_id == RED_5S_ID:
			return "0s"
	return type_code(type_of(tile_id))

static func next_dora_type(indicator_type: int, is_sanma: bool = false) -> int:
	if is_sanma and indicator_type == 0:
		# In 3-player Sanma (2m..8m removed), 1m wraps directly to 9m!
		return 8
	if indicator_type < 27:
		var suit_base := (indicator_type / 9) * 9
		return suit_base + ((indicator_type + 1) % 9)
	if indicator_type <= 30:
		return 27 + ((indicator_type - 27 + 1) % 4)
	return 31 + ((indicator_type - 31 + 1) % 3)

static func counts34_from_ids(ids: Array[int]) -> Array[int]:
	var c: Array[int] = []
	c.resize(34)
	c.fill(0)
	for tid in ids:
		c[tid >> 2] += 1
	return c

static func sort_ids(ids: Array[int]) -> void:
	ids.sort_custom(func(a: int, b: int) -> bool:
		var ta := a >> 2
		var tb := b >> 2
		if ta != tb:
			return ta < tb
		return a < b
	)

static func parse_hand_notation(notation: String) -> Array[int]:
	## Helper for unit tests: e.g. "123m456p789s11z0p" -> unique tile IDs
	var result: Array[int] = []
	var used := {}
	var buf: Array[String] = []
	for i in range(notation.length()):
		var ch := notation.substr(i, 1)
		if ch >= "0" and ch <= "9":
			buf.append(ch)
		elif ch in ["m", "p", "s", "z"]:
			var suit_off := 0 if ch == "m" else (9 if ch == "p" else (18 if ch == "s" else 27))
			for d in buf:
				var tid := -1
				if d == "0":
					tid = RED_5M_ID if ch == "m" else (RED_5P_ID if ch == "p" else RED_5S_ID)
					used[tid] = true
				else:
					var t := suit_off + (int(d) - 1)
					for k in range(4):
						var cand := t * 4 + k
						# Skip red-5 slot unless explicitly asked via '0'
						if (cand == RED_5M_ID or cand == RED_5P_ID or cand == RED_5S_ID) and k == 0:
							continue
						if not used.has(cand):
							tid = cand
							used[cand] = true
							break
					if tid == -1:
						# Fallback to slot 0 if all 3 normal fives used
						var cand0 := t * 4
						if not used.has(cand0):
							tid = cand0
							used[cand0] = true
				if tid != -1:
					result.append(tid)
			buf.clear()
	return result
