extends Node
## Pure Godot native LAN Multiplayer Manager (zero external servers!):
##   - PacketPeerUDP broadcast/listener on port 24701 for automatic LAN room discovery + 4-digit room codes
##   - ENetMultiplayerPeer on port 24700 for authoritative Host <-> Client lobby & match synchronization
##   - Seamless AI takeover if any connected human client disconnects mid-match

const DEFAULT_GAME_PORT := 24700
const DISCOVERY_PORT := 24701
const DISCOVERY_MAGIC := "NEON_MAHJONG_LAN_V1"

signal discovered_rooms_changed(rooms: Array)
signal room_state_changed(room_state: Dictionary)
signal status_message(msg: String, is_error: bool)
signal joined_room_success
signal left_room
signal match_starting_received

# Active match RPC signals consumed by TableScene
signal net_snapshot_received(snap: Dictionary)
signal net_fx_event_received(ev: Dictionary)
signal net_client_action_received(seat: int, action: Dictionary)
signal net_client_next_round_received(seat: int)
signal net_peer_disconnected_takeover(seat: int, player_name: String)

var is_hosting: bool = false
var is_client: bool = false
var in_room: bool = false
var match_in_progress: bool = false
var active_game_port: int = DEFAULT_GAME_PORT
var room_state: Dictionary = {}

# UDP LAN discovery
var _udp_listen: PacketPeerUDP = null
var _udp_bcast: PacketPeerUDP = null
var _bcast_timer: float = 0.0
var _discovered_rooms: Dictionary = {} # "ip:port" -> Dictionary (with last_seen_ms)
var _pending_join_nick: String = ""
var _pending_join_char: String = "roxy"
var _peer_to_seat: Dictionary = {}     # peer_id -> seat index (Host authoritative)
var _my_seat: int = 0

func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)

func _process(delta: float) -> void:
	if _udp_listen != null:
		_poll_udp_discovery()
	if is_hosting and in_room and not match_in_progress:
		_bcast_timer -= delta
		if _bcast_timer <= 0.0:
			_bcast_timer = 0.85
			_send_discovery_beacon()

func get_local_lan_ips() -> Array[String]:
	var lan_192: Array[String] = []
	var lan_10: Array[String] = []
	var lan_172: Array[String] = []
	var others: Array[String] = []
	for addr in IP.get_local_addresses():
		if ":" in addr or addr == "127.0.0.1" or addr.begins_with("169.254."):
			continue
		if addr.begins_with("192.168."):
			lan_192.append(addr)
		elif addr.begins_with("10."):
			lan_10.append(addr)
		elif addr.begins_with("172."):
			lan_172.append(addr)
		else:
			others.append(addr)
	var out: Array[String] = []
	out.append_array(lan_192)
	out.append_array(lan_10)
	out.append_array(lan_172)
	out.append_array(others)
	if out.is_empty():
		out.append("127.0.0.1")
	return out

func get_primary_lan_address() -> String:
	return "%s:%d" % [get_local_lan_ips()[0], active_game_port]

# ==================== UDP AUTO-DISCOVERY ====================

func start_discovery_listener() -> void:
	stop_discovery_listener()
	_discovered_rooms.clear()
	_udp_listen = PacketPeerUDP.new()
	var err := _udp_listen.bind(DISCOVERY_PORT, "0.0.0.0")
	if err != OK:
		# Another local instance on the same PC may hold 24701 — direct IP connect still works!
		_udp_listen = null

func stop_discovery_listener() -> void:
	if _udp_listen != null:
		_udp_listen.close()
		_udp_listen = null

func get_discovered_rooms() -> Array:
	var out: Array = []
	for k in _discovered_rooms.keys():
		out.append(_discovered_rooms[k])
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("code", "")) < str(b.get("code", ""))
	)
	return out

func find_room_by_code(code: String) -> Dictionary:
	var target := code.strip_edges()
	for r in _discovered_rooms.values():
		if str(r.get("code", "")) == target:
			return r
	return {}

