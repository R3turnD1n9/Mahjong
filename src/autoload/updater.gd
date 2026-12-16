extends Node
## Boot-time hot-patch loader & runtime update manager.
## Registered FIRST in [autoload] and kept dependency-free so _init() can mount
## a verified resource pack before any other autoload loads scripts or data.

signal status_changed

const REPO := "xuda-ye-math/Mahjong"
const MANIFEST_URL := "https://github.com/xuda-ye-math/Mahjong/releases/latest/download/update.json"
const RELEASES_URL := "https://github.com/xuda-ye-math/Mahjong/releases/latest"
const DEFAULT_DIR := "user://updates"
const MAX_BOOT_ATTEMPTS := 3
const VERSION_RES_PATH := "res://data/version.json"

var base_version: String = "0.0.0"
var current_version: String = "0.0.0"
var patch_version: String = ""
var patch_active: bool = false
var status: String = "idle" ## idle | checking | up_to_date | available | downloading | ready | error | opened
var status_detail: String = ""
var last_error_kind: String = "" ## "" | "check" | "download"
var latest_manifest: Dictionary = {}

var _http: HTTPRequest
var _req_mode: String = "" ## "" | "manifest" | "release_fallback" | "download"
var _dir: String = DEFAULT_DIR
var _manifest_url: String = MANIFEST_URL
var _releases_url: String = RELEASES_URL
var _download_tmp: String = ""
var _download_final: String = ""

static func _strip_v(ver: String) -> String:
	var s := ver.strip_edges()
	if s.begins_with("v") or s.begins_with("V"):
		s = s.substr(1)
	var plus_idx := s.find("+")
	if plus_idx != -1:
		s = s.substr(0, plus_idx)
	var dash_idx := s.find("-")
	if dash_idx != -1:
		s = s.substr(0, dash_idx)
	return s

static func compare_versions(a: String, b: String) -> int:
	var pa := _strip_v(a).split(".")
	var pb := _strip_v(b).split(".")
	var n := maxi(pa.size(), pb.size())
	for i in range(n):
		var va: int = int(pa[i]) if i < pa.size() and pa[i].is_valid_int() else 0
		var vb: int = int(pb[i]) if i < pb.size() and pb[i].is_valid_int() else 0
		if va < vb:
			return -1
		if va > vb:
			return 1
	return 0

static func engine_version_string() -> String:
	var vi := Engine.get_version_info()
	return "%d.%d.%d" % [int(vi.get("major", 0)), int(vi.get("minor", 0)), int(vi.get("patch", 0))]

static func is_patch_compatible(manifest: Dictionary, base: String, engine: String) -> bool:
	var target_ver := str(manifest.get("version", "")).strip_edges()
	if target_ver == "" or compare_versions(target_ver, base) <= 0:
		return false
	var patch_val = manifest.get("patch", null)
	if typeof(patch_val) != TYPE_DICTIONARY:
		return false
	var patch: Dictionary = patch_val
	var url := str(patch.get("url", "")).strip_edges()
	var sha := str(patch.get("sha256", "")).strip_edges()
	if url == "" or sha == "":
		return false
	var req_engine := str(patch.get("engine", "")).strip_edges()
	if req_engine != "" and req_engine != engine:
		return false
	var bases = patch.get("base_versions", [])
	if typeof(bases) != TYPE_ARRAY:
		return false
	for b in bases:
		if str(b).strip_edges() == base:
			return true
	return false

static func read_version_file() -> String:
	if not FileAccess.file_exists(VERSION_RES_PATH):
		return "0.0.0"
	var txt := FileAccess.get_file_as_string(VERSION_RES_PATH)
	var parsed = JSON.parse_string(txt)
	if typeof(parsed) == TYPE_DICTIONARY:
		var ver := str((parsed as Dictionary).get("version", "")).strip_edges()
		if ver != "":
			return ver
	return "0.0.0"

