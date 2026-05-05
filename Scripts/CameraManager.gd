extends Camera2D
class_name CameraManager

@export var max_offset: Vector2 = Vector2.ZERO
@export var max_roll: float = 0.0
@export var trauma_reduction_rate: float = 2.0
@export var screen_shake_enabled := false

var trauma := 0.0
var noise := FastNoiseLite.new()
var noise_y := 0.0
var zoom_tween: Tween
var base_position := Vector2.ZERO
var base_zoom := Vector2.ONE

func _ready() -> void:
	add_to_group("camera_manager")
	base_position = global_position
	base_zoom = zoom
	noise.seed = randi()
	noise.noise_type = FastNoiseLite.TYPE_PERLIN

func _process(delta: float) -> void:
	if not screen_shake_enabled:
		trauma = 0.0
		offset = Vector2.ZERO
		rotation = 0.0
		return
	if trauma > 0.0:
		trauma = max(trauma - trauma_reduction_rate * delta, 0.0)
		var shake_amount := trauma * trauma
		noise_y += 10.0
		offset.x = max_offset.x * shake_amount * noise.get_noise_2d(float(noise.seed), noise_y)
		offset.y = max_offset.y * shake_amount * noise.get_noise_2d(float(noise.seed + 1), noise_y)
		rotation = max_roll * shake_amount * noise.get_noise_2d(float(noise.seed + 2), noise_y)
	else:
		offset = Vector2.ZERO
		rotation = 0.0

func add_trauma(amount: float) -> void:
	if not screen_shake_enabled:
		trauma = 0.0
		offset = Vector2.ZERO
		rotation = 0.0
		return
	trauma = minf(trauma + amount, 1.0)

func shake(strength: float) -> void:
	add_trauma(strength)

func execution_zoom(focus_position: Vector2) -> void:
	if zoom_tween:
		zoom_tween.kill()
	zoom_tween = create_tween()
	zoom_tween.set_ignore_time_scale(true)
	zoom_tween.set_parallel(true)
	zoom_tween.tween_property(self, "global_position", focus_position, 0.05).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	zoom_tween.tween_property(self, "zoom", Vector2(1.5, 1.5), 0.05).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	zoom_tween.chain().tween_interval(0.12)
	zoom_tween.chain().set_parallel(true)
	zoom_tween.tween_property(self, "global_position", base_position, 0.12).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	zoom_tween.tween_property(self, "zoom", base_zoom, 0.12).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
