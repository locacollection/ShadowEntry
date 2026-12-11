extends Node

# The loader is built into the APK. Packs are mounted before the main scene loads.
const ROOT := "user://shadow_ota/"
const BASE_INFO := "res://build_info.json"
const ABI := 1
const ENGINE := "4.7.2"
const LIMIT := 256 * 1024 * 1024
# Bounded archive and unpacked PCK, not an unlimited download.
const API := "https://api.github.com/repos/locacollection/ShadowEntry"
const ARTIFACT := "ShadowEntry-OTA-v1"

var base_run: int = 0
var current_run: int = 0
var current_commit: String = "local"
var trial: Dictionary = {}
var token: String = ""
var busy := false
var panel: PanelContainer
var badge_button: Button
var message: Label
var token_input: LineEdit
var progress: ProgressBar
var download_request: HTTPRequest
var restart_button: Button
var restart_requested := false

func _init() -> void:
	var info := _read_json(BASE_INFO)
	base_run = int(info.get("run", 0))
	current_run = base_run
	current_commit = str(info.get("commit", "local"))
	if not OS.has_feature("android") or OS.has_feature("editor"):
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ROOT))
	if FileAccess.file_exists(ROOT + "trial.flag"):
		# The previous trial did not complete startup. Keep last known working pack.
		_remove("pending.json")
		_remove("trial.flag")
	var pending := _read_json(ROOT + "pending.json")
	if _valid_pack(pending, base_run):
		if _write_text(ROOT + "trial.flag", "trial"):
			if ProjectSettings.load_resource_pack(_pack_path(int(pending["run"])), true):
				trial = pending
				_set_current(pending)
				return
			_remove("trial.flag")
		_remove("pending.json")
	var active := _read_json(ROOT + "active.json")
	if _valid_pack(active, base_run):
		if ProjectSettings.load_resource_pack(_pack_path(int(active["run"])), true):
			_set_current(active)

func _ready() -> void:
	if not OS.has_feature("android") or OS.has_feature("editor"):
		return
	_build_ui()
	if not trial.is_empty():
		await get_tree().create_timer(3.0).timeout
		if _write_json_atomic("active.json", trial):
			_remove("pending.json")
			_remove("trial.flag")
			trial.clear()
			_show("Update loaded. Verify gameplay on device.")
		else:
			_show("Could not confirm update. Previous build retained on restart.")
		_refresh_restart_button()
	token = _load_saved_token()
	token_input.text = token
	if not token.is_empty():
		await _check(false)

func _set_current(info: Dictionary) -> void:
	current_run = int(info["run"])
	current_commit = str(info["commit"])

func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var value = JSON.parse_string(FileAccess.get_file_as_string(path))
	return value if value is Dictionary else {}

func _write_text(path: String, contents: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(contents)
	file.close()
	return true

func _load_saved_token(path: String = ROOT + "token.txt") -> String:
	return FileAccess.get_file_as_string(path).strip_edges() if FileAccess.file_exists(path) else ""


func _save_access_token(value: String, path: String = ROOT + "token.txt") -> bool:
	var cleaned := value.strip_edges()
	if cleaned.is_empty():
		return false
	var tmp := path + ".tmp"
	if not _write_text(tmp, cleaned):
		return false
	var result := DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(path))
	if result != OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
	return result == OK


func _forget_saved_token(path: String = ROOT + "token.txt") -> bool:
	for candidate in [path, path + ".tmp"]:
		if FileAccess.file_exists(candidate):
			if DirAccess.remove_absolute(ProjectSettings.globalize_path(candidate)) != OK:
				return false
	return true


func _write_json_atomic(name: String, value: Dictionary) -> bool:
	var tmp := ROOT + name + ".tmp"
	if not _write_text(tmp, JSON.stringify(value)):
		return false
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(ROOT + name)) == OK

func _remove(name: String) -> void:
	if FileAccess.file_exists(ROOT + name):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ROOT + name))

func _pack_path(run: int) -> String:
	return ROOT + "pack_%d.pck" % run

