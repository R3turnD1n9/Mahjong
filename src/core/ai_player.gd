class_name AiPlayer
extends RefCounted
## Adjustable-difficulty Japanese Riichi Mahjong AI (4P & 3P Sanma) with character playstyle weights.
## Difficulties (all upgraded +1 tier; top 2 neural, lower 2 traditional):
##   - "easy":   Traditional 1-step tile efficiency + Dora/Yakuhai scoring + basic Riichi defense
##   - "normal": Traditional Stage-1 Deep Expected-Value (EV) + 2-Step Lookahead + True Push/Fold/Mawashi-uchi
##               (table-wide post-Riichi Genbutsu, Suji/Half-Suji/Matagi-Suji, Kabe/One-Chance,
##                Early Outer-Tile safety, Open-Hand Flush/Dora threat reading, exact Tenpai HandEval EV,
##                Riichi vs Dama EV, EV-gated Pon/Chi/Kan, and All-Last placement awareness)
##   - "hard":   Compact Distilled Vector4-SIMD Neural Network AI
##               (4P: NnAi4P MJNN v2-Lite 29K params / 56 KB; 3P: NnAi3P MJNN v3-Lite 23K params / 45 KB)
##   - "master": Full Distilled Vector4-SIMD Neural Network AI
##               (4P: NnAi4P MJNN v2 599K params / 1.13 MB, 33.6M augmented Phoenix/Throne positions;
##                3P: NnAi3P MJNN v3 592K params / 1.12 MB, 8.22M augmented Tenhou San-Houou positions)
## Character ai_profile keys: call_tendency, defense_bias, flush_weight, dama_bias, riichi_aggression

static func choose_self_action(
	engine: MatchEngine, seat: int, difficulty: String = "normal", profile: Dictionary = {}
) -> Dictionary:
	var acts := engine.get_self_actions(seat)
	var is_high := (difficulty != "easy")

	# 1. Always take Tsumo win!
	if acts["can_tsumo"]:
		return {"action": "tsumo"}

	# Route 3-Player Sanma Master & Hard difficulties directly to dedicated MJNN v3 / v3-Lite
	if (difficulty == "master" or difficulty == "hard") and engine.rules.is_sanma() and not engine.is_riichi[seat]:
		return NnAi3P.choose_self_action(engine, seat, acts, profile, difficulty)

	# 2. Kyuushu Kyuuhai (Nine Terminals)
	if acts["can_kyuushu"]:
		var sh := ShantenCalc.calc_shanten(MahjongTile.counts34_from_ids(engine.hands[seat]), engine.melds[seat].size())
		if is_high:
			# Keep only if very close to Kokushi (<= 2 shanten) or strong Honitsu/Toitoi; otherwise abort weak hands
			var k_sh := ShantenCalc.calc_kokushi_shanten(MahjongTile.counts34_from_ids(engine.hands[seat]))
			if k_sh >= 3 and sh >= 3:
				return {"action": "kyuushu"}
		elif sh >= 4:
			return {"action": "kyuushu"}

	# 2b. Sanma Kita (Extract North 4z as +1 Dora + Rinshan draw)
	if not acts["kita_tiles"].is_empty():
		if is_high:
			# Only hold North in Sanma if folding against a Riichi opponent and 4z is our sole safe tile
			var dctx_k := _build_defense_context(engine, seat)
			var my_sh_k := ShantenCalc.calc_shanten(MahjongTile.counts34_from_ids(engine.hands[seat]), engine.melds[seat].size())
			if dctx_k["any_riichi"] and my_sh_k >= 2 and engine.get_wall_remaining() < 16:
				pass # Keep as potential safe tile when deep folding late
			else:
				return {"action": "kita", "tile_id": int(acts["kita_tiles"][0])}
		else:
			return {"action": "kita", "tile_id": int(acts["kita_tiles"][0])}

	# 3. If already in Riichi: consider safe Ankan (only if it adds value without helping threats), else tsumogiri
	if engine.is_riichi[seat]:
		if not acts["ankan_types"].is_empty():
			if is_high:
				var dctx_r := _build_defense_context(engine, seat)
				var al := _score_placement_context(engine, seat)
				# Avoid giving extra Dora flips when another player is also threatening or when protecting 1st in All-Last
				if not dctx_r["any_threat"] and not al["protect_lead"] and engine.get_wall_remaining() >= 10:
					return {"action": "ankan", "tile_type": acts["ankan_types"][0]}
			else:
				return {"action": "ankan", "tile_type": acts["ankan_types"][0]}
		return {"action": "discard", "tile_id": engine.drawn_tile_id, "riichi": false}

	# Route Master difficulty to Full Distilled Neural AI (4P MJNN v2)
	if difficulty == "master":
		return NnAi4P.choose_self_action(engine, seat, acts, profile, "master")

	# Route Hard difficulty to Compact Distilled Neural AI (4P MJNN v2-Lite)
	if difficulty == "hard":
		return NnAi4P.choose_self_action(engine, seat, acts, profile, "hard")

	# Route Normal difficulty to Traditional Stage-1 Deep EV + Push/Fold Engine
	if difficulty == "normal":
		return _choose_self_action_hard(engine, seat, acts, profile)

	# === EASY PATH (Upgraded to Traditional 1-Step Tile Efficiency + Basic Riichi Defense) ===
	var visible := engine.get_visible_counts34(seat)
	var legal_discards := engine.get_legal_discards(seat)
	var flush_weight := float(profile.get("flush_weight", 0.3))
	var riichi_aggr := float(profile.get("riichi_aggression", 0.65))

	if acts["can_riichi"]:
		var best_r_tid := -1
		var best_r_waits := -1
		var counts := MahjongTile.counts34_from_ids(engine.hands[seat])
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
		if best_r_waits > 0 and best_r_tid != -1 and (riichi_aggr >= 0.3 or best_r_waits >= 3):
			return {"action": "discard", "tile_id": best_r_tid, "riichi": true}

	var any_opp_riichi := _any_opponent_riichi(engine, seat)
	if not any_opp_riichi:
		if not acts["ankan_types"].is_empty():
			return {"action": "ankan", "tile_type": acts["ankan_types"][0]}
		if not acts["shouminkan_tiles"].is_empty() and engine.get_wall_remaining() > 16:
			return {"action": "shouminkan", "tile_id": acts["shouminkan_tiles"][0]}

	var hand: Array[int] = engine.hands[seat]
	var meld_cnt: int = engine.melds[seat].size()
	var analysis := ShantenCalc.analyze_discards(hand, meld_cnt, visible)
	var best_shanten: int = analysis[0]["shanten"] if not analysis.is_empty() else 6

	if any_opp_riichi and best_shanten >= 2:
		var safe_tid := _pick_safest_discard(engine, seat, legal_discards, visible)
		return {"action": "discard", "tile_id": safe_tid, "riichi": false}

	# Easy difficulty offensive scoring (1-step efficiency + Dora/Yakuhai/Suit value)
	var dora_types := _get_dora_types(engine)
	var dominant_suit := _dominant_suit(hand, engine.melds[seat])
	var best_tid := legal_discards[0]
	var best_score := -1e9
	for item in analysis:
		var t: int = item["tile_type"]
		var tid := _find_legal_tile_of_type(legal_discards, t, true)
		if tid == -1:
			continue
		var score := -float(item["shanten"]) * 100.0 + float(item["ukeire_count"]) * 3.2
		if t in dora_types:
			score -= 14.0
		if engine.rules.aka_dora_enabled and MahjongTile.is_red_five(tid):
			score -= 10.0
		if MahjongTile.is_honor(t):
			var sw := 27 + engine.seat_wind_of(seat)
			var rw := 27 + engine.round_wind
			score += (-4.0 if (t == sw or t == rw or MahjongTile.is_dragon(t)) else 4.5)
		elif MahjongTile.is_terminal(t):
			score += 2.5
		elif (t % 9) >= 2 and (t % 9) <= 6:
			score -= 2.0
		if flush_weight >= 0.45 and dominant_suit != -1:
			var s := MahjongTile.suit_of_type(t)
			if s < 3 and s != dominant_suit:
				score += 12.0 * flush_weight
		if score > best_score:
			best_score = score
			best_tid = tid
	return {"action": "discard", "tile_id": best_tid, "riichi": false}

