extends Node3D

const ItemDefinition = preload("res://scripts/data/item_definition.gd")
const Config = preload("res://scripts/data/match_config.gd")
const CasinoTable = preload("res://scripts/match/casino_table.gd")
const Items = preload("res://scripts/rules/item_rules.gd")
const ItemPerformance = preload("res://scripts/match/item_performance.gd")
const OPPONENT_TEXTURES: Array[Texture2D] = [
	preload("res://assets/sprites/characters/workshop-worker-v1.png"),
	preload("res://assets/sprites/characters/workshop-foreman-v1.png"),
	preload("res://assets/sprites/characters/workshop-mechanic-v1.png"),
	preload("res://assets/sprites/characters/workshop-bookkeeper-v1.png"),
]
enum PortraitMood { CALM, ANGRY, THINKING, WICKED, HURT, HEALED }
const OPPONENT_EXPRESSIONS := [
	[
		preload("res://assets/sprites/characters/expressions/worker_angry.png"),
		preload("res://assets/sprites/characters/expressions/worker_thinking.png"),
		preload("res://assets/sprites/characters/expressions/worker_wicked.png"),
		preload("res://assets/sprites/characters/expressions/worker_hurt.png"),
		preload("res://assets/sprites/characters/expressions/worker_healed.png"),
	],
	[
		preload("res://assets/sprites/characters/expressions/foreman_angry.png"),
		preload("res://assets/sprites/characters/expressions/foreman_thinking.png"),
		preload("res://assets/sprites/characters/expressions/foreman_wicked.png"),
		preload("res://assets/sprites/characters/expressions/foreman_hurt.png"),
		preload("res://assets/sprites/characters/expressions/foreman_healed.png"),
	],
	[
		preload("res://assets/sprites/characters/expressions/mechanic_angry.png"),
		preload("res://assets/sprites/characters/expressions/mechanic_thinking.png"),
		preload("res://assets/sprites/characters/expressions/mechanic_wicked.png"),
		preload("res://assets/sprites/characters/expressions/mechanic_hurt.png"),
		preload("res://assets/sprites/characters/expressions/mechanic_healed.png"),
	],
	[
		preload("res://assets/sprites/characters/expressions/bookkeeper_angry.png"),
		preload("res://assets/sprites/characters/expressions/bookkeeper_thinking.png"),
		preload("res://assets/sprites/characters/expressions/bookkeeper_wicked.png"),
		preload("res://assets/sprites/characters/expressions/bookkeeper_hurt.png"),
		preload("res://assets/sprites/characters/expressions/bookkeeper_healed.png"),
	],
]
const TIMED_TEXTURE = preload("res://assets/sprites/bombs/timed-sphere.png")
const CHANCE_TEXTURE = preload("res://assets/sprites/bombs/chance-sphere.png")
const COUNTER_ART = preload("res://assets/ui/table_controls/counter.png")
const TURN_BUTTON = preload("res://assets/ui/table_controls/turn_button.png")
const TURN_BUTTON_DOWN = preload("res://assets/ui/table_controls/turn_button_pressed.png")
const PRESS_HAND = preload("res://assets/sprites/hands/right_pinch.png")
const BLAST_ART := [
	[preload("res://assets/sprites/bombs/blast/normal_0.png"),
		preload("res://assets/sprites/bombs/blast/normal_1.png"),
		preload("res://assets/sprites/bombs/blast/normal_2.png")],
	[preload("res://assets/sprites/bombs/blast/double_0.png"),
		preload("res://assets/sprites/bombs/blast/double_1.png"),
		preload("res://assets/sprites/bombs/blast/double_2.png")],
	[preload("res://assets/sprites/bombs/blast/heal_0.png"),
		preload("res://assets/sprites/bombs/blast/heal_1.png"),
		preload("res://assets/sprites/bombs/blast/heal_2.png")],
]
const SEAT_COLORS: Array[Color] = [
	Color("#63d7c2"), Color("#e3956c"), Color("#d9bb76"), Color("#9ca7e0"),
]
const SEATS: Array[Vector3] = [
	Vector3(0, 0, 3.15), Vector3(-3.66, 0, -0.68),
	Vector3(0, 0, -3.15), Vector3(3.66, 0, -0.68),
]
const PLAYER_CELLS: Array[Vector2] = [
	Vector2(1.19, 1.42), Vector2(1.72, 1.38), Vector2(1.45, 2.10), Vector2(2.14, 2.14),
]
const SIDE_NEAR_CELLS: Array[Vector2] = [
	Vector2(2.03, 0.47), Vector2(2.37, 1.11), Vector2(3.06, 0.94), Vector2(3.05, 1.65),
]
const SIDE_FAR_CELLS: Array[Vector2] = [
	Vector2(1.78, -0.71), Vector2(2.37, -1.18), Vector2(3.10, -0.81), Vector2(2.98, -1.59),
]
const FAR_CELLS: Array[Vector2] = [
	Vector2(0.73, -1.50), Vector2(1.55, -1.52), Vector2(1.24, -2.11), Vector2(2.16, -2.16),
]
const SPECIAL_POINTS: Array[Vector2] = [
	Vector2(0, 2.21), Vector2(-3.10, 0.08), Vector2(0, -2.21), Vector2(3.10, 0.08),
]
const TURN_POINTS: Array[Vector2] = [
	Vector2(0.62, 2.24), Vector2(-2.75, -0.12), Vector2(-0.40, -2.22), Vector2(2.75, -0.12),
]
const CELL_SIZE := Vector2(0.48, 0.47)
const SLOT_ART = preload("res://assets/ui/workshop/slot.png")
const OCCUPIED_ART = preload("res://assets/ui/workshop/occupied.png")
const HIGHLIGHT_ART = preload("res://assets/ui/workshop/highlight.png")
const SPECIAL_ART = preload("res://assets/ui/workshop/special.png")
const UNAVAILABLE_ART = preload("res://assets/ui/workshop/unavailable.png")
const CELL_PLANE := CasinoTable.SURFACE_Y
const EMPTY_DEPTH := -0.095
const LOWERED_DEPTH := -0.55
const DISK_TOP := 1.16
const DISK_RADIUS := 1.19
const DISK_RIM_RADIUS := DISK_RADIUS + 0.064
const DOCK_RADIUS := 0.84
const RAIL_WIDTH := 0.24
const RAIL_START := 0.53
const BOMB_HEIGHT := DISK_TOP + 0.29
const DISK_CENTER := Vector3(0, 0, -0.13)
const SEAT_ANGLE := TAU / 4.0
const ITEM_WIDTH := 0.34
const ITEM_SETBACK: float = 0.035
const SELECTED_LIFT := 0.057
const HOVER_LIFT := 0.027
const SLOT_SELECTED := Color("#ffcd78")
const ACTIVE_TOOL_OUTLINE := Color("#70e6e6")
const GLOVE_TARGET := Color("#a8e2c2")
const GLOVE_LOCK := Color("#ffaf6c")
const SLOT_COUNT: int = 8
@onready var _camera: Camera3D = $PlayerEye/Camera3D
@onready var _base_fov: float = _camera.fov
@onready var _pendant: SpotLight3D = $Workshop/Lamp/PendantLight
@onready var _pendant_beam: MeshInstance3D = $Workshop/Lamp/PendantLight/Beam

