class_name ShantenCalc
extends RefCounted
## Fast, exact Japanese Riichi Mahjong Shanten & Ukeire calculator.
## Uses independent per-suit decomposition with static memoization (< 0.05 ms per call).
## Supports Standard hands (0..4 melds), Chiitoitsu (7 pairs), and Kokushi Musou (13 orphans).

## Memoization cache: suit_key (int) -> Array of Vector2i(mentsu, taatsu) Pareto-optimal pairs
static var _suit_cache: Dictionary = {}

static func calc_shanten(counts34: Array[int], meld_count: int = 0) -> int:
	var best := _calc_standard(counts34, meld_count)
	if meld_count == 0:
		best = mini(best, calc_chiitoi_shanten(counts34))
		best = mini(best, calc_kokushi_shanten(counts34))
	return best

static func calc_chiitoi_shanten(counts34: Array[int]) -> int:
	var pairs := 0
	var kinds := 0
	for t in range(34):
		var c := counts34[t]
		if c >= 2:
			pairs += 1
		if c >= 1:
			kinds += 1
	var sh := 6 - pairs
	if kinds < 7:
		sh += (7 - kinds)
	return sh

static func calc_kokushi_shanten(counts34: Array[int]) -> int:
	var kinds := 0
	var has_pair := false
	for t in MahjongTile.TERMINALS_AND_HONORS:
		var c := counts34[t]
		if c >= 1:
			kinds += 1
			if c >= 2:
				has_pair = true
	return 13 - kinds - (1 if has_pair else 0)

static func _calc_standard(counts34: Array[int], meld_count: int) -> int:
	var c := counts34.duplicate()
	var best := _eval_no_fixed_pair(c, meld_count, 0)
	for t in range(34):
		if c[t] >= 2:
			c[t] -= 2
			var sh := _eval_no_fixed_pair(c, meld_count, 1)
			c[t] += 2
			if sh < best:
				best = sh
				if best == -1:
					return -1
	return best

static func _eval_no_fixed_pair(c: Array[int], meld_count: int, has_pair: int) -> int:
	# Honors contribute deterministically: >=3 -> 1 mentsu, ==2 -> 1 taatsu
	var h_m := meld_count
	var h_t := 0
	for t in range(27, 34):
		var v := c[t]
		if v >= 3:
			h_m += 1
		elif v == 2:
			h_t += 1

	var s0 := _get_suit_mt(c, 0)
	var s1 := _get_suit_mt(c, 9)
	var s2 := _get_suit_mt(c, 18)

	var best := 8
	for a in s0:
		for b in s1:
			var m01: int = h_m + a.x + b.x
			var t01: int = h_t + a.y + b.y
			for d in s2:
				var m: int = m01 + d.x
				var ta: int = mini(t01 + d.y, 4 - m)
				var sh := 8 - 2 * m - ta - has_pair
				if sh < best:
					best = sh
	return best

static func _get_suit_mt(c: Array[int], offset: int) -> Array[Vector2i]:
	var key := 0
	for i in range(9):
		key = key * 5 + c[offset + i]
	if _suit_cache.has(key):
		return _suit_cache[key]

	var arr: Array[int] = [
		c[offset], c[offset + 1], c[offset + 2],
		c[offset + 3], c[offset + 4], c[offset + 5],
		c[offset + 6], c[offset + 7], c[offset + 8],
	]
	# best_t_for_m[m] = max taatsu achievable with exactly m mentsu in this suit
	var best_t: Array[int] = [-1, -1, -1, -1, -1]
	_suit_dfs(arr, 0, 0, 0, best_t)

	# Keep only Pareto-optimal (m, t) pairs
	var out: Array[Vector2i] = []
	for m in range(4, -1, -1):
		if best_t[m] >= 0:
			var dominated := false
			for prev in out:
				# prev has higher m; if 2*prev.x + prev.y >= 2*m + best_t[m] and prev.x + prev.y >= m + best_t[m]
				if prev.x >= m and (prev.x + prev.y) >= (m + best_t[m]) and (2 * prev.x + prev.y) >= (2 * m + best_t[m]):
					dominated = true
					break
			if not dominated:
				out.append(Vector2i(m, best_t[m]))
	if out.is_empty():
		out.append(Vector2i(0, 0))
	_suit_cache[key] = out
	return out

