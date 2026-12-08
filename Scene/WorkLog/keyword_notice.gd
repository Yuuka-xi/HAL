extends CanvasLayer

@onready var keyword_show: AudioStreamPlayer = $keyword_show

func _ready() -> void:
	if OS.has_feature("android"):
		$Panel.scale = Vector2.ONE * 0.86
	$Timer.timeout.connect(hide)
	hide()

func show_keywords(names: PackedStringArray) -> void:
	if OS.has_feature("android"):
		$Panel.position = Vector2(480, 14) if WorkLog.screen.visible else Vector2(21, 146)
	$Panel/Text.text = "关键词已收录：" + "、".join(names)
	$Panel.reset_size()
	keyword_show.play()
	show()
	$Timer.start()

func clear() -> void:
	$Timer.stop()
	hide()
