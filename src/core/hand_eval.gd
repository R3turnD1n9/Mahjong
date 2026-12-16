class_name HandEval
extends RefCounted
## Complete Japanese Riichi Mahjong Hand Decomposer, Yaku Evaluator, Fu & Score Calculator.
##
## Meld dictionary format:
##   {"type": "chi"|"pon"|"ankan"|"daiminkan"|"shouminkan", "tiles": Array[int], "called_tile": int, "from_seat": int}
##
## Context dictionary format:
##   {
##     "is_tsumo": bool,
##     "seat_wind": int (0=E,1=S,2=W,3=N),
##     "round_wind": int (0=E,1=S,2=W,3=N),
##     "is_riichi": bool,
##     "is_double_riichi": bool,
##     "is_ippatsu": bool,
##     "is_haitei": bool,
##     "is_houtei": bool,
##     "is_rinshan": bool,
##     "is_chankan": bool,
##     "is_tenhou": bool,
##     "is_chiihou": bool,
##     "dora_indicators": Array[int],      # tile_ids
##     "ura_dora_indicators": Array[int],  # tile_ids (counted only if is_riichi)
##     "kuitan_allowed": bool,
##     "aka_dora_enabled": bool,
##   }

static func evaluate(closed_ids: Array[int], melds: Array, win_tile_id: int, ctx: Dictionary) -> Dictionary:
	var result := {
		"valid": false,
		"han": 0,
		"fu": 0,
		"yakuman_mult": 0,
		"yaku": [],          # Array of {"key": String, "han": int, "is_yakuman": bool}
		"limit_key": "",     # "", "limit_mangan", ...
		"base_points": 0,
		"ron_points": 0,
		"tsumo_dealer": 0,   # What dealer pays on non-dealer tsumo
		"tsumo_non_dealer": 0, # What each non-dealer pays (or each player if dealer tsumo)
		"total_win_points": 0,
	}

	var is_closed := _is_hand_closed(melds)
	var counts := MahjongTile.counts34_from_ids(closed_ids)
	var win_type := MahjongTile.type_of(win_tile_id)
	var is_dealer := int(ctx.get("seat_wind", 0)) == 0
	var is_tsumo := bool(ctx.get("is_tsumo", false))

	# Collect all tiles (closed + melds) for global yaku & dora counting
	var all_ids: Array[int] = closed_ids.duplicate()
	for m in melds:
		for tid in m["tiles"]:
			all_ids.append(tid)
	var all_counts := MahjongTile.counts34_from_ids(all_ids)

	var candidates: Array[Dictionary] = []

	# 1. Check Kokushi Musou (Thirteen Orphans)
	if melds.is_empty() and _is_kokushi(counts):
		candidates.append(_eval_kokushi(counts, win_type, ctx, is_dealer, is_tsumo))

	# 2. Check Chiitoitsu (Seven Pairs)
	if melds.is_empty() and _is_chiitoitsu(counts):
		candidates.append(_eval_chiitoitsu(counts, all_ids, all_counts, ctx, is_dealer, is_tsumo))

	# 3. Check all Standard 4-mentsu + 1-jantou decompositions
	var decomps := _decompose_standard(counts, 4 - melds.size())
	for d in decomps:
		# For each decomposition, evaluate all valid interpretations of which group received win_tile
		var wait_variants := _get_wait_variants(d["pair"], d["mentsu"], win_type, is_tsumo)
		for wv in wait_variants:
			candidates.append(_eval_standard(
				d["pair"], d["mentsu"], melds, all_ids, all_counts,
				win_type, wv, is_closed, ctx, is_dealer, is_tsumo
			))

	# Pick the valid candidate with maximum total_win_points (tie-break by han, then fu)
	var best: Dictionary = result
	for cand in candidates:
		if not cand["valid"]:
			continue
		if not best["valid"]:
			best = cand
		elif cand["total_win_points"] > best["total_win_points"]:
			best = cand
		elif cand["total_win_points"] == best["total_win_points"] and cand["han"] > best["han"]:
			best = cand
	return best

static func _is_hand_closed(melds: Array) -> bool:
	for m in melds:
		if m["type"] != "ankan":
			return false
	return true

