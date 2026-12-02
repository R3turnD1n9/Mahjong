extends Node
## Live 4K GUI QA for M3.4 LAN Lobby (Browse mode + Waiting Room mode)

var _out_dir := OS.get_temp_dir().path_join("mahjong_qa")
var _passed := 0
var _failed := 0

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(_out_dir)
	call_deferred("_run")

func _assert_true(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("[PASS] " + msg)
	else:
		_failed += 1
		printerr("[FAIL] " + msg)

func _wait_frames(n: int = 4) -> void:
	for _i in range(n):
		await get_tree().process_frame

func _snap(filename: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img != null:
		var path := _out_dir.path_join(filename)
		img.save_png(path)
		print("  [SNAP] %s (%dx%d)" % [path, img.get_width(), img.get_height()])

func _run() -> void:
	print("=== LIVE M3.4 LAN LOBBY GUI QA START ===")
	var lobby := (load("res://src/scenes/lan_lobby.tscn") as PackedScene).instantiate()
	add_child(lobby)
	await _wait_frames(8)

	_assert_true(lobby._browse_root.visible and not lobby._waiting_root.visible, "LAN Lobby opens in Browse mode")
	_assert_true(lobby._mode_btns.size() == 4, "Create Room panel exposes 4P East/South & 3P East/South")
	_assert_true(lobby._local_addr_lbl.text.contains(":"), "Local LAN IP:port displayed (%s)" % lobby._local_addr_lbl.text)
	await _snap("qa_m34_lan_browse.png")

	# Click Create LAN Room -> transitions into Waiting Room with 4-digit room code & AI prefill
	lobby._create_room_btn.pressed.emit()
	await _wait_frames(8)
	_assert_true(lobby._waiting_root.visible and not lobby._browse_root.visible, "Create LAN Room opens Waiting Room")
	_assert_true(LanNetwork.is_hosting and str(LanNetwork.room_state.get("code", "")).length() == 4, "Room assigned 4-digit code (%s)" % str(LanNetwork.room_state.get("code", "")))
	await _snap("qa_m34_lan_waiting.png")

	LanNetwork.leave_room()
	await _wait_frames(4)
	_assert_true(lobby._browse_root.visible, "Leaving room returns cleanly to Browse mode")

	lobby.queue_free()
	await _wait_frames(2)
	print("=== LIVE M3.4 LAN LOBBY GUI QA COMPLETE: Passed=%d Failed=%d ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