func _init() -> void:
	var env_dir := OS.get_environment("NMP_UPDATE_DIR").strip_edges()
	_dir = env_dir if env_dir != "" else DEFAULT_DIR
	var env_url := OS.get_environment("NMP_UPDATE_MANIFEST_URL").strip_edges()
	_manifest_url = env_url if env_url != "" else MANIFEST_URL
	_ensure_dir(_dir)

	base_version = read_version_file()
	current_version = base_version

	var active_file := ""
	var state := _read_state()
	if not state.is_empty():
		var st_ver := str(state.get("version", "")).strip_edges()
		var st_file := str(state.get("file", "")).strip_edges()
		var st_base := str(state.get("base", "")).strip_edges()
		var st_eng := str(state.get("engine", "")).strip_edges()
		var attempts: int = int(state.get("boot_attempts", 0))
		var pck_path := _dir.path_join(st_file) if st_file != "" else ""
		var can_boot := (
			st_file != ""
			and FileAccess.file_exists(pck_path)
			and st_base == base_version
			and st_eng == engine_version_string()
			and compare_versions(st_ver, base_version) > 0
			and attempts < MAX_BOOT_ATTEMPTS
		)
		if can_boot:
			state["boot_attempts"] = attempts + 1
			_write_state(state)
			var mounted := ProjectSettings.load_resource_pack(ProjectSettings.globalize_path(pck_path), true)
			if mounted:
				patch_active = true
				patch_version = st_ver
				active_file = st_file
				var patched_ver := read_version_file()
				current_version = patched_ver if patched_ver != "0.0.0" else st_ver
			else:
				_remove_file(_state_path())
		else:
			_remove_file(_state_path())

	_cleanup_dir(active_file)

func _ready() -> void:
	_http = HTTPRequest.new()
	_http.use_threads = true
	add_child(_http)
	_http.request_completed.connect(_on_request_completed)

func mark_boot_ok() -> void:
	if not patch_active:
		return
	var state := _read_state()
	if state.is_empty():
		return
	if int(state.get("boot_attempts", 0)) != 0:
		state["boot_attempts"] = 0
		_write_state(state)

static func _is_loopback_url(url: String) -> bool:
	var s := url.strip_edges().to_lower()
	var scheme_idx := s.find("://")
	if scheme_idx != -1:
		s = s.substr(scheme_idx + 3)
	var slash_idx := s.find("/")
	if slash_idx != -1:
		s = s.substr(0, slash_idx)
	var at_idx := s.rfind("@")
	if at_idx != -1:
		s = s.substr(at_idx + 1)
	if s.begins_with("["):
		var close_idx := s.find("]")
		if close_idx != -1:
			s = s.substr(1, close_idx - 1)
	else:
		var colon_idx := s.rfind(":")
		if colon_idx != -1:
			s = s.substr(0, colon_idx)
	return s == "127.0.0.1" or s == "localhost" or s == "::1" or s == "0.0.0.0"

static func _parse_proxy_endpoint(raw: String, prefer_https: bool = true) -> Dictionary:
	var txt := raw.strip_edges()
	if txt == "":
		return {}
	var candidate := ""
	if ";" in txt or "=" in txt:
		var entries: Dictionary = {}
		for part in txt.split(";", false):
			var seg := part.strip_edges()
			var eq := seg.find("=")
			if eq != -1:
				var k := seg.substr(0, eq).strip_edges().to_lower()
				var v := seg.substr(eq + 1).strip_edges()
				if k != "" and v != "":
					entries[k] = v
			elif not entries.has("default"):
				entries["default"] = seg
		var order := ["https", "http", "default"] if prefer_https else ["http", "https", "default"]
		for k in order:
			if entries.has(k):
				candidate = str(entries[k])
				break
	else:
		candidate = txt
	candidate = candidate.strip_edges()
	if candidate == "" or candidate.to_lower().begins_with("socks"):
		return {}
	var scheme_idx := candidate.find("://")
	if scheme_idx != -1:
		var scheme := candidate.substr(0, scheme_idx).to_lower()
		if scheme.begins_with("socks"):
			return {}
		candidate = candidate.substr(scheme_idx + 3)
	var slash_idx := candidate.find("/")
	if slash_idx != -1:
		candidate = candidate.substr(0, slash_idx)
	var at_idx := candidate.rfind("@")
	if at_idx != -1:
		candidate = candidate.substr(at_idx + 1)
	var colon_idx := candidate.rfind(":")
	if colon_idx <= 0:
		return {}
	var host := candidate.substr(0, colon_idx).strip_edges()
	if host.begins_with("[") and host.ends_with("]"):
		host = host.substr(1, host.length() - 2)
	var port_str := candidate.substr(colon_idx + 1).strip_edges()
	if host == "" or not port_str.is_valid_int():
		return {}
	var port := int(port_str)
	if port <= 0 or port > 65535:
		return {}
	return {"host": host, "port": port}