static func _is_kokushi(counts: Array[int]) -> bool:
	var pair_found := false
	for t in range(34):
		if t in MahjongTile.TERMINALS_AND_HONORS:
			if counts[t] == 0 or counts[t] > 2:
				return false
			if counts[t] == 2:
				if pair_found:
					return false
				pair_found = true
		else:
			if counts[t] > 0:
				return false
	return pair_found

static func _is_chiitoitsu(counts: Array[int]) -> bool:
	var pairs := 0
	for t in range(34):
		if counts[t] == 2:
			pairs += 1
		elif counts[t] != 0:
			return false
	return pairs == 7

static func _decompose_standard(counts: Array[int], needed_mentsu: int) -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	var seen_keys := {}
	var c := counts.duplicate()
	for pair_t in range(34):
		if c[pair_t] >= 2:
			c[pair_t] -= 2
			var current_mentsu: Array = []
			_extract_mentsu_rec(c, 0, needed_mentsu, current_mentsu, pair_t, results, seen_keys)
			c[pair_t] += 2
	return results

static func _extract_mentsu_rec(
	c: Array[int], start_idx: int, needed: int, acc: Array,
	pair_t: int, results: Array[Dictionary], seen_keys: Dictionary
) -> void:
	var idx := start_idx
	while idx < 34 and c[idx] == 0:
		idx += 1
	if idx >= 34:
		if acc.size() == needed:
			var sig := str(pair_t) + "|"
			for g in acc:
				sig += "%s:%d," % [g["kind"], g["tile"]]
			if not seen_keys.has(sig):
				seen_keys[sig] = true
				results.append({"pair": pair_t, "mentsu": acc.duplicate(true)})
		return

	# Try triplet
	if c[idx] >= 3:
		c[idx] -= 3
		acc.append({"kind": "koutsu", "tile": idx, "open": false})
		_extract_mentsu_rec(c, idx, needed, acc, pair_t, results, seen_keys)
		acc.pop_back()
		c[idx] += 3

	# Try sequence
	if idx < 27 and (idx % 9) <= 6 and c[idx + 1] > 0 and c[idx + 2] > 0:
		c[idx] -= 1
		c[idx + 1] -= 1
		c[idx + 2] -= 1
		acc.append({"kind": "shuntsu", "tile": idx, "open": false})
		_extract_mentsu_rec(c, idx, needed, acc, pair_t, results, seen_keys)
		acc.pop_back()
		c[idx] += 1
		c[idx + 1] += 1
		c[idx + 2] += 1

static func _get_wait_variants(pair_t: int, closed_mentsu: Array, win_type: int, is_tsumo: bool) -> Array[Dictionary]:
	## Returns possible wait interpretations: {"wait_type": "ryanmen"|"shanpon"|"kanchan"|"penchan"|"tanki", "ron_opened_idx": int}
	var variants: Array[Dictionary] = []
	if pair_t == win_type:
		variants.append({"wait_type": "tanki", "ron_opened_idx": -1})

	for i in range(closed_mentsu.size()):
		var g: Dictionary = closed_mentsu[i]
		if g["kind"] == "koutsu" and g["tile"] == win_type:
			variants.append({"wait_type": "shanpon", "ron_opened_idx": (-1 if is_tsumo else i)})
		elif g["kind"] == "shuntsu":
			var base: int = g["tile"]
			if win_type == base or win_type == base + 1 or win_type == base + 2:
				var wt := "ryanmen"
				var base_num := (base % 9) + 1
				if win_type == base + 1:
					wt = "kanchan"
				elif (win_type == base + 2 and base_num == 1) or (win_type == base and base_num == 7):
					wt = "penchan"
				variants.append({"wait_type": wt, "ron_opened_idx": -1})

	if variants.is_empty():
		variants.append({"wait_type": "ryanmen", "ron_opened_idx": -1})
	return variants

