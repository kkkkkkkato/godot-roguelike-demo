extends CanvasLayer

const GENERATED_STATUS_DIR := "res://Assets/Generated/Status"
const BOSS_PANEL_TEXTURE_PATH := "res://Assets/Generated/VisualStyle/boss_panel_9slice.png"

@onready var boss_name: Label = $MarginContainer/VBoxContainer/BossName
@onready var hp_bar: Control = $MarginContainer/VBoxContainer/HPBar
@onready var poise_bar: Control = $MarginContainer/VBoxContainer/PoiseBar
@onready var status_container: HBoxContainer = $MarginContainer/VBoxContainer/StatusContainer
@onready var execution_prompt: Label = $ExecutionPrompt

var boss_enemy: Enemy
var status_icon_scene := preload("res://Scenes/UI/AffixIcon.tscn")
var texture_cache: Dictionary = {}

func _ready() -> void:
	add_to_group("boss_hud")
	_install_backdrop()
	visible = false
	execution_prompt.visible = false

func _install_backdrop() -> void:
	if get_node_or_null("BossBackdrop"):
		return
	var backdrop := NinePatchRect.new()
	backdrop.name = "BossBackdrop"
	backdrop.texture = _load_generated_png(BOSS_PANEL_TEXTURE_PATH)
	backdrop.position = Vector2(350, 6)
	backdrop.size = Vector2(580, 118)
	backdrop.patch_margin_left = 18
	backdrop.patch_margin_top = 18
	backdrop.patch_margin_right = 18
	backdrop.patch_margin_bottom = 18
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.z_index = -20
	add_child(backdrop)
	move_child(backdrop, 0)

func setup(new_boss: Enemy) -> void:
	boss_enemy = new_boss
	if boss_enemy == null:
		visible = false
		return
	visible = true
	boss_name.text = boss_enemy.get_display_name() if boss_enemy.has_method("get_display_name") else "Boss"
	_set_bar_values(hp_bar, float(boss_enemy.current_hp), float(boss_enemy.max_hp))
	_set_bar_values(poise_bar, boss_enemy.poise, maxf(boss_enemy.max_poise, 1.0))
	boss_enemy.hp_changed.connect(_on_health_changed)
	boss_enemy.poise_changed.connect(_on_poise_changed)
	boss_enemy.poise_broken.connect(_on_poise_broken)
	if boss_enemy.status_container:
		boss_enemy.status_container.status_added.connect(_on_status_changed)
		boss_enemy.status_container.status_changed.connect(_on_status_changed)
		boss_enemy.status_container.status_removed.connect(_on_status_removed)
		_refresh_status_icons()

func _on_health_changed(current_hp: int, _max_hp: int) -> void:
	var tween := create_tween()
	tween.tween_property(hp_bar, "value", current_hp, 0.12)

func _on_poise_changed(new_poise: float, _max_poise: float) -> void:
	var tween := create_tween()
	tween.tween_property(poise_bar, "value", new_poise, 0.1)

func _set_bar_values(bar: Control, current: float, maximum: float) -> void:
	if bar and bar.has_method("set_values"):
		bar.call("set_values", current, maximum)

func _on_poise_broken() -> void:
	show_execution_prompt()
	var tween := create_tween()
	tween.set_loops(5)
	tween.tween_property(poise_bar, "modulate", Color(1.0, 0.12, 0.08, 1), 0.1)
	tween.tween_property(poise_bar, "modulate", Color.WHITE, 0.1)

func show_execution_prompt() -> void:
	execution_prompt.visible = true
	execution_prompt.modulate = Color(1, 1, 1, 1)

func _process(_delta: float) -> void:
	if boss_enemy == null or not is_instance_valid(boss_enemy):
		visible = false
		return
	if not boss_enemy.is_staggered():
		execution_prompt.visible = false

func _on_status_changed(_status_id: String, _data: Dictionary) -> void:
	_refresh_status_icons()

func _on_status_removed(_status_id: String) -> void:
	_refresh_status_icons()

func _refresh_status_icons() -> void:
	for child in status_container.get_children():
		child.queue_free()
	if boss_enemy == null or boss_enemy.status_container == null:
		return
	for status_id in boss_enemy.status_container.get_status_ids():
		if _is_hidden_status(status_id):
			continue
		var icon_rect := status_icon_scene.instantiate() as TextureRect
		icon_rect.texture = _make_status_texture(status_id)
		icon_rect.custom_minimum_size = Vector2(12, 12)
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		var label := icon_rect.get_node_or_null("TagLabel") as Label
		if label:
			label.text = _status_short(status_id)
			label.add_theme_font_size_override("font_size", 7)
			label.offset_left = 0.0
			label.offset_top = 0.0
			label.offset_right = 12.0
			label.offset_bottom = 12.0
		status_container.add_child(icon_rect)

func _is_hidden_status(status_id: String) -> bool:
	return ["stun", "burning_weapon", "paralysis", "ice"].has(status_id)

func _make_status_texture(status_id: String) -> Texture2D:
	var generated := _load_generated_png("%s/%s.png" % [GENERATED_STATUS_DIR, _generated_status_id(status_id)])
	if generated:
		return generated
	var image := Image.create(28, 28, false, Image.FORMAT_RGBA8)
	var color := _status_color(status_id)
	image.fill(Color(0, 0, 0, 0))
	for y in range(28):
		for x in range(28):
			if Vector2(x - 13.5, y - 13.5).length() <= 12.5:
				image.set_pixel(x, y, color)
	return ImageTexture.create_from_image(image)

func _load_generated_png(path: String) -> Texture2D:
	if texture_cache.has(path):
		return texture_cache[path]
	if ResourceLoader.exists(path):
		var imported_texture := load(path) as Texture2D
		if imported_texture:
			texture_cache[path] = imported_texture
			return imported_texture
	var image := Image.new()
	var error := image.load(ProjectSettings.globalize_path(path))
	if error != OK:
		return null
	var texture := ImageTexture.create_from_image(image)
	texture_cache[path] = texture
	return texture

func _generated_status_id(status_id: String) -> String:
	match status_id:
		"cold":
			return "cold"
		_:
			return status_id

func _status_color(status_id: String) -> Color:
	match status_id:
		"fire":
			return Color(1.0, 0.26, 0.08)
		"poison":
			return Color(0.45, 1.0, 0.22)
		"cold", "frozen":
			return Color(0.48, 0.86, 1.0)
		"lightning":
			return Color(1.0, 0.92, 0.18)
		"bleed":
			return Color(1.0, 0.06, 0.08)
		"vulnerable", "stagger":
			return Color(1.0, 0.72, 0.18)
		_:
			return Color(0.8, 0.82, 0.9)

func _status_short(status_id: String) -> String:
	match status_id:
		"fire":
			return "火"
		"poison":
			return "毒"
		"cold":
			return "冰"
		"frozen":
			return "冻"
		"lightning":
			return "雷"
		"bleed":
			return "血"
		"vulnerable":
			return "脆"
		"stagger":
			return "破"
		"corrosive_flare":
			return "厄"
		"plasma_scorch":
			return "电"
		"winter_plague":
			return "疫"
		"bone_rend":
			return "剔"
		"magnetic_collapse":
			return "磁"
		"boiling_blood":
			return "沸"
		_:
			return "?"