func _hex(value: String, length: int) -> bool:
	if value.length() != length:
		return false
	for ch in value:
		if not ch in "0123456789abcdef":
			return false
	return true

func _valid_meta(info: Dictionary, newer_than: int) -> bool:
	if int(info.get("abi", -1)) != ABI or str(info.get("engine", "")) != ENGINE:
		return false
	return int(info.get("run", 0)) > newer_than and _hex(str(info.get("commit", "")), 40) and _hex(str(info.get("sha256", "")), 64)

func _valid_pack(info: Dictionary, newer_than: int) -> bool:
	if not _valid_meta(info, newer_than):
		return false
	var path := _pack_path(int(info["run"]))
	if not FileAccess.file_exists(path):
		return false
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false
	var length := file.get_length()
	file.close()
	return length > 0 and length <= LIMIT and FileAccess.get_sha256(path) == str(info["sha256"])

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	badge_button = Button.new()
	badge_button.text = _version_text()
	badge_button.position = Vector2(12, 67)
	badge_button.pressed.connect(func(): panel.visible = not panel.visible)
	layer.add_child(badge_button)
	panel = PanelContainer.new()
	panel.position = Vector2(12, 115)
	panel.custom_minimum_size = Vector2(440, 0)
	layer.add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	var heading := Label.new()
	heading.text = "DEVELOPER UPDATES"
	box.add_child(heading)
	token_input = LineEdit.new()
	token_input.secret = true
	token_input.placeholder_text = "Private GitHub read-only token"
	box.add_child(token_input)
	var storage_notice := Label.new()
	storage_notice.text = "Token is saved automatically on this device (app-private, not encrypted)."
	storage_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	storage_notice.custom_minimum_size.x = 425
	box.add_child(storage_notice)
	var save := Button.new()
	save.text = "Save access token"
	save.pressed.connect(_save_entered_token)
	box.add_child(save)
	token_input.text_submitted.connect(func(_value: String): _save_entered_token())
	var check := Button.new()
	check.text = "Check and download update"
	check.pressed.connect(_manual_check)
	box.add_child(check)
	restart_button = Button.new()
	restart_button.text = "Force Restart"
	restart_button.tooltip_text = "Relaunch the game and activate any staged update. Unsaved mission plans will be lost."
	restart_button.custom_minimum_size.y = 46
	restart_button.pressed.connect(_force_restart)
	box.add_child(restart_button)
	_refresh_restart_button()
	var forget := Button.new()
	forget.text = "Forget access token"
	forget.pressed.connect(_forget)
	box.add_child(forget)
	var reset := Button.new()
	reset.text = "Use APK base version (restart)"
	reset.pressed.connect(_reset)
	box.add_child(reset)
	progress = ProgressBar.new()
	progress.custom_minimum_size.y = 18
	progress.visible = false
	box.add_child(progress)
	message = Label.new()
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message.custom_minimum_size.x = 425
	message.text = "Private development channel. Enter an Actions read-only token."
	box.add_child(message)
	var close := Button.new()
	close.text = "Close"
	close.pressed.connect(func(): panel.hide())
	box.add_child(close)
	panel.hide()

func _restart_allowed() -> bool:
	return not busy and not restart_requested and trial.is_empty()


func _refresh_restart_button() -> void:
	if is_instance_valid(restart_button):
		restart_button.disabled = not _restart_allowed()


func _restart_failed() -> void:
	restart_requested = false
	_refresh_restart_button()
	_show("Automatic restart unavailable. Close and reopen the game manually; downloaded update is retained.")


