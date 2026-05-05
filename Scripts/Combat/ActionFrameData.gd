extends RefCounted
class_name ActionFrameData

const FRAME_RATE := 60.0

static func player_attack(weapon_data: Dictionary, attack_style: String, base_range: float, speed_multiplier: float) -> Dictionary:
	var visual_time := float(weapon_data.get("visual_time", 0.2))
	var active_time := float(weapon_data.get("active_time", 0.08))
	var windup_time := float(weapon_data.get("windup_time", visual_time * 0.26))
	var recover_time := float(weapon_data.get("recover_time", maxf(visual_time - windup_time - active_time, 0.04)))
	match attack_style:
		"heavy_cleave":
			windup_time = maxf(windup_time, visual_time * 0.34)
			recover_time = maxf(recover_time, visual_time * 0.28)
		"double_stab":
			windup_time = minf(windup_time, 0.045)
			recover_time = minf(recover_time, 0.055)
		"thrust":
			windup_time = clampf(windup_time, 0.045, 0.09)
			recover_time = maxf(recover_time, 0.045)
		_:
			windup_time = clampf(windup_time, 0.045, 0.085)
			recover_time = maxf(recover_time, 0.05)
	var rate := maxf(speed_multiplier, 0.1)
	windup_time /= rate
	active_time /= rate
	recover_time /= rate
	var active_start := windup_time
	var active_end := windup_time + active_time
	var cancel_after := active_start + active_time * 0.62
	if weapon_data.has("cancel_after"):
		cancel_after = float(weapon_data.get("cancel_after", cancel_after)) / rate
	var cancel_into: Array = weapon_data.get("cancel_into", ["dash", "parry"])
	return {
		"id": "player_%s" % attack_style,
		"kind": "attack",
		"style": attack_style,
		"windup_time": windup_time,
		"active_time": active_time,
		"recover_time": recover_time,
		"active_start": active_start,
		"active_end": active_end,
		"total_time": windup_time + active_time + recover_time,
		"cancel_after": cancel_after,
		"cancel_into": cancel_into,
		"hit_frames": [_to_frame(active_start)],
		"hitbox": _player_hitbox(weapon_data, attack_style, base_range)
	}

static func player_parry(active_window: float) -> Dictionary:
	var startup_time := 0.025
	var recover_time := 0.08
	return {
		"id": "player_parry",
		"kind": "parry",
		"style": "guard",
		"windup_time": startup_time,
		"active_time": active_window,
		"recover_time": recover_time,
		"active_start": startup_time,
		"active_end": startup_time + active_window,
		"total_time": startup_time + active_window + recover_time,
		"cancel_after": startup_time + active_window * 0.55,
		"cancel_into": ["dash"],
		"hit_frames": [_to_frame(startup_time)],
		"hitbox": {"shape": "guard", "range": 42.0}
	}

static func player_dash(duration: float, perfect_window: float) -> Dictionary:
	return {
		"id": "player_dash",
		"kind": "dash",
		"style": "movement",
		"windup_time": 0.0,
		"active_time": duration,
		"recover_time": 0.045,
		"active_start": 0.0,
		"active_end": perfect_window,
		"total_time": duration + 0.045,
		"cancel_after": duration,
		"cancel_into": ["attack", "parry"],
		"hit_frames": [_to_frame(0.0), _to_frame(perfect_window)],
		"hitbox": {"shape": "dash", "range": 64.0}
	}

static func player_execution() -> Dictionary:
	return {
		"id": "player_execution",
		"kind": "execution",
		"style": "finisher",
		"windup_time": 0.08,
		"active_time": 0.075,
		"recover_time": 0.22,
		"active_start": 0.08,
		"active_end": 0.155,
		"total_time": 0.375,
		"cancel_after": 0.32,
		"cancel_into": [],
		"hit_frames": [_to_frame(0.08)],
		"hitbox": {"shape": "execution", "range": 72.0}
	}

static func phase_name(phase_id: String) -> String:
	match phase_id:
		"windup":
			return "启动"
		"active":
			return "判定"
		"recover":
			return "收招"
		"cancel":
			return "可取消"
		_:
			return "--"

static func _player_hitbox(weapon_data: Dictionary, attack_style: String, base_range: float) -> Dictionary:
	match attack_style:
		"thrust":
			return {
				"shape": "capsule",
				"range": base_range + float(weapon_data.get("thrust_extra", 42.0)),
				"width": float(weapon_data.get("thrust_width", 18.0))
			}
		"heavy_cleave":
			return {
				"shape": "arc",
				"range": base_range + float(weapon_data.get("cleave_extra", 22.0)),
				"dot": float(weapon_data.get("cleave_dot", -0.42))
			}
		"double_stab":
			return {
				"shape": "double_capsule",
				"range": base_range + float(weapon_data.get("dagger_extra", 12.0)),
				"width": float(weapon_data.get("dagger_width", 11.0)),
				"lane_offset": 8.0
			}
		_:
			return {
				"shape": "arc",
				"range": base_range,
				"angle": float(weapon_data.get("slash_angle", 0.78))
			}

static func _to_frame(seconds: float) -> int:
	return maxi(0, roundi(seconds * FRAME_RATE))
