extends Node

var max_melee_tokens := 2
var max_ranged_tokens := 1
var current_melee_tokens := max_melee_tokens
var current_ranged_tokens := max_ranged_tokens
var token_holders: Dictionary = {}

func reset_tokens() -> void:
	current_melee_tokens = max_melee_tokens
	current_ranged_tokens = max_ranged_tokens
	token_holders.clear()

func request_attack_token(requester: Node, is_melee: bool) -> bool:
	if requester == null:
		return false
	var key := requester.get_instance_id()
	if token_holders.has(key):
		return true
	if is_melee and current_melee_tokens > 0:
		current_melee_tokens -= 1
		token_holders[key] = is_melee
		return true
	if not is_melee and current_ranged_tokens > 0:
		current_ranged_tokens -= 1
		token_holders[key] = is_melee
		return true
	return false

func return_attack_token(requester: Node) -> void:
	if requester == null:
		return
	var key := requester.get_instance_id()
	if not token_holders.has(key):
		return
	var was_melee := bool(token_holders[key])
	token_holders.erase(key)
	if was_melee:
		current_melee_tokens = min(current_melee_tokens + 1, max_melee_tokens)
	else:
		current_ranged_tokens = min(current_ranged_tokens + 1, max_ranged_tokens)

func has_attack_token(requester: Node) -> bool:
	return requester != null and token_holders.has(requester.get_instance_id())
