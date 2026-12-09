extends Node3D

const Items = preload("res://scripts/rules/item_rules.gd")
const HANDS := [
	[preload("res://assets/sprites/hands/left_reach.png"), preload("res://assets/sprites/hands/left_grip.png"), preload("res://assets/sprites/hands/left_pinch.png"), preload("res://assets/sprites/hands/left_cup.png")],
	[preload("res://assets/sprites/hands/right_reach.png"), preload("res://assets/sprites/hands/right_grip.png"), preload("res://assets/sprites/hands/right_pinch.png"), preload("res://assets/sprites/hands/right_cup.png")],
]
const REACH := 0
const GRIP := 1
const PINCH := 2
const CUP := 3

var _prop := Sprite3D.new()
var _part := Sprite3D.new()
var _hands: Array[Sprite3D] = [Sprite3D.new(), Sprite3D.new()]
var _base: Vector3
var _clock: float
var _primary: int
var _point: Vector3
var _camera: Camera3D
var _frame: Callable
var _detail_distance: float
var _contact: Vector3
var _hand_pose: Array[int] = [REACH, REACH]
var _sleeve_tint := Color.WHITE

func _ready() -> void:
	for sprite in [_prop, _part, _hands[0], _hands[1]]:
		sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
		add_child(sprite)
		sprite.hide()

func transfer(camera: Camera3D, texture: Texture2D, origin: Vector3, destination: Vector3,
		seat: int, pace: float, take: Callable, sound: Callable, frame: Callable) -> void:
	_camera = camera
	_clock = pace
	_frame = frame
	_primary = int(origin.x > 0)
	_sleeve_tint = [Color.WHITE, Color("#d4bfab"), Color("#e1cb9e"), Color("#c0c8c9")][seat]
	_close_up(origin, 2.35, 0.38 * pace)
	_set_hand(_primary, REACH, origin + Vector3.DOWN * 0.40)
	await _reach(origin, 0.50)
	_set_prop(texture, origin)
	_set_hand(_primary, GRIP, origin)
	take.call()
	await _move(origin.lerp(destination, 0.5) + Vector3.UP * 0.38, 0.54)
	_close_up(destination, 2.35, 0.44 * pace)
	await _move(destination, 0.58)
	sound.call()
	_prop.hide()
	_set_hand(_primary, REACH, destination)
	await _move(destination + Vector3.DOWN * 0.35, 0.33, 0.0)
	queue_free()

func play(camera: Camera3D, source: Sprite3D, stolen: Sprite3D, item: StringName,
		effect: StringName, seat: int, right: bool, focus: Vector3, pace: float,
		take: Callable, take_stolen: Callable, sound: Callable, impact: Callable,
		frame: Callable, detail_distance: float, contact: Vector3) -> void:
	var source_texture := source.texture
	var stolen_texture: Texture2D = stolen.texture if stolen != null else null
	var target := stolen.global_position if stolen != null else Vector3.ZERO
	_camera = camera
	_frame = frame
	_detail_distance = detail_distance
	_contact = contact
	_base = focus
	_clock = pace
	_primary = int(right) if seat == 0 else int(source.global_position.x > focus.x)
	_sleeve_tint = [Color.WHITE, Color("#d4bfab"), Color("#e1cb9e"), Color("#c0c8c9")][seat]
	var origin := source.global_position
	_close_up(origin, 2.35, 0.38 * pace)
	var rightward := camera.global_basis.x
	var approach := -camera.global_basis.y * 0.65
	if seat != 0:
		approach = Vector3(origin.x, 0.0, origin.z).normalized() * 0.52 - Vector3.UP * 0.22
	var offscreen := origin + approach + rightward * (-0.35 if _primary == 0 else 0.35)
	_set_hand(_primary, REACH, offscreen)
	await _reach(origin, 0.55)
	_set_prop(source_texture, origin)
	_set_hand(_primary, GRIP, origin)
	take.call()
	_close_up(focus, detail_distance, 0.60 * pace)
	await _move(focus, 0.64)
	if item == Items.GLOVE and stolen != null:
		sound.call(item)
		await _tilt(-0.32, 0.43, PINCH)
		_equip_glove(source_texture)
		_prop.hide()
		_close_up(target, 1.85, 0.62 * pace)
		await _move(target, 0.67)
		_set_prop(stolen_texture, target)
		take_stolen.call()
		_close_up(focus, detail_distance, 0.65 * pace)
		await _move(focus, 0.72)
		_hands[_primary].flip_h = false
		_set_hand(_primary, GRIP, focus)
	if effect == Items.CLIP:
		await _move(origin, 0.65)
		_prop.hide()
		sound.call(effect)
		impact.call()
	else:
		await _operate(effect, sound, impact)
	_set_hand(1 - _primary, REACH, _point)
	await _move(_point - _camera.global_basis.y * 0.60, 0.55, 0.0)
	queue_free()

