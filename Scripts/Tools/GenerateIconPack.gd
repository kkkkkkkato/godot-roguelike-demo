extends SceneTree

const SIZE := 64

func _init() -> void:
	_generate_status_icons()
	_generate_card_frames()
	_generate_reaction_icons()
	_generate_ui_assets()
	print("Generated V0.4 icon pack.")
	quit()

func _generate_status_icons() -> void:
	_save_icon("res://Assets/Generated/Status/fire.png", Color(1.0, 0.22, 0.05), "flame")
	_save_icon("res://Assets/Generated/Status/poison.png", Color(0.35, 1.0, 0.18), "bubbles")
	_save_icon("res://Assets/Generated/Status/cold.png", Color(0.48, 0.86, 1.0), "crystal")
	_save_icon("res://Assets/Generated/Status/ice.png", Color(0.45, 0.86, 1.0), "crystal")
	_save_icon("res://Assets/Generated/Status/lightning.png", Color(1.0, 0.92, 0.12), "bolt")
	_save_icon("res://Assets/Generated/Status/bleed.png", Color(1.0, 0.04, 0.06), "drop")
	_save_icon("res://Assets/Generated/Status/vulnerable.png", Color(1.0, 0.72, 0.16), "crack")
	_save_icon("res://Assets/Generated/Status/stagger.png", Color(1.0, 0.82, 0.22), "burst")
	_save_icon("res://Assets/Generated/Status/stun.png", Color(1.0, 0.86, 0.2), "stars")
	_save_icon("res://Assets/Generated/Status/paralysis.png", Color(0.92, 0.95, 0.2), "ringbolt")
	_save_icon("res://Assets/Generated/Status/frozen.png", Color(0.7, 0.96, 1.0), "snow")
	_save_icon("res://Assets/Generated/Status/boiling.png", Color(1.0, 0.18, 0.08), "steam")
	_save_icon("res://Assets/Generated/Status/burning_weapon.png", Color(1.0, 0.32, 0.05), "sword")
	_save_icon("res://Assets/Generated/Status/corrosive_flare.png", Color(0.95, 0.08, 0.62), "explosion")
	_save_icon("res://Assets/Generated/Status/plasma_scorch.png", Color(0.32, 0.68, 1.0), "arc")
	_save_icon("res://Assets/Generated/Status/winter_plague.png", Color(0.35, 1.0, 0.62), "pool")
	_save_icon("res://Assets/Generated/Status/bone_rend.png", Color(1.0, 0.04, 0.05), "slash")
	_save_icon("res://Assets/Generated/Status/magnetic_collapse.png", Color(0.72, 0.35, 1.0), "gravity")
	_save_icon("res://Assets/Generated/Status/boiling_blood.png", Color(1.0, 0.12, 0.04), "steam")
	_save_icon("res://Assets/Generated/Status/shield_guard.png", Color(0.76, 0.78, 0.8), "shield")
	_save_icon("res://Assets/Generated/Status/execution.png", Color(1.0, 0.78, 0.18), "xmark")

func _generate_card_frames() -> void:
	_save_frame("res://Assets/Generated/Card/rarity_white.png", Color(0.82, 0.86, 0.9))
	_save_frame("res://Assets/Generated/Card/rarity_green.png", Color(0.35, 1.0, 0.55))
	_save_frame("res://Assets/Generated/Card/rarity_yellow.png", Color(1.0, 0.82, 0.22))
	_save_frame("res://Assets/Generated/Card/rarity_blue.png", Color(0.35, 0.72, 1.0))
	_save_frame("res://Assets/Generated/Card/rarity_red.png", Color(1.0, 0.25, 0.22))