func _force_restart() -> void:
	if not _restart_allowed():
		return
	# Android does not implement OS.set_restart_on_exit. Use the exported
	# GodotActivity host callback, which performs full process rebirth.
	# Never delete active/pending metadata or reload only the main scene.
	if not OS.has_feature("android") or OS.has_feature("editor") or not Engine.has_singleton("AndroidRuntime"):
		_restart_failed()
		return
	var runtime = Engine.get_singleton("AndroidRuntime")
	var activity = runtime.getActivity()
	if activity == null:
		_restart_failed()
		return
	var instance = activity.getGodot()
	if instance == null:
		_restart_failed()
		return
	restart_requested = true
	_refresh_restart_button()
	_show("Restarting game...")
	# GodotActivity posts this callback onto the Android UI thread and
	# verifies the current Godot instance before requesting process rebirth.
	activity.onGodotRestartRequested(instance)
	# If the host declines to restart, restore the controls rather than
	# leaving the menu permanently locked. Successful rebirth ends this process.
	await get_tree().create_timer(4.0, true).timeout
	if restart_requested:
		_restart_failed()


func _version_text() -> String:
	return "DEV #%d  %s" % [current_run, current_commit.left(7)]

func _show(value: String) -> void:
	if message != null:
		message.text = value

func _forget() -> void:
	if busy or restart_requested:
		return
	if not _forget_saved_token():
		_show("Could not remove saved token. Try again.")
		return
	token = ""
	token_input.clear()
	_show("Token forgotten.")

func _reset() -> void:
	if busy or restart_requested:
		return
	_remove("active.json")
	_remove("pending.json")
	_remove("trial.flag")
	_show("Base version selected. Close and reopen the game.")

func _save_entered_token() -> bool:
	if busy or restart_requested:
		return false
	var entered := token_input.text.strip_edges()
	if entered.is_empty():
		_show("Enter a read-only GitHub token.")
		return false
	if not _save_access_token(entered):
		_show("Could not save token. Check device storage and try again.")
		return false
	token = entered
	token_input.text = token
	_show("Token saved. It will load automatically on restart.")
	return true


func _manual_check() -> void:
	if busy or restart_requested:
		return
	if not _save_entered_token():
		return
	await _check(true)

func _process(_delta: float) -> void:
	if is_instance_valid(download_request) and progress != null:
		var total := download_request.get_body_size()
		if total > 0:
			progress.value = 100.0 * float(download_request.get_downloaded_bytes()) / float(total)

func _request(url: String, authorized: bool, path: String = "") -> Array:
	var http := HTTPRequest.new()
	http.max_redirects = 0
	http.timeout = 600.0 if not path.is_empty() else 25.0
	http.body_size_limit = LIMIT if not path.is_empty() else 1024 * 1024
	http.use_threads = true
	var headers := PackedStringArray(["Accept: application/vnd.github+json", "X-GitHub-Api-Version: 2022-11-28"]) if authorized else PackedStringArray()
	if authorized:
		if not url.begins_with(API + "/"):
			http.free()
			return []
		headers.append("Authorization: Bearer " + token)
	if not path.is_empty():
		http.download_file = path
		download_request = http
		progress.value = 0
		progress.show()
	add_child(http)
	if http.request(url, headers) != OK:
		http.queue_free()
		download_request = null
		progress.hide()
		return []
	var result: Array = await http.request_completed
	download_request = null
	http.queue_free()
	progress.hide()
	return result

func _json_response(result: Array) -> Dictionary:
	if result.size() != 4 or result[0] != HTTPRequest.RESULT_SUCCESS or result[1] != 200:
		return {}
	var data = JSON.parse_string(result[3].get_string_from_utf8())
	return data if data is Dictionary else {}

func _finish(value: String) -> void:
	busy = false
	_refresh_restart_button()
	_show(value)

func _artifact_size_allowed(size: int) -> bool:
	return size > 0 and size <= LIMIT