# =============================================================================
# STAGE-1 HARD AI: DEEP EXPECTED VALUE + 2-STEP LOOKAHEAD + TRUE PUSH/FOLD
# =============================================================================

static func _choose_self_action_hard(
	engine: MatchEngine, seat: int, acts: Dictionary, profile: Dictionary
) -> Dictionary:
	var visible := engine.get_visible_counts34(seat)
	var legal_discards := engine.get_legal_discards(seat)
	var hand: Array[int] = engine.hands[seat]
	var meld_cnt: int = engine.melds[seat].size()
	var dora_types := _get_dora_types(engine)
	var dctx := _build_defense_context(engine, seat)
	var place := _score_placement_context(engine, seat)

	var defense_bias := float(profile.get("defense_bias", 0.5))
	var flush_weight := float(profile.get("flush_weight", 0.3))
	var dama_bias := float(profile.get("dama_bias", 0.2))
	var riichi_aggr := float(profile.get("riichi_aggression", 0.65))

	# Risk aversion multiplier modulated by character defense bias + All-Last placement
	var risk_mult: float = (0.90 + 0.30 * defense_bias) * float(place["risk_mult"])
	var val_mult: float = float(place["val_mult"])
	var wall_rem := engine.get_wall_remaining()
	var rem_draws := maxi(1, int(ceil(float(wall_rem) / float(engine.player_count))))
	var unseen_total := _count_unseen_tiles(visible, engine.rules.is_sanma())

	# 1. Evaluate Closed Kan / Added Kan conservatively (only when close to tenpai & safe!)
	if not dctx["any_threat"] and not place["protect_lead"] and wall_rem >= 12:
		var base_sh := ShantenCalc.calc_shanten(MahjongTile.counts34_from_ids(hand), meld_cnt)
		if base_sh <= 1:
			if not acts["ankan_types"].is_empty():
				for kt in acts["ankan_types"]:
					# Make sure Ankan doesn't worsen shanten
					var sim_c := MahjongTile.counts34_from_ids(hand)
					sim_c[int(kt)] -= 4
					if ShantenCalc.calc_shanten(sim_c, meld_cnt + 1) <= base_sh:
						return {"action": "ankan", "tile_type": int(kt)}
			if not acts["shouminkan_tiles"].is_empty() and base_sh == 0:
				return {"action": "shouminkan", "tile_id": int(acts["shouminkan_tiles"][0])}

	# 2. Analyze all unique legal discard types
	var analysis := ShantenCalc.analyze_discards(hand, meld_cnt, visible)
	var best_shanten: int = analysis[0]["shanten"] if not analysis.is_empty() else 6
	var own_river_types := _river_type_set(engine.discards[seat])
	var riichi_set := {}
	if acts["can_riichi"]:
		for rtid in acts["riichi_discards"]:
			riichi_set[int(rtid)] = true

	var best_tid := legal_discards[0]
	var best_riichi := false
	var best_net_ev := -1e12

	# Keep track of safest tile in hand (for安牌保持 / safe-tile retention tiebreak)
	var safe_tile_count := 0
	for tid in legal_discards:
		var dl := _eval_tile_deal_in(dctx, engine, seat, tid >> 2, visible)
		if float(dl["prob"]) <= 0.025:
			safe_tile_count += 1

	# Precompute top candidate threshold for expensive 2-step lookahead
	var two_step_budget := 0
	for item in analysis:
		var t: int = item["tile_type"]
		# Pick the best tile_id of this type (prefer non-red unless only red exists)
		var tid := _find_legal_tile_of_type(legal_discards, t, true)
		if tid == -1:
			continue

		var sh: int = item["shanten"]
		var uk_tiles: Array = item["ukeire_tiles"]
		var uk_cnt: int = item["ukeire_count"]

		# Compute exact deal-in risk of discarding this tile
		var danger := _eval_tile_deal_in(dctx, engine, seat, t, visible)
		var deal_in_loss: float = float(danger["loss"])

		# Offensive EV estimation
		var ev_off := 0.0
		var do_riichi := false

		if sh == 0:
			# === TENPAI: EXACT HandEval EXPECTED VALUE ===
			var can_r_this: bool = bool(acts["can_riichi"]) and riichi_set.has(tid)
			var tenpai_eval := _eval_tenpai_ev(
				engine, seat, hand, tid, uk_tiles, visible, unseen_total, rem_draws,
				own_river_types, can_r_this, dctx, place, dama_bias, riichi_aggr
			)
			ev_off = float(tenpai_eval["best_ev"]) * val_mult
			do_riichi = bool(tenpai_eval["riichi"])
			# If declaring Riichi, also factor in future locked-hand deal-in risk against existing threats
			if do_riichi and dctx["any_threat"]:
				var lock_risk: float = float(dctx["avg_turn_threat_loss"]) * minf(float(rem_draws) * 0.45, 3.2)
				ev_off -= lock_risk * risk_mult * 0.55
				# Re-check if Dama beats Riichi after accounting for locked-hand risk
				var dama_ev: float = float(tenpai_eval["dama_ev"]) * val_mult
				if dama_ev > ev_off:
					ev_off = dama_ev
					do_riichi = false

		elif sh == 1:
			# === 1-SHANTEN: 2-STEP LOOKAHEAD + HAND VALUE EV ===
			var est_pts := _estimate_hand_points(engine, seat, hand, tid, dora_types, flush_weight)
			var good_tenpai_weight := float(uk_cnt) * 5.0
			if two_step_budget < 5 and sh == best_shanten and uk_cnt > 0:
				two_step_budget += 1
				good_tenpai_weight = _calc_two_step_score(hand, tid, meld_cnt, uk_tiles, visible)
			# Effective probability of reaching Tenpai and winning within remaining draws
			var p_reach := 1.0 - pow(clampf(1.0 - float(uk_cnt) / float(maxi(18, unseen_total)), 0.05, 1.0), float(rem_draws) * 0.85)
			var shape_bonus := clampf(good_tenpai_weight / maxf(1.0, float(uk_cnt) * 5.0), 0.55, 1.45)
			var p_win := p_reach * clampf(0.18 + 0.022 * float(rem_draws), 0.12, 0.48) * shape_bonus
			ev_off = p_win * est_pts * val_mult

		else:
			# === 2+ SHANTEN: SHAPE + YAKU + DORA + UKEIRE EV ===
			var est_pts := _estimate_hand_points(engine, seat, hand, tid, dora_types, flush_weight)
			var sh_decay := pow(0.34, float(sh - 1))
			var speed_factor := clampf((float(uk_cnt) + 4.0) / 36.0, 0.12, 1.35)
			var turn_factor := clampf(float(rem_draws) / 14.0, 0.08, 1.15)
			var shape_q := _hand_shape_quality(engine, seat, hand, tid, dora_types, flush_weight)
			ev_off = est_pts * sh_decay * speed_factor * turn_factor * 0.24 * val_mult + shape_q

		# Minor safe-tile retention bonus (keep 1 genbutsu/safe honor in hand when no threat yet & efficiency is close)
		if not dctx["any_threat"] and safe_tile_count <= 2 and wall_rem < 52:
			if MahjongTile.is_honor(t) and visible[t] >= 2:
				ev_off -= 35.0 # Slightly prefer keeping a dead honor as safety reserve
		# Subtle penalty for cutting a Red-5 if non-red wasn't available
		if engine.rules.aka_dora_enabled and MahjongTile.is_red_five(tid):
			ev_off -= 220.0

		# === NET EXPECTED VALUE = OFFENSE EV - DEFENSE DEAL-IN LOSS ===
		var net_ev := ev_off - deal_in_loss * risk_mult

		# When facing Riichi/high threat and we are clearly folding (net_ev very negative),
		# add small tie-breakers among equally safe tiles (prefer cutting genbutsu to ALL threats,
		# avoid breaking pairs/tenpai if two tiles are equally 0% genbutsu)
		if dctx["any_threat"] and float(danger["prob"]) <= 0.001:
			net_ev += 40.0 # Clean preference for 100% Genbutsu!

		if net_ev > best_net_ev:
			best_net_ev = net_ev
			best_tid = tid
			best_riichi = do_riichi

	return {"action": "discard", "tile_id": best_tid, "riichi": best_riichi}

