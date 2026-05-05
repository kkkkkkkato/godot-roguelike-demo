extends CharacterBody2D
class_name Enemy

signal enemy_died(enemy: Enemy)
signal hp_changed(current_hp: int, max_hp: int)
signal poise_changed(current_poise: float, max_poise: float)
signal poise_broken

const GENERATED_STATUS_DIR := "res://Assets/Generated/Status"
const CHARACTER_SPRITE_DIR := "res://Assets/Generated/Characters"
const COMBAT_UI_DIR := "res://Assets/Generated/CombatUI"
const VFX_AUTO_FADE := preload("res://Scripts/VFXAutoFade.gd")

enum State { PATROL, CHASE, WINDUP, ACTIVE, GUARD, STRAFE, RECOVER }

@export var enemy_kind: String = "melee"
@export var move_speed: float = 110.0
@export var max_hp: int = 40
@export var attack_range: float = 32.0
@export var attack_cooldown: float = 1.0
@export var contact_damage: int = 12
@export var immune_to_death: bool = false
@export var training_idle: bool = false
@export var show_attack_hitbox_debug: bool = false
@export_enum("normal", "static", "aggressive", "red_only", "combo_only") var behavior_override: String = "normal"

var current_hp: int
var attack_timer := 0.0
var state_timer := 0.0
var max_poise := 0.0
var poise := 0.0
var shield_guarding := false
var target: Player
var state := State.PATROL
var base_move_speed := 110.0
var current_animation := ""
var dash_vector := Vector2.ZERO
var patrol_anchor := Vector2.ZERO
var patrol_dir := Vector2.RIGHT
var alert_tween: Tween
var status_widgets: Dictionary = {}
var status_tweens: Dictionary = {}
var status_texture_cache: Dictionary = {}
var combat_texture_cache: Dictionary = {}
var boss_phase := 1
var boss_attack_mode := "slam"
var boss_pattern_index := 0
var boss_combo_parries := 0
var boss_phase_two_summoned := false
var boss_telegraphs: Array[Node] = []
var active_attack_data: Dictionary = {}
var hit_flash_tween: Tween
var has_attack_token := false
var strafe_dir := 1.0
var visual_time := 0.0
var hurt_visual_timer := 0.0
var health_bar_visible_timer := 0.0
var model_scale := Vector2.ONE
var enemy_sprite: Sprite2D
var enemy_sprite_state := ""
var enemy_sprite_kind := ""
var character_texture_cache: Dictionary = {}
var arena_bounds_enabled := false
var arena_center := Vector2.ZERO
var arena_half_size := Vector2.ZERO

@onready var body_poly: Polygon2D = $Body
@onready var navigation_agent: NavigationAgent2D = $NavigationAgent2D
@onready var hp_label: Label = $HPLabel
@onready var health_bar: Control = $HealthBar
@onready var status_bar: HBoxContainer = $StatusBar
@onready var alert_icon: Sprite2D = $AlertIcon
@onready var alert_sfx: AudioStreamPlayer2D = $AlertSfx
@onready var animation_player: AnimationPlayer = $AnimationPlayer
@onready var status_container = $StatusContainer

func _ready() -> void:
	add_to_group("enemy")
	_setup_character_model()
	_setup_alert_sfx()
	if body_poly.material:
		body_poly.material = body_poly.material.duplicate()
	patrol_anchor = global_position
	_setup_navigation_agent()
	current_hp = max_hp
	base_move_speed = move_speed
	_apply_kind_defaults()
	_update_kind_model()
	current_hp = max_hp
	if status_container:
		status_container.status_removed.connect(_on_container_status_removed)
		status_container.status_added.connect(_on_container_status_changed)
		status_container.status_changed.connect(_on_container_status_changed)
		status_container.status_ticked.connect(_on_container_status_ticked)
	_update_label()
	emit_signal("hp_changed", current_hp, max_hp)
	emit_signal("poise_changed", poise, max_poise)

func _exit_tree() -> void:
	_return_attack_token()

func _setup_navigation_agent() -> void:
	if navigation_agent == null:
		return
	navigation_agent.path_desired_distance = 14.0
	navigation_agent.target_desired_distance = maxf(attack_range, 28.0)
	navigation_agent.avoidance_enabled = true
	navigation_agent.radius = 16.0
	navigation_agent.max_speed = move_speed

func _physics_process(delta: float) -> void:
	visual_time += delta
	hurt_visual_timer = max(hurt_visual_timer - delta, 0.0)
	health_bar_visible_timer = max(health_bar_visible_timer - delta, 0.0)
	_update_health_bar_visibility()
	_update_status_effects(delta)
	attack_timer = max(attack_timer - delta, 0.0)
	if training_idle or behavior_override == "static":
		velocity = Vector2.ZERO
		shield_guarding = false
		_hide_alert()
		if _is_control_locked():
			_update_locked_visual_state()
		else:
			_update_visual_state()
		_update_character_model(delta)
		return
	if target == null:
		target = get_tree().get_first_node_in_group("player") as Player
	if _is_control_locked():
		_return_attack_token()
		velocity = Vector2.ZERO
		shield_guarding = false
		_hide_alert()
		_update_locked_visual_state()
		_play_animation("move")
		_update_character_model(delta)
		move_and_slide()
		return
	animation_player.speed_scale = 1.0
	_run_fsm(delta)
	move_and_slide()
	_apply_arena_bounds()
	_update_visual_state()
	_update_character_model(delta)

func configure_stats(new_max_hp: int, new_contact_damage: int, new_kind: String = "melee") -> void:
	enemy_kind = new_kind
	max_hp = new_max_hp
	current_hp = max_hp
	contact_damage = new_contact_damage
	_apply_kind_defaults()
	_update_kind_model()
	current_hp = max_hp
	_update_label()
	emit_signal("hp_changed", current_hp, max_hp)

func set_arena_bounds(center: Vector2, half_size: Vector2) -> void:
	var bounds_changed := not arena_bounds_enabled or not center.is_equal_approx(arena_center) or not half_size.is_equal_approx(arena_half_size)
	arena_bounds_enabled = true
	arena_center = center
	arena_half_size = half_size
	global_position = _clamp_to_arena(global_position)
	if bounds_changed:
		patrol_anchor = global_position
	else:
		patrol_anchor = _clamp_to_arena(patrol_anchor)

func clear_arena_bounds() -> void:
	arena_bounds_enabled = false

func move_to_safe_position(target_position: Vector2) -> void:
	global_position = _clamp_to_arena(target_position)

func take_damage(amount: float, source_position: Vector2 = Vector2.INF, ignore_shield: bool = false) -> bool:
	var had_corrosive_flare := has_poison() and has_burning_weapon()
	var had_winter_plague := has_poison() and (_has_status("cold") or is_frozen())
	var final_amount := amount
	if shield_guarding and not ignore_shield and _is_source_in_front(source_position):
		final_amount *= 0.35
		stun(0.12)
	if has_vulnerable():
		final_amount *= 1.2
	current_hp = max(current_hp - max(roundi(final_amount), 1), 0)
	hurt_visual_timer = 0.16
	health_bar_visible_timer = 1.25
	_trigger_hit_flash()
	_update_label()
	emit_signal("hp_changed", current_hp, max_hp)
	if not shield_guarding:
		var flinch_offset := 1.2 if is_staggered() else 3.0
		move_to_safe_position(global_position + Vector2(randf_range(-flinch_offset, flinch_offset), randf_range(-flinch_offset, flinch_offset)))
		if source_position != Vector2.INF:
			knockback(source_position, 20.0)
	if current_hp <= 0 and immune_to_death:
		current_hp = 1
		_update_label()
		emit_signal("hp_changed", current_hp, max_hp)
		return false
	if current_hp <= 0:
		_return_attack_token()
		if had_corrosive_flare:
			_trigger_fiery_poison_death_blast()
		if had_winter_plague:
			_spawn_winter_plague_pool()
		_spawn_death_burst()
		emit_signal("enemy_died", self)
		queue_free()
		return true
	return false

func _spawn_death_burst() -> void:
	var parent := get_parent()
	if parent == null:
		return
	var particles := CPUParticles2D.new()
	particles.one_shot = true
	particles.emitting = true
	particles.amount = 30 if enemy_kind != "boss" else 70
	particles.lifetime = 0.42
	particles.explosiveness = 1.0
	particles.direction = Vector2.UP
	particles.spread = 180.0
	particles.initial_velocity_min = 90.0
	particles.initial_velocity_max = 210.0
	particles.scale_amount_min = 2.0
	particles.scale_amount_max = 5.0
	particles.color = Color(1.0, 0.22, 0.1, 0.95) if enemy_kind == "boss" else Color(0.95, 0.18, 0.14, 0.9)
	particles.global_position = global_position
	parent.add_child(particles)
	_play_death_pop(parent)
	var cleanup_timer := parent.get_tree().create_timer(0.75, false, false, true)
	cleanup_timer.timeout.connect(func():
		if is_instance_valid(particles):
			particles.queue_free()
	)

func _play_death_pop(parent: Node) -> void:
	var player_2d := AudioStreamPlayer2D.new()
	player_2d.global_position = global_position
	player_2d.volume_db = -5.5 if enemy_kind != "boss" else -3.0
	var stream := AudioStreamGenerator.new()
	stream.mix_rate = 22050.0
	stream.buffer_length = 0.22
	player_2d.stream = stream
	parent.add_child(player_2d)
	player_2d.play()
	var playback := player_2d.get_stream_playback() as AudioStreamGeneratorPlayback
	if playback:
		var mix_rate := 22050.0
		var frame_count := int(mix_rate * (0.14 if enemy_kind != "boss" else 0.2))
		var low_freq := 82.0 if enemy_kind != "boss" else 48.0
		for frame_index in frame_count:
			var time := float(frame_index) / mix_rate
			var ratio := float(frame_index) / maxf(float(frame_count), 1.0)
			var envelope := pow(1.0 - ratio, 1.85)
			var thump := sin(TAU * low_freq * time) * 0.3 * envelope
			var crack := sin(TAU * 420.0 * time) * 0.11 * envelope
			var crumble := randf_range(-1.0, 1.0) * 0.12 * envelope * clampf(1.0 - ratio * 2.4, 0.0, 1.0)
			var boss_tail := sin(TAU * 126.0 * time) * 0.12 * envelope if enemy_kind == "boss" else 0.0
			var sample := thump + crack + crumble + boss_tail
			playback.push_frame(Vector2(sample, sample))
	var cleanup_timer := parent.get_tree().create_timer(0.24, false, false, true)
	cleanup_timer.timeout.connect(func():
		if is_instance_valid(player_2d):
			player_2d.queue_free()
	)

func _trigger_hit_flash() -> void:
	var material := body_poly.material as ShaderMaterial
	if material == null:
		return
	if hit_flash_tween:
		hit_flash_tween.kill()
	material.set_shader_parameter("flash_modifier", 1.0)
	hit_flash_tween = create_tween()
	hit_flash_tween.set_ignore_time_scale(true)
	hit_flash_tween.tween_property(material, "shader_parameter/flash_modifier", 0.0, 0.1)

func stun(duration: float) -> void:
	_set_status("stun", 1, duration)

func reduce_poise(amount: float) -> void:
	if max_poise <= 0.0 or is_staggered() or current_hp <= 0:
		return
	poise = max(poise - amount, 0.0)
	emit_signal("poise_changed", poise, max_poise)
	if poise <= 0.0:
		break_stagger(2.0)

func break_stagger(duration: float = 2.0) -> void:
	if max_poise <= 0.0:
		stun(duration)
		return
	_set_status("stagger", 1, duration)
	poise = 0.0
	emit_signal("poise_changed", poise, max_poise)
	emit_signal("poise_broken")
	_return_attack_token()
	state = State.RECOVER
	state_timer = duration
	shield_guarding = false
	_hide_alert()
	_update_status_stack("stagger", "破", 1, Color(1.0, 0.72, 0.18))

func is_staggered() -> bool:
	return _has_status("stagger")

func is_boss() -> bool:
	return enemy_kind == "boss"

func get_display_name() -> String:
	return _kind_name()

func get_action_frame_debug() -> String:
	if state != State.WINDUP and state != State.ACTIVE and state != State.RECOVER:
		return "敌人：%s/%s" % [_kind_name(), _enemy_state_debug_name()]
	var attack_data := _attack_data_for_telegraph()
	var phase := _enemy_state_debug_name()
	var phase_total := _phase_duration_for_debug()
	var phase_elapsed := clampf(phase_total - state_timer, 0.0, phase_total)
	var elapsed_frame := roundi(phase_elapsed * 60.0)
	var total_frame := maxi(roundi(phase_total * 60.0), 1)
	var active_start := roundi(float(attack_data.get("windup_time", 0.0)) * 60.0)
	var active_end := roundi((float(attack_data.get("windup_time", 0.0)) + float(attack_data.get("active_time", 0.0))) * 60.0)
	var color_hint := "红" if _attack_is_unblockable() else "黄"
	return "敌人：%s/%s%s  %d/%d  判定F%d-F%d" % [
		_kind_name(),
		color_hint,
		phase,
		elapsed_frame,
		total_frame,
		active_start,
		active_end
	]