func _operate(item: StringName, sound: Callable, impact: Callable) -> void:
	_set_hand(1 - _primary, CUP, _point)
	await _hold(0.36)
	match item:
		Items.REVERSE:
			_set_hand(1 - _primary, GRIP, _point)
			await _tilt(0.27, 0.40, GRIP)
			for angle in [-0.52, -1.14, -1.85]:
				await _tilt(angle, 0.34, GRIP)
		Items.WATER:
			_close_up(_base + Vector3.UP * 0.10, _detail_distance, 0.36 * _clock)
			await _open_top(0.20, 0.67)
			await _pour_at_contact(Color("#83c3d5"), 0.68)
		Items.BOOST:
			await _tilt(-0.48, 0.45, CUP)
			_close_up(_base + Vector3.DOWN * 0.13, _detail_distance - 0.12, 0.48 * _clock)
			await _release_ball(Color("#ddab54"), false)
		Items.GLUE:
			await _open_top(0.27, 0.52)
			await _pour_at_contact(Color("#e5c9a0"), 0.86)
		Items.INSPECT:
			_hands[1 - _primary].hide()
			_close_up(_contact, _detail_distance, 0.48 * _clock)
			await _move(_contact + _camera.global_basis.x * -0.16 + Vector3.UP * 0.09, 0.52)
			await _tilt(-0.24, 0.36, GRIP)
			await _tilt(0.14, 0.43, GRIP)
		Items.DOUBLE:
			await _tilt(-0.48, 0.39, GRIP)
			var stamp := _contact + Vector3.UP * 0.15
			_close_up(_contact + Vector3.UP * 0.14, _detail_distance + 0.16, 0.43 * _clock)
			await _move(stamp + Vector3.UP * 0.24, 0.48)
			await _tilt(0.0, 0.25, GRIP)
			await _move(stamp, 0.21)
		Items.DEFLECT:
			await _move(_contact + _camera.global_basis.x * 0.19, 0.39)
			await _tilt(-0.58, 0.51, PINCH)
			await _tilt(0.55, 0.52, PINCH)
			_close_up(_base, _detail_distance + 0.55, 0.45 * _clock)
		Items.SLEEP:
			await _open_top(0.35, 0.68)
			await _release_ball(Color("#539baa"), true)
			_close_up(_base + Vector3.UP * 0.16, _detail_distance, 0.40 * _clock)
			await _move(_base + Vector3.UP * 0.22, 0.49)
		Items.HEAL:
			await _tilt(0.23, 0.38, PINCH)
			_close_up(_contact + Vector3.UP * 0.12, _detail_distance, 0.36 * _clock)
			await _move(_contact + _camera.global_basis.x * 0.15 + Vector3.UP * 0.10, 0.43)
			await _flip_card()
		Items.BLOCK:
			_close_up(_base + Vector3.UP * 0.09, _detail_distance, 0.38 * _clock)
			await _open_top(0.20, 0.77)
			await _pour_at_contact(Color("#695084"), 0.85)
	sound.call(item)
	impact.call()
	await _hold(0.74 if item != Items.INSPECT else 0.95)
	if _part.visible:
		await _close_top()
	else:
		await _tilt(0.0, 0.36, GRIP)

func _close_up(focus: Vector3, distance: float, duration: float) -> void:
	if _frame.is_valid():
		_frame.call(focus, distance, duration)

func _set_prop(texture: Texture2D, at: Vector3) -> void:
	_prop.texture = texture
	_prop.rotation.z = 0.0
	_prop.pixel_size = 0.45 / texture.get_width()
	_prop.global_position = at
	_point = at
	_prop.show()

func _set_hand(side: int, pose: int, point: Vector3) -> void:
	var hand := _hands[side]
	var texture: Texture2D = HANDS[side][pose]
	_hand_pose[side] = pose
	hand.texture = texture
	hand.pixel_size = 0.53 / texture.get_height()
	hand.modulate = _sleeve_tint
	hand.global_position = _hand_position(side, point)
	hand.show()

func _hand_position(side: int, point: Vector3) -> Vector3:
	var sign_x := -1.0 if side == 0 else 1.0
	var spread: float = [0.19, 0.245, 0.205, 0.255][_hand_pose[side]]
	return point + _camera.global_basis * Vector3(sign_x * spread, -0.21, 0.075)

func _equip_glove(texture: Texture2D) -> void:
	var hand := _hands[_primary]
	hand.texture = texture
	hand.pixel_size = 0.39 / texture.get_height()
	hand.flip_h = _primary == 0
	hand.rotation.z = -0.18 if _primary == 0 else 0.18

func _reach(at: Vector3, seconds: float) -> void:
	var hand := _hands[_primary]
	var motion := _motion()
	motion.tween_property(hand, "global_position", _hand_position(_primary, at), seconds * _clock)
	await motion.finished