func _send_discovery_beacon() -> void:
	if _udp_bcast == null:
		_udp_bcast = PacketPeerUDP.new()
		_udp_bcast.set_broadcast_enabled(true)
	var seats: Array = room_state.get("seats", [])
	var humans := 0
	var ai_cnt := 0
	for s in seats:
		var st := str(s.get("type", "empty"))
		if st == "human": humans += 1
		elif st == "ai": ai_cnt += 1
	var payload := {
		"magic": DISCOVERY_MAGIC,
		"code": str(room_state.get("code", "0000")),
		"name": str(room_state.get("name", "LAN Room")),
		"mode": str(room_state.get("mode", "4p_east")),
		"port": active_game_port,
		"humans": humans,
		"ai": ai_cnt,
		"max_players": int(room_state.get("max_players", 4)),
		"diff": str(room_state.get("ai_difficulty", "normal")),
		"aka": bool(room_state.get("aka_dora", true)),
		"kuitan": bool(room_state.get("kuitan", true)),
	}
	var bytes := JSON.stringify(payload).to_utf8_buffer()
	_udp_bcast.set_dest_address("255.255.255.255", DISCOVERY_PORT)
	_udp_bcast.put_packet(bytes)
	# Also send loopback packet so two instances on the same machine discover each other cleanly
	_udp_bcast.set_dest_address("127.0.0.1", DISCOVERY_PORT)
	_udp_bcast.put_packet(bytes)

func _poll_udp_discovery() -> void:
	var changed := false
	var now := Time.get_ticks_msec()
	while _udp_listen != null and _udp_listen.get_available_packet_count() > 0:
		var pkt := _udp_listen.get_packet()
		var sender_ip := _udp_listen.get_packet_ip()
		var parsed = JSON.parse_string(pkt.get_string_from_utf8())
		if typeof(parsed) != TYPE_DICTIONARY or str(parsed.get("magic", "")) != DISCOVERY_MAGIC:
			continue
		var rport: int = int(parsed.get("port", DEFAULT_GAME_PORT))
		var key := "%s:%d" % [sender_ip, rport]
		parsed["ip"] = sender_ip
		parsed["last_seen_ms"] = now
		_discovered_rooms[key] = parsed
		changed = true

	var expired: Array[String] = []
	for k in _discovered_rooms.keys():
		if now - int(_discovered_rooms[k].get("last_seen_ms", 0)) > 4000:
			expired.append(k)
	for ek in expired:
		_discovered_rooms.erase(ek)
		changed = true

	if changed:
		discovered_rooms_changed.emit(get_discovered_rooms())

# ==================== HOST / JOIN / LEAVE ====================

