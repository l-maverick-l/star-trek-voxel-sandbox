class_name CelestialSky
extends Node3D
## Renders massive, genuinely off-world Star Trek skies for all 57 planets:
## - Opaque crescent-shaded planets & moons (proper depth buffer so rings pass BEHIND the planet!)
## - Multi-band translucent planetary rings with real planetary shadow casting
## - Daytime atmospheric sky-scattering haze so distant planets & colossal orbital ships feel miles up in space
## - Multi-layered drifting cloud deck floating BETWEEN the playable world and the orbital sky!

var _sun_dir: Vector3 = Vector3(0.4, 0.7, 0.5).normalized()
var _sky_horizon_col: Color = Color("#7dd3fc")
var _day_factor: float = 0.85
var _planet_mats: Array[ShaderMaterial] = []
var _ring_mats: Array[ShaderMaterial] = []
var _ship_mats: Array[ShaderMaterial] = []
var _cloud_mats: Array[ShaderMaterial] = []
var _drifting_ships: Array[Dictionary] = []
var _time: float = 0.0

const PLANET_SHADER_CODE := """
shader_type spatial;
// OPAQUE + depth_draw_always guarantees the planet writes to the depth buffer
// so rings passing behind the planet are 100% cleanly occluded!
render_mode unshaded, fog_disabled, cull_back, depth_draw_always;

uniform vec3 color_a : source_color = vec3(0.25, 0.55, 0.85);
uniform vec3 color_b : source_color = vec3(0.75, 0.88, 0.96);
uniform vec3 atmo_color : source_color = vec3(0.45, 0.82, 1.0);
uniform vec3 sky_haze : source_color = vec3(0.48, 0.72, 0.92);
uniform float day_factor = 0.85;
uniform vec3 sun_dir = vec3(0.4, 0.7, 0.5);
uniform float band_freq = 8.0;
uniform float swirl = 1.6;
uniform float seed_offset = 0.0;
uniform float emissive_cracks = 0.0;

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.1, 0.2, 0.3));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise3(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(hash3(i + vec3(0,0,0)), hash3(i + vec3(1,0,0)), f.x),
			mix(hash3(i + vec3(0,1,0)), hash3(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(hash3(i + vec3(0,0,1)), hash3(i + vec3(1,0,1)), f.x),
			mix(hash3(i + vec3(0,1,1)), hash3(i + vec3(1,1,1)), f.x), f.y),
		f.z);
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(n, 0.0)).xyz);
	vec3 p = wn * 3.5 + vec3(seed_offset);
	float turb = noise3(p) * 0.65 + noise3(p * 2.4) * 0.35;
	float bands = sin((wn.y * band_freq + turb * swirl) * 3.14159) * 0.5 + 0.5;
	vec3 surf = mix(color_a, color_b, clamp(bands * 0.72 + turb * 0.35, 0.0, 1.0));

	// Real sun-lit crescent terminator
	float ndl = dot(wn, normalize(sun_dir));
	float lit = smoothstep(-0.15, 0.35, ndl);
	vec3 lit_planet = surf * mix(0.06, 1.12, lit);

	// Atmospheric Fresnel limb glow on the sunlit edge
	float fres = pow(1.0 - max(dot(normalize(VIEW), n), 0.0), 3.0);
	lit_planet += atmo_color * fres * (0.15 + 0.75 * lit);

	// Optional molten/shatter fissures (e.g., Praxis)
	if (emissive_cracks > 0.01) {
		float cr = smoothstep(0.66, 0.74, abs(sin(wn.x * 11.0 + turb * 5.0) * cos(wn.y * 9.0 - turb * 4.0)));
		lit_planet += vec3(1.0, 0.42, 0.08) * cr * emissive_cracks * 1.9;
	}

	// REAL daytime atmospheric scattering: the planet sits BEHIND our sky's atmosphere,
	// so the dark crescent blends naturally into the sky haze just like the Moon in daytime!
	vec3 atmo_veil = sky_haze * (0.28 + 0.42 * day_factor);
	vec3 final_col = mix(lit_planet, max(lit_planet, atmo_veil), 0.55 * day_factor);
	// Soft aerial haze wash so it feels thousands of kilometers away
	final_col = mix(final_col, sky_haze, 0.24 * day_factor + 0.08);
	ALBEDO = final_col;
}
"""

