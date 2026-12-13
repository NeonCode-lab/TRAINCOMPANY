extends Node3D
## Prototype awal: dunia 3D dengan langit, matahari, tanah, dan sepotong rel.

const RAIL_GAUGE := 1.435  # meter, lebar rel standar internasional


func _ready() -> void:
	_setup_environment()
	_build_ground()
	_build_track(40.0)
	var cam := Camera3D.new()
	add_child(cam)
	cam.position = Vector3(6, 4, 10)
	cam.look_at(Vector3.ZERO)


func _setup_environment() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	sun.shadow_enabled = true
	add_child(sun)

	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)


func _build_ground() -> void:
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(200, 200)
	ground.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.25, 0.3, 0.2)
	mat.roughness = 1.0
	ground.material_override = mat
	add_child(ground)


func _build_track(length: float) -> void:
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.55, 0.55, 0.58)
	steel.metallic = 0.9
	steel.roughness = 0.35
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.25, 0.17, 0.1)
	wood.roughness = 0.9

	for side in [-1, 1]:
		var rail := MeshInstance3D.new()
		var rail_mesh := BoxMesh.new()
		rail_mesh.size = Vector3(0.07, 0.17, length)
		rail.mesh = rail_mesh
		rail.material_override = steel
		rail.position = Vector3(side * RAIL_GAUGE / 2.0, 0.25, 0)
		add_child(rail)

	var count := int(length / 0.6)
	for i in count:
		var sleeper := MeshInstance3D.new()
		var sleeper_mesh := BoxMesh.new()
		sleeper_mesh.size = Vector3(2.6, 0.2, 0.25)
		sleeper.mesh = sleeper_mesh
		sleeper.material_override = wood
		sleeper.position = Vector3(0, 0.1, -length / 2.0 + i * 0.6)
		add_child(sleeper)