static func _eval_kokushi(counts: Array[int], win_type: int, ctx: Dictionary, is_dealer: bool, is_tsumo: bool) -> Dictionary:
	var yaku: Array = []
	var yk_mult := 0
	if bool(ctx.get("is_tenhou", false)):
		yaku.append({"key": "yaku_tenhou", "han": 13, "is_yakuman": true})
		yk_mult += 1
	elif bool(ctx.get("is_chiihou", false)):
		yaku.append({"key": "yaku_chiihou", "han": 13, "is_yakuman": true})
		yk_mult += 1

	if counts[win_type] == 2:
		yaku.append({"key": "yaku_kokushi_13", "han": 26, "is_yakuman": true})
		yk_mult += 2
	else:
		yaku.append({"key": "yaku_kokushi", "han": 13, "is_yakuman": true})
		yk_mult += 1
	return _finalize_score(yaku, 13 * yk_mult, 0, yk_mult, is_dealer, is_tsumo, bool(ctx.get("is_sanma", false)))

static func _eval_chiitoitsu(
	counts: Array[int], all_ids: Array[int], all_counts: Array[int],
	ctx: Dictionary, is_dealer: bool, is_tsumo: bool
) -> Dictionary:
	var yaku: Array = []
	var yk_mult := 0

	# Yakuman checks compatible with Chiitoitsu
	if bool(ctx.get("is_tenhou", false)):
		yaku.append({"key": "yaku_tenhou", "han": 13, "is_yakuman": true})
		yk_mult += 1
	elif bool(ctx.get("is_chiihou", false)):
		yaku.append({"key": "yaku_chiihou", "han": 13, "is_yakuman": true})
		yk_mult += 1

	if _is_all_honors(all_counts):
		yaku.append({"key": "yaku_tsuuiisou", "han": 13, "is_yakuman": true})
		yk_mult += 1

	var is_sanma := bool(ctx.get("is_sanma", false))
	if yk_mult > 0:
		return _finalize_score(yaku, 13 * yk_mult, 25, yk_mult, is_dealer, is_tsumo, is_sanma)

	# Standard Chiitoitsu yaku
	var han := 0
	yaku.append({"key": "yaku_chiitoitsu", "han": 2, "is_yakuman": false})
	han += 2

	han += _add_situational_yaku(yaku, true, ctx)

	if _is_tanyao(all_counts):
		yaku.append({"key": "yaku_tanyao", "han": 1, "is_yakuman": false})
		han += 1
	if _is_all_terminals_and_honors(all_counts):
		yaku.append({"key": "yaku_honroutou", "han": 2, "is_yakuman": false})
		han += 2

	var flush := _flush_type(all_counts)
	if flush == 2:
		yaku.append({"key": "yaku_chinitsu", "han": 6, "is_yakuman": false})
		han += 6
	elif flush == 1:
		yaku.append({"key": "yaku_honitsu", "han": 3, "is_yakuman": false})
		han += 3

	han += _add_dora_yaku(yaku, all_ids, ctx)
	return _finalize_score(yaku, han, 25, 0, is_dealer, is_tsumo, is_sanma)

