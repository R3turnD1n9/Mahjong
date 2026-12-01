extends Node
## Shared match configuration passed from Title Screen / LAN Lobby to Table Scene.

var player_character_id: String = "tsumugi"
var opponent_character_ids: Array[String] = ["rin", "momo", "yoi"]
var ai_difficulty: String = "normal"   # "easy", "normal", "hard"
var match_mode: String = "4p_east"     # "4p_east", "4p_south", "3p_east", "3p_south", "4p_single", "3p_single"
var aka_dora_enabled: bool = true
var kuitan_allowed: bool = true

# LAN multiplayer session metadata
var is_lan_match: bool = false
var is_lan_host: bool = false
var local_seat: int = 0
var lan_seat_char_ids: Array[String] = []
var lan_seat_names: Array[String] = []
var lan_seat_is_human: Array[bool] = []

func sync_from_settings_for_solo() -> void:
	is_lan_match = false
	is_lan_host = false
	local_seat = 0
	player_character_id = Settings.player_character_id
	ai_difficulty = Settings.ai_difficulty
	match_mode = Settings.normalize_match_mode(Settings.match_mode)
	aka_dora_enabled = Settings.aka_dora_enabled
	kuitan_allowed = Settings.kuitan_allowed
	lan_seat_char_ids.clear()
	lan_seat_names.clear()
	lan_seat_is_human.clear()

func build_rules_config() -> RulesConfig:
	var cfg := RulesConfig.from_mode(match_mode)
	cfg.aka_dora_enabled = aka_dora_enabled
	cfg.kuitan_allowed = kuitan_allowed
	return cfg

func get_player_count() -> int:
	return 3 if match_mode.begins_with("3p_") else 4

func build_seat_characters() -> Array[CharacterProfile]:
	var count := get_player_count()
	var profiles: Array[CharacterProfile] = []
	if is_lan_match and lan_seat_char_ids.size() >= count:
		for i in range(count):
			var p := CharacterRegistry.get_character(lan_seat_char_ids[i])
			if p == null:
				p = CharacterRegistry.get_default_character()
			profiles.append(p)
		return profiles

	var player_prof := CharacterRegistry.get_character(player_character_id)
	if player_prof == null:
		player_prof = CharacterRegistry.get_default_character()
	profiles.append(player_prof)

	var pool: Array[CharacterProfile] = []
	for p in CharacterRegistry.get_all_characters():
		if p.id != player_prof.id:
			pool.append(p)
	var idx := 0
	while profiles.size() < count:
		if pool.is_empty():
			profiles.append(player_prof)
		else:
			profiles.append(pool[idx % pool.size()])
			idx += 1
	return profiles
