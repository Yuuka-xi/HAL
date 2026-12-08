extends "res://Scene/Tool/item_drop_target/item_drop_target.gd"

func accepts_item(id: String, viewport_position: Vector2) -> bool:
	if not super.accepts_item(id, viewport_position):
		return false
	if SettingsMenu.is_open() or SettingsMenu.interaction_locked or WorkLog.screen.visible or Attributes.screen.visible or Memory.screen.visible or get_tree().get_first_node_in_group("dialogue_balloon") != null:
		return false
	for panel in [Inventory.get_node("%Drawer"), Inventory.get_node("%Toggle")]:
		var local_point: Vector2 = panel.get_global_transform_with_canvas().affine_inverse() * viewport_position
		if panel.is_visible_in_tree() and Rect2(Vector2.ZERO, panel.size).has_point(local_point):
			return false
	return true

func use_item() -> void:
	dialogue_state.discard_card()
