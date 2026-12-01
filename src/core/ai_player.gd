class_name AiPlayer
extends RefCounted
## Adjustable-difficulty single-player Riichi Mahjong AI with character playstyle weights.
## Difficulties: "easy", "normal", "hard"
## Character ai_profile keys: call_tendency, defense_bias, flush_weight, dama_bias, riichi_aggression

static func choose_self_action(
	engine: MatchEngine, seat: int, difficulty: String = "normal", profile: Dictionary = {}
) -> Dictionary:
	var acts := engine.get_self_actions(seat)

	# 1. Always take Tsumo win!
	if acts["can_tsumo"]:
		return {"action": "tsumo"}

	# 2. Kyuushu Kyuuhai (Nine Terminals) — Easy skips, Normal/Hard takes if bad hand
	if acts["can_kyuushu"] and difficulty != "easy":
		var sh := ShantenCalc.calc_shanten(MahjongTile.counts34_from_ids(engine.hands[seat]), engine.melds[seat].size())
		if sh >= 4:
			return {"action": "kyuushu"}

	# 2b. Sanma Kita (Extract North wind 4z as free +1 Dora + Rinshan draw)
	if not acts["kita_tiles"].is_empty():
		return {"action": "kita", "tile_id": int(acts["kita_tiles"][0])}

	# 3. If already in Riichi, consider Ankan (only if safe), else tsumogiri
	if engine.is_riichi[seat]:
		if not acts["ankan_types"].is_empty() and difficulty != "hard":
			return {"action": "ankan", "tile_type": acts["ankan_types"][0]}
		return {"action": "discard", "tile_id": engine.drawn_tile_id, "riichi": false}

	var visible := engine.get_visible_counts34(seat)
	var legal_discards := engine.get_legal_discards(seat)
	var defense_bias := float(profile.get("defense_bias", 0.5))
	var flush_weight := float(profile.get("flush_weight", 0.3))
	var dama_bias := float(profile.get("dama_bias", 0.2))
	var riichi_aggr := float(profile.get("riichi_aggression", 0.65))

	# 4. Consider Riichi declaration
	if acts["can_riichi"]:
		var best_r_tid := -1
		var best_r_waits := -1
		var h: Array[int] = engine.hands[seat]
		var counts := MahjongTile.counts34_from_ids(h)
		for tid in acts["riichi_discards"]:
			var t := int(tid) >> 2
			counts[t] -= 1
			var waits := ShantenCalc.get_tenpai_waits(counts, engine.melds[seat].size())
			counts[t] += 1
			var live := 0
			for wt in waits:
				live += maxi(0, 4 - visible[wt])
			if live > best_r_waits:
				best_r_waits = live
				best_r_tid = int(tid)

		var should_riichi := true
		if difficulty == "hard":
			# Consider Dama (silent tenpai) if already has strong hand + high dama_bias, or very weak wait late
			if best_r_waits <= 1 and engine.get_wall_remaining() < 16:
				should_riichi = false
			elif dama_bias > 0.35 and _has_guaranteed_high_yaku(engine, seat, best_r_tid):
				should_riichi = false
		elif difficulty == "normal":
			if best_r_waits == 0:
				should_riichi = false
		if should_riichi and best_r_tid != -1 and (riichi_aggr >= 0.3 or best_r_waits >= 3):
			return {"action": "discard", "tile_id": best_r_tid, "riichi": true}

	# 5. Consider Ankan / Shouminkan (only if no opponent is in Riichi)
	var any_opp_riichi := _any_opponent_riichi(engine, seat)
	if not any_opp_riichi and difficulty != "easy":
		if not acts["ankan_types"].is_empty():
			return {"action": "ankan", "tile_type": acts["ankan_types"][0]}
		if not acts["shouminkan_tiles"].is_empty() and engine.get_wall_remaining() > 16:
			return {"action": "shouminkan", "tile_id": acts["shouminkan_tiles"][0]}

	# 6. Evaluate discard choice
	var hand: Array[int] = engine.hands[seat]
	var meld_cnt: int = engine.melds[seat].size()
	var analysis := ShantenCalc.analyze_discards(hand, meld_cnt, visible)
	var best_shanten: int = analysis[0]["shanten"] if not analysis.is_empty() else 6

	# Check defense / folding against opponent Riichi
	if any_opp_riichi and difficulty != "easy":
		var fold_threshold := 2 if difficulty == "normal" else (1 if defense_bias >= 0.65 else 2)
		if best_shanten >= fold_threshold:
			var safe_tid := _pick_safest_discard(engine, seat, legal_discards, visible)
			return {"action": "discard", "tile_id": safe_tid, "riichi": false}

	# Easy difficulty: mild randomness among top shanten discards
	if difficulty == "easy":
		var top_pool: Array[Dictionary] = []
		for item in analysis:
			if item["shanten"] <= best_shanten + 1 and top_pool.size() < 4:
				top_pool.append(item)
		var chosen_item: Dictionary = top_pool[engine.rng.randi_range(0, top_pool.size() - 1)] if not top_pool.is_empty() else analysis[0]
		var tid := _find_legal_tile_of_type(legal_discards, chosen_item["tile_type"], true)
		return {"action": "discard", "tile_id": tid, "riichi": false}

	# Normal & Hard offensive/hybrid scoring
	var dora_types := _get_dora_types(engine)
	var dominant_suit := _dominant_suit(hand, engine.melds[seat])
	var best_tid := legal_discards[0]
	var best_score := -1e9

	for item in analysis:
		var t: int = item["tile_type"]
		var tid := _find_legal_tile_of_type(legal_discards, t, true)
		if tid == -1:
			continue
		var sh: int = item["shanten"]
		var uk: int = item["ukeire_count"]

		# Base tile efficiency score
		var score := -float(sh) * 100.0 + float(uk) * 3.2

		# Keep Dora & Red Fives unless strictly forced
		if t in dora_types:
			score -= 14.0
		if engine.rules.aka_dora_enabled and MahjongTile.is_red_five(tid):
			score -= 10.0

		# Prefer discarding isolated honors / terminals earlier, keep middle tiles (3-7) for good shapes
		if MahjongTile.is_honor(t):
			var sw := 27 + engine.seat_wind_of(seat)
			var rw := 27 + engine.round_wind
			if t == sw or t == rw or MahjongTile.is_dragon(t):
				score -= 4.0 # slightly prefer keeping yakuhai
			else:
				score += 4.5 # guest winds good to discard
		elif MahjongTile.is_terminal(t):
			score += 2.5
		elif (t % 9) >= 2 and (t % 9) <= 6:
			score -= 2.0

		# Character flush tendency (Honitsu/Chinitsu)
		if flush_weight >= 0.45 and dominant_suit != -1:
			var s := MahjongTile.suit_of_type(t)
			if s < 3 and s != dominant_suit:
				score += 12.0 * flush_weight

		# Hard difficulty: factor in danger even when pushing (avoid reckless middle discards vs Riichi)
		if difficulty == "hard" and any_opp_riichi:
			var danger := _tile_danger_score(engine, seat, t, visible)
			score -= danger * (12.0 + 18.0 * defense_bias)

		if score > best_score:
			best_score = score
			best_tid = tid

	return {"action": "discard", "tile_id": best_tid, "riichi": false}

