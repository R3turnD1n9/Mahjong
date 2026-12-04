class_name MatchEngine
extends RefCounted
## Pure-logic 4-player Japanese Riichi Mahjong Match & Round State Machine.
## Completely decoupled from Godot SceneTree / UI for deterministic headless testing.

enum Phase {
	IDLE,
	WAIT_SELF_ACTION,
	WAIT_CLAIMS,
	ROUND_OVER,
	MATCH_OVER,
}

var rules: RulesConfig = RulesConfig.new()
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var player_count: int = 4

# Match-level state
var scores: Array[int] = [25000, 25000, 25000, 25000]
var round_wind: int = 0          # 0=East, 1=South
var round_index: int = 0         # 0..3 (4P) or 0..2 (3P)
var dealer_seat: int = 0         # 0..player_count-1
var honba: int = 0
var riichi_sticks: int = 0

# Round-level state
var phase: Phase = Phase.IDLE
var wall: Array[int] = []
var dead_wall: Array[int] = []
var dora_count: int = 1
var total_kans: int = 0
var kan_owners: Dictionary = {}  # seat -> count (for 4-kan abortive check)

var hands: Array = [[], [], [], []]       # Array of Array[int]
var melds: Array = [[], [], [], []]       # Array of Array[Dictionary]
var discards: Array = [[], [], [], []]    # Array of Array[Dictionary]
var kitas: Array = [[], [], [], []]       # Extracted North tile IDs per seat (Sanma Kita)
var is_riichi: Array[bool] = [false, false, false, false]
var is_double_riichi: Array[bool] = [false, false, false, false]
var ippatsu_active: Array[bool] = [false, false, false, false]
var temp_furiten: Array[bool] = [false, false, false, false]
var riichi_furiten: Array[bool] = [false, false, false, false]
var riichi_discard_index: Array[int] = [-1, -1, -1, -1] # river index at Riichi

var turn_seat: int = 0
var drawn_tile_id: int = -1
var last_discard_tile_id: int = -1
var last_discard_seat: int = -1
var rinshan_pending: bool = false
var first_turn_intact: bool = true # For Tenhou / Chiihou / Double Riichi / 4 Winds / 9 Terminals
var turns_taken: Array[int] = [0, 0, 0, 0]
var forbidden_discard_types: Array[int] = [] # Kuikae restriction for current turn

# Claim window state
var pending_claim_seats: Array[int] = []
var submitted_claims: Dictionary = {}   # seat -> claim dict
var chankan_mode: bool = false          # True when claims are for robbing a Shouminkan or Kita
var chankan_is_kita: bool = false       # True specifically when robbing a Sanma Kita
var chankan_tile_id: int = -1
var chankan_seat: int = -1

# Last round outcome & OpenRiichi-style replay log
var last_round_result: Dictionary = {}
var replay_log: Array[Dictionary] = []

func start_match(cfg: RulesConfig = null, seed_val: int = 0) -> void:
	rules = cfg if cfg != null else RulesConfig.new()
	player_count = rules.player_count
	if seed_val != 0:
		rng.seed = seed_val
	else:
		rng.randomize()
	scores.clear()
	scores.resize(player_count)
	scores.fill(rules.starting_points)
	round_wind = 0
	round_index = 0
	dealer_seat = 0
	honba = 0
	riichi_sticks = 0
	replay_log.clear()
	start_round()