func _enemy_state_debug_name() -> String:
	match state:
		State.WINDUP:
			return "启动"
		State.ACTIVE:
			return "判定"
		State.RECOVER:
			return "收招"
		State.GUARD:
			return "举盾"
		State.STRAFE:
			return "游走"
		State.CHASE:
			return "追击"
		_:
			return "巡逻"

func _phase_duration_for_debug() -> float:
	match state:
		State.WINDUP:
			return float(_attack_data_for_telegraph().get("windup_time", 0.34))
		State.ACTIVE:
			return float(_attack_data_for_telegraph().get("active_time", 0.08))
		State.RECOVER:
			return _recover_time()
		_:
			return maxf(state_timer, 0.0)

func get_poise_ratio() -> float:
	if max_poise <= 0.0:
		return 0.0
	return clampf(poise / max_poise, 0.0, 1.0)

func get_boss_attack_tone() -> String:
	if enemy_kind != "boss" or state != State.WINDUP:
		return "neutral"
	if boss_attack_mode.begins_with("red"):
		return "red"
	if boss_attack_mode == "combo":
		return "parry"
	return "neutral"

func should_defer_parry_stagger() -> bool:
	return enemy_kind == "boss" and boss_attack_mode == "combo"

func knockback(from_position: Vector2, force: float) -> void:
	if enemy_kind == "shield" and shield_guarding:
		force *= 0.45
	var knock_dir := (global_position - from_position).normalized()
	if knock_dir == Vector2.ZERO:
		knock_dir = Vector2.RIGHT.rotated(randf() * TAU)
	var target_position := global_position + knock_dir * force
	move_to_safe_position(target_position)
	stun(0.25)

func _apply_arena_bounds() -> void:
	if not arena_bounds_enabled:
		return
	var clamped_position := _clamp_to_arena(global_position)
	if not clamped_position.is_equal_approx(global_position):
		global_position = clamped_position
		velocity = Vector2.ZERO

func _clamp_to_arena(position_value: Vector2) -> Vector2:
	if not arena_bounds_enabled:
		return position_value
	return Vector2(
		clampf(position_value.x, arena_center.x - arena_half_size.x, arena_center.x + arena_half_size.x),
		clampf(position_value.y, arena_center.y - arena_half_size.y, arena_center.y + arena_half_size.y)
	)

func apply_cold() -> void:
	var cold_stacks: int = min(get_status_stacks("cold") + 1, 3)
	_set_status("cold", cold_stacks, 6.0, 0.0, 3)
	_set_status("ice", cold_stacks, 6.0, 0.0, 3)
	move_speed = max(move_speed * 0.9, 35.0)
	_update_status_stack("cold", "冰", cold_stacks, Color(0.45, 0.78, 1.0))
	if has_poison():
		status_container.extend_status("poison", 15.0)
		_update_status_stack("winter_plague", "疫", 1, Color(0.35, 1.0, 0.62))
		_spawn_status_text("寒霜疫病！", Color(0.35, 1.0, 0.62))
	if cold_stacks >= 3:
		_remove_status("cold")
		_remove_status("ice")
		_remove_status_stack("cold")
		_set_status("frozen", 1, 1.5)
		_update_status_stack("frozen", "冻", 1, Color(0.7, 0.95, 1.0))

func apply_poison(duration: float = 4.0) -> void:
	var poison_stacks: int = min(get_status_stacks("poison") + 1, 9)
	if _has_status("cold") or is_frozen():
		duration = max(duration, 15.0)
		_update_status_stack("winter_plague", "疫", 1, Color(0.35, 1.0, 0.62))
		_spawn_status_text("寒霜疫病！", Color(0.35, 1.0, 0.62))
	_set_status("poison", poison_stacks, duration, 1.0, 9)
	_update_status_stack("poison", "毒", poison_stacks, Color(0.55, 1.0, 0.2))

func apply_bleed(duration: float = 4.0) -> void:
	_set_status("bleed", 1, duration, 0.5)
	_update_status_stack("bleed", "血", 1, Color(1.0, 0.1, 0.1))

func has_bleed() -> bool:
	return _has_status("bleed")

func has_poison() -> bool:
	return _has_status("poison")

func has_burning_weapon() -> bool:
	return _has_status("fire") or _has_status("burning_weapon")

func has_vulnerable() -> bool:
	return _has_status("vulnerable")

func has_paralysis() -> bool:
	return _has_status("lightning") or _has_status("paralysis")

func is_frozen() -> bool:
	return _has_status("frozen")

func clear_frozen() -> void:
	_remove_status("frozen")
	_remove_status_stack("frozen")
	body_poly.modulate = Color(1, 1, 1, 1)
	animation_player.speed_scale = 1.0

func halve_poise() -> void:
	if max_poise <= 0.0 or is_staggered():
		return
	poise = max(poise * 0.5, 1.0)
	emit_signal("poise_changed", poise, max_poise)

func apply_vulnerable(duration: float = 3.0) -> void:
	_set_status("vulnerable", 1, duration)
	_update_status_stack("vulnerable", "脆", 1, Color(1.0, 0.85, 0.25))

func apply_burning_weapon(duration: float = 3.0) -> void:
	_set_status("burning_weapon", 1, duration)
	_set_status("fire", 1, duration)
	_update_status_stack("burning_weapon", "燃", 1, Color(1.0, 0.35, 0.05))

func paralyze(duration: float = 0.55) -> void:
	_set_status("paralysis", 1, duration)
	_set_status("lightning", 1, duration)
	_update_status_stack("paralysis", "麻", 1, Color(0.95, 0.95, 0.25))

func _run_fsm(delta: float) -> void:
	if target == null:
		_patrol(delta)
		return
	var to_target := target.global_position - global_position
	var distance := to_target.length()
	match state:
		State.PATROL:
			if distance <= 620.0:
				_enter_state(State.CHASE)
			else:
				_patrol(delta)
		State.CHASE:
			_chase_or_prepare_attack(to_target, distance)
		State.WINDUP:
			velocity = Vector2.ZERO
			state_timer -= delta
			if state_timer <= 0.0:
				_enter_state(State.ACTIVE)
		State.ACTIVE:
			velocity = Vector2.ZERO
			state_timer -= delta
			if state_timer <= 0.0:
				_enter_state(State.RECOVER)
		State.GUARD:
			shield_guarding = true
			state_timer -= delta
			if distance <= attack_range and attack_timer <= 0.0:
				_try_enter_windup()
			elif state_timer <= 0.0:
				_enter_state(State.CHASE)
			else:
				velocity = to_target.normalized() * move_speed * 0.35
		State.STRAFE:
			_strafe_around_target(to_target, distance, delta)
		State.RECOVER:
			velocity = Vector2.ZERO
			state_timer -= delta
			if state_timer <= 0.0:
				_enter_state(State.CHASE)

func _chase_or_prepare_attack(to_target: Vector2, distance: float) -> void:
	shield_guarding = false
	match enemy_kind:
		"ranged":
			if attack_timer <= 0.0 and distance <= 300.0:
				_try_enter_windup()
			elif distance < 150.0:
				velocity = -to_target.normalized() * move_speed
			else:
				velocity = _navigation_velocity(to_target, move_speed * 0.75)
		"shield":
			if distance <= attack_range and attack_timer <= 0.0:
				_try_enter_windup()
			elif distance <= 135.0:
				_enter_state(State.GUARD)
			else:
				velocity = _navigation_velocity(to_target, move_speed)
		"dasher":
			if attack_timer <= 0.0 and distance <= 250.0 and distance > 46.0:
				dash_vector = to_target.normalized()
				_try_enter_windup()
			elif distance <= attack_range and attack_timer <= 0.0:
				_try_enter_windup()
			else:
				velocity = _navigation_velocity(to_target, move_speed)
		"boss":
			if attack_timer <= 0.0 and distance <= 270.0:
				_prepare_boss_attack(distance)
				_try_enter_windup()
			else:
				velocity = _navigation_velocity(to_target, move_speed * 0.55)
		_:
			if distance <= attack_range and attack_timer <= 0.0:
				_try_enter_windup()
			else:
				velocity = _navigation_velocity(to_target, move_speed)

func _navigation_velocity(to_target: Vector2, speed: float) -> Vector2:
	if target == null:
		return Vector2.ZERO
	if navigation_agent == null or not navigation_agent.is_inside_tree():
		return to_target.normalized() * speed
	navigation_agent.max_speed = speed
	navigation_agent.target_position = target.global_position
	var next_position := navigation_agent.get_next_path_position()
	var direction := (next_position - global_position).normalized()
	if direction == Vector2.ZERO:
		direction = to_target.normalized()
	var desired := direction * speed
	var avoidance := _local_obstacle_avoidance(speed)
	if avoidance != Vector2.ZERO:
		return (desired + avoidance).limit_length(speed)
	return desired

func _local_obstacle_avoidance(speed: float) -> Vector2:
	var force := Vector2.ZERO
	for node in get_tree().get_nodes_in_group("navigation_obstacle"):
		var obstacle := node as Node2D
		if obstacle == null:
			continue
		var radius := float(obstacle.get_meta("avoid_radius", 58.0))
		var offset := global_position - obstacle.global_position
		var distance := offset.length()
		if distance <= 0.01 or distance > radius:
			continue
		var strength := 1.0 - distance / radius
		force += offset.normalized() * speed * strength * 1.35
	return force

func _try_enter_windup() -> void:
	if _request_attack_token():
		_enter_state(State.WINDUP)
	else:
		_enter_state(State.STRAFE)

func _request_attack_token() -> bool:
	if has_attack_token:
		return true
	var director = get_node_or_null("/root/CombatDirector")
	if director == null or enemy_kind == "boss":
		has_attack_token = true
		return true
	var granted: bool = director.request_attack_token(self, _uses_melee_token())
	has_attack_token = granted
	return granted

func _return_attack_token() -> void:
	if not has_attack_token:
		return
	var director = get_node_or_null("/root/CombatDirector")
	if director:
		director.return_attack_token(self)
	has_attack_token = false

func _uses_melee_token() -> bool:
	return enemy_kind != "ranged"

func _strafe_around_target(to_target: Vector2, distance: float, delta: float) -> void:
	shield_guarding = false
	state_timer -= delta
	var target_dir := to_target.normalized()
	if target_dir == Vector2.ZERO:
		target_dir = Vector2.RIGHT
	var desired_distance := 82.0
	if enemy_kind == "ranged":
		desired_distance = 210.0
	elif enemy_kind == "dasher":
		desired_distance = 150.0
	var tangent := target_dir.orthogonal() * strafe_dir
	var radial := Vector2.ZERO
	if distance < desired_distance - 18.0:
		radial = -target_dir * 0.75
	elif distance > desired_distance + 28.0:
		radial = target_dir * 0.65
	velocity = (tangent + radial).normalized() * move_speed * 0.55
	if state_timer <= 0.0:
		if attack_timer <= 0.0 and _is_in_attack_opportunity(distance):
			_try_enter_windup()
		else:
			_enter_state(State.CHASE)

func _is_in_attack_opportunity(distance: float) -> bool:
	match enemy_kind:
		"ranged":
			return distance <= 300.0
		"dasher":
			return distance <= 250.0
		"boss":
			return distance <= 270.0
		_:
			return distance <= attack_range + 8.0

func _perform_attack() -> void:
	if target == null:
		return
	attack_timer = attack_cooldown
	if has_burning_weapon():
		take_damage(6, global_position, true)
	var attack_damage_value := _current_attack_damage(contact_damage)
	var unblockable := _attack_is_unblockable()
	match enemy_kind:
		"ranged":
			_throw_projectile(attack_damage_value, unblockable)
		"dasher":
			_dash_attack(attack_damage_value, unblockable)
		"boss":
			_perform_boss_attack()
		_:
			if global_position.distance_to(target.global_position) <= attack_range + 12.0:
				target.receive_attack(global_position, attack_damage_value, self, unblockable)

