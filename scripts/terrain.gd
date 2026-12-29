class_name Terrain
extends Node3D
## Medan 3D berbasis heightmap yang bisa dibentuk pemain: naikkan, turunkan, ratakan, haluskan.

enum Brush { RAISE, LOWER, FLATTEN, SMOOTH }

const SIZE := 600.0
const RES := 201
const STEP := SIZE / (RES - 1)
const HALF := SIZE / 2.0
const MIN_H := -8.0
const MAX_H := 40.0
const CORRIDOR_CORE := 3.5   # lebar rata penuh dari sumbu rel (m)
const CORRIDOR_EDGE := 8.0   # lebar lereng timbunan/galian (m)

var heights := PackedFloat32Array()

var _mesh_instance := MeshInstance3D.new()
var _dirty := true


func _ready() -> void:
	heights.resize(RES * RES)
	heights.fill(0.0)
	var mat := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform float texture_scale = 0.22;
varying vec3 world_pos;
varying vec3 world_normal;

float hash21(vec2 p) {
    p = fract(p * vec2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
               mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0)), f.x), f.y);
}

void vertex() {
    world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
    float n1 = noise2(world_pos.xz * texture_scale);
    float n2 = noise2(world_pos.xz * texture_scale * 3.7);
    float variation = (n1 - 0.5) * 0.16 + (n2 - 0.5) * 0.07;
    vec3 grass = vec3(0.105, 0.19, 0.075);
    vec3 dry_grass = vec3(0.28, 0.25, 0.14);
    vec3 soil = vec3(0.24, 0.20, 0.14);
    float height_mix = clamp(world_pos.y / 24.0, 0.0, 1.0);
    vec3 base = mix(grass, dry_grass, height_mix);
    float slope = 1.0 - clamp(world_normal.y, 0.0, 1.0);
    base = mix(base, soil, smoothstep(0.12, 0.48, slope) * 0.75);
    ALBEDO = max(base + vec3(variation), vec3(0.015));
    ROUGHNESS = 0.96;
}
"""
	mat.shader = shader
	_mesh_instance.material_override = mat
	add_child(_mesh_instance)
	rebuild_mesh()


func reset_heightmap() -> void:
	heights.fill(0.0)
	_dirty = true


func _process(_delta: float) -> void:
	if _dirty:
		rebuild_mesh()


func height_at(x: float, z: float) -> float:
	var gx := clampf((x + HALF) / STEP, 0.0, RES - 1.001)
	var gz := clampf((z + HALF) / STEP, 0.0, RES - 1.001)
	var ix := int(gx)
	var iz := int(gz)
	var fx := gx - ix
	var fz := gz - iz
	var h00 := heights[iz * RES + ix]
	var h10 := heights[iz * RES + ix + 1]
	var h01 := heights[(iz + 1) * RES + ix]
	var h11 := heights[(iz + 1) * RES + ix + 1]
	return lerpf(lerpf(h00, h10, fx), lerpf(h01, h11, fx), fz)


## Titik tembus sinar ke permukaan tanah (Vector3), atau null kalau tidak kena.
func raycast(origin: Vector3, dir: Vector3) -> Variant:
	var t := 0.0
	var prev_t := 0.0
	while t < 700.0:
		var p := origin + dir * t
		if absf(p.x) <= HALF and absf(p.z) <= HALF and p.y <= height_at(p.x, p.z):
			var lo := prev_t
			var hi := t
			for i in 8:
				var mid := (lo + hi) * 0.5
				var q := origin + dir * mid
				if q.y <= height_at(q.x, q.z):
					hi = mid
				else:
					lo = mid
			return origin + dir * hi
		prev_t = t
		t += 1.0
	return null


func brush(mode: int, center: Vector3, radius: float, amount: float) -> void:
	var base := height_at(center.x, center.z)
	var cx := int(round((center.x + HALF) / STEP))
	var cz := int(round((center.z + HALF) / STEP))
	var n := int(ceil(radius / STEP))
	for iz in range(maxi(cz - n, 0), mini(cz + n, RES - 1) + 1):
		for ix in range(maxi(cx - n, 0), mini(cx + n, RES - 1) + 1):
			var d := Vector2(ix * STEP - HALF - center.x, iz * STEP - HALF - center.z).length()
			if d > radius:
				continue
			var w := 1.0 - smoothstep(0.0, radius, d)
			var i := iz * RES + ix
			var h := heights[i]
			match mode:
				Brush.RAISE:
					h += amount * w
				Brush.LOWER:
					h -= amount * w
				Brush.FLATTEN:
					h = lerpf(h, base, clampf(w * 1.5, 0.0, 1.0))
				Brush.SMOOTH:
					var avg := (heights[iz * RES + maxi(ix - 1, 0)] + heights[iz * RES + mini(ix + 1, RES - 1)] + heights[maxi(iz - 1, 0) * RES + ix] + heights[mini(iz + 1, RES - 1) * RES + ix]) * 0.25
					h = lerpf(h, avg, clampf(w, 0.0, 1.0) * 0.7)
			heights[i] = clampf(h, MIN_H, MAX_H)
	_dirty = true


## Ratakan tanah di bawah rel (galian/timbunan). core_only = hanya bagian tengah, tanpa lereng.
func flatten_edges(edge_list: Array, core_only := false) -> void:
	var best := {}
	for edge in edge_list:
		var s := 0.0
		while s <= edge.length + 0.01:
			var p: Vector3 = edge.point_at(s)
			_collect(best, p.x, p.z, p.y - 0.1, core_only)
			s += 1.0
	for i in best:
		var v: Vector2 = best[i]
		heights[i] = lerpf(heights[i], v.y, v.x)
	_dirty = true


func _collect(best: Dictionary, x: float, z: float, target: float, core_only: bool) -> void:
	var cx := int(round((x + HALF) / STEP))
	var cz := int(round((z + HALF) / STEP))
	var n := int(ceil(CORRIDOR_EDGE / STEP))
	for iz in range(maxi(cz - n, 0), mini(cz + n, RES - 1) + 1):
		for ix in range(maxi(cx - n, 0), mini(cx + n, RES - 1) + 1):
			var d := Vector2(ix * STEP - HALF - x, iz * STEP - HALF - z).length()
			var w := 1.0 - smoothstep(CORRIDOR_CORE, CORRIDOR_EDGE, d)
			if core_only:
				w = 1.0 if d <= CORRIDOR_CORE else 0.0
			if w <= 0.0:
				continue
			var i := iz * RES + ix
			if not best.has(i) or best[i].x < w:
				best[i] = Vector2(w, target)


func rebuild_mesh() -> void:
	_dirty = false
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	verts.resize(RES * RES)
	normals.resize(RES * RES)
	colors.resize(RES * RES)
	var grass := Color(0.27, 0.36, 0.18)
	var dry := Color(0.42, 0.40, 0.30)
	var rock := Color(0.45, 0.43, 0.40)
	for iz in RES:
		for ix in RES:
			var i := iz * RES + ix
			var h := heights[i]
			var hl := heights[iz * RES + maxi(ix - 1, 0)]
			var hr := heights[iz * RES + mini(ix + 1, RES - 1)]
			var hd := heights[maxi(iz - 1, 0) * RES + ix]
			var hu := heights[mini(iz + 1, RES - 1) * RES + ix]
			verts[i] = Vector3(ix * STEP - HALF, h, iz * STEP - HALF)
			var n := Vector3(hl - hr, 2.0 * STEP, hd - hu).normalized()
			normals[i] = n
			var c := grass.lerp(dry, clampf(h / 10.0, 0.0, 1.0))
			c = c.lerp(rock, clampf((1.0 - n.y) * 6.0, 0.0, 1.0))
			var jitter := fposmod(sin(float(i) * 12.9898) * 43758.5453, 1.0) * 0.08 - 0.04
			colors[i] = Color(c.r + jitter, c.g + jitter, c.b + jitter)
	var idx := PackedInt32Array()
	idx.resize((RES - 1) * (RES - 1) * 6)
	var k := 0
	for iz in RES - 1:
		for ix in RES - 1:
			var i00 := iz * RES + ix
			var i10 := i00 + 1
			var i01 := i00 + RES
			var i11 := i01 + 1
			idx[k] = i00
			idx[k + 1] = i10
			idx[k + 2] = i01
			idx[k + 3] = i10
			idx[k + 4] = i11
			idx[k + 5] = i01
			k += 6
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_mesh_instance.mesh = mesh