static func choose_claim_action(
	engine: MatchEngine, seat: int, difficulty: String = "normal", profile: Dictionary = {}
) -> Dictionary:
	var opts := engine.get_claim_options(seat)

	# 1. Always Ron!
	if opts["can_ron"]:
		return {"type": "ron"}

	if not opts["has_any"]:
		return {"type": "skip"}

	var call_tendency := float(profile.get("call_tendency", 0.45))
	var flush_weight := float(profile.get("flush_weight", 0.30))

	# If opponent is in Riichi and we're Normal/Hard, avoid opening a slow hand
	var any_opp_riichi := _any_opponent_riichi(engine, seat)
	var hand: Array[int] = engine.hands[seat]
	var cur_sh := ShantenCalc.calc_shanten(MahjongTile.counts34_from_ids(hand), engine.melds[seat].size())
	if any_opp_riichi and difficulty != "easy" and cur_sh >= 2:
		return {"type": "skip"}

	var called_t := engine.last_discard_tile_id >> 2
	var sw := 27 + engine.seat_wind_of(seat)
	var rw := 27 + engine.round_wind
	var is_yakuhai_tile := (called_t == sw or called_t == rw or MahjongTile.is_dragon(called_t))

	# 2. Pon evaluation
	if opts["can_pon"]:
		var sim_h: Array[int] = hand.duplicate()
		for pt in opts["pon_tiles"]:
			sim_h.erase(int(pt))
		var new_sh := _min_shanten_after_one_discard(sim_h, engine.melds[seat].size() + 1)

		if difficulty == "easy":
			if new_sh < cur_sh or is_yakuhai_tile:
				return {"type": "pon", "tiles": opts["pon_tiles"]}
		else:
			# Normal/Hard: Pon if it's Yakuhai, OR improves shanten while preserving clear yaku path
			var has_yaku_path := is_yakuhai_tile or _open_yaku_viable(engine, seat, sim_h, called_t, flush_weight)
			if is_yakuhai_tile and (new_sh <= cur_sh):
				return {"type": "pon", "tiles": opts["pon_tiles"]}
			if has_yaku_path and new_sh < cur_sh and (new_sh <= 1 or call_tendency >= 0.55):
				return {"type": "pon", "tiles": opts["pon_tiles"]}

	# 3. Chi evaluation
	if not opts["chi_combos"].is_empty():
		var best_combo: Array = []
		var best_sh := cur_sh
		for combo in opts["chi_combos"]:
			var sim_h: Array[int] = hand.duplicate()
			sim_h.erase(int(combo[0]))
			sim_h.erase(int(combo[1]))
			var new_sh := _min_shanten_after_one_discard(sim_h, engine.melds[seat].size() + 1)
			if new_sh < best_sh:
				best_sh = new_sh
				best_combo = combo
		if not best_combo.is_empty():
			if difficulty == "easy":
				if engine.rng.randf() < 0.65:
					return {"type": "chi", "tiles": best_combo}
			else:
				var sim_h2: Array[int] = hand.duplicate()
				sim_h2.erase(int(best_combo[0]))
				sim_h2.erase(int(best_combo[1]))
				var yaku_ok := _open_yaku_viable(engine, seat, sim_h2, called_t, flush_weight)
				if yaku_ok and (best_sh == 0 or (best_sh == 1 and call_tendency >= 0.55)):
					return {"type": "chi", "tiles": best_combo}

	return {"type": "skip"}