func host_room(cfg: Dictionary) -> int:
	leave_room()
	var port: int = int(cfg.get("port", DEFAULT_GAME_PORT))
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, 4)
	if err != OK:
		# Fallback to port+1 if default port is busy
		port += 1
		err = peer.create_server(port, 4)
		if err != OK:
			status_message.emit(I18n.t("lan_err_connect"), true)
			return err

	active_game_port = port
	multiplayer.multiplayer_peer = peer
	is_hosting = true
	is_client = false
	in_room = true
	match_in_progress = false
	_my_seat = 0
	_peer_to_seat.clear()
	_peer_to_seat[1] = 0

	var playstyle := str(cfg.get("playstyle", ""))
	var raw_mode := str(cfg.get("mode", "4p_east"))
	var mode := Settings.normalize_match_mode(raw_mode)
	if playstyle == "brawl" and not RulesConfig.is_brawl_match_mode(mode):
		mode = "brawl_dual_2v2"
	elif playstyle == "normal" and RulesConfig.is_brawl_match_mode(mode):
		mode = "4p_east"
	playstyle = "brawl" if RulesConfig.is_brawl_match_mode(mode) else "normal"
	var max_p := 2 if mode == "brawl_duel_1v1" else (3 if mode.begins_with("3p_") else 4)
	var host_nick := str(cfg.get("nick", "")).strip_edges()
	if host_nick == "":
		host_nick = I18n.t("lan_nick_default")
	var host_char := str(cfg.get("char_id", Settings.player_character_id))
	var room_name := str(cfg.get("room_name", "")).strip_edges()
	if room_name == "":
		room_name = I18n.t("lan_room_name_default")
	var prefill_ai := bool(cfg.get("prefill_ai", true))

	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var code := "%04d" % rng.randi_range(1000, 9999)

	var seats: Array = []
	seats.append({
		"type": "human",
		"peer_id": 1,
		"name": host_nick,
		"char_id": host_char,
		"ready": true,
	})
	var ai_chars := _pick_distinct_char_ids(host_char, max_p - 1)
	for i in range(1, max_p):
		if prefill_ai:
			var cid: String = ai_chars[i - 1]
			var prof := CharacterRegistry.resolve_character(cid)
			seats.append({
				"type": "ai",
				"peer_id": 0,
				"name": prof.get_display_name() if prof != null else "AI",
				"char_id": cid,
				"ready": true,
			})
		else:
			seats.append({
				"type": "empty",
				"peer_id": 0,
				"name": "",
				"char_id": ai_chars[i - 1],
				"ready": false,
			})

	room_state = {
		"code": code,
		"name": room_name,
		"playstyle": playstyle,
		"mode": mode,
		"max_players": max_p,
		"ai_difficulty": str(cfg.get("ai_difficulty", "normal")),
		"aka_dora": bool(cfg.get("aka_dora", true)),
		"kuitan": bool(cfg.get("kuitan", true)),
		"port": active_game_port,
		"seats": seats,
	}
	_bcast_timer = 0.05
	room_state_changed.emit(room_state)
	joined_room_success.emit()
	return OK

func join_room(host_ip: String, port: int, nick: String, char_id: String) -> int:
	leave_room()
	var clean_ip := host_ip.strip_edges()
	var target_port := port
	if ":" in clean_ip:
		var parts := clean_ip.split(":")
		clean_ip = parts[0]
		if parts.size() >= 2 and parts[1].is_valid_int():
			target_port = int(parts[1])
	if clean_ip == "":
		clean_ip = "127.0.0.1"

	_pending_join_nick = nick.strip_edges()
	if _pending_join_nick == "":
		_pending_join_nick = I18n.t("lan_nick_default")
	_pending_join_char = char_id

	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(clean_ip, target_port)
	if err != OK:
		status_message.emit(I18n.t("lan_err_connect"), true)
		return err

	multiplayer.multiplayer_peer = peer
	is_hosting = false
	is_client = true
	in_room = false
	match_in_progress = false
	return OK

func leave_room() -> void:
	if _udp_bcast != null:
		_udp_bcast.close()
		_udp_bcast = null
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
	is_hosting = false
	is_client = false
	in_room = false
	match_in_progress = false
	room_state = {}
	_peer_to_seat.clear()
	_my_seat = 0
	left_room.emit()

func host_add_ai() -> void:
	if not is_hosting or not in_room or match_in_progress:
		return
	var seats: Array = room_state.get("seats", [])
	for i in range(seats.size()):
		if str(seats[i].get("type", "")) == "empty":
			var cid := _pick_unused_char_id(seats)
			var prof := CharacterRegistry.resolve_character(cid)
			seats[i] = {
				"type": "ai",
				"peer_id": 0,
				"name": prof.get_display_name() if prof != null else "AI",
				"char_id": cid,
				"ready": true,
			}
			_broadcast_room_state()
			return

func host_remove_ai(seat_idx: int) -> void:
	if not is_hosting or not in_room or match_in_progress:
		return
	var seats: Array = room_state.get("seats", [])
	if seat_idx <= 0 or seat_idx >= seats.size():
		return
	if str(seats[seat_idx].get("type", "")) == "ai":
		seats[seat_idx] = {"type": "empty", "peer_id": 0, "name": "", "char_id": seats[seat_idx].get("char_id", "roxy"), "ready": false}
		_broadcast_room_state()

func change_my_character(char_id: String) -> void:
	if not in_room or match_in_progress:
		return
	if is_hosting:
		var seats: Array = room_state.get("seats", [])
		if not seats.is_empty():
			seats[0]["char_id"] = char_id
			_broadcast_room_state()
	elif is_client:
		_rpc_update_character.rpc_id(1, char_id)