func _throw_projectile(projectile_damage: int, unblockable: bool = false) -> void:
	var projectile := Polygon2D.new()
	projectile.polygon = PackedVector2Array([Vector2(-10, -7), Vector2(12, 0), Vector2(-10, 7)])
	projectile.color = Color(0.32, 0.78, 1.0)
	get_parent().add_child(projectile)
	projectile.global_position = global_position
	_attach_auto_fade(projectile, 0.72, 0.58, 1.0)
	var target_position := target.global_position + target.velocity * 0.18
	var travel_distance := global_position.distance_to(target_position)
	var travel_time := clampf(travel_distance / 520.0, 0.28, 0.58)
	var trail := Line2D.new()
	trail.width = 3.0
	trail.default_color = Color(0.35, 0.72, 1.0, 0.38)
	trail.z_index = 80
	trail.add_point(Vector2.ZERO)
	trail.add_point(Vector2(-28, 0))
	projectile.add_child(trail)
	var tween := create_tween()
	tween.tween_property(projectile, "global_position", target_position, travel_time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await tween.finished
	if is_instance_valid(projectile):
		projectile.queue_free()
	if target and global_position.distance_to(target.global_position) <= 360.0 and target_position.distance_to(target.global_position) <= 52.0:
		target.receive_attack(global_position, projectile_damage, self, unblockable)

func _dash_attack(dash_damage: int, unblockable: bool = true) -> void:
	if dash_vector == Vector2.ZERO and target:
		dash_vector = (target.global_position - global_position).normalized()
	velocity = dash_vector * 460.0
	move_to_safe_position(global_position + dash_vector * 86.0)
	if target and global_position.distance_to(target.global_position) <= 64.0:
		target.receive_attack(global_position, dash_damage, self, unblockable)
	stun(0.18)

func _boss_slam() -> void:
	var slam_radius := 135.0
	var slam_damage := _current_attack_damage(contact_damage + 5)
	_spawn_boss_slam_warning(slam_radius)
	if target and global_position.distance_to(target.global_position) <= slam_radius:
		target.receive_attack(global_position, slam_damage, self)
	for node in get_tree().get_nodes_in_group("enemy"):
		var enemy := node as Enemy
		if enemy and enemy != self and is_instance_valid(enemy):
			enemy.stun(0.15)
	_spawn_status_text("硬直窗口！", Color(1.0, 0.78, 0.18))

func _prepare_boss_attack(distance: float) -> void:
	if current_hp <= max_hp / 2:
		boss_phase = 2
		_try_summon_phase_two_minions()
	if behavior_override == "red_only":
		boss_attack_mode = "red_sweep" if distance <= 180.0 else "red_lunge"
		boss_combo_parries = 0
		return
	if behavior_override == "combo_only":
		boss_attack_mode = "combo"
		boss_combo_parries = 0
		return
	var phase_patterns: Array[String] = []
	if boss_phase == 1:
		phase_patterns = ["slam", "red_lunge", "slam", "combo"]
	else:
		phase_patterns = ["red_sweep", "slam", "combo", "red_lunge", "slam"]
	boss_attack_mode = phase_patterns[boss_pattern_index % phase_patterns.size()]
	boss_pattern_index += 1
	if distance > 210.0 and boss_attack_mode == "slam":
		boss_attack_mode = "red_lunge"
	boss_combo_parries = 0

func _perform_boss_attack() -> void:
	match boss_attack_mode:
		"red_lunge":
			_boss_red_lunge()
		"red_sweep":
			_boss_red_sweep()
		"combo":
			_boss_parry_combo()
		_:
			_boss_slam()

func _boss_red_lunge() -> void:
	var lunge_damage := _current_attack_damage(contact_damage + 16)
	var lunge_dir := (target.global_position - global_position).normalized()
	if lunge_dir == Vector2.ZERO:
		lunge_dir = Vector2.RIGHT
	var origin := global_position
	_spawn_boss_line_warning(lunge_dir, 260.0, Color(1.0, 0.05, 0.05, 0.9))
	if target and _is_position_in_line(target.global_position, origin, lunge_dir, 260.0, 54.0):
		target.receive_attack(global_position, lunge_damage, self, true)
	move_to_safe_position(global_position + lunge_dir * 112.0)
	_spawn_status_text("闪避窗口结束", Color(1.0, 0.22, 0.12))

func _boss_red_sweep() -> void:
	var sweep_radius := 190.0
	var sweep_damage := _current_attack_damage(contact_damage + 18)
	_spawn_boss_slam_warning(sweep_radius, Color(1.0, 0.05, 0.05, 0.9))
	if target and global_position.distance_to(target.global_position) <= sweep_radius:
		target.receive_attack(global_position, sweep_damage, self, true)
	_spawn_status_text("红光不可硬吃", Color(1.0, 0.18, 0.1))

func _boss_parry_combo() -> void:
	if target == null:
		return
	var hit_offsets: Array[float] = [0.0, 0.22, 0.44]
	var combo_damage := maxi(_current_attack_damage(contact_damage) - 5, 1)
	for hit_index in hit_offsets.size():
		var delay := hit_offsets[hit_index]
		if delay > 0.0:
			await get_tree().create_timer(delay).timeout
		if not is_instance_valid(self) or target == null:
			return
		_spawn_combo_slash(hit_index)
		if global_position.distance_to(target.global_position) <= 154.0:
			var result := target.receive_attack(global_position, combo_damage, self, false)
			if result == "parried":
				boss_combo_parries += 1
	if boss_combo_parries >= 3:
		reduce_poise(max_poise * 0.5)
	_spawn_status_text("三连结束：输出！", Color(1.0, 0.86, 0.18))

func _try_summon_phase_two_minions() -> void:
	if boss_phase_two_summoned:
		return
	boss_phase_two_summoned = true
	_spawn_status_text("二阶段：狱卒召唤！", Color(1.0, 0.35, 0.15))
	var parent := get_parent()
	if parent == null:
		return
	var enemy_scene := load("res://Scenes/Enemy.tscn") as PackedScene
	if enemy_scene == null:
		return
	var offsets: Array[Vector2] = [Vector2(-120, 72), Vector2(120, 72)]
	for offset in offsets:
		var minion := enemy_scene.instantiate() as Enemy
		parent.add_child(minion)
		minion.global_position = global_position + offset
		minion.target = target
		minion.show_attack_hitbox_debug = show_attack_hitbox_debug
		minion.configure_stats(32, 8, "melee")
		if arena_bounds_enabled:
			minion.set_arena_bounds(arena_center, arena_half_size)

func _is_target_in_line(direction: Vector2, length: float, width: float) -> bool:
	if target == null:
		return false
	return _is_position_in_line(target.global_position, global_position, direction, length, width)

func _is_position_in_line(test_position: Vector2, origin: Vector2, direction: Vector2, length: float, width: float) -> bool:
	var to_target := test_position - origin
	return to_target.dot(direction) >= -24.0 and to_target.dot(direction) <= length and abs(to_target.cross(direction)) <= width

func _spawn_boss_line_warning(direction: Vector2, length: float, color: Color) -> void:
	var line := Line2D.new()
	line.width = 18.0
	line.default_color = color
	line.z_index = 145
	line.add_point(Vector2.ZERO)
	line.add_point(direction.normalized() * length)
	get_parent().add_child(line)
	line.global_position = global_position
	_attach_auto_fade(line, 0.3, 0.02, 1.0)
	var tween := create_tween()
	tween.tween_property(line, "modulate:a", 0.0, 0.28)
	tween.finished.connect(func():
		if is_instance_valid(line):
			line.queue_free()
	)

func _spawn_combo_slash(hit_index: int) -> void:
	var arc := Line2D.new()
	arc.width = 5.0
	arc.default_color = Color(1.0, 0.82, 0.28, 0.95)
	arc.z_index = 145
	for index in range(12):
		var angle := -0.9 + float(index) / 11.0 * 1.8 + float(hit_index) * 0.4
		arc.add_point(Vector2(cos(angle), sin(angle)) * 86.0)
	get_parent().add_child(arc)
	arc.global_position = global_position
	_attach_auto_fade(arc, 0.22, 0.02, 1.0)
	var tween := create_tween()
	tween.tween_property(arc, "modulate:a", 0.0, 0.2)
	tween.finished.connect(func():
		if is_instance_valid(arc):
			arc.queue_free()
	)

func _spawn_boss_slam_warning(radius: float, color: Color = Color(1.0, 0.28, 0.18, 0.85)) -> void:
	var ring := Line2D.new()
	ring.width = 5.0
	ring.default_color = color
	ring.closed = true
	ring.z_index = 145
	for index in range(40):
		var angle := TAU * float(index) / 40.0
		ring.add_point(Vector2(cos(angle), sin(angle)) * radius)
	get_parent().add_child(ring)
	ring.global_position = global_position
	_attach_auto_fade(ring, 0.38, 0.02, 1.0)
	var tween := create_tween()
	tween.tween_property(ring, "modulate:a", 0.0, 0.35)
	tween.finished.connect(func():
		if is_instance_valid(ring):
			ring.queue_free()
	)

func _show_boss_windup_telegraph() -> void:
	if enemy_kind != "boss":
		return
	_clear_boss_telegraphs()
	match boss_attack_mode:
		"red_lunge":
			var direction := (target.global_position - global_position).normalized() if target else Vector2.RIGHT
			if direction == Vector2.ZERO:
				direction = Vector2.RIGHT
			_add_boss_line_telegraph(direction, 280.0, Color(1.0, 0.02, 0.02, 0.42), "红光：闪避！")
		"red_sweep":
			_add_boss_ring_telegraph(198.0, Color(1.0, 0.02, 0.02, 0.38), "红光：闪避！")
		"combo":
			_add_boss_combo_telegraph("黄光：三连后输出")
		_:
			_add_boss_ring_telegraph(142.0, Color(1.0, 0.76, 0.16, 0.34), "黄光：砸地后输出")

func _show_common_windup_telegraph() -> void:
	if enemy_kind == "boss":
		return
	var parent := get_parent()
	if parent == null:
		return
	var attack_data := _attack_data_for_telegraph()
	var telegraph_color := _telegraph_color_for_attack_data(attack_data)
	match enemy_kind:
		"ranged":
			var direction := (target.global_position - global_position).normalized() if target else Vector2.RIGHT
			if direction == Vector2.ZERO:
				direction = Vector2.RIGHT
			var line := Line2D.new()
			line.width = 8.0
			line.default_color = Color(telegraph_color.r, telegraph_color.g, telegraph_color.b, 0.58)
			line.z_index = 90
			line.add_point(Vector2.ZERO)
			line.add_point(direction * 310.0)
			parent.add_child(line)
			line.global_position = global_position
			_attach_auto_fade(line, _windup_time() + 0.1, _windup_time(), 1.0)
			_pulse_telegraph(line, _windup_time())
			_queue_canvas_after(line, _windup_time() + 0.18)
			if bool(attack_data.get("dodge_required", false)):
				_add_warning_cone_sprite(parent, direction, float(attack_data.get("range", 150.0)), _windup_time() + 0.18)
		"dasher":
			var direction := dash_vector
			if direction == Vector2.ZERO and target:
				direction = (target.global_position - global_position).normalized()
			if direction == Vector2.ZERO:
				direction = Vector2.RIGHT
			var line := Line2D.new()
			line.width = 18.0
			line.default_color = Color(telegraph_color.r, telegraph_color.g, telegraph_color.b, 0.56)
			line.z_index = 92
			line.add_point(Vector2.ZERO)
			line.add_point(direction * float(attack_data.get("range", 150.0)))
			parent.add_child(line)
			line.global_position = global_position
			_attach_auto_fade(line, _windup_time() + 0.1, _windup_time(), 1.0)
			_pulse_telegraph(line, _windup_time())
			_queue_canvas_after(line, _windup_time() + 0.18)
		"shield":
			var ring := Line2D.new()
			ring.width = 7.0
			ring.default_color = Color(telegraph_color.r, telegraph_color.g, telegraph_color.b, 0.74)
			ring.closed = true
			ring.z_index = 91
			for index in range(36):
				var angle := TAU * float(index) / 36.0
				ring.add_point(Vector2(cos(angle), sin(angle)) * 62.0)
			parent.add_child(ring)
			ring.global_position = global_position
			_attach_auto_fade(ring, _windup_time() + 0.12, _windup_time(), 1.0)
			_pulse_telegraph(ring, _windup_time())
			_queue_canvas_after(ring, _windup_time() + 0.2)
		_:
			var slash := Line2D.new()
			slash.width = 6.0
			slash.default_color = Color(telegraph_color.r, telegraph_color.g, telegraph_color.b, 0.64)
			slash.z_index = 90
			for index in range(18):
				var angle := lerpf(-0.75, 0.75, float(index) / 17.0)
				slash.add_point(Vector2(cos(angle), sin(angle)) * 44.0)
			parent.add_child(slash)
			slash.global_position = global_position
			_attach_auto_fade(slash, _windup_time() + 0.08, _windup_time(), 1.0)
			_pulse_telegraph(slash, _windup_time())
			_queue_canvas_after(slash, _windup_time() + 0.16)

func _spawn_active_hitbox_debug() -> void:
	if not show_attack_hitbox_debug:
		return
	var parent := get_parent()
	if parent == null:
		return
	var attack_data := _attack_data_for_telegraph()
	var color := _telegraph_color_for_attack_data(attack_data)
	color.a = 0.82
	var duration := maxf(float(attack_data.get("active_time", 0.08)), 0.045)
	var shape := String(attack_data.get("range_shape", "arc"))
	match shape:
		"line":
			var line := _make_debug_hitbox_line(color)
			line.width = _debug_line_width(attack_data)
			line.add_point(Vector2.ZERO)
			line.add_point(_attack_forward_dir() * float(attack_data.get("range", 140.0)))
			parent.add_child(line)
			line.global_position = global_position
			_fade_debug_hitbox(line, duration, Vector2(1.02, 1.02))
		"circle":
			var ring := _make_debug_hitbox_line(color)
			ring.width = 5.0 if not _attack_is_unblockable() else 7.0
			ring.closed = true
			var radius := float(attack_data.get("range", attack_range + 12.0))
			for index in range(48):
				var angle := TAU * float(index) / 48.0
				ring.add_point(Vector2(cos(angle), sin(angle)) * radius)
			parent.add_child(ring)
			ring.global_position = global_position
			_fade_debug_hitbox(ring, duration, Vector2(1.04, 1.04))
		"triple_arc":
			for arc_index in range(3):
				var arc := _make_debug_hitbox_line(color)
				arc.width = 6.0
				var radius := 94.0 + float(arc_index) * 28.0
				for index in range(26):
					var angle := -1.2 + float(index) / 25.0 * 2.4 + float(arc_index) * 0.18
					arc.add_point(Vector2(cos(angle), sin(angle)) * radius)
				parent.add_child(arc)
				arc.global_position = global_position
				_fade_debug_hitbox(arc, duration + float(arc_index) * 0.04, Vector2(1.04, 1.04))
		_:
			var arc := _make_debug_hitbox_line(color)
			arc.width = 5.0
			arc.closed = true
			arc.add_point(Vector2.ZERO)
			var direction := _attack_forward_dir()
			var radius := float(attack_data.get("range", attack_range + 12.0))
			for index in range(24):
				var angle := lerpf(-0.82, 0.82, float(index) / 23.0)
				arc.add_point(direction.rotated(angle) * radius)
			parent.add_child(arc)
			arc.global_position = global_position
			_fade_debug_hitbox(arc, duration, Vector2(1.04, 1.04))

func _attack_forward_dir() -> Vector2:
	var direction := dash_vector.normalized() if enemy_kind == "dasher" and dash_vector != Vector2.ZERO else Vector2.ZERO
	if direction == Vector2.ZERO and target and is_instance_valid(target):
		direction = (target.global_position - global_position).normalized()
	if direction == Vector2.ZERO:
		direction = Vector2.RIGHT
	return direction

func _debug_line_width(attack_data: Dictionary) -> float:
	match String(attack_data.get("kind", "")):
		"projectile":
			return 14.0
		"dash":
			return 30.0
		"line":
			return 54.0
		_:
			return 24.0

func _make_debug_hitbox_line(color: Color) -> Line2D:
	var line := Line2D.new()
	line.default_color = color
	line.z_index = 178
	line.antialiased = true
	return line

func _fade_debug_hitbox(node: CanvasItem, duration: float, target_scale: Vector2) -> void:
	var tween := create_tween()
	tween.set_ignore_time_scale(true)
	tween.set_parallel(true)
	tween.tween_property(node, "modulate:a", 0.0, duration)
	tween.tween_property(node, "scale", target_scale, duration)
	tween.finished.connect(func():
		if is_instance_valid(node):
			node.queue_free()
	)

func _telegraph_color_for_attack_data(attack_data: Dictionary) -> Color:
	if bool(attack_data.get("dodge_required", false)) or not bool(attack_data.get("parryable", true)):
		return Color(1.0, 0.06, 0.04, 1.0)
	return Color(1.0, 0.82, 0.18, 1.0)

func _queue_canvas_after(node: CanvasItem, lifetime: float) -> void:
	var timer := get_tree().create_timer(lifetime, false, false, true)
	timer.timeout.connect(func():
		if is_instance_valid(node):
			node.queue_free()
	)

func _add_boss_line_telegraph(direction: Vector2, length: float, color: Color, text: String) -> void:
	var parent := get_parent()
	if parent == null:
		return
	var line := Line2D.new()
	line.width = 34.0
	line.default_color = color
	line.z_index = 120
	line.add_point(Vector2.ZERO)
	line.add_point(direction.normalized() * length)
	parent.add_child(line)
	line.global_position = global_position
	boss_telegraphs.append(line)
	_attach_auto_fade(line, _windup_time() + 0.18, _windup_time() + 0.02, 1.0)
	_pulse_telegraph(line, _windup_time())
	_add_warning_cone_sprite(parent, direction.normalized(), length, _windup_time() + 0.22)
	_add_boss_warning_label(text, color.lightened(0.25))

func _add_boss_ring_telegraph(radius: float, color: Color, text: String) -> void:
	var parent := get_parent()
	if parent == null:
		return
	var ring := Line2D.new()
	ring.width = 8.0
	ring.default_color = color
	ring.closed = true
	ring.z_index = 120
	for index in range(64):
		var angle := TAU * float(index) / 64.0
		ring.add_point(Vector2(cos(angle), sin(angle)) * radius)
	parent.add_child(ring)
	ring.global_position = global_position
	boss_telegraphs.append(ring)
	_attach_auto_fade(ring, _windup_time() + 0.18, _windup_time() + 0.02, 1.0)
	_pulse_telegraph(ring, _windup_time())
	if color.r > 0.9 and color.g < 0.2:
		_add_warning_center_sprite(parent, _windup_time() + 0.2)
	_add_boss_warning_label(text, color.lightened(0.25))

func _add_warning_cone_sprite(parent: Node, direction: Vector2, length: float, lifetime: float) -> void:
	var texture := _load_combat_texture("fx_red_warning_cone")
	if texture == null:
		return
	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.centered = true
	sprite.z_index = 126
	sprite.global_position = global_position + direction.normalized() * (length * 0.45)
	sprite.rotation = direction.angle()
	sprite.scale = Vector2(1.15, 0.72)
	sprite.modulate = Color(1.0, 1.0, 1.0, 0.82)
	parent.add_child(sprite)
	boss_telegraphs.append(sprite)
	_attach_auto_fade(sprite, lifetime, _windup_time(), 1.0)
	_pulse_telegraph(sprite, _windup_time())

func _add_warning_center_sprite(parent: Node, lifetime: float) -> void:
	var texture := _load_combat_texture("fx_red_warning_cone")
	if texture == null:
		return
	for angle_index in range(4):
		var sprite := Sprite2D.new()
		sprite.texture = texture
		sprite.centered = true
		sprite.z_index = 126
		sprite.global_position = global_position
		sprite.rotation = TAU * float(angle_index) / 4.0
		sprite.scale = Vector2(0.72, 0.48)
		sprite.modulate = Color(1.0, 1.0, 1.0, 0.72)
		parent.add_child(sprite)
		boss_telegraphs.append(sprite)
		_attach_auto_fade(sprite, lifetime, _windup_time(), 1.0)
		_pulse_telegraph(sprite, _windup_time())

func _load_combat_texture(texture_id: String) -> Texture2D:
	var path := "%s/%s.png" % [COMBAT_UI_DIR, texture_id]
	if combat_texture_cache.has(path):
		return combat_texture_cache[path]
	if ResourceLoader.exists(path):
		var texture := load(path) as Texture2D
		if texture:
			combat_texture_cache[path] = texture
			return texture
	var image := Image.new()
	if image.load(ProjectSettings.globalize_path(path)) != OK:
		return null
	var image_texture := ImageTexture.create_from_image(image)
	combat_texture_cache[path] = image_texture
	return image_texture

func _add_boss_combo_telegraph(text: String) -> void:
	var parent := get_parent()
	if parent == null:
		return
	var color := Color(1.0, 0.82, 0.18, 0.48)
	for arc_index in range(3):
		var arc := Line2D.new()
		arc.width = 6.0
		arc.default_color = color
		arc.z_index = 121
		for index in range(22):
			var base_angle := -1.15 + float(index) / 21.0 * 2.3 + float(arc_index) * 0.24
			arc.add_point(Vector2(cos(base_angle), sin(base_angle)) * (88.0 + float(arc_index) * 22.0))
		parent.add_child(arc)
		arc.global_position = global_position
		boss_telegraphs.append(arc)
		_attach_auto_fade(arc, _windup_time() + 0.22 + float(arc_index) * 0.08, _windup_time() + 0.02, 1.0)
		_pulse_telegraph(arc, _windup_time() + float(arc_index) * 0.08)
	_add_boss_warning_label(text, Color(1.0, 0.86, 0.2, 1.0))

func _add_boss_warning_label(text: String, color: Color) -> void:
	var parent := get_parent()
	if parent == null:
		return
	var label := Label.new()
	label.text = text
	label.z_index = 220
	label.add_theme_font_size_override("font_size", 30)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.95))
	label.add_theme_constant_override("shadow_offset_x", 3)
	label.add_theme_constant_override("shadow_offset_y", 3)
	parent.add_child(label)
	label.global_position = global_position + Vector2(-90, -112)
	boss_telegraphs.append(label)
	_attach_auto_fade(label, _windup_time() + 0.18, _windup_time() + 0.02, 1.0)
	_pulse_telegraph(label, _windup_time())

