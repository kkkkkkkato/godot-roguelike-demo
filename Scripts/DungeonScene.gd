extends Node2D

const PLAYER_SCENE := preload("res://Scenes/Player.tscn")
const ENEMY_SCENE := preload("res://Scenes/Enemy.tscn")
const PLAYER_HUD_SCENE := preload("res://Scenes/UI/PlayerHUD.tscn")
const BOSS_HUD_SCENE := preload("res://Scenes/UI/BossHUD.tscn")
const EQUIPMENT_DB := preload("res://Scripts/EquipmentDatabase.gd")
const LOOT_ORB_SCRIPT := preload("res://Scripts/LootOrb.gd")

const VISUAL_STYLE_DIR := "res://Assets/Generated/VisualStyle"
const KENNEY_TILE_DIR := "res://Assets/External/KenneyTinyDungeon/source/Tiles"
const COMBAT_UI_DIR := "res://Assets/Generated/CombatUI"
const ROOM_SIZE := Vector2(920.0, 520.0)
const ROOM_MARGIN := 44.0
const ROOM_EXIT_MARGIN := 52.0

var room_defs := {
	0: {"grid": Vector2i(0, 0), "type": "battle", "name": "灰盒战斗房"},
	1: {"grid": Vector2i(1, 0), "type": "battle", "name": "战斗房"},
	2: {"grid": Vector2i(2, 0), "type": "treasure", "name": "宝物房"},
3: {"grid": Vector2i(3, 0), "type": "elite", "name": "精英房"},
4: {"grid": Vector2i(4, 0), "type": "boss", "name": "小型看守者"},
5: {"grid": Vector2i(1, -1), "type": "shop", "name": "黑石商店"}
}

var current_room_id := 0
var visited_rooms: Dictionary = {}
var cleared_rooms: Dictionary = {}
var spawned_rooms: Dictionary = {}
var active_enemies: Array[Enemy] = []
var transitioning := false

var player: Player
var camera: CameraManager
var hud_layer: CanvasLayer
var room_label: Label
var current_room_icon: TextureRect
var hint_label: Label
var resource_label: Label
var coin_label: Label
var pickup_banner: Label
var boss_hud: CanvasLayer
var debug_panel: PanelContainer
var debug_label: Label
var result_panel: PanelContainer
var result_title: Label
var result_detail: Label
var start_panel: PanelContainer
var minimap_cells: Dictionary = {}
var reward_altars: Array[Area2D] = []
var current_reward_altar: Area2D
var current_weapon_pickup: Area2D
var shop_items: Array[Area2D] = []
var current_shop_item: Area2D
var score_shards := 0
var run_start_msec := 0
var room_start_msec := 0
var room_hits := 0
var room_damage_taken := 0
var room_damage_dealt := 0
var total_hits := 0
var total_damage_taken := 0
var total_damage_dealt := 0
var highest_damage_dealt := 0
var total_kills := 0
var previous_player_hp := 0
var run_finished := false
var run_started := false
var debug_enemy_index := 0
var debug_weapon_index := 0
var debug_hitboxes_enabled := false
var theme_texture_cache: Dictionary = {}

func _ready() -> void:
	randomize()
	_generate_run_layout()
	_build_room_shells()
	_spawn_player()
	_setup_camera()
	_setup_hud()
	_enter_room(0)
	_show_start_overlay()

func _generate_run_layout() -> void:
	room_defs.clear()
	var occupied: Dictionary = {}
	_set_room_def(0, Vector2i(0, 0), "battle", "入口战斗房", {"wave": 0}, occupied)
	_set_room_def(1, Vector2i(1, 0), "treasure", "武器宝物房", {}, occupied)
	_set_room_def(2, Vector2i(2, 0), "battle", "混编战斗房", {"wave": randi_range(1, 2)}, occupied)
	_set_room_def(3, Vector2i(3, 0), "shop", "黑石商店", {}, occupied)
	_set_room_def(4, Vector2i(4, 0), "elite", "盾卫精英房", {"wave": randi_range(0, 1)}, occupied)
	_set_room_def(5, Vector2i(5, 0), "boss", "地牢看守者", {}, occupied)

func _set_room_def(room_id: int, grid: Vector2i, room_type: String, room_name: String, extras: Dictionary, occupied: Dictionary) -> void:
	var room_def := {
		"grid": grid,
		"type": room_type,
		"name": room_name
	}
	for key in extras.keys():
		room_def[key] = extras[key]
	room_defs[room_id] = room_def
	occupied[grid] = true

func _add_side_room(room_id: int, room_type: String, room_name: String, anchor_rooms: Array, extras: Dictionary, occupied: Dictionary) -> void:
	var candidates: Array[Vector2i] = []
	for anchor_id in anchor_rooms:
		var anchor_grid := room_defs[int(anchor_id)]["grid"] as Vector2i
		for offset in [Vector2i.UP, Vector2i.DOWN]:
			var candidate: Vector2i = anchor_grid + (offset as Vector2i)
			if not occupied.has(candidate):
				candidates.append(candidate)
	if candidates.is_empty():
		return
	candidates.shuffle()
	_set_room_def(room_id, candidates[0], room_type, room_name, extras, occupied)

func _process(_delta: float) -> void:
	if player == null or transitioning or run_finished or not run_started:
		return
	_check_room_exit()
	_clamp_player_to_current_room()
	_clamp_active_enemies_to_current_room()
	_update_resource_label()
	_update_debug_overlay()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.echo:
		return
	if event.is_action_pressed("interact"):
		if current_shop_item and is_instance_valid(current_shop_item):
			_try_buy_shop_item(current_shop_item)
		elif current_reward_altar and is_instance_valid(current_reward_altar):
			_claim_reward(current_reward_altar)
		elif current_weapon_pickup and is_instance_valid(current_weapon_pickup):
			_swap_with_weapon_pickup(current_weapon_pickup)
	if event.is_action_pressed("debug_toggle"):
		if debug_panel:
			debug_panel.visible = not debug_panel.visible
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_R:
		if run_finished:
			get_tree().reload_current_scene()
	if not run_started and (event.is_action_pressed("ui_accept") or event.is_action_pressed("dash") or (event is InputEventKey and event.pressed and event.keycode == KEY_ENTER)):
		_start_run()

func _build_room_shells() -> void:
	for room_id in room_defs.keys():
		var center := _room_center(int(room_id))
		_add_navigation_region(center)
		_draw_room_floor(center, String(room_defs[room_id]["type"]))
		_draw_room_mood_overlay(center, String(room_defs[room_id]["type"]))
		_draw_room_doors(center, int(room_id))
		_add_room_obstacles(center, String(room_defs[room_id]["type"]))
		_add_room_light(center, String(room_defs[room_id]["type"]))
		_add_room_decor(center, String(room_defs[room_id]["type"]))

func _add_navigation_region(center: Vector2) -> void:
	var region := NavigationRegion2D.new()
	var polygon := NavigationPolygon.new()
	polygon.vertices = PackedVector2Array([
		center + Vector2(-ROOM_SIZE.x * 0.5 + ROOM_MARGIN, -ROOM_SIZE.y * 0.5 + ROOM_MARGIN),
		center + Vector2(ROOM_SIZE.x * 0.5 - ROOM_MARGIN, -ROOM_SIZE.y * 0.5 + ROOM_MARGIN),
		center + Vector2(ROOM_SIZE.x * 0.5 - ROOM_MARGIN, ROOM_SIZE.y * 0.5 - ROOM_MARGIN),
		center + Vector2(-ROOM_SIZE.x * 0.5 + ROOM_MARGIN, ROOM_SIZE.y * 0.5 - ROOM_MARGIN)
	])
	polygon.add_polygon(PackedInt32Array([0, 1, 2, 3]))
	region.navigation_polygon = polygon
	add_child(region)

func _draw_room_floor(center: Vector2, room_type: String) -> void:
	var floor := Polygon2D.new()
	floor.polygon = PackedVector2Array([
		Vector2(-ROOM_SIZE.x * 0.5, -ROOM_SIZE.y * 0.5),
		Vector2(ROOM_SIZE.x * 0.5, -ROOM_SIZE.y * 0.5),
		Vector2(ROOM_SIZE.x * 0.5, ROOM_SIZE.y * 0.5),
		Vector2(-ROOM_SIZE.x * 0.5, ROOM_SIZE.y * 0.5)
	])
	floor.global_position = center
	floor.color = _room_floor_color(room_type)
	floor.z_index = -100
	add_child(floor)

	var floor_texture := _load_theme_texture(_floor_texture_path(room_type))
	if floor_texture:
		var floor_sprite := Sprite2D.new()
		floor_sprite.texture = floor_texture
		floor_sprite.global_position = center
		floor_sprite.z_index = -99
		floor_sprite.modulate = Color(1.0, 1.0, 1.0, 0.9)
		add_child(floor_sprite)

	var border := Line2D.new()
	border.width = 3.0
	border.default_color = Color(0.02, 0.018, 0.016, 0.82)
	border.closed = true
	border.z_index = -90
	border.add_point(center + Vector2(-ROOM_SIZE.x * 0.5, -ROOM_SIZE.y * 0.5))
	border.add_point(center + Vector2(ROOM_SIZE.x * 0.5, -ROOM_SIZE.y * 0.5))
	border.add_point(center + Vector2(ROOM_SIZE.x * 0.5, ROOM_SIZE.y * 0.5))
	border.add_point(center + Vector2(-ROOM_SIZE.x * 0.5, ROOM_SIZE.y * 0.5))
	add_child(border)

func _draw_room_mood_overlay(center: Vector2, room_type: String) -> void:
	var shade_color := Color(0.0, 0.0, 0.0, 0.18)
	var accent := _minimap_room_type_color(room_type)
	for side in ["top", "bottom"]:
		var strip := Polygon2D.new()
		strip.z_index = -96
		var y := -ROOM_SIZE.y * 0.5 if side == "top" else ROOM_SIZE.y * 0.5 - 92.0
		strip.polygon = PackedVector2Array([
			Vector2(-ROOM_SIZE.x * 0.5, y),
			Vector2(ROOM_SIZE.x * 0.5, y),
			Vector2(ROOM_SIZE.x * 0.5, y + 92.0),
			Vector2(-ROOM_SIZE.x * 0.5, y + 92.0)
		])
		strip.global_position = center
		strip.color = shade_color
		add_child(strip)
	var accent_line := Line2D.new()
	accent_line.width = 2.0
	accent_line.default_color = Color(accent.r, accent.g, accent.b, 0.28)
	accent_line.z_index = -95
	accent_line.closed = true
	accent_line.add_point(center + Vector2(-ROOM_SIZE.x * 0.5 + 18.0, -ROOM_SIZE.y * 0.5 + 18.0))
	accent_line.add_point(center + Vector2(ROOM_SIZE.x * 0.5 - 18.0, -ROOM_SIZE.y * 0.5 + 18.0))
	accent_line.add_point(center + Vector2(ROOM_SIZE.x * 0.5 - 18.0, ROOM_SIZE.y * 0.5 - 18.0))
	accent_line.add_point(center + Vector2(-ROOM_SIZE.x * 0.5 + 18.0, ROOM_SIZE.y * 0.5 - 18.0))
	add_child(accent_line)

