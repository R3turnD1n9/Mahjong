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

func record_match_finish(player_rank_1_based: int, replay_log: Array, meta: Dictionary = {}) -> void:
	matches_played += 1
	if player_rank_1_based == 1:
		first_place_count += 1
	save_stats()
	_save_replay(replay_log, meta)

func get_unlocked_yaku_count() -> int:
	var cnt := 0
	for k in ALL_YAKU_KEYS:
		if int(yaku_counts.get(k, 0)) > 0:
			cnt += 1
	return cnt

func save_match_replay(match_id: int, meta: Dictionary, replay_log: Array) -> void:
	if replay_log.is_empty():
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(REPLAY_DIR))
	var path := "%s/match_%d.json" % [REPLAY_DIR, match_id]
	var payload := {
		"timestamp": match_id,
		"match_mode": str(meta.get("match_mode", "4p_east")),
		"player_count": int(meta.get("player_count", 4)),
		"chars": meta.get("chars", []),
		"events": replay_log,
	}
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(payload, "  "))
		f.close()

func _save_replay(replay_log: Array, meta: Dictionary = {}) -> void:
	if replay_log.is_empty():
		return
	var ts := int(Time.get_unix_time_from_system())
	save_match_replay(ts, meta, replay_log)

func list_replays() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var abs_dir := ProjectSettings.globalize_path(REPLAY_DIR)
	if not DirAccess.dir_exists_absolute(abs_dir):
		return out
	var dir := DirAccess.open(abs_dir)
	if dir == null:
		return out
	dir.list_dir_begin()
	var fname := dir.get_next()
	while fname != "":
		if not dir.current_is_dir() and fname.ends_with(".json"):
			var fpath := "%s/%s" % [abs_dir, fname]
			var data = JSON.parse_string(FileAccess.get_file_as_string(fpath))
			if typeof(data) == TYPE_DICTIONARY and typeof(data.get("events", null)) == TYPE_ARRAY:
				var evs: Array = data["events"]
				var r_cnt := 0
				for ev in evs:
					if str(ev.get("event", "")) == "round_start":
						r_cnt += 1
				if r_cnt > 0:
					out.append({
						"path": fpath,
						"filename": fname,
						"timestamp": int(data.get("timestamp", 0)),
						"match_mode": str(data.get("match_mode", "4p_east")),
						"player_count": int(data.get("player_count", 4)),
						"chars": data.get("chars", []),
						"round_count": r_cnt,
						"event_count": evs.size(),
					})
		fname = dir.get_next()
	dir.list_dir_end()
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["timestamp"]) > int(b["timestamp"])
	)
	if out.size() > 30:
		out.resize(30)
	return out

func load_replay(fpath: String) -> Dictionary:
	if not FileAccess.file_exists(fpath):
		return {}
	var data = JSON.parse_string(FileAccess.get_file_as_string(fpath))
	if typeof(data) != TYPE_DICTIONARY:
		return {}
	return data

func delete_replay(fpath: String) -> bool:
	var abs_dir := ProjectSettings.globalize_path(REPLAY_DIR).simplify_path()
	var abs_path := ProjectSettings.globalize_path(fpath).simplify_path()
	if not abs_path.begins_with(abs_dir + "/") or not abs_path.ends_with(".json"):
		return false
	if not FileAccess.file_exists(abs_path):
		return false
	return DirAccess.remove_absolute(abs_path) == OK

func delete_all_replays() -> int:
	var abs_dir := ProjectSettings.globalize_path(REPLAY_DIR)
	if not DirAccess.dir_exists_absolute(abs_dir):
		return 0
	var dir := DirAccess.open(abs_dir)
	if dir == null:
		return 0
	var to_remove: Array[String] = []
	dir.list_dir_begin()
	var fname := dir.get_next()
	while fname != "":
		if not dir.current_is_dir() and fname.ends_with(".json"):
			to_remove.append("%s/%s" % [abs_dir, fname])
		fname = dir.get_next()
	dir.list_dir_end()
	var removed := 0
	for p in to_remove:
		if DirAccess.remove_absolute(p) == OK:
			removed += 1
	return removed