var seat_avatars: Array = []
var _portraits: Dictionary[int, Sprite3D] = {}
var _guest_shadows: Dictionary[int, Sprite3D] = {}
var _seat_vitals: Dictionary[int, Label3D] = {}
var _health_caps: Dictionary[int, int] = {}
var _seat_roles: Dictionary[int, String] = {}
var _health_labels: Dictionary[int, Label3D] = {}
var _tokens: Array[Array] = []
var _cells: Array[Array] = []
var _pistons: Array[Array] = []
var _shown_items: Array[Array] = []
var _slot_skins: Array[Array] = []
var _slot_outlines: Array[Array] = []
var _slot_corner_art: Texture2D
var _chairs: Dictionary[int, MeshInstance3D] = {}
var _available_slots: Array[Vector2i] = []
var _slot_targets: Array[Vector2i] = []
var _slots_enabled := false
var _preview: Node3D
var _preview_bomb: MeshInstance3D
var _preview_kind: StringName
var _preview_spin: Tween
var _preview_transition: Tween
var _slot_selection := Vector2i(-1, -1)
var _slot_hover := Vector2i(-1, -1)
var _glove_aim := false
var _gift_source := Vector2i(-1, -1)
var _slot_lock := Vector2i(-1, -1)
var _lifts: Dictionary[Vector2i, Tween] = {}
var _inventory_moves: Dictionary[Vector2i, Tween] = {}
var _consumed: Array[Vector2i] = []
var _table := CasinoTable.new()
var _prize_counter := Node3D.new()
var _counter_digits: Label3D
var _counter_time: Label3D
var _seat_dividers := Node3D.new()
var _dock_rail := Node3D.new()
var _turn_buttons: Array[Sprite3D] = []
var _turn_enabled := false
var _button_hovered := false
var _wheel := Node3D.new()
var _carrier := Node3D.new()
var _wheel_seat := 0
var _shadow_texture: ImageTexture
var _label_font := SystemFont.new()
var _bomb: Sprite3D
var _landing: MeshInstance3D
var _direction_mark: Label3D
var _bomb_shadow: Sprite3D
var _spawn_light: OmniLight3D
var _bomb_appearing := false
var _camera_home: Transform3D
var _seat_layout: Array[int] = [0, 1, 2, 3]
var _mode := Config.Mode.TEAM
var _ward_marks: Array[Sprite3D] = []
var _landlord := -1
var _special_slots: Array[Node3D] = []
var _watch_npc := true
var _camera_motion_id := 0
var _camera_frozen := false
var _discard_pending := Vector2i(-1, -1)
var _follow_carrier := false

func freeze_camera(frozen: bool) -> void:
	_camera_frozen = frozen
	_camera_motion_id += 1
	_follow_carrier = false

func seat_display_name(seat: int, names: Array) -> String:
	if seat < names.size():
		return names[seat]
	return "你" if seat == 0 else ["工人", "工头", "机械师"][_seat_layout[seat] - 1]

func configure(mode: Config.Mode) -> void:
	_mode = mode
	match mode:
		Config.Mode.DUEL:
			_seat_layout.assign([0, 2])
		Config.Mode.LANDLORD:
			_seat_layout.assign([0, 1, 3])

func _seat_angle(seat: int) -> float:
	return -_seat_layout[seat] * SEAT_ANGLE

func _stop_radius(seat: int) -> float:
	return [1.87, 2.30, 1.81, 2.30][_seat_layout[seat]]

func _seat_stop(seat: int) -> Vector3:
	return DISK_CENTER + Vector3(0, DISK_TOP + 0.025, _stop_radius(seat)).rotated(Vector3.UP, _seat_angle(seat))

func _ready() -> void:
	_camera_home = _camera.global_transform
	_build_pendant_beam()
	_shadow_texture = _make_shadow()
	_slot_corner_art = _make_slot_corners()
	_label_font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "Noto Sans CJK SC"])
	_table.name = "CasinoTable"
	add_child(_table)
	_table.build()
	for x in [-3.0, 3.0]:
		for z in [-2.0, 2.0]:
			_box(Vector3(0.26, 0.72, 0.26), Vector3(x, 0.36, z), Color("#483c38"))
	for seat in range(_seat_layout.size()):
		var physical := _seat_layout[seat]
		if seat != 0:
			_chairs[seat] = _box(Vector3(1.3, 0.48, 1.02), SEATS[physical] + Vector3.UP * 0.24, Color("#394351"))
			var avatar: int = seat_avatars[seat] if not seat_avatars.is_empty() else physical - 1
			var portrait := _sprite(OPPONENT_TEXTURES[avatar], SEATS[physical] + Vector3.UP * 1.49, 1.66)
			portrait.name = "Opponent%d" % seat
			_portraits[seat] = portrait
			var shadow := _sprite(portrait.texture, portrait.position + Vector3(0, -0.065, -0.12), 1.66)
			shadow.modulate = Color("#172528")
			shadow.hide()
			_guest_shadows[seat] = shadow
			var head := SEATS[physical] + Vector3.UP * 2.61
			_health_labels[seat] = _label(head, 39, Color("#f3e6c7"))
			_seat_vitals[seat] = _label(head - Vector3.UP * 0.19, 29, _seat_color(seat))
		_build_tray(seat)
	_build_seat_dividers()
	_build_wheel()
	_build_turn_buttons()
	_build_prize_counter()
	_landing = MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.224
	ring.outer_radius = 0.25
	ring.rings = 24
	ring.ring_segments = 8
	var brass := StandardMaterial3D.new()
	brass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	brass.albedo_color = Color("#e8b875")
	_landing.mesh = ring
	_landing.material_override = brass
	add_child(_landing)
	_direction_mark = _label(DISK_CENTER + Vector3.UP * (DISK_TOP + 0.066), 55, Color("#f4cb87"))
	_direction_mark.pixel_size = 0.004
	_direction_mark.outline_size = 6
	_direction_mark.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	_direction_mark.rotation_degrees.x = -90.0
	get_viewport().size_changed.connect(_fit_camera)
	_fit_camera()

func _build_prize_counter() -> void:
	_prize_counter.name = "PrizeCounter"
	_prize_counter.position = Vector3(-0.63, CELL_PLANE + 0.16, 1.99)
	_table.add_child(_prize_counter)
	_prize_counter.rotation.x = deg_to_rad(-35.0)
	_prize_counter.scale = Vector3.ONE * 0.81
	var face := _sprite(COUNTER_ART, Vector3.ZERO, 0.80)
	face.reparent(_prize_counter, false)
	face.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	_counter_digits = _counter_label(Vector3(0, 0.093, 0.01), 35, Color("#ffd18b"))
	_counter_time = _counter_label(Vector3(0, -0.087, 0.02), 28, Color("#d7ecae"))
	_prize_counter.hide()

func _counter_label(at: Vector3, size: int, tint: Color) -> Label3D:
	var label := _label(at, size, tint)
	label.reparent(_prize_counter, false)
	label.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	label.pixel_size = 0.0022
	label.outline_size = 4
	label.render_priority = 2
	return label

func show_prize_total(amount: int) -> void:
	_prize_counter.show()
	_counter_digits.text = "%06d" % amount
	_counter_digits.pixel_size = 0.0022 * minf(1.0, 8.0 / _counter_digits.text.length())

func show_action_time(caption: String) -> void:
	_counter_time.text = caption

func hide_prize_counter() -> void:
	_prize_counter.hide()

func leave_shadow(seat: int, pace: float) -> void:
	var portrait := _portraits[seat]
	var shadow := _guest_shadows[seat]
	shadow.show()
	if pace < 0.05:
		portrait.hide()
		return
	var dissolve := create_tween().set_parallel()
	shadow.modulate.a = 0.0
	var rest := portrait.position
	dissolve.tween_property(portrait, "position", rest + Vector3.DOWN * 0.20, 0.32 * pace)
	dissolve.tween_property(portrait, "modulate:a", 0.0, 0.32 * pace)
	dissolve.tween_property(shadow, "modulate:a", 1.0, 0.36 * pace)
	dissolve.chain().tween_callback(func() -> void:
		portrait.hide()
		portrait.position = rest)

func set_expression(seat: int, expression: PortraitMood) -> void:
	if not _portraits.has(seat):
		return
	var physical: int = seat_avatars[seat] if seat < seat_avatars.size() else _seat_layout[seat] - 1
	var portrait := _portraits[seat]
	var texture: Texture2D = OPPONENT_TEXTURES[physical] if expression == PortraitMood.CALM else (
		OPPONENT_EXPRESSIONS[physical][expression - 1])
	portrait.texture = texture
	portrait.pixel_size = 1.66 / float(texture.get_width())
	_guest_shadows[seat].texture = texture
	_guest_shadows[seat].pixel_size = portrait.pixel_size

