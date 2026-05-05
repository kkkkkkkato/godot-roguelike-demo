extends CharacterBody2D
class_name Player

signal hp_changed(current_hp: int, max_hp: int)
signal enemy_hit(damage: int)
signal parry_success
signal player_died
signal cards_changed(card_ids: Array[String])
signal combat_feedback(hitstop_duration: float, shake_strength: float)
signal parry_burst(effect_position: Vector2)
signal heat_changed(current_heat: float, stage: String)
signal perfect_dodge_triggered(effect_position: Vector2)
signal execution_triggered(focus_position: Vector2)

const TILE_SIZE := 32.0
const MAX_RHYTHM_STACKS := 5
const HEAT_MAX := 100.0
const HEAT_DECAY_DELAY := 1.5
const HEAT_FAST_DECAY := 90.0
const HEAT_RETREAT_DECAY := 130.0
const PERFECT_DODGE_WINDOW := 0.15
const BUFFER_TIME := 0.2
const VFX_AUTO_FADE := preload("res://Scripts/VFXAutoFade.gd")
const EQUIPMENT_DB := preload("res://Scripts/EquipmentDatabase.gd")
const ACTION_FRAMES := preload("res://Scripts/Combat/ActionFrameData.gd")
const CHARACTER_SPRITE_DIR := "res://Assets/Generated/Characters"
const COMBAT_UI_DIR := "res://Assets/Generated/CombatUI"
const DEFAULT_INPUT_ACTIONS := {
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"move_up": [KEY_W, KEY_UP],
	"move_down": [KEY_S, KEY_DOWN],
	"attack": [KEY_J],
	"parry": [KEY_K],
	"dash": [KEY_SPACE],
	"interact": [KEY_F],
	"debug_toggle": [KEY_TAB],
	"ui_accept": [KEY_ENTER]
}
const DEFAULT_MOUSE_ACTIONS := {
	"attack": [MOUSE_BUTTON_LEFT],
	"parry": [MOUSE_BUTTON_RIGHT]
}

@export var move_speed: float = 200.0
@export var dash_speed: float = 520.0
@export var dash_duration: float = 0.18
@export var dash_cooldown: float = 0.8
@export var max_hp: int = 100
@export var attack_damage: float = 15.0
@export var attack_range: float = 44.0
@export var attack_cooldown: float = 0.25
@export var parry_window: float = 0.24
@export var show_attack_range: bool = false
@export var mouse_aim_enabled: bool = true
@export var mouse_aim_deadzone: float = 18.0

var current_hp: int
var facing_dir: Vector2 = Vector2.RIGHT
var last_move_dir: Vector2 = Vector2.RIGHT
var aim_source := "move"
var attack_timer := 0.0
var dash_timer := 0.0
var dash_cooldown_timer := 0.0
var parry_timer := 0.0
var quantum_cooldown_timer := 0.0
var rhythm_grace_timer := 0.0
var kill_parry_timer := 0.0
var charge_timer := 0.0
var heat := 0.0
var heat_grace_timer := 0.0
var heat_decay_freeze_timer := 0.0
var parry_crit_timer := 0.0
var attack_parry_timer := 0.0
var perfect_dodge_timer := 0.0
var energy_siphon_bonus := 0.0
var rhythm_stacks := 0
var same_target_hits := 0
var last_target_id := 0
var melee_combo_step := 0
var melee_combo_timer := 0.0
var is_attacking := false
var is_dashing := false
var is_parrying := false
var is_charging_attack := false
var attack_was_down := false
var dash_was_down := false
var parry_was_down := false
var buffered_action := ""
var buffer_timer := 0.0
var next_dash_knockback := false
var next_attack_forced_crit := false
var perfect_dodge_used := false
var current_animation := ""
var cards: Dictionary = {}
var primary_weapon_id := "basic_sword"
var current_weapon_data: Dictionary = {}
var passive_items: Dictionary = {}
var current_action_name := ""
var current_action_phase := ""
var current_action_data: Dictionary = {}
var current_action_elapsed := 0.0
var current_action_phase_elapsed := 0.0
var current_action_phase_duration := 0.0
var current_action_sequence := 0
var parry_startup_timer := 0.0
var base_move_speed := 200.0
var base_dash_cooldown := 0.8
var visual_time := 0.0
var hurt_visual_timer := 0.0
var attack_visual_timer := 0.0
var weapon_visual_style := "normal"
var weapon_attack_style := "arc_slash"
var weapon_arc_dot := 0.1
var weapon_trail_width := 3.0
var bonus_crit_chance := 0.0
var damage_taken_multiplier := 1.0
var kill_heal_amount := 0
var character_sprite: Sprite2D
var character_sprite_state := ""
var character_texture_cache: Dictionary = {}
var fx_texture_cache: Dictionary = {}
var weapon_model_root: Node2D
var weapon_model_blade: Polygon2D
var weapon_model_edge: Polygon2D
var weapon_model_guard: Polygon2D
var weapon_model_handle: Polygon2D

@onready var body_poly: Polygon2D = $Body
@onready var state_label: Label = $StateLabel
@onready var animation_player: AnimationPlayer = $AnimationPlayer
@onready var status_container = $StatusContainer

func _ready() -> void:
	_ensure_default_input_actions()
	add_to_group("player")
	if state_label:
		state_label.visible = false
	base_move_speed = move_speed
	base_dash_cooldown = dash_cooldown
	_setup_character_model()
	equip_primary_weapon("basic_sword")
	current_hp = max_hp
	emit_signal("hp_changed", current_hp, max_hp)
	emit_signal("heat_changed", heat, get_heat_stage())
	_update_visual_state()

func _physics_process(delta: float) -> void:
	visual_time += delta
	_update_timers(delta)
	_update_input_buffer(delta)
	_handle_input(delta)
	move_and_slide()
	_update_visual_state()
	_update_character_model(delta)
	queue_redraw()

func _draw() -> void:
	if not show_attack_range:
		return
	var preview_color := Color(0.45, 0.85, 1.0, 0.18)
	var edge_color := Color(0.65, 0.95, 1.0, 0.62)
	var local_dir := _get_attack_dir()
	if _has_card("whirlwind_dance"):
		_draw_whirlwind_preview(preview_color, edge_color)
	elif _has_card("boomerang_blade"):
		_draw_boomerang_preview(local_dir, preview_color, edge_color)
	else:
		_draw_weapon_preview(local_dir, preview_color, edge_color)
	_draw_aim_indicator(local_dir)
	if _has_card("quantum_strike"):
		draw_arc(Vector2.ZERO, TILE_SIZE * 3.0, 0.0, TAU, 72, Color(1.0, 0.75, 0.25, 0.42), 2.0, true)

func _draw_aim_indicator(local_dir: Vector2) -> void:
	var start := local_dir * 16.0
	var end := local_dir * 34.0
	draw_line(start, end, Color(0.95, 0.98, 1.0, 0.86), 2.2, true)
	draw_circle(end, 3.0, Color(0.35, 0.82, 1.0, 0.9))

func _draw_weapon_preview(local_dir: Vector2, fill_color: Color, edge_color: Color) -> void:
	match weapon_attack_style:
		"thrust":
			_draw_thrust_preview(local_dir, fill_color, edge_color)
		"heavy_cleave":
			_draw_cleave_preview(local_dir, fill_color, edge_color)
		"double_stab":
			_draw_dagger_preview(local_dir, fill_color, edge_color)
		_:
			_draw_melee_preview(local_dir, fill_color, edge_color)

func _draw_melee_preview(local_dir: Vector2, fill_color: Color, edge_color: Color) -> void:
	var effective_range := attack_range
	if _has_talent("frenzy_rhythm") and is_heat_boiling():
		effective_range *= 1.5
	var half_angle := float(current_weapon_data.get("slash_angle", 0.78))
	var points := PackedVector2Array([Vector2.ZERO])
	for index in range(18):
		var t := float(index) / 17.0
		var angle := lerpf(-half_angle, half_angle, t)
		points.append(local_dir.rotated(angle) * effective_range)
	draw_colored_polygon(points, fill_color)
	for index in range(points.size() - 1):
		draw_line(points[index], points[index + 1], edge_color, 2.0, true)
	draw_line(points[points.size() - 1], points[0], edge_color, 2.0, true)

func _draw_thrust_preview(local_dir: Vector2, fill_color: Color, edge_color: Color) -> void:
	var length := attack_range + float(current_weapon_data.get("thrust_extra", 42.0))
	var side := local_dir.orthogonal() * float(current_weapon_data.get("thrust_width", 18.0))
	var points := PackedVector2Array([side, local_dir * length + side * 0.45, local_dir * (length + 22.0), local_dir * length - side * 0.45, -side])
	draw_colored_polygon(points, fill_color)
	for index in range(points.size()):
		draw_line(points[index], points[(index + 1) % points.size()], edge_color, 2.0, true)

func _draw_cleave_preview(local_dir: Vector2, fill_color: Color, _edge_color: Color) -> void:
	var radius := attack_range + float(current_weapon_data.get("cleave_extra", 24.0))
	var cleave_dot := float(current_weapon_data.get("cleave_dot", -0.42))
	var half_angle := acos(clampf(cleave_dot, -0.95, 0.95))
	var points := PackedVector2Array([Vector2.ZERO])
	for index in range(26):
		var angle := lerpf(-half_angle, half_angle, float(index) / 25.0)
		points.append(local_dir.rotated(angle) * radius)
	draw_colored_polygon(points, Color(fill_color.r, fill_color.g * 0.82, fill_color.b * 0.55, fill_color.a))
	for index in range(points.size() - 1):
		draw_line(points[index], points[index + 1], Color(1.0, 0.65, 0.18, 0.72), 2.5, true)
	draw_line(points[points.size() - 1], points[0], Color(1.0, 0.65, 0.18, 0.72), 2.5, true)

func _draw_dagger_preview(local_dir: Vector2, fill_color: Color, edge_color: Color) -> void:
	var length := attack_range + float(current_weapon_data.get("dagger_extra", 12.0))
	var side := local_dir.orthogonal() * float(current_weapon_data.get("dagger_width", 10.0))
	for lane in [-1.0, 1.0]:
		var offset: Vector2 = side * lane
		var points := PackedVector2Array([offset - side * 0.25, offset + local_dir * length, offset + side * 0.25])
		draw_colored_polygon(points, Color(0.3, 1.0, 0.72, fill_color.a))
		for index in range(points.size()):
			draw_line(points[index], points[(index + 1) % points.size()], edge_color, 1.6, true)

func _draw_whirlwind_preview(fill_color: Color, edge_color: Color) -> void:
	var radius: float = 56.0 + minf(charge_timer, 1.0) * 40.0
	if _has_talent("frenzy_rhythm") and is_heat_boiling():
		radius *= 1.5
	draw_circle(Vector2.ZERO, radius, fill_color)
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 72, edge_color, 2.0, true)

func _draw_boomerang_preview(local_dir: Vector2, fill_color: Color, edge_color: Color) -> void:
	var length := 210.0
	var half_width := 18.0
	var right := local_dir.orthogonal() * half_width
	var points := PackedVector2Array([
		right,
		local_dir * length + right,
		local_dir * (length + 22.0),
		local_dir * length - right,
		-right
	])
	draw_colored_polygon(points, fill_color)
	for index in range(points.size()):
		draw_line(points[index], points[(index + 1) % points.size()], edge_color, 2.0, true)

func apply_card(card_id: String) -> void:
	if cards.has(card_id):
		return
	cards[card_id] = true
	if card_id == "cinder_blade":
		set_weapon_visual_style("fire")
	elif card_id == "toxic_bloom":
		set_weapon_visual_style("poison")
	emit_signal("cards_changed", get_card_ids())
	_emit_card_added(card_id)

func get_card_ids() -> Array[String]:
	var result: Array[String] = []
	for card_id in cards.keys():
		result.append(card_id)
	return result

func set_card_ids(card_ids: Array[String]) -> void:
	cards.clear()
	for card_id in card_ids:
		cards[card_id] = true
		_emit_card_added(card_id)
	emit_signal("cards_changed", get_card_ids())

func _update_timers(delta: float) -> void:
	if current_action_name != "":
		current_action_elapsed += delta
		current_action_phase_elapsed += delta
	var previous_attack_timer := attack_timer
	attack_timer = max(attack_timer - delta, 0.0)
	if previous_attack_timer > 0.0 and attack_timer <= 0.0:
		rhythm_grace_timer = 0.2
	dash_cooldown_timer = max(dash_cooldown_timer - delta, 0.0)
	quantum_cooldown_timer = max(quantum_cooldown_timer - delta, 0.0)
	rhythm_grace_timer = max(rhythm_grace_timer - delta, 0.0)
	kill_parry_timer = max(kill_parry_timer - delta, 0.0)
	melee_combo_timer = max(melee_combo_timer - delta, 0.0)
	parry_crit_timer = max(parry_crit_timer - delta, 0.0)
	attack_parry_timer = max(attack_parry_timer - delta, 0.0)
	heat_decay_freeze_timer = max(heat_decay_freeze_timer - delta, 0.0)
	perfect_dodge_timer = max(perfect_dodge_timer - delta, 0.0)
	buffer_timer = max(buffer_timer - delta, 0.0)
	hurt_visual_timer = max(hurt_visual_timer - delta, 0.0)
	attack_visual_timer = max(attack_visual_timer - delta, 0.0)
	if buffer_timer <= 0.0:
		buffered_action = ""
	_update_heat(delta)
	if is_dashing:
		dash_timer -= delta
		if dash_timer <= 0.0:
			is_dashing = false
			_emit_dash_end()
			if current_action_name == "dash":
				_clear_action_timeline()
	if is_parrying:
		var previous_parry_startup := parry_startup_timer
		parry_startup_timer = max(parry_startup_timer - delta, 0.0)
		if previous_parry_startup > 0.0 and parry_startup_timer <= 0.0 and current_action_name == "parry":
			_set_action_phase("active")
		parry_timer -= delta
		if parry_timer <= 0.0:
			is_parrying = false
			parry_startup_timer = 0.0
			if current_action_name == "parry":
				_clear_action_timeline()

func _handle_input(delta: float) -> void:
	var input_dir := _get_input_dir()
	_update_aim_direction(input_dir)

	if not is_dashing:
		var speed := move_speed
		if is_charging_attack:
			speed *= 0.5
		if is_heat_boiling():
			speed *= 1.3
		velocity = input_dir * speed

	var attack_down := Input.is_action_pressed("attack")
	var dash_down := Input.is_action_pressed("dash")
	var parry_down := Input.is_action_pressed("parry")
	var attack_just_pressed := attack_down and not attack_was_down
	var attack_just_released := not attack_down and attack_was_down
	var dash_just_pressed := dash_down and not dash_was_down
	var parry_just_pressed := parry_down and not parry_was_down

	if _has_card("whirlwind_dance"):
		_handle_whirlwind_input(delta, attack_just_pressed, attack_just_released)
	elif attack_just_pressed:
		_update_aim_direction(input_dir, true)
		if _can_attack_action():
			_try_attack()
		else:
			_buffer_action("attack")

	if parry_just_pressed:
		if _can_parry_action():
			_try_parry()
		else:
			_buffer_action("parry")
	if dash_just_pressed:
		if _can_dash_action():
			_try_dash()
		else:
			_buffer_action("dash")

	attack_was_down = attack_down
	dash_was_down = dash_down
	parry_was_down = parry_down