func start_round() -> void:
	wall.clear()
	dead_wall.clear()
	dora_count = 1
	total_kans = 0
	kan_owners.clear()
	hands = []
	melds = []
	discards = []
	kitas = []
	is_riichi = []
	is_double_riichi = []
	ippatsu_active = []
	temp_furiten = []
	riichi_furiten = []
	riichi_discard_index = []
	turns_taken = []
	for _s in range(player_count):
		hands.append([])
		melds.append([])
		discards.append([])
		kitas.append([])
		is_riichi.append(false)
		is_double_riichi.append(false)
		ippatsu_active.append(false)
		temp_furiten.append(false)
		riichi_furiten.append(false)
		riichi_discard_index.append(-1)
		turns_taken.append(0)
	first_turn_intact = true
	rinshan_pending = false
	chankan_mode = false
	chankan_is_kita = false
	chankan_tile_id = -1
	chankan_seat = -1
	forbidden_discard_types.clear()
	pending_claim_seats.clear()
	submitted_claims.clear()
	last_discard_tile_id = -1
	last_discard_seat = -1
	last_round_result = {}

	# Build & Fisher-Yates shuffle deck: 136 tiles (4P) or 108 tiles (3P Sanma: 2m..8m removed)
	var deck: Array[int] = []
	for i in range(136):
		var t := i >> 2
		if rules.is_sanma() and t >= 1 and t <= 7:
			continue
		deck.append(i)
	for i in range(deck.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := deck[i]
		deck[i] = deck[j]
		deck[j] = tmp

	# Dead wall (14 tiles):
	#   indices 0..3: rinshan draw tiles
	#   indices 4..8: dora indicators (up to 5)
	#   indices 9..13: ura-dora indicators (up to 5)
	for _k in range(14):
		dead_wall.append(deck.pop_back())
	wall = deck

	# Deal 13 tiles to each player (leaves 70 live tiles in 4P, 55 live tiles in 3P)
	for seat in range(player_count):
		var h: Array[int] = []
		for _k in range(13):
			h.append(wall.pop_back())
		MahjongTile.sort_ids(h)
		hands[seat] = h

	var init_hands: Array = []
	for s in range(player_count):
		init_hands.append(hands[s].duplicate())
	replay_log.append({
		"event": "round_start",
		"player_count": player_count,
		"match_mode": rules.match_mode,
		"aka_dora_enabled": rules.aka_dora_enabled,
		"kuitan_allowed": rules.kuitan_allowed,
		"round_wind": round_wind,
		"round_index": round_index,
		"dealer": dealer_seat,
		"honba": honba,
		"riichi_sticks": riichi_sticks,
		"wall_remaining": wall.size(),
		"dora_indicators": get_dora_indicators(),
		"scores": scores.duplicate(),
		"hands": init_hands,
	})

	turn_seat = dealer_seat
	_draw_for_turn(turn_seat, false)

func seat_wind_of(seat: int) -> int:
	return (seat - dealer_seat + player_count) % player_count

func get_dora_indicators() -> Array[int]:
	var out: Array[int] = []
	for i in range(mini(dora_count, 5)):
		var idx := 4 + i
		if idx < dead_wall.size() and dead_wall[idx] >= 0:
			out.append(dead_wall[idx])
	return out

func get_ura_dora_indicators() -> Array[int]:
	var out: Array[int] = []
	for i in range(mini(dora_count, 5)):
		var idx := 9 + i
		if idx < dead_wall.size() and dead_wall[idx] >= 0:
			out.append(dead_wall[idx])
	return out

func get_wall_remaining() -> int:
	return wall.size()

func get_visible_counts34(perspective_seat: int = -1) -> Array[int]:
	var c: Array[int] = []
	c.resize(34)
	c.fill(0)
	for ind in get_dora_indicators():
		c[ind >> 2] += 1
	for s in range(player_count):
		for d in discards[s]:
			if not d["called"]:
				c[int(d["tile_id"]) >> 2] += 1
		for m in melds[s]:
			for tid in m["tiles"]:
				c[int(tid) >> 2] += 1
		for ktid in kitas[s]:
			c[int(ktid) >> 2] += 1
	if perspective_seat >= 0 and perspective_seat < player_count:
		for tid in hands[perspective_seat]:
			c[int(tid) >> 2] += 1
	return c

func _draw_for_turn(seat: int, is_rinshan: bool) -> void:
	turn_seat = seat
	forbidden_discard_types.clear()
	temp_furiten[seat] = false

	if is_rinshan:
		if dead_wall.size() < 4 or dead_wall[0] < 0:
			_finish_exhaustive_draw()
			return
		drawn_tile_id = dead_wall[0]
		# Shift only the 4 rinshan slots (0..3) and replenish from live wall tail
		# so Dora indicators (4..8) and Ura-Dora indicators (9..13) remain fixed!
		dead_wall[0] = dead_wall[1]
		dead_wall[1] = dead_wall[2]
		dead_wall[2] = dead_wall[3]
		if not wall.is_empty():
			dead_wall[3] = wall.pop_front()
		else:
			dead_wall[3] = -1
		rinshan_pending = true
	else:
		if wall.is_empty():
			_finish_exhaustive_draw()
			return
		drawn_tile_id = wall.pop_back()
		rinshan_pending = false

	var h: Array[int] = hands[seat]
	h.append(drawn_tile_id)
	phase = Phase.WAIT_SELF_ACTION
	replay_log.append({
		"event": "draw",
		"seat": seat,
		"tile": drawn_tile_id,
		"rinshan": is_rinshan,
		"wall_remaining": wall.size(),
	})

func _build_eval_context(seat: int, is_tsumo: bool, is_chankan: bool = false) -> Dictionary:
	var is_tenhou := is_tsumo and first_turn_intact and seat == dealer_seat and turns_taken[seat] == 0
	var is_chiihou := is_tsumo and first_turn_intact and seat != dealer_seat and turns_taken[seat] == 0
	return {
		"is_tsumo": is_tsumo,
		"seat_wind": seat_wind_of(seat),
		"round_wind": round_wind,
		"is_riichi": is_riichi[seat],
		"is_double_riichi": is_double_riichi[seat],
		"is_ippatsu": ippatsu_active[seat],
		"is_haitei": is_tsumo and wall.is_empty() and not rinshan_pending,
		"is_houtei": (not is_tsumo) and wall.is_empty() and not is_chankan,
		"is_rinshan": is_tsumo and rinshan_pending,
		"is_chankan": is_chankan,
		"is_tenhou": is_tenhou,
		"is_chiihou": is_chiihou,
		"dora_indicators": get_dora_indicators(),
		"ura_dora_indicators": get_ura_dora_indicators(),
		"kuitan_allowed": rules.kuitan_allowed,
		"aka_dora_enabled": rules.aka_dora_enabled,
		"is_sanma": rules.is_sanma(),
		"kita_tiles": kitas[seat].duplicate(),
	}

func is_furiten(seat: int) -> bool:
	if temp_furiten[seat] or riichi_furiten[seat]:
		return true
	var h: Array[int] = hands[seat]
	# Discard-pile furiten only applies to a 3n+1 resting hand (after discarding).
	if h.size() != 13 - 3 * melds[seat].size():
		return false
	var counts := MahjongTile.counts34_from_ids(h)
	var waits := ShantenCalc.get_tenpai_waits(counts, melds[seat].size())
	if waits.is_empty():
		return false
	for d in discards[seat]:
		var dt := int(d["tile_id"]) >> 2
		if dt in waits:
			return true
	return false

static func is_post_discard_furiten(
	hand_after: Array[int],
	meld_count: int,
	seat_discards: Array,
	extra_discard_tid: int = -1,
	riichi_furi: bool = false
) -> bool:
	if riichi_furi:
		return true
	if hand_after.size() != 13 - 3 * meld_count:
		return false
	var counts := MahjongTile.counts34_from_ids(hand_after)
	var waits := ShantenCalc.get_tenpai_waits(counts, meld_count)
	if waits.is_empty():
		return false
	if extra_discard_tid >= 0 and ((extra_discard_tid >> 2) in waits):
		return true
	for d in seat_discards:
		var dt := int(d["tile_id"]) >> 2
		if dt in waits:
			return true
	return false

func get_self_actions(seat: int) -> Dictionary:
	var res := {
		"can_tsumo": false,
		"tsumo_eval": {},
		"can_riichi": false,
		"riichi_discards": [],      # Array[int] tile_ids that allow declaring Riichi
		"ankan_types": [],          # Array[int] tile_types eligible for closed Kan
		"shouminkan_tiles": [],     # Array[int] tile_ids eligible for added Kan
		"kita_tiles": [],           # Array[int] North tile_ids eligible for Sanma Kita extraction
		"can_kyuushu": false,
		"forbidden_discard_types": forbidden_discard_types.duplicate(),
	}
	if phase != Phase.WAIT_SELF_ACTION or seat != turn_seat:
		return res

	var h: Array[int] = hands[seat]
	var m_list: Array = melds[seat]

	# 1. Tsumo check (only valid when drawn_tile_id != -1, i.e., not right after Chi/Pon)
	if drawn_tile_id != -1:
		var eval := HandEval.evaluate(h, m_list, drawn_tile_id, _build_eval_context(seat, true))
		if eval["valid"]:
			res["can_tsumo"] = true
			res["tsumo_eval"] = eval

	# 2. Riichi check: closed hand, not yet riichi, >= 1000 points, >= 4 tiles in wall
	var hand_closed := true
	for m in m_list:
		if m["type"] != "ankan":
			hand_closed = false
			break
	if hand_closed and (not is_riichi[seat]) and scores[seat] >= 1000 and wall.size() >= player_count:
		var counts := MahjongTile.counts34_from_ids(h)
		var riichi_tids: Array[int] = []
		var checked_types := {}
		for tid in h:
			var t := tid >> 2
			if checked_types.has(t):
				if checked_types[t]:
					riichi_tids.append(tid)
				continue
			counts[t] -= 1
			var waits := ShantenCalc.get_tenpai_waits(counts, m_list.size())
			counts[t] += 1
			var ok := not waits.is_empty()
			checked_types[t] = ok
			if ok:
				riichi_tids.append(tid)
		if not riichi_tids.is_empty():
			res["can_riichi"] = true
			res["riichi_discards"] = riichi_tids

	# 3. Kan checks (Ankan & Shouminkan) — require total_kans < 4 and wall >= 1
	if drawn_tile_id != -1 and total_kans < 4 and wall.size() >= 1:
		var counts := MahjongTile.counts34_from_ids(h)
		for t in range(34):
			if counts[t] == 4:
				if not is_riichi[seat]:
					res["ankan_types"].append(t)
				elif (drawn_tile_id >> 2) == t:
					# Under Riichi, ankan allowed only if waits do not change
					var before_c := counts.duplicate()
					before_c[t] -= 1
					var waits_before := ShantenCalc.get_tenpai_waits(before_c, m_list.size())
					var after_c := counts.duplicate()
					after_c[t] = 0
					var waits_after := ShantenCalc.get_tenpai_waits(after_c, m_list.size() + 1)
					if waits_before == waits_after and not waits_after.is_empty():
						res["ankan_types"].append(t)

		if not is_riichi[seat]:
			for m in m_list:
				if m["type"] == "pon":
					var pt := MahjongTile.type_of(m["tiles"][0])
					for tid in h:
						if (tid >> 2) == pt:
							res["shouminkan_tiles"].append(tid)
							break

	# 4. Sanma Kita (Extract North wind 4z = type 30 as bonus Dora + Rinshan draw)
	if rules.is_sanma() and drawn_tile_id != -1 and wall.size() >= 1:
		if is_riichi[seat]:
			if (drawn_tile_id >> 2) == 30:
				res["kita_tiles"].append(drawn_tile_id)
		else:
			for tid in h:
				if (tid >> 2) == 30:
					res["kita_tiles"].append(tid)

	# 5. Kyuushu Kyuuhai (Nine Different Terminals/Honors on uninterrupted 1st turn)
	if rules.abortive_draws_enabled and first_turn_intact and turns_taken[seat] == 0 and drawn_tile_id != -1:
		var uniq_y := {}
		for tid in h:
			var t := tid >> 2
			if MahjongTile.is_yaochuu(t):
				uniq_y[t] = true
		if uniq_y.size() >= 9:
			res["can_kyuushu"] = true

	return res

func get_legal_discards(seat: int) -> Array[int]:
	var h: Array[int] = hands[seat]
	if is_riichi[seat] and drawn_tile_id != -1:
		return [drawn_tile_id]
	var out: Array[int] = []
	for tid in h:
		if not ((tid >> 2) in forbidden_discard_types):
			out.append(tid)
	if out.is_empty():
		return h.duplicate()
	return out

func do_discard(seat: int, tile_id: int, declare_riichi: bool = false) -> bool:
	if phase != Phase.WAIT_SELF_ACTION or seat != turn_seat:
		return false
	var h: Array[int] = hands[seat]
	var idx := h.find(tile_id)
	if idx == -1:
		return false
	if is_riichi[seat] and drawn_tile_id != -1 and tile_id != drawn_tile_id:
		return false
	if (tile_id >> 2) in forbidden_discard_types and h.size() > 1:
		return false

	var was_tsumogiri := (tile_id == drawn_tile_id)
	h.remove_at(idx)
	MahjongTile.sort_ids(h)
	drawn_tile_id = -1
	rinshan_pending = false
	forbidden_discard_types.clear()

	# Clear own ippatsu & temporary furiten when completing a discard
	ippatsu_active[seat] = false
	temp_furiten[seat] = false

	var riichi_now := false
	if declare_riichi and not is_riichi[seat] and scores[seat] >= 1000:
		# Verify hand is tenpai after discard
		var counts := MahjongTile.counts34_from_ids(h)
		if not ShantenCalc.get_tenpai_waits(counts, melds[seat].size()).is_empty():
			is_riichi[seat] = true
			is_double_riichi[seat] = first_turn_intact and turns_taken[seat] == 0
			ippatsu_active[seat] = true
			scores[seat] -= 1000
			riichi_sticks += 1
			riichi_discard_index[seat] = discards[seat].size()
			riichi_now = true

	discards[seat].append({
		"tile_id": tile_id,
		"is_riichi_tile": riichi_now,
		"is_tsumogiri": was_tsumogiri,
		"called": false,
	})
	turns_taken[seat] += 1
	last_discard_tile_id = tile_id
	last_discard_seat = seat

	replay_log.append({
		"event": "discard", "seat": seat, "tile": tile_id,
		"riichi": riichi_now, "tsumogiri": was_tsumogiri,
		"scores": scores.duplicate(), "riichi_sticks": riichi_sticks,
	})

	# Check 1st-round intactness
	var all_took_one := true
	for s in range(player_count):
		if turns_taken[s] == 0:
			all_took_one = false
			break
	if all_took_one:
		# Check Four Winds abortive draw (4P only) BEFORE turning off first_turn_intact
		if rules.abortive_draws_enabled and player_count == 4 and first_turn_intact and _check_four_winds_abort():
			first_turn_intact = false
			_finish_abortive_draw("res_abort_4w")
			return true
		first_turn_intact = false

	# Open claim window for the other players
	_open_claim_window(seat, tile_id, false, false)
	return true

func do_tsumo(seat: int) -> bool:
	if phase != Phase.WAIT_SELF_ACTION or seat != turn_seat or drawn_tile_id == -1:
		return false
	var eval := HandEval.evaluate(hands[seat], melds[seat], drawn_tile_id, _build_eval_context(seat, true))
	if not eval["valid"]:
		return false

	var deltas: Array[int] = []
	deltas.resize(player_count)
	deltas.fill(0)
	var is_dealer := (seat == dealer_seat)
	var honba_each := honba * 100
	var total_gain := riichi_sticks * 1000

	# Standard Tsumo payments (in 3P Sanma, looping over the 2 opponents naturally implements Tsumo-zon)
	for other in range(player_count):
		if other == seat:
			continue
		var pay: int = eval["tsumo_non_dealer"]
		if not is_dealer and other == dealer_seat:
			pay = eval["tsumo_dealer"]
		pay += honba_each
		deltas[other] -= pay
		total_gain += pay
	deltas[seat] += total_gain

	for s in range(player_count):
		scores[s] += deltas[s]
	riichi_sticks = 0

	last_round_result = {
		"type": "tsumo",
		"winners": [{
			"seat": seat,
			"eval": eval,
			"hand": hands[seat].duplicate(),
			"melds": melds[seat].duplicate(true),
			"kitas": kitas[seat].duplicate(),
			"win_tile": drawn_tile_id,
			"is_riichi": is_riichi[seat],
		}],
		"loser_seat": -1,
		"deltas": deltas,
		"dealer_repeats": is_dealer,
		"dora_indicators": get_dora_indicators(),
		"ura_dora_indicators": get_ura_dora_indicators(),
	}
	phase = Phase.ROUND_OVER
	replay_log.append({
		"event": "tsumo", "seat": seat, "han": eval["han"], "fu": eval["fu"],
		"deltas": deltas, "scores": scores.duplicate(), "result": last_round_result.duplicate(true),
	})
	return true

func do_kita(seat: int, tile_id: int) -> bool:
	## 3-player Sanma: Extract North wind (4z, type 30) as bonus Dora (+1 han) & draw Rinshan tile.
	## Opponents may rob the extracted North (Chankan / Ron) just like Shouminkan.
	if (not rules.is_sanma()) or phase != Phase.WAIT_SELF_ACTION or seat != turn_seat or drawn_tile_id == -1:
		return false
	if wall.is_empty():
		return false
	var h: Array[int] = hands[seat]
	if (tile_id >> 2) != 30 or not (tile_id in h):
		return false
	if is_riichi[seat] and tile_id != drawn_tile_id:
		return false

	h.erase(tile_id)
	MahjongTile.sort_ids(h)
	drawn_tile_id = -1
	kitas[seat].append(tile_id)
	first_turn_intact = false
	for s in range(player_count):
		ippatsu_active[s] = false
	replay_log.append({"event": "kita", "seat": seat, "tile": tile_id})

	# Check if any opponent can Ron/Chankan this extracted North
	_open_claim_window(seat, tile_id, true, true)
	if phase != Phase.WAIT_CLAIMS:
		_draw_for_turn(seat, true)
	return true

func do_ankan(seat: int, tile_type: int) -> bool:
	if phase != Phase.WAIT_SELF_ACTION or seat != turn_seat or total_kans >= 4:
		return false
	var h: Array[int] = hands[seat]
	var kan_tiles: Array[int] = []
	for tid in h:
		if (tid >> 2) == tile_type:
			kan_tiles.append(tid)
	if kan_tiles.size() != 4:
		return false
	for tid in kan_tiles:
		h.erase(tid)
	melds[seat].append({"type": "ankan", "tiles": kan_tiles, "called_tile": -1, "from_seat": seat})
	_after_kan_declared(seat, false, -1, "ankan", kan_tiles)
	return true

func do_shouminkan(seat: int, tile_id: int) -> bool:
	if phase != Phase.WAIT_SELF_ACTION or seat != turn_seat or total_kans >= 4:
		return false
	var h: Array[int] = hands[seat]
	if not (tile_id in h):
		return false
	var t := tile_id >> 2
	var target_meld: Dictionary = {}
	for m in melds[seat]:
		if m["type"] == "pon" and MahjongTile.type_of(m["tiles"][0]) == t:
			target_meld = m
			break
	if target_meld.is_empty():
		return false
	h.erase(tile_id)
	target_meld["type"] = "shouminkan"
	target_meld["tiles"].append(tile_id)
	# Check for Chankan (robbing a Kan) before drawing rinshan
	_open_claim_window(seat, tile_id, true, false)
	if phase != Phase.WAIT_CLAIMS:
		_after_kan_declared(seat, true, tile_id, "shouminkan", target_meld["tiles"].duplicate())
	return true

func _after_kan_declared(seat: int, _is_open_kan: bool, _tile_id: int, kan_kind: String = "", kan_tiles: Array = []) -> void:
	first_turn_intact = false
	for s in range(player_count):
		ippatsu_active[s] = false
	total_kans += 1
	kan_owners[seat] = int(kan_owners.get(seat, 0)) + 1
	dora_count = mini(5, dora_count + 1)
	replay_log.append({
		"event": "kan",
		"seat": seat,
		"kan_kind": kan_kind,
		"tiles": kan_tiles.duplicate(),
		"dora_indicators": get_dora_indicators(),
		"total_kans": total_kans,
	})

	# Check Four Kans abortive draw (if 4 kans split across >= 2 players)
	if rules.abortive_draws_enabled and total_kans == 4 and kan_owners.size() >= 2:
		_finish_abortive_draw("res_abort_4k")
		return
	_draw_for_turn(seat, true)

func do_kyuushu_draw(seat: int) -> bool:
	var acts := get_self_actions(seat)
	if not acts["can_kyuushu"]:
		return false
	_finish_abortive_draw("res_abort_9")
	return true

func _open_claim_window(source_seat: int, tile_id: int, is_chankan: bool, is_kita: bool = false) -> void:
	chankan_mode = is_chankan
	chankan_is_kita = is_chankan and is_kita
	chankan_tile_id = tile_id if is_chankan else -1
	chankan_seat = source_seat if is_chankan else -1
	pending_claim_seats.clear()
	submitted_claims.clear()

	for offset in range(1, player_count):
		var s: int = (source_seat + offset) % player_count
		var opts := _compute_claim_options(s, source_seat, tile_id, is_chankan)
		if opts["has_any"]:
			pending_claim_seats.append(s)

	if pending_claim_seats.is_empty():
		if is_chankan:
			# Caller handles continuation (rinshan draw for Kita or _after_kan_declared for Shouminkan)
			chankan_mode = false
			chankan_is_kita = false
		else:
			_resolve_no_claims(source_seat)
	else:
		phase = Phase.WAIT_CLAIMS

func get_claim_options(seat: int) -> Dictionary:
	if phase != Phase.WAIT_CLAIMS or not (seat in pending_claim_seats):
		return {"has_any": false, "can_ron": false, "ron_eval": {}, "can_pon": false, "pon_tiles": [], "pon_combos": [], "can_daiminkan": false, "daiminkan_tiles": [], "chi_combos": []}
	var src := chankan_seat if chankan_mode else last_discard_seat
	var tid := chankan_tile_id if chankan_mode else last_discard_tile_id
	return _compute_claim_options(seat, src, tid, chankan_mode)

func _distinct_type_reps(h: Array[int], tile_type: int) -> Array[int]:
	var normal_id := -1
	var red_id := -1
	for hid in h:
		if (hid >> 2) != tile_type:
			continue
		if rules.aka_dora_enabled and MahjongTile.is_red_five(hid):
			if red_id == -1:
				red_id = hid
		elif normal_id == -1:
			normal_id = hid
	var reps: Array[int] = []
	if normal_id != -1:
		reps.append(normal_id)
	if red_id != -1:
		reps.append(red_id)
	return reps

func _compute_claim_options(seat: int, source_seat: int, tile_id: int, is_chankan: bool) -> Dictionary:
	var opts := {
		"has_any": false,
		"can_ron": false,
		"ron_eval": {},
		"can_pon": false,
		"pon_tiles": [],
		"pon_combos": [],
		"can_daiminkan": false,
		"daiminkan_tiles": [],
		"chi_combos": [], # Array of Array[int] (2 hand tiles each)
	}
	var h: Array[int] = hands[seat]
	var t := tile_id >> 2

	# 1. Ron check (only if NOT furiten)
	if not is_furiten(seat):
		var test_h: Array[int] = h.duplicate()
		test_h.append(tile_id)
		var eval := HandEval.evaluate(test_h, melds[seat], tile_id, _build_eval_context(seat, false, is_chankan))
		if eval["valid"]:
			opts["can_ron"] = true
			opts["ron_eval"] = eval
			opts["has_any"] = true

	if is_chankan:
		return opts

	# Cannot Pon/Chi/Daiminkan if in Riichi or if wall is empty (no tile left to discard/draw)
	if is_riichi[seat] or wall.is_empty():
		return opts

	# 2. Pon & Daiminkan (exposing with vs without Red 5 when holding 3+ copies incl. Aka-5)
	var same_tiles: Array[int] = []
	var pon_normals: Array[int] = []
	var pon_reds: Array[int] = []
	for hid in h:
		if (hid >> 2) == t:
			same_tiles.append(hid)
			if rules.aka_dora_enabled and MahjongTile.is_red_five(hid):
				pon_reds.append(hid)
			else:
				pon_normals.append(hid)
	if same_tiles.size() >= 2:
		var pon_combos: Array = []
		if not pon_reds.is_empty() and pon_normals.size() >= 2:
			pon_combos.append([pon_normals[0], pon_normals[1]])
			pon_combos.append([pon_reds[0], pon_normals[0]])
		else:
			pon_combos.append([same_tiles[0], same_tiles[1]])
		opts["can_pon"] = true
		opts["pon_combos"] = pon_combos
		opts["pon_tiles"] = pon_combos[0]
		opts["has_any"] = true
	if same_tiles.size() == 3 and total_kans < 4:
		opts["can_daiminkan"] = true
		opts["daiminkan_tiles"] = same_tiles.duplicate()
		opts["has_any"] = true

	# 3. Chi (4P only! Strictly prohibited in 3-player Sanma; preserves Red 5 vs normal 5 choices)
	if (not rules.is_sanma()) and (source_seat + 1) % player_count == seat and t < 27:
		var num := t % 9
		var chi_pairs: Array = []
		if num >= 2:
			chi_pairs.append([t - 2, t - 1])
		if num >= 1 and num <= 7:
			chi_pairs.append([t - 1, t + 1])
		if num <= 6:
			chi_pairs.append([t + 1, t + 2])
		for pair in chi_pairs:
			var reps_a := _distinct_type_reps(h, int(pair[0]))
			if reps_a.is_empty():
				continue
			var reps_b := _distinct_type_reps(h, int(pair[1]))
			if reps_b.is_empty():
				continue
			for ra in reps_a:
				for rb in reps_b:
					opts["chi_combos"].append([ra, rb])
		if not opts["chi_combos"].is_empty():
			opts["has_any"] = true

	return opts

func submit_claim(seat: int, claim: Dictionary) -> bool:
	if phase != Phase.WAIT_CLAIMS or not (seat in pending_claim_seats):
		return false
	submitted_claims[seat] = claim
	# Check missed Ron -> Furiten!
	var opts := get_claim_options(seat)
	if opts["can_ron"] and str(claim.get("type", "skip")) != "ron":
		temp_furiten[seat] = true
		if is_riichi[seat]:
			riichi_furiten[seat] = true

	if submitted_claims.size() == pending_claim_seats.size():
		_resolve_claims()
	return true

func _resolve_claims() -> void:
	var src_seat := chankan_seat if chankan_mode else last_discard_seat
	var tid := chankan_tile_id if chankan_mode else last_discard_tile_id

	# Priority 1: Ron (support multiple Ron; head-bump priority for Riichi sticks & Honba)
	var ron_seats: Array[int] = []
	for offset in range(1, player_count):
		var s: int = (src_seat + offset) % player_count
		if submitted_claims.has(s) and str(submitted_claims[s].get("type", "")) == "ron":
			ron_seats.append(s)
	if not ron_seats.is_empty():
		var was_chankan := chankan_mode
		chankan_mode = false
		chankan_is_kita = false
		_execute_ron(ron_seats, src_seat, tid, was_chankan)
		return

	if chankan_mode:
		var was_kita := chankan_is_kita
		chankan_mode = false
		chankan_is_kita = false
		if was_kita:
			_draw_for_turn(src_seat, true)
		else:
			var sm_tiles: Array = [tid]
			for m in melds[src_seat]:
				if m["type"] == "shouminkan" and tid in m["tiles"]:
					sm_tiles = m["tiles"].duplicate()
					break
			_after_kan_declared(src_seat, true, tid, "shouminkan", sm_tiles)
		return

	# Priority 2: Pon / Daiminkan
	for offset in range(1, player_count):
		var s: int = (src_seat + offset) % player_count
		if not submitted_claims.has(s):
			continue
		var ctype := str(submitted_claims[s].get("type", "skip"))
		if ctype == "daiminkan":
			_execute_open_meld(s, src_seat, tid, "daiminkan", submitted_claims[s].get("tiles", []))
			return
		if ctype == "pon":
			_execute_open_meld(s, src_seat, tid, "pon", submitted_claims[s].get("tiles", []))
			return

	# Priority 3: Chi (4P only)
	if not rules.is_sanma():
		var shimo := (src_seat + 1) % player_count
		if submitted_claims.has(shimo) and str(submitted_claims[shimo].get("type", "skip")) == "chi":
			_execute_open_meld(shimo, src_seat, tid, "chi", submitted_claims[shimo].get("tiles", []))
			return

	# Nobody claimed
	_resolve_no_claims(src_seat)

func _resolve_no_claims(source_seat: int) -> void:
	# Check Four Riichi abortive draw (4P only, after last discard's Ron check passed!)
	if rules.abortive_draws_enabled and player_count == 4 and is_riichi[0] and is_riichi[1] and is_riichi[2] and is_riichi[3]:
		_finish_abortive_draw("res_abort_4r")
		return
	var next_seat := (source_seat + 1) % player_count
	_draw_for_turn(next_seat, false)

func _execute_open_meld(seat: int, from_seat: int, called_tid: int, mtype: String, hand_tiles: Array) -> void:
	first_turn_intact = false
	for s in range(player_count):
		ippatsu_active[s] = false

	var h: Array[int] = hands[seat]
	var meld_tiles: Array[int] = [called_tid]
	for tid in hand_tiles:
		h.erase(int(tid))
		meld_tiles.append(int(tid))
	MahjongTile.sort_ids(meld_tiles)

	if not discards[from_seat].is_empty():
		discards[from_seat][-1]["called"] = true

	melds[seat].append({
		"type": mtype,
		"tiles": meld_tiles,
		"called_tile": called_tid,
		"from_seat": from_seat,
	})
	replay_log.append({
		"event": mtype,
		"seat": seat,
		"from": from_seat,
		"called_tile": called_tid,
		"tiles": meld_tiles.duplicate(),
	})

	if mtype == "daiminkan":
		_after_kan_declared(seat, true, called_tid, "daiminkan", meld_tiles)
		return

	# Set Kuikae restriction (cannot immediately discard same tile type, or opposite suji on Chi)
	forbidden_discard_types.clear()
	var ct := called_tid >> 2
	forbidden_discard_types.append(ct)
	if mtype == "chi":
		var types: Array[int] = []
		for tid in meld_tiles:
			types.append(tid >> 2)
		types.sort()
		if ct == types[0] and (types[2] % 9) < 8:
			forbidden_discard_types.append(types[2] + 1)
		elif ct == types[2] and (types[0] % 9) > 0:
			forbidden_discard_types.append(types[0] - 1)

	turn_seat = seat
	drawn_tile_id = -1
	rinshan_pending = false
	phase = Phase.WAIT_SELF_ACTION

func _execute_ron(ron_seats: Array[int], loser_seat: int, win_tid: int, is_chankan: bool) -> void:
	var deltas: Array[int] = []
	deltas.resize(player_count)
	deltas.fill(0)
	var winners: Array = []
	var dealer_won := false
	var honba_ron_unit := 200 if rules.is_sanma() else 300

	for idx in range(ron_seats.size()):
		var wseat := ron_seats[idx]
		if wseat == dealer_seat:
			dealer_won = true
		var full_h: Array[int] = hands[wseat].duplicate()
		full_h.append(win_tid)
		var eval := HandEval.evaluate(full_h, melds[wseat], win_tid, _build_eval_context(wseat, false, is_chankan))
		var pay: int = eval["ron_points"]
		var bonus := 0
		if idx == 0: # Head-bump recipient gets Honba + Riichi sticks
			pay += honba * honba_ron_unit
			bonus = riichi_sticks * 1000
		deltas[loser_seat] -= pay
		deltas[wseat] += pay + bonus
		winners.append({
			"seat": wseat,
			"eval": eval,
			"hand": full_h,
			"melds": melds[wseat].duplicate(true),
			"kitas": kitas[wseat].duplicate(),
			"win_tile": win_tid,
			"is_riichi": is_riichi[wseat],
		})

	for s in range(player_count):
		scores[s] += deltas[s]
	riichi_sticks = 0

	last_round_result = {
		"type": "ron",
		"winners": winners,
		"loser_seat": loser_seat,
		"deltas": deltas,
		"dealer_repeats": dealer_won,
		"dora_indicators": get_dora_indicators(),
		"ura_dora_indicators": get_ura_dora_indicators(),
	}
	phase = Phase.ROUND_OVER
	replay_log.append({
		"event": "ron", "winners": ron_seats, "loser": loser_seat,
		"deltas": deltas, "scores": scores.duplicate(), "result": last_round_result.duplicate(true),
	})

func _check_four_winds_abort() -> bool:
	if player_count != 4:
		return false
	var first_t := -1
	for s in range(4):
		if discards[s].size() != 1:
			return false
		var t := int(discards[s][0]["tile_id"]) >> 2
		if not MahjongTile.is_wind(t):
			return false
		if first_t == -1:
			first_t = t
		elif t != first_t:
			return false
	return true

func _finish_exhaustive_draw() -> void:
	var tenpai: Array[bool] = []
	tenpai.resize(player_count)
	tenpai.fill(false)
	var tenpai_count := 0
	var revealed_hands: Array = []
	for s in range(player_count):
		var c := MahjongTile.counts34_from_ids(hands[s])
		var waits := ShantenCalc.get_tenpai_waits(c, melds[s].size())
		if not waits.is_empty():
			tenpai[s] = true
			tenpai_count += 1
			var sorted_h: Array[int] = hands[s].duplicate()
			MahjongTile.sort_ids(sorted_h)
			revealed_hands.append({
				"seat": s,
				"hand": sorted_h,
				"melds": melds[s].duplicate(true),
				"kitas": kitas[s].duplicate(),
				"waits": waits,
			})

	var deltas: Array[int] = []
	deltas.resize(player_count)
	deltas.fill(0)
	var noten_pool := 2000 if rules.is_sanma() else 3000
	if tenpai_count > 0 and tenpai_count < player_count:
		var gain := noten_pool / tenpai_count
		var loss := noten_pool / (player_count - tenpai_count)
		for s in range(player_count):
			deltas[s] = gain if tenpai[s] else -loss
			scores[s] += deltas[s]

	last_round_result = {
		"type": "draw",
		"draw_reason_key": "res_draw",
		"tenpai": tenpai,
		"revealed_hands": revealed_hands,
		"deltas": deltas,
		"dealer_repeats": tenpai[dealer_seat],
		"dora_indicators": get_dora_indicators(),
		"ura_dora_indicators": [],
	}
	phase = Phase.ROUND_OVER
	replay_log.append({
		"event": "round_draw", "tenpai": tenpai, "deltas": deltas,
		"scores": scores.duplicate(), "result": last_round_result.duplicate(true),
	})

func _finish_abortive_draw(reason_key: String) -> void:
	var tenpai: Array[bool] = []
	tenpai.resize(player_count)
	tenpai.fill(false)
	var deltas: Array[int] = []
	deltas.resize(player_count)
	deltas.fill(0)
	var revealed_hands: Array = []
	if reason_key == "res_abort_4r":
		for s in range(player_count):
			var c := MahjongTile.counts34_from_ids(hands[s])
			var waits := ShantenCalc.get_tenpai_waits(c, melds[s].size())
			tenpai[s] = not waits.is_empty()
			var sorted_h: Array[int] = hands[s].duplicate()
			MahjongTile.sort_ids(sorted_h)
			revealed_hands.append({
				"seat": s,
				"hand": sorted_h,
				"melds": melds[s].duplicate(true),
				"kitas": kitas[s].duplicate(),
				"waits": waits,
			})
	last_round_result = {
		"type": "abort",
		"draw_reason_key": reason_key,
		"tenpai": tenpai,
		"revealed_hands": revealed_hands,
		"deltas": deltas,
		"dealer_repeats": true,
		"dora_indicators": get_dora_indicators(),
		"ura_dora_indicators": [],
	}
	phase = Phase.ROUND_OVER
	replay_log.append({
		"event": "abort", "reason": reason_key,
		"scores": scores.duplicate(), "result": last_round_result.duplicate(true),
	})

func advance_next_round() -> bool:
	## Advances to next round or sets Phase.MATCH_OVER. Returns true if match continues.
	if phase != Phase.ROUND_OVER:
		return false

	# Check busting (Tobi)
	if rules.bust_ends_match:
		for s in range(player_count):
			if scores[s] < 0:
				phase = Phase.MATCH_OVER
				return false

	# Single-round quick mode ends after 1 completed round (unless abortive draw)
	if (rules.match_mode in ["single", "4p_single", "3p_single"]) and last_round_result.get("type", "") != "abort":
		phase = Phase.MATCH_OVER
		return false

	var rtype: String = str(last_round_result.get("type", ""))
	var repeats: bool = bool(last_round_result.get("dealer_repeats", false))

	if repeats:
		honba += 1
	else:
		if rtype == "draw":
			honba += 1
		else:
			honba = 0
		dealer_seat = (dealer_seat + 1) % player_count
		round_index += 1
		if round_index >= rules.max_rounds_in_wind():
			round_index = 0
			round_wind += 1
			if round_wind > rules.max_round_wind():
				phase = Phase.MATCH_OVER
				return false

	start_round()
	return true

func get_final_standings() -> Array[Dictionary]:
	var arr: Array[Dictionary] = []
	for s in range(player_count):
		arr.append({"seat": s, "score": scores[s]})
	arr.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["score"] != b["score"]:
			return a["score"] > b["score"]
		return a["seat"] < b["seat"]
	)
	return arr