func return_guests(pace: float) -> void:
	if pace < 0.05:
		return
	var rise := create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	for seat in _portraits:
		set_expression(seat, PortraitMood.CALM)
		var portrait := _portraits[seat]
		var shadow := _guest_shadows[seat]
		var rest := portrait.position.y
		portrait.position.y -= 0.18
		portrait.modulate.a = 0.0
		shadow.modulate.a = 1.0
		shadow.show()
		rise.tween_property(portrait, "position:y", rest, 0.48 * pace)
		rise.tween_property(portrait, "modulate:a", 1.0, 0.48 * pace)
		rise.tween_property(shadow, "modulate:a", 0.0, 0.48 * pace)
		rise.tween_callback(shadow.hide).set_delay(0.48 * pace)
	await rise.finished

func slide_payout(amount: int, pace: float) -> void:
	if pace < 0.05 or amount <= 0:
		return
	var bundle := Node3D.new()
	bundle.position = Vector3(-1.44, CELL_PLANE, -0.73)
	bundle.rotation.y = -0.08
	_table.add_child(bundle)
	var paper := StandardMaterial3D.new()
	paper.albedo_color = Color("#acb297")
	paper.roughness = 0.95
	for index in range(7):
		_table.block(Vector3(0.33, 0.006, 0.18), bundle,
			Vector3(-0.002 * index, 0.006 * index + 0.004, 0), paper)
	_table.block(Vector3(0.082, 0.046, 0.184), bundle, Vector3(0, 0.027, 0), _table.brass)
	var slide := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	slide.tween_property(bundle, "position", Vector3(-0.48, CELL_PLANE, 1.60), 0.64 * pace)
	slide.parallel().tween_property(bundle, "rotation:y", 0.15, 0.64 * pace)
	await slide.finished

func _build_pendant_beam() -> void:
	var direction := -_pendant.global_basis.z
	var table_y := to_global(Vector3.UP * CELL_PLANE).y
	var height := (_pendant.global_position.y - table_y) / -direction.y
	var volume := CylinderMesh.new()
	volume.height = height
	volume.top_radius = 0.33
	volume.bottom_radius = tan(deg_to_rad(_pendant.spot_angle)) * height
	volume.radial_segments = 48
	volume.rings = 0
	volume.cap_top = false
	volume.cap_bottom = false
	_pendant_beam.mesh = volume
	_pendant_beam.rotation_degrees.x = 90.0
	_pendant_beam.position.z = -height * 0.5

func dim_room(pace: float) -> void:
	$Workshop/Lamp/DustInLamplight.hide()
	var lights: Array[Light3D] = [_pendant, $Workshop/WindowFill, $Workshop/WallLampWash,
		$Workshop/WorkshopFittings/CashiersWindow/LedgeLight]
	var dim := create_tween().set_parallel()
	var duration := 0.48 * pace
	for light in lights:
		dim.tween_property(light, "light_energy", 0.0, duration)
	dim.tween_property(_pendant_beam.material_override, "shader_parameter/strength", 0.0, duration)
	var environment: WorldEnvironment = $Workshop/Environment
	environment.environment = environment.environment.duplicate()
	dim.tween_property(environment.environment, "ambient_light_energy", 0.04, duration)
	for seat in _portraits:
		for guest: Sprite3D in [_portraits[seat], _guest_shadows[seat]]:
			dim.tween_property(guest, "modulate:a", 0.0, duration)
		dim.tween_property(_health_labels[seat], "modulate:a", 0.0, duration)
		dim.tween_property(_seat_vitals[seat], "modulate:a", 0.0, duration)
	for seat in _cells.size():
		for index in _cells[seat].size():
			dim.tween_property(_slot_skins[seat][index], "modulate:a", 0.0, duration)
			dim.tween_property(_tokens[seat][index], "modulate:a", 0.0, duration)
	dim.tween_property(_counter_digits, "modulate:a", 0.0, duration)
	await dim.finished
	$Workshop/Lamp/Diffuser.hide()
	hide_prize_counter()
	for row in _cells:
		for cell: Node3D in row:
			cell.hide()

func _build_tray(seat: int) -> void:
	var slots: Array[Sprite3D] = []
	var cells: Array[Node3D] = []
	var pistons: Array[Node3D] = []
	var skins: Array[Sprite3D] = []
	var outlines: Array[Sprite3D] = []
	var shown: Array[StringName] = []
	for index in range(SLOT_COUNT + int(_mode != Config.Mode.DUEL)):
		var point := _cell_center(seat, index)
		var at := Vector3(point.x, CELL_PLANE, point.y)
		var cell := Node3D.new()
		cell.position = at
		_table.add_child(cell)
		cells.append(cell)
		var special := index == SLOT_COUNT
		if special:
			_special_slots.append(cell)
			cell.hide()
		var skin := _sprite(SPECIAL_ART if special else SLOT_ART, Vector3.UP * 0.004, CELL_SIZE.x)
		skin.reparent(cell, false)
		skin.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		skin.rotation_degrees.x = -90
		skin.scale.y = CELL_SIZE.y / CELL_SIZE.x
		skin.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		skins.append(skin)
		var outline := _sprite(_slot_corner_art, Vector3.UP * 0.014, CELL_SIZE.x)
		outline.reparent(cell, false)
		outline.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		outline.rotation_degrees.x = -90
		outline.scale.y = skin.scale.y
		outline.hide()
		outlines.append(outline)
		var piston := Node3D.new()
		piston.position.y = EMPTY_DEPTH
		cell.add_child(piston)
		pistons.append(piston)
		shown.append(&"")
		var token := _sprite(null, _item_position(), ITEM_WIDTH)
		token.reparent(piston, false)
		token.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		token.visible = false
		var shadow := _shadow(Vector3(0, 0.033, -ITEM_SETBACK), 0.39)
		shadow.reparent(piston, false)
		token.visibility_changed.connect(func() -> void: shadow.visible = token.visible)
		shadow.hide()
		slots.append(token)
	_tokens.append(slots)
	_cells.append(cells)
	_slot_skins.append(skins)
	_slot_outlines.append(outlines)
	_pistons.append(pistons)
	_shown_items.append(shown)

func _make_slot_corners() -> Texture2D:
	var art := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	for x in [2, 62]:
		for y in [2, 62]:
			art.fill_rect(Rect2i(x if x == 2 else x - 17, y if y == 2 else y - 3, 17, 3), Color.WHITE)
			art.fill_rect(Rect2i(x if x == 2 else x - 3, y if y == 2 else y - 17, 3, 17), Color.WHITE)
	return ImageTexture.create_from_image(art)

func _cell_center(seat: int, index: int) -> Vector2:
	var physical := _seat_layout[seat]
	if index == SLOT_COUNT:
		return SPECIAL_POINTS[physical]
	var even := index % 2 == 0
	var group := index / 2
	# Lay out the four groups in the home camera's perspective so that the upright icons stay separate.
	if physical == 0:
		var point := PLAYER_CELLS[group]
		return Vector2(-point.x if even else point.x, point.y)
	if physical == 2:
		var point := FAR_CELLS[group]
		return Vector2(point.x if even else -point.x, point.y)
	var near_group := even == (physical == 3)
	var point := SIDE_NEAR_CELLS[group] if near_group else SIDE_FAR_CELLS[group]
	return Vector2(-point.x if physical == 1 else point.x, point.y)

func _build_seat_dividers() -> void:
	_seat_dividers.name = "SeatDividers"
	_table.add_child(_seat_dividers)
	var image := Image.create_empty(128, 12, false, Image.FORMAT_RGBA8)
	var groove_colors := [Color("#806248"), Color("#1c1b17"), Color("#141510"), Color("#b29161")]
	for x in image.get_width():
		for y in range(2, 10):
			var color: Color = groove_colors[(y - 2) / 2]
			color.a = 0.73 + 0.15 * sin(1.89 * x)
			image.set_pixel(x, y, color)
	var texture := ImageTexture.create_from_image(image)
	var corner_inset := CasinoTable.FELT_CORNER_RADIUS * (1.0 - sqrt(0.5))
	var felt_corner := CasinoTable.HALF_FELT - Vector2.ONE * corner_inset
	var disk_center := Vector2(DISK_CENTER.x, DISK_CENTER.z)
	for quadrant: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var corner := felt_corner * quadrant
		var rim := disk_center + disk_center.direction_to(corner) * DISK_RIM_RADIUS
		_add_divider(texture, corner, rim)

