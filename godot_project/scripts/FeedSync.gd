extends Node
class_name FeedSync

signal episodes_loaded(episodes: Array)

# Replace agenttestedlab once you create your repo
const REMOTE_FEED_URL := "https://agenttestedlab.github.io/agent-tested-lab/episodes.json"
const CACHE_PATH := "user://episodes_cache.json"
const BUNDLED_PATH := "res://data/episodes.json"

var http: HTTPRequest

func _ready() -> void:
	http = HTTPRequest.new()
	add_child(http)
	http.request_completed.connect(_on_request_completed)

func load_initial_episodes() -> Array:
	if FileAccess.file_exists(CACHE_PATH):
		var cached := _read_json(CACHE_PATH)
		if cached.size() > 0:
			return cached
	return _read_json(BUNDLED_PATH)

func sync_from_github_pages() -> void:
	if "agenttestedlab" in REMOTE_FEED_URL:
		return
	http.request(REMOTE_FEED_URL)

func _on_request_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		return
	var text := body.get_string_from_utf8()
	var parsed = JSON.parse_string(text)
	if typeof(parsed) == TYPE_DICTIONARY and parsed.has("episodes"):
		var clean := sanitize_episodes(parsed["episodes"])
		if clean.is_empty():
			return
		parsed["episodes"] = clean
		text = JSON.stringify(parsed)
		var f := FileAccess.open(CACHE_PATH, FileAccess.WRITE)
		if f:
			f.store_string(text)
			f.close()
		emit_signal("episodes_loaded", clean)

func _read_json(path: String) -> Array:
	if not FileAccess.file_exists(path):
		return []
	var text := FileAccess.get_file_as_string(path)
	var parsed = JSON.parse_string(text)
	if typeof(parsed) == TYPE_DICTIONARY and parsed.has("episodes"):
		return sanitize_episodes(parsed["episodes"])
	return []

# Remote feed JSON is untrusted: keep only well-formed episodes and never let
# a feed point the Watch button anywhere except YouTube.
static func is_safe_youtube_url(url: String) -> bool:
	var u := url.strip_edges().to_lower()
	return u.begins_with("https://www.youtube.com/") or u.begins_with("https://youtube.com/") or u.begins_with("https://youtu.be/")

static func sanitize_episodes(raw: Variant) -> Array:
	var out: Array = []
	if typeof(raw) != TYPE_ARRAY:
		return out
	for ep in raw:
		if typeof(ep) != TYPE_DICTIONARY:
			continue
		var choices: Array = ep.get("choices", [])
		if choices.size() != 2:
			continue
		var ci := int(ep.get("correct_index", -1))
		if ci != 0 and ci != 1:
			continue
		if str(ep.get("id", "")).is_empty() or str(ep.get("title", "")).is_empty():
			continue
		var clean: Dictionary = ep.duplicate()
		if not is_safe_youtube_url(str(clean.get("video_url", ""))):
			clean["video_url"] = "https://youtube.com/@agenttestedlab"
		out.append(clean)
	return out