static func _min_shanten_after_one_discard(hand_ids: Array[int], meld_count: int) -> int:
	var c := MahjongTile.counts34_from_ids(hand_ids)
	var best := 8
	for t in range(34):
		if c[t] > 0:
			c[t] -= 1
			best = mini(best, ShantenCalc.calc_shanten(c, meld_count))
			c[t] += 1
	return best

static func _open_yaku_viable(engine: MatchEngine, seat: int, remaining_hand: Array[int], called_t: int, flush_weight: float) -> bool:
	# Already has a Yakuhai meld?
	var sw := 27 + engine.seat_wind_of(seat)
	var rw := 27 + engine.round_wind
	for m in engine.melds[seat]:
		if m["type"] != "chi":
			var mt := MahjongTile.type_of(m["tiles"][0])
			if mt == sw or mt == rw or MahjongTile.is_dragon(mt):
				return true
	# Tanyao path (if kuitan allowed and called tile is simple and <= 1 yaochuu left)
	if engine.rules.kuitan_allowed and MahjongTile.is_simple(called_t):
		var yao_cnt := 0
		for tid in remaining_hand:
			if MahjongTile.is_yaochuu(int(tid) >> 2):
				yao_cnt += 1
		if yao_cnt <= 1:
			return true
	# Honitsu / Flush path
	var dom := _dominant_suit(remaining_hand, engine.melds[seat])
	if dom != -1 and (MahjongTile.suit_of_type(called_t) == dom or MahjongTile.is_honor(called_t)):
		var off_suit := 0
		for tid in remaining_hand:
			var s := MahjongTile.suit_of_type(int(tid) >> 2)
			if s < 3 and s != dom:
				off_suit += 1
		if off_suit <= (2 if flush_weight >= 0.5 else 1):
			return true
	return false

static func _has_guaranteed_high_yaku(engine: MatchEngine, seat: int, discard_tid: int) -> bool:
	var h: Array[int] = engine.hands[seat].duplicate()
	h.erase(discard_tid)
	var dora_types := _get_dora_types(engine)
	var dora_cnt := 0
	for tid in h:
		if (int(tid) >> 2) in dora_types:
			dora_cnt += 1
		if engine.rules.aka_dora_enabled and MahjongTile.is_red_five(int(tid)):
			dora_cnt += 1
	return dora_cnt >= 3

static func _any_opponent_riichi(engine: MatchEngine, seat: int) -> bool:
	for s in range(engine.player_count):
		if s != seat and engine.is_riichi[s]:
			return true
	return false