static func _eval_standard(
	pair_t: int, closed_mentsu: Array, open_melds: Array,
	all_ids: Array[int], all_counts: Array[int],
	win_type: int, wait_variant: Dictionary, is_closed: bool,
	ctx: Dictionary, is_dealer: bool, is_tsumo: bool
) -> Dictionary:
	var wait_type: String = wait_variant["wait_type"]
	var ron_opened_idx: int = wait_variant["ron_opened_idx"]

	# Build unified mentsu list (4 total)
	# Each entry: {"kind": "shuntsu"|"koutsu"|"kantsu", "tile": int, "open": bool}
	var all_mentsu: Array = []
	var closed_triplets := 0
	var kan_count := 0

	for i in range(closed_mentsu.size()):
		var g: Dictionary = closed_mentsu[i]
		var is_open := (i == ron_opened_idx)
		all_mentsu.append({"kind": g["kind"], "tile": g["tile"], "open": is_open})
		if g["kind"] == "koutsu" and not is_open:
			closed_triplets += 1

	for m in open_melds:
		var mtype: String = m["type"]
		var tiles: Array = m["tiles"]
		var t0 := MahjongTile.type_of(tiles[0])
		if mtype == "chi":
			var min_t := t0
			for tid in tiles:
				min_t = mini(min_t, MahjongTile.type_of(tid))
			all_mentsu.append({"kind": "shuntsu", "tile": min_t, "open": true})
		elif mtype == "pon":
			all_mentsu.append({"kind": "koutsu", "tile": t0, "open": true})
		elif mtype == "ankan":
			all_mentsu.append({"kind": "kantsu", "tile": t0, "open": false})
			closed_triplets += 1
			kan_count += 1
		else: # daiminkan / shouminkan
			all_mentsu.append({"kind": "kantsu", "tile": t0, "open": true})
			kan_count += 1

	# ==================== 1. YAKUMAN CHECKS ====================
	var yk_list: Array = []
	var yk_mult := 0

	if bool(ctx.get("is_tenhou", false)):
		yk_list.append({"key": "yaku_tenhou", "han": 13, "is_yakuman": true})
		yk_mult += 1
	elif bool(ctx.get("is_chiihou", false)):
		yk_list.append({"key": "yaku_chiihou", "han": 13, "is_yakuman": true})
		yk_mult += 1

	if is_closed and closed_triplets == 4:
		if wait_type == "tanki":
			yk_list.append({"key": "yaku_suuankou_tanki", "han": 26, "is_yakuman": true})
			yk_mult += 2
		else:
			yk_list.append({"key": "yaku_suuankou", "han": 13, "is_yakuman": true})
			yk_mult += 1

	var dragon_trips := 0
	var wind_trips := 0
	for g in all_mentsu:
		if g["kind"] != "shuntsu":
			if MahjongTile.is_dragon(g["tile"]):
				dragon_trips += 1
			elif MahjongTile.is_wind(g["tile"]):
				wind_trips += 1

	if dragon_trips == 3:
		yk_list.append({"key": "yaku_daisangen", "han": 13, "is_yakuman": true})
		yk_mult += 1
	if wind_trips == 4:
		yk_list.append({"key": "yaku_daisuushii", "han": 26, "is_yakuman": true})
		yk_mult += 2
	elif wind_trips == 3 and MahjongTile.is_wind(pair_t):
		yk_list.append({"key": "yaku_shousuushii", "han": 13, "is_yakuman": true})
		yk_mult += 1

	if _is_all_honors(all_counts):
		yk_list.append({"key": "yaku_tsuuiisou", "han": 13, "is_yakuman": true})
		yk_mult += 1
	if _is_all_terminals(all_counts):
		yk_list.append({"key": "yaku_chinroutou", "han": 13, "is_yakuman": true})
		yk_mult += 1
	if _is_all_green(all_counts):
		yk_list.append({"key": "yaku_ryuuiisou", "han": 13, "is_yakuman": true})
		yk_mult += 1
	if kan_count == 4:
		yk_list.append({"key": "yaku_suukantsu", "han": 13, "is_yakuman": true})
		yk_mult += 1
	if is_closed and open_melds.is_empty():
		var chuuren := _check_chuuren(all_counts, win_type)
		if chuuren == 2:
			yk_list.append({"key": "yaku_chuuren_9", "han": 26, "is_yakuman": true})
			yk_mult += 2
		elif chuuren == 1:
			yk_list.append({"key": "yaku_chuuren", "han": 13, "is_yakuman": true})
			yk_mult += 1

	var is_sanma := bool(ctx.get("is_sanma", false))
	if yk_mult > 0:
		return _finalize_score(yk_list, 13 * yk_mult, 0, yk_mult, is_dealer, is_tsumo, is_sanma)

	# ==================== 2. STANDARD YAKU CHECKS ====================
	var yaku: Array = []
	var han := 0
	var seat_wind_t := 27 + int(ctx.get("seat_wind", 0))
	var round_wind_t := 27 + int(ctx.get("round_wind", 0))
	var kuitan_allowed := bool(ctx.get("kuitan_allowed", true))

	han += _add_situational_yaku(yaku, is_closed, ctx)

	# Tanyao (All Simples)
	if _is_tanyao(all_counts) and (is_closed or kuitan_allowed):
		yaku.append({"key": "yaku_tanyao", "han": 1, "is_yakuman": false})
		han += 1

	# Pinfu check
	var all_shuntsu := true
	for g in all_mentsu:
		if g["kind"] != "shuntsu":
			all_shuntsu = false
			break
	var pair_is_yakuhai := (
		pair_t == seat_wind_t or pair_t == round_wind_t or MahjongTile.is_dragon(pair_t)
	)
	var is_pinfu := is_closed and all_shuntsu and (not pair_is_yakuhai) and wait_type == "ryanmen"
	if is_pinfu:
		yaku.append({"key": "yaku_pinfu", "han": 1, "is_yakuman": false})
		han += 1

	# Iipeikou / Ryanpeikou (closed only)
	if is_closed:
		var seq_counts := {}
		for g in all_mentsu:
			if g["kind"] == "shuntsu":
				seq_counts[g["tile"]] = int(seq_counts.get(g["tile"], 0)) + 1
		var identical_pairs := 0
		for v in seq_counts.values():
			identical_pairs += int(v) / 2
		if identical_pairs == 2:
			yaku.append({"key": "yaku_ryanpeikou", "han": 3, "is_yakuman": false})
			han += 3
		elif identical_pairs == 1:
			yaku.append({"key": "yaku_iipeikou", "han": 1, "is_yakuman": false})
			han += 1

	# Yakuhai (Seat Wind, Round Wind, Dragons)
	for g in all_mentsu:
		if g["kind"] != "shuntsu":
			var gt: int = g["tile"]
			if gt == seat_wind_t:
				yaku.append({"key": "yaku_yakuhai_seat", "han": 1, "is_yakuman": false})
				han += 1
			if gt == round_wind_t:
				yaku.append({"key": "yaku_yakuhai_round", "han": 1, "is_yakuman": false})
				han += 1
			if gt == 31:
				yaku.append({"key": "yaku_yakuhai_haku", "han": 1, "is_yakuman": false})
				han += 1
			elif gt == 32:
				yaku.append({"key": "yaku_yakuhai_hatsu", "han": 1, "is_yakuman": false})
				han += 1
			elif gt == 33:
				yaku.append({"key": "yaku_yakuhai_chun", "han": 1, "is_yakuman": false})
				han += 1

	# Sanshoku Doujun (Mixed Triple Sequence)
	if _has_sanshoku_doujun(all_mentsu):
		var h := 2 if is_closed else 1
		yaku.append({"key": "yaku_sanshoku_doujun", "han": h, "is_yakuman": false})
		han += h

	# Ittsuu (Pure Straight)
	if _has_ittsuu(all_mentsu):
		var h := 2 if is_closed else 1
		yaku.append({"key": "yaku_ittsuu", "han": h, "is_yakuman": false})
		han += h

	# Toitoi (All Triplets)
	var all_trips := true
	for g in all_mentsu:
		if g["kind"] == "shuntsu":
			all_trips = false
			break
	if all_trips:
		yaku.append({"key": "yaku_toitoi", "han": 2, "is_yakuman": false})
		han += 2

	# Sanankou (Three Concealed Triplets)
	if closed_triplets == 3:
		yaku.append({"key": "yaku_sanankou", "han": 2, "is_yakuman": false})
		han += 2

	# Sanshoku Doukou (Triple Triplets)
	if _has_sanshoku_doukou(all_mentsu):
		yaku.append({"key": "yaku_sanshoku_doukou", "han": 2, "is_yakuman": false})
		han += 2

	# Sankantsu (Three Quads)
	if kan_count == 3:
		yaku.append({"key": "yaku_sankantsu", "han": 2, "is_yakuman": false})
		han += 2

	# Shousangen (Little Three Dragons)
	if dragon_trips == 2 and MahjongTile.is_dragon(pair_t):
		yaku.append({"key": "yaku_shousangen", "han": 2, "is_yakuman": false})
		han += 2

	# Honroutou / Junchan / Chanta
	if _is_all_terminals_and_honors(all_counts):
		yaku.append({"key": "yaku_honroutou", "han": 2, "is_yakuman": false})
		han += 2
	else:
		var outside_level := _outside_hand_level(pair_t, all_mentsu)
		if outside_level == 2:
			var h := 3 if is_closed else 2
			yaku.append({"key": "yaku_junchan", "han": h, "is_yakuman": false})
			han += h
		elif outside_level == 1:
			var h := 2 if is_closed else 1
			yaku.append({"key": "yaku_chanta", "han": h, "is_yakuman": false})
			han += h

	# Honitsu / Chinitsu
	var flush := _flush_type(all_counts)
	if flush == 2:
		var h := 6 if is_closed else 5
		yaku.append({"key": "yaku_chinitsu", "han": h, "is_yakuman": false})
		han += h
	elif flush == 1:
		var h := 3 if is_closed else 2
		yaku.append({"key": "yaku_honitsu", "han": h, "is_yakuman": false})
		han += h

	# Must have at least 1 real yaku BEFORE counting Dora!
	if han == 0:
		return {"valid": false, "han": 0, "fu": 0, "yakuman_mult": 0, "yaku": [], "limit_key": "", "base_points": 0, "ron_points": 0, "tsumo_dealer": 0, "tsumo_non_dealer": 0, "total_win_points": 0}

	# Add Dora / Aka-Dora / Ura-Dora
	han += _add_dora_yaku(yaku, all_ids, ctx)

	# ==================== 3. FU CALCULATION ====================
	var fu := 20
	if is_pinfu and is_tsumo:
		fu = 20
	else:
		if is_closed and not is_tsumo:
			fu += 10 # Menzen-kafu
		elif is_tsumo:
			fu += 2  # Tsumo fu
		# Pair fu
		if pair_t == seat_wind_t:
			fu += 2
		if pair_t == round_wind_t:
			fu += 2
		if MahjongTile.is_dragon(pair_t):
			fu += 2
		# Wait fu
		if wait_type in ["kanchan", "penchan", "tanki"]:
			fu += 2
		# Mentsu fu
		for g in all_mentsu:
			if g["kind"] == "shuntsu":
				continue
			var base_f := 2 if g["kind"] == "koutsu" else 8
			if not g["open"]:
				base_f *= 2
			if MahjongTile.is_yaochuu(g["tile"]):
				base_f *= 2
			fu += base_f
		# Open pinfu minimum 30 fu
		if not is_closed and fu == 20:
			fu = 30
		# Round up to next multiple of 10
		fu = int(ceil(float(fu) / 10.0)) * 10

	return _finalize_score(yaku, han, fu, 0, is_dealer, is_tsumo, is_sanma)

