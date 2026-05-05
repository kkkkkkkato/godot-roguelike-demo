extends CanvasLayer

const HUD_PANEL_TEXTURE_PATH := "res://Assets/Generated/VisualStyle/ui_panel_9slice.png"
const COMBAT_UI_DIR := "res://Assets/Generated/CombatUI"

@onready var hp_bar: Control = $MarginContainer/VBoxContainer/HPRow/HPBar
@onready var heat_bar: Control = $MarginContainer/VBoxContainer/HeatRow/HeatBar
@onready var dash_bar: Control = $MarginContainer/VBoxContainer/DashBar
@onready var title_label: Label = $MarginContainer/VBoxContainer/WeaponRow/TitleLabel
@onready var state_label: Label = $MarginContainer/VBoxContainer/StateLabel
@onready var weapon_icon: TextureRect = $MarginContainer/VBoxContainer/WeaponRow/WeaponIcon
@onready var hp_icon: TextureRect = $MarginContainer/VBoxContainer/HPRow/HpIcon
@onready var heat_icon: TextureRect = $MarginContainer/VBoxContainer/HeatRow/HeatIcon

var player: Player
var texture_cache: Dictionary = {}

func _ready() -> void:
	add_to_group("player_hud")
	dash_bar.visible = false
	state_label.visible = false
	_install_backdrop()
	_assign_icon_textures()
	call_deferred("_bind_player")

func _install_backdrop() -> void:
	if get_node_or_null("HudBackdrop"):
		return
	var backdrop := NinePatchRect.new()
	backdrop.name = "HudBackdrop"
	backdrop.texture = _load_ui_texture(HUD_PANEL_TEXTURE_PATH)
	backdrop.position = Vector2(10, 18)
	backdrop.size = Vector2(344, 102)
	backdrop.patch_margin_left = 18
	backdrop.patch_margin_top = 18
	backdrop.patch_margin_right = 18
	backdrop.patch_margin_bottom = 18
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.z_index = -20
	add_child(backdrop)
	move_child(backdrop, 0)

func _assign_icon_textures() -> void:
	if weapon_icon:
		weapon_icon.texture = _load_ui_texture("%s/icon_weapon.png" % COMBAT_UI_DIR)
	if hp_icon:
		hp_icon.texture = _load_ui_texture("%s/icon_hp.png" % COMBAT_UI_DIR)
	if heat_icon:
		heat_icon.texture = _load_ui_texture("%s/icon_heat.png" % COMBAT_UI_DIR)

func _load_ui_texture(path: String) -> Texture2D:
	if texture_cache.has(path):
		return texture_cache[path]
	if ResourceLoader.exists(path):
		var texture := load(path) as Texture2D
		if texture:
			texture_cache[path] = texture
			return texture
	var image := Image.new()
	var error := image.load(ProjectSettings.globalize_path(path))
	if error != OK:
		return null
	var image_texture := ImageTexture.create_from_image(image)
	texture_cache[path] = image_texture
	return image_texture

func _process(_delta: float) -> void:
	if player == null or not is_instance_valid(player):
		_bind_player()
		return
	_set_bar_values(hp_bar, float(player.current_hp), float(player.max_hp))
	_set_bar_values(heat_bar, player.heat, player.HEAT_MAX)
	_set_bar_values(dash_bar, player.dash_cooldown - player.dash_cooldown_timer, player.dash_cooldown)
	_update_heat_color()
	_update_state_text()

func _bind_player() -> void:
	player = get_tree().get_first_node_in_group("player") as Player
	if player == null:
		return
	_set_bar_values(hp_bar, float(player.current_hp), float(player.max_hp))
	_set_bar_values(heat_bar, player.heat, player.HEAT_MAX)
	_set_bar_values(dash_bar, player.dash_cooldown - player.dash_cooldown_timer, player.dash_cooldown)
	if not player.hp_changed.is_connected(_on_player_hp_changed):
		player.hp_changed.connect(_on_player_hp_changed)
	if not player.heat_changed.is_connected(_on_heat_changed):
		player.heat_changed.connect(_on_heat_changed)

func _on_player_hp_changed(current_hp: int, max_hp: int) -> void:
	_set_bar_values(hp_bar, float(current_hp), float(max_hp))

func _on_heat_changed(current_heat: float, _stage: String) -> void:
	heat_bar.set("value", current_heat)
	_update_heat_color()

func _update_heat_color() -> void:
	if player == null:
		return
	match player.get_heat_stage():
		"沸腾":
			heat_bar.set("fill_color", Color(1.0, 0.18, 0.06, 1.0))
		"温热":
			heat_bar.set("fill_color", Color(1.0, 0.66, 0.12, 1.0))
		_:
			heat_bar.set("fill_color", Color(0.34, 0.72, 1.0, 1.0))

func _update_state_text() -> void:
	if player == null:
		return
	title_label.text = player.get_primary_weapon_name()

func _set_bar_values(bar: Control, current: float, maximum: float) -> void:
	if bar and bar.has_method("set_values"):
		bar.call("set_values", current, maximum)