func _add_divider(texture: Texture2D, start: Vector2, end: Vector2) -> void:
	var length := start.distance_to(end)
	var center := (start + end) * 0.5
	var groove := _sprite(texture, Vector3(center.x, CELL_PLANE + 0.009, center.y), length)
	groove.reparent(_seat_dividers, false)
	groove.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	groove.rotation = Vector3(-PI / 2.0, -(end - start).angle(), 0)
	groove.scale.y = 0.048 / (texture.get_height() * groove.pixel_size)

func _build_wheel() -> void:
	var bearing := Node3D.new()
	bearing.name = "TurntableBearing"
	bearing.position = DISK_CENTER
	_table.add_child(bearing)
	_table.disk(DISK_RIM_RADIUS, 0.057, bearing, 1.086, _table.iron)
	_wheel.name = "Turntable"
	bearing.add_child(_wheel)
	_table.disk(DISK_RADIUS, 0.078, _wheel, DISK_TOP - 0.043, _table.brass)
	_table.disk(DISK_RADIUS - 0.037, 0.047, _wheel, DISK_TOP - 0.0235,
		preload("res://resources/match/turntable_face.tres"))
	for index in range(32):
		var angle := index * TAU / 32.0
		var mark := _table.block(Vector3(0.015, 0.003, 0.043),
			_wheel, Vector3(0, DISK_TOP, DISK_RADIUS - 0.10).rotated(Vector3.UP, angle), _table.brass)
		mark.rotation.y = angle
	_table.disk(0.20, 0.039, _wheel, DISK_TOP + 0.015, _table.brass)
	_table.disk(0.12, 0.046, _wheel, DISK_TOP + 0.025, _table.iron)
	_dock_rail.name = "DockRail"
	_dock_rail.position.z = RAIL_START
	_wheel.add_child(_dock_rail)
	_table.block(Vector3(RAIL_WIDTH, 0.042, 1.0), _dock_rail, Vector3(0, DISK_TOP - 0.016, 0.5), _table.iron)
	for side in [-1.0, 1.0]:
		_table.block(Vector3(0.029, 0.035, 1.0), _dock_rail,
			Vector3(side * 0.10, DISK_TOP + 0.013, 0.5), _table.brass)
	_carrier.name = "BombShuttle"
	_wheel.add_child(_carrier)
	_table.block(Vector3(0.29, 0.055, 0.33), _carrier, Vector3(0, DISK_TOP + 0.05, 0), _table.iron)
	_table.disk(0.17, 0.023, _carrier, DISK_TOP + 0.085, _table.brass)
	_table.disk(0.135, 0.026, _carrier, DISK_TOP + 0.089, _table.iron)
	_bomb = _sprite(TIMED_TEXTURE, Vector3.UP * BOMB_HEIGHT, 0.56)
	_bomb.reparent(_carrier, false)
	_set_carrier_radius(DOCK_RADIUS)
	_bomb_shadow = _shadow(Vector3.UP * (DISK_TOP + 0.104), 0.34)
	_bomb_shadow.reparent(_carrier, false)
	_spawn_light = OmniLight3D.new()
	_spawn_light.position.y = DISK_TOP + 0.23
	_spawn_light.omni_range = 1.25
	_spawn_light.light_energy = 0.0
	_carrier.add_child(_spawn_light)

func _build_turn_buttons() -> void:
	for seat in _seat_layout.size():
		var point := TURN_POINTS[_seat_layout[seat]]
		var button := _sprite(TURN_BUTTON, Vector3(point.x, CELL_PLANE + 0.122, point.y),
			0.47 if seat == 0 else 0.39)
		button.name = "TurnButton%d" % seat
		button.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		button.rotation.x = deg_to_rad(-37.0)
		button.modulate = Color("#b9a49a")
		_turn_buttons.append(button)

func set_turn_button(seat: int, enabled: bool) -> void:
	_turn_enabled = enabled and seat == 0
	for index in _turn_buttons.size():
		var button := _turn_buttons[index]
		button.modulate = Color.WHITE if index == seat else Color("#9c8b7e")
		if index == 0 and _turn_enabled and _button_hovered:
			button.modulate = Color("#ffd9be").lightened(0.24)

func point_at_turn_button(point: Vector2) -> bool:
	if not _turn_enabled:
		return false
	var button := _turn_buttons[0]
	var origin := button.to_local(_camera.project_ray_origin(point))
	var direction := button.global_basis.inverse() * _camera.project_ray_normal(point)
	var hit: Variant = Plane(Vector3.BACK, 0).intersects_ray(origin, direction)
	if hit == null:
		return false
	var dimensions := TURN_BUTTON.get_size() * button.pixel_size
	return Rect2(-dimensions * 0.5, dimensions).has_point(Vector2(hit.x, hit.y))

func hover_turn_button(hovering: bool) -> void:
	if _button_hovered != hovering:
		_button_hovered = hovering
		if _turn_enabled:
			set_turn_button(0, true)

func show_menu_preview(seats: Array[int], kind: StringName) -> void:
	if _preview == null:
		_build_menu_bomb()
	if _preview_transition:
		_preview_transition.kill()
	_preview_transition = null
	_seat_dividers.visible = not seats.is_empty()
	if not seats.is_empty():
		_preview_transition = create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	for seat in range(_seat_layout.size()):
		var active := seats.has(seat)
		for index in SLOT_COUNT:
			var cell: Node3D = _cells[seat][index]
			if active and not cell.visible:
				cell.scale = Vector3.ONE * 0.88
			cell.visible = active
			if active:
				_preview_transition.tween_property(cell, "scale", Vector3.ONE, 0.24)
		if _portraits.has(seat):
			var portrait := _portraits[seat]
			if active and not portrait.visible:
				portrait.modulate.a = 0.0
			portrait.visible = active
			_chairs[seat].visible = active
			if active:
				_preview_transition.tween_property(portrait, "modulate:a", 1.0, 0.24)
	if kind != _preview_kind:
		_preview_kind = kind
		var material := _preview_bomb.material_override as ShaderMaterial
		material.set_shader_parameter("art", CHANCE_TEXTURE if kind == &"chance" else TIMED_TEXTURE)
		if _preview_spin:
			_preview_spin.kill()
		_preview.rotation.y = 0.0
		_preview_spin = _preview.create_tween().set_loops()
		_preview_spin.tween_property(_preview, "rotation:y", TAU, 10.0).from(0.0)

func _build_menu_bomb() -> void:
	_landing.hide()
	_direction_mark.hide()
	_carrier.hide()
	_dock_rail.hide()
	for button in _turn_buttons:
		button.hide()
	_preview = Node3D.new()
	_preview.position = Vector3(0, DISK_TOP + 0.295, 0)
	_wheel.add_child(_preview)
	_fit_camera()
	var material := ShaderMaterial.new()
	material.shader = preload("res://resources/match/menu_bomb.gdshader")
	var sphere := SphereMesh.new()
	sphere.radius = 0.25
	sphere.height = 0.50
	_preview_bomb = _table.part(sphere, _preview, Vector3.ZERO, material)
	var socket := CylinderMesh.new()
	socket.top_radius = 0.080
	socket.bottom_radius = 0.087
	socket.height = 0.092
	var collar := _table.part(socket, _preview, Vector3(0.025, 0.238, 0), _table.iron)
	collar.rotation.z = -0.15
	var cord := StandardMaterial3D.new()
	cord.albedo_color = Color("#b89057")
	cord.roughness = 0.95
	var strand := SphereMesh.new()
	strand.radius = 0.023
	strand.height = 0.046
	for index in range(17):
		var angle := index * PI / 14.0
		var point := Vector3(0.138 - 0.105 * cos(angle), 0.270 + 0.132 * sin(angle), 0)
		_table.part(strand, _preview, point, cord)
	var shadow := _shadow(Vector3(0, DISK_TOP + 0.043, DISK_CENTER.z), 0.58)
	shadow.modulate.a = 0.54