static func _pick_safest_discard(engine: MatchEngine, seat: int, legal_discards: Array[int], visible: Array[int]) -> int:
	var best_tid := legal_discards[0]
	var min_danger := 1e9
	for tid in legal_discards:
		var t := tid >> 2
		var d := _tile_danger_score(engine, seat, t, visible)
		# Small tie-breaker: prefer discarding non-red, non-dora
		if engine.rules.aka_dora_enabled and MahjongTile.is_red_five(tid):
			d += 0.05
		if d < min_danger:
			min_danger = d
			best_tid = tid
	return best_tid

static func _tile_danger_score(engine: MatchEngine, seat: int, t: int, visible: Array[int]) -> float:
	## Returns 0.0 (100% Genbutsu safe) .. 1.0 (very dangerous middle tile) across all Riichi opponents.
	var max_danger := 0.0
	for opp in range(engine.player_count):
		if opp == seat or not engine.is_riichi[opp]:
			continue
		# 1. Genbutsu: already in opponent's river, or discarded by anyone AFTER opponent's Riichi
		var is_genbutsu := false
		for d in engine.discards[opp]:
			if (int(d["tile_id"]) >> 2) == t:
				is_genbutsu = true
				break
		if is_genbutsu:
			continue

		var d_val := 0.70
		if MahjongTile.is_honor(t):
			if visible[t] >= 3:
				d_val = 0.08 # 4th copy (can only lose to tanki/kokushi)
			elif visible[t] == 2:
				d_val = 0.22
			else:
				d_val = 0.45
		else:
			var suit_base := (t / 9) * 9
			var num := (t % 9) + 1 # 1..9
			# Check Suji against opponent's river
			var opp_river_types := {}
			for d in engine.discards[opp]:
				opp_river_types[int(d["tile_id"]) >> 2] = true

			var is_suji := false
			if num == 1 or num == 9:
				var ref_t := suit_base + (3 if num == 1 else 5)
				is_suji = opp_river_types.has(ref_t)
				d_val = 0.28 if is_suji else 0.48
			elif num == 2 or num == 8:
				var ref_t := suit_base + (4 if num == 2 else 4)
				is_suji = opp_river_types.has(ref_t)
				d_val = 0.36 if is_suji else 0.62
			elif num == 3 or num == 7:
				var ref_t := suit_base + (5 if num == 3 else 3)
				is_suji = opp_river_types.has(ref_t)
				d_val = 0.42 if is_suji else 0.72
			else: # 4, 5, 6 (double-suji needed)
				var lo := suit_base + (num - 4)
				var hi := suit_base + (num + 2)
				if opp_river_types.has(lo) and opp_river_types.has(hi):
					d_val = 0.40
				else:
					d_val = 0.90

			# Kabe / No-Chance bonus (all 4 of adjacent barrier tile visible)
			if num == 1 and visible[suit_base + 1] == 4:
				d_val *= 0.45
			elif num == 2 and visible[suit_base + 2] == 4:
				d_val *= 0.50
			elif num == 9 and visible[suit_base + 7] == 4:
				d_val *= 0.45
			elif num == 8 and visible[suit_base + 6] == 4:
				d_val *= 0.50

		if d_val > max_danger:
			max_danger = d_val
	return max_danger

static func _find_legal_tile_of_type(legal_discards: Array[int], target_type: int, avoid_red: bool) -> int:
	var fallback := -1
	for tid in legal_discards:
		if (tid >> 2) == target_type:
			if avoid_red and MahjongTile.is_red_five(tid):
				fallback = tid
			else:
				return tid
	return fallback

static func _get_dora_types(engine: MatchEngine) -> Array[int]:
	var out: Array[int] = []
	for ind in engine.get_dora_indicators():
		out.append(MahjongTile.next_dora_type(ind >> 2, engine.rules.is_sanma()))
	return out

static func _dominant_suit(hand_ids: Array[int], melds: Array) -> int:
	var suit_cnt := [0, 0, 0]
	for tid in hand_ids:
		var s := MahjongTile.suit_of_type(int(tid) >> 2)
		if s < 3:
			suit_cnt[s] += 1
	for m in melds:
		var s := MahjongTile.suit_of_type(int(m["tiles"][0]) >> 2)
		if s < 3:
			suit_cnt[s] += 3
	var best_s := -1
	var best_c := 0
	for s in range(3):
		if suit_cnt[s] > best_c:
			best_c = suit_cnt[s]
			best_s = s
	return best_s if best_c >= 7 else -1