static func _add_situational_yaku(yaku: Array, is_closed: bool, ctx: Dictionary) -> int:
	var han := 0
	if bool(ctx.get("is_double_riichi", false)):
		yaku.append({"key": "yaku_double_riichi", "han": 2, "is_yakuman": false})
		han += 2
	elif bool(ctx.get("is_riichi", false)):
		yaku.append({"key": "yaku_riichi", "han": 1, "is_yakuman": false})
		han += 1
	if bool(ctx.get("is_ippatsu", false)):
		yaku.append({"key": "yaku_ippatsu", "han": 1, "is_yakuman": false})
		han += 1
	if is_closed and bool(ctx.get("is_tsumo", false)):
		yaku.append({"key": "yaku_tsumo", "han": 1, "is_yakuman": false})
		han += 1
	if bool(ctx.get("is_haitei", false)):
		yaku.append({"key": "yaku_haitei", "han": 1, "is_yakuman": false})
		han += 1
	if bool(ctx.get("is_houtei", false)):
		yaku.append({"key": "yaku_houtei", "han": 1, "is_yakuman": false})
		han += 1
	if bool(ctx.get("is_rinshan", false)):
		yaku.append({"key": "yaku_rinshan", "han": 1, "is_yakuman": false})
		han += 1
	if bool(ctx.get("is_chankan", false)):
		yaku.append({"key": "yaku_chankan", "han": 1, "is_yakuman": false})
		han += 1
	return han

