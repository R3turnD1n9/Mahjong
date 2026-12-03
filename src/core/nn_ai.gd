class_name NnAi
extends RefCounted
## Pure-GDScript Lightweight Neural Network Riichi Mahjong AI (MJNN v1).
## Trained on 3.08M Discard/Riichi + 902K Claim decisions from Tenhou Phoenix & Mahjong Soul Throne.
## Runs folded float16 Suit-Aware Conv1D + Cross-Suit Rank + Global-Pool ResNet with zero external DLLs.

const DEFAULT_WEIGHTS_PATH := "res://assets/ai/mahjong_nn_v1.bin"

static var _loaded := false
static var _load_attempted := false
static var _disc_H: int = 0
static var _disc_B: int = 0
static var _claim_H: int = 0
static var _claim_B: int = 0
static var _disc: Dictionary = {}
static var _claim: Dictionary = {}

# Pre-allocated scratch buffers (zero per-turn heap churn)
static var _x_a := PackedFloat32Array()
static var _x_b := PackedFloat32Array()
static var _h_buf := PackedFloat32Array()
static var _g_cat := PackedFloat32Array()
static var _g_ctx := PackedFloat32Array()

static func is_ready() -> bool:
	if not _load_attempted:
		load_weights(DEFAULT_WEIGHTS_PATH)
	return _loaded

