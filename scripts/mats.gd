class_name Mats
## Material library (cached).

static var _cache := {}

static func pbr(tex: String, scale := 1.0, metallic := 0.0, tint := Color.WHITE, normal := 1.0) -> StandardMaterial3D:
	var key := "%s|%s|%s|%s" % [tex, scale, metallic, tint]
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/textures/%s_a.jpg" % tex)
	m.albedo_color = tint
	m.normal_enabled = true
	m.normal_texture = load("res://assets/textures/%s_n.png" % tex)
	m.normal_scale = normal
	m.roughness_texture = load("res://assets/textures/%s_r.jpg" % tex)
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.roughness = 1.0
	m.metallic = metallic
	m.metallic_specular = 0.45
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * scale
	m.uv1_triplanar_sharpness = 4.0
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_cache[key] = m
	return m

## Same texture but mapped in object space (for things that move, like doors).
static func local(tex: String, scale := 1.0, metallic := 0.0, tint := Color.WHITE) -> StandardMaterial3D:
	var key := "L|%s|%s|%s|%s" % [tex, scale, metallic, tint]
	if not _cache.has(key):
		var m: StandardMaterial3D = pbr(tex, scale, metallic, tint).duplicate()
		m.uv1_world_triplanar = false
		_cache[key] = m
	return _cache[key]

static func flat(color: Color, rough := 0.8, metallic := 0.0) -> StandardMaterial3D:
	var key := "F|%s|%s|%s" % [color, rough, metallic]
	if not _cache.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = rough
		m.metallic = metallic
		if color.a < 1.0:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_cache[key] = m
	return _cache[key]

## Emissive material (never cached: lights flicker it individually).
static func glow(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color * 0.25
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m