static func _suit_dfs(arr: Array[int], idx: int, m: int, t: int, best_t: Array[int]) -> void:
	while idx < 9 and arr[idx] == 0:
		idx += 1
	if idx >= 9:
		if t > best_t[m]:
			best_t[m] = t
		return

	# 1. Triplet
	if arr[idx] >= 3:
		arr[idx] -= 3
		_suit_dfs(arr, idx, m + 1, t, best_t)
		arr[idx] += 3

	# 2. Sequence
	if idx <= 6 and arr[idx + 1] > 0 and arr[idx + 2] > 0:
		arr[idx] -= 1
		arr[idx + 1] -= 1
		arr[idx + 2] -= 1
		_suit_dfs(arr, idx, m + 1, t, best_t)
		arr[idx] += 1
		arr[idx + 1] += 1
		arr[idx + 2] += 1

	# 3. Taatsu (Pair / Adjacent / Gap)
	if m + t < 4:
		if arr[idx] >= 2:
			arr[idx] -= 2
			_suit_dfs(arr, idx, m, t + 1, best_t)
			arr[idx] += 2
		if idx <= 7 and arr[idx + 1] > 0:
			arr[idx] -= 1
			arr[idx + 1] -= 1
			_suit_dfs(arr, idx, m, t + 1, best_t)
			arr[idx] += 1
			arr[idx + 1] += 1
		if idx <= 6 and arr[idx + 2] > 0:
			arr[idx] -= 1
			arr[idx + 2] -= 1
			_suit_dfs(arr, idx, m, t + 1, best_t)
			arr[idx] += 1
			arr[idx + 2] += 1

	# 4. Skip tile
	var saved := arr[idx]
	arr[idx] = 0
	_suit_dfs(arr, idx + 1, m, t, best_t)
	arr[idx] = saved

static func get_tenpai_waits(counts34: Array[int], meld_count: int = 0) -> Array[int]:
	var waits: Array[int] = []
	var base_sh := calc_shanten(counts34, meld_count)
	if base_sh > 0:
		return waits
	var c := counts34.duplicate()
	for t in range(34):
		if c[t] >= 4:
			continue
		c[t] += 1
		if calc_shanten(c, meld_count) == -1:
			waits.append(t)
		c[t] -= 1
	return waits

static func calc_ukeire(counts34: Array[int], meld_count: int, visible34: Array[int]) -> Dictionary:
	var sh := calc_shanten(counts34, meld_count)
	var tiles: Array[int] = []
	var live_count := 0
	var c := counts34.duplicate()

	# Candidate filter: only tiles that can plausibly reduce shanten
	var check_kokushi := (meld_count == 0 and calc_kokushi_shanten(c) <= sh + 1)
	for t in range(34):
		if c[t] >= 4:
			continue
		if not _is_candidate_tile(c, t, check_kokushi):
			continue
		c[t] += 1
		var next_sh := calc_shanten(c, meld_count)
		c[t] -= 1
		if next_sh < sh:
			tiles.append(t)
			live_count += maxi(0, 4 - visible34[t])
	return {"shanten": sh, "tiles": tiles, "count": live_count}

static func _is_candidate_tile(c: Array[int], t: int, check_kokushi: bool) -> bool:
	if c[t] > 0:
		return true
	if check_kokushi and MahjongTile.is_yaochuu(t):
		return true
	if t < 27:
		var pos := t % 9
		if pos >= 1 and c[t - 1] > 0: return true
		if pos >= 2 and c[t - 2] > 0: return true
		if pos <= 7 and c[t + 1] > 0: return true
		if pos <= 6 and c[t + 2] > 0: return true
	return false

static func analyze_discards(hand_ids: Array[int], meld_count: int, visible34: Array[int]) -> Array[Dictionary]:
	var counts := MahjongTile.counts34_from_ids(hand_ids)
	var seen_types := {}
	var results: Array[Dictionary] = []
	for tid in hand_ids:
		var t := tid >> 2
		if seen_types.has(t):
			continue
		seen_types[t] = true
		counts[t] -= 1
		var uk := calc_ukeire(counts, meld_count, visible34)
		counts[t] += 1
		results.append({
			"tile_type": t,
			"shanten": uk["shanten"],
			"ukeire_count": uk["count"],
			"ukeire_tiles": uk["tiles"],
		})
	results.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["shanten"] != b["shanten"]:
			return a["shanten"] < b["shanten"]
		return a["ukeire_count"] > b["ukeire_count"]
	)
	return results
