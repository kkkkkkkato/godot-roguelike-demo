extends Node

@export var lifetime: float = 0.25
@export var fade_delay: float = 0.0
@export var start_alpha: float = 1.0

var elapsed := 0.0
var start_msec := 0
var target: CanvasItem

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	start_msec = Time.get_ticks_msec()
	target = get_parent() as CanvasItem
	if target:
		target.modulate.a = start_alpha

func _process(delta: float) -> void:
	if target == null or not is_instance_valid(target):
		queue_free()
		return
	elapsed = float(Time.get_ticks_msec() - start_msec) / 1000.0
	if elapsed <= fade_delay:
		return
	var fade_time := maxf(lifetime - fade_delay, 0.01)
	var ratio := clampf((elapsed - fade_delay) / fade_time, 0.0, 1.0)
	target.modulate.a = lerpf(start_alpha, 0.0, ratio)
	if ratio >= 1.0:
		target.visible = false
		queue_free()
