extends Node
## Persistent Player Match Stats, Yaku Collection Encyclopedia, and Match Replay Saver.

const STATS_PATH := "user://profile_stats.json"
const REPLAY_DIR := "user://replays"

const ALL_YAKU_KEYS: Array[String] = [
	"yaku_riichi", "yaku_double_riichi", "yaku_ippatsu", "yaku_tsumo",
	"yaku_tanyao", "yaku_pinfu", "yaku_iipeikou",
	"yaku_yakuhai_seat", "yaku_yakuhai_round",
	"yaku_yakuhai_haku", "yaku_yakuhai_hatsu", "yaku_yakuhai_chun",
	"yaku_haitei", "yaku_houtei", "yaku_rinshan", "yaku_chankan",
	"yaku_sanshoku_doujun", "yaku_ittsuu", "yaku_chanta", "yaku_chiitoitsu",
	"yaku_toitoi", "yaku_sanankou", "yaku_sanshoku_doukou", "yaku_sankantsu",
	"yaku_honroutou", "yaku_shousangen", "yaku_honitsu", "yaku_junchan",
	"yaku_ryanpeikou", "yaku_chinitsu",
	"yaku_kokushi", "yaku_kokushi_13", "yaku_suuankou", "yaku_suuankou_tanki",
	"yaku_daisangen", "yaku_shousuushii", "yaku_daisuushii", "yaku_tsuuiisou",
	"yaku_chinroutou", "yaku_ryuuiisou", "yaku_chuuren", "yaku_chuuren_9",
	"yaku_suukantsu", "yaku_tenhou", "yaku_chiihou",
]

var matches_played: int = 0
var first_place_count: int = 0
var hands_won: int = 0
var best_hand_points: int = 0
var yaku_counts: Dictionary = {}

func _ready() -> void:
	load_stats()

func load_stats() -> void:
	if not FileAccess.file_exists(STATS_PATH):
		return
	var raw := FileAccess.get_file_as_string(STATS_PATH)
	var data = JSON.parse_string(raw)
	if typeof(data) != TYPE_DICTIONARY:
		return
	matches_played = int(data.get("matches_played", 0))
	first_place_count = int(data.get("first_place_count", 0))
	hands_won = int(data.get("hands_won", 0))
	best_hand_points = int(data.get("best_hand_points", 0))
	var yc = data.get("yaku_counts", {})
	if typeof(yc) == TYPE_DICTIONARY:
		yaku_counts = yc

func save_stats() -> void:
	var data := {
		"matches_played": matches_played,
		"first_place_count": first_place_count,
		"hands_won": hands_won,
		"best_hand_points": best_hand_points,
		"yaku_counts": yaku_counts,
	}
	var f := FileAccess.open(STATS_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(data, "  "))
		f.close()

func record_player_win(eval: Dictionary) -> void:
	hands_won += 1
	var pts := int(eval.get("total_win_points", 0))
	if pts > best_hand_points:
		best_hand_points = pts
	for y in eval.get("yaku", []):
		var k := str(y.get("key", ""))
		if k in ALL_YAKU_KEYS:
			yaku_counts[k] = int(yaku_counts.get(k, 0)) + 1
	save_stats()

func record_match_finish(player_rank_1_based: int, replay_log: Array) -> void:
	matches_played += 1
	if player_rank_1_based == 1:
		first_place_count += 1
	save_stats()
	_save_replay(replay_log)

func get_unlocked_yaku_count() -> int:
	var cnt := 0
	for k in ALL_YAKU_KEYS:
		if int(yaku_counts.get(k, 0)) > 0:
			cnt += 1
	return cnt

func _save_replay(replay_log: Array) -> void:
	if replay_log.is_empty():
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(REPLAY_DIR))
	var ts := Time.get_unix_time_from_system()
	var path := "%s/match_%d.json" % [REPLAY_DIR, int(ts)]
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"timestamp": ts, "events": replay_log}, "  "))
		f.close()
