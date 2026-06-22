class_name SkyManager
extends Node

var _environment: Environment
var _sky: Sky
var _sky_material: ShaderMaterial

func setup(environment: Environment, reveal_mask: Texture2D) -> void:
	_environment = environment
	_sky = Sky.new()
	_sky_material = ShaderMaterial.new()
	_sky_material.shader = load("res://shaders/sky_reveal.gdshader")
	_sky_material.set_shader_parameter("reveal_mask", reveal_mask)
	_sky.sky_material = _sky_material
	_environment.background_mode = Environment.BG_SKY
	_environment.sky = _sky

func set_reveal_mask(reveal_mask: Texture2D) -> void:
	if _sky_material == null:
		return
	_sky_material.set_shader_parameter("reveal_mask", reveal_mask)