static func choose_claim_action(
	engine: MatchEngine, seat: int, difficulty: String = "normal", profile: Dictionary = {}
) -> Dictionary:
	var opts := engine.get_claim_options(seat)

	# 1. Always Ron!
	if opts["can_ron"]:
		return {"type": "ron"}

	if not opts["has_any"]:
		return {"type": "skip"}

	if difficulty == "master" or difficulty == "hard":
		if engine.rules.is_sanma():
			return NnAi3P.choose_claim_action(engine, seat, opts, profile, difficulty)
		return NnAi4P.choose_claim_action(engine, seat, opts, profile, difficulty)

	if difficulty == "normal":
		return _choose_claim_action_hard(engine, seat, opts, profile)

	# === EASY CLAIM LOGIC (Upgraded to Traditional Yaku-Checked + Basic Riichi Defense) ===
	var call_tendency := float(profile.get("call_tendency", 0.45))
	var flush_weight := float(profile.get("flush_weight", 0.30))
	var any_opp_riichi := _any_opponent_riichi(engine, seat)
	var hand: Array[int] = engine.hands[seat]
	var cur_sh := ShantenCalc.calc_shanten(MahjongTile.counts34_from_ids(hand), engine.melds[seat].size())
	if any_opp_riichi and cur_sh >= 2:
		return {"type": "skip"}

	var called_t := engine.last_discard_tile_id >> 2
	var sw := 27 + engine.seat_wind_of(seat)
	var rw := 27 + engine.round_wind
	var is_yakuhai_tile := (called_t == sw or called_t == rw or MahjongTile.is_dragon(called_t))

	if opts["can_pon"]:
		var sim_h: Array[int] = hand.duplicate()
		for pt in opts["pon_tiles"]:
			sim_h.erase(int(pt))
		var new_sh := _min_shanten_after_one_discard(sim_h, engine.melds[seat].size() + 1)
		var has_yaku_path := is_yakuhai_tile or _open_yaku_viable(engine, seat, sim_h, called_t, flush_weight)
		if is_yakuhai_tile and (new_sh <= cur_sh):
			return {"type": "pon", "tiles": opts["pon_tiles"]}
		if has_yaku_path and new_sh < cur_sh and (new_sh <= 1 or call_tendency >= 0.55):
			return {"type": "pon", "tiles": opts["pon_tiles"]}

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
			var sim_h2: Array[int] = hand.duplicate()
			sim_h2.erase(int(best_combo[0]))
			sim_h2.erase(int(best_combo[1]))
			var yaku_ok := _open_yaku_viable(engine, seat, sim_h2, called_t, flush_weight)
			if yaku_ok and (best_sh == 0 or (best_sh == 1 and call_tendency >= 0.55)):
				return {"type": "chi", "tiles": best_combo}

	return {"type": "skip"}

static func _choose_claim_action_hard(
	engine: MatchEngine, seat: int, opts: Dictionary, profile: Dictionary
) -> Dictionary:
	var visible := engine.get_visible_counts34(seat)
	var hand: Array[int] = engine.hands[seat]
	var meld_cnt: int = engine.melds[seat].size()
	var cur_sh := ShantenCalc.calc_shanten(MahjongTile.counts34_from_ids(hand), meld_cnt)
	var dctx := _build_defense_context(engine, seat)
	var place := _score_placement_context(engine, seat)
	var dora_types := _get_dora_types(engine)

	var call_tendency := float(profile.get("call_tendency", 0.45))
	var defense_bias := float(profile.get("defense_bias", 0.50))
	var flush_weight := float(profile.get("flush_weight", 0.30))

	# Never open a slow hand (>= 2 shanten) when facing a Riichi opponent
	if dctx["any_riichi"] and cur_sh >= 2:
		return {"type": "skip"}

	var called_tid := engine.last_discard_tile_id
	var called_t := called_tid >> 2
	var sw := 27 + engine.seat_wind_of(seat)
	var rw := 27 + engine.round_wind
	var is_yakuhai := (called_t == sw or called_t == rw or MahjongTile.is_dragon(called_t))
	var is_already_open := _is_hand_open(engine.melds[seat])
	var wall_rem := engine.get_wall_remaining()
	var rem_draws := maxi(1, int(ceil(float(wall_rem) / float(engine.player_count))))
	var unseen_total := _count_unseen_tiles(visible, engine.rules.is_sanma())

	# Baseline EV of staying as-is (skipping the call)
	var cur_uk := ShantenCalc.calc_ukeire(MahjongTile.counts34_from_ids(hand), meld_cnt, visible)
	var cur_pts := _estimate_hand_points(engine, seat, hand, -1, dora_types, flush_weight)
	var skip_ev := _quick_state_ev(cur_sh, int(cur_uk["count"]), cur_pts, rem_draws, unseen_total)
	# Closed-hand option value (ability to Riichi + defend with more tiles)
	var open_penalty := 0.0 if is_already_open else (520.0 - 260.0 * call_tendency + 220.0 * defense_bias)
	if place["protect_lead"] and cur_sh <= 1:
		open_penalty *= 0.45 # Fast cheap win is great when protecting 1st in All-Last!
	elif place["must_push"]:
		open_penalty *= 0.70

	var best_action := {"type": "skip"}
	var best_gain := 0.0

	# Collect all candidate Pon combos (supports Red-5 multi-combo selection!)
	var pon_candidates: Array = []
	if opts["can_pon"]:
		var pcombos: Array = opts.get("pon_combos", [])
		if not pcombos.is_empty():
			pon_candidates = pcombos
		elif not opts["pon_tiles"].is_empty():
			pon_candidates = [opts["pon_tiles"]]

	for pcombo in pon_candidates:
		var ev_res := _eval_call_candidate_ev(
			engine, seat, "pon", pcombo, called_tid, hand, meld_cnt, visible, dora_types,
			dctx, flush_weight, is_yakuhai, rem_draws, unseen_total, cur_sh
		)
		var gain := float(ev_res["ev"]) - skip_ev - open_penalty
		# Extra preference for Yakuhai Pon (secures instant guaranteed Yaku + fast speed)
		if is_yakuhai and int(ev_res["new_sh"]) <= cur_sh:
			gain += 420.0
		if gain > best_gain:
			best_gain = gain
			best_action = {"type": "pon", "tiles": pcombo}

	# Evaluate all Chi combos
	for ccombo in opts["chi_combos"]:
		var ev_res := _eval_call_candidate_ev(
			engine, seat, "chi", ccombo, called_tid, hand, meld_cnt, visible, dora_types,
			dctx, flush_weight, false, rem_draws, unseen_total, cur_sh
		)
		var gain := float(ev_res["ev"]) - skip_ev - open_penalty - 90.0 # Slightly stricter bar for Chi than Pon
		if gain > best_gain:
			best_gain = gain
			best_action = {"type": "chi", "tiles": ccombo}

	# Daiminkan: almost always skip in Riichi Mahjong unless already open, no threats, and 0-1 shanten
	if opts.get("can_daiminkan", false) and is_already_open and not dctx["any_threat"] and cur_sh <= 1 and wall_rem >= 16 and not place["protect_lead"]:
		if not opts["daiminkan_tiles"].is_empty() and (called_t in dora_types or is_yakuhai):
			if best_action["type"] == "skip":
				return {"type": "daiminkan", "tiles": opts["daiminkan_tiles"]}

	return best_action

