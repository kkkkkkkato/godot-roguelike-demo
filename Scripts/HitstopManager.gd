extends Node

var hitstop_token := 0

func trigger_hitstop(duration_sec: float = 0.05, time_scale_drop: float = 0.05) -> void:
	hitstop_token += 1
	var current_token := hitstop_token
	Engine.time_scale = clampf(time_scale_drop, 0.01, 1.0)
	await get_tree().create_timer(duration_sec, true, false, true).timeout
	if current_token == hitstop_token:
		Engine.time_scale = 1.0

func restore() -> void:
	hitstop_token += 1
	Engine.time_scale = 1.0
