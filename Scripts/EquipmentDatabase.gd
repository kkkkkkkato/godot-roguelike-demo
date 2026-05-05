extends Node
class_name EquipmentDatabase

static func get_weapon(weapon_id: String) -> Dictionary:
	match weapon_id:
		"spear":
			return {
				"id": "spear",
				"display_name": "长枪",
				"kind": "weapon",
				"damage": 17.0,
				"cooldown": 0.36,
				"range": 84.0,
				"arc_dot": 0.34,
				"trail_width": 3.0,
				"visual_style": "long_sword",
				"attack_style": "thrust",
				"visual_time": 0.22,
				"windup_time": 0.07,
				"active_time": 0.1,
				"recover_time": 0.1,
				"cancel_after": 0.15,
				"swing_tone": 620.0,
				"thrust_extra": 68.0,
				"thrust_width": 11.0,
				"tip_bonus": 0.5,
				"role": "安全距离",
				"stat_line": "伤害 17 / 长距离窄刺 / 尖端更痛",
				"description": "最长距离，尖端命中更痛，但横向容错低。"
			}
		"axe":
			return {
				"id": "axe",
				"display_name": "战斧",
				"kind": "weapon",
				"damage": 34.0,
				"cooldown": 0.72,
				"range": 60.0,
				"arc_dot": -0.16,
				"trail_width": 6.0,
				"visual_style": "saber",
				"attack_style": "heavy_cleave",
				"visual_time": 0.46,
				"windup_time": 0.18,
				"active_time": 0.24,
				"recover_time": 0.22,
				"cancel_after": 0.36,
				"swing_tone": 105.0,
				"cleave_extra": 30.0,
				"cleave_dot": -0.42,
				"cleave_multiplier": 1.5,
				"knockback": 68.0,
				"role": "慢速爆发",
				"stat_line": "伤害 34 / 慢速大扇面 / 强击退",
				"description": "最慢但最重，适合抓 Boss 硬直和清近身怪。"
			}
		"saber":
			return {
				"id": "saber",
				"display_name": "朴刀",
				"kind": "weapon",
				"damage": 22.0,
				"cooldown": 0.48,
				"range": 62.0,
				"arc_dot": -0.08,
				"trail_width": 5.0,
				"visual_style": "saber",
				"attack_style": "heavy_cleave",
				"visual_time": 0.34,
				"windup_time": 0.11,
				"active_time": 0.16,
				"recover_time": 0.12,
				"cancel_after": 0.22,
				"swing_tone": 150.0,
				"cleave_extra": 28.0,
				"cleave_dot": -0.58,
				"cleave_multiplier": 1.12,
				"knockback": 34.0,
				"role": "范围清怪",
				"stat_line": "伤害 22 / F7+10+7 / 取消F13",
				"description": "扇面最宽，适合扫小怪，但单体爆发不如战斧。"
			}
		"dagger":
			return {
				"id": "dagger",
				"display_name": "短匕首",
				"kind": "weapon",
				"damage": 9.0,
				"cooldown": 0.14,
				"range": 30.0,
				"arc_dot": 0.32,
				"trail_width": 4.0,
				"visual_style": "dagger",
				"attack_style": "double_stab",
				"visual_time": 0.12,
				"windup_time": 0.035,
				"active_time": 0.05,
				"recover_time": 0.035,
				"cancel_after": 0.055,
				"swing_tone": 920.0,
				"dagger_extra": 16.0,
				"dagger_width": 9.0,
				"dagger_multiplier": 0.85,
				"cooldown_refund": 0.28,
				"role": "贴脸快攻",
				"stat_line": "伤害 9x2 / 极快贴脸 / 命中返还",
				"description": "贴脸连续刺，命中会缩短冷却，失误时很危险。"
			}
		"long_sword":
			return {
				"id": "long_sword",
				"display_name": "长剑",
				"kind": "weapon",
				"damage": 17.0,
				"cooldown": 0.26,
				"range": 52.0,
				"arc_dot": 0.06,
				"trail_width": 3.5,
				"visual_style": "long_sword",
				"attack_style": "thrust",
				"visual_time": 0.18,
				"windup_time": 0.055,
				"active_time": 0.08,
				"recover_time": 0.07,
				"cancel_after": 0.105,
				"swing_tone": 540.0,
				"thrust_extra": 42.0,
				"thrust_width": 19.0,
				"tip_bonus": 0.18,
				"role": "稳定中距",
				"stat_line": "伤害 17 / F3+5+4 / 取消F6",
				"description": "比普通剑更长，突刺宽度适中，稳定打 Boss。"
			}
		_:
			return {
				"id": "basic_sword",
				"display_name": "普通剑",
				"kind": "weapon",
				"damage": 15.0,
				"cooldown": 0.25,
				"range": 46.0,
				"arc_dot": 0.1,
				"trail_width": 3.0,
				"visual_style": "normal",
				"attack_style": "arc_slash",
				"visual_time": 0.2,
				"windup_time": 0.06,
				"active_time": 0.08,
				"recover_time": 0.07,
				"cancel_after": 0.115,
				"swing_tone": 420.0,
				"slash_angle": 0.86,
				"role": "均衡上手",
				"stat_line": "伤害 15 / 稳定弧砍 / 容错最高",
				"description": "出手、范围、容错都均衡，适合作为对照组。"
			}