func _pulse_telegraph(node: CanvasItem, duration: float) -> void:
	node.modulate.a = 0.25
	var tween := create_tween()
	tween.set_loops(maxi(int(duration / 0.12), 1))
	tween.tween_property(node, "modulate:a", 1.0, 0.06)
	tween.tween_property(node, "modulate:a", 0.35, 0.06)

func _clear_boss_telegraphs() -> void:
	for node in boss_telegraphs:
		if is_instance_valid(node):
			node.queue_free()
	boss_telegraphs.clear()

func _attach_auto_fade(node: CanvasItem, lifetime: float, fade_delay: float = 0.0, start_alpha: float = 1.0) -> void:
	if node == null:
		return
	var fade = VFX_AUTO_FADE.new()
	fade.lifetime = lifetime
	fade.fade_delay = fade_delay
	fade.start_alpha = start_alpha
	node.add_child(fade)

func _enter_state(new_state: State) -> void:
	if state == State.WINDUP and new_state != State.ACTIVE and new_state != State.RECOVER and new_state != State.WINDUP:
		_return_attack_token()
	if state == State.RECOVER and new_state != State.RECOVER:
		_return_attack_token()
	state = new_state
	shield_guarding = false
	match state:
		State.WINDUP:
			active_attack_data = get_attack_data()
			state_timer = float(active_attack_data.get("windup_time", 0.34))
			_show_alert()
			_show_boss_windup_telegraph()
			_show_common_windup_telegraph()
		State.ACTIVE:
			if active_attack_data.is_empty():
				active_attack_data = get_attack_data()
			state_timer = float(active_attack_data.get("active_time", 0.08))
			_hide_alert()
			_clear_boss_telegraphs()
			_perform_attack()
			_spawn_active_hitbox_debug()
		State.GUARD:
			active_attack_data.clear()
			state_timer = 0.9
			_hide_alert()
			_clear_boss_telegraphs()
		State.RECOVER:
			state_timer = _recover_time()
			_hide_alert()
			_clear_boss_telegraphs()
		State.STRAFE:
			active_attack_data.clear()
			state_timer = randf_range(0.35, 0.7)
			strafe_dir = -strafe_dir if randf() < 0.45 else strafe_dir
			_hide_alert()
			_clear_boss_telegraphs()
			_play_feint()
		_:
			active_attack_data.clear()
			state_timer = 0.0
			_hide_alert()
			_clear_boss_telegraphs()

func _play_feint() -> void:
	if alert_tween:
		alert_tween.kill()
	body_poly.scale = Vector2.ONE
	alert_tween = create_tween()
	alert_tween.tween_property(body_poly, "scale", Vector2(1.08, 0.94), 0.08)
	alert_tween.tween_property(body_poly, "scale", Vector2.ONE, 0.14)

func _windup_time() -> float:
	return float(_attack_data_for_telegraph().get("windup_time", 0.34))

func _recover_time() -> float:
	return float(_attack_data_for_telegraph().get("recover_time", 0.22))

func get_attack_data() -> Dictionary:
	if enemy_kind == "boss":
		match boss_attack_mode:
			"red_lunge":
				return _make_attack_data("boss_red_lunge", "line", 1.1, 0.12, 0.82, contact_damage + 16, "line", 280.0, false, true)
			"red_sweep":
				return _make_attack_data("boss_red_sweep", "ring", 1.18, 0.16, 0.86, contact_damage + 18, "circle", 198.0, false, true)
			"combo":
				return _make_attack_data("boss_parry_combo", "combo", 0.9, 0.52, 1.65, contact_damage, "triple_arc", 154.0, true, false)
			_:
				return _make_attack_data("boss_slam", "slam", 0.95, 0.18, 1.55, contact_damage + 5, "circle", 142.0, true, false)
	match enemy_kind:
		"ranged":
			return _make_attack_data("ranged_shot", "projectile", 0.78, 0.28, 0.5, contact_damage, "line", 310.0, true, false)
		"shield":
			return _make_attack_data("shield_bash", "guard_bash", 0.82, 0.12, 0.52, contact_damage, "circle", 64.0, true, false)
		"dasher":
			return _make_attack_data("dash_lunge", "dash", 0.5, 0.12, 0.5, contact_damage, "line", 150.0, false, true)
		_:
			return _make_attack_data("melee_slash", "melee", 0.34, 0.08, 0.22, contact_damage, "arc", attack_range + 12.0, true, false)