func pick_slot(point: Vector2, targets: Array[Vector2i] = [], touch: bool = false) -> Vector2i:
	var origin: Vector3 = _camera.project_ray_origin(point)
	var ray: Vector3 = _camera.project_ray_normal(point)
	if ray.y < -0.001:
		var hit := origin + ray * ((CELL_PLANE - origin.y) / ray.y)
		for seat in range(_cells.size()):
			for index in range(_cells[seat].size()):
				var slot := Vector2i(seat, index)
				if not targets.is_empty() and not targets.has(slot):
					continue
				var cell: Node3D = _cells[seat][index]
				if not cell.is_visible_in_tree():
					continue
				var delta := hit - cell.global_position
				if absf(delta.x) < 0.075 and absf(delta.z) < 0.075:
					return Vector2i(-1, -1) if _inventory_moves.has(slot) else slot
	var best := Vector2i(-1, -1)
	var distance: float = INF
	if absf(ray.z) > 0.001:
		for seat in range(_tokens.size()):
			for index in range(_tokens[seat].size()):
				var slot := Vector2i(seat, index)
				if not targets.is_empty() and not targets.has(slot):
					continue
				var token: Sprite3D = _tokens[seat][index]
				if not token.is_visible_in_tree() or _inventory_moves.has(slot):
					continue
				var t: float = (token.global_position.z - origin.z) / ray.z
				if t <= 0.0 or t >= distance:
					continue
				var delta: Vector3 = origin + ray * t - token.global_position
				if token.get_item_rect().has_point(Vector2(delta.x, -delta.y) / token.pixel_size):
					best = slot
					distance = t
	if best.x >= 0 or ray.y >= -0.001:
		return best
	var hit: Vector3 = origin + ray * ((CELL_PLANE - origin.y) / ray.y)
	for seat in range(_cells.size()):
		for index in range(_cells[seat].size()):
			var slot := Vector2i(seat, index)
			if not targets.is_empty() and not targets.has(slot):
				continue
			var cell: Node3D = _cells[seat][index]
			if not cell.is_visible_in_tree():
				continue
			var delta: Vector3 = hit - cell.global_position
			if absf(delta.x) <= CELL_SIZE.x * 0.5 and absf(delta.z) <= CELL_SIZE.y * 0.5:
				return Vector2i(-1, -1) if _inventory_moves.has(slot) else slot
	if touch:
		return _nearest_touch_slot(point, targets)
	return Vector2i(-1, -1)

func _nearest_touch_slot(point: Vector2, targets: Array[Vector2i]) -> Vector2i:
	var closest := Vector2i(-1, -1)
	var limit := 23.0 * 23.0
	for seat in _tokens.size():
		for index in _tokens[seat].size():
			var slot := Vector2i(seat, index)
			var token: Sprite3D = _tokens[seat][index]
			if (not token.is_visible_in_tree() or _inventory_moves.has(slot)
					or (not targets.is_empty() and not targets.has(slot))
					or _camera.is_position_behind(token.global_position)):
				continue
			var distance := _camera.unproject_position(token.global_position).distance_squared_to(point)
			if distance < limit:
				closest = slot
				limit = distance
	return closest

func highlight_slots(selected: Vector2i, targets: Array[Vector2i], hovered: Vector2i = Vector2i(-1, -1),
		glove_aim: bool = false, locked_target: Vector2i = Vector2i(-1, -1),
		gift_source: Vector2i = Vector2i(-1, -1)) -> void:
	var previous_selected := _slot_selection
	var previous_hover := _slot_hover
	var previous_lock := _slot_lock
	_slot_selection = selected
	_slot_hover = hovered
	_glove_aim = glove_aim
	_gift_source = gift_source
	_slot_lock = locked_target
	_slot_targets.assign(targets)
	for seat in range(_cells.size()):
		for index in range(_cells[seat].size()):
			_refresh_slot_skin(Vector2i(seat, index))
	var changed: Array[Vector2i] = []
	for slot in [previous_selected, previous_hover, previous_lock, selected, hovered, locked_target]:
		if slot.x >= 0 and not changed.has(slot):
			changed.append(slot)
			_lift_slot(slot)

func set_available_slots(slots: Array[Vector2i]) -> void:
	_slots_enabled = true
	_available_slots.assign(slots)
	for index in range(_cells[0].size()):
		_refresh_slot_skin(Vector2i(0, index))

func _refresh_slot_skin(slot: Vector2i) -> void:
	var skin: Sprite3D = _slot_skins[slot.x][slot.y]
	var outline: Sprite3D = _slot_outlines[slot.x][slot.y]
	var occupied: bool = _shown_items[slot.x][slot.y] != &""
	outline.visible = occupied and (slot == _slot_selection or slot == _slot_lock
		or slot == _gift_source or (_glove_aim and slot in _slot_targets))
	if outline.visible:
		if slot == _slot_lock:
			outline.modulate = GLOVE_LOCK
		elif slot == _gift_source or (slot == _slot_selection and _glove_aim):
			outline.modulate = ACTIVE_TOOL_OUTLINE
		elif slot == _slot_selection:
			outline.modulate = SLOT_SELECTED
		else:
			outline.modulate = Color(GLOVE_TARGET, 0.65)
	var highlighted := slot == _slot_selection or slot == _gift_source or slot == _slot_hover or _slot_targets.has(slot)
	skin.modulate = Color.WHITE if highlighted else _print_tint(skin.global_position)
	if slot.y == SLOT_COUNT:
		skin.texture = SPECIAL_ART
		if highlighted:
			skin.modulate = Color(1.20, 1.14, 1.28)
	elif highlighted:
		skin.texture = HIGHLIGHT_ART
		if _slot_targets.has(slot):
			skin.modulate = Color("#c4ead0")
	elif occupied and _slots_enabled and slot.x == 0 and not _available_slots.has(slot):
		skin.texture = UNAVAILABLE_ART
	else:
		skin.texture = OCCUPIED_ART if occupied else SLOT_ART

func _item_position() -> Vector3:
	return Vector3(0, ITEM_WIDTH * 0.5 + 0.025, -ITEM_SETBACK)

func _lift_slot(slot: Vector2i) -> void:
	if _lifts.has(slot):
		_lifts[slot].kill()
	var token: Sprite3D = _tokens[slot.x][slot.y]
	var raised := SELECTED_LIFT if slot == _slot_selection or slot == _slot_lock else (
		HOVER_LIFT if slot == _slot_hover else 0.0)
	var target: Vector3 = _item_position() + Vector3.UP * raised
	var tween := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_lifts[slot] = tween
	tween.tween_property(token, "position", target, 0.13)
	tween.tween_callback(func() -> void: _lifts.erase(slot))

func consume_slot(slot: Vector2i) -> void:
	_consumed.append(slot)

func remove_visible_item(slot: Vector2i, definitions: Dictionary, pace: float) -> void:
	var token: Sprite3D = _tokens[slot.x][slot.y]
	token.hide()
	_update_inventory_slot(slot, &"", definitions, pace)

func stage_discard(slot: Vector2i) -> void:
	_discard_pending = slot

func show_discard(definitions: Dictionary, pace: float) -> void:
	var slot := _discard_pending
	_discard_pending = Vector2i(-1, -1)
	if slot.x < 0:
		return
	animate_discard(slot, definitions, pace)

func animate_discard(slot: Vector2i, definitions: Dictionary, pace: float) -> void:
	if _shown_items[slot.x][slot.y] != &"":
		_update_inventory_slot(slot, &"", definitions, pace)

func play_clip_transfer(event: Dictionary, texture: Texture2D, pace: float, take: Callable,
		sound: Callable) -> void:
	var clip := Vector2i(event.seat, event.source_slot)
	var gift := Vector2i(event.seat, event.gift_slot)
	var origin: Vector3 = _cells[gift.x][gift.y].global_position + _item_position()
	var destination: Vector3 = _cells[event.target][event.target_slot].global_position + _item_position()
	var take_items := func() -> void:
		take.call(clip)
		take.call(gift)
	if pace < 0.05 or texture == null:
		take_items.call()
		sound.call()
		return
	var performance := ItemPerformance.new()
	add_child(performance)
	var frame := Callable()
	if event.seat == 0 or _watch_npc:
		frame = _frame_item.bind(_camera_motion_id)
	await performance.transfer(_camera, texture, origin, destination, event.seat, pace, take_items, sound, frame)
	if frame.is_valid():
		await focus_holder(event.seat, pace)