static func _detect_system_proxy(prefer_https: bool = true) -> Dictionary:
	var env_keys := (
		["HTTPS_PROXY", "https_proxy", "HTTP_PROXY", "http_proxy", "ALL_PROXY", "all_proxy"]
		if prefer_https
		else ["HTTP_PROXY", "http_proxy", "HTTPS_PROXY", "https_proxy", "ALL_PROXY", "all_proxy"]
	)
	for k: String in env_keys:
		var val := OS.get_environment(k).strip_edges()
		if val != "":
			var ep := _parse_proxy_endpoint(val, prefer_https)
			if not ep.is_empty():
				return ep
	if OS.get_name() == "Windows":
		var out: Array = []
		var rc := OS.execute("reg.exe", [
			"query",
			"HKCU\\Software\\Microsoft\\Windows\\CurrentVersion\\Internet Settings",
		], out, false)
		if rc == OK and not out.is_empty():
			var reg_txt := str(out[0])
			var enabled := false
			var server_raw := ""
			for line in reg_txt.split("\n"):
				var s := line.strip_edges()
				if s.begins_with("ProxyEnable"):
					enabled = s.ends_with("0x1") or s.ends_with(" 1") or s.ends_with("\t1")
				elif s.begins_with("ProxyServer"):
					var parts := s.split("REG_SZ", false, 1)
					if parts.size() == 2:
						server_raw = parts[1].strip_edges()
			if enabled and server_raw != "":
				return _parse_proxy_endpoint(server_raw, prefer_https)
	return {}

static func _format_http_result(result: int) -> String:
	match result:
		HTTPRequest.RESULT_TIMEOUT:
			return "timeout (err 13)"
		HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR:
			return "TLS error (err 5)"
		HTTPRequest.RESULT_CANT_CONNECT:
			return "cant connect (err 2)"
		HTTPRequest.RESULT_CANT_RESOLVE:
			return "DNS error (err 3)"
		HTTPRequest.RESULT_CONNECTION_ERROR:
			return "connection error (err 4)"
		_:
			return "network %d" % result

func _apply_proxy_for_url(url: String) -> void:
	if _http == null:
		return
	if _is_loopback_url(url):
		_http.set_http_proxy("", -1)
		_http.set_https_proxy("", -1)
		return
	var ep := _detect_system_proxy(url.begins_with("https://"))
	if ep.is_empty():
		_http.set_http_proxy("", -1)
		_http.set_https_proxy("", -1)
	else:
		var host := str(ep["host"])
		var port := int(ep["port"])
		_http.set_http_proxy(host, port)
		_http.set_https_proxy(host, port)

func check_for_updates() -> void:
	if status == "checking" or status == "downloading":
		return
	if _http == null:
		return
	status = "checking"
	status_detail = ""
	last_error_kind = ""
	status_changed.emit()

	_apply_proxy_for_url(_manifest_url)
	_req_mode = "manifest"
	_http.timeout = 20.0
	_http.max_redirects = 8
	_http.download_file = ""
	var err := _http.request(_manifest_url, PackedStringArray(["User-Agent: NeonMahjongParlor/" + current_version]))
	if err != OK:
		_req_mode = ""
		status = "error"
		last_error_kind = "check"
		status_detail = "req %d" % err
		status_changed.emit()

