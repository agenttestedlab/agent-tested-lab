extends Node
class_name AdManager

# Multi-network Mediation config (#3): plug in live IDs from AdMob Mediation / AppLovin MAX / Unity Ads
const MEDIATION_NETWORKS := ["admob", "unity_ads", "applovin"]
const ADMOB_BANNER_IOS := "ca-app-pub-3940256099942544/2934735716"
const ADMOB_INTERSTITIAL_IOS := "ca-app-pub-3940256099942544/4411468910"

# Frequency capping (#2): skip first session completely, max 1 interstitial per hour (3600s)
const INTERSTITIAL_COOLDOWN_SEC := 3600
const MIN_SESSION_FOR_ADS := 2
# Compact phone guard (#7): hide bottom banner on shorter/narrower screens
const MIN_BANNER_HEIGHT_PX := 740

var ads_removed := false
var session_count := 1
var last_interstitial_unix := 0

signal ad_banner_visibility_changed(visible: bool)

func _ready() -> void:
	# Re-evaluate the compact-screen guard whenever the window resizes.
	get_tree().root.size_changed.connect(refresh_banner_visibility)
signal interstitial_triggered(network: String)

func configure(removed: bool, sessions: int, last_ad_ts: int) -> void:
	ads_removed = removed
	session_count = sessions
	last_interstitial_unix = last_ad_ts
	refresh_banner_visibility()

func set_ads_removed(removed: bool) -> void:
	ads_removed = removed
	refresh_banner_visibility()

func should_show_banner() -> bool:
	if ads_removed:
		return false
	# Stretch mode is canvas_items/expand, so the viewport height stays at the
	# 844 design height on short phones (width expands instead). Judge the
	# real window: hide the banner when the window is short in pixels OR when
	# its aspect is much squarer than the 450x844 design (short viewport).
	var win: Vector2i = get_tree().root.size if get_tree() and get_tree().root else DisplayServer.window_get_size()
	if win.y > 0 and win.y < MIN_BANNER_HEIGHT_PX:
		return false
	if win.x > 0 and win.y > 0 and float(win.y) / float(win.x) < 1.55:
		return false
	var vp_size := get_viewport().get_visible_rect().size if get_viewport() else Vector2(450, 844)
	return vp_size.y >= MIN_BANNER_HEIGHT_PX

func refresh_banner_visibility() -> void:
	emit_signal("ad_banner_visibility_changed", should_show_banner())

func register_test_completed() -> bool:
	if ads_removed or session_count < MIN_SESSION_FOR_ADS:
		return false
	var now := int(Time.get_unix_time_from_system())
	if last_interstitial_unix == 0 or (now - last_interstitial_unix) >= INTERSTITIAL_COOLDOWN_SEC:
		last_interstitial_unix = now
		# TODO: Call preloaded Mediation interstitial show() across MEDIATION_NETWORKS
		emit_signal("interstitial_triggered", MEDIATION_NETWORKS[0])
		return true
	return false