func _draw_floor_grid(center: Vector2, room_type: String) -> void:
	var color := Color(1.0, 1.0, 1.0, 0.022)
	if room_type == "boss":
		color = Color(1.0, 0.2, 0.16, 0.032)
	elif room_type == "shop":
		color = Color(0.34, 0.72, 1.0, 0.03)
	elif room_type == "reward" or room_type == "support_reward" or room_type == "treasure" or room_type == "challenge":
		color = Color(1.0, 0.72, 0.22, 0.03)
	var step := 46.0
	for x in range(int(-ROOM_SIZE.x * 0.5), int(ROOM_SIZE.x * 0.5) + 1, int(step)):
		var line := Line2D.new()
		line.width = 1.0
		line.default_color = color
		line.z_index = -98
		line.add_point(center + Vector2(float(x), -ROOM_SIZE.y * 0.5))
		line.add_point(center + Vector2(float(x), ROOM_SIZE.y * 0.5))
		add_child(line)
	for y in range(int(-ROOM_SIZE.y * 0.5), int(ROOM_SIZE.y * 0.5) + 1, int(step)):
		var line := Line2D.new()
		line.width = 1.0
		line.default_color = color
		line.z_index = -98
		line.add_point(center + Vector2(-ROOM_SIZE.x * 0.5, float(y)))
		line.add_point(center + Vector2(ROOM_SIZE.x * 0.5, float(y)))
		add_child(line)

func _room_floor_color(room_type: String) -> Color:
	match room_type:
		"reward", "support_reward", "treasure":
			return Color(0.12, 0.105, 0.07, 1.0)
		"challenge":
			return Color(0.08, 0.065, 0.12, 1.0)
		"shop":
			return Color(0.07, 0.09, 0.12, 1.0)
		"boss":
			return Color(0.12, 0.04, 0.035, 1.0)
		_:
			return Color(0.065, 0.065, 0.065, 1.0)

func _draw_room_doors(center: Vector2, room_id: int) -> void:
	var grid := room_defs[room_id]["grid"] as Vector2i
	var door_dirs := [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]
	for dir in door_dirs:
		var target_room := _room_at_grid(grid + dir)
		if target_room == -1:
			continue
		var door := Polygon2D.new()
		var horizontal: bool = dir.x != 0
		var half := Vector2(18, 54) if horizontal else Vector2(54, 18)
		door.polygon = PackedVector2Array([
			Vector2(-half.x, -half.y),
			Vector2(half.x, -half.y),
			Vector2(half.x, half.y),
			Vector2(-half.x, half.y)
		])
		door.global_position = center + Vector2(dir) * (ROOM_SIZE * 0.5 - Vector2(16, 16))
		door.color = _door_color_for_target(target_room)
		door.z_index = -80
		add_child(door)
		var frame := Line2D.new()
		frame.width = 5.0
		frame.default_color = Color(0.04, 0.035, 0.03, 0.95)
		frame.closed = true
		frame.z_index = -79
		for point in door.polygon:
			frame.add_point(door.global_position + point)
		add_child(frame)
		var type_label := _door_type_label_for_target(target_room)
		if type_label != "":
			var label := Label.new()
			label.text = type_label
			label.global_position = door.global_position + Vector2(-float(type_label.length()) * 7.0, -14)
			label.add_theme_font_size_override("font_size", 13)
			label.add_theme_color_override("font_color", _minimap_color_for_room(target_room).lightened(0.2))
			label.z_index = -78
			add_child(label)

func _door_color_for_target(target_room: int) -> Color:
	match String(room_defs[target_room]["type"]):
		"treasure":
			return Color(0.66, 0.46, 0.14, 1.0)
		"shop":
			return Color(0.12, 0.34, 0.48, 1.0)
		"challenge":
			return Color(0.36, 0.16, 0.58, 1.0)
		"boss":
			return Color(0.42, 0.08, 0.06, 1.0)
		_:
			return Color(0.22, 0.17, 0.1, 1.0)

func _door_type_label_for_target(target_room: int) -> String:
	match String(room_defs[target_room]["type"]):
		"shop":
			return "商店"
		"boss":
			return "Boss"
		"reward":
			return "武器"
		"support_reward":
			return "营火"
		"elite":
			return "精英"
		"challenge":
			return "试炼"
		_:
			return ""

func _add_room_obstacles(center: Vector2, room_type: String) -> void:
	match room_type:
		"battle":
			_add_obstacle(center + Vector2(-120, -20), Vector2(64, 112), Color(0.16, 0.16, 0.15, 1.0))
			_add_obstacle(center + Vector2(130, 70), Vector2(96, 42), Color(0.22, 0.13, 0.06, 1.0))
		"elite":
			_add_obstacle(center + Vector2(-180, -96), Vector2(78, 78), Color(0.16, 0.15, 0.14, 1.0))
			_add_obstacle(center + Vector2(80, 0), Vector2(150, 34), Color(0.2, 0.13, 0.08, 1.0))
			_add_obstacle(center + Vector2(-20, 130), Vector2(76, 76), Color(0.16, 0.15, 0.14, 1.0))
		"boss":
			_add_obstacle(center + Vector2(-270, -132), Vector2(78, 78), Color(0.17, 0.14, 0.12, 1.0))
			_add_obstacle(center + Vector2(270, 132), Vector2(78, 78), Color(0.17, 0.14, 0.12, 1.0))
			_add_obstacle(center + Vector2(-260, 132), Vector2(62, 62), Color(0.15, 0.12, 0.1, 1.0))
		"reward", "support_reward", "treasure":
			_add_obstacle(center + Vector2(0, -130), Vector2(160, 34), Color(0.22, 0.18, 0.12, 1.0))
		"challenge":
			_add_obstacle(center + Vector2(-170, -90), Vector2(76, 76), Color(0.17, 0.1, 0.22, 1.0))
			_add_obstacle(center + Vector2(170, 90), Vector2(76, 76), Color(0.17, 0.1, 0.22, 1.0))
			_add_obstacle(center + Vector2(0, 0), Vector2(128, 30), Color(0.2, 0.12, 0.24, 1.0))
		"shop":
			_add_obstacle(center + Vector2(-210, -110), Vector2(130, 34), Color(0.1, 0.18, 0.22, 1.0))
			_add_obstacle(center + Vector2(210, -110), Vector2(130, 34), Color(0.1, 0.18, 0.22, 1.0))

func _add_obstacle(center: Vector2, size: Vector2, color: Color) -> void:
	var body := StaticBody2D.new()
	body.global_position = center
	body.add_to_group("navigation_obstacle")
	body.set_meta("avoid_radius", maxf(size.x, size.y) * 0.72)
	add_child(body)
	var shape := CollisionShape2D.new()
	var rect_shape := RectangleShape2D.new()
	rect_shape.size = size
	shape.shape = rect_shape
	body.add_child(shape)
	var obstacle := NavigationObstacle2D.new()
	obstacle.vertices = PackedVector2Array([
		Vector2(-size.x * 0.5, -size.y * 0.5),
		Vector2(size.x * 0.5, -size.y * 0.5),
		Vector2(size.x * 0.5, size.y * 0.5),
		Vector2(-size.x * 0.5, size.y * 0.5)
	])
	body.add_child(obstacle)
	var visual := Polygon2D.new()
	visual.polygon = PackedVector2Array([
		Vector2(-size.x * 0.5, -size.y * 0.5),
		Vector2(size.x * 0.5, -size.y * 0.5),
		Vector2(size.x * 0.5, size.y * 0.5),
		Vector2(-size.x * 0.5, size.y * 0.5)
	])
	visual.color = color
	visual.z_index = -30
	body.add_child(visual)
	var shadow := Polygon2D.new()
	shadow.polygon = PackedVector2Array([
		Vector2(-size.x * 0.5 + 12.0, size.y * 0.5),
		Vector2(size.x * 0.5 + 18.0, size.y * 0.5),
		Vector2(size.x * 0.5 + 36.0, size.y * 0.5 + 18.0),
		Vector2(-size.x * 0.5 + 28.0, size.y * 0.5 + 18.0)
	])
	shadow.color = Color(0.0, 0.0, 0.0, 0.22)
	shadow.z_index = -31
	body.add_child(shadow)

func _add_room_light(center: Vector2, room_type: String) -> void:
	var light := PointLight2D.new()
	light.texture = _make_radial_light_texture()
	light.global_position = center
	light.energy = 0.36
	light.texture_scale = 7.4
	match room_type:
		"reward", "support_reward":
			light.color = Color(1.0, 0.68, 0.24, 1.0)
			light.energy = 0.52
		"shop":
			light.color = Color(0.36, 0.82, 1.0, 1.0)
			light.energy = 0.48
		"challenge":
			light.color = Color(0.72, 0.42, 1.0, 1.0)
			light.energy = 0.48
		"boss":
			light.color = Color(1.0, 0.18, 0.12, 1.0)
			light.energy = 0.46
		_:
			light.color = Color(0.48, 0.62, 0.86, 1.0)
	add_child(light)

func _add_room_decor(center: Vector2, room_type: String) -> void:
	match room_type:
		"shop":
			_add_decor_sprite(75, center + Vector2(-350, -178), 2.0)
			_add_decor_sprite(63, center + Vector2(350, -176), 2.0)
		"reward", "support_reward", "treasure":
			_add_decor_sprite(56, center + Vector2(-330, -176), 2.1)
		"boss":
			_add_decor_sprite(122, center + Vector2(-350, -176), 2.0)
			_add_decor_sprite(122, center + Vector2(350, -176), 2.0)
		"elite", "challenge":
			_add_decor_sprite(69, center + Vector2(-348, 172), 2.0)
		_:
			pass

func _add_decor_sprite(tile_id: int, world_position: Vector2, visual_scale: float = 2.0) -> void:
	var texture := _load_theme_texture("%s/tile_%04d.png" % [KENNEY_TILE_DIR, tile_id])
	if texture == null:
		return
	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.global_position = world_position
	sprite.scale = Vector2.ONE * visual_scale
	sprite.z_index = -22
	sprite.modulate = Color(0.9, 0.88, 0.82, 0.55)
	add_child(sprite)

func _make_radial_light_texture() -> Texture2D:
	var image := Image.create(96, 96, false, Image.FORMAT_RGBA8)
	var center := Vector2(47.5, 47.5)
	for y in range(96):
		for x in range(96):
			var distance := Vector2(x, y).distance_to(center) / 48.0
			var alpha := clampf(1.0 - distance, 0.0, 1.0)
			image.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha * alpha))
	return ImageTexture.create_from_image(image)

func _floor_texture_path(room_type: String) -> String:
	match room_type:
		"reward":
			return "%s/floor_reward.png" % VISUAL_STYLE_DIR
		"support_reward":
			return "%s/floor_support_reward.png" % VISUAL_STYLE_DIR
		"treasure":
			return "%s/floor_treasure.png" % VISUAL_STYLE_DIR
		"shop":
			return "%s/floor_shop.png" % VISUAL_STYLE_DIR
		"challenge":
			return "%s/floor_challenge.png" % VISUAL_STYLE_DIR
		"elite":
			return "%s/floor_elite.png" % VISUAL_STYLE_DIR
		"boss":
			return "%s/floor_boss.png" % VISUAL_STYLE_DIR
		_:
			return "%s/floor_battle.png" % VISUAL_STYLE_DIR

func _load_theme_texture(path: String) -> Texture2D:
	if theme_texture_cache.has(path):
		return theme_texture_cache[path]
	if ResourceLoader.exists(path):
		var texture := load(path) as Texture2D
		if texture:
			theme_texture_cache[path] = texture
			return texture
	var image := Image.new()
	var error := image.load(ProjectSettings.globalize_path(path))
	if error != OK:
		return null
	var image_texture := ImageTexture.create_from_image(image)
	theme_texture_cache[path] = image_texture
	return image_texture

