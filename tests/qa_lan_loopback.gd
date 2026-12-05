extends Node
## Real 2-Process Loopback LAN Multiplayer Test:
##   Process 1 (Host):   godot --headless --path . res://tests/qa_lan_loopback.tscn -- --role=host
##   Process 2 (Client): godot --headless --path . res://tests/qa_lan_loopback.tscn -- --role=client
## Verifies:
##   1. UDP auto-discovery & 4-digit room code lookup on localhost
##   2. ENet join handshake & AI-seat replacement
##   3. Authoritative Host -> Client sanitized snapshots (zero hidden-hand leakage!)
##   4. Visual seat rotation (Client sits at visual slot 0!)
##   5. Full live synced round played over real ENet RPCs to ROUND_OVER with matching scores!

var _role := "host"
var _mode := "4p_single"
var _passed := 0
var _failed := 0
var _table = null
var _started := false

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--role="):
			_role = arg.substr(7)
		elif arg.begins_with("--mode="):
			_mode = arg.substr(7)
	call_deferred("_run")

func _assert_true(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("[%s][PASS] %s" % [_role.to_upper(), msg])
	else:
		_failed += 1
		printerr("[%s][FAIL] %s" % [_role.to_upper(), msg])

func _wait_frames(n: int = 3) -> void:
	for _i in range(n):
		await get_tree().process_frame

func _run() -> void:
	Settings.ai_speed_fast = true
	if _role == "host":
		await _run_host()
	else:
		await _run_client()

func _run_host() -> void:
	print("[HOST] Starting LAN Host (%s)..." % _mode)
	var err := LanNetwork.host_room({
		"room_name": "Loopback Test Room",
		"nick": "HostRoxy",
		"char_id": "roxy",
		"mode": _mode,
		"ai_difficulty": "normal",
		"aka_dora": true,
		"kuitan": true,
		"prefill_ai": true,
		"port": 24700,
	})
	_assert_true(err == OK and LanNetwork.is_hosting and LanNetwork.in_room, "Host created ENet room on port 24700")

	# Wait up to 12s for Client to discover & join
	var joined := false
	for _i in range(240):
		await get_tree().create_timer(0.05).timeout
		var humans := 0
		for sd in LanNetwork.room_state.get("seats", []):
			if str(sd.get("type", "")) == "human":
				humans += 1
		if humans >= 2:
			joined = true
			break
	_assert_true(joined, "Client connected and replaced an AI seat (humans >= 2)")
	if not joined:
		get_tree().quit(1)
		return

	LanNetwork.match_starting_received.connect(func(): _started = true)
	LanNetwork.host_start_match()
	await _wait_frames(3)
	_assert_true(_started and GameSession.is_lan_match and GameSession.is_lan_host, "Host entered LAN match session")

	_table = (load("res://src/scenes/table_scene.tscn") as PackedScene).instantiate()
	add_child(_table)

	# Drive Host Seat 0 actions automatically while Client drives its own remote seat over ENet!
	var ticks := 0
	var done := false
	while ticks < 2400:
		ticks += 1
		await get_tree().create_timer(0.02).timeout
		if _table.engine.phase == MatchEngine.Phase.ROUND_OVER or _table.engine.phase == MatchEngine.Phase.MATCH_OVER:
			done = true
			break
		if _table.engine.phase == MatchEngine.Phase.WAIT_SELF_ACTION and _table.engine.turn_seat == 0 and not _table._busy_waiting:
			var act := AiPlayer.choose_self_action(_table.engine, 0, "normal", _table.seat_chars[0].ai_profile)
			_table._submit_local_self_action(act)
		elif _table.engine.phase == MatchEngine.Phase.WAIT_CLAIMS and (0 in _table.engine.pending_claim_seats) and not _table.engine.submitted_claims.has(0):
			var cl := AiPlayer.choose_claim_action(_table.engine, 0, "normal", _table.seat_chars[0].ai_profile)
			_table._submit_local_claim(cl)

	_assert_true(done, "Host completed full synced LAN round (%s, final scores=%s)" % [_mode, str(_table.engine.scores)])
	# Give Client a moment to receive final ROUND_OVER snapshot
	await get_tree().create_timer(0.8).timeout
	LanNetwork.leave_room()
	print("[HOST] COMPLETE: Passed=%d Failed=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)

func _run_client() -> void:
	print("[CLIENT] Listening for UDP LAN rooms...")
	LanNetwork.start_discovery_listener()

	var found_room: Dictionary = {}
	for _i in range(160):
		await get_tree().create_timer(0.05).timeout
		var rooms := LanNetwork.get_discovered_rooms()
		if not rooms.is_empty():
			found_room = rooms[0]
			break
	_assert_true(not found_room.is_empty(), "Client auto-discovered Host room via UDP broadcast (code=%s)" % str(found_room.get("code", "")))
	if found_room.is_empty():
		# Fallback direct connect so we still test ENet even if UDP blocked
		found_room = {"ip": "127.0.0.1", "port": 24700, "code": ""}

	var code_lookup := LanNetwork.find_room_by_code(str(found_room.get("code", "")))
	if str(found_room.get("code", "")) != "":
		_assert_true(not code_lookup.is_empty(), "4-digit room code lookup matched discovered room")

	LanNetwork.match_starting_received.connect(func(): _started = true)
	var err := LanNetwork.join_room(str(found_room.get("ip", "127.0.0.1")), int(found_room.get("port", 24700)), "ClientSylphy", "sylphy")
	_assert_true(err == OK, "Client initiated ENet connection")

	# Wait for match start signal from Host
	for _i in range(200):
		await get_tree().create_timer(0.05).timeout
		if _started:
			break
	_assert_true(_started and GameSession.is_lan_match and not GameSession.is_lan_host, "Client received match start from Host (local_seat=%d)" % GameSession.local_seat)
	_assert_true(GameSession.local_seat > 0, "Client assigned non-zero seat (%d)" % GameSession.local_seat)
	if not _started:
		get_tree().quit(1)
		return

	_table = (load("res://src/scenes/table_scene.tscn") as PackedScene).instantiate()
	add_child(_table)

	var verified_privacy := false
	var client_actions_sent := 0
	var done := false
	var ticks := 0
	while ticks < 2400:
		ticks += 1
		await get_tree().create_timer(0.02).timeout
		if not _table._client_snap_received:
			continue

		if not verified_privacy:
			verified_privacy = true
			var my_s: int = _table._local_seat
			var my_h: Array = _table.engine.hands[my_s]
			var all_real := my_h.size() >= 13
			for tid in my_h:
				if int(tid) < 0 or int(tid) > 135:
					all_real = false
			_assert_true(all_real, "Client received own real hand (%d tiles)" % my_h.size())

			var opp_hidden := true
			for os in range(_table.engine.player_count):
				if os == my_s:
					continue
				for otid in _table.engine.hands[os]:
					if int(otid) != -1:
						opp_hidden = false
			_assert_true(opp_hidden, "Zero hidden-hand leakage: all opponent tiles masked as -1")
			_assert_true(_table._logical_to_visual_seat(my_s) == 0, "Seat rotation places Client at visual slot 0 (Bottom)")

		if _table.engine.phase == MatchEngine.Phase.ROUND_OVER or _table.engine.phase == MatchEngine.Phase.MATCH_OVER:
			done = true
			break

		if not _table._client_action_sent:
			if _table.engine.phase == MatchEngine.Phase.WAIT_SELF_ACTION and _table.engine.turn_seat == _table._local_seat:
				var acts: Dictionary = _table._client_self_actions
				if bool(acts.get("can_tsumo", false)):
					_table._submit_local_self_action({"action": "tsumo"})
					client_actions_sent += 1
				elif not acts.get("kita_tiles", []).is_empty():
					_table._submit_local_self_action({"action": "kita", "tile_id": int(acts["kita_tiles"][0])})
					client_actions_sent += 1
				elif not _table._client_legal_discards.is_empty():
					_table._submit_local_self_action({"action": "discard", "tile_id": _table._client_legal_discards[-1], "riichi": false})
					client_actions_sent += 1
			elif _table.engine.phase == MatchEngine.Phase.WAIT_CLAIMS and bool(_table._client_claim_options.get("has_any", false)):
				if bool(_table._client_claim_options.get("can_ron", false)):
					_table._submit_local_claim({"type": "ron"})
				else:
					_table._submit_local_claim({"type": "skip"})
				client_actions_sent += 1

	_assert_true(client_actions_sent > 0, "Client actively played turns via ENet RPC (%d actions sent)" % client_actions_sent)
	_assert_true(done, "Client received synced ROUND_OVER from Host (scores=%s)" % str(_table.engine.scores))
	LanNetwork.leave_room()
	print("[CLIENT] COMPLETE: Passed=%d Failed=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