static func _add_dora_yaku(yaku: Array, all_ids: Array[int], ctx: Dictionary) -> int:
	var total := 0
	var is_sanma := bool(ctx.get("is_sanma", false))
	var kita_ids: Array = ctx.get("kita_tiles", [])
	# Extracted Kita (North) tiles count toward Dora / Ura-Dora in addition to +1 han each
	var dora_pool: Array[int] = all_ids.duplicate()
	for ktid in kita_ids:
		dora_pool.append(int(ktid))

	var dora_ind: Array = ctx.get("dora_indicators", [])
	var dora_cnt := 0
	for ind_id in dora_ind:
		var dt := MahjongTile.next_dora_type(MahjongTile.type_of(int(ind_id)), is_sanma)
		for tid in dora_pool:
			if MahjongTile.type_of(tid) == dt:
				dora_cnt += 1
	var dora_mult: int = int(ctx.get("dora_multiplier", 1))
	if dora_cnt > 0:
		var effective_dora := dora_cnt * dora_mult
		yaku.append({"key": "yaku_dora", "han": effective_dora, "is_yakuman": false})
		total += effective_dora

	if bool(ctx.get("aka_dora_enabled", true)):
		var aka_cnt := 0
		for tid in all_ids:
			if MahjongTile.is_red_five(tid):
				aka_cnt += 1
		if aka_cnt > 0:
			yaku.append({"key": "yaku_aka_dora", "han": aka_cnt, "is_yakuman": false})
			total += aka_cnt

	if bool(ctx.get("is_riichi", false)) or bool(ctx.get("is_double_riichi", false)):
		var ura_ind: Array = ctx.get("ura_dora_indicators", [])
		var ura_cnt := 0
		for ind_id in ura_ind:
			var dt := MahjongTile.next_dora_type(MahjongTile.type_of(int(ind_id)), is_sanma)
			for tid in dora_pool:
				if MahjongTile.type_of(tid) == dt:
					ura_cnt += 1
		if ura_cnt > 0:
			var effective_ura := ura_cnt * dora_mult
			yaku.append({"key": "yaku_ura_dora", "han": effective_ura, "is_yakuman": false})
			total += effective_ura

	if not kita_ids.is_empty():
		yaku.append({"key": "yaku_kita", "han": kita_ids.size(), "is_yakuman": false})
		total += kita_ids.size()

	return total