static func _eval_call_candidate_ev(
	engine: MatchEngine, seat: int, mtype: String, combo: Array, called_tid: int,
	hand: Array[int], meld_cnt: int, visible: Array[int], dora_types: Array[int],
	dctx: Dictionary, flush_weight: float, is_yakuhai: bool,
	rem_draws: int, unseen_total: int, cur_sh: int
) -> Dictionary:
	var sim_h: Array[int] = hand.duplicate()
	for tid in combo:
		sim_h.erase(int(tid))

	var called_t := called_tid >> 2
	var new_meld_cnt := meld_cnt + 1
	var sim_melds: Array = engine.melds[seat].duplicate()
	var meld_tiles: Array[int] = [int(combo[0]), int(combo[1]), called_tid]
	sim_melds.append({"type": mtype, "tiles": meld_tiles, "called_tile": called_tid, "from_seat": engine.last_discard_seat})

	# Must preserve a viable open Yaku path!
	var has_yaku := is_yakuhai or _open_yaku_viable_with_melds(engine, seat, sim_h, sim_melds, flush_weight)
	if not has_yaku:
		return {"ev": -99999.0, "new_sh": 8}

	# Check Kuikae forbidden discard types
	var forbidden: Array[int] = [called_t]
	if mtype == "chi":
		var t0 := int(combo[0]) >> 2
		var t1 := int(combo[1]) >> 2
		var lo := mini(t0, t1)
		var hi := maxi(t0, t1)
		if hi - lo == 1:
			if called_t == lo - 1 and (hi % 9) < 8:
				forbidden.append(hi + 1)
			elif called_t == hi + 1 and (lo % 9) > 0:
				forbidden.append(lo - 1)

	# Find best post-call discard maximizing open-hand EV (and respecting threat danger!)
	var counts := MahjongTile.counts34_from_ids(sim_h)
	var seen := {}
	var best_ev := -99999.0
	var best_sh := 8
	var own_river_types := _river_type_set(engine.discards[seat])

	for tid in sim_h:
		var t := int(tid) >> 2
		if t in forbidden or seen.has(t):
			continue
		seen[t] = true
		counts[t] -= 1
		var uk := ShantenCalc.calc_ukeire(counts, new_meld_cnt, visible)
		counts[t] += 1

		var nsh: int = uk["shanten"]
		if nsh > cur_sh:
			continue # Never call to go backwards in shanten
		var nuk: int = uk["count"]
		var danger := _eval_tile_deal_in(dctx, engine, seat, t, visible)
		var loss := float(danger["loss"])

		var cand_ev := 0.0
		if nsh == 0:
			# Exact open-hand Tenpai EV using HandEval!
			var h_after: Array[int] = sim_h.duplicate()
			h_after.erase(int(tid))
			var waits: Array = uk["tiles"]
			var valid_live := 0.0
			var weighted_pts := 0.0
			var is_furi := false
			for wt in waits:
				if own_river_types.has(int(wt)):
					is_furi = true
			for wt in waits:
				var live := maxi(0, 4 - visible[int(wt)])
				if live <= 0:
					continue
				var eval_ron := _eval_wait_points(engine, seat, h_after, sim_melds, int(wt), false, false)
				var eval_tsumo := _eval_wait_points(engine, seat, h_after, sim_melds, int(wt), true, false)
				if eval_ron <= 0 and eval_tsumo <= 0:
					continue
				var pts := float(eval_tsumo if (is_furi or eval_ron <= 0) else maxi(eval_ron, eval_tsumo))
				var mult := 0.32 if (is_furi or eval_ron <= 0) else 1.0
				valid_live += float(live) * mult
				weighted_pts += float(live) * mult * pts
			if valid_live <= 0.01:
				continue # Open Tenpai with zero valid Yaku is worthless!
			var avg_pts := weighted_pts / valid_live
			var p_win := 1.0 - pow(clampf(1.0 - valid_live / float(maxi(14, unseen_total)), 0.05, 1.0), float(rem_draws) * 1.45)
			cand_ev = p_win * avg_pts - loss * 1.15
		else:
			var est_pts := _estimate_open_hand_points(engine, seat, sim_h, int(tid), sim_melds, dora_types, flush_weight)
			cand_ev = _quick_state_ev(nsh, nuk, est_pts, rem_draws, unseen_total) - loss * 1.25

		if cand_ev > best_ev:
			best_ev = cand_ev
			best_sh = nsh

	return {"ev": best_ev, "new_sh": best_sh}

# =============================================================================
# EXACT TENPAI EV + RIICHI VS DAMA + 2-STEP LOOKAHEAD + HAND VALUE ESTIMATION
# =============================================================================

static func _eval_tenpai_ev(
	engine: MatchEngine, seat: int, hand: Array[int], discard_tid: int,
	waits: Array, visible: Array[int], unseen_total: int, rem_draws: int,
	own_river_types: Dictionary, can_riichi: bool, dctx: Dictionary,
	place: Dictionary, dama_bias: float, riichi_aggr: float
) -> Dictionary:
	var h_after: Array[int] = hand.duplicate()
	h_after.erase(discard_tid)
	var seat_melds: Array = engine.melds[seat]

	var is_furi := engine.temp_furiten[seat] or engine.riichi_furiten[seat]
	for wt in waits:
		if own_river_types.has(int(wt)):
			is_furi = true
			break

	var r_live := 0.0
	var r_wpts := 0.0
	var d_live := 0.0
	var d_wpts := 0.0
	var raw_live := 0

	for wt in waits:
		var wtype := int(wt)
		var live := maxi(0, 4 - visible[wtype])
		if live <= 0:
			continue
		raw_live += live
		# Wait quality multiplier (edge/honor waits easier to Ron than center musuji)
		var q_ron := 1.0
		if MahjongTile.is_yaochuu(wtype):
			q_ron = 1.18
		elif (wtype % 9) == 1 or (wtype % 9) == 7:
			q_ron = 1.06
		else:
			q_ron = 0.92

		# Dama evaluation (no Riichi)
		var d_ron := 0 if is_furi else _eval_wait_points(engine, seat, h_after, seat_melds, wtype, false, false)
		var d_tsumo := _eval_wait_points(engine, seat, h_after, seat_melds, wtype, true, false)
		if d_ron > 0 or d_tsumo > 0:
			var eff_l := float(live) * ((1.25 * q_ron) if d_ron > 0 else 0.34)
			var pts := float(d_ron if d_ron > 0 else d_tsumo)
			if d_ron > 0 and d_tsumo > d_ron:
				pts = pts * 0.65 + float(d_tsumo) * 0.35
			d_live += eff_l
			d_wpts += eff_l * pts

		# Riichi evaluation (if eligible)
		if can_riichi:
			var r_ron := 0 if is_furi else _eval_wait_points(engine, seat, h_after, seat_melds, wtype, false, true)
			var r_tsumo := _eval_wait_points(engine, seat, h_after, seat_melds, wtype, true, true)
			if r_ron > 0 or r_tsumo > 0:
				# Riichi adds expected Ippatsu (~0.22 han) + Ura-Dora (~0.45 han) value (~1.28x average boost)
				var eff_l := float(live) * ((0.92 * q_ron) if r_ron > 0 else 0.36)
				var base_pts := float(maxi(r_ron, r_tsumo))
				if r_ron > 0 and r_tsumo > 0:
					base_pts = float(r_ron) * 0.58 + float(r_tsumo) * 0.42
				r_live += eff_l
				r_wpts += eff_l * base_pts * 1.26

	var dama_ev := 0.0
	if d_live > 0.01:
		var d_avg := d_wpts / d_live
		var p_d := 1.0 - pow(clampf(1.0 - d_live / float(maxi(14, unseen_total)), 0.04, 1.0), float(rem_draws) * 1.48)
		dama_ev = p_d * d_avg + float(engine.riichi_sticks * 1000 + engine.honba * 300) * p_d

	var riichi_ev := -1e9
	if can_riichi and r_live > 0.01:
		var r_avg := r_wpts / r_live
		var p_r := 1.0 - pow(clampf(1.0 - r_live / float(maxi(14, unseen_total)), 0.04, 1.0), float(rem_draws) * 1.32)
		# Factor in 1000-pt Riichi stick cost (recovered only on win)
		riichi_ev = p_r * (r_avg + float(engine.riichi_sticks * 1000 + engine.honba * 300)) - (1.0 - p_r) * 1000.0
		# Slight late-round penalty for Riichi with dead/1-tile waits
		if raw_live <= 1 and rem_draws <= 4:
			riichi_ev -= 950.0
		# Character personality + All-Last placement adjustments
		riichi_ev += (riichi_aggr - 0.5) * 420.0 - dama_bias * 520.0
		if place["protect_lead"] and dama_ev >= 2400.0:
			riichi_ev -= 1100.0 # Prefer stealth Dama when leading in All-Last!
		elif place["must_push"]:
			riichi_ev += 550.0 # Push Riichi for comeback power!
		if dctx["any_riichi"] and dama_ev >= 3600.0:
			riichi_ev -= 450.0 # Slight preference for Dama flexibility vs existing Riichi if hand already strong

	# If Dama has no yaku (dama_ev == 0) and we can Riichi with live waits, Riichi is strongly preferred
	var choose_riichi := can_riichi and (riichi_ev > dama_ev) and (raw_live > 0)
	var best_ev := riichi_ev if choose_riichi else dama_ev
	# Small Tenpai noten-payment bonus (~1500 pts expected if hand reaches exhaustive draw)
	if raw_live > 0 or not is_furi:
		best_ev += 320.0 / maxf(1.0, float(rem_draws) * 0.25)

	return {"best_ev": best_ev, "dama_ev": dama_ev, "riichi_ev": riichi_ev, "riichi": choose_riichi}