const RING_SHADER_CODE := """
shader_type spatial;
// Proper depth testing (default depth_test_enabled) against the opaque planet sphere!
render_mode unshaded, fog_disabled, cull_disabled, blend_mix, depth_draw_never;

uniform vec3 ring_color_a : source_color = vec3(0.85, 0.90, 0.98);
uniform vec3 ring_color_b : source_color = vec3(0.45, 0.68, 0.88);
uniform vec3 sky_haze : source_color = vec3(0.48, 0.72, 0.92);
uniform vec3 planet_center = vec3(0.0);
uniform float planet_radius = 100.0;
uniform vec3 sun_dir = vec3(0.4, 0.7, 0.5);
uniform float day_factor = 0.85;
uniform float inner_r = 0.52;
uniform float outer_r = 1.0;

varying vec3 v_world_pos;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 centered = (UV - vec2(0.5)) * 2.0;
	float r = length(centered);
	if (r < inner_r || r > outer_r) {
		discard;
	}
	float t = (r - inner_r) / max(outer_r - inner_r, 0.001);
	float bands = sin(t * 42.0) * 0.5 + 0.5;
	float fine = sin(t * 130.0) * 0.5 + 0.5;
	float gap = 1.0 - smoothstep(0.57, 0.60, t) * (1.0 - smoothstep(0.65, 0.68, t));
	float edge_fade = smoothstep(0.0, 0.08, t) * (1.0 - smoothstep(0.88, 1.0, t));

	// Cast real planetary shadow onto the section of the ring behind the planet from the sun!
	vec3 rel = v_world_pos - planet_center;
	vec3 sdir = normalize(sun_dir);
	float proj = dot(rel, sdir);
	float shadow = 1.0;
	if (proj < 0.0) {
		float perp_dist = length(rel - sdir * proj);
		shadow = smoothstep(planet_radius * 0.92, planet_radius * 1.06, perp_dist);
	}

	vec3 rcol = mix(ring_color_a, ring_color_b, bands * 0.7 + fine * 0.3) * mix(0.22, 1.15, shadow);
	rcol = mix(rcol, sky_haze, 0.22 * day_factor);
	ALBEDO = rcol;
	ALPHA = clamp((0.24 + bands * 0.44 + fine * 0.16) * gap * edge_fade * mix(0.45, 1.0, shadow), 0.0, 0.82);
}
"""

const ORBITAL_SHIP_SHADER_CODE := """
shader_type spatial;
// Renders gigantic orbital starships with realistic atmospheric haze & rim lighting
// so they feel miles up in high orbit rather than nearby props!
render_mode unshaded, fog_disabled, cull_back, depth_draw_always;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform bool has_albedo = false;
uniform sampler2D emission_tex : source_color, filter_linear_mipmap;
uniform bool has_emission_tex = false;
uniform vec3 base_color : source_color = vec3(0.75, 0.78, 0.82);
uniform vec3 emission_color : source_color = vec3(0.0);
uniform float emission_strength = 0.0;
uniform vec3 sun_dir = vec3(0.4, 0.7, 0.5);
uniform vec3 sky_haze : source_color = vec3(0.5, 0.7, 0.9);
uniform float day_factor = 0.85;

void fragment() {
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(normalize(NORMAL), 0.0)).xyz);
	vec3 tex = has_albedo ? texture(albedo_tex, UV * 2.0).rgb : vec3(1.0);
	vec3 col = tex * base_color;

	float ndl = dot(wn, normalize(sun_dir));
	float lit = smoothstep(-0.25, 0.45, ndl);
	vec3 shaded = col * mix(0.20, 1.08, lit);

	// Soft upper-atmosphere rim highlight
	float fres = pow(1.0 - max(dot(normalize(VIEW), normalize(NORMAL)), 0.0), 2.8);
	shaded += sky_haze * fres * 0.30;

	// Atmospheric haze veil pushes the colossal ship visually into high orbit!
	shaded = mix(shaded, sky_haze, 0.32 * day_factor + 0.14);

	// Emissive warp nacelles / windows / Borg conduits punch cleanly through the haze using their actual emission texture!
	vec3 em_sample = has_emission_tex ? texture(emission_tex, UV * 2.0).rgb : vec3(1.0);
	shaded += em_sample * emission_color * emission_strength * 0.72;
	ALBEDO = shaded;
}
"""

