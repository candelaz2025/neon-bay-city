class_name InstMat
extends RefCounted
# WebGL2 (Compatibility renderer) only allows ~1024 shader instance variables in total,
# which the city's cars + pedestrians exceed. These helpers turn `instance uniform`s into
# ordinary material uniforms and hand out one material per unique look instead.

static var _shaders:= {}
static var _cache:= {}


static func plain_shader(path: String) -> Shader:
	if not _shaders.has(path):
		var src: Shader = load(path)
		var s:= Shader.new()
		s.code = src.code.replace("instance uniform", "uniform")
		_shaders[path] = s
	return _shaders[path]


# Material with the given uniform values. Shared between identical looks when `shared` is true.
static func make(base: ShaderMaterial, shader_path: String, params: Dictionary, shared:= true) -> ShaderMaterial:
	var key:= ""
	if shared:
		var keys:= params.keys()
		keys.sort()
		key = "%d|%s" % [base.get_instance_id(), ",".join(keys.map(func(k): return "%s=%s" % [k, params[k]]))]
		if _cache.has(key):
			return _cache[key]
	var m:= base.duplicate() as ShaderMaterial
	m.shader = plain_shader(shader_path)
	for k in params:
		var v = params[k]
		m.set_shader_parameter(k, Color(v) if v is String else v)
	if shared:
		_cache[key] = m
	return m