func _spawn_player() -> void:
	player = PLAYER_SCENE.instantiate() as Player
	add_child(player)
	player.global_position = _room_center(0) + Vector2(-280, 0)
	player.equip_primary_weapon("basic_sword")
	player.dash_cooldown = 0.8
	player.hp_changed.connect(_on_player_hp_changed)
	player.enemy_hit.connect(_on_player_enemy_hit)
	player.combat_feedback.connect(_on_player_combat_feedback)
	player.parry_burst.connect(_spawn_parry_feedback)
	player.perfect_dodge_triggered.connect(_spawn_perfect_dodge_feedback)
	player.execution_triggered.connect(_on_player_execution_triggered)
	previous_player_hp = player.current_hp

func _setup_camera() -> void:
	camera = CameraManager.new()
	camera.name = "DungeonCamera"
	camera.enabled = true
	camera.zoom = Vector2.ONE
	camera.max_offset = Vector2(7.0, 7.0)
	camera.max_roll = 0.012
	camera.trauma_reduction_rate = 7.8
	camera.screen_shake_enabled = true
	add_child(camera)
	camera.global_position = _room_center(current_room_id)
	camera.base_position = camera.global_position

func _setup_hud() -> void:
	var player_hud := PLAYER_HUD_SCENE.instantiate()
	add_child(player_hud)
	boss_hud = BOSS_HUD_SCENE.instantiate() as CanvasLayer
	add_child(boss_hud)

	hud_layer = CanvasLayer.new()
	add_child(hud_layer)

	room_label = Label.new()
	room_label.position = Vector2(410, 18)
	room_label.size = Vector2(460, 28)
	room_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	room_label.add_theme_font_size_override("font_size", 18)
	room_label.modulate = Color(0.94, 0.88, 0.72, 0.92)
	hud_layer.add_child(room_label)
	current_room_icon = TextureRect.new()
	current_room_icon.position = Vector2(590, 18)
	current_room_icon.size = Vector2(28, 28)
	current_room_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	current_room_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	current_room_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer.add_child(current_room_icon)

	hint_label = Label.new()
	hint_label.position = Vector2(340, 46)
	hint_label.size = Vector2(600, 24)
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.add_theme_font_size_override("font_size", 13)
	hint_label.modulate = Color(0.95, 0.88, 0.64, 0.86)
	hud_layer.add_child(hint_label)

	resource_label = Label.new()
	resource_label.position = Vector2(28, 122)
	resource_label.add_theme_font_size_override("font_size", 14)
	resource_label.modulate = Color(1.0, 0.86, 0.32, 1.0)
	resource_label.visible = false
	hud_layer.add_child(resource_label)
	_install_resource_icons()
	_update_resource_label()

	pickup_banner = Label.new()
	pickup_banner.position = Vector2(420, 142)
	pickup_banner.size = Vector2(440, 80)
	pickup_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pickup_banner.add_theme_font_size_override("font_size", 36)
	pickup_banner.modulate = Color(1, 1, 1, 0)
	hud_layer.add_child(pickup_banner)
	_create_debug_overlay()
	_create_result_overlay()
	_create_start_overlay()

	_create_minimap()

func _create_start_overlay() -> void:
	start_panel = PanelContainer.new()
	start_panel.visible = false
	start_panel.position = Vector2(330, 135)
	start_panel.size = Vector2(620, 360)
	hud_layer.add_child(start_panel)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 34)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_right", 34)
	margin.add_theme_constant_override("margin_bottom", 28)
	start_panel.add_child(margin)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	margin.add_child(vbox)
	var title := Label.new()
	title.text = "地牢武器试炼"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 38)
	vbox.add_child(title)
	var desc := Label.new()
	desc.text = "6 房短局：战斗 -> 武器 -> 战斗 -> 商店 -> 精英 -> Boss\nWASD/方向键移动   J 攻击   Space 闪避   F 选择/换武器\n红光闪避，黄光打后摇。Tab 调试统计，R 结算后重开"
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.add_theme_font_size_override("font_size", 18)
	vbox.add_child(desc)
	var start := Label.new()
	start.text = "按 [Enter] 或 [Space] 开始"
	start.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	start.add_theme_font_size_override("font_size", 24)
	start.modulate = Color(1.0, 0.82, 0.22, 1.0)
	vbox.add_child(start)

func _show_start_overlay() -> void:
	run_started = false
	if player:
		player.set_physics_process(false)
		player.velocity = Vector2.ZERO
	_set_active_enemies_paused(true)
	if start_panel:
		start_panel.visible = true

func _start_run() -> void:
	run_started = true
	run_start_msec = Time.get_ticks_msec()
	room_start_msec = run_start_msec
	if start_panel:
		start_panel.visible = false
	if player:
		player.set_physics_process(true)
	_set_active_enemies_paused(false)
	_show_pickup_banner("开始试炼")

func _create_debug_overlay() -> void:
	debug_panel = PanelContainer.new()
	debug_panel.visible = false
	debug_panel.position = Vector2(910, 118)
	debug_panel.size = Vector2(350, 326)
	hud_layer.add_child(debug_panel)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_bottom", 8)
	debug_panel.add_child(margin)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	margin.add_child(vbox)
	debug_label = Label.new()
	debug_label.add_theme_font_size_override("font_size", 14)
	vbox.add_child(debug_label)
	var row_one := HBoxContainer.new()
	row_one.add_theme_constant_override("separation", 6)
	vbox.add_child(row_one)
	row_one.add_child(_make_debug_button("换武器", Callable(self, "_debug_grant_weapon")))
	row_one.add_child(_make_debug_button("刷敌", Callable(self, "_debug_spawn_enemy")))
	var row_two := HBoxContainer.new()
	row_two.add_theme_constant_override("separation", 6)
	vbox.add_child(row_two)
	row_two.add_child(_make_debug_button("跳房", Callable(self, "_debug_jump_next_room")))
	row_two.add_child(_make_debug_button("Boss", Callable(self, "_debug_enter_boss")))
	row_two.add_child(_make_debug_button("重开", Callable(self, "_debug_restart_run")))
	var row_three := HBoxContainer.new()
	row_three.add_theme_constant_override("separation", 6)
	vbox.add_child(row_three)
	row_three.add_child(_make_debug_button("判定框", Callable(self, "_debug_toggle_hitboxes")))

func _make_debug_button(text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(96, 28)
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(callback)
	return button

func _debug_toggle_hitboxes() -> void:
	if player == null:
		return
	debug_hitboxes_enabled = not debug_hitboxes_enabled
	player.show_attack_range = debug_hitboxes_enabled
	for enemy in active_enemies:
		if is_instance_valid(enemy):
			enemy.show_attack_hitbox_debug = debug_hitboxes_enabled
	_show_pickup_banner("判定框：%s" % ("开" if debug_hitboxes_enabled else "关"))

func _install_resource_icons() -> void:
	_add_hud_icon("CoinIcon", "icon_coin", Vector2(24, 120), Vector2(26, 26))
	coin_label = _make_hud_value_label(Vector2(52, 122), Color(1.0, 0.86, 0.32, 1.0))
	hud_layer.add_child(coin_label)

func _add_hud_icon(node_name: String, icon_id: String, position_value: Vector2, size_value: Vector2) -> void:
	var icon := TextureRect.new()
	icon.name = node_name
	icon.texture = _load_theme_texture(_ui_icon_path(icon_id))
	icon.position = position_value
	icon.size = size_value
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer.add_child(icon)

func _make_hud_value_label(position_value: Vector2, color: Color) -> Label:
	var label := Label.new()
	label.position = position_value
	label.size = Vector2(46, 24)
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.9))
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	return label

func _create_result_overlay() -> void:
	result_panel = PanelContainer.new()
	result_panel.visible = false
	result_panel.position = Vector2(390, 190)
	result_panel.size = Vector2(500, 260)
	hud_layer.add_child(result_panel)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_bottom", 24)
	result_panel.add_child(margin)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	margin.add_child(vbox)
	result_title = Label.new()
	result_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_title.add_theme_font_size_override("font_size", 34)
	vbox.add_child(result_title)
	result_detail = Label.new()
	result_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_detail.add_theme_font_size_override("font_size", 18)
	vbox.add_child(result_detail)
	var restart := Label.new()
	restart.text = "按 [R] 重新开始"
	restart.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	restart.add_theme_font_size_override("font_size", 20)
	vbox.add_child(restart)

func _create_minimap() -> void:
	var size := Vector2(22, 22)
	for room_id in room_defs.keys():
		var grid := room_defs[room_id]["grid"] as Vector2i
		var cell := TextureRect.new()
		cell.position = Vector2(1082 + grid.x * 28, 32 + grid.y * 28)
		cell.size = size
		cell.texture = _load_theme_texture(_ui_icon_path(_room_icon_id(String(room_defs[room_id]["type"]))))
		cell.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		cell.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		cell.modulate = Color(1.0, 1.0, 1.0, 0.0)
		hud_layer.add_child(cell)
		minimap_cells[int(room_id)] = cell

func _enter_room(room_id: int) -> void:
	current_room_id = room_id
	current_reward_altar = null
	current_weapon_pickup = null
	current_shop_item = null
	visited_rooms[room_id] = true
	room_start_msec = Time.get_ticks_msec()
	room_hits = 0
	room_damage_taken = 0
	room_damage_dealt = 0
	var room_name := String(room_defs[room_id]["name"])
	var room_type := String(room_defs[room_id]["type"])
	room_label.text = room_name
	if current_room_icon:
		current_room_icon.texture = _load_theme_texture(_ui_icon_path(_room_icon_id(room_type)))
	_update_minimap()
	if bool(cleared_rooms.get(room_id, false)) and room_type != "shop":
		if _room_has_reward_altars(room_id):
			hint_label.text = "奖励仍在：靠近按 [F]。%s" % _available_exit_summary()
		else:
			hint_label.text = "房间已清理。%s" % _available_exit_summary()
		return
	if room_type == "reward" or room_type == "support_reward" or room_type == "treasure":
		cleared_rooms[room_id] = true
		if room_type == "treasure":
			hint_label.text = "宝物房：奖励可选，靠近按 [F]，也可以直接离开。"
		else:
			hint_label.text = "祭坛房：奖励可选，靠近按 [F]。%s" % _available_exit_summary()
		if not spawned_rooms.has(room_id) and not _room_has_reward_altars(room_id):
			_spawn_reward_altars(_room_center(room_id))
	elif room_type == "shop":
		cleared_rooms[room_id] = true
		hint_label.text = "商店：靠近商品按 [F] 购买。%s" % _available_exit_summary()
		if not spawned_rooms.has(room_id):
			_spawn_shop_items(_room_center(room_id))
	elif room_type == "boss":
		cleared_rooms[room_id] = false
		hint_label.text = "小 Boss：红光用闪避，黄光三连后会露出大硬直。"
		_show_pickup_banner("Boss：红闪黄打")
		if not spawned_rooms.has(room_id):
			_spawn_room_enemies(room_id)
	elif not spawned_rooms.has(room_id):
		cleared_rooms[room_id] = false
		hint_label.text = _combat_hint_for_room(room_type)
		_spawn_room_enemies(room_id)
	elif _room_has_reward_altars(room_id):
		hint_label.text = "奖励可选：靠近按 [F]，也可以直接离开。"
	else:
		hint_label.text = "房间已清理。%s" % _available_exit_summary()