func host_update_room_rules(updates: Dictionary) -> void:
	if not is_hosting or not in_room or match_in_progress:
		return
	var cur_mode := Settings.normalize_match_mode(str(room_state.get("mode", "4p_east")))
	var next_mode := cur_mode
	if updates.has("playstyle"):
		var next_ps := str(updates["playstyle"])
		if next_ps == "brawl" and not RulesConfig.is_brawl_match_mode(next_mode):
			next_mode = "brawl_dual_2v2"
		elif next_ps == "normal" and RulesConfig.is_brawl_match_mode(next_mode):
			next_mode = "4p_east"
	if updates.has("mode"):
		next_mode = Settings.normalize_match_mode(str(updates["mode"]))
	var next_ps := "brawl" if RulesConfig.is_brawl_match_mode(next_mode) else "normal"
	var new_max_p := 2 if next_mode == "brawl_duel_1v1" else (3 if next_mode.begins_with("3p_") else 4)

	var seats: Array = (room_state.get("seats", []) as Array).duplicate(true)
	var human_count := 0
	for s in seats:
		if str(s.get("type", "")) == "human":
			human_count += 1
	if human_count > new_max_p:
		status_message.emit(I18n.t("lan_err_too_many_humans"), true)
		return

	if new_max_p < seats.size():
		# Move any connected humans seated past new_max_p into open AI/empty slots < new_max_p
		for hi in range(new_max_p, seats.size()):
			var hseat: Dictionary = seats[hi]
			if str(hseat.get("type", "")) != "human":
				continue
			for dst in range(1, new_max_p):
				if str(seats[dst].get("type", "")) != "human":
					seats[dst] = hseat
					_peer_to_seat[int(hseat.get("peer_id", 0))] = dst
					break
		seats.resize(new_max_p)
	elif new_max_p > seats.size():
		while seats.size() < new_max_p:
			var cid := _pick_unused_char_id(seats)
			var prof := CharacterRegistry.resolve_character(cid)
			seats.append({
				"type": "ai",
				"peer_id": 0,
				"name": prof.get_display_name() if prof != null else "AI",
				"char_id": cid,
				"ready": true,
			})

	room_state["playstyle"] = next_ps
	room_state["mode"] = next_mode
	room_state["max_players"] = new_max_p
	room_state["seats"] = seats
	if updates.has("ai_difficulty"):
		room_state["ai_difficulty"] = str(updates["ai_difficulty"])
	if updates.has("aka_dora"):
		room_state["aka_dora"] = bool(updates["aka_dora"])
	if updates.has("kuitan"):
		room_state["kuitan"] = bool(updates["kuitan"])
	_broadcast_room_state()

func host_start_match() -> void:
	if not is_hosting or not in_room or match_in_progress:
		return
	var seats: Array = room_state.get("seats", [])
	# Auto-fill any empty seats with AI so match starts cleanly at full 3P or 4P
	for i in range(seats.size()):
		if str(seats[i].get("type", "")) == "empty":
			var cid := _pick_unused_char_id(seats)
			var prof := CharacterRegistry.resolve_character(cid)
			seats[i] = {
				"type": "ai",
				"peer_id": 0,
				"name": prof.get_display_name() if prof != null else "AI",
				"char_id": cid,
				"ready": true,
			}
	match_in_progress = true
	stop_discovery_listener()
	if _udp_bcast != null:
		_udp_bcast.close()
		_udp_bcast = null
	_broadcast_room_state()
	_rpc_match_starting.rpc(room_state)

func get_peer_id_for_seat(seat: int) -> int:
	var seats: Array = room_state.get("seats", [])
	if seat >= 0 and seat < seats.size():
		return int(seats[seat].get("peer_id", 0))
	return 0

func get_seat_for_peer(peer_id: int) -> int:
	return int(_peer_to_seat.get(peer_id, -1))

