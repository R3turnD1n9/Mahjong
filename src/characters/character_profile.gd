class_name CharacterProfile
extends Resource
## Data-driven character definition supporting 4-language localization,
## expression avatars, Cut-in portraits, VFX theming, and AI playstyle weights.
##
## New characters can be added by dropping a folder into:
##   res://data/characters/<id>/character.json
## or user mod folder:
##   user://characters/<id>/character.json

@export var id: String = ""
@export var names: Dictionary = {}        # {"zh_CN": ..., "en": ..., "ja": ..., "zh_TW": ...}
@export var titles: Dictionary = {}       # Localized subtitle / parlor role
@export var bios: Dictionary = {}         # Localized character description
@export var lines: Dictionary = {}        # {"riichi": {lang: text}, "ron": ..., "tsumo": ..., "pon": ..., "chi": ..., "kan": ..., "deal_in": ...}

@export var accent_color: Color = Color("#ffb84d")
@export var secondary_color: Color = Color("#38e8ff")
@export var vfx_theme: String = "amber_sparks"

## Loaded Texture2D resources
var portrait_half: Texture2D = null
var avatars: Dictionary = {} # "neutral", "confident", "sweat" (extensible: "win", "shock")

## Optional multi-frame pixel animation textures (blinking + signature actions)
var half_blink_frames: Array[Texture2D] = []
var half_action_frames: Array[Texture2D] = []
var avatar_blink_half_tex: Texture2D = null
var avatar_blink_tex: Texture2D = null
var avatar_action_lead_in: Texture2D = null
var avatar_action_frames: Array[Texture2D] = []
var avatar_action_lead_out: Texture2D = null
var avatar_expr_alts: Dictionary = {} # "confident" -> Texture2D, "sweat" -> Texture2D

## Loaded per-character AudioStream voice clips ("riichi", "pon", "chi", "kan", "ron", "tsumo", "deal_in")
var voices: Dictionary = {}

## AI personality weights (0.0 .. 1.0)
## Modulates Normal & Hard AI without breaking core tactical soundness.
var ai_profile: Dictionary = {
	"call_tendency": 0.45,
	"defense_bias": 0.50,
	"flush_weight": 0.30,
	"dama_bias": 0.20,
	"riichi_aggression": 0.60,
}

func get_display_name() -> String:
	return I18n.pick_localized(names, id.capitalize())

func get_title() -> String:
	return I18n.pick_localized(titles, "")

func get_bio() -> String:
	return I18n.pick_localized(bios, "")

func get_line(event_key: String) -> String:
	if not lines.has(event_key):
		return ""
	var entry = lines[event_key]
	if typeof(entry) == TYPE_DICTIONARY:
		return I18n.pick_localized(entry, "")
	return str(entry)

func get_avatar(expression: String = "neutral") -> Texture2D:
	if avatars.has(expression) and avatars[expression] != null:
		return avatars[expression]
	if avatars.has("neutral") and avatars["neutral"] != null:
		return avatars["neutral"]
	return portrait_half

func get_voice(event_key: String) -> AudioStream:
	if voices.has(event_key) and voices[event_key] != null:
		return voices[event_key]
	return null
