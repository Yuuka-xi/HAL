extends CanvasLayer

@export var item_names: Dictionary[String, String] = {"key_card": "门卡"}
@export var item_icons: Dictionary[String, Texture2D] = {}
@export var combination_dialogue: DialogueResource
@export var combinations: Dictionary[String, String] = {}
var selected_item := ""
var expanded := false
var navigation_enabled := true
var slide: Tween
var return_tween: Tween
var pending_slot := -1
var drag_slot := -1
var mouse_down := Vector2.ZERO
var dragged_item := ""
var dragging := false
var busy := false
@onready var slots: Array[Node] = %Slots.get_children()

@onready var show_inventory: AudioStreamPlayer = $show_inventory
@onready var item_equiped: AudioStreamPlayer = $item_equiped


func _ready() -> void:
	if OS.has_feature("android"):
		%Dock.pivot_offset = Vector2(%Dock.size.x, 0)
		%Dock.scale = Vector2.ONE * 1.3
		%ItemName.add_theme_font_size_override("font_size", 40)
		%ItemName.add_theme_constant_override("outline_size", 4)
	%Toggle.pressed.connect(_toggle)
	for index in slots.size():
		slots[index].pressed.connect(_select.bind(index))
		slots[index].gui_input.connect(_slot_input.bind(index))
		slots[index].mouse_entered.connect(_show_item_name.bind(index))
		slots[index].mouse_exited.connect(%ItemName.hide)
	GameState.campaign_changed.connect(_refresh)
	_refresh()

func add_item(id: String) -> void:
	var items: Array = GameState.campaign.get("items", [])
	if id not in items and items.size() < slots.size():
		items.append(id)
		GameState.set_campaign_value("items", items)
		item_equiped.play()

func remove_item(id: String) -> void:
	var items: Array = GameState.campaign.get("items", [])
	items.erase(id)
	GameState.set_campaign_value("items", items)

func has_item(id: String) -> bool:
	return id in GameState.campaign.get("items", [])

# 从场景中的屏幕坐标飞入背包；动画结束后才入库。
func collect_item(id: String, screen_position: Vector2) -> void:
	var session := SaveManager.session_id
	busy = true
	_refresh()
	var copy := TextureRect.new()
	copy.texture = item_icons[id]
	copy.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	copy.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	copy.size = Vector2(80, 80) * %Dock.scale
	copy.position = screen_position - copy.size / 2
	copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(copy)
	var tween := create_tween().set_parallel(true)
	tween.tween_property(copy, "position", %Toggle.get_global_rect().get_center() - copy.size * 0.125, 0.5)
	tween.tween_property(copy, "scale", Vector2(0.25, 0.25), 0.5)
	await tween.finished
	copy.queue_free()
	if session != SaveManager.session_id:
		return
	busy = false
	add_item(id)

func get_item_name(id: String) -> String:
	if id == "key_card" and GameState.get_flag("cabinet_open"):
		return "感应卡"
	return item_names[id]

func set_navigation(enabled: bool) -> void:
	navigation_enabled = enabled
	_refresh()

func position_room_arrows(right_arrow: Control) -> void:
	if OS.has_feature("android"):
		var drawer_bottom: float = $Dock/DrawerClip.get_global_rect().end.y
		var arrows := right_arrow.get_canvas_layer_node()
		arrows.offset.y = maxf(0.0, drawer_bottom + 32.0 - right_arrow.get_global_rect().position.y)

func reset() -> void:
	if slide != null:
		slide.kill()
	if return_tween != null:
		return_tween.kill()
	pending_slot = -1
	drag_slot = -1
	dragged_item = ""
	dragging = false
	busy = false
	%DragItem.hide()
	%ItemName.hide()
	expanded = false
	selected_item = ""
	%Drawer.position.y = -%Drawer.size.y
	_refresh()

