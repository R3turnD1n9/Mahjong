class_name RulesConfig
extends RefCounted
## Configurable Japanese Riichi Mahjong ruleset supporting both 4-player (Yonma)
## and 3-player (Sanma) East / South / Single-round formats.

var match_mode: String = "4p_east"   # "4p_east", "4p_south", "3p_east", "3p_south", "4p_single", "3p_single", "brawl_dual_2v2", "brawl_duel_1v1", "brawl_dora_fiesta", "brawl_blood_battle", "brawl_washizu"
var brawl_mode: String = ""          # "", "dual_2v2", "duel_1v1", "dora_fiesta", "blood_battle", "washizu"

const BRAWL_MODES: Array[String] = ["dual_2v2", "duel_1v1", "dora_fiesta", "blood_battle", "washizu"]

static func brawl_key_from_match_mode(mode: String) -> String:
	if mode.begins_with("brawl_"):
		var key := mode.substr(6)
		if key in BRAWL_MODES:
			return key
	return ""

static func is_brawl_match_mode(mode: String) -> bool:
	return brawl_key_from_match_mode(mode) != ""

static func match_mode_from_brawl_key(key: String) -> String:
	if key in BRAWL_MODES:
		return "brawl_" + key
	return "brawl_dual_2v2"

static func is_glass_tile(tid: int) -> bool:
	return tid >= 0 and (tid & 3) < 3
var player_count: int = 4            # 4, 3, or 2 (1v1)
var starting_points: int = 25000     # 25000 (4P), 35000 (3P), or 30000 (1v1)
var kuitan_allowed: bool = true      # Open Tanyao allowed
var aka_dora_enabled: bool = true    # Red 5m / 5p / 5s (5p & 5s in 3P)
var abortive_draws_enabled: bool = true
var bust_ends_match: bool = true     # Tobi (< 0 pts ends match)

static func from_mode(mode: String) -> RulesConfig:
	var cfg := RulesConfig.new()
	cfg.match_mode = mode
	if mode == "brawl_dual_2v2":
		cfg.brawl_mode = "dual_2v2"
		cfg.player_count = 4
		cfg.starting_points = 25000
		cfg.bust_ends_match = true
	elif mode == "brawl_duel_1v1":
		cfg.brawl_mode = "duel_1v1"
		cfg.player_count = 2
		cfg.starting_points = 30000
		cfg.bust_ends_match = true
	elif mode == "brawl_dora_fiesta":
		cfg.brawl_mode = "dora_fiesta"
		cfg.player_count = 4
		cfg.starting_points = 25000
		cfg.bust_ends_match = true
	elif mode == "brawl_blood_battle":
		cfg.brawl_mode = "blood_battle"
		cfg.player_count = 4
		cfg.starting_points = 25000
		cfg.bust_ends_match = true
	elif mode == "brawl_washizu":
		cfg.brawl_mode = "washizu"
		cfg.player_count = 4
		cfg.starting_points = 25000
		cfg.bust_ends_match = true
	elif mode.begins_with("3p_"):
		cfg.player_count = 3
		cfg.starting_points = 35000
	else:
		cfg.player_count = 4
		cfg.starting_points = 25000
	return cfg

func is_sanma() -> bool:
	return player_count == 3

func is_brawl() -> bool:
	return brawl_mode != ""

func is_dual_2v2() -> bool:
	return brawl_mode == "dual_2v2"

func is_duel_1v1() -> bool:
	return brawl_mode == "duel_1v1"

func is_dora_fiesta() -> bool:
	return brawl_mode == "dora_fiesta"

func is_blood_battle() -> bool:
	return brawl_mode == "blood_battle"

func is_washizu() -> bool:
	return brawl_mode == "washizu"

func team_of(seat: int) -> int:
	return seat % 2

func teammate_of(seat: int) -> int:
	if not is_dual_2v2():
		return -1
	return (seat + 2) % 4

func is_teammate(a: int, b: int) -> bool:
	return is_dual_2v2() and a >= 0 and b >= 0 and a != b and (a % 2) == (b % 2)

func max_round_wind() -> int:
	if is_dual_2v2() or is_duel_1v1():
		return 10 # Continue until bust (safety cap)
	if is_brawl():
		return 0 # East round (or bust ends earlier)
	# 0 = East only, 1 = East + South
	return 1 if (match_mode == "hanchan" or match_mode == "4p_south" or match_mode == "3p_south") else 0

func max_rounds_in_wind() -> int:
	if match_mode == "single" or match_mode == "4p_single" or match_mode == "3p_single":
		return 1
	return player_count