func _pick_distinct_char_ids(exclude_id: String, count: int) -> Array[String]:
	var excl_base := CharacterRegistry.split_spec(exclude_id)[0]
	var all_p := CharacterRegistry.get_all_characters()
	var pool: Array[String] = []
	for p in all_p:
		if p.id != excl_base:
			pool.append(p.id)
	if pool.size() > 1:
		pool.shuffle()
	var out: Array[String] = []
	for i in range(count):
		if pool.is_empty():
			out.append(excl_base)
		else:
			out.append(pool[i % pool.size()])
	return out

func _pick_unused_char_id(seats: Array) -> String:
	var used := {}
	for s in seats:
		if str(s.get("type", "")) != "empty":
			used[CharacterRegistry.split_spec(str(s.get("char_id", "")))[0]] = true
	for p in CharacterRegistry.get_all_characters():
		if not used.has(p.id):
			return p.id
	return CharacterRegistry.get_default_character().id

func _broadcast_room_state() -> void:
	if is_hosting:
		_rpc_sync_room.rpc(room_state)

# ==================== MULTIPLAYER CALLBACKS ====================

func _on_connected_to_server() -> void:
	_rpc_request_join.rpc_id(1, _pending_join_nick, _pending_join_char)

func _on_connection_failed() -> void:
	leave_room()
	status_message.emit(I18n.t("lan_err_connect"), true)

func _on_server_disconnected() -> void:
	var was_in := in_room or match_in_progress
	leave_room()
	if was_in:
		status_message.emit(I18n.t("lan_err_connect"), true)
		if get_tree().current_scene != null and get_tree().current_scene.scene_file_path.ends_with("table_scene.tscn"):
			SceneTransition.transition_to("res://src/scenes/lan_lobby.tscn", NeonStyle.NEON_CRIMSON)

func _on_peer_connected(_id: int) -> void:
	pass

func _on_peer_disconnected(peer_id: int) -> void:
	if not is_hosting:
		return
	var seat := get_seat_for_peer(peer_id)
	if seat < 0:
		return
	_peer_to_seat.erase(peer_id)
	var seats: Array = room_state.get("seats", [])
	if seat >= seats.size():
		return
	var old_name: String = str(seats[seat].get("name", "Player"))
	if match_in_progress:
		# Seamless AI takeover mid-match!
		seats[seat]["type"] = "ai"
		seats[seat]["peer_id"] = 0
		if seat < GameSession.lan_seat_is_human.size():
			GameSession.lan_seat_is_human[seat] = false
		net_peer_disconnected_takeover.emit(seat, old_name)
		broadcast_fx_event({
			"type": "disconnect_ai",
			"seat": seat,
			"name": old_name,
		})
	else:
		seats[seat] = {"type": "empty", "peer_id": 0, "name": "", "char_id": seats[seat].get("char_id", "roxy"), "ready": false}
		_broadcast_room_state()

# ==================== LOBBY RPCs ====================

@rpc("any_peer", "reliable")
func _rpc_request_join(nick: String, char_id: String) -> void:
	if not is_hosting:
		return
	var pid := multiplayer.get_remote_sender_id()
	if match_in_progress:
		_rpc_join_rejected.rpc_id(pid, "lan_err_full")
		return
	var seats: Array = room_state.get("seats", [])
	var slot := -1
	# Prefer an empty seat first
	for i in range(seats.size()):
		if str(seats[i].get("type", "")) == "empty":
			slot = i
			break
	# Otherwise gracefully replace an AI prefill seat!
	if slot == -1:
		for i in range(seats.size() - 1, 0, -1):
			if str(seats[i].get("type", "")) == "ai":
				slot = i
				break
	if slot == -1:
		_rpc_join_rejected.rpc_id(pid, "lan_err_full")
		return

	_peer_to_seat[pid] = slot
	seats[slot] = {
		"type": "human",
		"peer_id": pid,
		"name": nick,
		"char_id": char_id,
		"ready": true,
	}
	_rpc_join_accepted.rpc_id(pid, slot, room_state)
	_broadcast_room_state()

@rpc("authority", "reliable")
func _rpc_join_accepted(assigned_seat: int, state: Dictionary) -> void:
	_my_seat = assigned_seat
	in_room = true
	room_state = state
	room_state_changed.emit(room_state)
	joined_room_success.emit()

