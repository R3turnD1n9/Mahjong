class_name RulesConfig
extends RefCounted
## Configurable Japanese Riichi Mahjong ruleset supporting both 4-player (Yonma)
## and 3-player (Sanma) East / South / Single-round formats.

var match_mode: String = "4p_east"   # "4p_east", "4p_south", "3p_east", "3p_south", "4p_single", "3p_single"
var player_count: int = 4            # 4 or 3
var starting_points: int = 25000     # 25000 (4P) or 35000 (3P)
var kuitan_allowed: bool = true      # Open Tanyao allowed
var aka_dora_enabled: bool = true    # Red 5m / 5p / 5s (5p & 5s in 3P)
var abortive_draws_enabled: bool = true
var bust_ends_match: bool = true     # Tobi (< 0 pts ends match)

static func from_mode(mode: String) -> RulesConfig:
	var cfg := RulesConfig.new()
	cfg.match_mode = mode
	if mode.begins_with("3p_"):
		cfg.player_count = 3
		cfg.starting_points = 35000
	else:
		cfg.player_count = 4
		cfg.starting_points = 25000
	return cfg

func is_sanma() -> bool:
	return player_count == 3

func max_round_wind() -> int:
	# 0 = East only, 1 = East + South
	return 1 if (match_mode == "hanchan" or match_mode == "4p_south" or match_mode == "3p_south") else 0

func max_rounds_in_wind() -> int:
	if match_mode == "single" or match_mode == "4p_single" or match_mode == "3p_single":
		return 1
	return player_count