func _spawn_room_enemies(room_id: int) -> void:
	spawned_rooms[room_id] = true
	active_enemies.clear()
	var center := _room_center(room_id)
	var room_type := String(room_defs[room_id]["type"])
	if room_type == "boss":
		_play_event_tone(center, 92.0, 0.42, -8.0, 0.5)
		var boss := _spawn_enemy("boss", center + Vector2(150, 0), 160, 12)
		if boss_hud and boss_hud.has_method("setup"):
			boss_hud.call("setup", boss)
		return
	if room_type == "elite":
		_spawn_elite_wave(center, int(room_defs[room_id].get("wave", 0)))
	else:
		_spawn_battle_wave(center, int(room_defs[room_id].get("wave", 0)))

func _spawn_battle_wave(center: Vector2, wave_index: int) -> void:
	match wave_index:
		1:
			_spawn_enemy("melee", center + Vector2(-150, -100), 36, 7)
			_spawn_enemy("melee", center + Vector2(-70, 120), 36, 7)
			_spawn_enemy("ranged", center + Vector2(260, 10), 32, 6)
		2:
			_spawn_enemy("shield", center + Vector2(-40, 118), 54, 8)
			_spawn_enemy("ranged", center + Vector2(280, -96), 32, 6)
			_spawn_enemy("melee", center + Vector2(150, 142), 36, 7)
		_:
			_spawn_enemy("melee", center + Vector2(60, -116), 34, 7)
			_spawn_enemy("melee", center + Vector2(170, 104), 34, 7)
			_spawn_enemy("ranged", center + Vector2(300, -48), 30, 6)

func _spawn_elite_wave(center: Vector2, wave_index: int) -> void:
	match wave_index:
		1:
			_spawn_enemy("shield", center + Vector2(-40, -78), 88, 10)
			_spawn_enemy("shield", center + Vector2(90, 126), 78, 9)
			_spawn_enemy("ranged", center + Vector2(286, -120), 46, 7)
			_spawn_enemy("melee", center + Vector2(-260, 128), 44, 8)
		_:
			_spawn_enemy("shield", center + Vector2(-42, -70), 92, 10)
			_spawn_enemy("ranged", center + Vector2(290, -126), 44, 7)
			_spawn_enemy("ranged", center + Vector2(248, 122), 40, 7)
			_spawn_enemy("melee", center + Vector2(-244, 120), 44, 8)

func _spawn_challenge_wave(center: Vector2, wave_index: int) -> void:
	match wave_index:
		1:
			_spawn_enemy("dasher", center + Vector2(-224, -130), 62, 10)
			_spawn_enemy("dasher", center + Vector2(214, 132), 62, 10)
			_spawn_enemy("ranged", center + Vector2(286, -110), 46, 8)
			_spawn_enemy("shield", center + Vector2(-18, 96), 86, 11)
		_:
			_spawn_enemy("shield", center + Vector2(-70, -82), 84, 11)
			_spawn_enemy("ranged", center + Vector2(270, -138), 44, 8)
			_spawn_enemy("ranged", center + Vector2(266, 132), 44, 8)
			_spawn_enemy("melee", center + Vector2(-260, 120), 48, 8)
			_spawn_enemy("dasher", center + Vector2(84, 152), 60, 10)

func _combat_hint_for_room(room_type: String) -> String:
	match room_type:
		"elite":
			return "精英房：路线每局会变化，利用掩体挡远程，先处理冲刺兵。"
		_:
			return "房门锁定：清完敌人后探索相邻房间。"

func _available_exit_summary() -> String:
	var current_grid := room_defs[current_room_id]["grid"] as Vector2i
	var exits: Array[String] = []
	var directions := {
		Vector2i.RIGHT: "右",
		Vector2i.LEFT: "左",
		Vector2i.UP: "上",
		Vector2i.DOWN: "下"
	}
	for dir in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]:
		var target_room := _room_at_grid(current_grid + dir)
		if target_room == -1:
			continue
		var label := "%s:%s" % [String(directions[dir]), _room_exit_name(target_room)]
		exits.append(label)
	if exits.is_empty():
		return "没有相邻出口。"
	return "出口 " + "  ".join(exits)

func _room_exit_name(room_id: int) -> String:
	var room_type := String(room_defs[room_id]["type"])
	var result := ""
	match room_type:
		"battle":
			result = "战斗"
		"elite":
			result = "精英"
		"reward":
			result = "武器"
		"support_reward":
			result = "营火"
		"treasure":
			result = "宝物"
		"shop":
			result = "商店"
		"challenge":
			result = "试炼"
		"boss":
			result = "Boss"
		_:
			result = String(room_defs[room_id]["name"])
	return result

func _spawn_enemy(kind: String, spawn_position: Vector2, hp: int, damage: int) -> Enemy:
	var enemy := ENEMY_SCENE.instantiate() as Enemy
	add_child(enemy)
	enemy.global_position = spawn_position
	enemy.set_arena_bounds(_room_center(current_room_id), _enemy_room_half_size())
	enemy.show_attack_hitbox_debug = debug_hitboxes_enabled
	enemy.configure_stats(hp, damage, kind)
	enemy.enemy_died.connect(_on_enemy_died)
	active_enemies.append(enemy)
	return enemy

func _spawn_loot_orb(orb_type: String, amount: int, orb_position: Vector2) -> void:
	var orb: Area2D = LOOT_ORB_SCRIPT.new()
	add_child(orb)
	orb.global_position = orb_position
	orb.setup(orb_type, amount, self, player)

func _spawn_room_clear_loot(center: Vector2, room_type: String) -> void:
	var drops: Array[Dictionary] = []
	match room_type:
		"elite":
			drops.append({"type": "score", "amount": randi_range(9, 12)})
			if player and player.current_hp <= player.max_hp * 0.55:
				drops.append({"type": "heal", "amount": 8})
		"battle":
			drops.append({"type": "score", "amount": randi_range(4, 6)})
			var bonus_roll := randf()
			if bonus_roll < 0.24:
				drops.append({"type": "heal", "amount": 6})
		_:
			return
	var start_x := -float(drops.size() - 1) * 18.0
	for index in range(drops.size()):
		var drop := drops[index]
		var offset := Vector2(start_x + float(index) * 36.0, 54.0 + randf_range(-8.0, 8.0))
		_spawn_loot_orb(String(drop.get("type", "score")), int(drop.get("amount", 1)), center + offset)

func add_score_shards(amount: int) -> void:
	score_shards += amount
	_update_resource_label()

func show_small_toast(text: String) -> void:
	_show_pickup_banner(text)

func _update_resource_label() -> void:
	if resource_label:
		resource_label.text = "金币 %d" % score_shards
	if coin_label:
		coin_label.text = "%d" % score_shards

func _spawn_shop_items(center: Vector2) -> void:
	spawned_rooms[current_room_id] = true
	shop_items.clear()
	_make_shopkeeper(center + Vector2(0, -142))
	var stock := _roll_shop_stock()
	var positions := [center + Vector2(-170, 32), center + Vector2(0, 32), center + Vector2(170, 32)]
	for index in range(mini(stock.size(), positions.size())):
		_make_shop_item(positions[index], stock[index])

func _roll_shop_stock() -> Array[Dictionary]:
	var weapons: Array[Dictionary] = []
	for weapon in EQUIPMENT_DB.get_reward_weapons():
		if player == null or String(weapon.get("display_name", "")) != player.get_primary_weapon_name():
			weapons.append(weapon)
	if weapons.is_empty():
		weapons = EQUIPMENT_DB.get_reward_weapons()
	weapons.shuffle()
	var passives := EQUIPMENT_DB.get_support_rewards()
	passives.shuffle()
	var passive := passives[0]
	if String(passive.get("kind", "")) == "heal" and passives.size() > 1:
		passive = passives[1]
	var build_offer := _make_shop_equipment_offer(weapons[0])
	var second_offer := _make_shop_equipment_offer(passive)
	return [
		{"id": "shop_heal", "display_name": "红药瓶", "kind": "heal", "price": 8, "role": "回复", "stat_line": "回复 30 HP", "description": "低价补状态。"},
		second_offer,
		build_offer
	]

func _make_shop_equipment_offer(data: Dictionary) -> Dictionary:
	var offer := data.duplicate(true)
	if String(offer.get("kind", "")) == "weapon":
		offer["price"] = 22
	else:
		offer["price"] = 18
	return offer

func _make_shopkeeper(shopkeeper_position: Vector2) -> void:
	var keeper := Node2D.new()
	keeper.name = "Shopkeeper"
	keeper.global_position = shopkeeper_position
	add_child(keeper)
	var cloak := Polygon2D.new()
	cloak.polygon = PackedVector2Array([
		Vector2(-34, 38),
		Vector2(34, 38),
		Vector2(24, -22),
		Vector2(0, -48),
		Vector2(-24, -22)
	])
	cloak.color = Color(0.05, 0.06, 0.08, 1.0)
	cloak.z_index = 8
	keeper.add_child(cloak)
	var face := Polygon2D.new()
	face.polygon = _circle_points(15.0, 18)
	face.color = Color(0.92, 0.82, 0.62, 1.0)
	face.position = Vector2(0, -18)
	face.z_index = 9
	keeper.add_child(face)
	var label := Label.new()
	label.text = "黑石商人"
	label.position = Vector2(-56, 44)
	label.size = Vector2(112, 28)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 16)
	label.modulate = Color(0.72, 0.92, 1.0, 1.0)
	keeper.add_child(label)

