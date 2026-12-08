extends Node3D

const WOOD = preload("res://resources/match/workshop_wood.tres")
const FELT = preload("res://resources/match/workshop_felt.tres")
const SURFACE_Y := 1.064
const HALF_FELT := Vector2(3.34, 2.43)
const FELT_CORNER_RADIUS := 0.72

var brass := StandardMaterial3D.new()
var iron := StandardMaterial3D.new()

func build() -> void:
	brass.albedo_color = Color("#997a43")
	brass.metallic = 0.52
	brass.roughness = 0.55
	iron.albedo_color = Color("#333c36")
	iron.metallic = 0.48
	iron.roughness = 0.66
	_layer(Vector2(3.43, 2.50), 0.80, 0.50, 0.82, WOOD)
	_layer(Vector2(3.54, 2.59), 0.95, 0.76, 0.90, WOOD)
	_layer(Vector2(3.49, 2.54), 0.962, 0.95, 0.87, brass)
	_layer(Vector2(3.48, 2.53), 1.09, 0.962, 0.86, WOOD, HALF_FELT)
	_layer(HALF_FELT, SURFACE_Y, 0.88, FELT_CORNER_RADIUS, FELT)

func _layer(half: Vector2, top: float, bottom: float, radius: float,
		material: Material, opening: Vector2 = Vector2.ZERO) -> void:
	var outline := _outline(half, radius)
	var inner := _outline(opening, radius - (half.x - opening.x)) if opening != Vector2.ZERO else PackedVector2Array()
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in range(outline.size()):
		var a := outline[index]
		var b := outline[(index + 1) % outline.size()]
		var normal := Vector3(b.y - a.y, 0, a.x - b.x).normalized()
		_quad(mesh, Vector3(a.x, bottom, a.y), Vector3(b.x, bottom, b.y),
			Vector3(b.x, top, b.y), Vector3(a.x, top, a.y), normal)
		if not inner.is_empty():
			var c := inner[index]
			var d := inner[(index + 1) % outline.size()]
			_top(mesh, PackedVector2Array([a, b, d, c]), top, half)
			_quad(mesh, Vector3(d.x, bottom, d.y), Vector3(c.x, bottom, c.y),
				Vector3(c.x, top, c.y), Vector3(d.x, top, d.y), -normal)
	if inner.is_empty():
		_top(mesh, outline, top, half)
	part(mesh.commit(), self, Vector3.ZERO, material)

func _outline(half: Vector2, radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for corner in range(4):
		var axis := Vector2.from_angle((corner + 0.5) * PI * 0.5).sign()
		var center := axis * (half - Vector2.ONE * radius)
		for step in range(13):
			var angle := (corner + step / 12.0) * PI * 0.5
			points.append(center + Vector2.from_angle(angle) * radius)
	return points

func _top(mesh: SurfaceTool, polygon: PackedVector2Array, y: float, half: Vector2) -> void:
	if Geometry2D.is_polygon_clockwise(polygon):
		polygon.reverse()
	for index in Geometry2D.triangulate_polygon(polygon):
		var point := polygon[index]
		mesh.set_normal(Vector3.UP)
		mesh.set_uv((point / half + Vector2.ONE) * 0.5)
		mesh.add_vertex(Vector3(point.x, y, point.y))

func _quad(mesh: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3) -> void:
	var vertices: Array[Vector3] = [a, b, c, d]
	var uvs := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
	for index in [0, 1, 2, 0, 2, 3]:
		mesh.set_normal(normal)
		mesh.set_uv(uvs[index])
		mesh.add_vertex(vertices[index])

func part(mesh: Mesh, parent: Node3D, at: Vector3, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	parent.add_child(node)
	return node

func block(size: Vector3, parent: Node3D, at: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return part(mesh, parent, at, material)

func disk(radius: float, thickness: float, parent: Node3D, y: float, material: Material) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = thickness
	mesh.radial_segments = 96
	mesh.rings = 0
	part(mesh, parent, Vector3.UP * y, material)