func can_hot_patch() -> bool:
	return is_patch_compatible(latest_manifest, base_version, engine_version_string())

func start_update() -> void:
	if status != "available":
		return
	if can_hot_patch():
		if _http == null:
			return
		var ver := _strip_v(str(latest_manifest.get("version", "")))
		var patch: Dictionary = latest_manifest["patch"]
		var patch_url := str(patch.get("url", "")).strip_edges()
		_ensure_dir(_dir)
		_download_final = _dir.path_join("patch_%s.pck" % ver)
		_download_tmp = _download_final + ".part"
		_remove_file(_download_tmp)

		status = "downloading"
		status_detail = ""
		last_error_kind = ""
		status_changed.emit()

		_apply_proxy_for_url(patch_url)
		_req_mode = "download"
		_http.timeout = 0.0
		_http.max_redirects = 8
		_http.download_file = _download_tmp
		var err := _http.request(patch_url, PackedStringArray(["User-Agent: NeonMahjongParlor/" + current_version]))
		if err != OK:
			_req_mode = ""
			_http.download_file = ""
			_remove_file(_download_tmp)
			status = "error"
			last_error_kind = "download"
			status_detail = "req %d" % err
			status_changed.emit()
	else:
		var target_url := RELEASES_URL
		var full_val = latest_manifest.get("full", null)
		if typeof(full_val) == TYPE_DICTIONARY:
			var u := str((full_val as Dictionary).get("url", "")).strip_edges()
			if u != "":
				target_url = u
		OS.shell_open(target_url)
		status = "opened"
		status_detail = target_url
		last_error_kind = ""
		status_changed.emit()

func get_progress() -> float:
	if _http == null or status != "downloading":
		return 0.0
	var total := _http.get_body_size()
	if total <= 0:
		return 0.0
	return clampf(float(_http.get_downloaded_bytes()) / float(total), 0.0, 1.0)

func restart_to_apply() -> void:
	OS.set_restart_on_exit(true, OS.get_cmdline_args())
	get_tree().quit()

func get_release_notes(locale: String) -> String:
	var notes_val = latest_manifest.get("notes", null)
	if typeof(notes_val) == TYPE_STRING:
		return str(notes_val).strip_edges()
	if typeof(notes_val) != TYPE_DICTIONARY:
		return ""
	var notes: Dictionary = notes_val
	for k: String in [locale, "zh_CN", "en"]:
		if notes.has(k) and str(notes[k]).strip_edges() != "":
			return str(notes[k]).strip_edges()
	for k in notes.keys():
		var v := str(notes[k]).strip_edges()
		if v != "":
			return v
	return ""

func set_overrides_for_test(dir: String, manifest_url: String, releases_url: String = "") -> void:
	_cancel_inflight()
	_dir = dir if dir != "" else DEFAULT_DIR
	_manifest_url = manifest_url if manifest_url != "" else MANIFEST_URL
	_releases_url = releases_url if releases_url != "" else RELEASES_URL
	_ensure_dir(_dir)
	status = "idle"
	status_detail = ""
	last_error_kind = ""
	latest_manifest = {}
	status_changed.emit()

func clear_test_overrides() -> void:
	_cancel_inflight()
	var env_dir := OS.get_environment("NMP_UPDATE_DIR").strip_edges()
	_dir = env_dir if env_dir != "" else DEFAULT_DIR
	var env_url := OS.get_environment("NMP_UPDATE_MANIFEST_URL").strip_edges()
	_manifest_url = env_url if env_url != "" else MANIFEST_URL
	_releases_url = RELEASES_URL
	status = "idle"
	status_detail = ""
	last_error_kind = ""
	latest_manifest = {}
	status_changed.emit()

func _cancel_inflight() -> void:
	_req_mode = ""
	if _http != null:
		_http.cancel_request()
		_http.max_redirects = 8
		_http.download_file = ""
	_remove_file(_download_tmp)

