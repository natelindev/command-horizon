extends Resource

enum Screen { FULL = 0, WINDOW = 1 }

const Bindings = preload("res://source/input/KeyBindings.gd")
const HardwareProfile = preload("res://source/data-model/HardwareProfile.gd")
const DEFAULTS = {
	"screen": Screen.FULL,
	"mouse_restricted": false,
	"master_volume": 0.8,
	"voice_volume": 0.8,
	"effects_volume": 0.75,
	"ambience_volume": 0.55,
	"music_volume": 0.5,
	"language": "en",
	"subtitles": false,
	"ownership_symbols": true,
	"subtitle_size": 22,
	"interface_scale": 1.0,
	"camera_speed": 1.0,
	"zoom_speed": 1.0,
	"edge_scrolling": true,
	"reduced_flashes": false,
	"key_bindings": {},
	"graphics_shadows": true,
	"graphics_shadow_quality": 1,
	"graphics_extreme_shadows": false,
	"graphics_ao": true,
	"graphics_gi": false,
	"graphics_rt_gi": false,
	"graphics_reflections": 1,
	"graphics_rt_quality": 1,
	"graphics_glow": true,
	"graphics_fog": true,
	"graphics_liquids": true,
	"graphics_water_refraction": true,
	"graphics_clouds": true,
	"graphics_dust": true,
	"environment_quality": 0,
	"graphics_dof": false,
	"graphics_msaa": 1,
	"graphics_post_aa": 2,
	"graphics_anisotropy": 2,
	"graphics_tonemap": 1,
	"graphics_ground_detail": true,
	"battlefield_wear": true,
	"area_lighting": false,
	"graphics_render_scale": 0.0,
	"graphics_upscaling": 1,
	"hud_motion": true,
	"hdr_output": false,
	"hdr_peak_nits": 0.0,
	"hdr_paper_white": 0.0,
	"time_of_day": 0,
	"day_cycle": true,
	"weather": 0,
	"weather_particles": true,
	"living_world": true,
	"menu_motion": true,
	"health_bars": 2,
	"onboarding_seen": false,
	"quick_cast": 0
}
@export var screen: Screen = Screen.FULL
@export var mouse_restricted = false
@export var health_bars = 2
@export var onboarding_seen: bool = false
@export var quick_cast: int = 0
@export var master_volume = 0.8
@export var voice_volume = 0.8
@export var effects_volume = 0.75
@export var ambience_volume = 0.55
@export var music_volume = 0.5
@export var language = "zh_CN" if OS.get_locale_language() == "zh" else "en"
@export var subtitles = default_subtitles(OS.get_locale_language())
@export var ownership_symbols = true
@export var subtitle_size = 22
@export var interface_scale = 1.0
@export var camera_speed = 1.0
@export var zoom_speed = 1.0
@export var edge_scrolling = true
@export var reduced_flashes = false
@export var key_bindings = {}
@export var graphics_shadows = true
@export var graphics_shadow_quality = 1
@export var graphics_extreme_shadows = false
@export var graphics_ao = true
@export var graphics_gi = false
@export var graphics_rt_gi = false
@export var graphics_reflections = 1
@export var graphics_rt_quality = 1
@export var graphics_glow = true
@export var graphics_fog = true
@export var graphics_liquids = true
@export var graphics_water_refraction = true
@export var graphics_clouds = true
@export var graphics_dust = true
@export var environment_quality = 0
@export var graphics_dof = false
@export var graphics_msaa = 1
@export var graphics_post_aa = 2
@export var graphics_anisotropy = 2
@export var graphics_tonemap = 1
@export var graphics_ground_detail = true
@export var battlefield_wear = true
@export var area_lighting = false
@export var graphics_render_scale = 0.0
@export var graphics_upscaling = 1
@export var hud_motion = true
@export var hdr_output = false
@export var hdr_peak_nits = 0.0
@export var hdr_paper_white = 0.0
@export var time_of_day = 0
@export var day_cycle = true
@export var weather = 0
@export var weather_particles = true
@export var living_world = true
@export var menu_motion = true
var _display_target = DisplayServer.WINDOW_MODE_WINDOWED
var _display_until = 0
var _display_next = 0


static func default_subtitles(
	locale_language: String = OS.get_locale_language(), ui_language: String = "en"
) -> bool:
	return (not locale_language.is_empty() and locale_language != "en") or ui_language != "en"


func capture():
	var result = {}
	for key in DEFAULTS:
		result[key] = get(key).duplicate(true) if get(key) is Dictionary else get(key)
	return result