func _make_shop_item(item_position: Vector2, item_data: Dictionary) -> void:
	var item_area := Area2D.new()
	item_area.name = "ShopItem"
	item_area.global_position = item_position
	item_area.set_meta("shop_data", item_data)
	add_child(item_area)
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 50.0
	shape.shape = circle
	item_area.add_child(shape)
	var mat := Polygon2D.new()
	mat.polygon = PackedVector2Array([Vector2(-54, 34), Vector2(54, 34), Vector2(40, 54), Vector2(-40, 54)])
	mat.color = Color(0.08, 0.1, 0.12, 1.0)
	mat.z_index = 4
	item_area.add_child(mat)
	var glow := Polygon2D.new()
	glow.polygon = _diamond_points(Vector2.ZERO, Vector2(32, 24))
	glow.color = _shop_item_color(item_data).darkened(0.08)
	glow.modulate.a = 0.5
	glow.z_index = 5
	item_area.add_child(glow)
	var icon := Polygon2D.new()
	icon.polygon = _reward_shape(_shop_item_shape(item_data))
	icon.color = _shop_item_color(item_data)
	icon.position = Vector2(0, -16)
	icon.z_index = 9
	item_area.add_child(icon)
	var label := Label.new()
	label.text = "%s\n%dG  [F]" % [
		String(item_data.get("display_name", "商品")),
		int(item_data.get("price", 0))
	]
	label.position = Vector2(-82, 50)
	label.size = Vector2(164, 52)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 12)
	label.modulate = Color(0.9, 0.94, 0.88, 1.0)
	item_area.add_child(label)
	var bob := create_tween().set_loops()
	bob.tween_property(icon, "position:y", -23.0, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	bob.tween_property(icon, "position:y", -16.0, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	item_area.body_entered.connect(_on_shop_item_body_entered.bind(item_area))
	item_area.body_exited.connect(_on_shop_item_body_exited.bind(item_area))
	shop_items.append(item_area)

func _shop_item_color(item_data: Dictionary) -> Color:
	match String(item_data.get("kind", "")):
		"heal":
			return Color(1.0, 0.2, 0.14, 1.0)
		_:
			return EQUIPMENT_DB.get_item_color(String(item_data.get("id", "")))

func _shop_item_shape(item_data: Dictionary) -> String:
	match String(item_data.get("kind", "")):
		"heal":
			return "heart"
		_:
			return EQUIPMENT_DB.get_item_shape(String(item_data.get("id", "")))

func _spawn_reward_altars(center: Vector2) -> void:
	spawned_rooms[current_room_id] = true
	var room_type := String(room_defs[current_room_id]["type"])
	if _room_has_reward_altars(current_room_id):
		return
	if room_type != "treasure" and room_type != "elite":
		return
	var rewards := _roll_reward_choices(room_type)
	if room_type == "treasure":
		rewards = _roll_reward_choices("battle")
	if rewards.is_empty():
		return
	rewards.shuffle()
	if room_type == "treasure" and rewards.size() >= 2:
		_make_reward_altar(center + Vector2(-140, 18), rewards[0])
		_make_reward_altar(center + Vector2(140, 18), rewards[1])
		return
	if rewards.size() >= 2 and room_type == "elite":
		_make_reward_altar(center + Vector2(-140, 18), rewards[0])
		_make_reward_altar(center + Vector2(140, 18), rewards[1])
		return
	_make_reward_altar(center + Vector2(0, 18), rewards[0])

func _roll_reward_choices(room_type: String) -> Array[Dictionary]:
	if room_type == "support_reward":
		return EQUIPMENT_DB.get_support_rewards()
	if room_type == "battle" or room_type == "elite":
		var result: Array[Dictionary] = []
		var weapons := EQUIPMENT_DB.get_reward_weapons()
		weapons.shuffle()
		var supports := _non_heal_support_rewards()
		supports.shuffle()
		if room_type == "elite":
			_append_unique_reward(result, _normalize_equipment_reward(weapons[0]))
			_append_unique_reward(result, _normalize_equipment_reward(supports[0]))
		else:
			_append_unique_reward(result, _normalize_equipment_reward(weapons[0]))
		for weapon in weapons:
			_append_unique_reward(result, _normalize_equipment_reward(weapon))
			if result.size() >= 2:
				return result
		for support in supports:
			_append_unique_reward(result, _normalize_equipment_reward(support))
			if result.size() >= 2:
				return result
		return result
	return EQUIPMENT_DB.get_reward_weapons()

func _append_unique_reward(result: Array[Dictionary], reward: Dictionary) -> void:
	if reward.is_empty():
		return
	var reward_id := String(reward.get("id", ""))
	for existing in result:
		if String(existing.get("id", "")) == reward_id:
			return
	result.append(reward)

func _normalize_equipment_reward(data: Dictionary) -> Dictionary:
	var reward := data.duplicate(true)
	reward["rarity"] = reward.get("rarity", "white")
	reward["tags"] = reward.get("tags", [])
	return reward

func _non_heal_support_rewards() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for support in EQUIPMENT_DB.get_support_rewards():
		if String(support.get("kind", "")) != "heal":
			result.append(support)
	return result

func _make_reward_altar(altar_position: Vector2, reward_data: Dictionary) -> void:
	var altar := Area2D.new()
	altar.name = "RewardAltar"
	altar.global_position = altar_position
	altar.add_to_group("reward_altars")
	altar.set_meta("room_id", current_room_id)
	altar.set_meta("reward_data", reward_data.duplicate(true))
	altar.set_meta("reward_id", String(reward_data["id"]))
	altar.set_meta("reward_name", String(reward_data["display_name"]))
	altar.set_meta("reward_kind", String(reward_data["kind"]))
	altar.set_meta("reward_summary", String(reward_data.get("stat_line", "")))
	add_child(altar)

	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 54.0
	shape.shape = circle
	altar.add_child(shape)

	var pedestal := Polygon2D.new()
	pedestal.polygon = PackedVector2Array([
		Vector2(-48, 30),
		Vector2(48, 30),
		Vector2(34, 52),
		Vector2(-34, 52)
	])
	pedestal.color = Color(0.18, 0.16, 0.13, 1.0)
	pedestal.z_index = 4
	altar.add_child(pedestal)

	var glow := Polygon2D.new()
	glow.polygon = _diamond_points(Vector2.ZERO, Vector2(36, 28))
	glow.color = _reward_color(reward_data).darkened(0.1)
	glow.modulate.a = 0.52
	glow.z_index = 5
	altar.add_child(glow)

	var frame_texture := _load_theme_texture(_reward_frame_path(reward_data))
	if frame_texture:
		var frame := Sprite2D.new()
		frame.texture = frame_texture
		frame.position = Vector2(0, 80)
		frame.z_index = 6
		altar.add_child(frame)

	var item := Sprite2D.new()
	item.texture = _load_theme_texture(_ui_icon_path(_reward_icon_id(reward_data)))
	item.modulate = _reward_color(reward_data).lightened(0.06)
	item.z_index = 9
	item.position = Vector2(0, -18)
	item.scale = Vector2(1.08, 1.08)
	altar.add_child(item)

	var label := Label.new()
	label.text = "%s\n%s  [F]" % [
		String(reward_data["display_name"]),
		_reward_short_keyword(reward_data)
	]
	label.position = Vector2(-86, 56)
	label.size = Vector2(172, 52)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 12)
	label.modulate = Color(0.94, 0.88, 0.68, 1.0)
	label.z_index = 14
	altar.add_child(label)

	var bob := create_tween().set_loops()
	bob.tween_property(item, "position:y", -26.0, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	bob.tween_property(item, "position:y", -18.0, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	altar.body_entered.connect(_on_reward_altar_body_entered.bind(altar))
	altar.body_exited.connect(_on_reward_altar_body_exited.bind(altar))
	reward_altars.append(altar)

func _reward_icon_id(reward_data: Dictionary) -> String:
	var kind := String(reward_data.get("kind", ""))
	if kind == "weapon":
		return "icon_weapon"
	if kind == "heal":
		return "icon_hp"
	if kind == "key":
		return "icon_key"
	return "icon_reward_passive"

func _reward_short_keyword(reward_data: Dictionary) -> String:
	var kind := String(reward_data.get("kind", ""))
	match kind:
		"weapon":
			return "武器"
		"heal":
			return "回复"
		"key":
			return "钥匙"
		_:
			return "被动"

func _shorten_reward_line(text: String, max_chars: int) -> String:
	if text.length() <= max_chars:
		return text
	return text.substr(0, maxi(max_chars - 3, 1)) + "..."

func _room_has_reward_altars(room_id: int) -> bool:
	for node in get_tree().get_nodes_in_group("reward_altars"):
		if is_instance_valid(node) and not node.is_queued_for_deletion() and int(node.get_meta("room_id", -1)) == room_id:
			return true
	return false

func _reward_color(reward_data: Dictionary) -> Color:
	return EQUIPMENT_DB.get_item_color(String(reward_data.get("id", "")))

func _reward_shape_id(reward_data: Dictionary) -> String:
	return EQUIPMENT_DB.get_item_shape(String(reward_data.get("id", "")))

func _reward_frame_path(reward_data: Dictionary) -> String:
	match String(reward_data.get("kind", "")):
		"weapon":
			return "%s/reward_frame_weapon.png" % VISUAL_STYLE_DIR
		"heal", "key":
			return "%s/reward_frame_passive.png" % VISUAL_STYLE_DIR
		_:
			return "%s/reward_frame_passive.png" % VISUAL_STYLE_DIR

func _reward_shape(shape_id: String) -> PackedVector2Array:
	match shape_id:
		"dagger":
			return PackedVector2Array([Vector2(-9, 22), Vector2(12, -36), Vector2(24, -28), Vector2(4, 30)])
		"spear":
			return PackedVector2Array([Vector2(-6, 38), Vector2(8, 38), Vector2(8, -18), Vector2(22, -36), Vector2(0, -56), Vector2(-22, -36), Vector2(-8, -18)])
		"axe":
			return PackedVector2Array([Vector2(-8, 40), Vector2(6, 40), Vector2(10, -10), Vector2(36, -28), Vector2(42, -2), Vector2(12, 8), Vector2(4, -26), Vector2(-18, -30), Vector2(-24, -8), Vector2(-4, 0)])
		"heart":
			return PackedVector2Array([Vector2(0, 26), Vector2(-26, 2), Vector2(-18, -20), Vector2(0, -10), Vector2(18, -20), Vector2(26, 2)])
		"boots":
			return PackedVector2Array([Vector2(-24, -4), Vector2(0, -16), Vector2(16, -4), Vector2(28, 18), Vector2(-12, 18)])
		"key":
			return PackedVector2Array([Vector2(-26, -4), Vector2(-8, -22), Vector2(12, -14), Vector2(12, -2), Vector2(34, -2), Vector2(34, 8), Vector2(24, 8), Vector2(24, 18), Vector2(14, 18), Vector2(14, 8), Vector2(-8, 8)])
		"charm", "diamond":
			return _diamond_points(Vector2.ZERO, Vector2(22, 28))
		_:
			return PackedVector2Array([Vector2(-13, 30), Vector2(38, -42), Vector2(54, -30), Vector2(4, 42)])

func _circle_points(radius: float, steps: int) -> PackedVector2Array:
	var points := PackedVector2Array()
	for index in range(steps):
		var angle := TAU * float(index) / float(steps)
		points.append(Vector2(cos(angle) * radius, sin(angle) * radius))
	return points

func _diamond_points(center: Vector2, radius: Vector2) -> PackedVector2Array:
	return PackedVector2Array([
		center + Vector2(0, -radius.y),
		center + Vector2(radius.x, 0),
		center + Vector2(0, radius.y),
		center + Vector2(-radius.x, 0)
	])

func _on_reward_altar_body_entered(body: Node2D, altar: Area2D) -> void:
	if body == player:
		if int(altar.get_meta("room_id", -1)) != current_room_id:
			return
		current_reward_altar = altar
		hint_label.text = "按 [F] 选择：%s  %s" % [String(altar.get_meta("reward_name")), String(altar.get_meta("reward_summary", ""))]

func _on_reward_altar_body_exited(body: Node2D, altar: Area2D) -> void:
	if body == player and current_reward_altar == altar:
		current_reward_altar = null
		hint_label.text = "奖励可选：靠近一个祭坛按 [F]，也可以离开。"

func _on_shop_item_body_entered(body: Node2D, item_area: Area2D) -> void:
	if body != player:
		return
	current_shop_item = item_area
	var data: Dictionary = item_area.get_meta("shop_data")
	hint_label.text = "按 [F] 购买：%s  %dG" % [String(data.get("display_name", "商品")), int(data.get("price", 0))]

func _on_shop_item_body_exited(body: Node2D, item_area: Area2D) -> void:
	if body == player and current_shop_item == item_area:
		current_shop_item = null
		hint_label.text = "商店：靠近商品按 [F] 购买。%s" % _available_exit_summary()

func _try_buy_shop_item(item_area: Area2D) -> void:
	if not is_instance_valid(item_area):
		return
	var data: Dictionary = item_area.get_meta("shop_data")
	var price := int(data.get("price", 0))
	var display_name := String(data.get("display_name", "商品"))
	if score_shards < price:
		_show_pickup_banner("金币不足")
		_play_event_tone(player.global_position, 150.0, 0.18, -10.0, 0.1)
		hint_label.text = "还差 %d 金币：%s" % [price - score_shards, display_name]
		return
	score_shards -= price
	_apply_shop_purchase(data)
	_update_resource_label()
	_show_pickup_banner("购买：%s" % display_name)
	_play_pickup_chime(player.global_position)
	_spawn_reward_claim_burst(player.global_position, _shop_item_color(data))
	current_shop_item = null
	shop_items.erase(item_area)
	var tween := create_tween()
	tween.set_ignore_time_scale(true)
	tween.tween_property(item_area, "scale", Vector2(1.24, 1.24), 0.09)
	tween.tween_property(item_area, "modulate:a", 0.0, 0.16)
	tween.finished.connect(_queue_free_node.bind(item_area))
	hint_label.text = "交易完成。可继续购物。%s" % _available_exit_summary()

func _apply_shop_purchase(data: Dictionary) -> void:
	match String(data.get("kind", "")):
		"heal":
			player.heal_flat(30)
		"weapon":
			_equip_weapon_and_drop_previous(String(data.get("id", "basic_sword")), player.global_position + Vector2(0, 42))
		_:
			player.add_passive_item(String(data.get("id", "campfire")))

func _claim_reward(altar: Area2D) -> void:
	var reward_data: Dictionary = altar.get_meta("reward_data", {})
	var reward_id := String(altar.get_meta("reward_id"))
	var reward_name := String(altar.get_meta("reward_name"))
	var reward_kind := String(altar.get_meta("reward_kind"))
	if reward_kind == "weapon":
		_equip_weapon_and_drop_previous(reward_id, player.global_position + Vector2(0, 42))
	elif reward_kind == "heal":
		player.heal_flat(35)
	else:
		player.add_passive_item(reward_id)
	_show_pickup_banner("获得：%s" % reward_name)
	_play_pickup_chime(player.global_position)
	var hitstop_manager = get_node_or_null("/root/HitstopManager")
	if hitstop_manager:
		hitstop_manager.trigger_hitstop(0.35, 0.05)
	_spawn_reward_claim_burst(player.global_position, _reward_color(reward_data) if not reward_data.is_empty() else EQUIPMENT_DB.get_item_color(reward_id))
	_destroy_reward_altars(altar)
	cleared_rooms[current_room_id] = true
	current_reward_altar = null
	var room_type := String(room_defs[current_room_id]["type"])
	match room_type:
		"treasure":
			hint_label.text = "宝物已拿。%s" % _available_exit_summary()
		"challenge":
			hint_label.text = "试炼奖励已领取。%s" % _available_exit_summary()
		_:
			hint_label.text = "流派：%s。%s" % [_current_build_archetype(), _available_exit_summary()]

func _spawn_reward_claim_burst(burst_position: Vector2, color: Color) -> void:
	var ring := Line2D.new()
	ring.width = 7.0
	ring.default_color = color.lightened(0.18)
	ring.closed = true
	ring.z_index = 220
	for index in range(40):
		var angle := TAU * float(index) / 40.0
		ring.add_point(Vector2(cos(angle), sin(angle)) * 18.0)
	add_child(ring)
	ring.global_position = burst_position
	var rays := Node2D.new()
	rays.z_index = 221
	add_child(rays)
	rays.global_position = burst_position
	for index in range(10):
		var ray := Line2D.new()
		var direction := Vector2.RIGHT.rotated(TAU * float(index) / 10.0)
		ray.width = 4.0
		ray.default_color = Color(color.r, color.g, color.b, 0.82)
		ray.add_point(direction * 16.0)
		ray.add_point(direction * 48.0)
		rays.add_child(ray)
	var tween := create_tween()
	tween.set_ignore_time_scale(true)
	tween.set_parallel(true)
	tween.tween_property(ring, "scale", Vector2(4.2, 4.2), 0.32).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(ring, "modulate:a", 0.0, 0.32)
	tween.tween_property(rays, "scale", Vector2(1.8, 1.8), 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(rays, "modulate:a", 0.0, 0.28)
	tween.finished.connect(func():
		if is_instance_valid(ring):
			ring.queue_free()
		if is_instance_valid(rays):
			rays.queue_free()
	)

func _destroy_reward_altars(chosen: Area2D) -> void:
	var chosen_room_id := int(chosen.get_meta("room_id", current_room_id))
	for node in get_tree().get_nodes_in_group("reward_altars"):
		var altar := node as Area2D
		if altar == null or int(altar.get_meta("room_id", -1)) != chosen_room_id:
			continue
		if not is_instance_valid(altar):
			continue
		var tween := create_tween()
		tween.set_ignore_time_scale(true)
		if altar == chosen:
			tween.tween_property(altar, "scale", Vector2(1.28, 1.28), 0.12)
			tween.tween_property(altar, "modulate:a", 0.0, 0.18)
		else:
			tween.tween_property(altar, "modulate", Color(0.24, 0.22, 0.2, 0.0), 0.28)
		tween.finished.connect(_queue_free_node.bind(altar))
	var kept_altars: Array[Area2D] = []
	for altar in reward_altars:
		if is_instance_valid(altar) and int(altar.get_meta("room_id", -1)) != chosen_room_id:
			kept_altars.append(altar)
	reward_altars = kept_altars

func _queue_free_node(node: Node) -> void:
	if is_instance_valid(node):
		node.queue_free()

func _equip_weapon_and_drop_previous(new_weapon_id: String, drop_position: Vector2) -> void:
	if player == null:
		return
	var old_weapon_id := player.get_primary_weapon_id()
	if old_weapon_id == new_weapon_id:
		player.equip_primary_weapon(new_weapon_id)
		return
	player.equip_primary_weapon(new_weapon_id)
	_spawn_weapon_pickup(drop_position, old_weapon_id)

func _spawn_weapon_pickup(pickup_position: Vector2, weapon_id: String) -> Area2D:
	var weapon_data := EQUIPMENT_DB.get_weapon(weapon_id)
	var pickup := Area2D.new()
	pickup.name = "DroppedWeapon_%s" % weapon_id
	pickup.global_position = pickup_position
	pickup.add_to_group("weapon_pickups")
	pickup.set_meta("weapon_id", weapon_id)
	pickup.set_meta("weapon_name", String(weapon_data.get("display_name", "武器")))
	pickup.set_meta("weapon_summary", String(weapon_data.get("stat_line", "")))
	add_child(pickup)

	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 48.0
	shape.shape = circle
	pickup.add_child(shape)

	var shadow := Polygon2D.new()
	shadow.polygon = _diamond_points(Vector2.ZERO, Vector2(42, 22))
	shadow.color = Color(0.0, 0.0, 0.0, 0.28)
	shadow.position = Vector2(0, 20)
	shadow.z_index = 5
	pickup.add_child(shadow)

	var glow := Polygon2D.new()
	glow.polygon = _diamond_points(Vector2.ZERO, Vector2(38, 28))
	glow.color = EQUIPMENT_DB.get_item_color(weapon_id).darkened(0.1)
	glow.modulate.a = 0.42
	glow.z_index = 6
	pickup.add_child(glow)

	var weapon_icon := Polygon2D.new()
	weapon_icon.polygon = _reward_shape(EQUIPMENT_DB.get_item_shape(weapon_id))
	weapon_icon.color = EQUIPMENT_DB.get_item_color(weapon_id).lightened(0.08)
	weapon_icon.position = Vector2(0, -16)
	weapon_icon.rotation = -0.52
	weapon_icon.scale = Vector2(0.82, 0.82)
	weapon_icon.z_index = 12
	pickup.add_child(weapon_icon)

	var label := Label.new()
	label.text = "%s\n[F] 换回" % String(weapon_data.get("display_name", "武器"))
	label.position = Vector2(-72, 42)
	label.size = Vector2(144, 44)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", Color(0.92, 0.9, 0.78, 1.0))
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.92))
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	label.z_index = 14
	pickup.add_child(label)

	var bob := create_tween().set_loops()
	bob.tween_property(weapon_icon, "position:y", -23.0, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	bob.tween_property(weapon_icon, "position:y", -16.0, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	var pop := create_tween()
	pickup.scale = Vector2(0.76, 0.76)
	pop.tween_property(pickup, "scale", Vector2(1.08, 1.08), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	pop.tween_property(pickup, "scale", Vector2.ONE, 0.08)

	pickup.body_entered.connect(_on_weapon_pickup_body_entered.bind(pickup))
	pickup.body_exited.connect(_on_weapon_pickup_body_exited.bind(pickup))
	return pickup

func _on_weapon_pickup_body_entered(body: Node2D, pickup: Area2D) -> void:
	if body != player or not is_instance_valid(pickup):
		return
	current_weapon_pickup = pickup
	hint_label.text = "按 [F] 换武器：%s  %s" % [
		String(pickup.get_meta("weapon_name", "武器")),
		String(pickup.get_meta("weapon_summary", ""))
	]

func _on_weapon_pickup_body_exited(body: Node2D, pickup: Area2D) -> void:
	if body == player and current_weapon_pickup == pickup:
		current_weapon_pickup = null
		hint_label.text = "当前武器：%s。%s" % [player.get_primary_weapon_name(), _available_exit_summary()]

func _swap_with_weapon_pickup(pickup: Area2D) -> void:
	if player == null or not is_instance_valid(pickup):
		return
	var new_weapon_id := String(pickup.get_meta("weapon_id", "basic_sword"))
	var new_weapon_name := String(pickup.get_meta("weapon_name", "武器"))
	var old_weapon_id := player.get_primary_weapon_id()
	var pickup_position := pickup.global_position
	current_weapon_pickup = null
	pickup.queue_free()
	if old_weapon_id != new_weapon_id:
		player.equip_primary_weapon(new_weapon_id)
		_spawn_weapon_pickup(pickup_position, old_weapon_id)
	else:
		player.equip_primary_weapon(new_weapon_id)
	_show_pickup_banner("换上：%s" % new_weapon_name)
	_play_pickup_chime(player.global_position)
	_spawn_reward_claim_burst(player.global_position, EQUIPMENT_DB.get_item_color(new_weapon_id))
	hint_label.text = "已换上 %s，原武器留在地上，可随时换回。" % new_weapon_name

func _check_room_exit() -> void:
	if not _can_leave_current_room():
		return
	var center := _room_center(current_room_id)
	var local := player.global_position - center
	var grid := room_defs[current_room_id]["grid"] as Vector2i
	var dir := Vector2i.ZERO
	if local.x > ROOM_SIZE.x * 0.5 - ROOM_EXIT_MARGIN:
		dir = Vector2i.RIGHT
	elif local.x < -ROOM_SIZE.x * 0.5 + ROOM_EXIT_MARGIN:
		dir = Vector2i.LEFT
	elif local.y > ROOM_SIZE.y * 0.5 - ROOM_EXIT_MARGIN:
		dir = Vector2i.DOWN
	elif local.y < -ROOM_SIZE.y * 0.5 + ROOM_EXIT_MARGIN:
		dir = Vector2i.UP
	if dir == Vector2i.ZERO:
		return
	var target_room := _room_at_grid(grid + dir)
	if target_room == -1:
		return
	_transition_to_room(target_room, dir)

func _transition_to_room(target_room: int, dir: Vector2i) -> void:
	if transitioning:
		return
	transitioning = true
	hint_label.text = "切房中..."
	_discard_reward_altars()
	_set_active_enemies_paused(true)
	player.set_physics_process(false)
	player.velocity = Vector2.ZERO
	var target_center := _room_center(target_room)
	var target_player_position := _entry_position_for(target_center, dir)
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(camera, "global_position", target_center, 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(player, "global_position", target_player_position, 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tween.finished
	camera.base_position = camera.global_position
	_play_event_tone(target_center, 210.0, 0.16, -12.0, 0.18)
	player.set_physics_process(true)
	_set_active_enemies_paused(false)
	transitioning = false
	_enter_room(target_room)

func _entry_position_for(target_center: Vector2, dir: Vector2i) -> Vector2:
	if dir.x != 0:
		return target_center + Vector2(-dir.x * (ROOM_SIZE.x * 0.5 - 88.0), 0.0)
	return target_center + Vector2(0.0, -dir.y * (ROOM_SIZE.y * 0.5 - 88.0))

func _can_leave_current_room() -> bool:
	return bool(cleared_rooms.get(current_room_id, false))

func _discard_reward_altars() -> void:
	current_reward_altar = null

func _clamp_player_to_current_room() -> void:
	var center := _room_center(current_room_id)
	var half := ROOM_SIZE * 0.5 - Vector2(ROOM_MARGIN, ROOM_MARGIN)
	player.global_position.x = clampf(player.global_position.x, center.x - half.x, center.x + half.x)
	player.global_position.y = clampf(player.global_position.y, center.y - half.y, center.y + half.y)

func _clamp_active_enemies_to_current_room() -> void:
	var center := _room_center(current_room_id)
	var half := _enemy_room_half_size()
	for enemy in active_enemies:
		if is_instance_valid(enemy):
			enemy.set_arena_bounds(center, half)

func _enemy_room_half_size() -> Vector2:
	return ROOM_SIZE * 0.5 - Vector2(ROOM_MARGIN + 18.0, ROOM_MARGIN + 18.0)

func _set_active_enemies_paused(paused: bool) -> void:
	for enemy in active_enemies:
		if is_instance_valid(enemy):
			enemy.set_physics_process(not paused)
			if paused:
				enemy.velocity = Vector2.ZERO

func _finish_run(victory: bool) -> void:
	if run_finished:
		return
	run_finished = true
	_play_event_tone(player.global_position if player else _room_center(current_room_id), 740.0 if victory else 110.0, 0.34, -8.0, 0.35 if victory else 0.2)
	_set_active_enemies_paused(true)
	if player:
		player.set_physics_process(false)
		player.velocity = Vector2.ZERO
	var elapsed := float(Time.get_ticks_msec() - run_start_msec) / 1000.0
	result_panel.visible = true
	result_title.text = "通关成功" if victory else "探索失败"
	result_title.modulate = Color(1.0, 0.78, 0.2, 1.0) if victory else Color(1.0, 0.22, 0.16, 1.0)
	result_detail.text = "武器：%s\n流派：%s\n用时：%.1fs\n击杀：%d   命中：%d\n伤害：%d   最高单击：%d\n受伤：%d   金币：%d" % [
		player.get_primary_weapon_name() if player else "--",
		_current_build_archetype(),
		elapsed,
		total_kills,
		total_hits,
		total_damage_dealt,
		highest_damage_dealt,
		total_damage_taken,
		score_shards
	]

func _on_enemy_died(enemy: Enemy) -> void:
	total_kills += 1
	var remaining: Array[Enemy] = []
	for active_enemy in active_enemies:
		if is_instance_valid(active_enemy) and active_enemy != enemy:
			remaining.append(active_enemy)
	active_enemies = remaining
	if active_enemies.is_empty():
		var room_type := String(room_defs[current_room_id]["type"])
		if room_type == "battle":
			cleared_rooms[current_room_id] = true
			_spawn_room_clear_loot(_room_center(current_room_id), room_type)
			hint_label.text = "房门开启。%s" % _available_exit_summary()
			_show_pickup_banner("房门开启")
			_play_event_tone(_room_center(current_room_id), 392.0, 0.2, -9.0, 0.22)
			return
		if room_type == "elite":
			cleared_rooms[current_room_id] = true
			_spawn_room_clear_loot(_room_center(current_room_id), room_type)
			if not _room_has_reward_altars(current_room_id):
				_spawn_reward_altars(_room_center(current_room_id))
			hint_label.text = "精英奖励可选，房门已开。%s" % _available_exit_summary()
			_show_pickup_banner("精英奖励")
			_play_event_tone(_room_center(current_room_id), 466.0, 0.24, -8.0, 0.24)
			return
		cleared_rooms[current_room_id] = true
		if room_type == "boss":
			hint_label.text = "MVP 完成：基础剑/奖励/小 Boss 闭环已跑通。"
			_show_pickup_banner("胜利")
			_spawn_victory_shrine(_room_center(current_room_id))
			_finish_run(true)
		else:
			hint_label.text = "房门开启。%s" % _available_exit_summary()
			_show_pickup_banner("房门开启")
			_play_event_tone(_room_center(current_room_id), 330.0, 0.18, -10.0, 0.2)

func _spawn_victory_shrine(center: Vector2) -> void:
	if get_node_or_null("VictoryShrine"):
		return
	var shrine := Node2D.new()
	shrine.name = "VictoryShrine"
	shrine.global_position = center + Vector2(0, 8)
	add_child(shrine)
	var beam := Polygon2D.new()
	beam.polygon = PackedVector2Array([
		Vector2(-42, -210),
		Vector2(42, -210),
		Vector2(68, 64),
		Vector2(-68, 64)
	])
	beam.color = Color(1.0, 0.86, 0.32, 0.28)
	beam.z_index = 30
	shrine.add_child(beam)
	var core := Polygon2D.new()
	core.polygon = _diamond_points(Vector2.ZERO, Vector2(32, 44))
	core.color = Color(1.0, 0.78, 0.16, 0.92)
	core.z_index = 35
	shrine.add_child(core)
	var label := Label.new()
	label.text = "MVP 通关\n武器闭环验证完成"
	label.position = Vector2(-96, 54)
	label.size = Vector2(192, 60)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 18)
	shrine.add_child(label)
	var tween := create_tween().set_loops()
	tween.tween_property(core, "scale", Vector2(1.14, 1.14), 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(core, "scale", Vector2.ONE, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func _on_player_hp_changed(current_hp: int, _max_hp: int) -> void:
	if previous_player_hp > current_hp:
		var taken := previous_player_hp - current_hp
		room_damage_taken += taken
		total_damage_taken += taken
	previous_player_hp = current_hp
	if current_hp <= 0:
		hint_label.text = "你倒下了。重开即可再次测试 6 房短局。"
		_finish_run(false)

func _on_player_enemy_hit(damage: int) -> void:
	room_hits += 1
	total_hits += 1
	var final_damage := maxi(damage, 0)
	room_damage_dealt += final_damage
	total_damage_dealt += final_damage
	highest_damage_dealt = maxi(highest_damage_dealt, final_damage)

func _on_player_combat_feedback(hitstop_duration: float, shake_strength: float) -> void:
	if hitstop_duration > 0.0:
		var hitstop_manager = get_node_or_null("/root/HitstopManager")
		if hitstop_manager:
			hitstop_manager.trigger_hitstop(hitstop_duration, 0.06)
	if camera and shake_strength > 0.0:
		camera.shake(clampf(shake_strength / 36.0, 0.04, 0.48))

func _spawn_parry_feedback(effect_position: Vector2) -> void:
	_spawn_combat_sprite("fx_parry_ring", effect_position, Vector2(0.72, 0.72), 0.22, randf_range(-0.2, 0.2), 240)
	_spawn_combat_sprite("fx_crit_burst", effect_position, Vector2(0.48, 0.48), 0.16, randf_range(-0.4, 0.4), 241)
	for index in range(4):
		var ray := Line2D.new()
		ray.width = 4.0
		ray.default_color = Color(1.0, 0.92, 0.22, 0.76)
		ray.z_index = 230
		var direction := Vector2.RIGHT.rotated(TAU * float(index) / 4.0 + PI * 0.25)
		ray.add_point(-direction * 12.0)
		ray.add_point(direction * 54.0)
		add_child(ray)
		ray.global_position = effect_position
		_fade_combat_canvas(ray, 0.14, Vector2(1.24, 1.24))
	_play_event_tone(effect_position, 880.0, 0.12, -8.0, 0.2)

func _spawn_perfect_dodge_feedback(_attacker_position: Vector2) -> void:
	var effect_position := player.global_position if player else _room_center(current_room_id)
	_spawn_combat_sprite("fx_dodge_ring", effect_position, Vector2(0.62, 0.62), 0.24, randf_range(-0.25, 0.25), 240)
	var afterimage := Polygon2D.new()
	afterimage.polygon = PackedVector2Array([Vector2(-12, -14), Vector2(12, -14), Vector2(15, 0), Vector2(12, 14), Vector2(-12, 14), Vector2(-15, 0)])
	afterimage.color = Color(0.42, 0.86, 1.0, 0.34)
	afterimage.z_index = 80
	add_child(afterimage)
	afterimage.global_position = effect_position
	_fade_combat_canvas(afterimage, 0.22, Vector2(1.55, 1.55))
	_play_event_tone(effect_position, 1240.0, 0.1, -10.0, 0.16)

func _on_player_execution_triggered(focus_position: Vector2) -> void:
	if camera:
		camera.execution_zoom(focus_position)
	var hitstop_manager = get_node_or_null("/root/HitstopManager")
	if hitstop_manager:
		hitstop_manager.trigger_hitstop(0.14, 0.04)
	_spawn_combat_sprite("fx_execution_ring", focus_position, Vector2(0.86, 0.86), 0.28, randf_range(-0.2, 0.2), 245)
	_spawn_combat_sprite("fx_execution_slash", focus_position, Vector2(0.92, 0.92), 0.24, randf_range(-0.55, 0.55), 246)
	_spawn_combat_ring(focus_position, 36.0, Color(1.0, 0.34, 0.12, 0.65), 0.22, 6.0)

func _spawn_combat_sprite(texture_id: String, effect_position: Vector2, start_scale: Vector2, duration: float, rotation_value: float = 0.0, z: int = 230) -> void:
	var texture := _load_theme_texture(_ui_icon_path(texture_id))
	if texture == null:
		return
	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.centered = true
	sprite.global_position = effect_position
	sprite.scale = start_scale
	sprite.rotation = rotation_value
	sprite.z_index = z
	add_child(sprite)
	_fade_combat_canvas(sprite, duration, start_scale * 1.6)

func _spawn_combat_ring(effect_position: Vector2, radius: float, color: Color, duration: float, width: float) -> void:
	var ring := Line2D.new()
	ring.width = width
	ring.default_color = color
	ring.closed = true
	ring.z_index = 230
	for index in range(36):
		var angle := TAU * float(index) / 36.0
		ring.add_point(Vector2(cos(angle), sin(angle)) * radius)
	add_child(ring)
	ring.global_position = effect_position
	_fade_combat_canvas(ring, duration, Vector2(2.2, 2.2))

func _fade_combat_canvas(node: CanvasItem, duration: float, target_scale: Vector2) -> void:
	var tween := create_tween()
	tween.set_ignore_time_scale(true)
	tween.set_parallel(true)
	tween.tween_property(node, "scale", target_scale, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(node, "modulate:a", 0.0, duration)
	tween.finished.connect(func():
		if is_instance_valid(node):
			node.queue_free()
	)

func _update_debug_overlay() -> void:
	if debug_panel == null or debug_label == null or not debug_panel.visible:
		return
	var elapsed := maxf(float(Time.get_ticks_msec() - room_start_msec) / 1000.0, 0.1)
	var dps := float(room_damage_dealt) / elapsed
	debug_label.text = "DEBUG [Tab]\n房间：%s\n流派：%s\n武器：%s\n%s\n%s\n用时：%.1fs  DPS：%.1f\n命中：%d  房间伤害：%d\n受伤：%d  击杀：%d\n金币：%d" % [
		String(room_defs[current_room_id]["name"]),
		_current_build_archetype(),
		player.get_primary_weapon_name(),
		player.get_action_frame_debug(),
		_nearest_enemy_action_debug(),
		elapsed,
		dps,
		room_hits,
		room_damage_dealt,
		room_damage_taken,
		total_kills,
		score_shards
	]

func _nearest_enemy_action_debug() -> String:
	if player == null:
		return "敌人：无"
	var nearest_enemy: Enemy = null
	var best_distance := 999999.0
	for enemy in active_enemies:
		if not is_instance_valid(enemy):
			continue
		var distance := player.global_position.distance_to(enemy.global_position)
		if distance < best_distance:
			best_distance = distance
			nearest_enemy = enemy
	if nearest_enemy == null:
		return "敌人：无"
	return nearest_enemy.get_action_frame_debug()

func _current_build_archetype() -> String:
	if player == null:
		return "未定型"
	match player.get_primary_weapon_id():
		"dagger":
			return "贴脸快攻"
		"spear":
			return "安全距离"
		"axe":
			return "慢速爆发"
		_:
			return "均衡剑士"

func _debug_grant_weapon() -> void:
	if player == null:
		return
	var weapons := EQUIPMENT_DB.get_reward_weapons()
	if weapons.is_empty():
		return
	var weapon := weapons[debug_weapon_index % weapons.size()]
	debug_weapon_index = (debug_weapon_index + 1) % weapons.size()
	_equip_weapon_and_drop_previous(String(weapon.get("id", "basic_sword")), player.global_position + Vector2(0, 42))
	_show_pickup_banner("调试换武器：%s" % String(weapon.get("display_name", "武器")))

func _debug_spawn_enemy() -> void:
	if player == null:
		return
	var kinds := ["melee", "ranged", "shield"]
	var kind := String(kinds[debug_enemy_index % kinds.size()])
	debug_enemy_index = (debug_enemy_index + 1) % kinds.size()
	var spawn_position := player.global_position + Vector2(150.0, 0.0).rotated(randf_range(-0.7, 0.7))
	_spawn_enemy(kind, spawn_position, 45, 8)
	cleared_rooms[current_room_id] = false
	_show_pickup_banner("调试刷敌：%s" % kind)

func _debug_jump_next_room() -> void:
	var ids := room_defs.keys()
	ids.sort()
	var current_index := ids.find(current_room_id)
	var next_index := 0 if current_index == -1 else (current_index + 1) % ids.size()
	_debug_enter_room(int(ids[next_index]), true)

func _debug_enter_boss() -> void:
	for room_id in room_defs.keys():
		if String(room_defs[room_id]["type"]) == "boss":
			_debug_enter_room(int(room_id), true)
			return

func _debug_restart_run() -> void:
	get_tree().reload_current_scene()

func _debug_enter_room(room_id: int, force_respawn: bool) -> void:
	if player == null or not room_defs.has(room_id):
		return
	run_started = true
	if run_start_msec <= 0:
		run_start_msec = Time.get_ticks_msec()
	if start_panel:
		start_panel.visible = false
	_clear_debug_room_entities()
	if force_respawn:
		spawned_rooms.erase(room_id)
		cleared_rooms.erase(room_id)
	player.set_physics_process(true)
	player.global_position = _room_center(room_id)
	player.velocity = Vector2.ZERO
	transitioning = false
	run_finished = false
	_enter_room(room_id)
	_show_pickup_banner("调试跳转：%s" % String(room_defs[room_id]["name"]))

func _clear_debug_room_entities() -> void:
	for enemy in active_enemies:
		if is_instance_valid(enemy) and not enemy.is_queued_for_deletion():
			enemy.queue_free()
	for node in get_tree().get_nodes_in_group("enemy"):
		var enemy := node as Enemy
		if enemy and is_instance_valid(enemy) and not enemy.is_queued_for_deletion():
			enemy.queue_free()
	active_enemies.clear()
	for node in get_tree().get_nodes_in_group("reward_altars"):
		if is_instance_valid(node):
			node.queue_free()
	reward_altars.clear()
	current_reward_altar = null
	for item in shop_items:
		if is_instance_valid(item):
			item.queue_free()
	shop_items.clear()
	current_shop_item = null

func _room_center(room_id: int) -> Vector2:
	var grid := room_defs[room_id]["grid"] as Vector2i
	return Vector2(640.0, 360.0) + Vector2(grid) * ROOM_SIZE

func _room_at_grid(grid: Vector2i) -> int:
	for room_id in room_defs.keys():
		if room_defs[room_id]["grid"] == grid:
			return int(room_id)
	return -1

func _update_minimap() -> void:
	for room_id in minimap_cells.keys():
		var cell := minimap_cells[room_id] as CanvasItem
		if int(room_id) == current_room_id:
			cell.modulate = Color(1.0, 1.0, 1.0, 1.0)
		elif visited_rooms.has(int(room_id)):
			var visited_color := _minimap_color_for_room(int(room_id)).lerp(Color(0.7, 0.7, 0.7, 1.0), 0.35)
			cell.modulate = Color(visited_color.r, visited_color.g, visited_color.b, 0.72)
		elif _is_room_adjacent_to_visited(int(room_id)):
			var reveal_color := _minimap_color_for_room(int(room_id))
			cell.modulate = Color(reveal_color.r, reveal_color.g, reveal_color.b, 0.42)
		else:
			cell.modulate = Color(1.0, 1.0, 1.0, 0.0)

func _is_room_adjacent_to_visited(room_id: int) -> bool:
	var grid := room_defs[room_id]["grid"] as Vector2i
	for visited_id in visited_rooms.keys():
		var visited_grid := room_defs[int(visited_id)]["grid"] as Vector2i
		if abs(grid.x - visited_grid.x) + abs(grid.y - visited_grid.y) == 1:
			return true
	return false

func _minimap_color_for_room(room_id: int) -> Color:
	return _minimap_room_type_color(String(room_defs[room_id]["type"]))

func _minimap_room_type_color(room_type: String) -> Color:
	match room_type:
		"treasure":
			return Color(1.0, 0.82, 0.22, 1.0)
		"shop":
			return Color(0.35, 0.84, 1.0, 1.0)
		"challenge":
			return Color(0.75, 0.45, 1.0, 1.0)
		"boss":
			return Color(1.0, 0.18, 0.1, 1.0)
		"reward", "support_reward":
			return Color(0.95, 0.72, 0.28, 1.0)
		"elite":
			return Color(0.78, 0.46, 1.0, 1.0)
		_:
			return Color(0.62, 0.62, 0.62, 1.0)

func _room_icon_id(room_type: String) -> String:
	match room_type:
		"treasure", "reward", "support_reward":
			return "icon_room_treasure"
		"shop":
			return "icon_room_shop"
		"elite", "challenge":
			return "icon_room_elite"
		"boss":
			return "icon_room_boss"
		_:
			return "icon_room_battle"

func _ui_icon_path(icon_id: String) -> String:
	return "%s/%s.png" % [COMBAT_UI_DIR, icon_id]

func _show_pickup_banner(text: String) -> void:
	pickup_banner.text = text
	pickup_banner.modulate = Color(1, 0.86, 0.34, 0)
	var tween := create_tween()
	tween.set_ignore_time_scale(true)
	tween.tween_property(pickup_banner, "modulate:a", 1.0, 0.08)
	tween.tween_interval(0.5)
	tween.tween_property(pickup_banner, "modulate:a", 0.0, 0.25)

func _play_pickup_chime(sound_position: Vector2) -> void:
	var player_2d := AudioStreamPlayer2D.new()
	player_2d.global_position = sound_position
	player_2d.volume_db = -2.5
	var stream := AudioStreamGenerator.new()
	stream.mix_rate = 22050.0
	stream.buffer_length = 0.24
	player_2d.stream = stream
	add_child(player_2d)
	player_2d.play()
	var playback := player_2d.get_stream_playback() as AudioStreamGeneratorPlayback
	if playback:
		var mix_rate := 22050.0
		var frame_count := int(mix_rate * 0.2)
		for frame_index in frame_count:
			var time := float(frame_index) / mix_rate
			var ratio := float(frame_index) / maxf(float(frame_count), 1.0)
			var envelope := clampf(ratio / 0.08, 0.0, 1.0) * pow(1.0 - ratio, 1.25)
			var arpeggio := 880.0
			if ratio > 0.38:
				arpeggio = 1108.0
			if ratio > 0.68:
				arpeggio = 1320.0
			var tone := sin(TAU * arpeggio * time) * 0.18 * envelope
			var shine := sin(TAU * (arpeggio * 2.0) * time) * 0.08 * envelope
			var bell := sin(TAU * 1760.0 * time) * 0.04 * pow(1.0 - ratio, 2.0)
			var sample := tone + shine + bell
			playback.push_frame(Vector2(sample, sample))
	var cleanup_timer := get_tree().create_timer(0.28, false, false, true)
	cleanup_timer.timeout.connect(_cleanup_audio_player.bind(player_2d))

func _play_event_tone(sound_position: Vector2, frequency: float, duration: float, volume_db: float = -10.0, overtone_mix: float = 0.25) -> void:
	var player_2d := AudioStreamPlayer2D.new()
	player_2d.global_position = sound_position
	player_2d.volume_db = volume_db
	var stream := AudioStreamGenerator.new()
	stream.mix_rate = 22050.0
	stream.buffer_length = maxf(duration + 0.05, 0.1)
	player_2d.stream = stream
	add_child(player_2d)
	player_2d.play()
	var playback := player_2d.get_stream_playback() as AudioStreamGeneratorPlayback
	if playback:
		var mix_rate := 22050.0
		var frame_count := int(mix_rate * duration)
		for frame_index in frame_count:
			var time := float(frame_index) / mix_rate
			var ratio := float(frame_index) / maxf(float(frame_count), 1.0)
			var envelope := clampf(ratio / 0.06, 0.0, 1.0) * pow(1.0 - ratio, 1.45)
			var sweep_freq := lerpf(frequency * 1.16, frequency * 0.88, ratio)
			var base := sin(TAU * sweep_freq * time)
			var overtone := sin(TAU * sweep_freq * 1.5 * time) * overtone_mix
			var low := sin(TAU * maxf(sweep_freq * 0.25, 45.0) * time) * 0.08
			var spark := randf_range(-1.0, 1.0) * 0.035 * clampf(1.0 - ratio * 4.0, 0.0, 1.0)
			var sample := (base + overtone + low) * 0.18 * envelope + spark
			playback.push_frame(Vector2(sample, sample))
	var cleanup_timer := get_tree().create_timer(duration + 0.08, false, false, true)
	cleanup_timer.timeout.connect(_cleanup_audio_player.bind(player_2d))

func _cleanup_audio_player(player_2d: AudioStreamPlayer2D) -> void:
	if is_instance_valid(player_2d):
		player_2d.queue_free()
