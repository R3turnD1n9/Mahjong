class_name AnimatedPortrait
extends TextureRect
## Multi-frame pixel-art character animator for both Title half-body portraits and in-game HUD avatars.
## Replaces artificial vertical bobbing with:
##   - Natural randomized eye blinking (with occasional double-blinks)
##   - Character-specific signature actions (e.g., Rin adjusting glasses + cyan lens gleam,
##     Tsumugi hairpin sparkle & tile lift, Momo playful double-wink, Yoi fan/stick sheen)
##   - Subtle animated expression frames for confident & sweat states

enum State { IDLE, BLINK, ACTION }

var mode: String = "half" # "half" or "avatar"
var profile: CharacterProfile = null
var expression: String = "neutral"

var _state: State = State.IDLE
var _rng := RandomNumberGenerator.new()
var _blink_cooldown: float = 2.6
var _action_cooldown: float = 4.2
var _step_timer: float = 0.0
var _step_idx: int = 0
var _seq_frames: Array[Texture2D] = []
var _seq_durs: Array[float] = []
var _expr_alt_timer: float = 0.0
var _expr_alt_on: bool = false

func _ready() -> void:
	_rng.randomize()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_blink_cooldown = _rng.randf_range(1.6, 4.0)
	_action_cooldown = _rng.randf_range(3.5, 6.5)

func setup(p: CharacterProfile, anim_mode: String = "half") -> void:
	profile = p
	mode = anim_mode
	_state = State.IDLE
	_seq_frames.clear()
	_seq_durs.clear()
	_blink_cooldown = _rng.randf_range(1.5, 3.6)
	_action_cooldown = _rng.randf_range(3.2, 6.0)
	_apply_base_texture()

func set_expression(expr: String) -> void:
	if expression == expr:
		return
	expression = expr
	_state = State.IDLE
	_expr_alt_timer = 0.0
	_expr_alt_on = false
	_apply_base_texture()

func trigger_action() -> void:
	if profile == null:
		return
	if mode == "half":
		if profile.half_action_frames.is_empty():
			return
		_state = State.ACTION
		_seq_frames.clear()
		_seq_durs.clear()
		var af := profile.half_action_frames
		for i in range(af.size()):
			_seq_frames.append(af[i])
			# Hold peak frame (index 2, e.g. Rin's full glasses gleam!) slightly longer for punch
			_seq_durs.append(0.30 if i == 2 else (0.14 if i == 1 else 0.10))
		_start_sequence()
	else:
		if expression != "neutral" or profile.avatar_action_frames.is_empty():
			return
		_state = State.ACTION
		_seq_frames.clear()
		_seq_durs.clear()
		for i in range(profile.avatar_action_frames.size()):
			_seq_frames.append(profile.avatar_action_frames[i])
			_seq_durs.append(0.28 if i == 0 else 0.16)
		_start_sequence()

func _trigger_blink() -> void:
	if profile == null:
		return
	if mode == "half":
		if profile.half_blink_frames.size() >= 2:
			_state = State.BLINK
			var f1 := profile.half_blink_frames[0]
			var f2 := profile.half_blink_frames[1]
			_seq_frames = [f1, f2, f1]
			_seq_durs = [0.055, 0.085, 0.055]
			# 22% chance of natural double-blink
			if _rng.randf() < 0.22:
				_seq_frames.append_array([profile.portrait_half, f1, f2, f1])
				_seq_durs.append_array([0.09, 0.05, 0.075, 0.05])
			_start_sequence()
	else:
		if expression == "neutral" and profile.avatar_blink_tex != null:
			_state = State.BLINK
			_seq_frames = [profile.avatar_blink_tex]
			_seq_durs = [0.11]
			_start_sequence()

func _start_sequence() -> void:
	if _seq_frames.is_empty():
		_state = State.IDLE
		_apply_base_texture()
		return
	_step_idx = 0
	_step_timer = _seq_durs[0]
	texture = _seq_frames[0]

func _apply_base_texture() -> void:
	if profile == null:
		return
	if mode == "half":
		texture = profile.portrait_half
	else:
		if _expr_alt_on and profile.avatar_expr_alts.has(expression):
			texture = profile.avatar_expr_alts[expression]
		else:
			texture = profile.get_avatar(expression)

func _process(delta: float) -> void:
	if profile == null:
		return

	# Non-neutral avatar expressions (confident sparkle pulse / sweat droplet glint)
	if mode == "avatar" and expression != "neutral":
		if profile.avatar_expr_alts.has(expression):
			_expr_alt_timer += delta
			var interval := 0.42 if expression == "sweat" else 0.55
			if _expr_alt_timer >= interval:
				_expr_alt_timer = 0.0
				_expr_alt_on = not _expr_alt_on
				_apply_base_texture()
		return

	if _state != State.IDLE:
		_step_timer -= delta
		if _step_timer <= 0.0:
			_step_idx += 1
			if _step_idx >= _seq_frames.size():
				_state = State.IDLE
				_apply_base_texture()
			else:
				_step_timer = _seq_durs[_step_idx]
				texture = _seq_frames[_step_idx]
		return

	# Idle timers for natural blink & periodic signature pose
	_blink_cooldown -= delta
	_action_cooldown -= delta
	if _action_cooldown <= 0.0:
		_action_cooldown = _rng.randf_range(4.8, 8.2)
		_blink_cooldown = maxf(_blink_cooldown, 1.4)
		trigger_action()
	elif _blink_cooldown <= 0.0:
		_blink_cooldown = _rng.randf_range(2.4, 5.2)
		_trigger_blink()
