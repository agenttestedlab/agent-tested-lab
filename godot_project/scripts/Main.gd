extends Control

const SAVE_PATH := "user://atl_save.json"

var FeedSyncScript = preload("res://scripts/FeedSync.gd")
var AdManagerScript = preload("res://scripts/AdManager.gd")
var BillingManagerScript = preload("res://scripts/BillingManager.gd")

var feed_sync
var ad_mgr
var billing

var episodes: Array = []
var current_ep: Dictionary = {}
var score: int = 0
var streak: int = 0
var completed: Array = []
var selected_theme: String = "sunny"
var pro_owned: bool = false
var session_count: int = 0
var last_interstitial_unix: int = 0
var current_screen: String = "hub"
var banner_bar: PanelContainer

var THEMES := {
	"sunny": {"bg": Color("#FFF8E7"), "card": Color("#FFFFFF"), "accent": Color("#0EA5E9"), "pop": Color("#FBBF24"), "ink": Color("#1F2937")},
	"mint": {"bg": Color("#ECFDF5"), "card": Color("#FFFFFF"), "accent": Color("#10B981"), "pop": Color("#F97316"), "ink": Color("#064E3B")},
	"berry": {"bg": Color("#FDF2F8"), "card": Color("#FFFFFF"), "accent": Color("#EC4899"), "pop": Color("#8B5CF6"), "ink": Color("#500724")}
}

var root_vbox: VBoxContainer
var content_box: VBoxContainer
var hud_label: Label
var toast_label: Label

func _ready() -> void:
	_load_save()
	feed_sync = FeedSyncScript.new()
	ad_mgr = AdManagerScript.new()
	billing = BillingManagerScript.new()
	add_child(feed_sync)
	add_child(ad_mgr)
	add_child(billing)

	feed_sync.episodes_loaded.connect(_on_episodes_loaded)
	ad_mgr.ad_banner_visibility_changed.connect(_on_banner_changed)
	ad_mgr.interstitial_triggered.connect(_on_interstitial_triggered)
	billing.pro_pack_state_changed.connect(_on_pro_changed)
	billing.restore_message.connect(func(msg: String): toast_label.text = msg)
	billing.is_pro_owned = pro_owned

	# Each launch is a new session; persist it so interstitial frequency
	# capping (skip first session) actually works across launches.
	session_count += 1
	ad_mgr.configure(pro_owned, session_count, last_interstitial_unix)
	_save()
	episodes = feed_sync.load_initial_episodes()
	_build_shell()
	_show_hub()
	ad_mgr.refresh_banner_visibility()
	feed_sync.sync_from_github_pages()

func _theme() -> Dictionary:
	return THEMES.get(selected_theme, THEMES["sunny"])

func _make_card_style(bg_col: Color, radius := 18, border_w := 3) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.border_color = _theme()["ink"]
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.shadow_color = _theme()["ink"]
	sb.shadow_size = 4
	sb.shadow_offset = Vector2(0, 4)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	return sb

func _style_button(btn: Button, bg_col: Color, text_col := Color.WHITE) -> void:
	var normal := _make_card_style(bg_col, 14, 3)
	var hover := _make_card_style(bg_col.lightened(0.08), 14, 3)
	var pressed := _make_card_style(bg_col.darkened(0.08), 14, 3)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_color_override("font_color", text_col)
	btn.add_theme_color_override("font_hover_color", text_col)
	btn.add_theme_color_override("font_pressed_color", text_col)

func _build_shell() -> void:
	var bg := ColorRect.new()
	bg.name = "BgRect"
	bg.color = _theme()["bg"]
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	root_vbox = VBoxContainer.new()
	root_vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_vbox.add_theme_constant_override("separation", 10)
	add_child(root_vbox)

	# Top Header
	var header := PanelContainer.new()
	header.add_theme_stylebox_override("panel", _make_card_style(_theme()["pop"], 0, 3))
	root_vbox.add_child(header)

	var hrow := HBoxContainer.new()
	hrow.alignment = BoxContainer.ALIGNMENT_CENTER
	header.add_child(hrow)

	var title_lbl := Label.new()
	title_lbl.text = "🧪 Agent Tested Lab"
	title_lbl.add_theme_color_override("font_color", _theme()["ink"])
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hrow.add_child(title_lbl)

	hud_label = Label.new()
	hud_label.add_theme_color_override("font_color", _theme()["ink"])
	hud_label.text = _hud_text()
	hrow.add_child(hud_label)

	# Scrollable Content
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_child(scroll)

	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.add_theme_constant_override("margin_left", 14)
	pad.add_theme_constant_override("margin_right", 14)
	pad.add_theme_constant_override("margin_top", 8)
	pad.add_theme_constant_override("margin_bottom", 14)
	scroll.add_child(pad)

	content_box = VBoxContainer.new()
	content_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_box.add_theme_constant_override("separation", 12)
	pad.add_child(content_box)

	# Toast
	toast_label = Label.new()
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.add_theme_color_override("font_color", _theme()["ink"])
	toast_label.text = ""
	root_vbox.add_child(toast_label)

	# Banner Ad Placeholder (Hidden automatically when Pro Pack owned)
	banner_bar = PanelContainer.new()
	banner_bar.add_theme_stylebox_override("panel", _make_card_style(Color("#E2E8F0"), 0, 2))
	banner_bar.visible = ad_mgr.should_show_banner()
	var btxt := Label.new()
	btxt.text = "AD BANNER SLOT (Removed with $4.99 Pro Pack)"
	btxt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	btxt.add_theme_color_override("font_color", Color("#475569"))
	banner_bar.add_child(btxt)
	root_vbox.add_child(banner_bar)