func _toggle() -> void:
	if busy:
		return
	expanded = not expanded
	show_inventory.play()
	%ItemName.hide()
	if slide != null:
		slide.kill()
	slide = create_tween()
	slide.tween_property(%Drawer, "position:y", 0.0 if expanded else -%Drawer.size.y, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _select(index: int) -> void:
	if busy:
		return
	var id: String = GameState.campaign.get("items", [])[index]
	selected_item = "" if selected_item == id else id
	_refresh()
	if OS.has_feature("android") and selected_item == id:
		_show_item_name(index)

func _refresh() -> void:
	%Dock.visible = navigation_enabled and GameState.get_flag("inventory_enabled")
	%ItemName.hide()
	var items: Array = GameState.campaign.get("items", [])
	if selected_item not in items:
		selected_item = ""
	for index in slots.size():
		var occupied := index < items.size()
		var show_item := occupied and index != drag_slot
		slots[index].icon = item_icons.get(items[index]) if show_item else null
		slots[index].text = get_item_name(items[index]) if show_item and slots[index].icon == null else ""
		slots[index].disabled = busy or not occupied
		slots[index].set_pressed_no_signal(occupied and items[index] == selected_item)

func _show_item_name(index: int) -> void:
	if busy or not expanded or slots[index].disabled:
		return
	var id: String = GameState.campaign.get("items", [])[index]
	%ItemName.text = get_item_name(id)
	%ItemName.reset_size()
	var slot_rect: Rect2 = slots[index].get_global_rect()
	%ItemName.position = Vector2(slot_rect.position.x - %ItemName.size.x - 16.0,
		slot_rect.get_center().y - %ItemName.size.y / 2)
	%ItemName.show()

func _slot_input(event: InputEvent, index: int) -> void:
	if slots[index].disabled or busy or get_tree().get_first_node_in_group("dialogue_balloon") != null:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		pending_slot = index
		mouse_down = slots[index].get_global_transform_with_canvas() * event.position

# 按下后移动一小段距离才开始拖拽，普通点击仍然用于选中物品。
func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and pending_slot >= 0 and event.position.distance_to(mouse_down) > 8:
		_start_drag(pending_slot, event.position)
	if dragging:
		if event is InputEventMouseMotion:
			%DragItem.position = event.position - %DragItem.size / 2
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			dragging = false
			if event.canceled or not get_viewport().get_visible_rect().has_point(event.position):
				_return_item()
			else:
				_drop(event.position)
	if busy and (event is InputEventMouseMotion or event is InputEventMouseButton):
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		pending_slot = -1

func _start_drag(index: int, position: Vector2) -> void:
	pending_slot = -1
	drag_slot = index
	dragged_item = GameState.campaign.get("items", [])[index]
	selected_item = dragged_item
	busy = true
	dragging = true
	%DragItem.icon = item_icons.get(dragged_item)
	%DragItem.text = get_item_name(dragged_item) if %DragItem.icon == null else ""
	%DragItem.size = slots[index].size
	%DragItem.pivot_offset = %DragItem.size / 2
	%DragItem.scale = slots[index].get_global_transform().get_scale()
	%DragItem.position = position - %DragItem.size / 2
	%DragItem.show()
	_refresh()

func _find_target(position: Vector2) -> Area2D:
	var point := PhysicsPointQueryParameters2D.new()
	point.position = get_viewport().get_canvas_transform().affine_inverse() * position
	point.collide_with_areas = true
	point.collide_with_bodies = false
	for hit in get_viewport().world_2d.direct_space_state.intersect_point(point):
		var area = hit.collider
		if area.is_in_group("item_drop_target") and area.accepts_item(dragged_item, position):
			return area
	return null

func _drop(position: Vector2) -> void:
	var session := SaveManager.session_id
	var items: Array = GameState.campaign.get("items", [])
	for index in items.size():
		var slot: Control = slots[index]
		var local_point := slot.get_global_transform_with_canvas().affine_inverse() * position
		if index == drag_slot or not Rect2(Vector2.ZERO, slot.size).has_point(local_point):
			continue
		var ids: Array = [dragged_item, items[index]]
		ids.sort()
		var title: String = combinations.get("+".join(ids), "")
		if not title.is_empty():
			_finish_drag()
			DialogueManager.show_dialogue_balloon(combination_dialogue, title)
			return
	var target = _find_target(position)
	if target != null and not SettingsMenu.is_open():
		if target.release_before_dialogue:
			_finish_drag()
			await target.use_item()
			return
		await target.use_item()
		if session != SaveManager.session_id:
			return
		# 目标已消耗物品或结束本次拖拽时，不再播放飞回动画。
		if dragged_item.is_empty() or not has_item(dragged_item):
			_finish_drag()
			return
	_return_item()

func _return_item() -> void:
	var destination: Vector2 = slots[drag_slot].get_global_rect().get_center() - %DragItem.pivot_offset
	return_tween = create_tween().set_parallel(true)
	return_tween.tween_property(%DragItem, "position", destination, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	return_tween.tween_property(%DragItem, "scale", %DragItem.scale * 0.35, 0.35)
	return_tween.chain().tween_callback(_finish_drag)

func _finish_drag() -> void:
	%DragItem.hide()
	drag_slot = -1
	dragged_item = ""
	busy = false
	_refresh()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		pending_slot = -1
		if dragging:
			dragging = false
			_finish_drag()