static func _finalize_score(
	yaku: Array, han: int, fu: int, yk_mult: int, is_dealer: bool, is_tsumo: bool, is_sanma: bool = false
) -> Dictionary:
	var base := 0
	var limit_key := ""
	if yk_mult > 0:
		base = 8000 * yk_mult
		limit_key = "limit_double_yakuman" if yk_mult >= 2 else "limit_yakuman"
	elif han >= 13:
		base = 8000
		limit_key = "limit_yakuman"
	elif han >= 11:
		base = 6000
		limit_key = "limit_sanbaiman"
	elif han >= 8:
		base = 4000
		limit_key = "limit_baiman"
	elif han >= 6:
		base = 3000
		limit_key = "limit_haneman"
	elif han >= 5 or (han == 4 and fu >= 40) or (han == 3 and fu >= 70):
		base = 2000
		limit_key = "limit_mangan"
	else:
		base = fu * int(pow(2, han + 2))
		if base >= 2000:
			base = 2000
			limit_key = "limit_mangan"

	var ron_pts := _ceil100(base * (6 if is_dealer else 4))
	var tsumo_dealer := 0
	var tsumo_non_dealer := 0
	var total := ron_pts
	if is_tsumo:
		if is_dealer:
			tsumo_non_dealer = _ceil100(base * 2)
			total = tsumo_non_dealer * (2 if is_sanma else 3)
		else:
			tsumo_dealer = _ceil100(base * 2)
			tsumo_non_dealer = _ceil100(base)
			total = tsumo_dealer + tsumo_non_dealer * (1 if is_sanma else 2)

	return {
		"valid": true,
		"han": han,
		"fu": fu,
		"yakuman_mult": yk_mult,
		"yaku": yaku,
		"limit_key": limit_key,
		"base_points": base,
		"ron_points": ron_pts,
		"tsumo_dealer": tsumo_dealer,
		"tsumo_non_dealer": tsumo_non_dealer,
		"total_win_points": total,
	}

static func _ceil100(v: int) -> int:
	return int(ceil(float(v) / 100.0)) * 100

static func _is_tanyao(all_counts: Array[int]) -> bool:
	for t in MahjongTile.TERMINALS_AND_HONORS:
		if all_counts[t] > 0:
			return false
	return true

static func _is_all_honors(all_counts: Array[int]) -> bool:
	for t in range(27):
		if all_counts[t] > 0:
			return false
	return true

static func _is_all_terminals(all_counts: Array[int]) -> bool:
	for t in range(34):
		if all_counts[t] > 0 and not MahjongTile.is_terminal(t):
			return false
	return true