func restore(values):
	for key in DEFAULTS:
		var value = values.get(key, DEFAULTS[key])
		if typeof(value) == typeof(DEFAULTS[key]) or (value is int and DEFAULTS[key] is float):
			set(key, value.duplicate(true) if value is Dictionary else value)
		else:
			set(key, DEFAULTS[key])
	apply()


func reset_defaults():
	var values := DEFAULTS.duplicate()
	values["language"] = language
	values["subtitles"] = default_subtitles(OS.get_locale_language(), language)
	restore(values)


func apply():
	if language not in ["en", "zh_CN"]:
		language = "en"
	if TranslationServer.get_locale() != language:
		TranslationServer.set_locale(language)
	hdr_peak_nits = _bounded(hdr_peak_nits, 0, 2000, 0)
	hdr_paper_white = _bounded(hdr_paper_white, 0, 400, 0)
	apply_hdr()
	graphics_msaa = clampi(graphics_msaa, 0, 3)
	graphics_post_aa = clampi(graphics_post_aa, 0, 3)
	graphics_anisotropy = clampi(graphics_anisotropy, 0, 3)
	graphics_tonemap = clampi(graphics_tonemap, 0, 1)
	graphics_shadow_quality = clampi(graphics_shadow_quality, 0, 2)
	graphics_reflections = clampi(graphics_reflections, 0, 2)
	graphics_rt_quality = clampi(graphics_rt_quality, 0, 2)
	graphics_upscaling = clampi(graphics_upscaling, 0, 1)
	if not is_finite(graphics_render_scale) or graphics_render_scale <= 0.0:
		graphics_render_scale = 0.0
	else:
		graphics_render_scale = clampf(graphics_render_scale, 0.25, 1.0)
	time_of_day = clampi(time_of_day, 0, 3)
	weather = clampi(weather, 0, 4)
	environment_quality = clampi(environment_quality, 0, 1)
	health_bars = clampi(health_bars, 0, 2)
	apply_graphics_quality()
	key_bindings = Bindings.normalize(key_bindings)
	Bindings.apply(key_bindings)
	if screen not in [Screen.FULL, Screen.WINDOW]:
		screen = Screen.FULL
	master_volume = _bounded(master_volume, 0, 1, 0.8)
	voice_volume = _bounded(voice_volume, 0, 1, 0.8)
	effects_volume = _bounded(effects_volume, 0, 1, 0.75)
	ambience_volume = _bounded(ambience_volume, 0, 1, 0.55)
	music_volume = _bounded(music_volume, 0, 1, 0.5)
	if subtitle_size not in [18, 22, 26]:
		subtitle_size = 22
	if interface_scale not in [1.0, 1.25, 1.5]:
		interface_scale = 1.0
	camera_speed = _bounded(camera_speed, 0.5, 2.0, 1.0)
	zoom_speed = _bounded(zoom_speed, 0.5, 3.0, 1.0)
	var mode = (
		DisplayServer.WINDOW_MODE_FULLSCREEN
		if screen == Screen.FULL
		else DisplayServer.WINDOW_MODE_WINDOWED
	)
	request_display(mode)
	Input.set_mouse_mode(
		Input.MOUSE_MODE_CONFINED if mouse_restricted else Input.MOUSE_MODE_VISIBLE
	)
	var voice = _audio_bus("Voice")
	var effects = _audio_bus("Effects")
	var ambience = _audio_bus("Ambience")
	var music = _audio_bus("Music")
	_volume(AudioServer.get_bus_index("Master"), master_volume)
	_volume(voice, voice_volume)
	_volume(effects, effects_volume)
	_volume(ambience, ambience_volume)
	_volume(music, music_volume)
	_limiter(ambience, -9.0)
	_limiter(effects, -4.0)
	_speech_clarity(voice)
	_limiter(AudioServer.get_bus_index("Master"), -1.0)
	emit_changed()


func request_display(mode):
	_display_target = mode
	_display_until = Time.get_ticks_msec() + 5000
	_display_next = 0
	settle_display()


func display_mode():
	var current = DisplayServer.window_get_mode()
	if (
		_display_target == DisplayServer.WINDOW_MODE_WINDOWED
		and current == DisplayServer.WINDOW_MODE_MAXIMIZED
	):
		return current
	return _display_target if Time.get_ticks_msec() < _display_until else current


func settle_display():
	# Native fullscreen transitions may ignore a second request until their animation ends.
	var now = Time.get_ticks_msec()
	if DisplayServer.get_name() == "headless" or now > _display_until or now < _display_next:
		return
	_display_next = now + 150
	var current = DisplayServer.window_get_mode()
	var already_windowed = (
		_display_target == DisplayServer.WINDOW_MODE_WINDOWED
		and current in [DisplayServer.WINDOW_MODE_WINDOWED, DisplayServer.WINDOW_MODE_MAXIMIZED]
	)
	if current != _display_target and not already_windowed:
		DisplayServer.window_set_mode(_display_target)