func _generate_reaction_icons() -> void:
	_save_dual_icon("res://Assets/Generated/Reaction/corrosive_flare.png", Color(0.75, 0.1, 0.9), Color(1.0, 0.24, 0.05), "explosion")
	_save_dual_icon("res://Assets/Generated/Reaction/absolute_zero_spark.png", Color(0.45, 0.9, 1.0), Color(1.0, 0.95, 0.16), "shatter")
	_save_dual_icon("res://Assets/Generated/Reaction/magnetic_collapse.png", Color(0.5, 0.18, 1.0), Color(0.95, 0.7, 1.0), "gravity")
	_save_dual_icon("res://Assets/Generated/Reaction/plasma_scorch.png", Color(0.25, 0.65, 1.0), Color(1.0, 0.18, 0.08), "arc")
	_save_dual_icon("res://Assets/Generated/Reaction/bone_rend.png", Color(1.0, 0.05, 0.06), Color(1.0, 0.72, 0.22), "slash")
	_save_dual_icon("res://Assets/Generated/Reaction/winter_plague.png", Color(0.35, 1.0, 0.45), Color(0.55, 0.9, 1.0), "pool")
	_save_dual_icon("res://Assets/Generated/Reaction/boiling_blood.png", Color(1.0, 0.06, 0.06), Color(1.0, 0.42, 0.05), "steam")

func _generate_ui_assets() -> void:
	_save_segment_bar("res://Assets/Generated/UI/boss_hp_bar_preview.png", 520, 74, 32, 2, Color(0.86, 0.05, 0.04), 0.78)
	_save_segment_bar("res://Assets/Generated/UI/boss_poise_bar_preview.png", 380, 34, 12, 1, Color(1.0, 0.68, 0.12), 0.58)
	_save_segment_bar("res://Assets/Generated/UI/player_hp_bar_preview.png", 286, 32, 20, 1, Color(0.86, 0.05, 0.04), 0.86)
	_save_segment_bar("res://Assets/Generated/UI/player_heat_bar_preview.png", 240, 22, 12, 1, Color(1.0, 0.48, 0.08), 0.72)
	_save_segment_bar("res://Assets/Generated/UI/enemy_hp_bar_preview.png", 92, 18, 8, 1, Color(0.84, 0.05, 0.04), 0.65)

func _save_icon(path: String, main_color: Color, motif: String) -> void:
	var image := _base_status_panel(main_color)
	_draw_motif(image, motif, Color(1, 1, 1, 0.95), main_color.darkened(0.55))
	_save_png(image, path)

func _save_dual_icon(path: String, first_color: Color, second_color: Color, motif: String) -> void:
	var image := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	for y in range(SIZE):
		for x in range(SIZE):
			var p := Vector2(x, y)
			var distance := p.distance_to(Vector2(31.5, 31.5))
			if distance <= 28.0:
				var t := clampf(float(x + y) / float((SIZE - 1) * 2), 0.0, 1.0)
				var color := first_color.lerp(second_color, t)
				color.a = 0.96
				image.set_pixel(x, y, color)
	_draw_motif(image, motif, Color(1, 1, 1, 0.95), Color(0.05, 0.04, 0.08, 0.75))
	_save_png(image, path)

func _save_frame(path: String, color: Color) -> void:
	var image := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.06, 0.07, 0.085, 0.96))
	for y in range(SIZE):
		for x in range(SIZE):
			var border := x < 5 or y < 5 or x >= SIZE - 5 or y >= SIZE - 5
			var inner_border := x < 9 or y < 9 or x >= SIZE - 9 or y >= SIZE - 9
			if border:
				image.set_pixel(x, y, color)
			elif inner_border:
				image.set_pixel(x, y, color.darkened(0.45))
			elif (x + y) % 9 == 0:
				image.set_pixel(x, y, Color(color.r * 0.28, color.g * 0.28, color.b * 0.28, 0.58))
	_save_png(image, path)

func _base_disc(main_color: Color) -> Image:
	var image := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	var center := Vector2(31.5, 31.5)
	for y in range(SIZE):
		for x in range(SIZE):
			var distance := Vector2(x, y).distance_to(center)
			if distance <= 28.0:
				var rim := smoothstep(28.0, 20.0, distance)
				var color := main_color.lerp(Color(1, 1, 1, 1), 0.12 * rim)
				color.a = 0.96
				if distance > 24.0:
					color = main_color.darkened(0.45)
					color.a = 0.95
				image.set_pixel(x, y, color)
	return image