const CLOUD_SHADER_CODE := """
shader_type spatial;
// Soft drifting volumetric-style cloud deck floating BETWEEN the playable world and orbital sky!
render_mode unshaded, fog_disabled, cull_disabled, blend_mix, depth_draw_never;

uniform vec3 cloud_lit : source_color = vec3(0.95, 0.96, 0.98);
uniform vec3 cloud_shadow : source_color = vec3(0.55, 0.66, 0.78);
uniform float time_sec = 0.0;
uniform float coverage = 0.48;
uniform float opacity = 0.62;
uniform float scale_uv = 5.5;
uniform vec2 wind_dir = vec2(0.012, 0.006);

float hash2(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash2(i);
	float b = hash2(i + vec2(1.0, 0.0));
	float c = hash2(i + vec2(0.0, 1.0));
	float d = hash2(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 4; i++) {
		v += noise2(p) * amp;
		p = p * 2.05 + vec2(17.1, 31.7);
		amp *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 centered = (UV - vec2(0.5)) * 2.0;
	float radial = length(centered);
	if (radial > 1.0) {
		discard;
	}
	vec2 p = UV * scale_uv + wind_dir * time_sec;
	float n1 = fbm(p);
	float n2 = fbm(p * 1.9 - wind_dir * time_sec * 0.6);
	float d = smoothstep(coverage, coverage + 0.32, n1 * 0.72 + n2 * 0.28);
	// Soft horizon fade so cloud canopy merges seamlessly into the horizon haze
	float horizon_fade = 1.0 - smoothstep(0.58, 1.0, radial);
	vec3 col = mix(cloud_shadow, cloud_lit, smoothstep(0.2, 0.85, n1));
	ALBEDO = col;
	ALPHA = clamp(d * horizon_fade * opacity, 0.0, 0.88);
}
"""

var _planet_shader: Shader
var _ring_shader: Shader
var _ship_shader: Shader
var _cloud_shader: Shader


func _ready() -> void:
	_planet_shader = Shader.new()
	_planet_shader.code = PLANET_SHADER_CODE
	_ring_shader = Shader.new()
	_ring_shader.code = RING_SHADER_CODE
	_ship_shader = Shader.new()
	_ship_shader.code = ORBITAL_SHIP_SHADER_CODE
	_cloud_shader = Shader.new()
	_cloud_shader.code = CLOUD_SHADER_CODE


func _process(delta: float) -> void:
	_time += delta
	for cm in _cloud_mats:
		if cm != null:
			cm.set_shader_parameter("time_sec", _time)
	for entry in _drifting_ships:
		var node: Node3D = entry["node"]
		if not is_instance_valid(node):
			continue
		var base_pos: Vector3 = entry["base_pos"]
		var drift_axis: Vector3 = entry["drift_axis"]
		var bob := sin(_time * 0.18 + float(entry["phase"])) * 4.0
		node.position = base_pos + drift_axis * (sin(_time * 0.025 + float(entry["phase"])) * 32.0) + Vector3(0, bob, 0)
		node.rotation.y = float(entry["base_yaw"]) + sin(_time * 0.04 + float(entry["phase"])) * 0.05


func update_lighting(sun_dir: Vector3, sky_haze: Color, day_factor: float) -> void:
	_sun_dir = sun_dir.normalized()
	_sky_horizon_col = sky_haze
	_day_factor = clampf(day_factor, 0.0, 1.0)
	for sm in _planet_mats:
		if sm != null:
			sm.set_shader_parameter("sun_dir", _sun_dir)
			sm.set_shader_parameter("sky_haze", _sky_horizon_col)
			sm.set_shader_parameter("day_factor", _day_factor)
	for rm in _ring_mats:
		if rm != null:
			rm.set_shader_parameter("sun_dir", _sun_dir)
			rm.set_shader_parameter("sky_haze", _sky_horizon_col)
			rm.set_shader_parameter("day_factor", _day_factor)
	for shm in _ship_mats:
		if shm != null:
			shm.set_shader_parameter("sun_dir", _sun_dir)
			shm.set_shader_parameter("sky_haze", _sky_horizon_col)
			shm.set_shader_parameter("day_factor", _day_factor)
	for cm in _cloud_mats:
		if cm != null:
			cm.set_shader_parameter("cloud_lit", _sky_horizon_col.lightened(0.45 * _day_factor + 0.08))
			cm.set_shader_parameter("cloud_shadow", _sky_horizon_col.darkened(0.35 + 0.35 * (1.0 - _day_factor)))