func _make_attack_data(attack_id: String, kind: String, windup_time: float, active_time: float, recover_time: float, damage: int, range_shape: String, attack_range_value: float, parryable: bool, dodge_required: bool) -> Dictionary:
	return {
		"id": attack_id,
		"kind": kind,
		"windup_time": windup_time,
		"active_time": active_time,
		"recover_time": recover_time,
		"damage": damage,
		"range_shape": range_shape,
		"range": attack_range_value,
		"parryable": parryable,
		"dodge_required": dodge_required
	}

func _attack_data_for_telegraph() -> Dictionary:
	if active_attack_data.is_empty():
		return get_attack_data()
	return active_attack_data

func _current_attack_damage(default_damage: int) -> int:
	return int(_attack_data_for_telegraph().get("damage", default_damage))

func _attack_is_unblockable() -> bool:
	var attack_data := _attack_data_for_telegraph()
	return bool(attack_data.get("dodge_required", false)) or not bool(attack_data.get("parryable", true))

func _patrol(delta: float) -> void:
	state_timer -= delta
	if state_timer <= 0.0:
		state_timer = randf_range(0.8, 1.6)
		patrol_dir = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)).normalized()
	if global_position.distance_to(patrol_anchor) > 80.0:
		patrol_dir = (patrol_anchor - global_position).normalized()
	velocity = patrol_dir * move_speed * 0.35

func _apply_kind_defaults() -> void:
	base_move_speed = move_speed
	match enemy_kind:
		"ranged":
			move_speed = 88.0
			attack_range = 280.0
			attack_cooldown = 1.32
			max_hp = max(roundi(float(max_hp) * 0.75), 20)
			max_poise = 0.0
		"shield":
			move_speed = 78.0
			attack_range = 42.0
			attack_cooldown = 1.55
			max_hp = roundi(float(max_hp) * 1.35)
			max_poise = 45.0
		"dasher":
			move_speed = 155.0
			attack_range = 38.0
			attack_cooldown = 1.25
			max_hp = max(roundi(float(max_hp) * 0.85), 24)
			max_poise = 26.0
		"boss":
			move_speed = 70.0
			attack_range = 120.0
			attack_cooldown = 1.9
			max_hp = max(roundi(float(max_hp) * 2.45), 320)
			max_poise = 110.0
		_:
			move_speed = 108.0
			attack_range = 40.0
			attack_cooldown = 1.18
			max_poise = 0.0
	poise = max_poise
	emit_signal("poise_changed", poise, max_poise)

func _is_control_locked() -> bool:
	return _has_status("stun") or is_frozen() or has_paralysis() or is_staggered()

func _is_source_in_front(source_position: Vector2) -> bool:
	if source_position == Vector2.INF or target == null:
		return true
	var front_dir := (target.global_position - global_position).normalized()
	var source_dir := (source_position - global_position).normalized()
	return front_dir.dot(source_dir) > 0.25

func _update_label() -> void:
	hp_label.text = "%s HP: %d" % [_kind_name(), current_hp]
	if health_bar and health_bar.has_method("set_values"):
		health_bar.call("set_values", float(current_hp), float(max_hp))
	_update_health_bar_visibility()

func _update_health_bar_visibility() -> void:
	if hp_label:
		hp_label.visible = false
	if health_bar:
		health_bar.visible = health_bar_visible_timer > 0.0 and current_hp > 0

func _kind_name() -> String:
	match enemy_kind:
		"ranged":
			return "远程"
		"shield":
			return "盾兵"
		"dasher":
			return "冲刺"
		"boss":
			return "地牢看守者"
		_:
			return "近战"

func _add_status(status_id: String, stacks: int, duration: float, tick_interval: float = 0.0) -> void:
	if status_container:
		status_container.add_status(status_id, stacks, duration, tick_interval)

func _set_status(status_id: String, stacks: int, duration: float, tick_interval: float = 0.0, max_stacks: int = 99) -> void:
	if status_container:
		status_container.set_status(status_id, stacks, duration, tick_interval, {}, max_stacks)

func _remove_status(status_id: String) -> void:
	if status_container:
		status_container.remove_status(status_id)

func _has_status(status_id: String) -> bool:
	return status_container != null and status_container.has_status(status_id)

func get_status_stacks(status_id: String) -> int:
	if status_container:
		return status_container.get_stacks(status_id)
	return 0

func _on_container_status_removed(status_id: String) -> void:
	match status_id:
		"poison":
			_remove_status_stack("poison")
			_remove_status_stack("corrosive_flare")
			_remove_status_stack("winter_plague")
		"cold":
			_remove_status("ice")
			_remove_status_stack("cold")
		"frozen":
			_remove_status_stack("frozen")
			if not alert_icon.visible:
				body_poly.modulate = Color(1, 1, 1, 1)
			animation_player.speed_scale = 1.0
		"bleed":
			_remove_status_stack("bleed")
		"vulnerable":
			_remove_status_stack("vulnerable")
		"burning_weapon":
			_remove_status("fire")
			_remove_status_stack("burning_weapon")
		"fire":
			_remove_status("burning_weapon")
			_remove_status_stack("burning_weapon")
		"paralysis":
			_remove_status("lightning")
			_remove_status_stack("paralysis")
			_remove_status_stack("plasma_scorch")
			_remove_status_stack("magnetic_collapse")
		"lightning":
			_remove_status("paralysis")
			_remove_status_stack("paralysis")
			_remove_status_stack("plasma_scorch")
			_remove_status_stack("magnetic_collapse")
		"stagger":
			if max_poise > 0.0:
				poise = max_poise
				emit_signal("poise_changed", poise, max_poise)
			_remove_status_stack("stagger")
		"corrosive_flare":
			_remove_status_stack("corrosive_flare")
		"winter_plague":
			_remove_status_stack("winter_plague")
		"plasma_scorch":
			_remove_status_stack("plasma_scorch")
			if not is_frozen() and not is_staggered() and not alert_icon.visible:
				body_poly.modulate = Color(1, 1, 1, 1)
		"magnetic_collapse":
			_remove_status_stack("magnetic_collapse")
		"bone_rend":
			_remove_status_stack("bone_rend")
		"boiling_blood":
			_remove_status_stack("boiling_blood")

func _on_container_status_changed(status_id: String, data: Dictionary) -> void:
	var stacks := int(data.get("stacks", 1))
	match status_id:
		"poison":
			_update_status_stack("poison", "毒", stacks, Color(0.55, 1.0, 0.2))
		"cold":
			_update_status_stack("cold", "冰", stacks, Color(0.45, 0.78, 1.0))
		"frozen":
			_update_status_stack("frozen", "冻", 1, Color(0.7, 0.95, 1.0))
		"bleed":
			_update_status_stack("bleed", "血", stacks, Color(1.0, 0.1, 0.1))
		"vulnerable":
			_update_status_stack("vulnerable", "脆", stacks, Color(1.0, 0.85, 0.25))
		"fire", "burning_weapon":
			_update_status_stack("burning_weapon", "燃", 1, Color(1.0, 0.35, 0.05))
		"lightning", "paralysis":
			_update_status_stack("paralysis", "麻", 1, Color(0.95, 0.95, 0.25))
		"stagger":
			_update_status_stack("stagger", "破", 1, Color(1.0, 0.72, 0.18))
		"corrosive_flare":
			_update_status_stack("corrosive_flare", "厄", 1, Color(1.0, 0.36, 0.06))
		"winter_plague":
			_update_status_stack("winter_plague", "疫", 1, Color(0.35, 1.0, 0.62))
		"plasma_scorch":
			_update_status_stack("plasma_scorch", "电", 1, Color(0.45, 0.75, 1.0))
		"magnetic_collapse":
			_update_status_stack("magnetic_collapse", "磁", 1, Color(0.72, 0.35, 1.0))
		"bone_rend":
			_update_status_stack("bone_rend", "剔", 1, Color(1.0, 0.05, 0.05))
		"boiling_blood":
			_update_status_stack("boiling_blood", "沸", 1, Color(1.0, 0.18, 0.08))

func _on_container_status_ticked(status_id: String, data: Dictionary) -> void:
	match status_id:
		"poison":
			var poison_damage := 1 + int(data.get("stacks", 1))
			take_damage(poison_damage, global_position, true)
			if has_burning_weapon():
				_trigger_corrosive_flare()
		"plasma_scorch":
			_update_plasma_scorch_tick()
		"magnetic_collapse":
			_update_magnetic_collapse_tick()
		"bone_rend":
			_update_bone_rend_tick()
		"boiling_blood":
			_update_boiling_blood_tick()

func _update_status_effects(_delta: float) -> void:
	pass

func _update_visual_state() -> void:
	if state == State.ACTIVE:
		body_poly.color = Color(1.0, 0.36, 0.22) if _attack_is_unblockable() else Color(1.0, 0.68, 0.18)
		_set_enemy_sprite_state("windup")
		_play_animation("attack")
		return
	if state == State.WINDUP:
		if enemy_kind == "boss" and boss_attack_mode.begins_with("red"):
			body_poly.color = Color(1.0, 0.05, 0.05)
		elif enemy_kind == "boss" and boss_attack_mode == "combo":
			body_poly.color = Color(1.0, 0.62, 0.12)
		else:
			body_poly.color = Color(1.0, 0.85, 0.25)
		_set_enemy_sprite_state("windup")
		_play_animation("attack")
		return
	if shield_guarding:
		body_poly.color = Color(0.55, 0.7, 1.0)
		_set_enemy_sprite_state("guard")
		_play_animation("move")
		return
	body_poly.color = _base_color_for_kind()
	if velocity.length() > 2.0:
		_set_enemy_sprite_state("move")
		_play_animation("move")
	else:
		_set_enemy_sprite_state("idle")
		_play_animation("attack")

func _update_character_model(_delta: float) -> void:
	if enemy_sprite:
		_update_sprite_character_model()
		return
	var details := body_poly.get_node_or_null("ModelDetails") as Node2D
	if details == null:
		return
	var face_sign := 1.0
	if target and is_instance_valid(target) and abs(target.global_position.x - global_position.x) > 4.0:
		face_sign = signf(target.global_position.x - global_position.x)
	elif abs(velocity.x) > 4.0:
		face_sign = signf(velocity.x)
	var speed_ratio := clampf(velocity.length() / maxf(move_speed, 1.0), 0.0, 1.5)
	var bob := sin(visual_time * 10.0) * 1.2 * speed_ratio
	var windup_ratio := clampf(state_timer / maxf(_windup_time(), 0.01), 0.0, 1.0) if state == State.WINDUP else 0.0
	var hurt_ratio := hurt_visual_timer / 0.16
	var stagger_drop := 5.0 if is_staggered() else 0.0
	details.scale = Vector2(model_scale.x * face_sign, model_scale.y)
	details.position = Vector2(-hurt_ratio * 4.0 * face_sign, bob + stagger_drop)
	var lean := -0.08 * face_sign * speed_ratio
	if state == State.WINDUP:
		lean += -0.18 * face_sign
	elif state == State.ACTIVE:
		lean += 0.22 * face_sign
	elif state == State.RECOVER:
		lean += 0.14 * face_sign
	elif is_staggered():
		lean = 0.26 * face_sign
	details.rotation = lerpf(details.rotation, lean, 0.32)

	var head := details.get_node_or_null("Head") as Node2D
	if head:
		head.rotation = lerpf(head.rotation, 0.06 * sin(visual_time * 5.0) + hurt_ratio * 0.22 * face_sign, 0.25)
		head.position = Vector2(0, -abs(bob) * 0.3)
	var mask := details.get_node_or_null("Mask") as Node2D
	if mask and head:
		mask.rotation = head.rotation
		mask.position = head.position
	var eye_l := details.get_node_or_null("EyeL") as CanvasItem
	var eye_r := details.get_node_or_null("EyeR") as CanvasItem
	var eye_color := Color(1.0, 0.85, 0.25, 1.0)
	if (state == State.WINDUP or state == State.ACTIVE) and enemy_kind == "boss" and boss_attack_mode.begins_with("red"):
		eye_color = Color(1.0, 0.05, 0.05, 1.0)
	elif state == State.WINDUP or state == State.ACTIVE:
		eye_color = Color(1.0, 0.9, 0.25, 1.0)
	if eye_l:
		eye_l.modulate = eye_color
	if eye_r:
		eye_r.modulate = eye_color
	_update_weapon_model(details, face_sign, windup_ratio, speed_ratio)