static func extract_release_tag(headers: PackedStringArray, body: PackedByteArray, fallback_url: String = RELEASES_URL) -> Dictionary:
	var rx := RegEx.new()
	rx.compile("/releases/tag/([vV]?[0-9]+(?:\\.[0-9]+)*)")
	for h in headers:
		var hs := str(h)
		if hs.to_lower().begins_with("location:"):
			var loc := hs.substr(9).strip_edges()
			var m := rx.search(loc)
			if m != null:
				var ver := _strip_v(m.get_string(1))
				if ver != "":
					var full_u := loc
					if not full_u.begins_with("http"):
						full_u = RELEASES_URL
					return {"version": ver, "url": full_u}
	if not body.is_empty():
		var html := body.get_string_from_utf8()
		var m := rx.search(html)
		if m != null:
			var ver := _strip_v(m.get_string(1))
			if ver != "":
				var tag_url := fallback_url if fallback_url != "" else RELEASES_URL
				if tag_url.ends_with("/latest"):
					tag_url = tag_url.substr(0, tag_url.length() - 7) + "/tag/" + m.get_string(1)
				return {"version": ver, "url": tag_url}
	return {}

func _on_request_completed(result: int, response_code: int, headers: PackedStringArray, body: PackedByteArray) -> void:
	var mode := _req_mode
	_req_mode = ""
	if _http != null:
		_http.max_redirects = 8
		_http.download_file = ""

	if mode == "manifest":
		_handle_manifest_response(result, response_code, body)
	elif mode == "release_fallback":
		_handle_release_fallback_response(result, response_code, headers, body)
	elif mode == "download":
		_handle_download_response(result, response_code)

func _start_release_tag_fallback() -> void:
	if _http == null or _releases_url == "":
		status = "error"
		last_error_kind = "check"
		status_detail = "HTTP 404"
		status_changed.emit()
		return
	_apply_proxy_for_url(_releases_url)
	_req_mode = "release_fallback"
	_http.timeout = 20.0
	_http.max_redirects = 0
	_http.download_file = ""
	var err := _http.request(_releases_url, PackedStringArray(["User-Agent: NeonMahjongParlor/" + current_version]))
	if err != OK:
		_req_mode = ""
		_http.max_redirects = 8
		status = "error"
		last_error_kind = "check"
		status_detail = "HTTP 404"
		status_changed.emit()

