extends Area2D
class_name LootOrb

var orb_type := "score"
var amount := 1
var ground_position := Vector2.ZERO
var horizontal_velocity := Vector2.ZERO
var z_height := 0.0
var z_velocity := 0.0
var magnet_delay := 0.24
var collect_radius := 18.0
var magnet_radius := 150.0
var player: Player
var dungeon_scene: Node

var visual: Polygon2D

func setup(new_type: String, new_amount: int, owner_scene: Node, target_player: Player) -> void:
	orb_type = new_type
	amount = new_amount
	dungeon_scene = owner_scene
	player = target_player
	ground_position = global_position
	horizontal_velocity = Vector2(randf_range(-1.0, 1.0), randf_range(-0.65, 0.65)).normalized() * randf_range(85.0, 170.0)
	z_velocity = randf_range(210.0, 320.0)
	_build_visual()

func _ready() -> void:
	monitoring = false

func _process(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		queue_free()
		return
	magnet_delay = maxf(magnet_delay - delta, 0.0)
	var distance := ground_position.distance_to(player.global_position)
	if magnet_delay <= 0.0 and distance <= magnet_radius:
		var t := clampf(8.5 * delta, 0.0, 1.0)
		ground_position = ground_position.lerp(player.global_position, t)
		horizontal_velocity = horizontal_velocity.lerp(Vector2.ZERO, t)
		if distance <= collect_radius:
			_collect()
			return
	else:
		ground_position += horizontal_velocity * delta
		horizontal_velocity = horizontal_velocity.move_toward(Vector2.ZERO, 240.0 * delta)
		z_velocity -= 620.0 * delta
		z_height += z_velocity * delta
		if z_height < 0.0:
			z_height = 0.0
			if absf(z_velocity) > 70.0:
				z_velocity = -z_velocity * 0.38
				horizontal_velocity *= 0.7
			else:
				z_velocity = 0.0
	global_position = ground_position
	if visual:
		visual.position = Vector2(0.0, -z_height)

func _build_visual() -> void:
	visual = Polygon2D.new()
	visual.z_index = 70
	var radius := 7.0
	match orb_type:
		"heal":
			visual.color = Color(1.0, 0.16, 0.12, 1.0)
			radius = 8.0
		"dash":
			visual.color = Color(0.25, 0.74, 1.0, 1.0)
			radius = 7.0
		"key":
			visual.color = Color(1.0, 0.88, 0.24, 1.0)
			radius = 8.0
		_:
			visual.color = Color(1.0, 0.82, 0.2, 1.0)
			radius = 6.0
	visual.polygon = _key_points(radius) if orb_type == "key" else _circle_points(radius, 14)
	add_child(visual)
	var glow := Polygon2D.new()
	glow.name = "Glow"
	glow.z_index = 69
	glow.color = Color(visual.color.r, visual.color.g, visual.color.b, 0.24)
	glow.polygon = _circle_points(radius * 2.15, 18)
	visual.add_child(glow)

func _circle_points(radius: float, steps: int) -> PackedVector2Array:
	var points := PackedVector2Array()
	for index in range(steps):
		var angle := TAU * float(index) / float(steps)
		points.append(Vector2(cos(angle) * radius, sin(angle) * radius))
	return points

func _key_points(radius: float) -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(-radius, -radius * 0.2),
		Vector2(-radius * 0.25, -radius * 0.95),
		Vector2(radius * 0.45, -radius * 0.62),
		Vector2(radius * 0.42, -radius * 0.08),
		Vector2(radius * 1.25, -radius * 0.08),
		Vector2(radius * 1.25, radius * 0.28),
		Vector2(radius * 0.92, radius * 0.28),
		Vector2(radius * 0.92, radius * 0.65),
		Vector2(radius * 0.55, radius * 0.65),
		Vector2(radius * 0.55, radius * 0.28),
		Vector2(-radius * 0.18, radius * 0.28)
	])

func _collect() -> void:
	match orb_type:
		"heal":
			player.heal_flat(amount)
		"dash":
			player.dash_cooldown_timer = 0.0
			if dungeon_scene and dungeon_scene.has_method("show_small_toast"):
				dungeon_scene.call("show_small_toast", "闪避就绪")
		"key":
			if dungeon_scene and dungeon_scene.has_method("add_key"):
				dungeon_scene.call("add_key", amount)
		_:
			if dungeon_scene and dungeon_scene.has_method("add_score_shards"):
				dungeon_scene.call("add_score_shards", amount)
	_play_collect_chime()
	queue_free()

func _play_collect_chime() -> void:
	var parent := get_parent()
	if parent == null:
		return
	var audio := AudioStreamPlayer2D.new()
	audio.global_position = global_position
	audio.volume_db = -11.0
	var stream := AudioStreamGenerator.new()
	stream.mix_rate = 22050.0
	stream.buffer_length = 0.08
	audio.stream = stream
	parent.add_child(audio)
	audio.play()
	var playback := audio.get_stream_playback() as AudioStreamGeneratorPlayback
	if playback:
		var base := 880.0
		if orb_type == "heal":
			base = 660.0
		elif orb_type == "dash":
			base = 1040.0
		elif orb_type == "key":
			base = 1240.0
		var frame_count := int(22050.0 * 0.055)
		for frame_index in frame_count:
			var time := float(frame_index) / 22050.0
			var envelope := 1.0 - float(frame_index) / float(frame_count)
			var sample := sin(TAU * base * time) * 0.12 * envelope
			playback.push_frame(Vector2(sample, sample))
	var cleanup := parent.get_tree().create_timer(0.1, false, false, true)
	cleanup.timeout.connect(func():
		if is_instance_valid(audio):
			audio.queue_free()
	)