func _update_weapon_model(details: Node2D, face_sign: float, windup_ratio: float, speed_ratio: float) -> void:
	var claw := details.get_node_or_null("Claw") as Node2D
	if claw:
		var claw_angle := -0.15 + sin(visual_time * 9.0) * 0.04
		if state == State.WINDUP:
			claw_angle = -0.9 + windup_ratio * 0.45
		elif state == State.ACTIVE:
			claw_angle = 0.82
		elif state == State.RECOVER:
			claw_angle = 0.65
		claw.rotation = lerpf(claw.rotation, claw_angle, 0.4)
		claw.position = claw.position.lerp(Vector2(2 + speed_ratio * 2.0, -1), 0.28)
	var shield := details.get_node_or_null("Shield") as Node2D
	var shield_rim := details.get_node_or_null("ShieldRim") as Node2D
	var shield_mark := details.get_node_or_null("ShieldMark") as Node2D
	if shield:
		var shield_angle := -0.08
		var shield_offset := Vector2.ZERO
		if shield_guarding:
			shield_angle = 0.14
			shield_offset = Vector2(5, -1)
		elif state == State.WINDUP:
			shield_angle = -0.35
			shield_offset = Vector2(-1, -2)
		elif state == State.ACTIVE:
			shield_angle = 0.38
			shield_offset = Vector2(7, -1)
		shield.rotation = lerpf(shield.rotation, shield_angle, 0.35)
		shield.position = shield.position.lerp(shield_offset, 0.35)
	if shield_rim:
		shield_rim.rotation = shield.rotation if shield else 0.0
		shield_rim.position = shield.position if shield else Vector2.ZERO
	if shield_mark:
		shield_mark.rotation = shield.rotation if shield else 0.0
		shield_mark.position = shield.position if shield else Vector2.ZERO
	var bow := details.get_node_or_null("Bow") as Node2D
	var bow_string := details.get_node_or_null("BowString") as Node2D
	if bow:
		var bow_angle := -0.18
		var bow_offset := Vector2.ZERO
		if state == State.WINDUP:
			bow_angle = -0.48
			bow_offset = Vector2(-4.0 * windup_ratio, -1)
		elif state == State.ACTIVE:
			bow_angle = 0.24
			bow_offset = Vector2(4, 0)
		elif state == State.RECOVER:
			bow_angle = 0.12
		bow.rotation = lerpf(bow.rotation, bow_angle, 0.38)
		bow.position = bow.position.lerp(bow_offset, 0.32)
	if bow_string:
		bow_string.rotation = bow.rotation if bow else 0.0
		bow_string.position = bow.position if bow else Vector2.ZERO
	var dash_blade := details.get_node_or_null("DashBlade") as Node2D
	var dash_blade_edge := details.get_node_or_null("DashBladeEdge") as Node2D
	if dash_blade:
		var blade_angle := 0.0
		var blade_scale := Vector2.ONE
		if state == State.WINDUP:
			blade_angle = -0.18
			blade_scale = Vector2(1.18, 0.88)
		elif state == State.ACTIVE:
			blade_angle = 0.24
			blade_scale = Vector2(1.36, 0.78)
		elif state == State.RECOVER:
			blade_angle = 0.18
		dash_blade.rotation = lerpf(dash_blade.rotation, blade_angle, 0.4)
		dash_blade.scale = dash_blade.scale.lerp(blade_scale, 0.35)
	if dash_blade_edge:
		dash_blade_edge.rotation = dash_blade.rotation if dash_blade else 0.0
		dash_blade_edge.position = dash_blade.position if dash_blade else Vector2.ZERO
		dash_blade_edge.scale = dash_blade.scale if dash_blade else Vector2.ONE
	var crown := details.get_node_or_null("BossCrown") as Node2D
	var horns := details.get_node_or_null("BossHorns") as Node2D
	if crown:
		crown.position = Vector2(0, -sin(visual_time * 4.0) * 1.0)
		crown.rotation = lerpf(crown.rotation, 0.04 * sin(visual_time * 3.0), 0.2)
	if horns:
		horns.position = crown.position if crown else Vector2.ZERO
		horns.rotation = crown.rotation if crown else 0.0
	var mantle := details.get_node_or_null("BossMantle") as Node2D
	if mantle:
		mantle.rotation = lerpf(mantle.rotation, -0.08 * face_sign * speed_ratio + sin(visual_time * 4.0) * 0.04, 0.2)
	var boss_axe := details.get_node_or_null("BossAxe") as Node2D
	var boss_axe_edge := details.get_node_or_null("BossAxeEdge") as Node2D
	if boss_axe:
		var axe_angle := -0.18
		var axe_offset := Vector2.ZERO
		var axe_scale := Vector2.ONE
		if state == State.WINDUP:
			match boss_attack_mode:
				"red_sweep":
					axe_angle = -1.35
					axe_offset = Vector2(-7, -10)
					axe_scale = Vector2(1.18, 1.05)
				"red_lunge":
					axe_angle = -0.08
					axe_offset = Vector2(10, -2)
					axe_scale = Vector2(1.28, 0.86)
				"combo":
					axe_angle = -0.85 + sin(visual_time * 16.0) * 0.08
					axe_offset = Vector2(-4, -8)
					axe_scale = Vector2(1.08, 1.08)
				_:
					axe_angle = -1.05
					axe_offset = Vector2(-4, -12)
		elif state == State.ACTIVE:
			match boss_attack_mode:
				"red_sweep":
					axe_angle = 0.95
					axe_offset = Vector2(10, 4)
				"red_lunge":
					axe_angle = 0.18
					axe_offset = Vector2(16, -1)
					axe_scale = Vector2(1.38, 0.82)
				"combo":
					axe_angle = 0.55 + sin(visual_time * 20.0) * 0.12
					axe_offset = Vector2(8, 2)
				_:
					axe_angle = 0.72
					axe_offset = Vector2(7, 3)
		elif state == State.RECOVER:
			axe_angle = 0.62
			axe_offset = Vector2(5, 3)
		boss_axe.rotation = lerpf(boss_axe.rotation, axe_angle, 0.42)
		boss_axe.position = boss_axe.position.lerp(axe_offset, 0.35)
		boss_axe.scale = boss_axe.scale.lerp(axe_scale, 0.32)
	if boss_axe_edge:
		boss_axe_edge.rotation = boss_axe.rotation if boss_axe else 0.0
		boss_axe_edge.position = boss_axe.position if boss_axe else Vector2.ZERO
		boss_axe_edge.scale = boss_axe.scale if boss_axe else Vector2.ONE
	if state == State.WINDUP:
		_spawn_enemy_windup_glint(face_sign)

func _spawn_enemy_windup_glint(face_sign: float) -> void:
	if int(visual_time * 18.0) % 6 != 0:
		return
	var line := Line2D.new()
	line.width = 2.0
	var glint_color := _telegraph_color_for_attack_data(_attack_data_for_telegraph())
	line.default_color = Color(glint_color.r, glint_color.g, glint_color.b, 0.4)
	line.z_index = 8
	line.add_point(Vector2.ZERO)
	line.add_point(Vector2(24.0 * face_sign, -8))
	get_parent().add_child(line)
	line.global_position = global_position + Vector2(8.0 * face_sign, -8)
	_attach_auto_fade(line, 0.14, 0.0, 1.0)
	var tween := create_tween()
	tween.tween_property(line, "modulate:a", 0.0, 0.12)
	tween.finished.connect(func():
		if is_instance_valid(line):
			line.queue_free()
	)

func _setup_character_model() -> void:
	if _setup_sprite_character_model():
		return
	if body_poly.get_node_or_null("ModelDetails"):
		return
	body_poly.polygon = PackedVector2Array([
		Vector2(-11, -12),
		Vector2(10, -13),
		Vector2(15, 0),
		Vector2(10, 15),
		Vector2(-10, 15),
		Vector2(-15, 0)
	])
	var body_outline := Line2D.new()
	body_outline.name = "BodyOutline"
	body_outline.width = 2.2
	body_outline.default_color = Color(0.02, 0.012, 0.012, 0.95)
	body_outline.closed = true
	body_outline.z_index = 9
	for point in body_poly.polygon:
		body_outline.add_point(point)
	body_poly.add_child(body_outline)

	var shadow := Polygon2D.new()
	shadow.name = "GroundShadow"
	shadow.z_index = -30
	shadow.polygon = _ellipse_points(Vector2(0, 17), Vector2(23, 6), 22)
	shadow.color = Color(0.0, 0.0, 0.0, 0.42)
	add_child(shadow)
	move_child(shadow, 0)

	var details := Node2D.new()
	details.name = "ModelDetails"
	body_poly.add_child(details)

	details.add_child(_make_poly("Rag", PackedVector2Array([
		Vector2(-9, 1),
		Vector2(-18, 15),
		Vector2(-6, 24),
		Vector2(0, 13),
		Vector2(6, 24),
		Vector2(18, 15),
		Vector2(9, 1)
	]), Color(0.18, 0.05, 0.05, 1.0), -3))
	details.add_child(_make_poly("TorsoMark", PackedVector2Array([
		Vector2(-5, -4),
		Vector2(5, -5),
		Vector2(7, 4),
		Vector2(0, 10),
		Vector2(-7, 4)
	]), Color(0.08, 0.06, 0.06, 1.0), 2))
	details.add_child(_make_poly("ShoulderL", _ellipse_points(Vector2(-11, -6), Vector2(5, 4), 10), Color(0.32, 0.08, 0.08, 1.0), 3))
	details.add_child(_make_poly("ShoulderR", _ellipse_points(Vector2(11, -6), Vector2(5, 4), 10), Color(0.32, 0.08, 0.08, 1.0), 3))
	details.add_child(_make_poly("Head", _ellipse_points(Vector2(0, -20), Vector2(8, 7), 14), Color(0.38, 0.12, 0.12, 1.0), 3))
	details.add_child(_make_poly("Mask", PackedVector2Array([
		Vector2(-7, -21),
		Vector2(7, -21),
		Vector2(5, -16),
		Vector2(-5, -16)
	]), Color(0.08, 0.08, 0.09, 1.0), 4))
	details.add_child(_make_poly("EyeL", PackedVector2Array([
		Vector2(-5, -20),
		Vector2(-2, -19),
		Vector2(-5, -18)
	]), Color(1.0, 0.85, 0.25, 1.0), 5))
	details.add_child(_make_poly("EyeR", PackedVector2Array([
		Vector2(2, -19),
		Vector2(5, -20),
		Vector2(5, -18)
	]), Color(1.0, 0.85, 0.25, 1.0), 5))
	details.add_child(_make_poly("Claw", PackedVector2Array([
		Vector2(10, -2),
		Vector2(32, -8),
		Vector2(34, -4),
		Vector2(12, 3)
	]), Color(0.92, 0.82, 0.68, 1.0), 4))
	details.add_child(_make_poly("Shield", PackedVector2Array([
		Vector2(-20, -12),
		Vector2(-7, -17),
		Vector2(-4, 2),
		Vector2(-14, 15),
		Vector2(-24, 2)
	]), Color(0.62, 0.65, 0.72, 1.0), 6))
	details.add_child(_make_poly("ShieldRim", PackedVector2Array([
		Vector2(-21, -10),
		Vector2(-10, -14),
		Vector2(-8, 1),
		Vector2(-15, 11),
		Vector2(-22, 1)
	]), Color(0.86, 0.78, 0.48, 1.0), 7))
	details.add_child(_make_poly("ShieldMark", _ellipse_points(Vector2(-15, 0), Vector2(4, 6), 10), Color(0.16, 0.18, 0.24, 1.0), 8))
	details.add_child(_make_poly("Bow", PackedVector2Array([
		Vector2(17, -19),
		Vector2(29, -6),
		Vector2(26, 12),
		Vector2(20, 10),
		Vector2(23, -6),
		Vector2(14, -16)
	]), Color(0.72, 0.36, 0.12, 1.0), 5))
	var bow_string := Line2D.new()
	bow_string.name = "BowString"
	bow_string.width = 1.4
	bow_string.default_color = Color(0.92, 0.9, 0.74, 0.9)
	bow_string.z_index = 7
	bow_string.add_point(Vector2(17, -18))
	bow_string.add_point(Vector2(25, -5))
	bow_string.add_point(Vector2(21, 11))
	details.add_child(bow_string)
	details.add_child(_make_poly("Quiver", PackedVector2Array([
		Vector2(-18, -5),
		Vector2(-11, -10),
		Vector2(-7, 10),
		Vector2(-15, 14)
	]), Color(0.22, 0.12, 0.06, 1.0), 1))
	details.add_child(_make_poly("DashBlade", PackedVector2Array([
		Vector2(11, 0),
		Vector2(40, 0),
		Vector2(46, 5),
		Vector2(16, 6)
	]), Color(1.0, 0.25, 0.76, 1.0), 6))
	details.add_child(_make_poly("DashBladeEdge", PackedVector2Array([
		Vector2(28, -1),
		Vector2(49, 3),
		Vector2(30, 5)
	]), Color(1.0, 0.72, 0.94, 1.0), 7))
	details.add_child(_make_poly("DashScarf", PackedVector2Array([
		Vector2(-8, -9),
		Vector2(-25, -16),
		Vector2(-20, -7),
		Vector2(-8, -5)
	]), Color(0.92, 0.08, 0.42, 1.0), 2))
	details.add_child(_make_poly("BossCrown", PackedVector2Array([
		Vector2(-15, -23),
		Vector2(-9, -36),
		Vector2(-2, -25),
		Vector2(4, -37),
		Vector2(14, -23)
	]), Color(0.98, 0.74, 0.18, 1.0), 7))
	details.add_child(_make_poly("BossMantle", PackedVector2Array([
		Vector2(-11, -6),
		Vector2(-27, 2),
		Vector2(-20, 24),
		Vector2(0, 16),
		Vector2(20, 24),
		Vector2(27, 2),
		Vector2(11, -6)
	]), Color(0.2, 0.06, 0.32, 1.0), -3))
	details.add_child(_make_poly("BossHorns", PackedVector2Array([
		Vector2(-13, -25),
		Vector2(-31, -34),
		Vector2(-20, -20),
		Vector2(20, -20),
		Vector2(31, -34),
		Vector2(13, -25)
	]), Color(0.72, 0.62, 0.46, 1.0), 6))
	details.add_child(_make_poly("BossChestGem", _ellipse_points(Vector2(0, -1), Vector2(5, 7), 12), Color(1.0, 0.12, 0.16, 1.0), 7))
	details.add_child(_make_poly("BossAxe", PackedVector2Array([
		Vector2(12, -4),
		Vector2(58, -22),
		Vector2(63, -16),
		Vector2(18, 4),
		Vector2(51, -34),
		Vector2(76, -30),
		Vector2(67, -13),
		Vector2(54, -18)
	]), Color(0.78, 0.76, 0.68, 1.0), 8))
	details.add_child(_make_poly("BossAxeEdge", PackedVector2Array([
		Vector2(51, -34),
		Vector2(78, -31),
		Vector2(66, -9),
		Vector2(62, -20)
	]), Color(1.0, 0.82, 0.42, 1.0), 9))