func _hud_text() -> String:
	return "⭐ %d   🔥 %d" % [score, streak]

func _clear_content() -> void:
	for c in content_box.get_children():
		content_box.remove_child(c)
		c.queue_free()

func _apply_theme_live() -> void:
	# Rebuild the whole shell + current screen so every control picks up the
	# new theme immediately, not just the background.
	for node_name in ["BgRect"]:
		var n := get_node_or_null(node_name)
		if n:
			remove_child(n)
			n.queue_free()
	if root_vbox:
		remove_child(root_vbox)
		root_vbox.queue_free()
	_build_shell()
	match current_screen:
		"shop":
			_show_shop()
		"experiment":
			_show_experiment(current_ep)
		_:
			_show_hub()
	ad_mgr.refresh_banner_visibility()

func _show_hub() -> void:
	current_screen = "hub"
	_clear_content()

	# Quick Nav Bar
	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 8)
	content_box.add_child(nav)

	var pro_btn := Button.new()
	pro_btn.text = "👑 Pro Pack Owned" if pro_owned else "👑 $4.99 Pro Pack (No Ads + Skins)"
	pro_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_button(pro_btn, Color("#10B981") if pro_owned else Color("#EC4899"))
	pro_btn.pressed.connect(_show_shop)
	nav.add_child(pro_btn)

	# Episode Cards
	for ep in episodes:
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _make_card_style(_theme()["card"]))
		content_box.add_child(card)

		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 6)
		card.add_child(vb)

		var meta := Label.new()
		var done_tag := "  ✅" if ep.get("id", "") in completed else ""
		meta.text = "%s  %s%s" % [ep.get("icon", "🧪"), ep.get("category", "LAB"), done_tag]
		meta.add_theme_color_override("font_color", _theme()["accent"])
		vb.add_child(meta)

		var t := Label.new()
		t.text = ep.get("title", "Experiment")
		t.autowrap_mode = TextServer.AUTOWRAP_WORD
		t.add_theme_color_override("font_color", _theme()["ink"])
		vb.add_child(t)

		var s := Label.new()
		s.text = ep.get("summary", "")
		s.autowrap_mode = TextServer.AUTOWRAP_WORD
		s.add_theme_color_override("font_color", Color("#4B5563"))
		vb.add_child(s)

		var play_btn := Button.new()
		play_btn.text = "PLAY TEST →"
		_style_button(play_btn, _theme()["accent"])
		play_btn.pressed.connect(func(): _show_experiment(ep))
		vb.add_child(play_btn)

func _show_experiment(ep: Dictionary) -> void:
	current_screen = "experiment"
	current_ep = ep
	_clear_content()

	var back_btn := Button.new()
	back_btn.text = "← Back to All Tests"
	_style_button(back_btn, Color("#64748B"))
	back_btn.pressed.connect(_show_hub)
	content_box.add_child(back_btn)

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _make_card_style(_theme()["card"]))
	content_box.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	card.add_child(vb)

	var title := Label.new()
	title.text = "%s %s" % [ep.get("icon", "🧪"), ep.get("title", "")]
	title.autowrap_mode = TextServer.AUTOWRAP_WORD
	title.add_theme_color_override("font_color", _theme()["ink"])
	vb.add_child(title)

	var desc := Label.new()
	desc.text = ep.get("summary", "")
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD
	desc.add_theme_color_override("font_color", Color("#4B5563"))
	vb.add_child(desc)

	var ask := Label.new()
	ask.text = "1. Pick your prediction (+150 pts if right, +50 if wrong):"
	ask.add_theme_color_override("font_color", _theme()["accent"])
	vb.add_child(ask)

	var verdict_lbl := Label.new()
	verdict_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	verdict_lbl.add_theme_color_override("font_color", _theme()["ink"])
	verdict_lbl.text = ""

	var choices: Array = ep.get("choices", ["Option A", "Option B"])
	var correct_idx: int = int(ep.get("correct_index", 0))
	# Shuffle display order every play so the correct answer is not always in
	# the same slot; each button remembers its original choice index.
	var order: Array = range(choices.size())
	order.shuffle()
	var choice_buttons: Array = []
	var answered := [false]  # boxed so the lambda below can mutate it
	var already_done: bool = ep.get("id", "") in completed
	for display_pos in range(order.size()):
		var i: int = int(order[display_pos])
		var cbtn := Button.new()
		cbtn.text = str(choices[i])
		_style_button(cbtn, _theme()["pop"], _theme()["ink"])
		choice_buttons.append(cbtn)
		cbtn.pressed.connect(func():
			if answered[0]:
				return
			answered[0] = true
			for b in choice_buttons:
				b.disabled = true
			var win := (i == correct_idx)
			if already_done:
				toast_label.text = "Practice run — no points for repeats."
			elif win:
				score += 150
				streak += 1
				toast_label.text = "🎉 Nailed it! +150 pts"
			else:
				score += 50
				streak = 0
				toast_label.text = "😮 Surprise result! +50 pts"
			if not (ep.get("id", "") in completed):
				completed.append(ep.get("id", ""))
			hud_label.text = _hud_text()
			_save()
			verdict_lbl.text = "✅ VERDICT: %s\n%s" % [ep.get("verdict_title", ""), ep.get("verdict_text", "")]
			ad_mgr.register_test_completed()
		)
		vb.add_child(cbtn)

	vb.add_child(verdict_lbl)

	var watch_btn := Button.new()
	watch_btn.text = "▶ Watch Short on @AgentTestedLab"
	_style_button(watch_btn, Color("#EF4444"))
	watch_btn.pressed.connect(func():
		var url := str(ep.get("video_url", ""))
		if not FeedSyncScript.is_safe_youtube_url(url):
			url = "https://youtube.com/@agenttestedlab"
		OS.shell_open(url)
	)
	vb.add_child(watch_btn)