static func _eval_wait_points(
	engine: MatchEngine, seat: int, closed_13: Array[int], seat_melds: Array,
	wait_type: int, is_tsumo: bool, with_riichi: bool
) -> int:
	var h14: Array[int] = closed_13.duplicate()
	# Use a non-red representative copy (id = wait_type * 4 + 1) to avoid overcounting red-5
	var win_tid := wait_type * 4 + 1
	h14.append(win_tid)
	var ev := HandEval.evaluate(h14, seat_melds, win_tid, {
		"is_tsumo": is_tsumo,
		"seat_wind": engine.seat_wind_of(seat),
		"round_wind": engine.round_wind,
		"is_riichi": with_riichi,
		"is_double_riichi": false,
		"is_ippatsu": false,
		"is_haitei": false,
		"is_houtei": false,
		"is_rinshan": false,
		"is_chankan": false,
		"is_tenhou": false,
		"is_chiihou": false,
		"dora_indicators": engine.get_dora_indicators(),
		"ura_dora_indicators": [],
		"kuitan_allowed": engine.rules.kuitan_allowed,
		"aka_dora_enabled": engine.rules.aka_dora_enabled,
		"is_sanma": engine.rules.is_sanma(),
		"kita_tiles": engine.kitas[seat],
	})
	if not bool(ev.get("valid", false)):
		return 0
	return int(ev.get("total_win_points", 0))

static func _fast_tenpai_live_waits(c: Array[int], meld_cnt: int, visible: Array[int], drawn_t: int) -> int:
	## Fast live-wait count for a known-Tenpai 13-tile hand:
	## Only probes tile types adjacent to or present in `c` (cuts 34 checks -> ~8-11 checks).
	var w_live := 0
	for wt in range(34):
		if c[wt] >= 4:
			continue
		var rem := 4 - visible[wt] - (1 if wt == drawn_t else 0)
		if rem <= 0:
			continue
		var near := c[wt] > 0
		if not near and wt < 27:
			var r := wt % 9
			if (r > 0 and c[wt - 1] > 0) or (r < 8 and c[wt + 1] > 0):
				near = true
		if not near:
			continue
		c[wt] += 1
		var sh := ShantenCalc.calc_shanten(c, meld_cnt)
		c[wt] -= 1
		if sh == -1:
			w_live += rem
	return w_live

static func _calc_two_step_score(
	hand: Array[int], discard_tid: int, meld_cnt: int, uk_tiles: Array, visible: Array[int]
) -> float:
	## True 2-step lookahead for 1-shanten hands:
	## For every advancing tile uk_t, simulates drawing uk_t and finds the best Tenpai wait count!
	var c := MahjongTile.counts34_from_ids(hand)
	c[discard_tid >> 2] -= 1
	var total := 0.0
	var probed := 0
	for uk_t in uk_tiles:
		var t := int(uk_t)
		var live := maxi(0, 4 - visible[t])
		if live <= 0:
			continue
		probed += 1
		if probed > 12:
			# Extrapolate remaining rare advancing tiles cleanly without stalling
			total += float(live) * 5.0
			continue
		c[t] += 1
		var best_waits := 0
		for d2 in range(34):
			if c[d2] <= 0 or d2 == t:
				continue
			c[d2] -= 1
			if ShantenCalc.calc_shanten(c, meld_cnt) == 0:
				var w_live := _fast_tenpai_live_waits(c, meld_cnt, visible, t)
				if w_live > best_waits:
					best_waits = w_live
			c[d2] += 1
		c[t] -= 1
		total += float(live) * float(maxi(1, best_waits))
	return total

static func _quick_state_ev(sh: int, uk_cnt: int, est_pts: float, rem_draws: int, unseen_total: int) -> float:
	if sh <= 0:
		var p0 := 1.0 - pow(clampf(1.0 - float(maxi(1, uk_cnt)) / float(maxi(14, unseen_total)), 0.04, 1.0), float(rem_draws) * 1.40)
		return p0 * est_pts
	elif sh == 1:
		var p_reach := 1.0 - pow(clampf(1.0 - float(uk_cnt) / float(maxi(18, unseen_total)), 0.05, 1.0), float(rem_draws) * 0.85)
		return p_reach * clampf(0.18 + 0.020 * float(rem_draws), 0.12, 0.45) * est_pts
	else:
		var sh_decay := pow(0.34, float(sh - 1))
		var speed := clampf((float(uk_cnt) + 4.0) / 36.0, 0.12, 1.35)
		var turn_f := clampf(float(rem_draws) / 14.0, 0.08, 1.15)
		return est_pts * sh_decay * speed * turn_f * 0.24

static func _estimate_hand_points(
	engine: MatchEngine, seat: int, hand: Array[int], discard_tid: int,
	dora_types: Array[int], flush_weight: float
) -> float:
	return _estimate_open_hand_points(engine, seat, hand, discard_tid, engine.melds[seat], dora_types, flush_weight)