func build_for_planet(planet_def: Dictionary) -> void:
	for c in get_children():
		c.queue_free()
	_planet_mats.clear()
	_ring_mats.clear()
	_ship_mats.clear()
	_cloud_mats.clear()
	_drifting_ships.clear()

	if _planet_shader == null:
		_ready()

	var pid := String(planet_def.get("id", "earth"))
	var faction := String(planet_def.get("faction", "Federation"))
	var env_c: Dictionary = planet_def.get("environment", {})
	_sky_horizon_col = Color(String(env_c.get("fog_hex", "#7dd3fc")))
	var seed_val := absi(hash(pid)) + 777
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	# 1. Multi-layered drifting atmospheric clouds floating ABOVE the 128m build ceiling (y=148..198)
	# and IN FRONT OF the colossal distant planets & orbital ships (dist=480..950)!
	_add_cloud_deck(148.0, 1180.0, 0.46, 0.56, 6.2, Vector2(0.011, 0.005))
	_add_cloud_deck(198.0, 1520.0, 0.52, 0.38, 4.2, Vector2(-0.007, 0.009))

	# 2. Colossal, genuinely off-world orbital bodies & megaships (distances 450m - 950m!)
	match pid:
		"andoria":
			# Colossal ringed blue gas giant dominating half the heavens behind the cloud deck!
			_add_planet(Vector3(-420, 410, -680), 265.0, Color("#1d4ed8"), Color("#bae6fd"), Color("#7dd3fc"), 10.0, true, Vector3(0.42, 0.12, -0.34), Color("#e0f2fe"), Color("#38bdf8"), 0.0, 1.3)
			_add_planet(Vector3(380, 350, -760), 54.0, Color("#94a3b8"), Color("#e2e8f0"), Color("#bae6fd"), 4.0, false)
			_add_planet(Vector3(-60, 560, -820), 30.0, Color("#60a5fa"), Color("#dbeafe"), Color("#93c5fd"), 5.0, false)
		"vulcan":
			# T'Khut — massive sister world looming behind Vulcan's desert haze + giant Suurok cruiser
			_add_planet(Vector3(360, 390, -690), 225.0, Color("#7c2d12"), Color("#fdba74"), Color("#f97316"), 7.0, false, Vector3.ZERO, Color.WHITE, Color.WHITE, 0.30, 2.7)
			_add_giant_ship("vulcan_suurok", Vector3(-310, 290, -520), 82.0, 0.55)
		"earth":
			# High-orbit Moon + gigantic Enterprise-D & Earth Spacedock above the clouds!
			_add_planet(Vector3(460, 410, -780), 74.0, Color("#9ca3af"), Color("#e5e7eb"), Color("#cbd5e1"), 3.0, false, Vector3.ZERO, Color.WHITE, Color.WHITE, 0.0, 4.1)
			_add_giant_ship("uss_enterprise_d", Vector3(-260, 270, -490), 88.0, 0.62)
			_add_giant_ship("spacedock_one", Vector3(190, 360, -660), 72.0, 0.0)
		"bajor":
			# Deep Space 9 towering in high orbit + ringed golden gas giant & moon!
			_add_giant_ship("deep_space_9", Vector3(-240, 300, -480), 84.0, 0.35)
			_add_planet(Vector3(410, 370, -730), 145.0, Color("#b45309"), Color("#fde68a"), Color("#fbbf24"), 6.0, true, Vector3(0.45, 0.0, 0.28), Color("#fef3c7"), Color("#d97706"), 0.0, 5.2)
			_add_planet(Vector3(120, 500, -810), 42.0, Color("#d6c5b3"), Color("#f5e4c3"), Color("#fef3c7"), 4.0, false)
		"qonos":
			# Massive shattered glowing Praxis + colossal Imperial Negh'Var dreadnought above the clouds!
			_add_planet(Vector3(-390, 380, -680), 185.0, Color("#27191c"), Color("#5c383d"), Color("#ef4444"), 6.0, true, Vector3(0.46, 0.08, -0.32), Color("#fca5a5"), Color("#991b1b"), 1.0, 6.4)
			_add_giant_ship("klingon_neghvar", Vector3(280, 290, -480), 96.0, -0.52)
		"romulus":
			_add_planet(Vector3(410, 400, -720), 185.0, Color("#181e22"), Color("#38524b"), Color("#10b981"), 5.0, false, Vector3.ZERO, Color.WHITE, Color.WHITE, 0.22, 7.1)
			_add_giant_ship("romulan_dderidex", Vector3(-250, 280, -470), 98.0, 0.45)
		"remus":
			_add_planet(Vector3(-380, 410, -680), 245.0, Color("#0f523e"), Color("#6ee7b7"), Color("#34d399"), 8.0, false, Vector3.ZERO, Color.WHITE, Color.WHITE, 0.0, 8.2)
			_add_giant_ship("reman_scimitar", Vector3(260, 280, -480), 94.0, -0.60)
		"borg_unicomplex":
			# Planet-sized Borg Tactical Cube & Queen's Diamond towering through the green cloud deck!
			_add_giant_ship("borg_tactical_cube", Vector3(-210, 285, -450), 122.0, 0.42)
			_add_giant_ship("borg_diamond", Vector3(340, 360, -640), 74.0, -0.35)
		"risa":
			# Sweeping pastel ringed paradise gas giant + sunlit moon!
			_add_planet(Vector3(-340, 380, -700), 215.0, Color("#0284c7"), Color("#f9a8d4"), Color("#7dd3fc"), 9.0, true, Vector3(0.44, 0.08, 0.34), Color("#fef3c7"), Color("#38bdf8"), 0.0, 9.5)
			_add_planet(Vector3(360, 420, -760), 62.0, Color("#fde68a"), Color("#fbcfe8"), Color("#fde68a"), 4.0, false)
		"baku_briar_patch":
			_add_planet(Vector3(340, 390, -700), 210.0, Color("#b45309"), Color("#fef08a"), Color("#fde047"), 8.0, true, Vector3(0.42, 0.0, -0.30), Color("#fef9c3"), Color("#f59e0b"), 0.0, 10.1)
			_add_giant_ship("uss_enterprise_e", Vector3(-280, 290, -510), 86.0, 0.50)
		"cardassia_prime":
			_add_giant_ship("cardassian_keldon", Vector3(-240, 280, -470), 94.0, 0.48)
			_add_planet(Vector3(420, 380, -740), 130.0, Color("#785a3a"), Color("#d6c5b3"), Color("#f59e0b"), 6.0, false)
		"kurill_prime", "founders_homeworld":
			_add_giant_ship("jemhadar_dreadnought", Vector3(-230, 275, -460), 104.0, 0.40)
			_add_planet(Vector3(390, 400, -720), 205.0, Color("#4c1d95"), Color("#d8b4fe"), Color("#c084fc"), 9.0, true, Vector3(0.42, 0.0, 0.40), Color("#e9d5ff"), Color("#a855f7"), 0.0, 11.4)
		"caretaker_array", "ocampa":
			_add_giant_ship("caretaker_array_station", Vector3(-270, 340, -510), 106.0, 0.15)
			_add_giant_ship("uss_voyager", Vector3(310, 290, -520), 84.0, -0.50)
		"fluidic_space":
			_add_giant_ship("species8472_bioship", Vector3(-230, 280, -460), 108.0, 0.50)
			_add_giant_ship("species8472_bioship", Vector3(330, 360, -620), 76.0, -0.45)
		"voth_city_ship":
			_add_giant_ship("voth_city_ship_vessel", Vector3(-210, 290, -460), 114.0, 0.35)
		"krenim_space":
			_add_giant_ship("krenim_timeship", Vector3(-240, 280, -470), 102.0, 0.42)
			_add_planet(Vector3(410, 390, -730), 185.0, Color("#1e3a8a"), Color("#a5b4fc"), Color("#60a5fa"), 8.0, true, Vector3(0.45, 0.0, -0.35), Color("#bfdbfe"), Color("#6366f1"), 0.0, 12.8)
		"genesis_planet":
			_add_giant_ship("uss_enterprise_refit", Vector3(-250, 285, -490), 90.0, 0.55)
			_add_planet(Vector3(390, 390, -720), 170.0, Color("#14532d"), Color("#86efac"), Color("#4ade80"), 7.0, true, Vector3(0.38, 0.0, 0.36), Color("#dcfce7"), Color("#22c55e"), 0.0, 13.2)
		"veridian_iii":
			_add_planet(Vector3(-370, 380, -710), 220.0, Color("#1d4ed8"), Color("#fde68a"), Color("#93c5fd"), 8.0, true, Vector3(0.40, 0.0, -0.38), Color("#fef3c7"), Color("#60a5fa"), 0.0, 14.6)
			_add_giant_ship("uss_enterprise_d", Vector3(290, 290, -510), 88.0, -0.52)
		"sha_ka_ree":
			_add_planet(Vector3(-360, 400, -690), 250.0, Color("#581c87"), Color("#f472b6"), Color("#c084fc"), 11.0, true, Vector3(0.48, 0.0, 0.25), Color("#fae8ff"), Color("#e879f9"), 0.65, 15.9)
			_add_giant_ship("vger_cloud", Vector3(330, 340, -580), 86.0, -0.30)
		_:
			var roll := seed_val % 3
			var tint_a := Color(String(env_c.get("sky_mid", "#3b82f6"))).darkened(0.25)
			var tint_b := Color(String(env_c.get("sky_bot", "#e0f2fe"))).lightened(0.15)
			var atmo := Color(String(env_c.get("fog_hex", "#7dd3fc"))).lightened(0.25)
			if roll == 0:
				_add_planet(Vector3(-370, 390, -700), rng.randf_range(190.0, 260.0), tint_a, tint_b, atmo, rng.randf_range(6.0, 11.0), true, Vector3(rng.randf_range(0.32, 0.52), 0.0, rng.randf_range(-0.42, 0.42)), tint_b, atmo, 0.0, float(seed_val % 37))
				_add_planet(Vector3(380, 360, -750), rng.randf_range(50.0, 80.0), tint_b.darkened(0.2), tint_b, atmo, 4.0, false, Vector3.ZERO, Color.WHITE, Color.WHITE, 0.0, float((seed_val + 11) % 37))
			elif roll == 1:
				var ship_id := _pick_faction_ship(faction, seed_val)
				_add_giant_ship(ship_id, Vector3(-240, 285, -480), 94.0, rng.randf_range(-0.6, 0.6))
				_add_planet(Vector3(400, 380, -740), rng.randf_range(110.0, 165.0), tint_a, tint_b, atmo, 6.0, (seed_val % 2) == 0, Vector3(0.42, 0.0, 0.30), tint_b, atmo, 0.0, float(seed_val % 29))
			else:
				_add_planet(Vector3(-350, 400, -720), rng.randf_range(150.0, 210.0), tint_a, tint_b, atmo, 7.0, false, Vector3.ZERO, Color.WHITE, Color.WHITE, 0.0, float(seed_val % 41))
				_add_planet(Vector3(360, 350, -730), rng.randf_range(100.0, 145.0), tint_b.darkened(0.35), atmo, tint_b, 8.0, true, Vector3(0.42, 0.0, -0.35), tint_b, tint_a, 0.0, float((seed_val + 7) % 41))
				_add_planet(Vector3(40, 520, -820), 42.0, Color("#cbd5e1"), Color("#f8fafc"), atmo, 3.5, false)

	update_lighting(_sun_dir, _sky_horizon_col, _day_factor)


