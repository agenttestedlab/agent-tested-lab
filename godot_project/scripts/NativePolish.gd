extends Node
class_name NativePolish

# Apple App Review Guideline 4.2 polish helpers (#6): haptics, native share sheet, offline check, local push stub

func haptic_tap(duration_ms := 18) -> void:
	Input.vibrate_handheld(duration_ms)

func haptic_success() -> void:
	Input.vibrate_handheld(35)

func share_text(message: String) -> void:
	# On iOS/Android export, connect a native share plugin (e.g., GodotShare)
	DisplayServer.clipboard_set(message)

func schedule_daily_lab_notification(hour_local := 8, minute_local := 30) -> Dictionary:
	# Placeholder payload for local APNs / Android NotificationCompat plugin
	return {
		"title": "New @AgentTestedLab Test!",
		"body": "Fresh physics experiment ready to play.",
		"hour": hour_local,
		"minute": minute_local,
		"repeats": true
	}