static func _estimate_open_hand_points(
	engine: MatchEngine, seat: int, hand: Array[int], discard_tid: int,
	seat_melds: Array, dora_types: Array[int], flush_weight: float
) -> float:
	var is_closed := not _is_hand_open(seat_melds)
	var is_dealer := (engine.seat_wind_of(seat) == 0)
	var sw := 27 + engine.seat_wind_of(seat)
	var rw := 27 + engine.round_wind

	var est_han := 1.35 if is_closed else 0.35 # Base Riichi/Tsumo potential when closed
	var dora_cnt: int = (engine.kitas[seat] as Array).size()
	var yao_cnt := 0
	var suit_cnt := [0, 0, 0, 0] # m, p, s, z
	var counts: Array[int] = []
	counts.resize(34)
	counts.fill(0)

	for tid in hand:
		if int(tid) == discard_tid:
			continue
		var t := int(tid) >> 2
		counts[t] += 1
		if t in dora_types:
			dora_cnt += 1
		if engine.rules.aka_dora_enabled and MahjongTile.is_red_five(int(tid)):
			dora_cnt += 1
		if MahjongTile.is_yaochuu(t):
			yao_cnt += 1
		suit_cnt[MahjongTile.suit_of_type(t)] += 1

	for m in seat_melds:
		var m_tiles: Array = m["tiles"]
		if m["type"] != "chi":
			var mt := int(m_tiles[0]) >> 2
			if mt == sw: est_han += 1.0
			if mt == rw: est_han += 1.0
			if MahjongTile.is_dragon(mt): est_han += 1.0
		for tid in m_tiles:
			var t := int(tid) >> 2
			if t in dora_types:
				dora_cnt += 1
			if engine.rules.aka_dora_enabled and MahjongTile.is_red_five(int(tid)):
				dora_cnt += 1
			if MahjongTile.is_yaochuu(t):
				yao_cnt += 1
			suit_cnt[MahjongTile.suit_of_type(t)] += 1

	est_han += float(dora_cnt)

	# Closed Yakuhai pairs/triplets
	for yt in [sw, rw, 31, 32, 33]:
		if counts[yt] >= 3:
			est_han += 1.0
		elif counts[yt] == 2:
			est_han += 0.45
	# Tanyao potential
	if yao_cnt == 0 and (is_closed or engine.rules.kuitan_allowed):
		est_han += 0.95
	elif yao_cnt == 1 and (is_closed or engine.rules.kuitan_allowed):
		est_han += 0.35

	# Pinfu potential (closed, no honor/triplet clutter)
	if is_closed and suit_cnt[3] == 0:
		var trips := 0
		for t in range(27):
			if counts[t] >= 3:
				trips += 1
		if trips == 0:
			est_han += 0.55

	# Honitsu / Chinitsu potential
	var max_suit := maxi(suit_cnt[0], maxi(suit_cnt[1], suit_cnt[2]))
	var total_num: int = suit_cnt[0] + suit_cnt[1] + suit_cnt[2]
	var off_suit := total_num - max_suit
	if off_suit == 0:
		if suit_cnt[3] == 0:
			est_han += (5.2 if is_closed else 4.2) # Chinitsu!
		else:
			est_han += (2.6 if is_closed else 1.8) + 0.4 * flush_weight # Honitsu!
	elif off_suit == 1 and (max_suit + suit_cnt[3]) >= 10:
		est_han += (1.2 if is_closed else 0.85) + 0.3 * flush_weight

	# Chiitoitsu potential (closed, >= 4 pairs)
	if is_closed and seat_melds.is_empty():
		var pairs := 0
		for t in range(34):
			if counts[t] >= 2:
				pairs += 1
		if pairs >= 5:
			est_han += 1.2

	return _han_to_expected_points(est_han, is_dealer)

static func _han_to_expected_points(han: float, is_dealer: bool) -> float:
	var pts := 1000.0
	if han < 1.5:
		pts = lerpf(1000.0, 2000.0, clampf(han - 0.5, 0.0, 1.0))
	elif han < 2.5:
		pts = lerpf(2000.0, 3900.0, han - 1.5)
	elif han < 3.5:
		pts = lerpf(3900.0, 6400.0, han - 2.5)
	elif han < 4.8:
		pts = lerpf(6400.0, 8000.0, (han - 3.5) / 1.3)
	elif han < 6.0:
		pts = 8000.0
	elif han < 8.0:
		pts = 12000.0
	elif han < 11.0:
		pts = 16000.0
	elif han < 13.0:
		pts = 24000.0
	else:
		pts = 32000.0
	return pts * (1.5 if is_dealer else 1.0)

static func _hand_shape_quality(
	engine: MatchEngine, seat: int, hand: Array[int], discard_tid: int,
	dora_types: Array[int], flush_weight: float
) -> float:
	## Fast tie-breaking shape quality for >= 2 shanten hands (ryanmen > kanchan > penchan,
	## keep dora & dora-adjacent tiles, shed guest winds & isolated 1/9 early).
	var t := discard_tid >> 2
	var q := 0.0
	if t in dora_types:
		q -= 260.0
	else:
		# Dora-adjacent tiles (e.g. 4p/6p when 5p is Dora) help build Dora sequences!
		for dt in dora_types:
			if t < 27 and dt < 27 and (t / 9) == (dt / 9):
				var diff := absi((t % 9) - (dt % 9))
				if diff == 1:
					q -= 65.0
				elif diff == 2:
					q -= 25.0

	if MahjongTile.is_honor(t):
		var sw := 27 + engine.seat_wind_of(seat)
		var rw := 27 + engine.round_wind
		if t == sw or t == rw or MahjongTile.is_dragon(t):
			q -= 45.0
		else:
			q += 95.0 # Shed guest winds cleanly!
	else:
		var num := (t % 9) + 1
		if num == 1 or num == 9:
			q += 55.0
		elif num == 2 or num == 8:
			q += 15.0
		elif num >= 3 and num <= 7:
			q -= 35.0 # Middle tiles create ryanmen shapes

	# Encourage Honitsu when character or hand leans heavily to 1 suit
	var dom := _dominant_suit(hand, engine.melds[seat])
	if dom != -1 and t < 27 and (t / 9) != dom:
		q += 90.0 * (0.6 + flush_weight)

	return q

# =============================================================================
# COMPLETE TABLE-WIDE DEFENSE CONTEXT & DEAL-IN PROBABILITY MODEL
# =============================================================================

