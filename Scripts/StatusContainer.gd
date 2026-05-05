extends Node
class_name StatusContainer

signal status_added(status_id: String, data: Dictionary)
signal status_changed(status_id: String, data: Dictionary)
signal status_removed(status_id: String)
signal status_ticked(status_id: String, data: Dictionary)

var current_statuses: Dictionary = {}

func add_status_resource(status: BaseStatus, stacks: int = 1, metadata: Dictionary = {}) -> void:
	if status == null:
		return
	var merged_metadata := status.metadata.duplicate(true)
	for key in metadata.keys():
		merged_metadata[key] = metadata[key]
	merged_metadata["label"] = status.icon_text
	merged_metadata["color"] = status.color
	add_status(status.id, stacks, status.duration, status.tick_interval, merged_metadata, status.max_stacks)

func add_status(status_id: String, stacks: int = 1, duration: float = 0.0, tick_interval: float = 0.0, metadata: Dictionary = {}, max_stacks: int = 99) -> void:
	if status_id.is_empty():
		return
	var existed := current_statuses.has(status_id)
	var data: Dictionary = current_statuses.get(status_id, {})
	data["stacks"] = clampi(int(data.get("stacks", 0)) + stacks, 1, max(max_stacks, 1))
	data["duration"] = max(float(data.get("duration", 0.0)), duration)
	data["remaining"] = max(float(data.get("remaining", 0.0)), duration)
	data["tick_interval"] = tick_interval
	data["tick_remaining"] = min(float(data.get("tick_remaining", tick_interval)), tick_interval) if tick_interval > 0.0 else 0.0
	data["metadata"] = metadata.duplicate(true)
	data["max_stacks"] = max(max_stacks, 1)
	current_statuses[status_id] = data
	if existed:
		emit_signal("status_changed", status_id, data.duplicate(true))
	else:
		emit_signal("status_added", status_id, data.duplicate(true))

func set_status(status_id: String, stacks: int, duration: float, tick_interval: float = 0.0, metadata: Dictionary = {}, max_stacks: int = 99) -> void:
	if status_id.is_empty():
		return
	var existed := current_statuses.has(status_id)
	var data := {
		"stacks": clampi(stacks, 1, max(max_stacks, 1)),
		"duration": duration,
		"remaining": duration,
		"tick_interval": tick_interval,
		"tick_remaining": tick_interval,
		"metadata": metadata.duplicate(true),
		"max_stacks": max(max_stacks, 1)
	}
	current_statuses[status_id] = data
	if existed:
		emit_signal("status_changed", status_id, data.duplicate(true))
	else:
		emit_signal("status_added", status_id, data.duplicate(true))

func remove_status(status_id: String) -> void:
	if not current_statuses.has(status_id):
		return
	current_statuses.erase(status_id)
	emit_signal("status_removed", status_id)

func has_status(status_id: String) -> bool:
	return current_statuses.has(status_id)

func get_stacks(status_id: String) -> int:
	if not current_statuses.has(status_id):
		return 0
	return int(current_statuses[status_id].get("stacks", 0))

func get_remaining(status_id: String) -> float:
	if not current_statuses.has(status_id):
		return 0.0
	return float(current_statuses[status_id].get("remaining", 0.0))

func get_metadata(status_id: String) -> Dictionary:
	if not current_statuses.has(status_id):
		return {}
	return Dictionary(current_statuses[status_id].get("metadata", {})).duplicate(true)

func extend_status(status_id: String, duration: float) -> void:
	if not current_statuses.has(status_id):
		return
	var data: Dictionary = current_statuses[status_id]
	data["duration"] = max(float(data.get("duration", 0.0)), duration)
	data["remaining"] = max(float(data.get("remaining", 0.0)), duration)
	current_statuses[status_id] = data
	emit_signal("status_changed", status_id, data.duplicate(true))

func get_status_ids() -> Array[String]:
	var result: Array[String] = []
	for status_id in current_statuses.keys():
		result.append(str(status_id))
	return result

func clear() -> void:
	for status_id in current_statuses.keys().duplicate():
		remove_status(str(status_id))

func _process(delta: float) -> void:
	if current_statuses.is_empty():
		return
	var expired: Array[String] = []
	for raw_id in current_statuses.keys():
		var status_id := str(raw_id)
		var data: Dictionary = current_statuses[status_id]
		var remaining := float(data.get("remaining", 0.0))
		if remaining > 0.0:
			remaining = max(remaining - delta, 0.0)
			data["remaining"] = remaining
		var tick_interval := float(data.get("tick_interval", 0.0))
		if tick_interval > 0.0:
			var tick_remaining := float(data.get("tick_remaining", tick_interval)) - delta
			if tick_remaining <= 0.0:
				tick_remaining += tick_interval
				emit_signal("status_ticked", status_id, data.duplicate(true))
			data["tick_remaining"] = tick_remaining
		current_statuses[status_id] = data
		if float(data.get("duration", 0.0)) > 0.0 and remaining <= 0.0:
			expired.append(status_id)
	for status_id in expired:
		remove_status(status_id)