func _setup_sprite_character_model() -> bool:
	var idle_texture := _load_enemy_texture(enemy_kind, "idle")
	if idle_texture == null:
		return false
	body_poly.visible = false
	enemy_sprite = get_node_or_null("CharacterSprite") as Sprite2D
	if enemy_sprite == null:
		enemy_sprite = Sprite2D.new()
		enemy_sprite.name = "CharacterSprite"
		enemy_sprite.centered = true
		enemy_sprite.z_index = 18
		add_child(enemy_sprite)
	enemy_sprite.texture = idle_texture
	enemy_sprite.position = Vector2(0.0, -8.0)
	enemy_sprite.scale = _sprite_base_scale()
	enemy_sprite_kind = enemy_kind
	enemy_sprite_state = "idle"
	return true

func _update_kind_model() -> void:
	var details := body_poly.get_node_or_null("ModelDetails")
	var scale_value := Vector2.ONE
	var body_scale := 1.0
	match enemy_kind:
		"ranged":
			scale_value = Vector2(0.92, 0.92)
			body_scale = 0.92
		"shield":
			scale_value = Vector2(1.08, 1.08)
			body_scale = 1.08
		"dasher":
			scale_value = Vector2(0.9, 1.0)
			body_scale = 0.94
		"boss":
			scale_value = Vector2(1.45, 1.45)
			body_scale = 1.55
		_:
			scale_value = Vector2.ONE
	body_poly.polygon = _scaled_body_points(body_scale)
	var body_outline := body_poly.get_node_or_null("BodyOutline") as Line2D
	if body_outline:
		body_outline.clear_points()
		for point in body_poly.polygon:
			body_outline.add_point(point)
	body_poly.color = _base_color_for_kind()
	model_scale = scale_value
	if enemy_sprite:
		enemy_sprite.scale = _sprite_base_scale()
		enemy_sprite_kind = ""
		enemy_sprite_state = ""
		_set_enemy_sprite_state("idle")
	if details == null:
		return
	details.scale = model_scale
	_set_detail_visible(details, "Shield", enemy_kind == "shield")
	_set_detail_visible(details, "ShieldRim", enemy_kind == "shield")
	_set_detail_visible(details, "ShieldMark", enemy_kind == "shield")
	_set_detail_visible(details, "Bow", enemy_kind == "ranged")
	_set_detail_visible(details, "BowString", enemy_kind == "ranged")
	_set_detail_visible(details, "Quiver", enemy_kind == "ranged")
	_set_detail_visible(details, "DashBlade", enemy_kind == "dasher")
	_set_detail_visible(details, "DashBladeEdge", enemy_kind == "dasher")
	_set_detail_visible(details, "DashScarf", enemy_kind == "dasher")
	_set_detail_visible(details, "BossCrown", enemy_kind == "boss")
	_set_detail_visible(details, "BossMantle", enemy_kind == "boss")
	_set_detail_visible(details, "BossAxe", enemy_kind == "boss")
	_set_detail_visible(details, "BossAxeEdge", enemy_kind == "boss")
	_set_detail_visible(details, "BossHorns", enemy_kind == "boss")
	_set_detail_visible(details, "BossChestGem", enemy_kind == "boss")
	_set_detail_visible(details, "Claw", enemy_kind != "ranged" and enemy_kind != "shield" and enemy_kind != "boss")

func _set_enemy_sprite_state(state_id: String) -> void:
	if enemy_sprite == null:
		return
	var resolved_state := state_id
	if hurt_visual_timer > 0.0:
		resolved_state = "hurt"
	elif is_staggered():
		resolved_state = "stagger"
	if enemy_sprite_state == resolved_state and enemy_sprite_kind == enemy_kind:
		return
	var texture := _load_enemy_texture(enemy_kind, resolved_state)
	if texture == null:
		return
	enemy_sprite.texture = texture
	enemy_sprite_state = resolved_state
	enemy_sprite_kind = enemy_kind

func _update_sprite_character_model() -> void:
	var face_sign := 1.0
	if target and is_instance_valid(target) and abs(target.global_position.x - global_position.x) > 4.0:
		face_sign = signf(target.global_position.x - global_position.x)
	elif abs(velocity.x) > 4.0:
		face_sign = signf(velocity.x)
	var speed_ratio := clampf(velocity.length() / maxf(move_speed, 1.0), 0.0, 1.5)
	var bob := sin(visual_time * 10.0) * 1.1 * speed_ratio
	var hurt_ratio := hurt_visual_timer / 0.16
	var stagger_drop := 4.0 if is_staggered() else 0.0
	var base_scale := _sprite_base_scale()
	var target_scale := Vector2(absf(base_scale.x) * face_sign, base_scale.y)
	if state == State.WINDUP:
		target_scale *= Vector2(1.06, 0.96)
	elif state == State.ACTIVE:
		target_scale *= Vector2(1.16, 0.88)
	elif state == State.RECOVER:
		target_scale *= Vector2(0.98, 1.04)
	enemy_sprite.scale = enemy_sprite.scale.lerp(target_scale, 0.28)
	enemy_sprite.position = Vector2(-hurt_ratio * 4.0 * face_sign, -8.0 + bob + stagger_drop)
	var lean := -0.035 * face_sign * speed_ratio
	if state == State.WINDUP:
		lean += -0.13 * face_sign
	elif state == State.ACTIVE:
		lean += 0.18 * face_sign
	elif state == State.RECOVER:
		lean += 0.1 * face_sign
	elif is_staggered():
		lean = 0.18 * face_sign
	enemy_sprite.rotation = lerpf(enemy_sprite.rotation, lean, 0.25)
	if hurt_visual_timer > 0.0:
		enemy_sprite.modulate = Color(1.45, 0.52, 0.46, 1.0)
	elif (state == State.WINDUP or state == State.ACTIVE) and _attack_is_unblockable():
		enemy_sprite.modulate = Color(1.25, 0.58, 0.54, 1.0)
	elif state == State.WINDUP or state == State.ACTIVE:
		enemy_sprite.modulate = Color(1.16, 1.02, 0.66, 1.0)
	else:
		enemy_sprite.modulate = Color(1.0, 1.0, 1.0, 1.0)

func _sprite_base_scale() -> Vector2:
	match enemy_kind:
		"boss":
			return Vector2(1.34, 1.34)
		"shield":
			return Vector2(0.98, 0.98)
		"dasher":
			return Vector2(0.92, 0.92)
		"ranged":
			return Vector2(0.92, 0.92)
		_:
			return Vector2(0.94, 0.94)

func _load_enemy_texture(kind: String, state_id: String) -> Texture2D:
	var candidates := [
		"%s/%s_%s.png" % [CHARACTER_SPRITE_DIR, kind, state_id],
		"%s/%s_idle.png" % [CHARACTER_SPRITE_DIR, kind],
		"%s/melee_%s.png" % [CHARACTER_SPRITE_DIR, state_id],
		"%s/melee_idle.png" % CHARACTER_SPRITE_DIR
	]
	for path in candidates:
		var texture := _load_character_texture(path)
		if texture:
			return texture
	return null

func _load_character_texture(path: String) -> Texture2D:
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

func _base_color_for_kind() -> Color:
	match enemy_kind:
		"ranged":
			return Color(0.12, 0.28, 0.48, 1.0)
		"shield":
			return Color(0.38, 0.4, 0.46, 1.0)
		"dasher":
			return Color(0.58, 0.12, 0.36, 1.0)
		"boss":
			return Color(0.24, 0.08, 0.34, 1.0)
		_:
			return Color(0.42, 0.12, 0.1, 1.0)

func _set_detail_visible(details: Node, node_name: String, is_visible: bool) -> void:
	var node := details.get_node_or_null(node_name) as CanvasItem
	if node:
		node.visible = is_visible

func _scaled_body_points(scale_value: float) -> PackedVector2Array:
	var base := [
		Vector2(-11, -12),
		Vector2(10, -13),
		Vector2(15, 0),
		Vector2(10, 15),
		Vector2(-10, 15),
		Vector2(-15, 0)
	]
	var points := PackedVector2Array()
	for point in base:
		points.append(point * scale_value)
	return points

func _make_poly(node_name: String, points: PackedVector2Array, color: Color, z: int) -> Polygon2D:
	var node := Polygon2D.new()
	node.name = node_name
	node.polygon = points
	node.color = color
	node.z_index = z
	var outline := Line2D.new()
	outline.name = "Outline"
	outline.width = 1.35
	outline.default_color = Color(0.02, 0.012, 0.012, 0.78)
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

func _update_locked_visual_state() -> void:
	if is_staggered():
		body_poly.color = Color(1.0, 0.74, 0.28)
		body_poly.modulate = Color(1.25, 1.05, 0.65, 1)
		animation_player.speed_scale = 0.0
	elif is_frozen():
		body_poly.color = Color(0.55, 0.85, 1.0)
		body_poly.modulate = Color(0.75, 0.95, 1.25, 1)
		animation_player.speed_scale = 0.0
	else:
		body_poly.color = _base_color_for_kind()
		body_poly.modulate = Color(1, 1, 1, 1)
		animation_player.speed_scale = 1.0

func _trigger_corrosive_flare() -> void:
	_update_status_stack("corrosive_flare", "厄", 1, Color(1.0, 0.36, 0.06))
	_spawn_status_text("烈焰厄毒！", Color(1.0, 0.24, 0.75))
	_spawn_corrosive_flare(96.0, Color(1.0, 0.06, 0.62, 0.92))
	var flare_damage := 8.0 + float(get_status_stacks("poison")) * 3.0
	for node in get_tree().get_nodes_in_group("enemy"):
		var enemy := node as Enemy
		if enemy and enemy != self and is_instance_valid(enemy):
			if global_position.distance_to(enemy.global_position) <= 96.0:
				enemy.take_damage(flare_damage, global_position, true)

func _update_plasma_scorch_tick() -> void:
	_update_status_stack("plasma_scorch", "电", 1, Color(0.45, 0.75, 1.0))
	body_poly.modulate = Color(1.25, 0.45, 1.55, 1)
	_spawn_status_text("电离扩散！", Color(0.55, 0.85, 1.0))
	for node in get_tree().get_nodes_in_group("enemy"):
		var enemy := node as Enemy
		if enemy and enemy != self and is_instance_valid(enemy):
			if global_position.distance_to(enemy.global_position) <= 128.0:
				enemy.apply_burning_weapon(2.0)
				_spawn_lightning_arc(enemy.global_position, Color(0.45, 0.72, 1.0, 0.9))