func _add_cloud_deck(altitude: float, span: float, cov: float, opac: float, uv_scale: float, wind: Vector2) -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(span, span)
	mi.mesh = pm
	mi.position = Vector3(0, altitude, 0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var cm := ShaderMaterial.new()
	cm.shader = _cloud_shader
	cm.set_shader_parameter("coverage", cov)
	cm.set_shader_parameter("opacity", opac)
	cm.set_shader_parameter("scale_uv", uv_scale)
	cm.set_shader_parameter("wind_dir", wind)
	cm.set_shader_parameter("cloud_lit", _sky_horizon_col.lightened(0.45))
	cm.set_shader_parameter("cloud_shadow", _sky_horizon_col.darkened(0.35))
	mi.material_override = cm
	_cloud_mats.append(cm)
	add_child(mi)


func _add_planet(pos: Vector3, radius: float, col_a: Color, col_b: Color, atmo: Color, bands: float, has_ring: bool, ring_rot: Vector3 = Vector3.ZERO, ring_a: Color = Color.WHITE, ring_b: Color = Color.CYAN, cracks: float = 0.0, seed_off: float = 0.0) -> void:
	var holder := Node3D.new()
	holder.position = pos
	add_child(holder)

	var mi := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = radius
	sph.height = radius * 2.0
	sph.radial_segments = 40
	sph.rings = 24
	mi.mesh = sph
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var sm := ShaderMaterial.new()
	sm.shader = _planet_shader
	sm.set_shader_parameter("color_a", col_a)
	sm.set_shader_parameter("color_b", col_b)
	sm.set_shader_parameter("atmo_color", atmo)
	sm.set_shader_parameter("sky_haze", _sky_horizon_col)
	sm.set_shader_parameter("day_factor", _day_factor)
	sm.set_shader_parameter("band_freq", bands)
	sm.set_shader_parameter("seed_offset", seed_off)
	sm.set_shader_parameter("emissive_cracks", cracks)
	sm.set_shader_parameter("sun_dir", _sun_dir)
	mi.material_override = sm
	_planet_mats.append(sm)
	holder.add_child(mi)

	if has_ring:
		var rmi := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(radius * 4.5, radius * 4.5)
		rmi.mesh = plane
		rmi.rotation = ring_rot
		rmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var rsm := ShaderMaterial.new()
		rsm.shader = _ring_shader
		rsm.set_shader_parameter("ring_color_a", ring_a)
		rsm.set_shader_parameter("ring_color_b", ring_b)
		rsm.set_shader_parameter("sky_haze", _sky_horizon_col)
		rsm.set_shader_parameter("planet_center", pos)
		rsm.set_shader_parameter("planet_radius", radius)
		rsm.set_shader_parameter("sun_dir", _sun_dir)
		rsm.set_shader_parameter("day_factor", _day_factor)
		rsm.set_shader_parameter("inner_r", 0.56)
		rsm.set_shader_parameter("outer_r", 1.0)
		rmi.material_override = rsm
		_ring_mats.append(rsm)
		holder.add_child(rmi)


func _add_giant_ship(ship_id: String, pos: Vector3, scale_mult: float, yaw: float) -> void:
	var sdef: Dictionary = AssetCatalog.ships_by_id.get(ship_id, {})
	if sdef.is_empty():
		return
	var ship_node := VoxelShipBuilder.build_ship(sdef, AssetCatalog)
	ship_node.position = pos
	ship_node.scale = Vector3.ONE * scale_mult
	ship_node.rotation = Vector3(0.16, yaw, 0.08)
	_apply_orbital_haze_recursive(ship_node)
	add_child(ship_node)
	_drifting_ships.append({
		"node": ship_node,
		"base_pos": pos,
		"drift_axis": Vector3(cos(yaw), 0.0, sin(yaw)).normalized(),
		"base_yaw": yaw,
		"phase": randf_range(0.0, TAU),
	})


func _apply_orbital_haze_recursive(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var orig := mi.material_override as StandardMaterial3D
		var sm := ShaderMaterial.new()
		sm.shader = _ship_shader
		if orig != null:
			sm.set_shader_parameter("base_color", orig.albedo_color)
			if orig.albedo_texture != null:
				sm.set_shader_parameter("albedo_tex", orig.albedo_texture)
				sm.set_shader_parameter("has_albedo", true)
			if orig.emission_enabled:
				sm.set_shader_parameter("emission_color", orig.emission)
				sm.set_shader_parameter("emission_strength", orig.emission_energy_multiplier)
				if orig.emission_texture != null:
					sm.set_shader_parameter("emission_tex", orig.emission_texture)
					sm.set_shader_parameter("has_emission_tex", true)
		sm.set_shader_parameter("sun_dir", _sun_dir)
		sm.set_shader_parameter("sky_haze", _sky_horizon_col)
		sm.set_shader_parameter("day_factor", _day_factor)
		mi.material_override = sm
		_ship_mats.append(sm)
	for c in node.get_children():
		_apply_orbital_haze_recursive(c)


func _pick_faction_ship(faction: String, seed_val: int) -> String:
	var matches: Array[String] = []
	for s in AssetCatalog.ships:
		if String(s.get("faction", "")) == faction:
			matches.append(String(s["id"]))
	if matches.is_empty():
		return "uss_enterprise_d"
	return matches[seed_val % matches.size()]