func _base_status_panel(main_color: Color) -> Image:
	var image := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	_fill_rect(image, Rect2i(0, 0, SIZE, SIZE), Color(0, 0, 0, 1))
	_fill_rect(image, Rect2i(4, 4, SIZE - 8, SIZE - 8), Color(0.055, 0.06, 0.065, 1))
	_fill_rect(image, Rect2i(8, 8, SIZE - 16, SIZE - 16), main_color.darkened(0.42))
	for y in range(10, SIZE - 10):
		for x in range(10, SIZE - 10):
			if (x + y) % 7 == 0:
				image.set_pixel(x, y, Color(main_color.r * 0.24, main_color.g * 0.24, main_color.b * 0.24, 0.85))
	_fill_rect(image, Rect2i(7, 7, SIZE - 14, 3), main_color.lightened(0.28))
	_fill_rect(image, Rect2i(7, SIZE - 10, SIZE - 14, 3), main_color.darkened(0.55))
	_fill_rect(image, Rect2i(7, 7, 3, SIZE - 14), main_color.lightened(0.12))
	_fill_rect(image, Rect2i(SIZE - 10, 7, 3, SIZE - 14), main_color.darkened(0.6))
	return image

func _draw_motif(image: Image, motif: String, color: Color, shadow: Color) -> void:
	match motif:
		"flame":
			_fill_ellipse(image, Vector2(32, 36), Vector2(10, 15), shadow)
			_fill_ellipse(image, Vector2(32, 32), Vector2(8, 16), color)
			_fill_triangle(image, Vector2(32, 10), Vector2(19, 38), Vector2(42, 38), color)
		"bubbles":
			for circle in [Vector3(24, 36, 8), Vector3(38, 32, 7), Vector3(32, 22, 5)]:
				_draw_circle_outline(image, Vector2(circle.x, circle.y), circle.z, color)
		"crystal":
			_fill_diamond(image, Vector2(32, 31), Vector2(11, 22), color)
			_draw_line(image, Vector2(32, 10), Vector2(32, 52), shadow, 2)
		"bolt", "ringbolt":
			if motif == "ringbolt":
				_draw_circle_outline(image, Vector2(32, 32), 20, color)
			_fill_polygon(image, [Vector2(35, 8), Vector2(20, 34), Vector2(32, 32), Vector2(27, 56), Vector2(46, 26), Vector2(34, 28)], color)
		"drop":
			_fill_ellipse(image, Vector2(32, 39), Vector2(10, 13), color)
			_fill_triangle(image, Vector2(32, 13), Vector2(21, 38), Vector2(43, 38), color)
		"crack":
			_draw_line(image, Vector2(33, 9), Vector2(27, 26), color, 4)
			_draw_line(image, Vector2(27, 26), Vector2(38, 34), color, 4)
			_draw_line(image, Vector2(38, 34), Vector2(27, 55), color, 4)
			_draw_line(image, Vector2(28, 27), Vector2(17, 34), color, 3)
		"burst":
			for index in range(10):
				var angle := TAU * float(index) / 10.0
				_draw_line(image, Vector2(32, 32), Vector2(32, 32) + Vector2.RIGHT.rotated(angle) * 23.0, color, 3)
		"snow":
			for index in range(6):
				var angle := TAU * float(index) / 6.0
				_draw_line(image, Vector2(32, 32), Vector2(32, 32) + Vector2.RIGHT.rotated(angle) * 21.0, color, 2)
		"steam":
			for x in [24, 32, 40]:
				_draw_wavy_line(image, float(x), color)
		"stars":
			for point in [Vector2(22, 23), Vector2(37, 19), Vector2(42, 36)]:
				_fill_diamond(image, point, Vector2(5, 5), color)
		"explosion":
			for index in range(12):
				var angle := TAU * float(index) / 12.0
				_fill_triangle(image, Vector2(32, 32), Vector2(32, 32) + Vector2.RIGHT.rotated(angle - 0.12) * 13.0, Vector2(32, 32) + Vector2.RIGHT.rotated(angle) * 26.0, color)
		"shatter":
			for index in range(7):
				var angle := TAU * float(index) / 7.0
				_fill_triangle(image, Vector2(32, 32), Vector2(32, 32) + Vector2.RIGHT.rotated(angle - 0.18) * 9.0, Vector2(32, 32) + Vector2.RIGHT.rotated(angle) * 25.0, color)
		"gravity":
			for radius in [9, 16, 23]:
				_draw_circle_outline(image, Vector2(32, 32), radius, color)
		"arc":
			_draw_line(image, Vector2(14, 39), Vector2(27, 23), color, 4)
			_draw_line(image, Vector2(27, 23), Vector2(39, 40), color, 4)
			_draw_line(image, Vector2(39, 40), Vector2(51, 21), color, 4)
		"slash":
			_draw_line(image, Vector2(16, 48), Vector2(49, 15), color, 6)
			_draw_line(image, Vector2(20, 18), Vector2(45, 46), shadow, 3)
		"pool":
			_fill_ellipse(image, Vector2(32, 38), Vector2(20, 9), color)
			_draw_circle_outline(image, Vector2(27, 28), 7, shadow)
		"shield":
			_fill_polygon(image, [Vector2(32, 10), Vector2(49, 17), Vector2(45, 43), Vector2(32, 55), Vector2(19, 43), Vector2(15, 17)], color)
			_draw_line(image, Vector2(32, 13), Vector2(32, 51), shadow, 2)
			_draw_line(image, Vector2(20, 28), Vector2(44, 42), shadow, 2)
		"sword":
			_draw_line(image, Vector2(18, 48), Vector2(45, 15), color, 6)
			_draw_line(image, Vector2(23, 43), Vector2(14, 35), shadow, 4)
			_fill_triangle(image, Vector2(45, 15), Vector2(39, 18), Vector2(43, 23), color)
		"xmark":
			_draw_line(image, Vector2(18, 18), Vector2(46, 46), color, 6)
			_draw_line(image, Vector2(46, 18), Vector2(18, 46), color, 6)
			_draw_line(image, Vector2(18, 18), Vector2(46, 46), shadow, 2)