@rpc("authority", "reliable")
func _rpc_join_rejected(reason_key: String) -> void:
	leave_room()
	status_message.emit(I18n.t(reason_key), true)

@rpc("any_peer", "reliable")
func _rpc_update_character(char_id: String) -> void:
	if not is_hosting or match_in_progress:
		return
	var pid := multiplayer.get_remote_sender_id()
	var seat := get_seat_for_peer(pid)
	var seats: Array = room_state.get("seats", [])
	if seat >= 0 and seat < seats.size():
		seats[seat]["char_id"] = char_id
		_broadcast_room_state()

@rpc("authority", "call_local", "reliable")
func _rpc_sync_room(state: Dictionary) -> void:
	room_state = state
	if is_client and multiplayer.multiplayer_peer != null:
		var my_pid := multiplayer.get_unique_id()
		var s_arr: Array = state.get("seats", [])
		for si in range(s_arr.size()):
			var sd: Dictionary = s_arr[si]
			if str(sd.get("type", "")) == "human" and int(sd.get("peer_id", 0)) == my_pid:
				_my_seat = si
				_peer_to_seat[my_pid] = si
				break
	room_state_changed.emit(room_state)

@rpc("authority", "call_local", "reliable")
func _rpc_match_starting(final_room: Dictionary) -> void:
	room_state = final_room
	match_in_progress = true
	GameSession.is_lan_match = true
	GameSession.is_lan_host = is_hosting
	GameSession.local_seat = 0 if is_hosting else _my_seat
	var rm_mode := str(final_room.get("mode", "4p_east"))
	GameSession.is_training_mode = false
	GameSession.match_mode = rm_mode
	GameSession.brawl_mode = RulesConfig.brawl_key_from_match_mode(rm_mode)
	GameSession.ai_difficulty = str(final_room.get("ai_difficulty", "normal"))
	GameSession.aka_dora_enabled = bool(final_room.get("aka_dora", true))
	GameSession.kuitan_allowed = bool(final_room.get("kuitan", true))

	GameSession.lan_seat_char_ids.clear()
	GameSession.lan_seat_names.clear()
	GameSession.lan_seat_is_human.clear()
	for s in final_room.get("seats", []):
		GameSession.lan_seat_char_ids.append(str(s.get("char_id", "roxy")))
		GameSession.lan_seat_names.append(str(s.get("name", "Player")))
		GameSession.lan_seat_is_human.append(str(s.get("type", "")) == "human")

	match_starting_received.emit()

# ==================== MATCH SYNC RPCs ====================

func send_snapshot_to_peer(peer_id: int, snap: Dictionary) -> void:
	if is_hosting and peer_id > 1:
		_rpc_receive_snapshot.rpc_id(peer_id, snap)

func broadcast_fx_event(ev: Dictionary) -> void:
	if is_hosting:
		_rpc_receive_fx.rpc(ev)

func send_action_to_host(action: Dictionary) -> void:
	if is_client:
		_rpc_submit_action.rpc_id(1, action)

func send_next_round_to_host() -> void:
	if is_client:
		_rpc_request_next_round.rpc_id(1)

@rpc("authority", "reliable")
func _rpc_receive_snapshot(snap: Dictionary) -> void:
	net_snapshot_received.emit(snap)

@rpc("authority", "reliable")
func _rpc_receive_fx(ev: Dictionary) -> void:
	net_fx_event_received.emit(ev)

@rpc("any_peer", "reliable")
func _rpc_submit_action(action: Dictionary) -> void:
	if not is_hosting:
		return
	var pid := multiplayer.get_remote_sender_id()
	var seat := get_seat_for_peer(pid)
	if seat >= 0:
		net_client_action_received.emit(seat, action)

@rpc("any_peer", "reliable")
func _rpc_request_next_round() -> void:
	if not is_hosting:
		return
	var pid := multiplayer.get_remote_sender_id()
	var seat := get_seat_for_peer(pid)
	if seat >= 0:
		net_client_next_round_received.emit(seat)