func _update_input_buffer(_delta: float) -> void:
	if buffered_action == "":
		return
	match buffered_action:
		"attack":
			if _can_attack_action():
				buffered_action = ""
				_perform_buffered_attack()
		"parry":
			if _can_parry_action():
				buffered_action = ""
				_try_parry()
		"dash":
			if _can_dash_action():
				buffered_action = ""
				_try_dash()

func _buffer_action(action_name: String) -> void:
	buffered_action = action_name
	buffer_timer = BUFFER_TIME

func _can_attack_action() -> bool:
	return attack_timer <= 0.0 and not is_dashing and not is_charging_attack and (not is_attacking or _action_can_cancel("attack"))

func _can_dash_action() -> bool:
	return dash_cooldown_timer <= 0.0 and not is_dashing and not is_charging_attack and (not is_attacking or _action_can_cancel("dash"))

func _can_parry_action() -> bool:
	return not is_parrying and not is_dashing and not is_charging_attack and (not is_attacking or _action_can_cancel("parry")) and not _desperate_active()

func _begin_action_timeline(action_name: String, action_data: Dictionary) -> int:
	current_action_sequence += 1
	current_action_name = action_name
	current_action_data = action_data.duplicate(true)
	current_action_elapsed = 0.0
	current_action_phase_elapsed = 0.0
	current_action_phase_duration = float(action_data.get("windup_time", 0.0))
	current_action_phase = "windup" if current_action_phase_duration > 0.0 else "active"
	return current_action_sequence

func _set_action_phase(phase_id: String) -> void:
	current_action_phase = phase_id
	current_action_phase_elapsed = 0.0
	match phase_id:
		"windup":
			current_action_phase_duration = float(current_action_data.get("windup_time", 0.0))
		"active":
			current_action_phase_duration = float(current_action_data.get("active_time", 0.0))
		"recover":
			current_action_phase_duration = float(current_action_data.get("recover_time", 0.0))
		_:
			current_action_phase_duration = 0.0

func _is_action_token_current(action_token: int, expected_action: String = "") -> bool:
	if current_action_sequence != action_token:
		return false
	if expected_action != "" and current_action_name != expected_action:
		return false
	return current_hp > 0

func _clear_action_timeline(action_token: int = -1) -> void:
	if action_token >= 0 and current_action_sequence != action_token:
		return
	current_action_name = ""
	current_action_phase = ""
	current_action_data.clear()
	current_action_elapsed = 0.0
	current_action_phase_elapsed = 0.0
	current_action_phase_duration = 0.0

func _action_can_cancel(cancel_action: String) -> bool:
	if current_action_name == "" or current_action_data.is_empty():
		return true
	var cancel_after := float(current_action_data.get("cancel_after", 999.0))
	var cancel_into: Array = current_action_data.get("cancel_into", [])
	return current_action_elapsed >= cancel_after and cancel_into.has(cancel_action)

func _interrupt_action_for(_next_action: String) -> void:
	if not is_attacking:
		return
	is_attacking = false
	attack_visual_timer = 0.0
	_clear_action_timeline()

func _is_parry_active() -> bool:
	return is_parrying and parry_timer > 0.0 and parry_startup_timer <= 0.0

func _cancel_parry_frames() -> void:
	if not is_parrying:
		return
	is_parrying = false
	parry_timer = 0.0
	parry_startup_timer = 0.0
	if current_action_name == "parry":
		_clear_action_timeline()

func _perform_buffered_attack() -> void:
	if _has_card("whirlwind_dance"):
		if _try_execute_staggered_enemy():
			return
		is_charging_attack = true
		charge_timer = 0.0
		if not Input.is_action_pressed("attack"):
			_release_whirlwind()
	else:
		_try_attack()

func _get_input_dir() -> Vector2:
	return Input.get_vector("move_left", "move_right", "move_up", "move_down")

func _update_aim_direction(input_dir: Vector2, _force_mouse: bool = false) -> void:
	if input_dir != Vector2.ZERO:
		last_move_dir = input_dir.normalized()
	if mouse_aim_enabled:
		var mouse_dir := _get_mouse_aim_dir()
		if mouse_dir != Vector2.ZERO:
			facing_dir = mouse_dir
			aim_source = "mouse"
			return
	if input_dir != Vector2.ZERO:
		facing_dir = input_dir.normalized()
		aim_source = "move"
	elif facing_dir == Vector2.ZERO:
		facing_dir = last_move_dir
		aim_source = "move"

func _get_mouse_aim_dir() -> Vector2:
	var to_mouse := get_global_mouse_position() - global_position
	if to_mouse.length() <= mouse_aim_deadzone:
		return Vector2.ZERO
	return to_mouse.normalized()

func _get_attack_dir() -> Vector2:
	var dir := facing_dir.normalized()
	if dir == Vector2.ZERO:
		return Vector2.RIGHT
	return dir

func _get_dash_direction() -> Vector2:
	var input_dir := _get_input_dir()
	if input_dir != Vector2.ZERO:
		return input_dir.normalized()
	if last_move_dir != Vector2.ZERO:
		return last_move_dir.normalized()
	return _get_attack_dir()

func _ensure_default_input_actions() -> void:
	for action_name in DEFAULT_INPUT_ACTIONS.keys():
		if not InputMap.has_action(action_name):
			InputMap.add_action(action_name)
		for keycode in DEFAULT_INPUT_ACTIONS[action_name]:
			_ensure_key_event(action_name, int(keycode))
	for action_name in DEFAULT_MOUSE_ACTIONS.keys():
		if not InputMap.has_action(action_name):
			InputMap.add_action(action_name)
		for button_index in DEFAULT_MOUSE_ACTIONS[action_name]:
			_ensure_mouse_button_event(action_name, int(button_index))

func _ensure_key_event(action_name: String, keycode: int) -> void:
	for existing_event in InputMap.action_get_events(action_name):
		var key_event := existing_event as InputEventKey
		if key_event and (key_event.keycode == keycode or key_event.physical_keycode == keycode):
			return
	var input_event := InputEventKey.new()
	input_event.keycode = keycode
	InputMap.action_add_event(action_name, input_event)

func _ensure_mouse_button_event(action_name: String, button_index: int) -> void:
	for existing_event in InputMap.action_get_events(action_name):
		var mouse_event := existing_event as InputEventMouseButton
		if mouse_event and mouse_event.button_index == button_index:
			return
	var input_event := InputEventMouseButton.new()
	input_event.button_index = button_index
	InputMap.action_add_event(action_name, input_event)

func _handle_whirlwind_input(delta: float, attack_just_pressed: bool, attack_just_released: bool) -> void:
	if attack_just_pressed:
		if not _can_attack_action():
			_buffer_action("attack")
			return
		if _try_execute_staggered_enemy():
			return
		is_charging_attack = true
		charge_timer = 0.0
	if is_charging_attack:
		charge_timer = minf(charge_timer + delta, 1.0)
		if attack_just_released:
			_release_whirlwind()

func _release_whirlwind(keep_spinning: bool = false) -> void:
	if not is_charging_attack:
		return
	is_charging_attack = false
	_set_attack_cooldown()
	is_attacking = true
	attack_visual_timer = 0.28
	_start_attack_parry_window("whirlwind_dance")
	var radius: float = 56.0 + minf(charge_timer, 1.0) * 40.0
	if _has_talent("frenzy_rhythm") and is_heat_boiling():
		radius *= 1.5
	var hit_any := false
	for enemy in _get_enemies():
		if global_position.distance_to(enemy.global_position) <= radius:
			hit_any = _deal_damage(enemy, attack_damage * 0.9, false, false, "whirlwind_dance") or hit_any
	for hazard in _get_hazard_targets():
		if global_position.distance_to(hazard.global_position) <= radius:
			hit_any = _deal_hazard_damage(hazard, attack_damage * 0.9) or hit_any
	_after_attack(hit_any)
	await get_tree().create_timer(0.12).timeout
	is_attacking = false
	charge_timer = 0.0

func _try_attack() -> void:
	if not _can_attack_action():
		return
	if _try_execute_staggered_enemy():
		return
	if _has_card("boomerang_blade"):
		_blink_for_perfect_dodge()
		_start_attack_parry_window("boomerang_blade")
		_launch_boomerang()
		return
	_cancel_parry_frames()
	var speed_multiplier := _attack_speed_multiplier()
	var action_data := ACTION_FRAMES.player_attack(current_weapon_data, weapon_attack_style, attack_range, speed_multiplier)
	_set_attack_cooldown()
	is_attacking = true
	attack_visual_timer = float(action_data.get("total_time", current_weapon_data.get("visual_time", 0.2)))
	var action_token := _begin_action_timeline("attack", action_data)
	_blink_for_perfect_dodge()
	var windup_time := float(action_data.get("windup_time", 0.05))
	if windup_time > 0.0:
		await get_tree().create_timer(windup_time).timeout
		if not _is_action_token_current(action_token, "attack"):
			is_attacking = false
			return
	_set_action_phase("active")
	_start_attack_parry_window("sword_aura" if _has_card("sword_aura") else "")
	_play_weapon_swing_sfx()
	_spawn_weapon_action_vfx()
	_spawn_action_hitbox_debug(action_data)
	var hit_any := _try_quantum_strike()
	if not hit_any:
		hit_any = _melee_attack()
	_after_attack(hit_any)
	var active_time := float(action_data.get("active_time", 0.08))
	if active_time > 0.0:
		await get_tree().create_timer(active_time).timeout
		if not _is_action_token_current(action_token, "attack"):
			return
	_set_action_phase("recover")
	var recover_time := float(action_data.get("recover_time", 0.05))
	if recover_time > 0.0:
		await get_tree().create_timer(recover_time).timeout
		if not _is_action_token_current(action_token, "attack"):
			return
	is_attacking = false
	_clear_action_timeline(action_token)

func _melee_attack() -> bool:
	match weapon_attack_style:
		"thrust":
			return _weapon_thrust_attack()
		"heavy_cleave":
			return _weapon_heavy_cleave_attack()
		"double_stab":
			return _weapon_double_stab_attack()
	var hit_any := false
	var dir := _get_attack_dir()
	var effective_range := attack_range
	if _has_talent("frenzy_rhythm") and is_heat_boiling():
		effective_range *= 1.5
	for enemy in _get_enemies():
		var to_enemy: Vector2 = enemy.global_position - global_position
		if to_enemy.length() <= effective_range and dir.dot(to_enemy.normalized()) > weapon_arc_dot:
			var damage := attack_damage
			hit_any = _deal_damage(enemy, damage, false, false, "") or hit_any
	for hazard in _get_hazard_targets():
		var to_hazard: Vector2 = hazard.global_position - global_position
		if to_hazard.length() <= effective_range and dir.dot(to_hazard.normalized()) > weapon_arc_dot:
			var hazard_damage := attack_damage
			hit_any = _deal_hazard_damage(hazard, hazard_damage) or hit_any
	return hit_any

func _weapon_thrust_attack() -> bool:
	var hit_any := false
	var dir := _get_attack_dir()
	var length := attack_range + float(current_weapon_data.get("thrust_extra", 42.0))
	var width := float(current_weapon_data.get("thrust_width", 18.0))
	var tip_bonus := float(current_weapon_data.get("tip_bonus", 0.2))
	for enemy in _get_enemies():
		if _is_target_in_capsule(enemy.global_position, dir, length, width):
			var distance_bonus := clampf(global_position.distance_to(enemy.global_position) / maxf(length, 1.0), 0.0, 1.0)
			hit_any = _deal_damage(enemy, attack_damage * (1.0 + distance_bonus * tip_bonus), false, false, "") or hit_any
	for hazard in _get_hazard_targets():
		if _is_target_in_capsule(hazard.global_position, dir, length, width):
			hit_any = _deal_hazard_damage(hazard, attack_damage) or hit_any
	return hit_any

func _weapon_heavy_cleave_attack() -> bool:
	var hit_any := false
	var dir := _get_attack_dir()
	var cleave_range := attack_range + float(current_weapon_data.get("cleave_extra", 22.0))
	var cleave_dot := float(current_weapon_data.get("cleave_dot", -0.42))
	var cleave_multiplier := float(current_weapon_data.get("cleave_multiplier", 1.25))
	var knockback_strength := float(current_weapon_data.get("knockback", 34.0))
	for enemy in _get_enemies():
		var to_enemy := enemy.global_position - global_position
		if to_enemy.length() <= cleave_range and dir.dot(to_enemy.normalized()) > cleave_dot:
			hit_any = _deal_damage(enemy, attack_damage * cleave_multiplier, false, false, "") or hit_any
			enemy.knockback(global_position, knockback_strength)
	for hazard in _get_hazard_targets():
		var to_hazard := hazard.global_position - global_position
		if to_hazard.length() <= cleave_range and dir.dot(to_hazard.normalized()) > cleave_dot:
			hit_any = _deal_hazard_damage(hazard, attack_damage * cleave_multiplier) or hit_any
	return hit_any

func _weapon_double_stab_attack() -> bool:
	var hit_any := false
	var dir := _get_attack_dir()
	var side := dir.orthogonal()
	var lanes := [-8.0, 8.0]
	var stab_length := attack_range + float(current_weapon_data.get("dagger_extra", 12.0))
	var stab_width := float(current_weapon_data.get("dagger_width", 11.0))
	var stab_multiplier := float(current_weapon_data.get("dagger_multiplier", 0.72))
	for enemy in _get_enemies():
		for lane in lanes:
			if _is_target_in_capsule(enemy.global_position - side * lane, dir, stab_length, stab_width):
				hit_any = _deal_damage(enemy, attack_damage * stab_multiplier, false, false, "") or hit_any
				break
	for hazard in _get_hazard_targets():
		for lane in lanes:
			if _is_target_in_capsule(hazard.global_position - side * lane, dir, stab_length, stab_width):
				hit_any = _deal_hazard_damage(hazard, attack_damage * stab_multiplier) or hit_any
				break
	if hit_any:
		attack_timer = minf(attack_timer, attack_cooldown * float(current_weapon_data.get("cooldown_refund", 0.42)))
	return hit_any

func _is_target_in_capsule(target_position: Vector2, dir: Vector2, length: float, radius: float) -> bool:
	var to_target := target_position - global_position
	var forward := to_target.dot(dir)
	if forward < 0.0 or forward > length:
		return false
	var closest := dir * forward
	return (to_target - closest).length() <= radius

