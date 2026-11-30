extends Node
## Shared match configuration passed from Title Screen to Table Scene.

var player_character_id: String = "tsumugi"
var opponent_character_ids: Array[String] = ["rin", "momo", "yoi"]
var ai_difficulty: String = "normal" # "easy", "normal", "hard"
var match_mode: String = "tonpuu"    # "single", "tonpuu", "hanchan"

func build_seat_characters() -> Array[CharacterProfile]:
	var profiles: Array[CharacterProfile] = []
	var player_prof := CharacterRegistry.get_character(player_character_id)
	if player_prof == null:
		player_prof = CharacterRegistry.get_default_character()
	profiles.append(player_prof)

	var pool: Array[CharacterProfile] = []
	for p in CharacterRegistry.get_all_characters():
		if p.id != player_prof.id:
			pool.append(p)
	# Ensure we always have 3 opponents even if fewer than 4 characters exist
	var idx := 0
	while profiles.size() < 4:
		if pool.is_empty():
			profiles.append(player_prof)
		else:
			profiles.append(pool[idx % pool.size()])
			idx += 1
	return profiles
