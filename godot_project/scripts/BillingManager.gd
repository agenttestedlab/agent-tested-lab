extends Node
class_name BillingManager

const PRO_PACK_PRODUCT_ID := "com.agenttestedlab.game.propack" # $4.99 non-consumable

signal pro_pack_state_changed(is_owned: bool)
signal restore_message(message: String)

var is_pro_owned := false
# No store plugin is wired in this build. Purchases are a local simulation and
# restore can only check this device's save -- never claim a store restore.
var store_connected := false

func purchase_pro_pack() -> void:
	# Safe simulation in editor/dev mode before StoreKit / Google Play Billing is wired
	# TODO: Hook Godot iOS AppStore plugin / GooglePlayBilling plugin on export
	is_pro_owned = true
	emit_signal("pro_pack_state_changed", true)

func restore_purchases() -> void:
	if store_connected:
		# TODO: query StoreKit / Google Play for PRO_PACK_PRODUCT_ID here.
		emit_signal("restore_message", "Checking the store for previous purchases...")
	else:
		# Honest stub: re-apply whatever this device's save already recorded.
		emit_signal("pro_pack_state_changed", is_pro_owned)
		if is_pro_owned:
			emit_signal("restore_message", "Pro Pack restored from this device's save. (Store restore not connected in this build.)")
		else:
			emit_signal("restore_message", "No previous purchase found on this device. (Store restore not connected in this build.)")