func _spawn_weapon_action_vfx() -> void:
	var parent := get_parent()
	if parent == null:
		return
	var dir := _get_attack_dir()
	match weapon_attack_style:
		"thrust":
			var line := Line2D.new()
			line.width = clampf(float(current_weapon_data.get("thrust_width", 18.0)) * 0.32, 3.5, 6.5)
			line.default_color = Color(0.62, 0.9, 1.0, 0.86)
			line.z_index = 48
			line.add_point(Vector2.ZERO)
			line.add_point(dir * (attack_range + float(current_weapon_data.get("thrust_extra", 42.0)) + 22.0))
			parent.add_child(line)
			line.global_position = global_position + dir * 18.0
			_fade_and_free(line, 0.1, Vector2(1.12, 1.12))
		"heavy_cleave":
			var arc := Line2D.new()
			arc.width = clampf(float(current_weapon_data.get("trail_width", 6.0)) + 2.0, 7.0, 10.0)
			arc.default_color = Color(1.0, 0.5, 0.12, 0.9)
			arc.z_index = 48
			var cleave_dot := float(current_weapon_data.get("cleave_dot", -0.42))
			var half_angle := acos(clampf(cleave_dot, -0.95, 0.95))
			for index in range(30):
				var angle := lerpf(-half_angle, half_angle, float(index) / 29.0)
				arc.add_point(dir.rotated(angle) * (attack_range + float(current_weapon_data.get("cleave_extra", 22.0)) + 10.0))
			parent.add_child(arc)
			arc.global_position = global_position
			_fade_and_free(arc, 0.18, Vector2(1.22, 1.22))
		"double_stab":
			for lane in [-1.0, 1.0]:
				var line := Line2D.new()
				line.width = 4.0
				line.default_color = Color(0.34, 1.0, 0.72, 0.78)
				line.z_index = 48
				var side: Vector2 = dir.orthogonal() * 9.0 * lane
				line.add_point(side)
				line.add_point(side + dir * (attack_range + float(current_weapon_data.get("dagger_extra", 12.0)) + 8.0))
				parent.add_child(line)
				line.global_position = global_position
				_fade_and_free(line, 0.07, Vector2(1.08, 1.08))
		_:
			var slash := Line2D.new()
			slash.width = 5.0
			slash.default_color = Color(0.68, 0.94, 1.0, 0.72)
			slash.z_index = 48
			var half_angle := float(current_weapon_data.get("slash_angle", 0.78))
			for index in range(18):
				var angle := lerpf(-half_angle, half_angle, float(index) / 17.0)
				slash.add_point(dir.rotated(angle) * (attack_range + 10.0))
			parent.add_child(slash)
			slash.global_position = global_position
			_fade_and_free(slash, 0.1, Vector2(1.14, 1.14))

func _spawn_action_hitbox_debug(action_data: Dictionary) -> void:
	if not show_attack_range:
		return
	var parent := get_parent()
	if parent == null:
		return
	var hitbox: Dictionary = action_data.get("hitbox", {})
	var shape := str(hitbox.get("shape", "arc"))
	var dir := _get_attack_dir()
	match shape:
		"capsule":
			var line := _make_debug_hitbox_line(Color(0.78, 0.96, 1.0, 0.74))
			line.width = maxf(float(hitbox.get("width", 18.0)) * 2.0, 8.0)
			line.add_point(Vector2.ZERO)
			line.add_point(dir * float(hitbox.get("range", attack_range)))
			parent.add_child(line)
			line.global_position = global_position
			_fade_and_free(line, float(action_data.get("active_time", 0.08)), Vector2(1.02, 1.02))
		"double_capsule":
			var side := dir.orthogonal() * float(hitbox.get("lane_offset", 8.0))
			for lane in [-1.0, 1.0]:
				var line := _make_debug_hitbox_line(Color(0.55, 1.0, 0.76, 0.72))
				line.width = maxf(float(hitbox.get("width", 11.0)) * 2.0, 7.0)
				line.add_point(side * lane)
				line.add_point(side * lane + dir * float(hitbox.get("range", attack_range)))
				parent.add_child(line)
				line.global_position = global_position
				_fade_and_free(line, float(action_data.get("active_time", 0.05)), Vector2(1.02, 1.02))
		"execution":
			var ring := _make_debug_hitbox_line(Color(1.0, 0.82, 0.24, 0.78))
			ring.width = 5.0
			ring.closed = true
			var radius := float(hitbox.get("range", 72.0))
			for index in range(40):
				var angle := TAU * float(index) / 40.0
				ring.add_point(Vector2(cos(angle), sin(angle)) * radius)
			parent.add_child(ring)
			ring.global_position = global_position
			_fade_and_free(ring, float(action_data.get("active_time", 0.075)), Vector2(1.08, 1.08))
		_:
			var arc := _make_debug_hitbox_line(Color(0.74, 0.95, 1.0, 0.72))
			arc.width = 4.0
			arc.closed = true
			arc.add_point(Vector2.ZERO)
			var radius := float(hitbox.get("range", attack_range))
			var half_angle := float(hitbox.get("angle", 0.78))
			if hitbox.has("dot"):
				half_angle = acos(clampf(float(hitbox.get("dot", -0.42)), -0.95, 0.95))
			for index in range(24):
				var angle := lerpf(-half_angle, half_angle, float(index) / 23.0)
				arc.add_point(dir.rotated(angle) * radius)
			parent.add_child(arc)
			arc.global_position = global_position
			_fade_and_free(arc, float(action_data.get("active_time", 0.08)), Vector2(1.04, 1.04))

func _make_debug_hitbox_line(color: Color) -> Line2D:
	var line := Line2D.new()
	line.default_color = color
	line.z_index = 160
	line.antialiased = true
	return line

func _fade_and_free(node: CanvasItem, duration: float, target_scale: Vector2) -> void:
	var tween := create_tween()
	tween.set_ignore_time_scale(true)
	tween.set_parallel(true)
	tween.tween_property(node, "modulate:a", 0.0, duration)
	tween.tween_property(node, "scale", target_scale, duration)
	tween.finished.connect(func():
		if is_instance_valid(node):
			node.queue_free()
	)

func _play_weapon_swing_sfx() -> void:
	var parent := get_parent()
	if parent == null:
		return
	var player_2d := AudioStreamPlayer2D.new()
	player_2d.global_position = global_position
	player_2d.volume_db = -8.5
	var stream := AudioStreamGenerator.new()
	stream.mix_rate = 22050.0
	stream.buffer_length = 0.14
	player_2d.stream = stream
	parent.add_child(player_2d)
	player_2d.play()
	var playback := player_2d.get_stream_playback() as AudioStreamGeneratorPlayback
	if playback:
		var mix_rate := 22050.0
		var frame_count := int(mix_rate * 0.105)
		var tone := float(current_weapon_data.get("swing_tone", 420.0))
		var weapon_weight := clampf(attack_damage / 30.0, 0.45, 1.35)
		for frame_index in frame_count:
			var time := float(frame_index) / mix_rate
			var ratio := float(frame_index) / maxf(float(frame_count), 1.0)
			var attack_env := clampf(ratio / 0.08, 0.0, 1.0)
			var decay_env := pow(1.0 - ratio, 1.75)
			var envelope := attack_env * decay_env
			var sweep_freq := lerpf(tone * 1.55, tone * 0.48, ratio)
			var blade := sin(TAU * sweep_freq * time) * 0.14 * envelope
			var edge := sin(TAU * (sweep_freq * 2.35) * time) * 0.065 * envelope
			var air := randf_range(-1.0, 1.0) * 0.055 * envelope * (1.0 - ratio)
			var low := sin(TAU * 92.0 * time) * 0.045 * envelope * weapon_weight
			var sample := blade + edge + air + low
			playback.push_frame(Vector2(sample, sample))
	var cleanup_timer := parent.get_tree().create_timer(0.16, false, false, true)
	cleanup_timer.timeout.connect(func():
		if is_instance_valid(player_2d):
			player_2d.queue_free()
	)

func _launch_boomerang() -> void:
	_set_attack_cooldown()
	is_attacking = true
	attack_visual_timer = 0.22
	var origin := global_position
	var dir := _get_attack_dir()
	var visual := Polygon2D.new()
	visual.polygon = PackedVector2Array([Vector2(-8, -4), Vector2(8, 0), Vector2(-8, 4)])
	visual.color = Color(0.65, 0.9, 1.0)
	get_parent().add_child(visual)
	visual.global_position = origin
	_attach_auto_fade(visual, 0.46, 0.32, 1.0)
	var hit_any := false
	for enemy in _get_enemies():
		var to_enemy := enemy.global_position - origin
		if to_enemy.length() <= 210.0 and dir.dot(to_enemy.normalized()) > 0.55:
			hit_any = _deal_damage(enemy, attack_damage * 0.85, false, false, "boomerang_blade") or hit_any
	for hazard in _get_hazard_targets():
		var to_hazard := hazard.global_position - origin
		if to_hazard.length() <= 210.0 and dir.dot(to_hazard.normalized()) > 0.55:
			hit_any = _deal_hazard_damage(hazard, attack_damage * 0.85, origin) or hit_any
	var tween := create_tween()
	tween.tween_property(visual, "global_position", origin + dir * 180.0, 0.18)
	tween.tween_property(visual, "global_position", origin, 0.18)
	await tween.finished
	visual.queue_free()
	attack_timer = 0.0
	_after_attack(hit_any)
	is_attacking = false

func _try_quantum_strike() -> bool:
	if not _has_card("quantum_strike") or quantum_cooldown_timer > 0.0:
		return false
	for enemy in _get_enemies():
		var distance := global_position.distance_to(enemy.global_position)
		if abs(distance - TILE_SIZE * 3.0) <= 18.0:
			var back_dir := (enemy.global_position - global_position).normalized()
			global_position = enemy.global_position + back_dir * 30.0
			quantum_cooldown_timer = 5.0
			return _deal_damage(enemy, attack_damage * 2.0, true, false, "quantum_strike")
	return false

func _try_parry() -> void:
	if not _can_parry_action():
		return
	_interrupt_action_for("parry")
	is_parrying = true
	var window := parry_window
	if (_has_card("zanshin") or _has_global_tag("zanshin")) and kill_parry_timer > 0.0:
		window *= 2.0
	var action_data := ACTION_FRAMES.player_parry(window)
	parry_startup_timer = float(action_data.get("windup_time", 0.025))
	parry_timer = parry_startup_timer + window
	_begin_action_timeline("parry", action_data)

func _try_dash() -> void:
	if not _can_dash_action():
		return
	_interrupt_action_for("dash")
	_cancel_parry_frames()
	var dash_origin := global_position
	var dash_dir := _get_dash_direction()
	var action_data := ACTION_FRAMES.player_dash(dash_duration, PERFECT_DODGE_WINDOW)
	_begin_action_timeline("dash", action_data)
	_set_action_phase("active")
	is_dashing = true
	dash_timer = dash_duration
	attack_visual_timer = 0.0
	dash_cooldown_timer = dash_cooldown
	perfect_dodge_timer = PERFECT_DODGE_WINDOW
	perfect_dodge_used = false
	if dash_dir == Vector2.ZERO:
		dash_dir = Vector2.RIGHT
	velocity = dash_dir * dash_speed
	if _is_enemy_near(global_position, 115.0):
		_gain_heat(8.0)
	_emit_dash_start(dash_origin, dash_dir)
	if next_dash_knockback:
		_dash_knockback_enemies()
		next_dash_knockback = false

func receive_attack(attacker_position: Vector2, damage: int, attacker: Enemy = null, unblockable: bool = false) -> String:
	if is_dashing:
		if perfect_dodge_timer > 0.0 and not perfect_dodge_used:
			_trigger_perfect_dodge(attacker_position)
			return "perfect_dodge"
		if not unblockable:
			return "dash_avoid"
	var enemy_node := attacker
	if enemy_node == null:
		enemy_node = get_tree().get_first_node_in_group("enemy") as Enemy
	if (_is_parry_active() or attack_parry_timer > 0.0) and not unblockable:
		if enemy_node:
			enemy_node.stun(0.7)
			if not enemy_node.should_defer_parry_stagger():
				enemy_node.break_stagger(2.0)
			_deal_damage(enemy_node, 12.0, false, false, "parry")
		emit_signal("parry_success")
		parry_crit_timer = 2.0
		_set_heat(HEAT_MAX)
		heat_grace_timer = HEAT_DECAY_DELAY
		_emit_parry_success(enemy_node, attacker_position, damage)
		emit_signal("parry_burst", attacker_position)
		emit_signal("combat_feedback", 0.12, 13.0)
		is_parrying = false
		attack_parry_timer = 0.0
		parry_timer = 0.0
		parry_startup_timer = 0.0
		if current_action_name == "parry":
			_clear_action_timeline()
		return "parried"
	var final_damage: int = max(roundi(float(damage) * damage_taken_multiplier), 1)
	current_hp = max(current_hp - final_damage, 0)
	hurt_visual_timer = 0.18
	_cancel_action_on_hurt()
	_spawn_player_hurt_text(final_damage)
	_trigger_player_hurt_feedback(final_damage)
	_set_heat(heat * 0.5)
	emit_signal("hp_changed", current_hp, max_hp)
	_emit_player_hurt(enemy_node, final_damage, attacker_position)
	emit_signal("combat_feedback", 0.0, clampf(float(final_damage) * 0.45, 4.0, 12.0))
	if not (_has_talent("frenzy_rhythm") and is_heat_boiling()):
		rhythm_stacks = 0
	if not _has_card("gravity_boots") and not (_has_talent("frenzy_rhythm") and is_heat_boiling()):
		var knock_dir := (global_position - attacker_position).normalized()
		global_position += knock_dir * 12.0
	if current_hp <= 0:
		emit_signal("player_died")
	return "hit"

func _cancel_action_on_hurt() -> void:
	is_attacking = false
	is_charging_attack = false
	is_parrying = false
	parry_timer = 0.0
	parry_startup_timer = 0.0
	attack_visual_timer = 0.0
	charge_timer = 0.0
	_clear_action_timeline()

func take_damage(amount: float, source_position: Vector2 = Vector2.INF, _ignore_shield: bool = true) -> bool:
	var hit_source := source_position
	if hit_source == Vector2.INF:
		hit_source = global_position
	receive_attack(hit_source, max(roundi(amount), 1), null, true)
	return current_hp <= 0

func apply_buff(buff_id: String) -> void:
	match buff_id:
		"attack_up":
			attack_damage += 5
		"parry_heal":
			_heal(20)
		"dash_up":
			dash_speed += 90.0
			move_speed += 15.0

func equip_primary_weapon(item_id: String) -> void:
	primary_weapon_id = item_id
	current_weapon_data = EQUIPMENT_DB.get_weapon(item_id)
	set_weapon_visual_style(String(current_weapon_data.get("visual_style", "normal")))
	_recalculate_equipment_stats()
	_setup_weapon_model_overlay()
	_rebuild_weapon_model_shape()
	_show_item_state_text("%s：%s" % [
		String(current_weapon_data.get("display_name", "普通剑")),
		String(current_weapon_data.get("role", "均衡"))
	])
	emit_signal("cards_changed", get_card_ids())