func _fill_triangle(image: Image, a: Vector2, b: Vector2, c: Vector2, color: Color) -> void:
	var min_x: int = int(max(0.0, floor(min(min(a.x, b.x), c.x))))
	var max_x: int = int(min(float(SIZE - 1), ceil(max(max(a.x, b.x), c.x))))
	var min_y: int = int(max(0.0, floor(min(min(a.y, b.y), c.y))))
	var max_y: int = int(min(float(SIZE - 1), ceil(max(max(a.y, b.y), c.y))))
	for y in range(min_y, max_y + 1):
		for x in range(min_x, max_x + 1):
			var p := Vector2(x + 0.5, y + 0.5)
			if _point_in_triangle(p, a, b, c):
				_blend_pixel(image, x, y, color)

func _fill_rect(image: Image, rect: Rect2i, color: Color) -> void:
	var image_size := image.get_size()
	var start_x: int = clampi(rect.position.x, 0, image_size.x)
	var start_y: int = clampi(rect.position.y, 0, image_size.y)
	var end_x: int = clampi(rect.position.x + rect.size.x, 0, image_size.x)
	var end_y: int = clampi(rect.position.y + rect.size.y, 0, image_size.y)
	for y in range(start_y, end_y):
		for x in range(start_x, end_x):
			image.set_pixel(x, y, color)

func _fill_polygon(image: Image, points: Array[Vector2], color: Color) -> void:
	for index in range(1, points.size() - 1):
		_fill_triangle(image, points[0], points[index], points[index + 1], color)

func _fill_diamond(image: Image, center: Vector2, radius: Vector2, color: Color) -> void:
	_fill_polygon(image, [center + Vector2(0, -radius.y), center + Vector2(radius.x, 0), center + Vector2(0, radius.y), center + Vector2(-radius.x, 0)], color)

func _fill_ellipse(image: Image, center: Vector2, radius: Vector2, color: Color) -> void:
	for y in range(max(0, int(center.y - radius.y)), min(SIZE, int(center.y + radius.y) + 1)):
		for x in range(max(0, int(center.x - radius.x)), min(SIZE, int(center.x + radius.x) + 1)):
			var normalized := Vector2((float(x) - center.x) / radius.x, (float(y) - center.y) / radius.y)
			if normalized.length() <= 1.0:
				_blend_pixel(image, x, y, color)

func _draw_circle_outline(image: Image, center: Vector2, radius: float, color: Color) -> void:
	for index in range(96):
		var angle := TAU * float(index) / 96.0
		var p := center + Vector2.RIGHT.rotated(angle) * radius
		_stamp(image, p, color, 2)

func _draw_line(image: Image, from_point: Vector2, to_point: Vector2, color: Color, width: int = 1) -> void:
	var steps := int(max(from_point.distance_to(to_point), 1.0))
	for step in range(steps + 1):
		var p := from_point.lerp(to_point, float(step) / float(steps))
		_stamp(image, p, color, width)