func persist(path):
	var temporary = path + ".pending.tres"
	var directory = ProjectSettings.globalize_path(temporary).get_base_dir()
	if not directory.is_empty() and not DirAccess.dir_exists_absolute(directory):
		return ERR_CANT_CREATE
	var result = ResourceSaver.save(self, temporary)
	if result != OK:
		return result
	result = DirAccess.rename_absolute(
		ProjectSettings.globalize_path(temporary), ProjectSettings.globalize_path(path)
	)
	if result != OK:
		DirAccess.remove_absolute(temporary)
	return result


func _volume(bus, value):
	AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(value, 0.0001)))
	AudioServer.set_bus_mute(bus, value == 0)


func _bounded(value, low, high, fallback):
	return clampf(value, low, high) if is_finite(value) else fallback


func selection_modifier_pressed():
	return Bindings.held("shift_selecting")


func _audio_bus(title):
	var index = AudioServer.get_bus_index(title)
	if index < 0:
		AudioServer.add_bus()
		index = AudioServer.bus_count - 1
		AudioServer.set_bus_name(index, title)
		AudioServer.set_bus_send(index, "Master")
	return index


func _limiter(bus, ceiling):
	for index in AudioServer.get_bus_effect_count(bus):
		if AudioServer.get_bus_effect(bus, index) is AudioEffectHardLimiter:
			return
	var limiter = AudioEffectHardLimiter.new()
	limiter.ceiling_db = ceiling
	AudioServer.add_bus_effect(bus, limiter)


func _speech_clarity(bus):
	# Full-band speech: a radio band-pass muffles words and makes every speaker sound alike.
	# Clips are loudness-matched offline, so the chain only removes rumble and catches peaks.
	if (
		AudioServer.get_bus_effect_count(bus) == 3
		and AudioServer.get_bus_effect(bus, 0) is AudioEffectHighPassFilter
		and AudioServer.get_bus_effect(bus, 1) is AudioEffectCompressor
		and AudioServer.get_bus_effect(bus, 2) is AudioEffectHardLimiter
	):
		return
	while AudioServer.get_bus_effect_count(bus) > 0:
		AudioServer.remove_bus_effect(bus, 0)
	var high_pass = AudioEffectHighPassFilter.new()
	high_pass.cutoff_hz = 85.0
	AudioServer.add_bus_effect(bus, high_pass)
	var compressor = AudioEffectCompressor.new()
	compressor.threshold = -14.0
	compressor.ratio = 2.0
	compressor.attack_us = 5000.0
	compressor.release_ms = 120.0
	AudioServer.add_bus_effect(bus, compressor)
	var limiter = AudioEffectHardLimiter.new()
	limiter.ceiling_db = -1.0
	AudioServer.add_bus_effect(bus, limiter)


func hdr_supported():
	return (
		DisplayServer.get_name() != "headless"
		and DisplayServer.has_feature(DisplayServer.FEATURE_HDR_OUTPUT)
		and DisplayServer.window_is_hdr_output_supported()
	)


func apply_preset(preset: int):
	var values: Dictionary = HardwareProfile.PRESETS.get(preset, {})
	if values.is_empty():
		return
	for key in values:
		set(key, values[key])
	apply()


func apply_hardware_defaults() -> Dictionary:
	var info := HardwareProfile.detect()
	apply_preset(info.tier)
	return info


func current_preset() -> int:
	return HardwareProfile.matching_preset(self)


func effective_render_scale(pixel_size := Vector2.ZERO) -> float:
	if graphics_render_scale > 0.0:
		return clampf(graphics_render_scale, 0.25, 1.0)
	var size := pixel_size
	if size.x <= 0.0 or size.y <= 0.0:
		size = _viewport_pixel_size()
	var info := HardwareProfile.detect()
	return HardwareProfile.recommended_render_scale(size, info.tier)