func add_passive_item(item_id: String) -> void:
	passive_items[item_id] = int(passive_items.get(item_id, 0)) + 1
	match item_id:
		"haste_charm":
			_show_item_state_text("攻速护符")
		"iron_heart":
			change_max_hp(20)
			heal_flat(20)
			_show_item_state_text("铁心")
		"swift_boots":
			_show_item_state_text("轻羽靴")
		"whetstone":
			_show_item_state_text("磨刀石")
		"vampire_ring":
			_show_item_state_text("吸血戒")
		"keen_charm":
			_show_item_state_text("锐眼护符")
		"stone_ward":
			_show_item_state_text("石肤符")
		"wind_feather":
			_show_item_state_text("风羽")
	_recalculate_equipment_stats()
	emit_signal("cards_changed", get_card_ids())

func _recalculate_equipment_stats() -> void:
	attack_damage = float(current_weapon_data.get("damage", 15.0))
	attack_cooldown = float(current_weapon_data.get("cooldown", 0.25))
	attack_range = float(current_weapon_data.get("range", 44.0))
	weapon_arc_dot = float(current_weapon_data.get("arc_dot", 0.1))
	weapon_trail_width = float(current_weapon_data.get("trail_width", 3.0))
	weapon_attack_style = String(current_weapon_data.get("attack_style", "arc_slash"))
	move_speed = base_move_speed
	dash_cooldown = base_dash_cooldown
	bonus_crit_chance = 0.0
	damage_taken_multiplier = 1.0
	kill_heal_amount = 0

	attack_damage += 3.0 * float(_passive_count("whetstone"))
	attack_damage += energy_siphon_bonus
	attack_cooldown *= pow(0.72, float(_passive_count("haste_charm")))
	attack_cooldown = maxf(attack_cooldown, 0.08)
	dash_cooldown = maxf(base_dash_cooldown * pow(0.85, float(_passive_count("swift_boots"))), 0.45)
	move_speed += 18.0 * float(_passive_count("wind_feather"))
	bonus_crit_chance += 0.12 * float(_passive_count("keen_charm"))
	damage_taken_multiplier *= pow(0.85, float(_passive_count("stone_ward")))
	kill_heal_amount = 3 * _passive_count("vampire_ring")

func _passive_count(item_id: String) -> int:
	return int(passive_items.get(item_id, 0))

func get_primary_weapon_name() -> String:
	return String(current_weapon_data.get("display_name", "普通剑"))

func get_primary_weapon_id() -> String:
	return primary_weapon_id

func get_primary_weapon_role() -> String:
	return String(current_weapon_data.get("role", "均衡"))

func get_primary_weapon_stat_line() -> String:
	return String(current_weapon_data.get("stat_line", ""))

func get_action_frame_debug() -> String:
	if current_action_name == "":
		return "动作：空闲  %s" % _aim_debug_text()
	var phase_text := ACTION_FRAMES.phase_name(current_action_phase)
	var elapsed_frame := roundi(current_action_elapsed * ACTION_FRAMES.FRAME_RATE)
	var phase_frame := roundi(current_action_phase_elapsed * ACTION_FRAMES.FRAME_RATE)
	var phase_total_frame := maxi(roundi(current_action_phase_duration * ACTION_FRAMES.FRAME_RATE), 1)
	var active_start := roundi(float(current_action_data.get("active_start", 0.0)) * ACTION_FRAMES.FRAME_RATE)
	var active_end := roundi(float(current_action_data.get("active_end", 0.0)) * ACTION_FRAMES.FRAME_RATE)
	var cancel_frame := roundi(float(current_action_data.get("cancel_after", 999.0)) * ACTION_FRAMES.FRAME_RATE)
	var cancel_text := "不可取消"
	if cancel_frame < 900:
		cancel_text = "取消F%d" % cancel_frame
	return "动作：%s/%s F%d  %d/%d  判定F%d-F%d  %s  %s" % [
		_action_debug_name(current_action_name),
		phase_text,
		elapsed_frame,
		phase_frame,
		phase_total_frame,
		active_start,
		active_end,
		cancel_text,
		_aim_debug_text()
	]

func _aim_debug_text() -> String:
	var angle := roundi(rad_to_deg(_get_attack_dir().angle()))
	return "瞄准:%s %d°" % ["鼠标" if aim_source == "mouse" else "移动", angle]

func _action_debug_name(action_name: String) -> String:
	match action_name:
		"attack":
			return "攻击"
		"parry":
			return "防反"
		"dash":
			return "冲刺"
		"execution":
			return "处决"
		_:
			return action_name

func get_passive_count() -> int:
	var count := 0
	for value in passive_items.values():
		count += int(value)
	return count

func get_passive_summary(max_entries: int = 4) -> String:
	var parts: Array[String] = []
	for item_id in passive_items.keys():
		var count := int(passive_items[item_id])
		if count <= 0:
			continue
		var item_data := EQUIPMENT_DB.get_passive(String(item_id))
		var label := String(item_data.get("display_name", item_id))
		if count > 1:
			label += "x%d" % count
		parts.append(label)
		if parts.size() >= max_entries:
			break
	if parts.is_empty():
		return "无被动"
	var total_count := get_passive_count()
	if total_count > parts.size():
		parts.append("+%d" % (total_count - parts.size()))
	return " / ".join(parts)

func _show_item_state_text(text: String) -> void:
	state_label.text = text

func _deal_damage(enemy: Enemy, base_damage: float, forced_crit: bool = false, is_execution: bool = false, source_card_id: String = "") -> bool:
	if not is_instance_valid(enemy):
		return false
	var damage := base_damage
	var crit_chance := bonus_crit_chance
	if parry_crit_timer > 0.0:
		crit_chance += 0.5
	if _desperate_active():
		crit_chance = 1.0
	var dodge_crit := next_attack_forced_crit
	var was_crit := forced_crit or dodge_crit or randf() < crit_chance
	if dodge_crit:
		next_attack_forced_crit = false
	if was_crit:
		damage *= 2.0
	if is_execution:
		damage *= 3.0
	if _has_talent("deathbound"):
		damage *= 2.5
	var damage_info := {
		"base_damage": base_damage,
		"final_damage": damage,
		"was_crit": was_crit,
		"forced_crit": forced_crit,
		"perfect_dodge_crit": dodge_crit,
		"execution": is_execution,
		"killed": false,
		"attacker_position": global_position,
		"card_ids": get_card_ids(),
		"source_card_id": source_card_id,
		"source_affixes": _get_source_affixes(source_card_id),
		"heat": heat,
		"heat_stage": get_heat_stage(),
		"heat_is_boiling": is_heat_boiling()
	}
	_emit_before_enemy_hit(enemy, damage_info)
	damage = float(damage_info.get("final_damage", damage))
	var ignore_shield := bool(damage_info.get("ignore_shield", false))
	if is_instance_valid(enemy):
		var poise_damage := 18.0 if was_crit else 8.0
		if _get_source_affixes(source_card_id).has("shatter_mod"):
			poise_damage *= 2.0
		if is_execution:
			poise_damage = 999.0
		enemy.reduce_poise(poise_damage)
	var killed := enemy.take_damage(damage, global_position, ignore_shield)
	damage_info["final_damage"] = damage
	damage_info["killed"] = killed
	_spawn_hit_impact(enemy.global_position, was_crit, damage)
	_play_hit_sfx(enemy.global_position, was_crit, damage)
	_trigger_basic_hit_feedback(source_card_id)
	emit_signal("enemy_hit", roundi(damage))
	_gain_heat(12.0 if not is_execution else 28.0)
	_emit_enemy_hit(enemy, damage_info)
	if is_execution:
		emit_signal("combat_feedback", 0.16, 0.0)
	elif was_crit or damage >= 28.0:
		emit_signal("combat_feedback", _hitstop_duration_for_damage(damage, was_crit), clampf(damage * 0.28, 5.0, 16.0))
	else:
		emit_signal("combat_feedback", 0.0, 2.8)
	if killed:
		_on_enemy_killed(enemy)
	return true

func _trigger_basic_hit_feedback(source_card_id: String) -> void:
	if source_card_id != "sword_aura" and source_card_id != "":
		return
	var hitstop_manager = get_node_or_null("/root/HitstopManager")
	if hitstop_manager:
		hitstop_manager.trigger_hitstop(0.065, 0.04)

func _trigger_player_hurt_feedback(damage: int) -> void:
	var hitstop_manager = get_node_or_null("/root/HitstopManager")
	if hitstop_manager:
		hitstop_manager.trigger_hitstop(0.045, 0.08)
	_play_player_hurt_sfx(damage)

func _play_player_hurt_sfx(damage: int) -> void:
	var parent := get_parent()
	if parent == null:
		return
	var player_2d := AudioStreamPlayer2D.new()
	player_2d.global_position = global_position
	player_2d.volume_db = -6.5
	var stream := AudioStreamGenerator.new()
	stream.mix_rate = 22050.0
	stream.buffer_length = 0.16
	player_2d.stream = stream
	parent.add_child(player_2d)
	player_2d.play()
	var playback := player_2d.get_stream_playback() as AudioStreamGeneratorPlayback
	if playback:
		var mix_rate := 22050.0
		var frame_count := int(mix_rate * 0.13)
		var base_freq := clampf(180.0 - float(damage) * 4.0, 90.0, 180.0)
		for frame_index in frame_count:
			var time := float(frame_index) / mix_rate
			var ratio := float(frame_index) / maxf(float(frame_count), 1.0)
			var envelope := pow(1.0 - ratio, 1.65)
			var punch := sin(TAU * base_freq * time) * 0.24 * envelope
			var bite := sin(TAU * (base_freq * 3.6) * time) * 0.08 * envelope
			var crack := randf_range(-1.0, 1.0) * 0.08 * envelope * clampf(1.0 - ratio * 2.6, 0.0, 1.0)
			var sample := punch + bite + crack
			playback.push_frame(Vector2(sample, sample))
	var cleanup_timer := parent.get_tree().create_timer(0.18, false, false, true)
	cleanup_timer.timeout.connect(func():
		if is_instance_valid(player_2d):
			player_2d.queue_free()
	)

func _spawn_player_hurt_text(damage: int) -> void:
	var label := Label.new()
	label.text = "-%d" % damage
	label.add_theme_font_size_override("font_size", 20)
	label.modulate = Color(1.0, 0.18, 0.12, 1.0)
	get_parent().add_child(label)
	label.global_position = global_position + Vector2(-12.0, -46.0)
	var tween := create_tween()
	tween.set_ignore_time_scale(true)
	tween.set_parallel(true)
	tween.tween_property(label, "global_position", label.global_position + Vector2(0.0, -28.0), 0.38)
	tween.tween_property(label, "modulate:a", 0.0, 0.38)
	tween.finished.connect(func():
		if is_instance_valid(label):
			label.queue_free()
	)

func _spawn_hit_impact(effect_position: Vector2, was_crit: bool, damage: float) -> void:
	var scale_value := clampf(0.68 + damage * 0.018, 0.78, 1.45)
	var hit_dir := _get_attack_dir()
	if was_crit:
		_spawn_fx_sprite("fx_crit_burst", effect_position, Vector2.ONE * scale_value, 0.18, randf_range(-0.25, 0.25), 92)
		_spawn_fx_sprite("fx_crit_slash", effect_position + hit_dir * 12.0, Vector2.ONE * (scale_value * 0.86), 0.16, hit_dir.angle(), 91)
		_spawn_radial_sparks(effect_position, 10, Color(1.0, 0.82, 0.18, 0.95), 56.0, 0.18)
	else:
		_spawn_fx_sprite("fx_hit_ring", effect_position, Vector2.ONE * scale_value, 0.13, randf_range(-0.2, 0.2), 88)
		_spawn_fx_sprite("fx_hit_spark", effect_position, Vector2.ONE * (scale_value * 0.82), 0.12, randf_range(-0.7, 0.7), 89)
		_spawn_radial_sparks(effect_position, 6, Color(0.62, 0.92, 1.0, 0.78), 38.0, 0.13)