func play_item_action(event: Dictionary, source: Vector2i, target: Vector2i, pace: float,
		take: Callable, sound: Callable, impact: Callable) -> void:
	var from: Sprite3D = _tokens[source.x][source.y]
	var stolen: Sprite3D = _tokens[target.x][target.y] if target.x >= 0 else null
	var effect: StringName = event.get("stolen", event.item)
	if pace < 0.05 or from.texture == null or (stolen != null and stolen.texture == null):
		take.call(source)
		sound.call(event.item)
		if stolen != null:
			take.call(target)
			sound.call(effect)
		impact.call()
		return
	var bomb_center := _bomb.global_position
	var toward_viewer := (_camera_home.origin - bomb_center).slide(Vector3.UP).normalized()
	var contact := bomb_center + toward_viewer * 0.14
	if effect == Items.GLUE:
		contact.y -= 0.13
	elif effect == Items.WATER or effect == Items.BLOCK:
		contact.y += 0.11
	var focus := bomb_center + _camera_home.basis.x * 0.30 + Vector3.UP * 0.09
	if effect == Items.SLEEP:
		focus = bomb_center.lerp(from.global_position, 0.61) + Vector3.UP * 0.18
	var detail_distance := 1.58
	var show := ItemPerformance.new()
	add_child(show)
	var action_id := _camera_motion_id
	var camera_frame := Callable()
	if source.x == 0 or _watch_npc:
		camera_frame = _frame_item.bind(action_id)
	await show.play(_camera, from, stolen, event.item, effect, source.x, source.y % 2 == 1,
		focus, pace, take.bind(source), take.bind(target), sound, impact,
		camera_frame, detail_distance, contact)
	if camera_frame.is_valid() and action_id == _camera_motion_id:
		await focus_holder(source.x, pace)

func retire_bomb() -> void:
	_bomb.hide()
	_bomb_shadow.hide()
	_landing.hide()

func show_item_impact(item: StringName, view: Dictionary, pace: float) -> void:
	if pace < 0.05:
		return
	var holder: int = view.holder
	var landing: int = view.landing
	var amber := Color("#efbf72")
	var blue := Color("#8ed1e6")
	var green := Color("#a5e2aa")
	match item:
		Items.REVERSE:
			var arrow := "↻" if view.direction > 0 else "↺"
			_impact_marker(_carrier.global_position, arrow, amber, pace)
			_impact_marker(_landing.global_position, "", amber, pace)
		Items.BOOST:
			_impact_marker(_landing.global_position, "+%d" % view.extra_steps, amber, pace)
		Items.GLUE:
			_impact_marker(_carrier.global_position, "锁定", amber, pace)
		Items.WATER:
			_impact_marker(_carrier.global_position, "下回合受保护" if view.bomb == &"timed" else "下回合 · 0%", blue, pace)
		Items.INSPECT:
			_impact_marker(_carrier.global_position, "", blue, pace)
		Items.DOUBLE:
			_impact_marker(_carrier.global_position, "+%d" % (view.blast_amount - 1), amber, pace)
		Items.DEFLECT:
			for seat in Items.blast_targets(view.health, landing, true):
				var at := _seat_stop(seat)
				_impact_marker(at, "", amber, pace)
		Items.SLEEP:
			var seat_edge := _seat_stop(holder)
			_impact_marker(seat_edge, "假死待生效", blue, pace)
		Items.HEAL:
			_impact_marker(_carrier.global_position, "＋ 治疗", green, pace)
		Items.BLOCK:
			_impact_marker(_carrier.global_position, "回血封锁待生效", Color("#c6a5e8"), pace)

func _impact_marker(at: Vector3, caption: String, tint: Color, pace: float) -> void:
	var ring := MeshInstance3D.new()
	ring.position = Vector3(at.x, DISK_TOP + 0.041, at.z)
	var mesh := TorusMesh.new()
	mesh.inner_radius = 0.24
	mesh.outer_radius = 0.26
	mesh.rings = 32
	mesh.ring_segments = 8
	ring.mesh = mesh
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = tint
	ring.material_override = material
	add_child(ring)
	var pulse := ring.create_tween()
	pulse.tween_property(ring, "scale", Vector3(1.28, 1.0, 1.28), 0.34 * pace)
	pulse.parallel().tween_property(material, "albedo_color:a", 0.66, 0.34 * pace)
	pulse.tween_interval(0.56 * pace)
	pulse.tween_property(material, "albedo_color:a", 0.0, 0.24 * pace)
	if not caption.is_empty():
		var label := _label(ring.position + Vector3.UP * 0.53, 42, tint)
		label.pixel_size = 0.0024
		label.text = caption
		label.no_depth_test = true
		pulse.parallel().tween_property(label, "modulate:a", 0.0, 0.24 * pace)
		pulse.tween_callback(label.queue_free)
	pulse.tween_callback(ring.queue_free)

func focus_new_bomb(pace: float, starter: int = 0) -> void:
	if starter != 0 and not _watch_npc:
		return
	var focus := _carrier.global_position + Vector3.UP * (BOMB_HEIGHT - 0.06)
	await _camera_move(focus, 1.72, 0.36 * pace)

func set_npc_observation(watch_action: bool, pace: float) -> void:
	_watch_npc = watch_action
	if not watch_action:
		_follow_carrier = false
		restore_camera(pace)

func focus_holder(seat: int, pace: float) -> void:
	if seat == 0:
		await restore_camera(pace)
	elif _watch_npc and pace >= 0.05:
		var focus := _seat_stop(seat).lerp(_portraits[seat].global_position, 0.53)
		focus.x *= 0.66
		focus.y -= 0.16
		var eye := _camera_home.origin.lerp(focus, 0.07)
		var pose := Transform3D(Basis.IDENTITY, eye).looking_at(focus)
		await _move_camera_to(pose, 0.43 * pace)

func restore_camera(pace: float) -> void:
	if _camera_frozen:
		return
	_camera_motion_id += 1
	if pace < 0.05:
		_camera.global_transform = _camera_home
		return
	var motion := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	motion.tween_method(_set_camera_pose.bind(_camera_motion_id), _camera.global_transform, _camera_home, 0.40 * pace)
	await motion.finished

func _frame_item(focus: Vector3, distance: float, duration: float, action_id: int) -> void:
	if action_id == _camera_motion_id:
		await _camera_move(focus, distance, duration)

func _set_camera_pose(pose: Transform3D, motion_id: int) -> void:
	if not _camera_frozen and motion_id == _camera_motion_id:
		_camera.global_transform = pose

func _camera_move(focus: Vector3, distance: float, duration: float) -> void:
	await _move_camera_to(_framing_pose(focus, distance), duration)

func _move_camera_to(pose: Transform3D, duration: float) -> void:
	if _camera_frozen:
		return
	var motion := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	motion.tween_method(_set_camera_pose.bind(_camera_motion_id), _camera.global_transform, pose, duration)
	await motion.finished

func _framing_pose(focus: Vector3, distance: float) -> Transform3D:
	var toward_home := (_camera_home.origin - focus).normalized()
	var eye := focus + toward_home * distance
	return Transform3D(Basis.IDENTITY, eye).looking_at(focus)

func _process(delta: float) -> void:
	if _follow_carrier and not _camera_frozen:
		var focus := _carrier.global_position + Vector3.UP * (BOMB_HEIGHT + 0.10)
		_camera.global_transform = _camera.global_transform.interpolate_with(
			_framing_pose(focus, 3.35), 1.0 - exp(-7.0 * delta))