static func _read_f16_array(buf: PackedByteArray, off: Array, count: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(count)
	var pos: int = off[0]
	for i in range(count):
		out[i] = buf.decode_half(pos)
		pos += 2
	off[0] = pos
	return out

static func _load_backbone(buf: PackedByteArray, off: Array, H: int, n_blocks: int) -> Dictionary:
	var d := {}
	d["tw"] = _read_f16_array(buf, off, H * 48)
	d["gw"] = _read_f16_array(buf, off, H * 32)
	d["gb"] = _read_f16_array(buf, off, H)
	var blocks: Array = []
	for _b in range(n_blocks):
		var blk := {}
		blk["dw_w"] = _read_f16_array(buf, off, H * 5)
		blk["hon_w"] = _read_f16_array(buf, off, H)
		blk["rank_w"] = _read_f16_array(buf, off, H)
		blk["gw"] = _read_f16_array(buf, off, H * 2 * H)
		blk["gb"] = _read_f16_array(buf, off, H)
		blk["pw_w"] = _read_f16_array(buf, off, H * H)
		blk["pw_b"] = _read_f16_array(buf, off, H)
		blocks.append(blk)
	d["blocks"] = blocks
	return d

static func load_weights(bin_path: String = DEFAULT_WEIGHTS_PATH) -> bool:
	if _loaded:
		return true
	_load_attempted = true
	var f := FileAccess.open(bin_path, FileAccess.READ)
	if f == null:
		push_warning("NnAi: Could not open weights at %s; falling back to EV engine." % bin_path)
		return false
	var buf := f.get_buffer(f.get_length())
	f.close()
	if buf.size() < 24 or buf.slice(0, 4).get_string_from_ascii() != "MJNN":
		push_warning("NnAi: Invalid MJNN header in %s" % bin_path)
		return false
	var ver := buf.decode_u32(4)
	if ver != 1:
		push_warning("NnAi: Unsupported MJNN version %d" % ver)
		return false
	_disc_H = buf.decode_u32(8)
	_disc_B = buf.decode_u32(12)
	_claim_H = buf.decode_u32(16)
	_claim_B = buf.decode_u32(20)

	var off := [24]
	_disc = _load_backbone(buf, off, _disc_H, _disc_B)
	_disc["head_tile_w"] = _read_f16_array(buf, off, 2 * _disc_H)
	_disc["head_tile_b"] = _read_f16_array(buf, off, 2)
	_disc["head_rg_w"] = _read_f16_array(buf, off, 2 * _disc_H + 32)
	_disc["head_rg_b"] = _read_f16_array(buf, off, 1)

	_claim = _load_backbone(buf, off, _claim_H, _claim_B)
	_claim["ctx_w"] = _read_f16_array(buf, off, 64 * (3 * _claim_H + 32))
	_claim["ctx_b"] = _read_f16_array(buf, off, 64)
	_claim["opt_w"] = _read_f16_array(buf, off, 64 * 14)
	_claim["out_w"] = _read_f16_array(buf, off, 64)
	_claim["out_b"] = _read_f16_array(buf, off, 1)

	var max_H := maxi(_disc_H, _claim_H)
	_x_a.resize(34 * max_H)
	_x_b.resize(34 * max_H)
	_h_buf.resize(34 * max_H)
	_g_cat.resize(2 * max_H)
	_g_ctx.resize(max_H)
	_loaded = true
	return true

# =============================================================================
# FORWARD PASSES (4x-UNROLLED PURE GDSCRIPT)
# =============================================================================

static func _run_backbone(net: Dictionary, H: int, n_blocks: int, tf: PackedFloat32Array, gf: PackedFloat32Array) -> PackedFloat32Array:
	var tw: PackedFloat32Array = net["tw"]
	var gw: PackedFloat32Array = net["gw"]
	var gb: PackedFloat32Array = net["gb"]

	for o in range(H):
		var acc := gb[o]
		var wbase := o * 32
		var k := 0
		while k < 32:
			acc += gf[k] * gw[wbase + k] + gf[k + 1] * gw[wbase + k + 1] + gf[k + 2] * gw[wbase + k + 2] + gf[k + 3] * gw[wbase + k + 3]
			k += 4
		_g_ctx[o] = acc

	for t in range(34):
		var tbase := t * 48
		var xbase := t * H
		for o in range(H):
			var acc := _g_ctx[o]
			var wbase := o * 48
			var k := 0
			while k < 48:
				acc += tf[tbase + k] * tw[wbase + k] + tf[tbase + k + 1] * tw[wbase + k + 1] + tf[tbase + k + 2] * tw[wbase + k + 2] + tf[tbase + k + 3] * tw[wbase + k + 3]
				k += 4
			_x_a[xbase + o] = acc if acc > 0.0 else 0.0

	var blocks: Array = net["blocks"]
	var cur := _x_a
	var nxt := _x_b
	for bi in range(n_blocks):
		var blk: Dictionary = blocks[bi]
		var dw_w: PackedFloat32Array = blk["dw_w"]
		var hon_w: PackedFloat32Array = blk["hon_w"]
		var rank_w: PackedFloat32Array = blk["rank_w"]
		var bgw: PackedFloat32Array = blk["gw"]
		var bgb: PackedFloat32Array = blk["gb"]
		var pw_w: PackedFloat32Array = blk["pw_w"]
		var pw_b: PackedFloat32Array = blk["pw_b"]

		for c in range(H):
			var s_sum := 0.0
			var s_max := -1e30
			for t in range(34):
				var v := cur[t * H + c]
				s_sum += v
				if v > s_max:
					s_max = v
			_g_cat[c] = s_sum * (1.0 / 34.0)
			_g_cat[H + c] = s_max

		var two_H := 2 * H
		for o in range(H):
			var acc := bgb[o]
			var wbase := o * two_H
			var k := 0
			while k + 3 < two_H:
				acc += _g_cat[k] * bgw[wbase + k] + _g_cat[k + 1] * bgw[wbase + k + 1] + _g_cat[k + 2] * bgw[wbase + k + 2] + _g_cat[k + 3] * bgw[wbase + k + 3]
				k += 4
			while k < two_H:
				acc += _g_cat[k] * bgw[wbase + k]
				k += 1
			_g_ctx[o] = acc

		for s in range(3):
			var s_off := s * 9
			for r in range(9):
				var t := s_off + r
				var hbase := t * H
				var r0 := r * H
				var r1 := (9 + r) * H
				var r2 := (18 + r) * H
				var b_m2 := (t - 2) * H if r >= 2 else -1
				var b_m1 := (t - 1) * H if r >= 1 else -1
				var b_0 := t * H
				var b_p1 := (t + 1) * H if r <= 7 else -1
				var b_p2 := (t + 2) * H if r <= 6 else -1
				for c in range(H):
					var k5 := c * 5
					var acc := cur[b_0 + c] * dw_w[k5 + 2] + _g_ctx[c]
					if b_m2 >= 0: acc += cur[b_m2 + c] * dw_w[k5]
					if b_m1 >= 0: acc += cur[b_m1 + c] * dw_w[k5 + 1]
					if b_p1 >= 0: acc += cur[b_p1 + c] * dw_w[k5 + 3]
					if b_p2 >= 0: acc += cur[b_p2 + c] * dw_w[k5 + 4]
					acc += (cur[r0 + c] + cur[r1 + c] + cur[r2 + c]) * rank_w[c]
					_h_buf[hbase + c] = acc if acc > 0.0 else 0.0

		for t in range(27, 34):
			var hbase := t * H
			for c in range(H):
				var acc := cur[hbase + c] * hon_w[c] + _g_ctx[c]
				_h_buf[hbase + c] = acc if acc > 0.0 else 0.0

		for t in range(34):
			var base := t * H
			for o in range(H):
				var acc := pw_b[o] + cur[base + o]
				var wbase := o * H
				var k := 0
				while k + 3 < H:
					acc += _h_buf[base + k] * pw_w[wbase + k] + _h_buf[base + k + 1] * pw_w[wbase + k + 1] + _h_buf[base + k + 2] * pw_w[wbase + k + 2] + _h_buf[base + k + 3] * pw_w[wbase + k + 3]
					k += 4
				while k < H:
					acc += _h_buf[base + k] * pw_w[wbase + k]
					k += 1
				nxt[base + o] = acc if acc > 0.0 else 0.0

		var tmp := cur
		cur = nxt
		nxt = tmp

	return cur

static func forward_discard(tf: PackedFloat32Array, gf: PackedFloat32Array) -> PackedFloat32Array:
	var x := _run_backbone(_disc, _disc_H, _disc_B, tf, gf)
	var H := _disc_H
	var htw: PackedFloat32Array = _disc["head_tile_w"]
	var htb: PackedFloat32Array = _disc["head_tile_b"]
	var hrgw: PackedFloat32Array = _disc["head_rg_w"]
	var hrgb: PackedFloat32Array = _disc["head_rg_b"]

	var r_bias := hrgb[0]
	for c in range(H):
		var s_sum := 0.0
		var s_max := -1e30
		for t in range(34):
			var v := x[t * H + c]
			s_sum += v
			if v > s_max:
				s_max = v
		r_bias += (s_sum * (1.0 / 34.0)) * hrgw[c] + s_max * hrgw[H + c]
	for k in range(32):
		r_bias += gf[k] * hrgw[2 * H + k]

	var logits := PackedFloat32Array()
	logits.resize(68)
	var b0 := htb[0]
	var b1 := htb[1]
	for t in range(34):
		var xbase := t * H
		var d_acc := b0
		var r_acc := b1
		var k := 0
		while k + 3 < H:
			var x0 := x[xbase + k]
			var x1 := x[xbase + k + 1]
			var x2 := x[xbase + k + 2]
			var x3 := x[xbase + k + 3]
			d_acc += x0 * htw[k] + x1 * htw[k + 1] + x2 * htw[k + 2] + x3 * htw[k + 3]
			r_acc += x0 * htw[H + k] + x1 * htw[H + k + 1] + x2 * htw[H + k + 2] + x3 * htw[H + k + 3]
			k += 4
		while k < H:
			var xv := x[xbase + k]
			d_acc += xv * htw[k]
			r_acc += xv * htw[H + k]
			k += 1
		logits[t] = d_acc
		logits[34 + t] = d_acc + r_acc + r_bias
	return logits

static func forward_claim(tf: PackedFloat32Array, gf: PackedFloat32Array, opts: PackedFloat32Array) -> PackedFloat32Array:
	var x := _run_backbone(_claim, _claim_H, _claim_B, tf, gf)
	var H := _claim_H
	var ctx_w: PackedFloat32Array = _claim["ctx_w"]
	var ctx_b: PackedFloat32Array = _claim["ctx_b"]
	var opt_w: PackedFloat32Array = _claim["opt_w"]
	var out_w: PackedFloat32Array = _claim["out_w"]
	var out_b: PackedFloat32Array = _claim["out_b"]

	var claim_t := -1
	for t in range(34):
		if tf[t * 48 + 6] > 0.5:
			claim_t = t
			break

	var g_in_len := 3 * H + 32
	var g_in := PackedFloat32Array()
	g_in.resize(g_in_len)
	for c in range(H):
		var s_sum := 0.0
		var s_max := -1e30
		for t in range(34):
			var v := x[t * H + c]
			s_sum += v
			if v > s_max:
				s_max = v
		g_in[c] = s_sum * (1.0 / 34.0)
		g_in[H + c] = s_max
		g_in[2 * H + c] = x[claim_t * H + c] if claim_t >= 0 else 0.0
	for k in range(32):
		g_in[3 * H + k] = gf[k]

	var ctx := PackedFloat32Array()
	ctx.resize(64)
	for o in range(64):
		var acc := ctx_b[o]
		var wbase := o * g_in_len
		var k := 0
		while k + 3 < g_in_len:
			acc += g_in[k] * ctx_w[wbase + k] + g_in[k + 1] * ctx_w[wbase + k + 1] + g_in[k + 2] * ctx_w[wbase + k + 2] + g_in[k + 3] * ctx_w[wbase + k + 3]
			k += 4
		while k < g_in_len:
			acc += g_in[k] * ctx_w[wbase + k]
			k += 1
		ctx[o] = acc

	var logits := PackedFloat32Array()
	logits.resize(6)
	var ob0 := out_b[0]
	for a in range(6):
		var obase := a * 8
		var logit := ob0
		for o in range(64):
			var wbase := o * 14
			var h := ctx[o] + opt_w[wbase + 8 + a]
			for k in range(8):
				h += opts[obase + k] * opt_w[wbase + k]
			if h > 0.0:
				logit += h * out_w[o]
		logits[a] = logit
	return logits

# =============================================================================
# FEATURE EXTRACTION (MATCHING MJAI TRAINING PIPELINE)
# =============================================================================

static func _is_suji(t: int, rset: Dictionary) -> bool:
	if t >= 27:
		return false
	var r := t % 9
	if r <= 2:
		return rset.has(t + 3)
	elif r >= 6:
		return rset.has(t - 3)
	else:
		return rset.has(t - 3) and rset.has(t + 3)

static func _dominant_flush_suit(seat_melds: Array) -> int:
	var open_cnt := 0
	var suit_cnt := [0, 0, 0]
	var total_suited := 0
	for m in seat_melds:
		if m["type"] == "ankan":
			continue
		open_cnt += 1
		for tid in m["tiles"]:
			var t := int(tid) >> 2
			if t < 27:
				suit_cnt[t / 9] += 1
				total_suited += 1
	if open_cnt < 2 or total_suited == 0:
		return -1
	for s in range(3):
		if float(suit_cnt[s]) / float(total_suited) >= 0.75:
			return s
	return -1

static func _collect_post_riichi_genbutsu(engine: MatchEngine) -> Array:
	var out: Array = [{}, {}, {}, {}]
	var r_seen := [false, false, false, false]
	var start_idx := 0
	for i in range(engine.replay_log.size() - 1, -1, -1):
		if engine.replay_log[i].get("event", "") == "round_start":
			start_idx = i + 1
			break
	for i in range(start_idx, engine.replay_log.size()):
		var ev: Dictionary = engine.replay_log[i]
		if ev.get("event", "") == "discard":
			var ds: int = int(ev["seat"])
			var dt: int = int(ev["tile"]) >> 2
			if bool(ev.get("riichi", false)):
				r_seen[ds] = true
				for d in engine.discards[ds]:
					out[ds][int(d["tile_id"]) >> 2] = true
			for s in range(4):
				if r_seen[s]:
					out[s][dt] = true
	return out

static func _extract_features(
	engine: MatchEngine, seat: int,
	is_claim_mode: bool, claim_tile: int,
	can_riichi_arr: Array[int], sh_arr: Array[int], uk_arr: Array[int], furi_arr: Array[int],
	min_sh: int, best_uk: int
) -> Array:
	var tf := PackedFloat32Array()
	tf.resize(34 * 48)
	tf.fill(0.0)
	var gf := PackedFloat32Array()
	gf.resize(32)
	gf.fill(0.0)

	var hand: Array[int] = engine.hands[seat]
	var h_cnt := MahjongTile.counts34_from_ids(hand)
	var aka_cnt: Array[int] = []
	aka_cnt.resize(34)
	aka_cnt.fill(0)
	if engine.rules.aka_dora_enabled:
		for tid in hand:
			if MahjongTile.is_red_five(tid):
				aka_cnt[tid >> 2] += 1

	var melds_all: Array = []
	var open_meld_cnts := [0, 0, 0, 0]
	for s in range(4):
		var mc: Array[int] = []
		mc.resize(34)
		mc.fill(0)
		for m in engine.melds[s]:
			if m["type"] != "ankan":
				open_meld_cnts[s] += 1
			for tid in m["tiles"]:
				mc[int(tid) >> 2] += 1
		melds_all.append(mc)

	var vis := engine.get_visible_counts34(seat)
	for t in range(34):
		if vis[t] > 4:
			vis[t] = 4

	var dora_mult: Array[int] = []
	dora_mult.resize(34)
	dora_mult.fill(0)
	for di in engine.get_dora_indicators():
		dora_mult[MahjongTile.next_dora_type(di >> 2, false)] += 1

	var river_sets: Array = []
	var river_recent: Array = []
	var tedashi_sets: Array = []
	var riichi_sengen := [-1, -1, -1, -1]
	for s in range(4):
		var rs := {}
		var rrec := {}
		var ts := {}
		var disc_arr: Array = engine.discards[s]
		var n := disc_arr.size()
		for i in range(n):
			var d: Dictionary = disc_arr[i]
			var dt := int(d["tile_id"]) >> 2
			rs[dt] = true
			if i >= n - 4:
				rrec[dt] = true
			if not bool(d.get("is_tsumogiri", false)):
				ts[dt] = true
			if bool(d.get("is_riichi_tile", false)):
				riichi_sengen[s] = dt
		river_sets.append(rs)
		river_recent.append(rrec)
		tedashi_sets.append(ts)

	var post_r_gen := _collect_post_riichi_genbutsu(engine)
	var opp_flush := [-1, -1, -1]
	for ri in range(3):
		var opp := (seat + 1 + ri) % 4
		opp_flush[ri] = _dominant_flush_suit(engine.melds[opp])

	var drawn_t := (engine.drawn_tile_id >> 2) if (not is_claim_mode and engine.drawn_tile_id >= 0) else -1
	var seat_wind := engine.seat_wind_of(seat)
	var own_meld_c: Array = melds_all[seat]
	var own_rset: Dictionary = river_sets[seat]
	var own_rec: Dictionary = river_recent[seat]

	for t in range(34):
		var tb := t * 48
		var hc := h_cnt[t]
		if hc >= 1: tf[tb + 0] = 1.0
		if hc >= 2: tf[tb + 1] = 1.0
		if hc >= 3: tf[tb + 2] = 1.0
		if hc >= 4: tf[tb + 3] = 1.0
		if aka_cnt[t] > 0: tf[tb + 4] = 1.0
		tf[tb + 5] = float(own_meld_c[t]) * 0.25

		if is_claim_mode:
			if t == claim_tile:
				tf[tb + 6] = 1.0
		else:
			if t == drawn_t:
				tf[tb + 6] = 1.0
			if can_riichi_arr[t] > 0:
				tf[tb + 7] = 1.0
			if hc > 0:
				if sh_arr[t] == min_sh:
					tf[tb + 8] = 1.0
					if best_uk > 0 and uk_arr[t] == best_uk:
						tf[tb + 11] = 1.0
				elif sh_arr[t] == min_sh + 1:
					tf[tb + 9] = 1.0
				if sh_arr[t] <= min_sh + 1:
					tf[tb + 10] = minf(1.5, float(uk_arr[t]) / 32.0)
				if sh_arr[t] == 0 and furi_arr[t] > 0:
					tf[tb + 12] = 1.0

		tf[tb + 13] = float(dora_mult[t]) * 0.25
		if t == 27 + engine.round_wind: tf[tb + 14] = 1.0
		if t == 27 + seat_wind: tf[tb + 15] = 1.0
		if t >= 31: tf[tb + 16] = 1.0
		if t < 27:
			var r := t % 9
			if r == 0 or r == 8: tf[tb + 17] = 1.0
			elif r >= 3 and r <= 5: tf[tb + 18] = 1.0
		else:
			tf[tb + 19] = 1.0

		var vc := vis[t]
		if vc >= 1: tf[tb + 20] = 1.0
		if vc >= 2: tf[tb + 21] = 1.0
		if vc >= 3: tf[tb + 22] = 1.0
		if vc >= 4: tf[tb + 23] = 1.0
		if own_rset.has(t): tf[tb + 24] = 1.0
		if own_rec.has(t): tf[tb + 25] = 1.0

		var any_riichi_suji := false
		for ri in range(3):
			var opp := (seat + 1 + ri) % 4
			var base := tb + 27 + ri * 7
			var rset: Dictionary = river_sets[opp]
			if rset.has(t):
				tf[base + 0] = 1.0
			if engine.is_riichi[opp] and post_r_gen[opp].has(t):
				tf[base + 1] = 1.0
			if river_recent[opp].has(t):
				tf[base + 2] = 1.0
			if tedashi_sets[opp].has(t):
				tf[base + 3] = 1.0
			tf[base + 4] = float(melds_all[opp][t]) * 0.25
			if _is_suji(t, rset):
				tf[base + 5] = 1.0
				if engine.is_riichi[opp]:
					any_riichi_suji = true
			var threat_hit := false
			if engine.is_riichi[opp]:
				var sg: int = riichi_sengen[opp]
				if sg >= 0 and sg < 27 and t < 27 and (sg / 9) == (t / 9) and absi(t - sg) <= 2:
					threat_hit = true
			if opp_flush[ri] >= 0 and t < 27 and (t / 9) == opp_flush[ri]:
				threat_hit = true
			if threat_hit:
				tf[base + 6] = 1.0
		if any_riichi_suji:
			tf[tb + 26] = 1.0

	var own_dora := 0
	for t in range(34):
		own_dora += (h_cnt[t] + int(own_meld_c[t])) * dora_mult[t] + aka_cnt[t]
	if engine.rules.aka_dora_enabled:
		for m in engine.melds[seat]:
			for tid in m["tiles"]:
				if MahjongTile.is_red_five(int(tid)):
					own_dora += 1

	var my_score := engine.scores[seat]
	var rank := 1
	for s in range(4):
		if s != seat and engine.scores[s] > my_score:
			rank += 1

	var any_can_r := false
	if not is_claim_mode:
		for t in range(34):
			if can_riichi_arr[t] > 0:
				any_can_r = true
				break

	var max_wind := engine.rules.max_round_wind()
	var max_ri := engine.rules.max_rounds_in_wind() - 1
	gf[0] = float(engine.round_wind)
	gf[1] = float(engine.round_index) / 3.0
	gf[2] = minf(2.0, float(engine.honba) / 5.0)
	gf[3] = minf(2.0, float(engine.riichi_sticks) / 4.0)
	gf[4] = maxf(0.0, float(engine.get_wall_remaining())) / 70.0
	gf[5] = minf(1.5, float(engine.discards[seat].size()) / 18.0)
	gf[6] = 1.0 if seat == engine.dealer_seat else 0.0
	gf[7] = 1.0 if open_meld_cnts[seat] == 0 else 0.0
	gf[8] = float(open_meld_cnts[seat]) * 0.25
	gf[9] = minf(2.0, float(own_dora) / 6.0)
	gf[10] = float(min_sh) / 6.0
	gf[11] = 1.0 if min_sh == 0 else 0.0
	gf[12] = 1.0 if min_sh == 1 else 0.0
	gf[13] = 1.0 if any_can_r else 0.0
	for rel in range(4):
		var sc := float(engine.scores[(seat + rel) % 4] - 25000) / 25000.0
		gf[14 + rel] = clampf(sc, -2.0, 2.0)
	gf[18] = float(rank - 1) / 3.0
	gf[19] = 1.0 if (engine.round_wind >= max_wind and engine.round_index >= max_ri) else 0.0
	for ri in range(3):
		var opp := (seat + 1 + ri) % 4
		var b := 20 + ri * 4
		if engine.is_riichi[opp]:
			gf[b + 0] = 1.0
			var rt := maxi(0, engine.discards[opp].size() - maxi(0, engine.riichi_discard_index[opp]))
			gf[b + 1] = minf(1.5, float(rt) / 12.0)
		gf[b + 2] = float(open_meld_cnts[opp]) * 0.25
		gf[b + 3] = 1.0 if opp == engine.dealer_seat else 0.0

	return [tf, gf]

# =============================================================================
# PUBLIC DECISION API (CALLED BY AiPlayer FOR "master" DIFFICULTY)
# =============================================================================

static func choose_self_action(engine: MatchEngine, seat: int, acts: Dictionary, profile: Dictionary = {}) -> Dictionary:
	# 3P Sanma or missing weights -> seamlessly use Stage-1 Deep EV engine
	if engine.rules.is_sanma() or not is_ready():
		return AiPlayer._choose_self_action_hard(engine, seat, acts, profile)

	var hand: Array[int] = engine.hands[seat]
	var forbid: Array = acts["forbidden_discard_types"]
	var h_cnt := MahjongTile.counts34_from_ids(hand)
	var meld_cnt: int = (engine.melds[seat] as Array).size()
	var vis := engine.get_visible_counts34(seat)

	# Conservative Kan gate: take Ankan / Shouminkan only if no opponent is in Riichi,
	# enough wall remains, and Kan does not worsen shanten (and does not feed a 3-meld open threat).
	var any_opp_r := false
	for s in range(4):
		if s != seat and engine.is_riichi[s]:
			any_opp_r = true
			break
	if not any_opp_r and engine.get_wall_remaining() >= 12:
		if not acts["ankan_types"].is_empty():
			var base_sh := ShantenCalc.calc_shanten(h_cnt, meld_cnt)
			if base_sh <= 1:
				for kt in acts["ankan_types"]:
					var t := int(kt)
					if h_cnt[t] == 4:
						h_cnt[t] = 0
						var after_sh := ShantenCalc.calc_shanten(h_cnt, meld_cnt + 1)
						h_cnt[t] = 4
						if after_sh <= base_sh:
							return {"action": "ankan", "tile_type": t}
		if not acts["shouminkan_tiles"].is_empty():
			var base_sh := ShantenCalc.calc_shanten(h_cnt, meld_cnt)
			if base_sh <= 1:
				for ktid in acts["shouminkan_tiles"]:
					var t := int(ktid) >> 2
					h_cnt[t] -= 1
					var after_sh := ShantenCalc.calc_shanten(h_cnt, meld_cnt)
					h_cnt[t] += 1
					if after_sh <= base_sh:
						return {"action": "shouminkan", "tile_id": int(ktid)}

	var own_rset := {}
	for d in engine.discards[seat]:
		own_rset[int(d["tile_id"]) >> 2] = true

	var sh_arr: Array[int] = []
	var uk_arr: Array[int] = []
	var furi_arr: Array[int] = []
	var can_r_arr: Array[int] = []
	sh_arr.resize(34); sh_arr.fill(99)
	uk_arr.resize(34); uk_arr.fill(0)
	furi_arr.resize(34); furi_arr.fill(0)
	can_r_arr.resize(34); can_r_arr.fill(0)

	var min_sh := 99
	for t in range(34):
		if h_cnt[t] <= 0:
			continue
		h_cnt[t] -= 1
		var sh := ShantenCalc.calc_shanten(h_cnt, meld_cnt)
		h_cnt[t] += 1
		sh_arr[t] = sh
		if sh < min_sh:
			min_sh = sh

	var best_uk := 0
	for t in range(34):
		if h_cnt[t] <= 0:
			continue
		if sh_arr[t] <= min_sh + 1:
			h_cnt[t] -= 1
			var uk := ShantenCalc.calc_ukeire(h_cnt, meld_cnt, vis)
			h_cnt[t] += 1
			uk_arr[t] = int(uk["count"])
			if sh_arr[t] == min_sh and uk_arr[t] > best_uk:
				best_uk = uk_arr[t]
			if sh_arr[t] == 0:
				for wt in uk["tiles"]:
					if own_rset.has(int(wt)):
						furi_arr[t] = 1
						break

	var riichi_tid_by_type := {}
	if acts["can_riichi"]:
		for tid in acts["riichi_discards"]:
			var t := int(tid) >> 2
			can_r_arr[t] = 1
			if not riichi_tid_by_type.has(t):
				riichi_tid_by_type[t] = int(tid)
			else:
				var prev := int(riichi_tid_by_type[t])
				var prev_red := engine.rules.aka_dora_enabled and MahjongTile.is_red_five(prev)
				var cur_red := engine.rules.aka_dora_enabled and MahjongTile.is_red_five(int(tid))
				if (prev_red and not cur_red) or (not cur_red and int(tid) == engine.drawn_tile_id):
					riichi_tid_by_type[t] = int(tid)

	var feats := _extract_features(engine, seat, false, -1, can_r_arr, sh_arr, uk_arr, furi_arr, min_sh, best_uk)
	var logits := forward_discard(feats[0], feats[1])

	var best_idx := -1
	var best_val := -1e30
	for t in range(34):
		if h_cnt[t] <= 0 or (t in forbid):
			continue
		if logits[t] > best_val:
			best_val = logits[t]
			best_idx = t
		if can_r_arr[t] > 0 and logits[34 + t] > best_val:
			best_val = logits[34 + t]
			best_idx = 34 + t

	if best_idx < 0:
		return {"action": "discard", "tile_id": hand[0], "riichi": false}

	var do_riichi := best_idx >= 34
	var chosen_t := best_idx - 34 if do_riichi else best_idx
	var chosen_tid := -1
	if do_riichi and riichi_tid_by_type.has(chosen_t):
		chosen_tid = int(riichi_tid_by_type[chosen_t])
	else:
		for tid in hand:
			if (tid >> 2) == chosen_t:
				if chosen_tid == -1:
					chosen_tid = tid
				else:
					var prev_red := engine.rules.aka_dora_enabled and MahjongTile.is_red_five(chosen_tid)
					var cur_red := engine.rules.aka_dora_enabled and MahjongTile.is_red_five(tid)
					if prev_red and not cur_red:
						chosen_tid = tid
					elif (not cur_red) and tid == engine.drawn_tile_id:
						chosen_tid = tid
	return {"action": "discard", "tile_id": chosen_tid, "riichi": do_riichi}

static func choose_claim_action(engine: MatchEngine, seat: int, opts: Dictionary, profile: Dictionary = {}) -> Dictionary:
	if engine.rules.is_sanma() or not is_ready():
		return AiPlayer._choose_claim_action_hard(engine, seat, opts, profile)

	var claim_tid := engine.last_discard_tile_id
	var claim_t := claim_tid >> 2
	var src_seat := engine.last_discard_seat
	var hand: Array[int] = engine.hands[seat]
	var h_cnt := MahjongTile.counts34_from_ids(hand)
	var meld_cnt: int = (engine.melds[seat] as Array).size()
	var vis := engine.get_visible_counts34(seat)

	var legal := [true, false, false, false, false, false]
	var chi_by_kind := {}
	for combo in opts["chi_combos"]:
		var t0 := int(combo[0]) >> 2
		var t1 := int(combo[1]) >> 2
		var lo := mini(t0, t1)
		var hi := maxi(t0, t1)
		var kind := -1
		if lo == claim_t + 1 and hi == claim_t + 2: kind = 1
		elif lo == claim_t - 1 and hi == claim_t + 1: kind = 2
		elif lo == claim_t - 2 and hi == claim_t - 1: kind = 3
		if kind > 0:
			legal[kind] = true
			if not chi_by_kind.has(kind):
				chi_by_kind[kind] = combo
			elif engine.rules.aka_dora_enabled and (MahjongTile.is_red_five(int(combo[0])) or MahjongTile.is_red_five(int(combo[1]))):
				chi_by_kind[kind] = combo

	if opts["can_pon"]:
		legal[4] = true
	if opts["can_daiminkan"]:
		legal[5] = true

	var any_call := false
	for i in range(1, 6):
		if legal[i]:
			any_call = true
			break
	if not any_call:
		return {"type": "skip"}

	var sh_before := ShantenCalc.calc_shanten(h_cnt, meld_cnt)
	var uk_before := int(ShantenCalc.calc_ukeire(h_cnt, meld_cnt, vis)["count"])

	var dora_mult_t := 0
	for di in engine.get_dora_indicators():
		if MahjongTile.next_dora_type(di >> 2, false) == claim_t:
			dora_mult_t += 1
	var uses_dora := 1.0 if (dora_mult_t > 0 or (engine.rules.aka_dora_enabled and MahjongTile.is_red_five(claim_tid))) else 0.0
	var sw := engine.seat_wind_of(seat)
	var is_yakuhai_t := (claim_t >= 31) or (claim_t == 27 + engine.round_wind) or (claim_t == 27 + sw)
	var from_rel := float((src_seat - seat + 4) % 4) / 3.0

	var op_arr := PackedFloat32Array()
	op_arr.resize(6 * 8)
	op_arr.fill(0.0)
	op_arr[0] = 1.0
	op_arr[1] = float(sh_before) / 6.0
	op_arr[2] = float(sh_before) / 6.0
	op_arr[3] = 0.0
	op_arr[4] = minf(1.5, float(uk_before) / 32.0)
	op_arr[7] = from_rel

	for k in range(1, 6):
		if not legal[k]:
			continue
		var rem: Array[int] = []
		if k == 1: rem = [claim_t + 1, claim_t + 2]
		elif k == 2: rem = [claim_t - 1, claim_t + 1]
		elif k == 3: rem = [claim_t - 2, claim_t - 1]
		elif k == 4: rem = [claim_t, claim_t]
		else: rem = [claim_t, claim_t, claim_t]

		for rt in rem:
			h_cnt[rt] -= 1
		var sh_a := 99
		var uk_a := 0
		if k == 5:
			sh_a = ShantenCalc.calc_shanten(h_cnt, meld_cnt + 1)
			uk_a = int(ShantenCalc.calc_ukeire(h_cnt, meld_cnt + 1, vis)["count"])
		else:
			for dt in range(34):
				if h_cnt[dt] <= 0:
					continue
				h_cnt[dt] -= 1
				var sh := ShantenCalc.calc_shanten(h_cnt, meld_cnt + 1)
				if sh < sh_a:
					sh_a = sh
					uk_a = int(ShantenCalc.calc_ukeire(h_cnt, meld_cnt + 1, vis)["count"])
				elif sh == sh_a:
					var u := int(ShantenCalc.calc_ukeire(h_cnt, meld_cnt + 1, vis)["count"])
					if u > uk_a:
						uk_a = u
				h_cnt[dt] += 1
		for rt in rem:
			h_cnt[rt] += 1

		var ob := k * 8
		op_arr[ob + 0] = 1.0
		op_arr[ob + 1] = float(sh_before) / 6.0
		op_arr[ob + 2] = float(sh_a) / 6.0
		op_arr[ob + 3] = clampf(float(sh_before - sh_a) * 0.5, -1.0, 1.0)
		op_arr[ob + 4] = minf(1.5, float(uk_a) / 32.0)
		op_arr[ob + 5] = 1.0 if (k >= 4 and is_yakuhai_t) else 0.0
		op_arr[ob + 6] = uses_dora
		op_arr[ob + 7] = from_rel

	var zeros34: Array[int] = []
	zeros34.resize(34)
	zeros34.fill(0)
	var feats := _extract_features(engine, seat, true, claim_t, zeros34, zeros34, zeros34, zeros34, sh_before, 0)
	var logits := forward_claim(feats[0], feats[1], op_arr)

	var best_a := 0
	var best_v := logits[0]
	for a in range(1, 6):
		if legal[a] and logits[a] > best_v:
			best_v = logits[a]
			best_a = a

	match best_a:
		0: return {"type": "skip"}
		1, 2, 3: return {"type": "chi", "tiles": chi_by_kind[best_a]}
		4:
			var p_combos: Array = opts.get("pon_combos", [opts["pon_tiles"]])
			var best_pon: Array = p_combos[0]
			if engine.rules.aka_dora_enabled:
				for pc in p_combos:
					if MahjongTile.is_red_five(int(pc[0])) or MahjongTile.is_red_five(int(pc[1])):
						best_pon = pc
						break
			return {"type": "pon", "tiles": best_pon}
		5: return {"type": "daiminkan"}
	return {"type": "skip"}