func _spawn_fx_sprite(texture_id: String, effect_position: Vector2, start_scale: Vector2, duration: float, rotation_value: float = 0.0, z: int = 90) -> void:
	var parent := get_parent()
	if parent == null:
		return
	var texture := _load_fx_texture(texture_id)
	if texture == null:
		return
	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.centered = true
	sprite.global_position = effect_position
	sprite.scale = start_scale
	sprite.rotation = rotation_value
	sprite.z_index = z
	parent.add_child(sprite)
	var tween := create_tween()
	tween.set_ignore_time_scale(true)
	tween.set_parallel(true)
	tween.tween_property(sprite, "scale", start_scale * 1.55, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(sprite, "modulate:a", 0.0, duration)
	tween.finished.connect(func():
		if is_instance_valid(sprite):
			sprite.queue_free()
	)

func _spawn_radial_sparks(effect_position: Vector2, count: int, color: Color, length: float, duration: float) -> void:
	var parent := get_parent()
	if parent == null:
		return
	for index in range(count):
		var angle := TAU * float(index) / float(count) + randf_range(-0.12, 0.12)
		var direction := Vector2.RIGHT.rotated(angle)
		var spark := Line2D.new()
		spark.width = 2.0 if count <= 6 else 3.0
		spark.default_color = color
		spark.z_index = 93
		spark.add_point(Vector2.ZERO)
		spark.add_point(direction * randf_range(length * 0.42, length))
		parent.add_child(spark)
		spark.global_position = effect_position
		var tween := create_tween()
		tween.set_ignore_time_scale(true)
		tween.set_parallel(true)
		tween.tween_property(spark, "global_position", effect_position + direction * randf_range(14.0, 28.0), duration)
		tween.tween_property(spark, "modulate:a", 0.0, duration)
		tween.finished.connect(func():
			if is_instance_valid(spark):
				spark.queue_free()
		)

func _load_fx_texture(texture_id: String) -> Texture2D:
	var path := "%s/%s.png" % [COMBAT_UI_DIR, texture_id]
	if fx_texture_cache.has(path):
		return fx_texture_cache[path]
	if ResourceLoader.exists(path):
		var texture := load(path) as Texture2D
		if texture:
			fx_texture_cache[path] = texture
			return texture
	var image := Image.new()
	if image.load(ProjectSettings.globalize_path(path)) != OK:
		return null
	var image_texture := ImageTexture.create_from_image(image)
	fx_texture_cache[path] = image_texture
	return image_texture

func _play_hit_sfx(effect_position: Vector2, was_crit: bool, damage: float) -> void:
	var parent := get_parent()
	if parent == null:
		return
	var player_2d := AudioStreamPlayer2D.new()
	player_2d.global_position = effect_position
	player_2d.volume_db = -7.5 if not was_crit else -5.0
	var stream := AudioStreamGenerator.new()
	stream.mix_rate = 22050.0
	stream.buffer_length = 0.16
	player_2d.stream = stream
	parent.add_child(player_2d)
	player_2d.play()
	var playback := player_2d.get_stream_playback() as AudioStreamGeneratorPlayback
	if playback:
		var mix_rate := 22050.0
		var frame_count := int(mix_rate * (0.095 if not was_crit else 0.13))
		var base_freq := clampf(260.0 + damage * 8.0, 260.0, 720.0)
		var weight := clampf(damage / 32.0, 0.55, 1.55)
		for frame_index in frame_count:
			var time := float(frame_index) / mix_rate
			var ratio := float(frame_index) / maxf(float(frame_count), 1.0)
			var envelope := pow(1.0 - ratio, 2.0)
			var transient := clampf(1.0 - ratio * 8.0, 0.0, 1.0)
			var thump := sin(TAU * 84.0 * time) * 0.18 * envelope * weight
			var crack := randf_range(-1.0, 1.0) * 0.16 * transient
			var edge := sin(TAU * base_freq * time) * 0.11 * envelope
			var metal := sin(TAU * (base_freq * 2.7) * time) * 0.08 * envelope
			var crit_layer := sin(TAU * (base_freq * 4.2) * time) * 0.11 * envelope if was_crit else 0.0
			var sample := thump + crack + edge + metal + crit_layer
			playback.push_frame(Vector2(sample, sample))
	var cleanup_timer := parent.get_tree().create_timer(0.18, false, false, true)
	cleanup_timer.timeout.connect(func():
		if is_instance_valid(player_2d):
			player_2d.queue_free()
	)

func set_weapon_visual_style(style_id: String) -> void:
	weapon_visual_style = style_id
	_apply_weapon_visual_style()

func _apply_weapon_visual_style() -> void:
	_apply_weapon_overlay_style()
	if body_poly == null:
		return
	var details := body_poly.get_node_or_null("ModelDetails") as Node2D
	if details == null:
		return
	var sword := details.get_node_or_null("Sword") as Polygon2D
	var sword_edge := details.get_node_or_null("SwordEdge") as Polygon2D
	var sword_spine := details.get_node_or_null("SwordSpine") as Polygon2D
	var guard := details.get_node_or_null("SwordGuard") as Polygon2D
	match weapon_visual_style:
		"dagger":
			if sword:
				sword.color = Color(0.42, 0.9, 0.72, 1.0)
			if sword_edge:
				sword_edge.color = Color(0.78, 1.0, 0.86, 1.0)
			if sword_spine:
				sword_spine.color = Color(0.9, 1.0, 0.92, 0.95)
			if guard:
				guard.color = Color(0.18, 0.54, 0.42, 1.0)
		"saber":
			if sword:
				sword.color = Color(0.95, 0.62, 0.22, 1.0)
			if sword_edge:
				sword_edge.color = Color(1.0, 0.86, 0.42, 1.0)
			if sword_spine:
				sword_spine.color = Color(1.0, 0.95, 0.58, 0.95)
			if guard:
				guard.color = Color(0.7, 0.28, 0.08, 1.0)
		"long_sword":
			if sword:
				sword.color = Color(0.66, 0.88, 1.0, 1.0)
			if sword_edge:
				sword_edge.color = Color(0.92, 0.98, 1.0, 1.0)
			if sword_spine:
				sword_spine.color = Color(0.96, 1.0, 1.0, 0.95)
			if guard:
				guard.color = Color(0.72, 0.78, 0.86, 1.0)
		_:
			if sword:
				sword.color = Color(0.86, 0.92, 0.96, 1.0)
			if sword_edge:
				sword_edge.color = Color(0.58, 0.82, 1.0, 1.0)
			if sword_spine:
				sword_spine.color = Color(0.98, 1.0, 1.0, 0.95)
			if guard:
				guard.color = Color(0.98, 0.75, 0.18, 1.0)

func _setup_weapon_model_overlay() -> void:
	if weapon_model_root != null and is_instance_valid(weapon_model_root):
		return
	weapon_model_root = Node2D.new()
	weapon_model_root.name = "WeaponModel"
	weapon_model_root.z_index = 32
	add_child(weapon_model_root)
	weapon_model_handle = _make_weapon_poly("Handle", PackedVector2Array(), Color(0.18, 0.12, 0.08, 1.0), 0)
	weapon_model_blade = _make_weapon_poly("Blade", PackedVector2Array(), Color(0.86, 0.92, 0.96, 1.0), 2)
	weapon_model_edge = _make_weapon_poly("Edge", PackedVector2Array(), Color(0.58, 0.82, 1.0, 1.0), 3)
	weapon_model_guard = _make_weapon_poly("Guard", PackedVector2Array(), Color(0.98, 0.75, 0.18, 1.0), 4)
	weapon_model_root.add_child(weapon_model_handle)
	weapon_model_root.add_child(weapon_model_blade)
	weapon_model_root.add_child(weapon_model_edge)
	weapon_model_root.add_child(weapon_model_guard)
	_rebuild_weapon_model_shape()
	_apply_weapon_overlay_style()
	_set_builtin_weapon_visible(false)

func _make_weapon_poly(node_name: String, points: PackedVector2Array, color: Color, z: int) -> Polygon2D:
	var node := Polygon2D.new()
	node.name = node_name
	node.polygon = points
	node.color = color
	node.z_index = z
	var outline := Line2D.new()
	outline.name = "Outline"
	outline.width = 1.2
	outline.default_color = Color(0.01, 0.012, 0.012, 0.82)
	outline.closed = true
	outline.z_index = z + 1
	node.add_child(outline)
	return node

func _rebuild_weapon_model_shape() -> void:
	if weapon_model_root == null:
		return
	var weapon_id := primary_weapon_id
	var style := String(current_weapon_data.get("attack_style", weapon_attack_style))
	match weapon_id:
		"dagger":
			_set_weapon_polygons(
				PackedVector2Array([Vector2(-10, -2), Vector2(12, -2), Vector2(12, 2), Vector2(-10, 2)]),
				PackedVector2Array([Vector2(10, -5), Vector2(42, -3), Vector2(50, 0), Vector2(42, 3), Vector2(10, 5)]),
				PackedVector2Array([Vector2(38, -3), Vector2(52, 0), Vector2(38, 3)]),
				PackedVector2Array([Vector2(6, -8), Vector2(13, -8), Vector2(13, 8), Vector2(6, 8)])
			)
		"spear":
			_set_weapon_polygons(
				PackedVector2Array([Vector2(-13, -2), Vector2(82, -2), Vector2(82, 2), Vector2(-13, 2)]),
				PackedVector2Array([Vector2(48, -3), Vector2(91, -4), Vector2(112, 0), Vector2(91, 4), Vector2(48, 3)]),
				PackedVector2Array([Vector2(86, -4), Vector2(116, 0), Vector2(86, 4)]),
				PackedVector2Array([Vector2(26, -6), Vector2(34, -6), Vector2(34, 6), Vector2(26, 6)])
			)
		"axe":
			_set_weapon_polygons(
				PackedVector2Array([Vector2(-10, -3), Vector2(58, -3), Vector2(58, 3), Vector2(-10, 3)]),
				PackedVector2Array([Vector2(48, -24), Vector2(76, -18), Vector2(88, -4), Vector2(72, 12), Vector2(48, 19), Vector2(57, 0)]),
				PackedVector2Array([Vector2(70, -19), Vector2(91, -4), Vector2(72, 12), Vector2(82, -3)]),
				PackedVector2Array([Vector2(33, -7), Vector2(45, -7), Vector2(45, 7), Vector2(33, 7)])
			)
		"saber":
			_set_weapon_polygons(
				PackedVector2Array([Vector2(-9, -2), Vector2(17, -2), Vector2(17, 2), Vector2(-9, 2)]),
				PackedVector2Array([Vector2(12, -7), Vector2(52, -13), Vector2(76, -7), Vector2(66, 5), Vector2(18, 8)]),
				PackedVector2Array([Vector2(52, -13), Vector2(78, -8), Vector2(66, 5), Vector2(62, 0)]),
				PackedVector2Array([Vector2(8, -9), Vector2(17, -9), Vector2(19, 9), Vector2(7, 9)])
			)
		_:
			if style == "thrust":
				_set_weapon_polygons(
					PackedVector2Array([Vector2(-10, -2), Vector2(16, -2), Vector2(16, 2), Vector2(-10, 2)]),
					PackedVector2Array([Vector2(12, -4), Vector2(58, -5), Vector2(75, 0), Vector2(58, 5), Vector2(12, 4)]),
					PackedVector2Array([Vector2(55, -5), Vector2(78, 0), Vector2(55, 5)]),
					PackedVector2Array([Vector2(7, -8), Vector2(17, -8), Vector2(17, 8), Vector2(7, 8)])
				)
			else:
				_set_weapon_polygons(
					PackedVector2Array([Vector2(-10, -2), Vector2(16, -2), Vector2(16, 2), Vector2(-10, 2)]),
					PackedVector2Array([Vector2(12, -5), Vector2(48, -7), Vector2(65, 0), Vector2(48, 7), Vector2(12, 5)]),
					PackedVector2Array([Vector2(46, -7), Vector2(68, 0), Vector2(46, 7)]),
					PackedVector2Array([Vector2(7, -9), Vector2(17, -9), Vector2(17, 9), Vector2(7, 9)])
				)
	_apply_weapon_overlay_style()

func _set_weapon_polygons(handle_points: PackedVector2Array, blade_points: PackedVector2Array, edge_points: PackedVector2Array, guard_points: PackedVector2Array) -> void:
	weapon_model_handle.polygon = handle_points
	weapon_model_blade.polygon = blade_points
	weapon_model_edge.polygon = edge_points
	weapon_model_guard.polygon = guard_points
	_update_weapon_outline(weapon_model_handle)
	_update_weapon_outline(weapon_model_blade)
	_update_weapon_outline(weapon_model_edge)
	_update_weapon_outline(weapon_model_guard)

func _update_weapon_outline(poly: Polygon2D) -> void:
	if poly == null:
		return
	var outline := poly.get_node_or_null("Outline") as Line2D
	if outline == null:
		return
	outline.clear_points()
	for point in poly.polygon:
		outline.add_point(point)

func _apply_weapon_overlay_style() -> void:
	if weapon_model_root == null:
		return
	var blade_color := Color(0.86, 0.92, 0.96, 1.0)
	var edge_color := Color(0.58, 0.82, 1.0, 1.0)
	var guard_color := Color(0.98, 0.75, 0.18, 1.0)
	match weapon_visual_style:
		"dagger":
			blade_color = Color(0.42, 0.9, 0.72, 1.0)
			edge_color = Color(0.78, 1.0, 0.86, 1.0)
			guard_color = Color(0.18, 0.54, 0.42, 1.0)
		"saber":
			blade_color = Color(0.95, 0.62, 0.22, 1.0)
			edge_color = Color(1.0, 0.86, 0.42, 1.0)
			guard_color = Color(0.7, 0.28, 0.08, 1.0)
		"long_sword":
			blade_color = Color(0.66, 0.88, 1.0, 1.0)
			edge_color = Color(0.92, 0.98, 1.0, 1.0)
			guard_color = Color(0.72, 0.78, 0.86, 1.0)
	if weapon_model_blade:
		weapon_model_blade.color = blade_color
	if weapon_model_edge:
		weapon_model_edge.color = edge_color
	if weapon_model_guard:
		weapon_model_guard.color = guard_color
	if weapon_model_handle:
		weapon_model_handle.color = Color(0.18, 0.11, 0.075, 1.0)

func _update_weapon_model_overlay() -> void:
	if weapon_model_root == null:
		return
	var aim_dir := _get_attack_dir()
	var motion := _weapon_model_motion(aim_dir)
	var target_position: Vector2 = motion.get("position", Vector2(0.0, -8.0) + aim_dir * 7.0)
	var target_rotation := float(motion.get("rotation", aim_dir.angle()))
	var target_scale: Vector2 = motion.get("scale", _weapon_model_base_scale())
	var follow := float(motion.get("follow", 0.45))
	weapon_model_root.position = weapon_model_root.position.lerp(target_position, follow)
	weapon_model_root.rotation = lerp_angle(weapon_model_root.rotation, target_rotation, clampf(follow + 0.08, 0.0, 0.92))
	weapon_model_root.scale = weapon_model_root.scale.lerp(target_scale, clampf(follow * 0.85, 0.0, 0.8))
	weapon_model_root.z_index = 14 if aim_dir.y < -0.36 else 34
	weapon_model_root.visible = current_hp > 0

func _weapon_model_motion(aim_dir: Vector2) -> Dictionary:
	var side_dir := aim_dir.orthogonal()
	var base_scale := _weapon_model_base_scale()
	var offset := aim_dir * 7.0
	var angle := 0.0
	var scale := base_scale
	var follow := 0.42
	if current_action_name == "execution":
		var motion := _execution_weapon_motion(aim_dir, side_dir, base_scale)
		return motion
	if is_parrying:
		var guard_bias := -0.86
		if primary_weapon_id == "spear":
			guard_bias = -0.42
		elif primary_weapon_id == "dagger":
			guard_bias = -1.05
		offset = aim_dir * 13.0 + side_dir * -3.0
		angle = guard_bias
		scale = base_scale * Vector2(0.92, 1.08)
		follow = 0.5
	elif is_dashing:
		var dash_ratio := dash_timer / maxf(dash_duration, 0.01)
		offset = aim_dir * (13.0 + dash_ratio * 8.0)
		angle = -0.08
		if weapon_attack_style == "heavy_cleave":
			angle = -0.38
		scale = base_scale * Vector2(1.16, 0.86)
		follow = 0.58
	elif is_charging_attack:
		var charge_t := clampf(charge_timer, 0.0, 1.0)
		offset = aim_dir * (5.0 - charge_t * 9.0) + side_dir * (-8.0 * charge_t)
		angle = -0.9 - charge_t * 0.65 + sin(visual_time * 12.0) * 0.08
		scale = base_scale * Vector2(0.92 + charge_t * 0.16, 1.0 + charge_t * 0.08)
		follow = 0.32
	elif is_attacking and current_action_name == "attack":
		match weapon_attack_style:
			"thrust":
				return _thrust_weapon_motion(aim_dir, side_dir, base_scale)
			"heavy_cleave":
				return _cleave_weapon_motion(aim_dir, side_dir, base_scale)
			"double_stab":
				return _dagger_weapon_motion(aim_dir, side_dir, base_scale)
			_:
				return _slash_weapon_motion(aim_dir, side_dir, base_scale)
	return {
		"position": Vector2(0.0, -8.0) + offset,
		"rotation": aim_dir.angle() + angle,
		"scale": scale,
		"follow": follow
	}

func _slash_weapon_motion(aim_dir: Vector2, side_dir: Vector2, base_scale: Vector2) -> Dictionary:
	var t := _current_action_phase_ratio()
	var offset := aim_dir * 8.0
	var angle := 0.0
	var scale := base_scale
	var follow := 0.48
	match current_action_phase:
		"windup":
			var e := _ease_in_out_sine(t)
			offset = aim_dir * lerpf(5.0, -4.0, e) + side_dir * lerpf(0.0, -7.0, e)
			angle = lerpf(0.1, -0.78, e)
			scale = base_scale * Vector2(0.96, 1.04)
			follow = 0.34
		"active":
			var e := _ease_in_out_sine(t)
			offset = aim_dir * (12.0 + sin(e * PI) * 10.0) + side_dir * lerpf(-7.0, 7.0, e)
			angle = lerpf(-0.78, 0.62, e)
			scale = base_scale * Vector2(1.14 + sin(e * PI) * 0.1, 0.94)
			follow = 0.72
		"recover":
			var e := _ease_out_cubic(t)
			offset = aim_dir * lerpf(11.0, 7.0, e) + side_dir * lerpf(5.0, 0.0, e)
			angle = lerpf(0.62, 0.0, e)
			scale = base_scale * Vector2(lerpf(1.04, 1.0, e), lerpf(0.96, 1.0, e))
	return _weapon_motion_result(aim_dir, offset, angle, scale, follow)

func _thrust_weapon_motion(aim_dir: Vector2, side_dir: Vector2, base_scale: Vector2) -> Dictionary:
	var t := _current_action_phase_ratio()
	var spear_boost := 1.0 if primary_weapon_id == "spear" else 0.72
	var offset := aim_dir * 8.0
	var angle := 0.0
	var scale := base_scale
	var follow := 0.48
	match current_action_phase:
		"windup":
			var e := _ease_in_out_sine(t)
			offset = aim_dir * lerpf(4.0, -13.0 * spear_boost, e) + side_dir * lerpf(0.0, -2.5, e)
			angle = lerpf(0.16, -0.18, e)
			scale = base_scale * Vector2(0.9, 1.08)
			follow = 0.36
		"active":
			var e := _ease_out_back(t, 0.75)
			offset = aim_dir * (9.0 + 34.0 * spear_boost * e) + side_dir * (sin(t * PI) * 1.8)
			angle = lerpf(-0.08, 0.035, clampf(t, 0.0, 1.0))
			scale = base_scale * Vector2(1.15 + 0.22 * spear_boost * clampf(e, 0.0, 1.12), 0.8)
			follow = 0.82
		"recover":
			var e := _ease_out_cubic(t)
			offset = aim_dir * lerpf(24.0 * spear_boost, 7.0, e)
			angle = lerpf(0.04, 0.0, e)
			scale = base_scale * Vector2(lerpf(1.08, 1.0, e), lerpf(0.88, 1.0, e))
	return _weapon_motion_result(aim_dir, offset, angle, scale, follow)

func _cleave_weapon_motion(aim_dir: Vector2, side_dir: Vector2, base_scale: Vector2) -> Dictionary:
	var t := _current_action_phase_ratio()
	var is_axe := primary_weapon_id == "axe"
	var start_angle := -1.48 if is_axe else -1.12
	var end_angle := 1.18 if is_axe else 0.88
	var offset := aim_dir * 7.0
	var angle := 0.0
	var scale := base_scale
	var follow := 0.42
	match current_action_phase:
		"windup":
			var e := _ease_in_out_sine(t)
			offset = aim_dir * lerpf(4.0, -10.0 if is_axe else -6.0, e) + side_dir * lerpf(0.0, -10.0 if is_axe else -7.0, e)
			angle = lerpf(0.2, start_angle, e)
			scale = base_scale * Vector2(0.92, 1.08)
			follow = 0.28 if is_axe else 0.34
		"active":
			var e := _ease_in_out_sine(t)
			offset = aim_dir * (11.0 + sin(e * PI) * (16.0 if is_axe else 12.0)) + side_dir * lerpf(-10.0 if is_axe else -7.0, 10.0 if is_axe else 8.0, e)
			angle = lerpf(start_angle, end_angle, e)
			scale = base_scale * Vector2(1.18 + sin(e * PI) * (0.16 if is_axe else 0.08), 0.98)
			follow = 0.86
		"recover":
			var e := _ease_out_cubic(t)
			offset = aim_dir * lerpf(12.0, 7.0, e) + side_dir * lerpf(9.0, 0.0, e)
			angle = lerpf(end_angle, 0.12, e)
			scale = base_scale * Vector2(lerpf(1.08, 1.0, e), lerpf(0.94, 1.0, e))
	return _weapon_motion_result(aim_dir, offset, angle, scale, follow)

func _dagger_weapon_motion(aim_dir: Vector2, side_dir: Vector2, base_scale: Vector2) -> Dictionary:
	var t := _current_action_phase_ratio()
	var lane := -1.0 if current_action_sequence % 2 == 0 else 1.0
	var offset := aim_dir * 7.0 + side_dir * lane * 5.0
	var angle := lane * 0.16
	var scale := base_scale
	var follow := 0.58
	match current_action_phase:
		"windup":
			var e := _ease_in_out_sine(t)
			offset = aim_dir * lerpf(5.0, 0.0, e) + side_dir * lane * lerpf(4.0, 8.0, e)
			angle = lane * lerpf(0.12, 0.34, e) - 0.12
			scale = base_scale * Vector2(0.94, 1.02)
			follow = 0.52
		"active":
			var e := _ease_out_back(t, 0.55)
			offset = aim_dir * (8.0 + 20.0 * e) + side_dir * lane * 8.0
			angle = lane * 0.22 + lerpf(-0.14, 0.08, clampf(t, 0.0, 1.0))
			scale = base_scale * Vector2(1.24, 0.82)
			follow = 0.9
		"recover":
			var e := _ease_out_cubic(t)
			offset = aim_dir * lerpf(18.0, 7.0, e) + side_dir * lane * lerpf(7.0, 3.0, e)
			angle = lerpf(lane * 0.2, lane * 0.08, e)
			scale = base_scale * Vector2(lerpf(1.08, 1.0, e), lerpf(0.9, 1.0, e))
	return _weapon_motion_result(aim_dir, offset, angle, scale, follow)

func _execution_weapon_motion(aim_dir: Vector2, side_dir: Vector2, base_scale: Vector2) -> Dictionary:
	var t := _current_action_phase_ratio()
	var offset := aim_dir * 8.0
	var angle := -0.8
	var scale := base_scale * Vector2(1.08, 0.95)
	var follow := 0.5
	match current_action_phase:
		"windup":
			var e := _ease_in_out_sine(t)
			offset = aim_dir * lerpf(5.0, -10.0, e) + side_dir * lerpf(0.0, -9.0, e)
			angle = lerpf(-0.25, -1.35, e)
			follow = 0.32
		"active":
			var e := _ease_out_back(t, 0.8)
			offset = aim_dir * (14.0 + 30.0 * e) + side_dir * lerpf(-8.0, 4.0, clampf(e, 0.0, 1.0))
			angle = lerpf(-1.15, 0.48, clampf(e, 0.0, 1.0))
			scale = base_scale * Vector2(1.28, 0.86)
			follow = 0.88
		"recover":
			var e := _ease_out_cubic(t)
			offset = aim_dir * lerpf(24.0, 7.0, e)
			angle = lerpf(0.48, 0.0, e)
	return _weapon_motion_result(aim_dir, offset, angle, scale, follow)

func _weapon_motion_result(aim_dir: Vector2, offset: Vector2, angle: float, scale: Vector2, follow: float) -> Dictionary:
	return {
		"position": Vector2(0.0, -8.0) + offset,
		"rotation": aim_dir.angle() + angle,
		"scale": scale,
		"follow": follow
	}

func _current_action_phase_ratio() -> float:
	if current_action_phase_duration <= 0.0:
		return 0.0
	return clampf(current_action_phase_elapsed / current_action_phase_duration, 0.0, 1.0)

func _current_attack_motion_ratio() -> float:
	if is_charging_attack:
		return clampf(charge_timer, 0.0, 1.0)
	if current_action_name == "" or current_action_data.is_empty():
		return 0.0
	var total_time := maxf(float(current_action_data.get("total_time", 0.22)), 0.01)
	return clampf(current_action_elapsed / total_time, 0.0, 1.0)

func _weapon_model_base_scale() -> Vector2:
	match primary_weapon_id:
		"dagger":
			return Vector2(0.82, 0.82)
		"spear":
			return Vector2(1.0, 0.86)
		"axe":
			return Vector2(1.06, 1.06)
		"saber":
			return Vector2(1.0, 0.98)
		_:
			return Vector2(0.92, 0.92)

func _ease_in_out_sine(t: float) -> float:
	t = clampf(t, 0.0, 1.0)
	return -(cos(PI * t) - 1.0) * 0.5

func _ease_out_cubic(t: float) -> float:
	t = clampf(t, 0.0, 1.0)
	return 1.0 - pow(1.0 - t, 3.0)

func _ease_out_back(t: float, strength: float = 1.1) -> float:
	t = clampf(t, 0.0, 1.0) - 1.0
	return 1.0 + t * t * ((strength + 1.0) * t + strength)

func _set_builtin_weapon_visible(is_visible: bool) -> void:
	var details := body_poly.get_node_or_null("ModelDetails") as Node2D
	if details == null:
		return
	for node_name in ["Sword", "SwordEdge", "SwordSpine", "SwordGuard"]:
		var item := details.get_node_or_null(node_name) as CanvasItem
		if item:
			item.visible = is_visible

func _deal_hazard_damage(hazard: Node2D, base_damage: float, source_position: Vector2 = Vector2.INF) -> bool:
	if not is_instance_valid(hazard) or not hazard.has_method("take_damage"):
		return false
	var hit_source := global_position if source_position == Vector2.INF else source_position
	hazard.call("take_damage", base_damage, hit_source, true)
	_gain_heat(6.0)
	return true

func _try_execute_staggered_enemy() -> bool:
	var enemy := _find_staggered_enemy()
	if enemy == null:
		return false
	_set_attack_cooldown()
	is_attacking = true
	var action_data := ACTION_FRAMES.player_execution()
	attack_visual_timer = float(action_data.get("total_time", 0.375))
	var action_token := _begin_action_timeline("execution", action_data)
	var windup_time := float(action_data.get("windup_time", 0.08))
	var timer := get_tree().create_timer(windup_time)
	timer.timeout.connect(func():
		_resolve_execution_hit(enemy, action_token)
	)
	return true

func _resolve_execution_hit(enemy: Enemy, action_token: int) -> void:
	if not _is_action_token_current(action_token, "execution") or not is_instance_valid(enemy):
		_finish_execution_action(action_token)
		return
	_set_action_phase("active")
	_spawn_action_hitbox_debug(current_action_data)
	var to_enemy := enemy.global_position - global_position
	if to_enemy.length() > 24.0:
		global_position = enemy.global_position - to_enemy.normalized() * 24.0
	facing_dir = (enemy.global_position - global_position).normalized()
	var execution_damage := attack_damage * 2.2
	if enemy.is_boss() and _has_global_tag("fire"):
		execution_damage = float(enemy.max_hp) * 3.0
		_spawn_fire_execution_effect(enemy.global_position)
	_deal_damage(enemy, execution_damage, true, true, "execution")
	_after_attack(true)
	emit_signal("parry_burst", enemy.global_position)
	emit_signal("execution_triggered", (global_position + enemy.global_position) * 0.5)
	var active_timer := get_tree().create_timer(float(current_action_data.get("active_time", 0.075)))
	active_timer.timeout.connect(func():
		if not _is_action_token_current(action_token, "execution"):
			return
		_set_action_phase("recover")
		var recover_timer := get_tree().create_timer(float(current_action_data.get("recover_time", 0.22)))
		recover_timer.timeout.connect(func():
			_finish_execution_action(action_token)
		)
	)

func _finish_execution_action(action_token: int) -> void:
	if not _is_action_token_current(action_token, "execution"):
		return
	is_attacking = false
	_clear_action_timeline(action_token)

func _find_staggered_enemy() -> Enemy:
	var best_enemy: Enemy = null
	var best_distance := 99999.0
	for enemy in _get_enemies():
		if enemy.is_staggered():
			var distance := global_position.distance_to(enemy.global_position)
			if distance <= attack_range + 52.0 and distance < best_distance:
				best_enemy = enemy
				best_distance = distance
	return best_enemy

func _spawn_fire_execution_effect(effect_position: Vector2) -> void:
	var parent := get_parent()
	if parent == null:
		return
	var ring := Line2D.new()
	ring.width = 8.0
	ring.default_color = Color(1.0, 0.22, 0.04, 0.9)
	ring.closed = true
	ring.z_index = 180
	for index in range(36):
		var angle := TAU * float(index) / 36.0
		ring.add_point(Vector2(cos(angle), sin(angle)) * 26.0)
	parent.add_child(ring)
	ring.global_position = effect_position
	_attach_auto_fade(ring, 0.34, 0.02, 1.0)
	var slash := Line2D.new()
	slash.width = 10.0
	slash.default_color = Color(1.0, 0.72, 0.14, 0.95)
	slash.z_index = 181
	slash.add_point(Vector2(-70, 34))
	slash.add_point(Vector2(70, -34))
	parent.add_child(slash)
	slash.global_position = effect_position
	_attach_auto_fade(slash, 0.34, 0.02, 1.0)
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(ring, "scale", Vector2(4.0, 4.0), 0.28)
	tween.tween_property(ring, "modulate:a", 0.0, 0.28)
	tween.tween_property(slash, "scale", Vector2(1.5, 1.5), 0.18)
	tween.tween_property(slash, "modulate:a", 0.0, 0.28)
	tween.finished.connect(func():
		if is_instance_valid(ring):
			ring.queue_free()
		if is_instance_valid(slash):
			slash.queue_free()
	)

func _hitstop_duration_for_damage(damage: float, was_crit: bool) -> float:
	if was_crit:
		return clampf(0.055 + damage * 0.0012, 0.06, 0.1)
	return clampf(0.04 + damage * 0.0008, 0.05, 0.075)

func _apply_hit_cards(enemy: Enemy, killed: bool, force_attack_effects: bool = false) -> void:
	if not is_instance_valid(enemy):
		return
	if _has_card("frostbite"):
		enemy.apply_cold()
	if _has_card("bloodlust"):
		if force_attack_effects or randf() < 0.2:
			enemy.apply_bleed()
		if enemy.has_bleed() and (force_attack_effects or randf() < 0.05):
			_heal(1)
	if _has_card("armor_breaker"):
		var target_id := enemy.get_instance_id()
		if target_id == last_target_id:
			same_target_hits += 1
		else:
			last_target_id = target_id
			same_target_hits = 1
		if same_target_hits >= 4 or force_attack_effects:
			same_target_hits = 0
			enemy.apply_vulnerable(3.0)

func grant_energy_siphon_attack(amount: float) -> void:
	var gain: float = min(energy_siphon_bonus + amount, 10.0) - energy_siphon_bonus
	if gain <= 0.0:
		return
	energy_siphon_bonus += gain
	attack_damage += gain

func set_next_dash_knockback() -> void:
	dash_cooldown_timer = 0.0
	next_dash_knockback = true

func is_in_kill_parry_window() -> bool:
	return kill_parry_timer > 0.0

func heal_percent_missing(percent: float) -> void:
	_heal(roundi(float(max_hp - current_hp) * percent))

func force_max_hp(new_max_hp: int) -> void:
	max_hp = max(new_max_hp, 1)
	current_hp = min(current_hp, max_hp)
	emit_signal("hp_changed", current_hp, max_hp)

func change_max_hp(amount: int) -> void:
	_add_max_hp(amount)

func heal_flat(amount: int) -> void:
	_heal(amount)

func _after_attack(hit_any: bool) -> void:
	if _has_talent("frenzy_rhythm") and rhythm_grace_timer > 0.0 and hit_any:
		rhythm_stacks = min(rhythm_stacks + 1, MAX_RHYTHM_STACKS)
	elif not hit_any:
		rhythm_stacks = 0

func _set_attack_cooldown() -> void:
	attack_timer = attack_cooldown / _attack_speed_multiplier()

func _attack_speed_multiplier() -> float:
	var multiplier := 1.0 + float(rhythm_stacks) * 0.05
	if _desperate_active():
		multiplier += 0.5
	if is_heat_boiling():
		multiplier += 0.3
	return multiplier

func _desperate_active() -> bool:
	return _has_global_tag("desperate") and current_hp > 0 and float(current_hp) / float(max_hp) < 0.3

func _dash_knockback_enemies() -> void:
	for enemy in _get_enemies():
		if global_position.distance_to(enemy.global_position) <= 90.0:
			enemy.knockback(global_position, 70.0)

func _on_enemy_killed(_enemy: Enemy) -> void:
	kill_parry_timer = 1.0
	if kill_heal_amount > 0:
		_heal(kill_heal_amount)

func _get_enemies() -> Array[Enemy]:
	var result: Array[Enemy] = []
	for node in get_tree().get_nodes_in_group("enemy"):
		var enemy := node as Enemy
		if enemy and is_instance_valid(enemy):
			result.append(enemy)
	return result

func _get_hazard_targets() -> Array[Node2D]:
	var result: Array[Node2D] = []
	for node in get_tree().get_nodes_in_group("hazard_target"):
		var target_node := node as Node2D
		if target_node and is_instance_valid(target_node):
			result.append(target_node)
	return result

func _update_heat(delta: float) -> void:
	if heat_decay_freeze_timer > 0.0:
		return
	heat_grace_timer = max(heat_grace_timer - delta, 0.0)
	if heat <= 0.0:
		return
	var decay := 0.0
	if heat_grace_timer <= 0.0:
		decay += HEAT_FAST_DECAY
	if _is_retreating_from_nearest_enemy():
		decay = max(decay, HEAT_RETREAT_DECAY)
	if _has_talent("frenzy_rhythm"):
		decay *= 0.5
	if decay > 0.0:
		_set_heat(heat - decay * delta)

func _gain_heat(amount: float) -> void:
	if amount <= 0.0:
		return
	heat_grace_timer = HEAT_DECAY_DELAY
	_set_heat(heat + amount)

func _set_heat(value: float) -> void:
	var old_stage := get_heat_stage()
	var old_heat := heat
	heat = clampf(value, 0.0, HEAT_MAX)
	var new_stage := get_heat_stage()
	if old_stage != new_stage or abs(old_heat - heat) > 0.01:
		emit_signal("heat_changed", heat, new_stage)

func get_heat_stage() -> String:
	if heat >= 80.0:
		return "沸腾"
	if heat >= 30.0:
		return "温热"
	return "冷却"

func get_heat_info() -> Dictionary:
	return {
		"value": heat,
		"stage": get_heat_stage(),
		"is_boiling": is_heat_boiling()
	}

func is_heat_boiling() -> bool:
	return heat >= 80.0

func consume_all_heat() -> void:
	heat_grace_timer = 0.0
	_set_heat(0.0)

func _is_enemy_near(origin_position: Vector2, radius: float) -> bool:
	for enemy in _get_enemies():
		if origin_position.distance_to(enemy.global_position) <= radius:
			return true
	return false

func _is_retreating_from_nearest_enemy() -> bool:
	if velocity.length() < 8.0:
		return false
	var nearest_enemy: Enemy = null
	var best_distance := 99999.0
	for enemy in _get_enemies():
		var distance := global_position.distance_to(enemy.global_position)
		if distance < best_distance:
			best_distance = distance
			nearest_enemy = enemy
	if nearest_enemy == null or best_distance > 260.0:
		return false
	var away_dir := (global_position - nearest_enemy.global_position).normalized()
	return velocity.normalized().dot(away_dir) > 0.55

func _trigger_perfect_dodge(attacker_position: Vector2) -> void:
	perfect_dodge_used = true
	perfect_dodge_timer = 0.0
	next_attack_forced_crit = true
	heat_decay_freeze_timer = 2.0
	_gain_heat(30.0)
	if _has_talent("deathbound") and is_heat_boiling():
		_spawn_deathbound_afterimage(attacker_position)
		emit_signal("combat_feedback", 0.15, 16.0)
	emit_signal("perfect_dodge_triggered", attacker_position)
	emit_signal("combat_feedback", 0.075, 9.0)

func _spawn_deathbound_afterimage(_afterimage_position: Vector2) -> void:
	var parent := get_parent()
	if parent == null:
		return
	var shadow := Polygon2D.new()
	shadow.polygon = PackedVector2Array([Vector2(-16, -18), Vector2(16, -18), Vector2(18, 0), Vector2(16, 18), Vector2(-16, 18), Vector2(-18, 0)])
	shadow.color = Color(0.9, 0.1, 0.1, 0.55)
	parent.add_child(shadow)
	shadow.global_position = global_position
	_attach_auto_fade(shadow, 0.58, 0.08, 0.55)
	await get_tree().create_timer(0.15).timeout
	var radius := 96.0
	for enemy in _get_enemies():
		if shadow.global_position.distance_to(enemy.global_position) <= radius:
			enemy.take_damage(45.0, shadow.global_position, true)
	var ring := Line2D.new()
	ring.width = 6.0
	ring.default_color = Color(1.0, 0.05, 0.05, 0.85)
	ring.closed = true
	for index in range(32):
		var angle := TAU * float(index) / 32.0
		ring.add_point(Vector2(cos(angle), sin(angle)) * 16.0)
	parent.add_child(ring)
	ring.global_position = shadow.global_position
	_attach_auto_fade(ring, 0.22, 0.02, 1.0)
	var tween := create_tween()
	tween.tween_property(ring, "scale", Vector2(6.0, 6.0), 0.18)
	tween.parallel().tween_property(ring, "modulate:a", 0.0, 0.18)
	tween.finished.connect(func():
		if is_instance_valid(ring):
			ring.queue_free()
	)
	if is_instance_valid(shadow):
		shadow.queue_free()

func _blink_for_perfect_dodge() -> void:
	if not next_attack_forced_crit:
		return
	var nearest_enemy: Enemy = null
	var best_distance := 99999.0
	for enemy in _get_enemies():
		var distance := global_position.distance_to(enemy.global_position)
		if distance <= 185.0 and distance < best_distance:
			nearest_enemy = enemy
			best_distance = distance
	if nearest_enemy == null:
		return
	var to_enemy := nearest_enemy.global_position - global_position
	if to_enemy.length() <= 28.0:
		return
	global_position = nearest_enemy.global_position - to_enemy.normalized() * 30.0
	facing_dir = to_enemy.normalized()

func _heal(amount: int) -> void:
	if amount <= 0 or current_hp <= 0:
		return
	current_hp = min(current_hp + amount, max_hp)
	emit_signal("hp_changed", current_hp, max_hp)

func _add_max_hp(amount: int) -> void:
	if _has_talent("deathbound"):
		return
	max_hp += amount
	current_hp += amount
	emit_signal("hp_changed", current_hp, max_hp)

func _has_card(card_id: String) -> bool:
	return cards.has(card_id)

func _has_talent(talent_id: String) -> bool:
	return false

func _has_global_tag(tag: String) -> bool:
	return false

func _get_source_affixes(source_card_id: String) -> Array[String]:
	return []

func _start_attack_parry_window(source_card_id: String) -> void:
	if _get_source_affixes(source_card_id).has("parry_mod"):
		attack_parry_timer = 0.2

func _signal_bus():
	return null

func _attach_auto_fade(node: CanvasItem, lifetime: float, fade_delay: float = 0.0, start_alpha: float = 1.0) -> void:
	if node == null:
		return
	var fade = VFX_AUTO_FADE.new()
	fade.lifetime = lifetime
	fade.fade_delay = fade_delay
	fade.start_alpha = start_alpha
	node.add_child(fade)

func _emit_card_added(card_id: String) -> void:
	var bus = _signal_bus()
	if bus:
		bus.emit_card_added(self, card_id, get_card_ids())

func _emit_dash_start(origin: Vector2, direction: Vector2) -> void:
	var bus = _signal_bus()
	if bus:
		bus.emit_player_dash_start(self, origin, direction)

func _emit_dash_end() -> void:
	var bus = _signal_bus()
	if bus:
		bus.emit_player_dash_end(self, global_position)

func _emit_parry_success(target_enemy: Enemy, contact_position: Vector2, incoming_damage: int) -> void:
	var bus = _signal_bus()
	if bus:
		bus.emit_parry_success(self, target_enemy, contact_position, incoming_damage)

func _emit_before_enemy_hit(enemy: Enemy, damage_info: Dictionary) -> void:
	var bus = _signal_bus()
	if bus:
		bus.emit_before_enemy_hit(self, enemy, damage_info)

func _emit_enemy_hit(enemy: Enemy, damage_info: Dictionary) -> void:
	var bus = _signal_bus()
	if not bus:
		return
	bus.emit_enemy_hit(self, enemy, damage_info)

func _emit_player_hurt(attacker: Enemy, damage: int, attacker_position: Vector2) -> void:
	var bus = _signal_bus()
	if not bus:
		return
	bus.emit_player_hurt(self, attacker, {
		"damage": damage,
		"attacker_position": attacker_position,
		"current_hp": current_hp,
		"max_hp": max_hp,
		"card_ids": get_card_ids()
	})

func _update_visual_state() -> void:
	if hurt_visual_timer > 0.0:
		body_poly.color = Color(0.86, 0.2, 0.16)
		state_label.text = "受击"
		_set_character_sprite_state("hurt")
		_play_animation("move")
	elif is_dashing:
		body_poly.color = Color(0.22, 0.62, 0.82)
		state_label.text = "冲刺"
		_set_character_sprite_state("dash")
		_play_animation("dash")
	elif is_parrying:
		body_poly.color = Color(0.95, 0.78, 0.22)
		state_label.text = "防反" if _is_parry_active() else "防反启动"
		_set_character_sprite_state("parry")
		_play_animation("parry")
	elif is_charging_attack:
		body_poly.color = Color(0.9, 0.55, 0.22)
		state_label.text = "蓄力"
		_set_character_sprite_state("attack")
		_play_animation("attack")
	elif is_attacking:
		body_poly.color = Color(0.78, 0.34, 0.26)
		if current_action_name == "execution":
			state_label.text = "处决"
			_set_character_sprite_state("execution")
		else:
			state_label.text = "攻击"
			_set_character_sprite_state("attack")
		_play_animation("attack")
	elif _desperate_active():
		body_poly.color = Color(0.64, 0.12, 0.12)
		state_label.text = "孤注"
		_set_character_sprite_state("run" if velocity.length() > 20.0 else "idle")
		_play_animation("move")
	else:
		body_poly.color = Color(0.2, 0.28, 0.27)
		state_label.text = "移动"
		_set_character_sprite_state("run" if velocity.length() > 20.0 else "idle")
		_play_animation("move")

func _update_character_model(_delta: float) -> void:
	if character_sprite:
		_update_sprite_character_model()
		_update_weapon_model_overlay()
		return
	var details := body_poly.get_node_or_null("ModelDetails") as Node2D
	if details == null:
		_update_weapon_model_overlay()
		return
	var facing_sign := 1.0
	if abs(facing_dir.x) > 0.05:
		facing_sign = signf(facing_dir.x)
	var speed_ratio := clampf(velocity.length() / maxf(move_speed, 1.0), 0.0, 1.4)
	var bob := sin(visual_time * 11.0) * 1.6 * speed_ratio
	var hurt_kick := hurt_visual_timer / 0.18
	var dash_push := dash_timer / maxf(dash_duration, 0.01) if is_dashing else 0.0
	details.scale = Vector2(facing_sign, 1.0)
	details.position = Vector2(-hurt_kick * 4.0 * facing_sign + dash_push * 3.0 * facing_sign, bob)
	details.rotation = lerpf(details.rotation, -0.08 * facing_sign * speed_ratio + dash_push * 0.18 * facing_sign - hurt_kick * 0.22 * facing_sign, 0.35)

	var cape := details.get_node_or_null("Cape") as Node2D
	if cape:
		cape.rotation = lerpf(cape.rotation, -0.18 * facing_sign - speed_ratio * 0.24 * facing_sign + sin(visual_time * 8.0) * 0.08, 0.28)
		cape.position = Vector2(-speed_ratio * 2.0, 0)
	var head := details.get_node_or_null("Head") as Node2D
	if head:
		head.position = Vector2(0, -abs(bob) * 0.35)
		head.rotation = lerpf(head.rotation, 0.04 * sin(visual_time * 5.0), 0.25)
	var hair := details.get_node_or_null("Hair") as Node2D
	if hair:
		hair.position = Vector2(-speed_ratio * 0.8, -abs(bob) * 0.3)
	var sword := details.get_node_or_null("Sword") as Node2D
	var sword_edge := details.get_node_or_null("SwordEdge") as Node2D
	var sword_spine := details.get_node_or_null("SwordSpine") as Node2D
	var guard := details.get_node_or_null("SwordGuard") as Node2D
	var sword_angle := -0.18
	var sword_offset := Vector2.ZERO
	var sword_scale := Vector2.ONE
	if attack_visual_timer > 0.0:
		var attack_t := 1.0 - clampf(attack_visual_timer / 0.22, 0.0, 1.0)
		if is_charging_attack:
			attack_t = clampf(charge_timer, 0.0, 1.0)
		sword_angle = lerpf(-1.0, 0.72, sin(attack_t * PI))
		sword_offset = Vector2(5.0 + attack_t * 6.0, -2.0)
		sword_scale = Vector2(1.18, 1.0)
	elif is_parrying:
		sword_angle = -1.15
		sword_offset = Vector2(0, -4)
		sword_scale = Vector2(0.92, 1.08)
	elif is_dashing:
		sword_angle = -0.05
		sword_offset = Vector2(8, 0)
		sword_scale = Vector2(1.28, 0.88)
	elif is_charging_attack:
		sword_angle = -1.25 + sin(visual_time * 12.0) * 0.08
		sword_offset = Vector2(-2, -5)
	if sword:
		sword.rotation = lerpf(sword.rotation, sword_angle, 0.55)
		sword.position = sword.position.lerp(sword_offset, 0.45)
		sword.scale = sword.scale.lerp(sword_scale, 0.35)
	if sword_edge:
		sword_edge.rotation = sword.rotation if sword else sword_angle
		sword_edge.position = sword.position if sword else sword_offset
		sword_edge.scale = sword.scale if sword else sword_scale
	if sword_spine:
		sword_spine.rotation = sword.rotation if sword else sword_angle
		sword_spine.position = sword.position if sword else sword_offset
		sword_spine.scale = sword.scale if sword else sword_scale
	if guard:
		guard.rotation = sword.rotation if sword else sword_angle
		guard.position = sword.position if sword else sword_offset
	_spawn_sword_trail_if_needed()
	_update_weapon_model_overlay()

func _spawn_sword_trail_if_needed() -> void:
	if attack_visual_timer <= 0.0 or int(visual_time * 60.0) % 3 != 0:
		return
	if current_action_name == "attack" and current_action_phase == "windup":
		return
	var aim_dir := _get_attack_dir()
	var side_dir := aim_dir.orthogonal()
	match weapon_attack_style:
		"thrust":
			var trail := _make_weapon_trail_line(clampf(weapon_trail_width + 1.0, 3.5, 6.0), _weapon_trail_color(0.58), 45)
			var length := attack_range + float(current_weapon_data.get("thrust_extra", 42.0)) + 18.0
			trail.add_point(-aim_dir * 6.0)
			trail.add_point(aim_dir * length)
			get_parent().add_child(trail)
			trail.global_position = global_position + aim_dir * 18.0 + Vector2(0.0, -7.0)
			_fade_weapon_trail(trail, 0.085)
		"double_stab":
			for lane in [-1.0, 1.0]:
				var trail := _make_weapon_trail_line(3.4, Color(0.38, 1.0, 0.72, 0.5), 45)
				var offset: Vector2 = side_dir * float(lane) * 8.0
				trail.add_point(offset - aim_dir * 4.0)
				trail.add_point(offset + aim_dir * (attack_range + float(current_weapon_data.get("dagger_extra", 12.0)) + 12.0))
				get_parent().add_child(trail)
				trail.global_position = global_position + Vector2(0.0, -6.0)
				_fade_weapon_trail(trail, 0.06)
		"heavy_cleave":
			var trail := _make_weapon_trail_line(clampf(weapon_trail_width + 1.5, 6.5, 10.0), _weapon_trail_color(0.55), 45)
			var cleave_dot := float(current_weapon_data.get("cleave_dot", -0.42))
			var half_angle := acos(clampf(cleave_dot, -0.95, 0.95))
			var radius := attack_range + float(current_weapon_data.get("cleave_extra", 22.0)) + 12.0
			for index in range(12):
				var angle := lerpf(-half_angle, half_angle, float(index) / 11.0)
				trail.add_point(aim_dir.rotated(angle) * radius)
			get_parent().add_child(trail)
			trail.global_position = global_position + Vector2(0.0, -5.0)
			_fade_weapon_trail(trail, 0.14)
		_:
			var trail := _make_weapon_trail_line(weapon_trail_width, _weapon_trail_color(0.42), 45)
			var half_angle := float(current_weapon_data.get("slash_angle", 0.78))
			for index in range(8):
				var angle := lerpf(-half_angle, half_angle * 0.72, float(index) / 7.0)
				trail.add_point(aim_dir.rotated(angle) * 38.0)
			get_parent().add_child(trail)
			trail.global_position = global_position + aim_dir * 14.0 + Vector2(0.0, -6.0)
			_fade_weapon_trail(trail, 0.12)

func _make_weapon_trail_line(width: float, color: Color, z: int) -> Line2D:
	var trail := Line2D.new()
	trail.width = width
	trail.default_color = color
	trail.z_index = z
	trail.antialiased = true
	return trail

func _weapon_trail_color(alpha: float) -> Color:
	match primary_weapon_id:
		"axe":
			return Color(1.0, 0.36, 0.12, alpha)
		"saber":
			return Color(1.0, 0.62, 0.18, alpha)
		"dagger":
			return Color(0.38, 1.0, 0.72, alpha)
		"long_sword", "spear":
			return Color(0.58, 0.9, 1.0, alpha)
		_:
			return Color(0.65, 0.95, 1.0, alpha)

func _fade_weapon_trail(trail: Line2D, duration: float) -> void:
	_attach_auto_fade(trail, duration + 0.03, 0.0, 1.0)
	var tween := create_tween()
	tween.tween_property(trail, "modulate:a", 0.0, duration)
	tween.finished.connect(func():
		if is_instance_valid(trail):
			trail.queue_free()
	)

func _setup_character_model() -> void:
	if _setup_sprite_character_model():
		return
	if body_poly.get_node_or_null("ModelDetails"):
		_setup_weapon_model_overlay()
		_set_builtin_weapon_visible(false)
		return
	body_poly.polygon = PackedVector2Array([
		Vector2(-10, -11),
		Vector2(9, -12),
		Vector2(14, -1),
		Vector2(9, 15),
		Vector2(-9, 15),
		Vector2(-14, -1)
	])
	var body_outline := Line2D.new()
	body_outline.name = "BodyOutline"
	body_outline.width = 2.2
	body_outline.default_color = Color(0.02, 0.025, 0.02, 0.95)
	body_outline.closed = true
	body_outline.z_index = 8
	for point in body_poly.polygon:
		body_outline.add_point(point)
	body_poly.add_child(body_outline)

	var shadow := Polygon2D.new()
	shadow.name = "GroundShadow"
	shadow.z_index = -30
	shadow.polygon = _ellipse_points(Vector2(1, 17), Vector2(23, 6), 22)
	shadow.color = Color(0.0, 0.0, 0.0, 0.42)
	add_child(shadow)
	move_child(shadow, 0)

	var details := Node2D.new()
	details.name = "ModelDetails"
	body_poly.add_child(details)

	var cape := _make_poly("Cape", PackedVector2Array([
		Vector2(-8, -7),
		Vector2(-22, 6),
		Vector2(-12, 22),
		Vector2(-3, 12)
	]), Color(0.08, 0.16, 0.28, 1.0), -4)
	details.add_child(cape)
	details.add_child(_make_poly("CapeTrim", PackedVector2Array([
		Vector2(-18, 8),
		Vector2(-13, 21),
		Vector2(-9, 18),
		Vector2(-14, 7)
	]), Color(0.22, 0.48, 0.68, 1.0), -3))

	details.add_child(_make_poly("ArmBack", PackedVector2Array([
		Vector2(-10, -5),
		Vector2(-21, 2),
		Vector2(-18, 10),
		Vector2(-7, 4)
	]), Color(0.56, 0.68, 0.58, 1.0), 0))

	var chest := _make_poly("ChestPlate", PackedVector2Array([
		Vector2(-7, -8),
		Vector2(7, -8),
		Vector2(9, 5),
		Vector2(0, 13),
		Vector2(-9, 5)
	]), Color(0.78, 0.9, 0.78, 1.0), 1)
	details.add_child(chest)
	details.add_child(_make_poly("ChestInset", PackedVector2Array([
		Vector2(-4, -5),
		Vector2(4, -5),
		Vector2(5, 4),
		Vector2(0, 9),
		Vector2(-5, 4)
	]), Color(0.38, 0.58, 0.5, 1.0), 2))
	details.add_child(_make_poly("ShoulderL", _ellipse_points(Vector2(-10, -7), Vector2(5, 4), 10), Color(0.9, 0.94, 0.8, 1.0), 3))
	details.add_child(_make_poly("ShoulderR", _ellipse_points(Vector2(10, -7), Vector2(5, 4), 10), Color(0.9, 0.94, 0.8, 1.0), 3))
	details.add_child(_make_poly("ArmFront", PackedVector2Array([
		Vector2(9, -5),
		Vector2(22, -2),
		Vector2(21, 7),
		Vector2(8, 4)
	]), Color(0.58, 0.72, 0.6, 1.0), 3))
	details.add_child(_make_poly("Belt", PackedVector2Array([
		Vector2(-8, 5),
		Vector2(8, 5),
		Vector2(7, 9),
		Vector2(-7, 9)
	]), Color(0.22, 0.14, 0.08, 1.0), 4))
	details.add_child(_make_poly("BeltBuckle", _ellipse_points(Vector2(0, 7), Vector2(3, 2), 8), Color(0.95, 0.72, 0.18, 1.0), 5))
	details.add_child(_make_poly("BootL", PackedVector2Array([
		Vector2(-8, 12),
		Vector2(-2, 13),
		Vector2(-2, 20),
		Vector2(-11, 19)
	]), Color(0.08, 0.09, 0.1, 1.0), 2))
	details.add_child(_make_poly("BootR", PackedVector2Array([
		Vector2(2, 13),
		Vector2(8, 12),
		Vector2(11, 19),
		Vector2(2, 20)
	]), Color(0.08, 0.09, 0.1, 1.0), 2))

	var head := _make_poly("Head", _ellipse_points(Vector2(0, -20), Vector2(9, 8), 14), Color(0.9, 0.78, 0.58, 1.0), 3)
	details.add_child(head)

	var hair := _make_poly("Hair", PackedVector2Array([
		Vector2(-9, -22),
		Vector2(-4, -29),
		Vector2(6, -28),
		Vector2(11, -21),
		Vector2(6, -17),
		Vector2(-8, -17)
	]), Color(0.12, 0.1, 0.08, 1.0), 4)
	details.add_child(hair)

	var face_mark := _make_poly("FaceMark", PackedVector2Array([
		Vector2(3, -20),
		Vector2(8, -18),
		Vector2(3, -16)
	]), Color(0.12, 0.22, 0.24, 1.0), 5)
	details.add_child(face_mark)

	var sword := _make_poly("Sword", PackedVector2Array([
		Vector2(13, -3),
		Vector2(42, -18),
		Vector2(46, -14),
		Vector2(17, 1)
	]), Color(0.86, 0.92, 0.96, 1.0), 4)
	details.add_child(sword)

	var sword_edge := _make_poly("SwordEdge", PackedVector2Array([
		Vector2(36, -20),
		Vector2(48, -16),
		Vector2(42, -11)
	]), Color(0.58, 0.82, 1.0, 1.0), 5)
	details.add_child(sword_edge)
	details.add_child(_make_poly("SwordSpine", PackedVector2Array([
		Vector2(18, -4),
		Vector2(41, -16),
		Vector2(42, -14),
		Vector2(19, -2)
	]), Color(0.98, 1.0, 1.0, 0.95), 6))

	var guard := _make_poly("SwordGuard", PackedVector2Array([
		Vector2(9, -1),
		Vector2(22, -8),
		Vector2(24, -4),
		Vector2(11, 4)
	]), Color(0.98, 0.75, 0.18, 1.0), 5)
	details.add_child(guard)
	_apply_weapon_visual_style()
	_setup_weapon_model_overlay()
	_set_builtin_weapon_visible(false)

func _setup_sprite_character_model() -> bool:
	var idle_texture := _load_character_texture("player_idle")
	if idle_texture == null:
		return false
	body_poly.visible = false
	character_sprite = get_node_or_null("CharacterSprite") as Sprite2D
	if character_sprite == null:
		character_sprite = Sprite2D.new()
		character_sprite.name = "CharacterSprite"
		character_sprite.centered = true
		character_sprite.z_index = 20
		add_child(character_sprite)
	character_sprite.texture = idle_texture
	character_sprite.position = Vector2(0.0, -8.0)
	character_sprite.scale = Vector2(0.9, 0.9)
	_set_character_sprite_state("idle")
	_setup_weapon_model_overlay()
	return true

func _set_character_sprite_state(state_id: String) -> void:
	if character_sprite == null or character_sprite_state == state_id:
		return
	var texture := _load_character_texture("player_%s" % state_id)
	if texture == null:
		return
	character_sprite.texture = texture
	character_sprite_state = state_id

func _update_sprite_character_model() -> void:
	var facing_sign := 1.0
	if abs(facing_dir.x) > 0.05:
		facing_sign = signf(facing_dir.x)
	var speed_ratio := clampf(velocity.length() / maxf(move_speed, 1.0), 0.0, 1.4)
	var bob := sin(visual_time * 11.0) * 1.3 * speed_ratio
	var hurt_kick := hurt_visual_timer / 0.18
	var dash_push := dash_timer / maxf(dash_duration, 0.01) if is_dashing else 0.0
	var target_scale := Vector2(0.92 * facing_sign, 0.92)
	if is_dashing:
		target_scale = Vector2(1.06 * facing_sign, 0.82)
	elif current_action_name == "execution":
		target_scale = Vector2(1.14 * facing_sign, 0.86)
	elif is_attacking or is_charging_attack:
		target_scale = Vector2(1.02 * facing_sign, 0.94)
	elif is_parrying:
		target_scale = Vector2(0.88 * facing_sign, 1.0)
	character_sprite.scale = character_sprite.scale.lerp(target_scale, 0.32)
	character_sprite.position = Vector2(-hurt_kick * 4.0 * facing_sign + dash_push * 4.0 * facing_sign, -8.0 + bob)
	character_sprite.rotation = lerpf(character_sprite.rotation, -0.04 * facing_sign * speed_ratio + dash_push * 0.1 * facing_sign - hurt_kick * 0.16 * facing_sign, 0.26)
	if hurt_visual_timer > 0.0:
		character_sprite.modulate = Color(1.3, 0.55, 0.5, 1.0)
	elif next_attack_forced_crit:
		character_sprite.modulate = Color(1.15, 1.05, 0.78, 1.0)
	else:
		character_sprite.modulate = Color(1.0, 1.0, 1.0, 1.0)

func _load_character_texture(texture_id: String) -> Texture2D:
	var path := "%s/%s.png" % [CHARACTER_SPRITE_DIR, texture_id]
	if character_texture_cache.has(path):
		return character_texture_cache[path]
	if ResourceLoader.exists(path):
		var texture := load(path) as Texture2D
		if texture:
			character_texture_cache[path] = texture
			return texture
	var image := Image.new()
	if image.load(ProjectSettings.globalize_path(path)) != OK:
		return null
	var image_texture := ImageTexture.create_from_image(image)
	character_texture_cache[path] = image_texture
	return image_texture

func _make_poly(node_name: String, points: PackedVector2Array, color: Color, z: int) -> Polygon2D:
	var node := Polygon2D.new()
	node.name = node_name
	node.polygon = points
	node.color = color
	node.z_index = z
	var outline := Line2D.new()
	outline.name = "Outline"
	outline.width = 1.35
	outline.default_color = Color(0.015, 0.018, 0.015, 0.78)
	outline.closed = true
	outline.z_index = z + 1
	for point in points:
		outline.add_point(point)
	node.add_child(outline)
	return node

func _ellipse_points(center: Vector2, radius: Vector2, steps: int) -> PackedVector2Array:
	var points := PackedVector2Array()
	for index in range(steps):
		var angle := TAU * float(index) / float(steps)
		points.append(center + Vector2(cos(angle) * radius.x, sin(angle) * radius.y))
	return points

func _play_animation(animation_name: String) -> void:
	if current_animation == animation_name:
		return
	current_animation = animation_name
	animation_player.play(animation_name)