func press_turn_button(seat: int, pace: float, click_sound: Callable, on_pressed: Callable = Callable()) -> void:
	if pace < 0.05:
		if on_pressed.is_valid():
			on_pressed.call()
		return
	var button := _turn_buttons[seat]
	var at := button.global_position
	if seat == 0 or _watch_npc:
		_camera_move(at + Vector3.UP * 0.15, 2.2, 0.32 * pace)
	var hand := _sprite(PRESS_HAND, at + Vector3.UP * 0.65, 0.56)
	var approach := SEATS[_seat_layout[seat]]
	var start := at + (Vector3(approach.x, at.y, approach.z) - at).normalized() * 0.50 - Vector3.UP * 0.22
	hand.global_position = start
	hand.modulate = Color("#d8bd9c") if seat != 0 else Color("#f5dfbf")
	var reach := hand.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	reach.tween_property(hand, "global_position", at + Vector3(0.10, 0.15, 0.065), 1.0 * pace)
	var shake := button.create_tween()
	var rest := button.position
	for index in 10:
		shake.tween_property(button, "position:x", rest.x + (0.021 if index % 2 == 0 else -0.021), 0.10 * pace)
	await reach.finished
	shake.kill()
	button.position = rest
	button.texture = TURN_BUTTON_DOWN
	if on_pressed.is_valid():
		on_pressed.call()
	click_sound.call()
	var press := hand.create_tween().set_trans(Tween.TRANS_SINE)
	press.tween_property(hand, "position:y", hand.position.y - 0.047, 0.09 * pace)
	press.tween_interval(0.12 * pace)
	await press.finished
	button.texture = TURN_BUTTON
	var release := hand.create_tween().set_trans(Tween.TRANS_SINE)
	release.tween_property(hand, "global_position", start, 0.27 * pace)
	release.parallel().tween_property(hand, "modulate:a", 0.0, 0.23 * pace)
	await release.finished
	hand.queue_free()
	if seat == 0:
		await restore_camera(pace)

func play_ward(seat: int, slot: int, icon: Texture2D, pace: float) -> void:
	if pace < 0.05:
		return
	var cell: Node3D = _cells[seat][slot]
	var at := cell.global_position + Vector3.UP * 0.2
	var seal := _sprite(icon, at, 0.44)
	if _watch_npc:
		await _camera_move(at, 1.95, 0.25 * pace)
	var motion := seal.create_tween().set_trans(Tween.TRANS_SINE)
	motion.tween_property(seal, "position:y", at.y + 0.25, 0.28 * pace)
	motion.parallel().tween_property(seal, "rotation:z", -0.24, 0.28 * pace)
	motion.tween_property(seal, "modulate:a", 0.0, 0.26 * pace)
	await motion.finished
	seal.queue_free()

func show_wards(active: Array, icon: Texture2D) -> void:
	if _ward_marks.is_empty():
		for seat in active.size():
			var physical := _seat_layout[seat]
			var point := TURN_POINTS[physical]
			var mark := _sprite(icon, Vector3(point.x, CELL_PLANE + 0.25, point.y), 0.25)
			_ward_marks.append(mark)
	for seat in active.size():
		_ward_marks[seat].visible = active[seat]

func reveal_bomb(kind: StringName, pace: float) -> void:
	_bomb.texture = TIMED_TEXTURE if kind == &"timed" else CHANCE_TEXTURE
	_bomb_appearing = true
	_bomb.position.y = DISK_TOP - 0.06
	_bomb.scale = Vector3.ONE * 0.55
	_bomb.modulate.a = 0.0
	_bomb.show()
	_bomb_shadow.show()
	_bomb_shadow.modulate.a = 0.0
	_spawn_light.light_color = Color("#e0a45a") if kind == &"timed" else Color("#81b5c1")
	if pace >= 0.05:
		var motion := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		motion.tween_property(_bomb, "position:y", BOMB_HEIGHT + 0.06, 0.30 * pace)
		motion.tween_property(_bomb, "scale", Vector3.ONE * 1.07, 0.30 * pace)
		motion.tween_property(_bomb, "modulate:a", 1.0, 0.22 * pace)
		motion.tween_property(_bomb_shadow, "modulate:a", 0.7, 0.27 * pace)
		motion.tween_property(_spawn_light, "light_energy", 0.9, 0.21 * pace)
		motion.chain().tween_property(_bomb, "position:y", BOMB_HEIGHT, 0.20 * pace)
		motion.parallel().tween_property(_bomb, "scale", Vector3.ONE, 0.20 * pace)
		motion.parallel().tween_property(_spawn_light, "light_energy", 0.0, 0.20 * pace)
		await motion.finished
	_bomb.position.y = BOMB_HEIGHT
	_bomb.scale = Vector3.ONE
	_bomb.modulate = _print_tint(_bomb.global_position)
	_bomb_shadow.modulate.a = 0.7
	_bomb_appearing = false

func _fit_camera() -> void:
	var size: Vector2 = get_viewport().get_visible_rect().size
	var aspect: float = size.x / maxf(size.y, 1.0)
	var scale: float = maxf(1.0, (16.0 / 9.0) / maxf(aspect, 1.0))
	if _preview != null:
		_camera.h_offset = -0.95 if aspect >= 1.45 else -0.65
	_camera.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(_base_fov * 0.5)) * scale))

func show_state(view: Dictionary, definitions: Dictionary, pace: float, show_bomb: bool = true) -> void:
	_landlord = view.landlord
	var ongoing: bool = view.outcome == &""
	_bomb.visible = ongoing and (show_bomb or _bomb_appearing)
	_bomb_shadow.visible = _bomb.visible
	_bomb.texture = TIMED_TEXTURE if view.bomb == &"timed" else CHANCE_TEXTURE
	_landing.visible = ongoing and show_bomb and not _bomb_appearing
	_landing.position = _seat_stop(view.landing) + Vector3.UP * 0.052
	_landing.material_override.albedo_color = Color("#e8b875") if view.direction > 0 else Color("#8dc8d3")
	_direction_mark.visible = ongoing and show_bomb
	_direction_mark.text = "↻" if view.direction > 0 else "↺"
	for seat in range(_seat_layout.size()):
		var alive: bool = view.health[seat] > 0
		if not _special_slots.is_empty():
			_special_slots[seat].visible = seat == _landlord
		if _portraits.has(seat):
			var portrait: Sprite3D = _portraits[seat]
			portrait.visible = alive
			_guest_shadows[seat].visible = not alive
			_guest_shadows[seat].modulate.a = 1.0
			portrait.modulate = _print_tint(portrait.global_position) if alive and view.asleep[seat] == 0 else Color("#666e70")
			var label: Label3D = _health_labels[seat]
			var names: Array = view.get("names", [])
			var title := seat_display_name(seat, names)
			label.text = title
			label.pixel_size = 0.0044 * minf(1.0, 8.0 / maxi(1, title.length()))
			label.modulate = Color("#f3e6c7") if alive else Color("#978f82")
			_health_caps[seat] = view.health_limits[seat]
			var role := Config.role_label(view, seat)
			_seat_roles[seat] = role
			var vitals := _seat_vitals[seat]
			vitals.text = ("%s · " % role if role else "") + _hp_text(seat, view.health[seat])
			if alive and view.asleep[seat] > 0:
				vitals.text += " · 假死"
			vitals.modulate = _vital_tint(view.health[seat])
		var inventory: Array = view.inventories[seat] if alive else []
		for index in range(_cells[seat].size()):
			var slot := Vector2i(seat, index)
			var item: StringName = inventory[index] if index < inventory.size() else &""
			if slot == _discard_pending:
				if item == &"":
					continue
				_discard_pending = Vector2i(-1, -1)
			if _shown_items[seat][index] != item or _consumed.has(slot):
				_update_inventory_slot(slot, item, definitions, pace)
	_consumed.clear()