static func _build_defense_context(engine: MatchEngine, seat: int) -> Dictionary:
	var pcount := engine.player_count
	var dora_types := _get_dora_types(engine)
	var wall_rem := engine.get_wall_remaining()
	var max_wall := 55.0 if engine.rules.is_sanma() else 70.0
	var turn_prog := clampf(1.0 - float(wall_rem) / max_wall, 0.0, 1.0)

	# Locate start of current round in replay_log
	var log_start := 0
	for i in range(engine.replay_log.size() - 1, -1, -1):
		if str(engine.replay_log[i].get("event", "")) == "round_start":
			log_start = i + 1
			break

	var threats: Array[Dictionary] = []
	var any_riichi := false
	var avg_turn_threat_loss := 0.0

	for opp in range(pcount):
		if opp == seat or engine.rules.is_teammate(seat, opp):
			continue
		var opp_riichi: bool = engine.is_riichi[opp]
		var opp_melds: Array = engine.melds[opp]
		var opp_kitas: Array = engine.kitas[opp]

		# Count visible Dora/Aka in opponent's open melds & kitas
		var open_dora := opp_kitas.size()
		var flush_suit := -1
		var is_flush_threat := false
		var pon_cnt := 0
		if not opp_melds.is_empty():
			var m_suits := [0, 0, 0, 0]
			for m in opp_melds:
				if m["type"] != "chi":
					pon_cnt += 1
				for mtid in m["tiles"]:
					var mt := int(mtid) >> 2
					if mt in dora_types:
						open_dora += 1
					if engine.rules.aka_dora_enabled and MahjongTile.is_red_five(int(mtid)):
						open_dora += 1
					m_suits[MahjongTile.suit_of_type(mt)] += 1
			# Detect obvious Honitsu/Chinitsu open hand: all meld numbered tiles in 1 suit
			var active_num_suits := 0
			var sole_suit := -1
			for s in range(3):
				if m_suits[s] > 0:
					active_num_suits += 1
					sole_suit = s
			if active_num_suits == 1 and (opp_melds.size() >= 2 or (opp_melds.size() == 1 and turn_prog > 0.35)):
				# Confirm opponent's river is shedding the OTHER two suits heavily
				var other_disc := 0
				var same_disc := 0
				for d in engine.discards[opp]:
					var ds := MahjongTile.suit_of_type(int(d["tile_id"]) >> 2)
					if ds == sole_suit:
						same_disc += 1
					elif ds < 3:
						other_disc += 1
				if other_disc >= 3 and same_disc <= 1:
					flush_suit = sole_suit
					is_flush_threat = true

		# Determine whether this opponent is an active threat
		var threat_weight := 0.0
		var est_cost := 4500.0
		var is_opp_dealer := (engine.seat_wind_of(opp) == 0)

		if opp_riichi:
			any_riichi = true
			threat_weight = 1.0
			est_cost = (11600.0 if is_opp_dealer else 7700.0)
			if engine.is_double_riichi[opp]:
				est_cost += 2400.0
			if engine.ippatsu_active[opp]:
				est_cost *= 1.22
			est_cost += float(maxi(0, engine.dora_count - 1) * 1400 + open_dora * 1800)
		else:
			# Non-Riichi Open-Hand Threat evaluation
			var mcnt := opp_melds.size()
			if mcnt >= 3 or (mcnt >= 2 and (is_flush_threat or open_dora >= 2 or pon_cnt >= 2 or turn_prog > 0.45)) or (mcnt == 1 and open_dora >= 3 and turn_prog > 0.35):
				var base_tenpai_p := 0.38
				if mcnt >= 3: base_tenpai_p = 0.82
				elif mcnt == 2: base_tenpai_p = 0.56 + 0.24 * turn_prog
				elif mcnt == 1: base_tenpai_p = 0.30 + 0.25 * turn_prog
				threat_weight = clampf(base_tenpai_p, 0.25, 0.90)
				var est_h := 1.8 + float(open_dora) + (2.2 if is_flush_threat else 0.0) + (1.2 if pon_cnt >= 2 else 0.0)
				est_cost = _han_to_expected_points(est_h, is_opp_dealer)

		if threat_weight <= 0.0:
			continue

		# Build exact Genbutsu set, river set, early discards (早外), and Riichi declaration tile
		var genbutsu := {}
		var opp_river := {}
		var early_river := {}
		var riichi_tile_t := -1

		for idx in range(engine.discards[opp].size()):
			var d: Dictionary = engine.discards[opp][idx]
			var dt := int(d["tile_id"]) >> 2
			genbutsu[dt] = true
			opp_river[dt] = true
			if idx <= 3:
				early_river[dt] = true
			if bool(d.get("is_riichi_tile", false)):
				riichi_tile_t = dt

		# Scan replay_log for table-wide post-Riichi Genbutsu (all discards after opp's Riichi!)
		# OR same-turn Genbutsu for open-hand threats (all discards since opp's last discard)
		if opp_riichi:
			var seen_opp_riichi := false
			for i in range(log_start, engine.replay_log.size()):
				var ev: Dictionary = engine.replay_log[i]
				if str(ev.get("event", "")) == "discard":
					var ev_seat := int(ev.get("seat", -1))
					var ev_t := int(ev.get("tile", -1)) >> 2
					if seen_opp_riichi and ev_t >= 0:
						genbutsu[ev_t] = true
					elif ev_seat == opp and bool(ev.get("riichi", false)):
						seen_opp_riichi = true
						genbutsu[ev_t] = true
		else:
			for i in range(engine.replay_log.size() - 1, log_start - 1, -1):
				var ev: Dictionary = engine.replay_log[i]
				var ev_name := str(ev.get("event", ""))
				if ev_name == "discard":
					var ev_seat := int(ev.get("seat", -1))
					var ev_t := int(ev.get("tile", -1)) >> 2
					if ev_t >= 0:
						genbutsu[ev_t] = true
					if ev_seat == opp:
						break
				elif ev_name in ["pon", "chi", "kan"] and int(ev.get("seat", -1)) == opp:
					break

		threats.append({
			"seat": opp,
			"is_riichi": opp_riichi,
			"weight": threat_weight,
			"cost": est_cost,
			"genbutsu": genbutsu,
			"river": opp_river,
			"early_river": early_river,
			"riichi_tile": riichi_tile_t,
			"flush_suit": flush_suit,
		})
		avg_turn_threat_loss += threat_weight * 0.085 * est_cost

	return {
		"threats": threats,
		"any_threat": not threats.is_empty(),
		"any_riichi": any_riichi,
		"turn_prog": turn_prog,
		"dora_types": dora_types,
		"avg_turn_threat_loss": avg_turn_threat_loss,
	}

static func _eval_tile_deal_in(
	dctx: Dictionary, engine: MatchEngine, _seat: int, t: int, visible: Array[int]
) -> Dictionary:
	var threats: Array = dctx["threats"]
	if threats.is_empty():
		return {"prob": 0.0, "loss": 0.0}

	var turn_prog: float = float(dctx["turn_prog"])
	var turn_scale := lerpf(0.76, 1.32, turn_prog)
	var dora_types: Array = dctx["dora_types"]

	var p_safe_all := 1.0
	var total_loss := 0.0

	for th in threats:
		var genbutsu: Dictionary = th["genbutsu"]
		if genbutsu.has(t):
			continue # 100% Genbutsu safe against this opponent!

		var opp_river: Dictionary = th["river"]
		var early_river: Dictionary = th["early_river"]
		var rd_t: int = int(th["riichi_tile"])
		var flush_suit: int = int(th["flush_suit"])
		var opp_seat: int = int(th["seat"])
		var p := 0.08

		if MahjongTile.is_honor(t):
			var opp_sw := 27 + engine.seat_wind_of(opp_seat)
			var rw := 27 + engine.round_wind
			var is_opp_yakuhai := (t == opp_sw or t == rw or MahjongTile.is_dragon(t))
			var v := visible[t]
			if v >= 3:
				p = 0.009
			elif v == 2:
				p = 0.042 if is_opp_yakuhai else 0.022
			elif v == 1:
				p = 0.088 if is_opp_yakuhai else 0.052
			else:
				p = 0.145 if is_opp_yakuhai else 0.092
			if flush_suit != -1:
				p *= 1.30
		else:
			var s_base := (t / 9) * 9
			var suit := t / 9
			var num := (t % 9) + 1 # 1..9

			if num == 1 or num == 9:
				var ref := s_base + (3 if num == 1 else 5)
				p = 0.028 if opp_river.has(ref) else 0.072
			elif num == 2 or num == 8:
				var ref := s_base + 4
				p = 0.042 if opp_river.has(ref) else 0.105
			elif num == 3 or num == 7:
				var ref := s_base + (5 if num == 3 else 3)
				p = 0.055 if opp_river.has(ref) else 0.138
			else: # 4, 5, 6
				var lo := s_base + (num - 4)
				var hi := s_base + (num + 2)
				var has_lo := opp_river.has(lo)
				var has_hi := opp_river.has(hi)
				if has_lo and has_hi:
					p = 0.046 # Double-Suji
				elif has_lo or has_hi:
					p = 0.112 # Half-Suji
				else:
					p = 0.185 # Full Musuji middle tile!

			# Matagi-Suji (straddling Riichi declaration tile) extra danger
			if rd_t >= 0 and rd_t < 27 and (rd_t / 9) == suit:
				var rnum := (rd_t % 9) + 1
				if absi(num - rnum) <= 2 and num != rnum:
					p *= 1.32

			# Kabe / No-Chance (4 visible barrier) & One-Chance (3 visible barrier)
			if num == 1:
				if visible[s_base + 1] >= 4: p *= 0.30
				elif visible[s_base + 2] >= 4: p *= 0.42
				elif visible[s_base + 1] == 3: p *= 0.68
			elif num == 2:
				if visible[s_base + 2] >= 4: p *= 0.36
				elif visible[s_base + 3] >= 4: p *= 0.56
				elif visible[s_base + 2] == 3: p *= 0.72
			elif num == 3:
				if visible[s_base + 3] >= 4: p *= 0.55
			elif num == 9:
				if visible[s_base + 7] >= 4: p *= 0.30
				elif visible[s_base + 6] >= 4: p *= 0.42
				elif visible[s_base + 7] == 3: p *= 0.68
			elif num == 8:
				if visible[s_base + 6] >= 4: p *= 0.36
				elif visible[s_base + 5] >= 4: p *= 0.56
				elif visible[s_base + 6] == 3: p *= 0.72
			elif num == 7:
				if visible[s_base + 5] >= 4: p *= 0.55

			# Early Outer-Tile Safety (早外: opp cut 4/5/6 in first 4 turns -> outer 1..3 / 7..9 safer)
			if num <= 3 and (early_river.has(s_base + 3) or early_river.has(s_base + 4)):
				p *= 0.68
			elif num >= 7 and (early_river.has(s_base + 5) or early_river.has(s_base + 4)):
				p *= 0.68

			# Flush suit reading for open-hand Honitsu/Chinitsu threats
			if flush_suit != -1:
				if suit == flush_suit:
					p *= 1.65
				else:
					p *= 0.14

		# Dora / Dora-adjacent danger boost
		if t in dora_types:
			p *= 1.32
		elif t < 27:
			for dt in dora_types:
				if dt < 27 and (t / 9) == (dt / 9) and absi((t % 9) - (dt % 9)) == 1:
					p *= 1.12
					break

		p = clampf(p * turn_scale * float(th["weight"]), 0.002, 0.55)
		p_safe_all *= (1.0 - p)
		total_loss += p * float(th["cost"])

	return {"prob": 1.0 - p_safe_all, "loss": total_loss}