func apply_graphics_quality():
	if DisplayServer.get_name() == "headless":
		return
	var shadow_size: int = (
		8192
		if (graphics_extreme_shadows and graphics_shadow_quality == 2)
		else [1024, 2048, 4096][graphics_shadow_quality]
	)
	RenderingServer.directional_shadow_atlas_set_size(shadow_size, true)
	var soft_quality: int = (
		RenderingServer.SHADOW_QUALITY_SOFT_ULTRA
		if graphics_extreme_shadows
		else [
			RenderingServer.SHADOW_QUALITY_SOFT_LOW,
			RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM,
			RenderingServer.SHADOW_QUALITY_SOFT_HIGH
		][graphics_shadow_quality]
	)
	RenderingServer.directional_soft_shadow_filter_set_quality(soft_quality)
	RenderingServer.positional_soft_shadow_filter_set_quality(soft_quality)
	var forward := RenderingServer.get_current_rendering_method() == "forward_plus"
	var ultra_passes := graphics_extreme_shadows or graphics_rt_gi or graphics_reflections == 2
	if forward:
		# When Hardware RTGI + RTAO is active, keep SSAO at half-res contact quality
		# so 4K stays comfortably above 60 FPS without double-paying full-res AO.
		var rt_ao_active := graphics_gi and graphics_rt_gi and HardwareProfile.supports_raytracing()
		var full_res_ao := ultra_passes and not rt_ao_active
		RenderingServer.environment_set_ssao_quality(
			(
				RenderingServer.ENV_SSAO_QUALITY_ULTRA
				if full_res_ao
				else RenderingServer.ENV_SSAO_QUALITY_MEDIUM
			),
			not full_res_ao,
			0.5,
			2,
			50.0,
			300.0
		)
		RenderingServer.environment_set_ssil_quality(
			(
				RenderingServer.ENV_SSIL_QUALITY_ULTRA
				if ultra_passes
				else RenderingServer.ENV_SSIL_QUALITY_MEDIUM
			),
			not ultra_passes,
			0.5,
			4,
			50.0,
			300.0
		)
		RenderingServer.environment_set_ssr_half_size(not ultra_passes)
		RenderingServer.environment_set_volumetric_fog_volume_size(
			128 if ultra_passes else 64, 128 if ultra_passes else 64
		)
		RenderingServer.environment_set_volumetric_fog_filter_active(true)
		RenderingServer.environment_glow_set_use_bicubic_upscale(true)
		RenderingServer.environment_set_sdfgi_ray_count(
			(
				RenderingServer.ENV_SDFGI_RAY_COUNT_32
				if ultra_passes
				else RenderingServer.ENV_SDFGI_RAY_COUNT_16
			)
		)
		RenderingServer.environment_set_sdfgi_frames_to_converge(
			RenderingServer.ENV_SDFGI_CONVERGE_IN_10_FRAMES
		)
		RenderingServer.environment_set_sdfgi_frames_to_update_light(
			RenderingServer.ENV_SDFGI_UPDATE_LIGHT_IN_2_FRAMES
		)
		RenderingServer.gi_set_use_half_resolution(not ultra_passes)
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.anisotropic_filtering_level = [
			Viewport.ANISOTROPY_2X,
			Viewport.ANISOTROPY_4X,
			Viewport.ANISOTROPY_8X,
			Viewport.ANISOTROPY_16X
		][graphics_anisotropy]
		tree.root.use_debanding = ultra_passes or graphics_tonemap == 1
		tree.root.mesh_lod_threshold = 0.0 if graphics_extreme_shadows else 1.0
		tree.root.screen_space_aa = (
			Viewport.SCREEN_SPACE_AA_FXAA
			if graphics_post_aa == 1
			else (
				Viewport.SCREEN_SPACE_AA_SMAA
				if graphics_post_aa == 2
				else Viewport.SCREEN_SPACE_AA_DISABLED
			)
		)
		tree.root.use_taa = (graphics_post_aa == 3)
	apply_render_scale()


func apply_render_scale():
	if DisplayServer.get_name() == "headless":
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return
	var scale := effective_render_scale(_viewport_pixel_size())
	tree.root.scaling_3d_scale = scale
	tree.root.scaling_3d_mode = (
		Viewport.SCALING_3D_MODE_FSR
		if scale < 0.999 and graphics_upscaling == 1
		else Viewport.SCALING_3D_MODE_BILINEAR
	)


func _viewport_pixel_size() -> Vector2:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null and tree.root.get_texture() != null:
		var tex_size := tree.root.get_texture().get_size()
		if tex_size.x > 0 and tex_size.y > 0:
			return Vector2(tex_size)
	return Vector2(DisplayServer.window_get_size())


func apply_hdr():
	if DisplayServer.get_name() == "headless":
		return
	# Request persists when moving between SDR/HDR displays; the engine handles fallback.
	if DisplayServer.has_feature(DisplayServer.FEATURE_HDR_OUTPUT):
		DisplayServer.window_request_hdr_output(hdr_output)
		if OS.get_name() in ["Windows", "macOS"]:
			DisplayServer.window_set_hdr_output_max_luminance(
				hdr_peak_nits if hdr_peak_nits > 0 else -1
			)
		if OS.get_name() == "Windows":
			DisplayServer.window_set_hdr_output_reference_luminance(
				hdr_paper_white if hdr_paper_white > 0 else -1
			)