func _update_bone_rend_tick() -> void:
	_update_status_stack("bone_rend", "剔", 1, Color(1.0, 0.05, 0.05))
	take_damage(3.0, global_position, true)
	_spawn_blood_spray()

func _update_magnetic_collapse_tick() -> void:
	_update_status_stack("magnetic_collapse", "磁", 1, Color(0.72, 0.35, 1.0))
	_spawn_status_text("磁场坍缩！", Color(0.72, 0.35, 1.0))
	for node in get_tree().get_nodes_in_group("enemy"):
		var enemy := node as Enemy
		if enemy and enemy != self and is_instance_valid(enemy) and enemy.enemy_kind != "boss":
			var distance := global_position.distance_to(enemy.global_position)
			if distance <= 96.0 and distance > 8.0:
				enemy.move_to_safe_position(enemy.global_position.move_toward(global_position, 38.0))
				enemy.stun(0.08)
	_spawn_magnetic_ring()

func _update_boiling_blood_tick() -> void:
	_update_status_stack("boiling_blood", "沸", 1, Color(1.0, 0.18, 0.08))
	if velocity.length() < 35.0 and state != State.WINDUP:
		return
	stun(0.08)
	take_damage(5.0 + velocity.length() * 0.02, global_position, true)
	_spawn_status_text("沸血！", Color(1.0, 0.18, 0.08))
	_spawn_blood_spray(Color(1.0, 0.22, 0.04, 0.9))

func _trigger_fiery_poison_death_blast() -> void:
	_spawn_status_text("烈焰毒爆！", Color(1.0, 0.24, 0.75))
	_spawn_corrosive_flare(210.0, Color(1.0, 0.1, 0.65, 0.95))
	for node in get_tree().get_nodes_in_group("enemy"):
		var enemy := node as Enemy
		if enemy and enemy != self and is_instance_valid(enemy):
			if global_position.distance_to(enemy.global_position) <= 260.0:
				enemy.apply_poison(6.0)
				enemy.apply_burning_weapon(4.0)
				enemy.take_damage(10.0 + float(get_status_stacks("poison")) * 2.0, global_position, true)

func _spawn_winter_plague_pool() -> void:
	var area := Area2D.new()
	var shape_node := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 96.0
	shape_node.shape = circle
	area.add_child(shape_node)
	get_parent().add_child(area)
	area.global_position = global_position
	var visual := Line2D.new()
	visual.width = 6.0
	visual.default_color = Color(0.25, 0.9, 0.58, 0.35)
	visual.closed = true
	visual.z_index = 20
	for index in range(36):
		var angle := TAU * float(index) / 36.0
		visual.add_point(Vector2(cos(angle), sin(angle)) * 96.0)
	area.add_child(visual)
	area.body_entered.connect(func(body: Node2D):
		var enemy := body as Enemy
		if enemy and is_instance_valid(enemy):
			enemy.move_speed = max(enemy.move_speed * 0.55, 25.0)
			enemy.apply_poison(15.0)
			enemy.apply_cold()
	)
	var timer := get_tree().create_timer(6.0)
	timer.timeout.connect(func():
		if is_instance_valid(area):
			area.queue_free()
	)

func _spawn_corrosive_flare(radius: float = 76.0, color: Color = Color(0.95, 0.22, 0.04, 0.9)) -> void:
	var ring := Line2D.new()
	ring.width = 5.0
	ring.default_color = color
	ring.closed = true
	for index in range(28):
		var angle := TAU * float(index) / 28.0
		ring.add_point(Vector2(cos(angle), sin(angle)) * 14.0)
	get_parent().add_child(ring)
	ring.global_position = global_position
	_attach_auto_fade(ring, 0.2, 0.02, 1.0)
	var tween := create_tween()
	tween.tween_property(ring, "scale", Vector2(radius / 14.0, radius / 14.0), 0.18)
	tween.parallel().tween_property(ring, "modulate:a", 0.0, 0.18)
	tween.finished.connect(func():
		if is_instance_valid(ring):
			ring.queue_free()
	)

func _spawn_lightning_arc(target_position: Vector2, color: Color) -> void:
	var arc := Line2D.new()
	arc.width = 4.0
	arc.default_color = color
	arc.add_point(Vector2.ZERO)
	arc.add_point((target_position - global_position) * 0.5 + Vector2(randf_range(-12, 12), randf_range(-12, 12)))
	arc.add_point(target_position - global_position)
	get_parent().add_child(arc)
	arc.global_position = global_position
	_attach_auto_fade(arc, 0.18, 0.02, 1.0)
	var tween := create_tween()
	tween.tween_property(arc, "modulate:a", 0.0, 0.16)
	tween.finished.connect(func():
		if is_instance_valid(arc):
			arc.queue_free()
	)

func _spawn_magnetic_ring() -> void:
	var ring := Line2D.new()
	ring.width = 3.0
	ring.default_color = Color(0.7, 0.35, 1.0, 0.65)
	ring.closed = true
	for index in range(32):
		var angle := TAU * float(index) / 32.0
		ring.add_point(Vector2(cos(angle), sin(angle)) * 96.0)
	get_parent().add_child(ring)
	ring.global_position = global_position
	_attach_auto_fade(ring, 0.22, 0.02, 1.0)
	var tween := create_tween()
	tween.tween_property(ring, "scale", Vector2(0.2, 0.2), 0.2)
	tween.parallel().tween_property(ring, "modulate:a", 0.0, 0.2)
	tween.finished.connect(func():
		if is_instance_valid(ring):
			ring.queue_free()
	)

func _spawn_blood_spray(color: Color = Color(1.0, 0.02, 0.04, 0.9)) -> void:
	var burst := CPUParticles2D.new()
	burst.amount = 12
	burst.lifetime = 0.22
	burst.one_shot = true
	burst.explosiveness = 1.0
	burst.spread = 180.0
	burst.initial_velocity_min = 70.0
	burst.initial_velocity_max = 150.0
	burst.scale_amount_min = 2.0
	burst.scale_amount_max = 4.0
	burst.color = color
	get_parent().add_child(burst)
	burst.global_position = global_position
	burst.emitting = true
	var timer := get_tree().create_timer(0.35)
	timer.timeout.connect(func():
		if is_instance_valid(burst):
			burst.queue_free()
	)

func _spawn_status_text(text: String, color: Color) -> void:
	var label := Label.new()
	label.text = text
	label.global_position = global_position + Vector2(0, -62)
	label.z_index = 220
	label.add_theme_font_size_override("font_size", 22)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	get_parent().add_child(label)
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "global_position", label.global_position + Vector2(0, -46), 0.45)
	tween.tween_property(label, "modulate:a", 0.0, 0.45)
	tween.finished.connect(func():
		if is_instance_valid(label):
			label.queue_free()
	)

func _play_animation(animation_name: String) -> void:
	if current_animation == animation_name:
		return
	current_animation = animation_name
	animation_player.play(animation_name)

func _update_status_stack(status_id: String, label_prefix: String, stack_count: int, color: Color) -> void:
	if stack_count <= 0:
		_remove_status_stack(status_id)
		return
	if not status_widgets.has(status_id):
		status_widgets[status_id] = _create_status_widget(status_id, color)
	var widget: Dictionary = status_widgets[status_id]
	var label := widget["label"] as Label
	label.text = "x%d" % stack_count
	label.visible = stack_count > 1
	status_bar.visible = true
	_pulse_status_widget(status_id)

func _remove_status_stack(status_id: String) -> void:
	if not status_widgets.has(status_id):
		return
	if status_tweens.has(status_id):
		var tween := status_tweens[status_id] as Tween
		if tween:
			tween.kill()
		status_tweens.erase(status_id)
	var widget: Dictionary = status_widgets[status_id]
	var node := widget["node"] as Control
	if node:
		node.queue_free()
	status_widgets.erase(status_id)
	status_bar.visible = status_widgets.size() > 0

func _create_status_widget(status_id: String, color: Color) -> Dictionary:
	var item := HBoxContainer.new()
	item.custom_minimum_size = Vector2(18, 10)
	item.add_theme_constant_override("separation", 1)
	item.pivot_offset = Vector2(12, 6)
	status_bar.add_child(item)

	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(8, 8)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture = _make_status_texture(status_id, color)
	item.add_child(icon)

	var label := Label.new()
	label.visible = false
	label.custom_minimum_size = Vector2(9, 8)
	label.add_theme_font_size_override("font_size", 7)
	label.add_theme_color_override("font_color", Color(1, 1, 1, 1))
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	item.add_child(label)
	return {
		"node": item,
		"label": label,
		"icon": icon
	}

func _pulse_status_widget(status_id: String) -> void:
	if not status_widgets.has(status_id):
		return
	if status_tweens.has(status_id):
		var old_tween := status_tweens[status_id] as Tween
		if old_tween:
			old_tween.kill()
	var widget: Dictionary = status_widgets[status_id]
	var node := widget["node"] as Control
	node.scale = Vector2.ONE
	var tween := create_tween()
	status_tweens[status_id] = tween
	tween.tween_property(node, "scale", Vector2(1.12, 1.12), 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(node, "scale", Vector2.ONE, 0.1)

func _make_status_texture(status_id: String, color: Color) -> Texture2D:
	var generated := _load_generated_status_texture(status_id)
	if generated:
		return generated
	var image := Image.create(12, 12, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	for y in range(12):
		for x in range(12):
			var center_distance := Vector2(x - 5.5, y - 5.5).length()
			if center_distance <= 5.5:
				image.set_pixel(x, y, color)
	return ImageTexture.create_from_image(image)

func _load_generated_status_texture(status_id: String) -> Texture2D:
	var path := "%s/%s.png" % [GENERATED_STATUS_DIR, _generated_status_id(status_id)]
	if status_texture_cache.has(path):
		return status_texture_cache[path]
	if ResourceLoader.exists(path):
		var imported_texture := load(path) as Texture2D
		if imported_texture:
			status_texture_cache[path] = imported_texture
			return imported_texture
	var image := Image.new()
	if image.load(ProjectSettings.globalize_path(path)) != OK:
		return null
	var texture := ImageTexture.create_from_image(image)
	status_texture_cache[path] = texture
	return texture

func _generated_status_id(status_id: String) -> String:
	match status_id:
		"cold":
			return "ice"
		"burning_weapon":
			return "fire"
		_:
			return status_id

func _show_alert() -> void:
	if alert_tween:
		alert_tween.kill()
	var attack_data := _attack_data_for_telegraph()
	var alert_color := _telegraph_color_for_attack_data(attack_data)
	var bang_label := alert_icon.get_node_or_null("BangLabel") as Label
	if bang_label:
		bang_label.text = "!" if bool(attack_data.get("dodge_required", false)) else "+"
		bang_label.add_theme_color_override("font_color", alert_color)
		bang_label.add_theme_color_override("font_shadow_color", Color(0.02, 0.01, 0.0, 0.95))
	alert_icon.visible = true
	alert_icon.scale = Vector2(0.25, 0.25)
	alert_icon.modulate = alert_color
	alert_tween = create_tween()
	alert_tween.set_parallel(true)
	alert_tween.tween_property(alert_icon, "scale", Vector2(1.25, 1.25), 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	alert_tween.tween_property(body_poly, "modulate", Color(alert_color.r * 1.8, alert_color.g * 1.8, alert_color.b * 1.8, 1), 0.06)
	alert_tween.chain().tween_property(body_poly, "modulate", Color(1, 1, 1, 1), 0.12)
	_play_alert_sfx()

func _hide_alert() -> void:
	if alert_tween:
		alert_tween.kill()
	alert_icon.visible = false
	alert_icon.scale = Vector2.ONE
	body_poly.modulate = Color(1, 1, 1, 1)

func _setup_alert_sfx() -> void:
	var stream := AudioStreamGenerator.new()
	stream.mix_rate = 22050.0
	stream.buffer_length = 0.12
	alert_sfx.stream = stream

func _play_alert_sfx() -> void:
	alert_sfx.play()
	var playback := alert_sfx.get_stream_playback() as AudioStreamGeneratorPlayback
	if playback == null:
		return
	var mix_rate := 22050.0
	var frame_count := int(mix_rate * 0.1)
	var tone := 560.0 if _attack_is_unblockable() else 1320.0
	for frame_index in frame_count:
		var time := float(frame_index) / mix_rate
		var ratio := float(frame_index) / maxf(float(frame_count), 1.0)
		var envelope := clampf(ratio / 0.12, 0.0, 1.0) * pow(1.0 - ratio, 1.45)
		var sweep := lerpf(tone * 0.7, tone * 1.18, ratio) if not _attack_is_unblockable() else lerpf(tone * 1.25, tone * 0.62, ratio)
		var alarm := sin(TAU * sweep * time) * 0.24 * envelope
		var grit := randf_range(-1.0, 1.0) * 0.045 * envelope * clampf(1.0 - ratio * 3.0, 0.0, 1.0)
		var sample := alarm + grit
		playback.push_frame(Vector2(sample, sample))