func _move(at: Vector3, seconds: float, alpha: float = 1.0) -> void:
	var delta := at - _point
	var motion := _motion().set_parallel()
	motion.tween_property(_prop, "global_position", at, seconds * _clock)
	motion.tween_property(_prop, "modulate:a", alpha, seconds * _clock)
	if _part.visible:
		motion.tween_property(_part, "global_position", _part.global_position + delta, seconds * _clock)
	for hand in _hands:
		if hand.visible:
			motion.tween_property(hand, "global_position", hand.global_position + delta, seconds * _clock)
			motion.tween_property(hand, "modulate:a", alpha, seconds * _clock)
	_point = at
	await motion.finished

func _tilt(angle: float, seconds: float, pose: int) -> void:
	_set_hand(_primary, pose, _point)
	var motion := _motion().set_parallel()
	motion.tween_property(_prop, "rotation:z", angle, seconds * _clock)
	motion.tween_property(_hands[_primary], "rotation:z", angle * 0.24, seconds * _clock)
	await motion.finished

func _open_top(fraction: float, seconds: float) -> void:
	var tex := _prop.texture
	var height := tex.get_height() * fraction
	var cap := AtlasTexture.new()
	cap.atlas = tex
	cap.region = Rect2(0, 0, tex.get_width(), height)
	var body := AtlasTexture.new()
	body.atlas = tex
	body.region = Rect2(0, height, tex.get_width(), tex.get_height() - height)
	body.margin = Rect2(0, height, 0, height)
	_prop.texture = body
	_part.texture = cap
	_part.pixel_size = _prop.pixel_size
	_part.global_position = _point + _camera.global_basis.y * ((tex.get_height() - height) * _part.pixel_size * 0.5)
	_set_hand(1 - _primary, PINCH, _part.global_position)
	_part.show()
	var side := -1.0 if 1 - _primary == 0 else 1.0
	var offset := _camera.global_basis * Vector3(side * 0.23, 0.12, 0)
	var motion := _motion().set_parallel()
	motion.tween_property(_part, "global_position", _part.global_position + offset, seconds * _clock)
	motion.tween_property(_hands[1 - _primary], "global_position", _hands[1 - _primary].global_position + offset, seconds * _clock)
	motion.tween_property(_part, "rotation:z", 0.7, seconds * _clock)
	await motion.finished

func _close_top() -> void:
	var motion := _motion().set_parallel()
	motion.tween_property(_part, "global_position", _point + _camera.global_basis.y * 0.16, 0.40 * _clock)
	motion.tween_property(_part, "rotation:z", 0.0, 0.40 * _clock)
	motion.tween_property(_hands[1 - _primary], "global_position",
		_hand_position(1 - _primary, _point + _camera.global_basis.y * 0.16), 0.40 * _clock)
	motion.tween_property(_prop, "rotation:z", 0.0, 0.40 * _clock)
	await motion.finished
	var body: AtlasTexture = _prop.texture
	_prop.texture = body.atlas
	_part.hide()

func _pour_at_contact(tint: Color, seconds: float) -> void:
	var right := _camera.global_basis.x
	_close_up(_contact + Vector3.UP * 0.20, _detail_distance + 0.30, 0.46 * _clock)
	await _move(_contact + right * 0.28 + Vector3.UP * 0.38, 0.48)
	await _tilt(0.96, 0.48, GRIP)
	var neck := _camera.global_basis * Vector3(-0.15, 0.10, 0)
	var origin := _point + neck
	for index in range(4):
		var drop := _bead(tint, 0.021 + index * 0.002, origin)
		var motion := _motion()
		var landing := _contact + right * index * 0.019
		motion.tween_property(drop, "global_position", landing, seconds * _clock * 0.58)
		motion.tween_property(drop, "scale", Vector3.ZERO, 0.13 * _clock)
		motion.tween_callback(drop.queue_free)
		await _hold(seconds * 0.23)
	await _hold(seconds * 0.37)

func _release_ball(tint: Color, capsule: bool) -> void:
	var ball := _bead(tint, 0.051, _point)
	if capsule:
		ball.scale.x = 1.6
	var motion := _motion()
	var destination := _point + Vector3(0.14, -0.20, 0.02) if capsule else _contact
	motion.tween_property(ball, "global_position", destination, 0.54 * _clock)
	motion.tween_property(ball, "scale", Vector3.ZERO, 0.22 * _clock)
	await motion.finished
	ball.queue_free()

func _flip_card() -> void:
	var mirror := _motion()
	mirror.tween_property(_prop, "scale:x", 0.07, 0.26 * _clock)
	mirror.tween_callback(func() -> void: _prop.flip_h = not _prop.flip_h)
	mirror.tween_property(_prop, "scale:x", 1.0, 0.26 * _clock)
	await mirror.finished

func _bead(tint: Color, radius: float, at: Vector3) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.roughness = 0.36
	material.emission_enabled = true
	material.emission = tint
	material.emission_energy_multiplier = 0.24
	var bead := MeshInstance3D.new()
	bead.mesh = mesh
	bead.material_override = material
	add_child(bead)
	bead.global_position = at
	return bead

func _motion() -> Tween:
	return create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func _hold(seconds: float) -> void:
	await get_tree().create_timer(seconds * _clock, false).timeout