static func _is_all_terminals_and_honors(all_counts: Array[int]) -> bool:
	for t in range(34):
		if all_counts[t] > 0 and not MahjongTile.is_yaochuu(t):
			return false
	return true

static func _is_all_green(all_counts: Array[int]) -> bool:
	for t in range(34):
		if all_counts[t] > 0 and not MahjongTile.is_green(t):
			return false
	return true

static func _flush_type(all_counts: Array[int]) -> int:
	## Returns 2 for Chinitsu, 1 for Honitsu, 0 otherwise
	var suits := 0
	var has_honor := false
	for s in range(3):
		var found := false
		for i in range(9):
			if all_counts[s * 9 + i] > 0:
				found = true
				break
		if found:
			suits += 1
	for t in range(27, 34):
		if all_counts[t] > 0:
			has_honor = true
			break
	if suits == 1:
		return 1 if has_honor else 2
	return 0

static func _has_sanshoku_doujun(all_mentsu: Array) -> bool:
	var m_seq := {}
	var p_seq := {}
	var s_seq := {}
	for g in all_mentsu:
		if g["kind"] == "shuntsu":
			var t: int = g["tile"]
			var suit := t / 9
			var num := t % 9
			if suit == 0: m_seq[num] = true
			elif suit == 1: p_seq[num] = true
			elif suit == 2: s_seq[num] = true
	for num in m_seq.keys():
		if p_seq.has(num) and s_seq.has(num):
			return true
	return false

static func _has_sanshoku_doukou(all_mentsu: Array) -> bool:
	var m_tr := {}
	var p_tr := {}
	var s_tr := {}
	for g in all_mentsu:
		if g["kind"] != "shuntsu" and g["tile"] < 27:
			var t: int = g["tile"]
			var suit := t / 9
			var num := t % 9
			if suit == 0: m_tr[num] = true
			elif suit == 1: p_tr[num] = true
			elif suit == 2: s_tr[num] = true
	for num in m_tr.keys():
		if p_tr.has(num) and s_tr.has(num):
			return true
	return false

static func _has_ittsuu(all_mentsu: Array) -> bool:
	for s in range(3):
		var base := s * 9
		var has_123 := false
		var has_456 := false
		var has_789 := false
		for g in all_mentsu:
			if g["kind"] == "shuntsu":
				if g["tile"] == base: has_123 = true
				elif g["tile"] == base + 3: has_456 = true
				elif g["tile"] == base + 6: has_789 = true
		if has_123 and has_456 and has_789:
			return true
	return false

static func _outside_hand_level(pair_t: int, all_mentsu: Array) -> int:
	## Returns 2 for Junchan (pure terminals in every group), 1 for Chanta (terminals/honors in every group), 0 otherwise
	if not MahjongTile.is_yaochuu(pair_t):
		return 0
	var has_honor := MahjongTile.is_honor(pair_t)
	var has_seq := false
	for g in all_mentsu:
		var t: int = g["tile"]
		if g["kind"] == "shuntsu":
			has_seq = true
			var num := t % 9
			if num != 0 and num != 6: # Must be 123 or 789
				return 0
		else:
			if not MahjongTile.is_yaochuu(t):
				return 0
			if MahjongTile.is_honor(t):
				has_honor = true
	if not has_seq:
		return 0 # All triplets with yaochuu is Honroutou
	return 1 if has_honor else 2

static func _check_chuuren(all_counts: Array[int], win_type: int) -> int:
	## Returns 2 for 9-wait True Nine Gates, 1 for standard Nine Gates, 0 otherwise
	if _flush_type(all_counts) != 2:
		return 0
	var suit := win_type / 9
	var base := suit * 9
	var req := [3, 1, 1, 1, 1, 1, 1, 1, 3]
	var extra_pos := -1
	for i in range(9):
		var c := all_counts[base + i]
		if c < req[i]:
			return 0
		if c == req[i] + 1:
			if extra_pos != -1:
				return 0
			extra_pos = i
		elif c > req[i] + 1:
			return 0
	if extra_pos == -1:
		return 0
	return 2 if (base + extra_pos == win_type) else 1
