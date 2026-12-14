extends CanvasLayer
## Fast neon pixel-particle wipe transition between scenes (~0.40s total).
## Sweeps glowing pixel diamonds/sparks across the 960x540 viewport as a dark neon
## curtain closes, swaps scenes cleanly, and bursts open into the target scene.

var _canvas: Control
var _active: bool = false
var _phase: int = 0        # 0=idle, 1=closing wipe (+async load), 2=opening wipe, 3=post-switch warmup
var _progress: float = 0.0
var _target_scene: String = ""
var _using_threaded_load: bool = false
var _warmup_frames: int = 0
var _accent: Color = NeonStyle.NEON_CYAN
var _particles: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()

const CLOSE_DUR := 0.19
const OPEN_DUR := 0.23

func _ready() -> void:
	layer = 100
	_rng.randomize()
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.visible = false
	_canvas.draw.connect(_draw_transition)
	add_child(_canvas)

func transition_to(scene_path: String, accent: Color = NeonStyle.NEON_CYAN) -> void:
	if _active:
		return
	if DisplayServer.get_name().to_lower().contains("headless"):
		get_tree().change_scene_to_file(scene_path)
		return
	_active = true
	_phase = 1
	_progress = 0.0
	_target_scene = scene_path
	_using_threaded_load = (ResourceLoader.load_threaded_request(scene_path, "", true) == OK)
	if scene_path.contains("table_scene"):
		var tier := "master" if GameSession.ai_difficulty == "master" else "hard"
		if GameSession.match_mode.begins_with("3p_"):
			NnAi3P.preload_async(tier)
		else:
			NnAi4P.preload_async(tier)
	_accent = accent
	_particles.clear()
	_canvas.visible = true
	_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	_spawn_wave_particles(0.0, 48)

func _spawn_wave_particles(edge_x: float, count: int) -> void:
	var palette: Array[Color] = [_accent, NeonStyle.NEON_CYAN, NeonStyle.NEON_AMBER, NeonStyle.NEON_MAGENTA, Color.WHITE]
	for _i in range(count):
		var col: Color = palette[_rng.randi_range(0, palette.size() - 1)]
		var life := _rng.randf_range(0.22, 0.42)
		_particles.append({
			"pos": Vector2(edge_x + _rng.randf_range(-26.0, 26.0), _rng.randf_range(0.0, 540.0)),
			"vel": Vector2(_rng.randf_range(120.0, 380.0), _rng.randf_range(-65.0, 65.0)),
			"life": life,
			"max_life": life,
			"size": _rng.randi_range(3, 8),
			"col": col,
			"diamond": _rng.randf() < 0.45,
		})

func _process(delta: float) -> void:
	if not _active:
		return

	if _phase == 1:
		_progress = minf(1.0, _progress + delta / CLOSE_DUR)
		var edge_x := _progress * 960.0
		_spawn_wave_particles(edge_x, 12)
		if _progress >= 1.0:
			if _using_threaded_load:
				var st := ResourceLoader.load_threaded_get_status(_target_scene)
				if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
					_step_particles(delta)
					return
				_using_threaded_load = false
				var res := ResourceLoader.load_threaded_get(_target_scene) if st == ResourceLoader.THREAD_LOAD_LOADED else null
				if res is PackedScene:
					get_tree().change_scene_to_packed(res as PackedScene)
				else:
					get_tree().change_scene_to_file(_target_scene)
			else:
				get_tree().change_scene_to_file(_target_scene)
			_phase = 3
			_warmup_frames = 2
			_spawn_wave_particles(480.0, 36)
	elif _phase == 3:
		_warmup_frames -= 1
		if _warmup_frames <= 0:
			_progress = 0.0
			_phase = 2
	elif _phase == 2:
		_progress += delta / OPEN_DUR
		var edge_x := clampf(_progress, 0.0, 1.0) * 960.0
		if _progress < 0.85:
			_spawn_wave_particles(edge_x, 8)
		if _progress >= 1.0 and _particles.is_empty():
			_active = false
			_phase = 0
			_canvas.visible = false
			_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
			return

	_step_particles(delta)

func _step_particles(delta: float) -> void:
	# Advance particles
	var alive: Array[Dictionary] = []
	for p in _particles:
		p["life"] -= delta
		if p["life"] > 0.0:
			p["pos"] += p["vel"] * delta
			p["vel"] *= 0.92
			alive.append(p)
	_particles = alive
	_canvas.queue_redraw()

func _draw_transition() -> void:
	var w := 960.0
	var h := 540.0
	var curtain_col := Color("#080d18")

	if _phase == 1:
		var t := clampf(_progress, 0.0, 1.0)
		var lead_x := floorf(t * (w + 24.0))
		_canvas.draw_rect(Rect2(0.0, 0.0, lead_x, h), curtain_col)
		# Glowing neon leading edge line
		_canvas.draw_rect(Rect2(lead_x - 3.0, 0.0, 3.0, h), _accent)
		_canvas.draw_rect(Rect2(lead_x - 8.0, 0.0, 5.0, h), Color(_accent.r, _accent.g, _accent.b, 0.35))
	elif _phase == 3:
		_canvas.draw_rect(Rect2(0.0, 0.0, w + 24.0, h), curtain_col)
	elif _phase == 2:
		var t := clampf(_progress, 0.0, 1.0)
		if t < 1.0:
			var trail_x := floorf(t * (w + 24.0))
			_canvas.draw_rect(Rect2(trail_x, 0.0, w - trail_x + 24.0, h), curtain_col)
			_canvas.draw_rect(Rect2(trail_x, 0.0, 3.0, h), NeonStyle.NEON_AMBER)
			_canvas.draw_rect(Rect2(trail_x + 3.0, 0.0, 5.0, h), Color(NeonStyle.NEON_AMBER.r, NeonStyle.NEON_AMBER.g, NeonStyle.NEON_AMBER.b, 0.35))

	for p in _particles:
		var a := clampf(float(p["life"]) / float(p["max_life"]), 0.0, 1.0)
		var c: Color = p["col"]
		c.a = a
		var sz: float = float(p["size"])
		var px := floorf(p["pos"].x)
		var py := floorf(p["pos"].y)
		if bool(p["diamond"]):
			_canvas.draw_rect(Rect2(px - sz * 0.5, py - 1.0, sz, 2.0), c)
			_canvas.draw_rect(Rect2(px - 1.0, py - sz * 0.5, 2.0, sz), c)
		else:
			_canvas.draw_rect(Rect2(px, py, sz, sz), c)
