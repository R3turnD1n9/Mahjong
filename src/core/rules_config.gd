class_name RulesConfig
extends RefCounted
## Configurable Japanese Riichi Mahjong ruleset.

var match_mode: String = "tonpuu"    # "single", "tonpuu", "hanchan"
var starting_points: int = 25000
var kuitan_allowed: bool = true      # Open Tanyao allowed
var aka_dora_enabled: bool = true    # Red 5m / 5p / 5s
var abortive_draws_enabled: bool = true
var bust_ends_match: bool = true     # Tobi (< 0 pts ends match)

static func from_mode(mode: String) -> RulesConfig:
	var cfg := RulesConfig.new()
	cfg.match_mode = mode
	return cfg

func max_round_wind() -> int:
	# 0 = East only, 1 = East + South
	return 1 if match_mode == "hanchan" else 0

func max_rounds_in_wind() -> int:
	return 1 if match_mode == "single" else 4