func _draw_wavy_line(image: Image, base_x: float, color: Color) -> void:
	var last := Vector2(base_x, 48)
	for step in range(1, 24):
		var y := 48.0 - float(step) * 1.5
		var x := base_x + sin(float(step) * 0.7) * 5.0
		var next := Vector2(x, y)
		_draw_line(image, last, next, color, 2)
		last = next

func _stamp(image: Image, point: Vector2, color: Color, width: int) -> void:
	for y in range(int(point.y) - width, int(point.y) + width + 1):
		for x in range(int(point.x) - width, int(point.x) + width + 1):
			if x >= 0 and y >= 0 and x < SIZE and y < SIZE and Vector2(x, y).distance_to(point) <= width:
				_blend_pixel(image, x, y, color)

func _blend_pixel(image: Image, x: int, y: int, color: Color) -> void:
	var old := image.get_pixel(x, y)
	var alpha: float = color.a
	var blended := old.lerp(Color(color.r, color.g, color.b, 1.0), alpha)
	blended.a = max(old.a, alpha)
	image.set_pixel(x, y, blended)

func _point_in_triangle(p: Vector2, a: Vector2, b: Vector2, c: Vector2) -> bool:
	var area: float = abs((b.x - a.x) * (c.y - a.y) - (c.x - a.x) * (b.y - a.y))
	var area1: float = abs((a.x - p.x) * (b.y - p.y) - (b.x - p.x) * (a.y - p.y))
	var area2: float = abs((b.x - p.x) * (c.y - p.y) - (c.x - p.x) * (b.y - p.y))
	var area3: float = abs((c.x - p.x) * (a.y - p.y) - (a.x - p.x) * (c.y - p.y))
	return abs(area - (area1 + area2 + area3)) < 0.5

func _save_segment_bar(path: String, width: int, height: int, segments: int, rows: int, fill_color: Color, fill_ratio: float) -> void:
	var image := Image.create(width, height, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	_fill_rect(image, Rect2i(0, 0, width, height), Color(0, 0, 0, 1))
	_fill_rect(image, Rect2i(4, 4, width - 8, height - 8), Color(0.035, 0.04, 0.045, 1))
	var area := Rect2i(8, 8, width - 16, height - 16)
	var columns: int = maxi(ceili(float(segments) / float(rows)), 1)
	var gap := 3
	var cell_width: int = maxi(int((float(area.size.x) - float(gap * (columns - 1))) / float(columns)), 1)
	var cell_height: int = maxi(int((float(area.size.y) - float(gap * (rows - 1))) / float(rows)), 1)
	var filled: int = int(ceil(clampf(fill_ratio, 0.0, 1.0) * float(segments)))
	for index in range(segments):
		var row := index / columns
		var column := index % columns
		var cell := Rect2i(
			area.position.x + column * (cell_width + gap),
			area.position.y + row * (cell_height + gap),
			cell_width,
			cell_height
		)
		var active := index < filled
		_fill_rect(image, cell, Color(0.26, 0.27, 0.28, 1))
		var inner := Rect2i(cell.position.x + 2, cell.position.y + 2, cell.size.x - 4, cell.size.y - 4)
		if active:
			_fill_rect(image, inner, fill_color)
			_fill_rect(image, Rect2i(inner.position.x + 1, inner.position.y + 1, inner.size.x - 2, maxi(int(float(inner.size.y) * 0.38), 1)), fill_color.lightened(0.28))
			_fill_rect(image, Rect2i(inner.position.x + 1, inner.end.y - maxi(int(float(inner.size.y) * 0.28), 1), inner.size.x - 2, maxi(int(float(inner.size.y) * 0.24), 1)), fill_color.darkened(0.34))
		else:
			_fill_rect(image, inner, Color(0.055, 0.06, 0.065, 1))
	_save_png(image, path)

func _save_png(image: Image, path: String) -> void:
	var absolute_path := ProjectSettings.globalize_path(path)
	DirAccess.make_dir_recursive_absolute(absolute_path.get_base_dir())
	var error := image.save_png(absolute_path)
	if error != OK:
		push_error("Failed to save %s: %s" % [path, error])