func _check(install: bool) -> void:
	if busy or restart_requested or token.is_empty():
		return
	busy = true
	_refresh_restart_button()
	_show("Checking private GitHub channel...")
	var listing := _json_response(await _request(API + "/actions/artifacts?name=" + ARTIFACT + "&per_page=20", true))
	if not listing.has("artifacts"):
		_finish("Cannot access updates. Check token permissions or network.")
		return
	var best: Dictionary = {}
	var best_run := current_run
	var oversized_run := 0
	var oversized_size := 0
	for candidate in listing["artifacts"]:
		if not candidate is Dictionary or candidate.get("expired", true) or candidate.get("name", "") != ARTIFACT:
			continue
		var workflow: Dictionary = candidate.get("workflow_run", {})
		if workflow.get("head_branch", "") != "main":
			continue
		var run := _json_response(await _request(API + "/actions/runs/" + str(int(workflow.get("id", 0))), true))
		if run.get("name", "") != "Godot CI" or run.get("conclusion", "") != "success" or run.get("head_branch", "") != "main":
			continue
		if run.get("head_sha", "") != workflow.get("head_sha", ""):
			continue
		var number := int(run.get("run_number", 0))
		if number <= best_run:
			continue
		var digest := str(candidate.get("digest", ""))
		var size := int(candidate.get("size_in_bytes", 0))
		if not digest.begins_with("sha256:") or not _hex(digest.substr(7), 64) or size <= 0:
			continue
		if not _artifact_size_allowed(size):
			if number > oversized_run:
				oversized_run = number
				oversized_size = size
			continue
		best_run = number
		best = {"id": int(candidate["id"]), "run": number, "commit": str(run["head_sha"]), "digest": digest.substr(7)}
	if oversized_run > best_run:
		_finish("Update #%d is %.1f MiB, above this APK's %d MiB limit. Install a newer signed APK." % [oversized_run, float(oversized_size) / 1048576.0, LIMIT / 1048576])
		return
	if best.is_empty():
		_finish("No newer verified compatible-channel build found.")
		return
	badge_button.text = _version_text() + "  • UPDATE"
	if not install:
		_finish("Update #%d available. Open developer updates to download." % best_run)
		return
	_show("Downloading build #%d..." % best_run)
	var redirect := await _request(API + "/actions/artifacts/" + str(best["id"]) + "/zip", true)
	var url := ""
	if redirect.size() == 4 and int(redirect[1]) in [301, 302, 303, 307, 308]:
		for header in redirect[2]:
			if header.to_lower().begins_with("location:"):
				url = header.substr(9).strip_edges()
	if not url.begins_with("https://"):
		_finish("Download URL unavailable.")
		return
	# Never forward the GitHub token to the signed storage URL.
	var zip_path := ROOT + "download.zip"
	var result := await _request(url, false, zip_path)
	if result.size() != 4 or result[0] != HTTPRequest.RESULT_SUCCESS or result[1] != 200:
		_remove("download.zip")
		_finish("Download interrupted.")
		return
	if FileAccess.get_sha256(zip_path) != str(best["digest"]):
		_remove("download.zip")
		_finish("Artifact integrity verification failed.")
		return
	var zip := ZIPReader.new()
	if zip.open(zip_path) != OK:
		_remove("download.zip")
		_finish("Invalid archive.")
		return
	if not zip.file_exists("manifest.json") or not zip.file_exists("update.pck"):
		zip.close()
		_remove("download.zip")
		_finish("Update package is incomplete.")
		return
	var parsed = JSON.parse_string(zip.read_file("manifest.json").get_string_from_utf8())
	if not parsed is Dictionary:
		zip.close()
		_remove("download.zip")
		_finish("Invalid manifest.")
		return
	var meta: Dictionary = parsed
	if not _valid_meta(meta, current_run) or int(meta["run"]) != best_run or str(meta["commit"]) != str(best["commit"]):
		zip.close()
		_remove("download.zip")
		_finish("Update is incompatible with this APK.")
		return
	var bytes := zip.read_file("update.pck")
	zip.close()
	_remove("download.zip")
	if bytes.is_empty() or bytes.size() > LIMIT:
		_finish("Unpacked update exceeds the supported size or is empty. Install a newer signed APK if required.")
		return
	var path := _pack_path(best_run)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_finish("Not enough storage or pack cannot be written.")
		return
	file.store_buffer(bytes)
	file.close()
	if not _valid_pack(meta, current_run) or not _write_json_atomic("pending.json", meta):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		_finish("Pack validation or staging failed.")
		return
	_finish("Update #%d verified. Tap Force Restart to activate." % best_run)