static func _score_placement_context(engine: MatchEngine, seat: int) -> Dictionary:
	var my_score: int = engine.scores[seat]
	var max_other := -999999
	var rank := 1
	for s in range(engine.player_count):
		if s != seat:
			if engine.scores[s] > my_score:
				rank += 1
			if engine.scores[s] > max_other:
				max_other = engine.scores[s]

	var max_wind: int = engine.rules.max_round_wind()
	var max_ri: int = engine.rules.max_rounds_in_wind() - 1
	var is_all_last := (engine.round_wind >= max_wind and engine.round_index >= max_ri)
	var protect_lead := is_all_last and rank == 1 and (my_score - max_other) >= 5000
	var must_push := is_all_last and rank >= 3 and (max_other - my_score) >= 3500

	var risk_mult := 1.0
	var val_mult := 1.0
	if protect_lead:
		risk_mult = 1.55
		val_mult = 0.85
	elif must_push:
		risk_mult = 0.68
		val_mult = 1.28
	return {
		"is_all_last": is_all_last,
		"rank": rank,
		"protect_lead": protect_lead,
		"must_push": must_push,
		"risk_mult": risk_mult,
		"val_mult": val_mult,
	}

# =============================================================================
# SHARED HELPER UTILITIES
# =============================================================================

static func _count_unseen_tiles(visible34: Array[int], is_sanma: bool) -> int:
	var total := 108 if is_sanma else 136
	var seen := 0
	for t in range(34):
		if is_sanma and t >= 1 and t <= 7:
			continue
		seen += visible34[t]
	return maxi(14, total - seen)

static func _river_type_set(river: Array) -> Dictionary:
	var out := {}
	for d in river:
		out[int(d["tile_id"]) >> 2] = true
	return out

static func _is_hand_open(seat_melds: Array) -> bool:
	for m in seat_melds:
		if str(m.get("type", "")) != "ankan":
			return true
	return false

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
	var sw := 27 + engine.seat_wind_of(seat)
	var rw := 27 + engine.round_wind
	for m in engine.melds[seat]:
		if m["type"] != "chi":
			var mt := MahjongTile.type_of(m["tiles"][0])
			if mt == sw or mt == rw or MahjongTile.is_dragon(mt):
				return true
	if engine.rules.kuitan_allowed and MahjongTile.is_simple(called_t):
		var yao_cnt := 0
		for tid in remaining_hand:
			if MahjongTile.is_yaochuu(int(tid) >> 2):
				yao_cnt += 1
		if yao_cnt <= 1:
			return true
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

static func _open_yaku_viable_with_melds(
	engine: MatchEngine, seat: int, remaining_hand: Array[int], sim_melds: Array, flush_weight: float
) -> bool:
	var sw := 27 + engine.seat_wind_of(seat)
	var rw := 27 + engine.round_wind
	var pon_cnt := 0
	var all_melds_simple := true
	var suit_set := {}
	for m in sim_melds:
		if m["type"] != "chi":
			pon_cnt += 1
			var mt := int(m["tiles"][0]) >> 2
			if mt == sw or mt == rw or MahjongTile.is_dragon(mt):
				return true
		for tid in m["tiles"]:
			var t := int(tid) >> 2
			if MahjongTile.is_yaochuu(t):
				all_melds_simple = false
			var s := MahjongTile.suit_of_type(t)
			if s < 3:
				suit_set[s] = true

	# Tanyao path
	if engine.rules.kuitan_allowed and all_melds_simple:
		var yao_cnt := 0
		for tid in remaining_hand:
			if MahjongTile.is_yaochuu(int(tid) >> 2):
				yao_cnt += 1
		if yao_cnt <= 1:
			return true

	# Honitsu / Chinitsu path
	if suit_set.size() <= 1:
		var dom: int = int(suit_set.keys()[0]) if suit_set.size() == 1 else _dominant_suit(remaining_hand, sim_melds)
		if dom != -1:
			var off_suit := 0
			for tid in remaining_hand:
				var s := MahjongTile.suit_of_type(int(tid) >> 2)
				if s < 3 and s != dom:
					off_suit += 1
			if off_suit <= (2 if flush_weight >= 0.5 else 1):
				return true

	# Toitoi path (already >= 2 Pon/Kan melds and >= 2 pairs/triplets remaining)
	if pon_cnt >= 2:
		var c := MahjongTile.counts34_from_ids(remaining_hand)
		var pt_cnt := 0
		for t in range(34):
			if c[t] >= 2:
				pt_cnt += 1
		if pt_cnt >= 2:
			return true

	return false

static func _any_opponent_riichi(engine: MatchEngine, seat: int) -> bool:
	for s in range(engine.player_count):
		if s != seat and (not engine.rules.is_teammate(seat, s)) and engine.is_riichi[s]:
			return true
	return false

static func _pick_safest_discard(engine: MatchEngine, seat: int, legal_discards: Array[int], visible: Array[int]) -> int:
	var dctx := _build_defense_context(engine, seat)
	var best_tid := legal_discards[0]
	var min_loss := 1e12
	for tid in legal_discards:
		var t := tid >> 2
		var d := _eval_tile_deal_in(dctx, engine, seat, t, visible)
		var score: float = float(d["loss"]) + (50.0 if (engine.rules.aka_dora_enabled and MahjongTile.is_red_five(tid)) else 0.0)
		if score < min_loss:
			min_loss = score
			best_tid = tid
	return best_tid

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
		for tid in m["tiles"]:
			var s := MahjongTile.suit_of_type(int(tid) >> 2)
			if s < 3:
				suit_cnt[s] += 1
	var best_s := -1
	var best_c := 0
	for s in range(3):
		if suit_cnt[s] > best_c:
			best_c = suit_cnt[s]
			best_s = s
	return best_s if best_c >= 7 else -1

static func choose_duel_b_guess(engine: MatchEngine, defender_seat: int) -> Array[int]:
	## Smart Phase B 2-tile wait prediction for Ten-Harada 1v1 Duel.
	var atk := engine.duel_attacker
	var atk_disc_types := {}
	if atk >= 0 and atk < engine.discards.size():
		for d in engine.discards[atk]:
			atk_disc_types[int(d["tile_id"]) >> 2] = true
	var missed := {}
	for hitem in engine.duel_b_history:
		for gt in hitem.get("guesses", []):
			missed[int(gt)] = true
	var vis := engine.get_visible_counts34(defender_seat)
	var pool: Array[Dictionary] = []
	for t in range(34):
		if vis[t] >= 4 or missed.has(t) or atk_disc_types.has(t):
			continue
		var score := float(4 - vis[t]) * 2.0
		if t < 27:
			var num := t % 9
			score += 3.0 if (num >= 2 and num <= 6) else 1.2
			# Suji deduction: if opponent cut t +/- 3, wait is slightly higher value
			if num >= 3 and atk_disc_types.has(t - 3): score += 1.0
			if num <= 5 and atk_disc_types.has(t + 3): score += 1.0
		pool.append({"t": t, "s": score + engine.rng.randf() * 1.5})
	if pool.size() < 2:
		pool.clear()
		for t in range(34):
			if not missed.has(t):
				pool.append({"t": t, "s": float(4 - vis[t]) + engine.rng.randf()})
	pool.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["s"]) > float(b["s"]))
	return [int(pool[0]["t"]), int(pool[1]["t"])]