func _show_shop() -> void:
	current_screen = "shop"
	_clear_content()

	var back_btn := Button.new()
	back_btn.text = "← Back to Lab"
	_style_button(back_btn, Color("#64748B"))
	back_btn.pressed.connect(_show_hub)
	content_box.add_child(back_btn)

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _make_card_style(_theme()["card"]))
	content_box.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	card.add_child(vb)

	var lbl := Label.new()
	lbl.text = "👑 Pro Pack — $4.99 (One-Time)\n• Removes all banner & interstitial ads\n• Unlocks Mint Lab & Berry Arcade skins\n• Extra arcade sound packs"
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	lbl.add_theme_color_override("font_color", _theme()["ink"])
	vb.add_child(lbl)

	var buy_btn := Button.new()
	buy_btn.text = "UNLOCKED ✓" if pro_owned else "BUY $4.99 PRO PACK"
	_style_button(buy_btn, Color("#10B981") if pro_owned else Color("#EC4899"))
	buy_btn.pressed.connect(func(): billing.purchase_pro_pack())
	vb.add_child(buy_btn)

	var restore_btn := Button.new()
	restore_btn.text = "Restore Purchases"
	_style_button(restore_btn, Color("#0EA5E9"))
	restore_btn.pressed.connect(func(): billing.restore_purchases())
	vb.add_child(restore_btn)

	for theme_id in ["sunny", "mint", "berry"]:
		var tbtn := Button.new()
		var locked: bool = (theme_id != "sunny" and not pro_owned)
		tbtn.text = ("🔒 " if locked else "🎨 ") + theme_id.capitalize() + " Theme"
		_style_button(tbtn, Color("#94A3B8") if locked else _theme()["accent"])
		tbtn.pressed.connect(func():
			if locked:
				toast_label.text = "Unlock with the $4.99 Pro Pack!"
			else:
				selected_theme = theme_id
				_save()
				_apply_theme_live()
				toast_label.text = "Applied %s theme!" % theme_id.capitalize()
		)
		vb.add_child(tbtn)

func _on_episodes_loaded(new_eps: Array) -> void:
	episodes = new_eps
	toast_label.text = "🔄 Synced %d experiments!" % episodes.size()
	if current_screen == "hub":
		_show_hub()

func _on_banner_changed(is_vis: bool) -> void:
	if banner_bar:
		banner_bar.visible = is_vis

func _on_interstitial_triggered(_network: String = "") -> void:
	last_interstitial_unix = ad_mgr.last_interstitial_unix
	_save()
	toast_label.text = "📺 Interstitial ad break (disabled with Pro Pack)"

func _on_pro_changed(is_owned: bool) -> void:
	pro_owned = is_owned
	billing.is_pro_owned = is_owned
	ad_mgr.set_ads_removed(pro_owned)
	_save()
	if current_screen == "shop":
		_show_shop()

func _save() -> void:
	var data := {"score": score, "streak": streak, "completed": completed, "theme": selected_theme, "pro": pro_owned, "session_count": session_count, "last_interstitial_unix": last_interstitial_unix}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data))
		f.close()

func _load_save() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if typeof(parsed) == TYPE_DICTIONARY:
		score = int(parsed.get("score", 0))
		streak = int(parsed.get("streak", 0))
		completed = parsed.get("completed", [])
		selected_theme = str(parsed.get("theme", "sunny"))
		pro_owned = bool(parsed.get("pro", false))
		session_count = int(parsed.get("session_count", 0))
		last_interstitial_unix = int(parsed.get("last_interstitial_unix", 0))