static func get_reward_weapons() -> Array[Dictionary]:
	return [
		get_weapon("dagger"),
		get_weapon("spear"),
		get_weapon("axe")
	]

static func get_passive(item_id: String) -> Dictionary:
	match item_id:
		"iron_heart":
			return {
				"id": "iron_heart",
				"display_name": "铁心",
				"kind": "passive",
				"role": "生存",
				"stat_line": "最大 HP +20 / 立即回复 20",
				"description": "最大 HP +20，并立即回复 20 HP。"
			}
		"swift_boots":
			return {
				"id": "swift_boots",
				"display_name": "轻羽靴",
				"kind": "passive",
				"role": "机动",
				"stat_line": "闪避 CD -15%",
				"description": "闪避冷却降低 15%。"
			}
		"whetstone":
			return {
				"id": "whetstone",
				"display_name": "磨刀石",
				"kind": "passive",
				"role": "输出",
				"stat_line": "当前武器伤害 +3",
				"description": "当前武器伤害 +3。"
			}
		"vampire_ring":
			return {
				"id": "vampire_ring",
				"display_name": "吸血戒",
				"kind": "passive",
				"role": "续航",
				"stat_line": "击杀回复 3 HP",
				"description": "击杀敌人时回复 3 HP。"
			}
		"keen_charm":
			return {
				"id": "keen_charm",
				"display_name": "锐眼护符",
				"kind": "passive",
				"role": "爆发",
				"stat_line": "暴击率 +12%",
				"description": "暴击率 +12%。"
			}
		"stone_ward":
			return {
				"id": "stone_ward",
				"display_name": "石肤符",
				"kind": "passive",
				"role": "防御",
				"stat_line": "受伤 -15%",
				"description": "受到的伤害降低 15%。"
			}
		"wind_feather":
			return {
				"id": "wind_feather",
				"display_name": "风羽",
				"kind": "passive",
				"role": "走位",
				"stat_line": "移动速度 +18",
				"description": "移动速度 +18。"
			}
		_:
			return {
				"id": "campfire",
				"display_name": "营火",
				"kind": "heal",
				"role": "回复",
				"stat_line": "回复 35 HP",
				"description": "回复 35 HP。"
			}

static func get_support_rewards() -> Array[Dictionary]:
	return [
		get_passive("campfire"),
		get_passive("iron_heart"),
		get_passive("swift_boots"),
		get_passive("whetstone"),
		get_passive("vampire_ring")
	]

static func get_item_color(item_id: String) -> Color:
	match item_id:
		"iron_heart", "campfire":
			return Color(1.0, 0.22, 0.16, 1.0)
		"swift_boots", "wind_feather":
			return Color(0.32, 0.78, 1.0, 1.0)
		"whetstone", "stone_ward":
			return Color(0.9, 0.9, 0.78, 1.0)
		"vampire_ring":
			return Color(0.82, 0.05, 0.2, 1.0)
		"keen_charm":
			return Color(1.0, 0.86, 0.22, 1.0)
		"axe":
			return Color(0.9, 0.36, 0.14, 1.0)
		"spear":
			return Color(0.72, 0.92, 1.0, 1.0)
		_:
			return get_weapon_color(item_id)

static func get_item_shape(item_id: String) -> String:
	match item_id:
		"campfire":
			return "heart"
		"iron_heart":
			return "heart"
		"swift_boots", "wind_feather":
			return "boots"
		"whetstone", "stone_ward", "keen_charm", "vampire_ring":
			return "diamond"
		_:
			return get_weapon_shape(item_id)

static func get_weapon_color(weapon_id: String) -> Color:
	match weapon_id:
		"saber":
			return Color(0.95, 0.62, 0.22, 1.0)
		"dagger":
			return Color(0.42, 0.9, 0.72, 1.0)
		"long_sword":
			return Color(0.66, 0.88, 1.0, 1.0)
		"spear":
			return Color(0.72, 0.92, 1.0, 1.0)
		"axe":
			return Color(0.9, 0.36, 0.14, 1.0)
		_:
			return Color(0.86, 0.92, 0.96, 1.0)

static func get_weapon_shape(weapon_id: String) -> String:
	match weapon_id:
		"saber":
			return "saber"
		"dagger":
			return "dagger"
		"spear":
			return "spear"
		"axe":
			return "axe"
		_:
			return "sword"