func _handle_manifest_response(result: int, response_code: int, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS:
		status = "error"
		last_error_kind = "check"
		status_detail = _format_http_result(result)
		status_changed.emit()
		return
	if response_code == 404:
		_start_release_tag_fallback()
		return
	if response_code != 200:
		status = "error"
		last_error_kind = "check"
		status_detail = "HTTP %d" % response_code
		status_changed.emit()
		return
	var parsed = JSON.parse_string(body.get_string_from_utf8())
	if typeof(parsed) != TYPE_DICTIONARY:
		status = "error"
		last_error_kind = "check"
		status_detail = "bad manifest"
		status_changed.emit()
		return
	var mf: Dictionary = parsed
	var remote_ver := str(mf.get("version", "")).strip_edges()
	if remote_ver == "":
		status = "error"
		last_error_kind = "check"
		status_detail = "bad manifest"
		status_changed.emit()
		return
	latest_manifest = mf
	last_error_kind = ""
	if compare_versions(remote_ver, current_version) > 0:
		status = "available"
		status_detail = _strip_v(remote_ver)
	else:
		status = "up_to_date"
		status_detail = _strip_v(current_version)
	status_changed.emit()

func _handle_release_fallback_response(result: int, response_code: int, headers: PackedStringArray, body: PackedByteArray) -> void:
	var res_ok := (result == HTTPRequest.RESULT_SUCCESS or result == HTTPRequest.RESULT_REDIRECT_LIMIT_REACHED)
	if not res_ok or not (response_code in [200, 301, 302, 303, 307, 308]):
		status = "error"
		last_error_kind = "check"
		status_detail = "HTTP %d" % response_code if res_ok else _format_http_result(result)
		status_changed.emit()
		return
	var info := extract_release_tag(headers, body, _releases_url)
	var remote_ver := str(info.get("version", "")).strip_edges()
	if remote_ver == "":
		status = "error"
		last_error_kind = "check"
		status_detail = "HTTP 404"
		status_changed.emit()
		return
	latest_manifest = {
		"version": remote_ver,
		"full": {"url": str(info.get("url", RELEASES_URL))},
	}
	last_error_kind = ""
	if compare_versions(remote_ver, current_version) > 0:
		status = "available"
		status_detail = _strip_v(remote_ver)
	else:
		status = "up_to_date"
		status_detail = _strip_v(current_version)
	status_changed.emit()

func _handle_download_response(result: int, response_code: int) -> void:
	if result != HTTPRequest.RESULT_SUCCESS:
		_remove_file(_download_tmp)
		status = "error"
		last_error_kind = "download"
		status_detail = _format_http_result(result)
		status_changed.emit()
		return
	if response_code != 200:
		_remove_file(_download_tmp)
		status = "error"
		last_error_kind = "download"
		status_detail = "HTTP %d" % response_code
		status_changed.emit()
		return
	if not FileAccess.file_exists(_download_tmp):
		status = "error"
		last_error_kind = "download"
		status_detail = "missing file"
		status_changed.emit()
		return

	var patch: Dictionary = latest_manifest.get("patch", {})
	var expected_size: int = int(patch.get("size", 0))
	if expected_size > 0:
		var rf := FileAccess.open(_download_tmp, FileAccess.READ)
		var actual_size: int = rf.get_length() if rf != null else -1
		if rf != null:
			rf.close()
		if actual_size != expected_size:
			_remove_file(_download_tmp)
			status = "error"
			last_error_kind = "download"
			status_detail = "size mismatch"
			status_changed.emit()
			return

	var expected_sha := str(patch.get("sha256", "")).strip_edges().to_lower()
	var actual_sha := FileAccess.get_sha256(_download_tmp).to_lower()
	if expected_sha == "" or actual_sha != expected_sha:
		_remove_file(_download_tmp)
		status = "error"
		last_error_kind = "download"
		status_detail = "sha256 mismatch"
		status_changed.emit()
		return

	_remove_file(_download_final)
	var rerr := DirAccess.rename_absolute(ProjectSettings.globalize_path(_download_tmp), ProjectSettings.globalize_path(_download_final))
	if rerr != OK:
		_remove_file(_download_tmp)
		status = "error"
		last_error_kind = "download"
		status_detail = "rename %d" % rerr
		status_changed.emit()
		return

	var ver := _strip_v(str(latest_manifest.get("version", "")))
	var state := {
		"version": ver,
		"file": _download_final.get_file(),
		"sha256": actual_sha,
		"base": base_version,
		"engine": engine_version_string(),
		"boot_attempts": 0,
	}
	if not _write_state(state):
		status = "error"
		last_error_kind = "download"
		status_detail = "state write failed"
		status_changed.emit()
		return

	status = "ready"
	status_detail = ver
	last_error_kind = ""
	status_changed.emit()

func _state_path() -> String:
	return _dir.path_join("state.json")

func _ensure_dir(path: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path))

func _read_state() -> Dictionary:
	var sp := _state_path()
	if not FileAccess.file_exists(sp):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(sp))
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}

func _write_state(state: Dictionary) -> bool:
	_ensure_dir(_dir)
	var f := FileAccess.open(_state_path(), FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(state, "\t") + "\n")
	f.close()
	return true

func _remove_file(path: String) -> void:
	if path != "" and FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func _cleanup_dir(keep_file: String) -> void:
	var d := DirAccess.open(_dir)
	if d == null:
		return
	d.list_dir_begin()
	var fn := d.get_next()
	while fn != "":
		if not d.current_is_dir():
			if (fn.ends_with(".pck") or fn.ends_with(".part")) and fn != keep_file:
				_remove_file(_dir.path_join(fn))
		fn = d.get_next()
	d.list_dir_end()