func _update_inventory_slot(slot: Vector2i, item: StringName, definitions: Dictionary, pace: float) -> void:
	var piston: Node3D = _pistons[slot.x][slot.y]
	var token: Sprite3D = _tokens[slot.x][slot.y]
	_shown_items[slot.x][slot.y] = item
	_refresh_slot_skin(slot)
	if _inventory_moves.has(slot):
		_inventory_moves[slot].kill()
		_inventory_moves.erase(slot)
	if pace < 0.05:
		_set_token(token, item, definitions)
		piston.position.y = 0.0 if item != &"" else EMPTY_DEPTH
		return
	var tween := create_tween()
	_inventory_moves[slot] = tween
	if token.visible or item == &"":
		tween.tween_property(token, "modulate:a", 0.0, 0.13 * pace)
		tween.parallel().tween_property(piston, "position:y", LOWERED_DEPTH, 0.18 * pace).set_trans(Tween.TRANS_QUAD)
	else:
		piston.position.y = LOWERED_DEPTH
		tween.tween_interval((0.035 + (slot.y % 4) * 0.032) * pace)
	tween.tween_callback(func() -> void:
		_set_token(token, item, definitions)
		token.modulate.a = 0.0)
	var height := 0.0 if item != &"" else EMPTY_DEPTH
	tween.tween_property(piston, "position:y", height, 0.22 * pace).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(token, "modulate:a", 1.0, 0.17 * pace).set_delay(0.05 * pace)
	tween.tween_callback(func() -> void: _inventory_moves.erase(slot))

func _set_token(token: Sprite3D, item: StringName, definitions: Dictionary) -> void:
	var definition: ItemDefinition = definitions.get(item)
	token.texture = definition.icon if definition != null else null
	token.visible = token.texture != null
	if token.visible:
		token.pixel_size = ITEM_WIDTH / float(token.texture.get_width())
		token.modulate = _print_tint(token.global_position)

func play_blast(healing: bool, doubled: bool, pace: float) -> void:
	retire_bomb()
	if pace < 0.05:
		return
	var frames: Array = BLAST_ART[2 if healing else int(doubled)]
	var width := 1.37 if doubled else 1.07
	var at := _carrier.global_position + Vector3.UP * (DISK_TOP + 0.11 + width * 0.36)
	var effect := _sprite(frames[0], at, width)
	effect.shaded = false
	var spill := OmniLight3D.new()
	effect.add_child(spill)
	spill.light_color = Color("#8ee8ba") if healing else Color("#ff9a50")
	spill.omni_range = 2.35 if doubled else 1.7
	spill.light_specular = 0.45
	spill.light_energy = 0.0
	var flash_light := spill.create_tween()
	flash_light.tween_property(spill, "light_energy", 2.1 if doubled else 1.5, 0.06 * pace)
	flash_light.tween_property(spill, "light_energy", 0.0, (0.52 if healing else 0.31) * pace).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var animation := effect.create_tween()
	animation.tween_interval(0.10 * pace)
	animation.tween_callback(effect.set_texture.bind(frames[1]))
	animation.tween_interval(0.18 * pace)
	animation.tween_callback(effect.set_texture.bind(frames[2]))
	animation.tween_property(effect, "modulate:a", 0.0, 0.48 * pace).set_ease(Tween.EASE_IN)
	animation.tween_callback(effect.queue_free)

func flash(seat: int, health: int, tint: Color) -> void:
	if not _health_labels.has(seat):
		return
	var vitals := _seat_vitals[seat]
	var role: String = _seat_roles.get(seat, "")
	vitals.text = ("%s · " % role if role else "") + _hp_text(seat, health)
	vitals.modulate = tint
	var tween := create_tween()
	tween.tween_property(vitals, "modulate", _vital_tint(health), 0.4)

func _hp_text(seat: int, hp: int) -> String:
	return "生命 %d/%d" % [hp, _health_caps.get(seat, hp)] if hp > 0 else "出局"

func _vital_tint(hp: int) -> Color:
	if hp == 0:
		return Color("#918c82")
	return Color("#ffab89") if hp == 1 else Color("#ddd2a9")

func _seat_color(seat: int) -> Color:
	if _mode == Config.Mode.TEAM:
		return SEAT_COLORS[Config.side_for(_mode, seat, -1)]
	return SEAT_COLORS[seat]

func play_motion(from: int, route: Array, direction: int, pace: float) -> void:
	_landing.visible = false
	var destination: int = from if route.is_empty() else route.back()
	if destination == from:
		await get_tree().create_timer(0.18 * pace, false).timeout
		return
	if pace < 0.05:
		_wheel_seat = destination
		_turn_wheel(_seat_angle(destination))
		_set_carrier_radius(_stop_radius(destination))
		return
	_follow_carrier = from != 0 and _watch_npc
	await _slide_carrier(DOCK_RADIUS, 0.44 * pace)
	var previous := from
	var angle := _wheel.rotation.y
	var steps_total := 0
	for seat: int in route:
		var steps := posmod((_seat_layout[seat] - _seat_layout[previous]) * direction, SEATS.size())
		steps_total += steps if steps > 0 else SEATS.size()
		previous = seat
	var tween := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_method(_turn_wheel, angle, angle - steps_total * direction * SEAT_ANGLE,
		(0.46 + 0.11 * mini(steps_total - 1, 8)) * pace)
	await tween.finished
	_wheel_seat = destination
	_turn_wheel(_seat_angle(destination))
	await _slide_carrier(_stop_radius(destination), 0.49 * pace)
	_follow_carrier = false
	if destination == 0 and _watch_npc:
		await restore_camera(pace)

func dock_for_round() -> void:
	_set_carrier_radius(DOCK_RADIUS)

func deliver_first_bomb(seat: int, pace: float) -> void:
	var heading := _seat_angle(seat)
	if pace >= 0.05:
		var rotate := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		rotate.tween_method(_turn_wheel, _wheel.rotation.y,
			lerp_angle(_wheel.rotation.y, heading, 1.0), 0.40 * pace)
		await rotate.finished
	_wheel_seat = seat
	_turn_wheel(heading)
	await _slide_carrier(_stop_radius(seat), 0.49 * pace)

func _slide_carrier(radius: float, duration: float) -> void:
	if duration < 0.03:
		_set_carrier_radius(radius)
		return
	var slide := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	slide.tween_method(_set_carrier_radius, _carrier.position.z, radius, duration)
	await slide.finished

func _set_carrier_radius(radius: float) -> void:
	_carrier.position.z = radius
	_dock_rail.scale.z = maxf(DISK_RADIUS, radius + 0.12) - RAIL_START
	_bomb.modulate = _print_tint(_bomb.global_position)

func _turn_wheel(angle: float) -> void:
	_wheel.rotation.y = angle
	_bomb.modulate = _print_tint(_bomb.global_position)

func _print_tint(at: Vector3) -> Color:
	var toward_point := at - _pendant.global_position
	var cone := (-_pendant.global_basis.z).dot(toward_point.normalized())
	var edge := cos(deg_to_rad(_pendant.spot_angle))
	var rim := clampf((1.0 - cone) / (1.0 - edge), 0.0, 1.0)
	var beam := (1.0 - pow(rim, 1.0 / _pendant.spot_angle_attenuation))
	beam *= 1.0 - smoothstep(2.9, _pendant.spot_range, toward_point.length())
	return Color("#909f9d").lerp(Color("#fff1d3"), beam)

func _shadow(at: Vector3, width: float) -> Sprite3D:
	var node := _sprite(_shadow_texture, at, width)
	node.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	node.rotation_degrees.x = -90
	node.scale.y = 0.56
	return node

func _make_shadow() -> ImageTexture:
	var picture := Image.create_empty(32, 32, false, Image.FORMAT_RGBA8)
	for y in range(32):
		for x in range(32):
			var radius: float = Vector2(x - 15.5, y - 15.5).length() / 15.5
			var alpha: float = pow(maxf(0.0, 1.0 - radius), 1.6) * 0.54
			picture.set_pixel(x, y, Color(0.025, 0.023, 0.017, alpha))
	return ImageTexture.create_from_image(picture)

func _box(size: Vector3, at: Vector3, tint: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = tint
	node.mesh = mesh
	node.material_override = material
	node.position = at
	add_child(node)
	return node

func _sprite(texture: Texture2D, at: Vector3, width: float) -> Sprite3D:
	var node := Sprite3D.new()
	node.texture = texture
	if texture != null:
		node.pixel_size = width / float(texture.get_width())
	node.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	node.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	node.position = at
	add_child(node)
	return node

func _label(at: Vector3, size: int, tint: Color) -> Label3D:
	var node := Label3D.new()
	node.position = at
	node.font = _label_font
	node.font_size = size
	node.pixel_size = 0.0044
	node.outline_size = 12
	node.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	node.modulate = tint
	add_child(node)
	return node

