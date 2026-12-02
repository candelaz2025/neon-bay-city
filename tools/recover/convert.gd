extends SceneTree
# Runs with --main-pack <original pck>; rebuilds editable source assets into OUT.

var RAW := ""
var OUT := ""

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	RAW = args[0]
	OUT = args[1]
	print("pack ", ProjectSettings.load_resource_pack(args[2], false))
	var imports := []
	_walk(RAW + "/assets", imports)
	var log := []
	for imp in imports:
		var rel: String = imp.substr(RAW.length() + 1).trim_suffix(".import")
		var res_path := "res://" + rel
		var dst := OUT + "/" + rel
		DirAccess.make_dir_recursive_absolute(dst.get_base_dir())
		var ext := rel.get_extension().to_lower()
		var ok := false
		match ext:
			"png", "jpg":
				ok = _texture(res_path, dst, ext)
			"glb":
				ok = _scene(res_path, dst.get_basename() + ".scn")
			"wav":
				var w: AudioStreamWAV = load(res_path)
				ok = w != null and w.save_to_wav(dst) == OK
			"ogg":
				ok = _ogg(res_path, dst + ".packets")
			"ttf":
				var f: FontFile = load(res_path)
				var fa := FileAccess.open(dst, FileAccess.WRITE)
				fa.store_buffer(f.data)
				fa.close()
				ok = f.data.size() > 0
		log.append(("OK   " if ok else "FAIL ") + rel)
	# main scene + bus layout
	var bus = load("res://default_bus_layout.tres")
	log.append("bus " + str(ResourceSaver.save(bus, OUT + "/default_bus_layout.tres")))
	for l in log:
		print(l)
	quit()

func _walk(dir: String, out: Array) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".import"):
			out.append(dir + "/" + f)
	for d in DirAccess.get_directories_at(dir):
		_walk(dir + "/" + d, out)

func _texture(p: String, dst: String, ext: String) -> bool:
	var t: Texture2D = load(p)
	if t == null:
		return false
	var img := t.get_image()
	if img.is_compressed():
		img.decompress()
	img.clear_mipmaps()
	if img.get_format() == Image.FORMAT_RG8:
		# normal map stored as RG (BC5) -> rebuild Z channel
		var out := Image.create(img.get_width(), img.get_height(), false, Image.FORMAT_RGB8)
		for y in img.get_height():
			for x in img.get_width():
				var c := img.get_pixel(x, y)
				var nx := c.r * 2.0 - 1.0
				var ny := c.g * 2.0 - 1.0
				var nz := sqrt(maxf(0.0, 1.0 - nx * nx - ny * ny))
				out.set_pixel(x, y, Color(c.r, c.g, nz * 0.5 + 0.5))
		img = out
	elif img.get_format() != Image.FORMAT_RGBA8 and img.get_format() != Image.FORMAT_RGB8:
		img.convert(Image.FORMAT_RGBA8)
	if ext == "jpg":
		return img.save_jpg(dst, 0.92) == OK
	return img.save_png(dst) == OK

func _scene(p: String, dst: String) -> bool:
	var ps: PackedScene = load(p)
	if ps == null:
		return false
	return ResourceSaver.save(ps, dst, ResourceSaver.FLAG_COMPRESS) == OK

func _ogg(p: String, dst: String) -> bool:
	var s: AudioStreamOggVorbis = load(p)
	if s == null:
		return false
	var seq := s.packet_sequence
	var fa := FileAccess.open(dst, FileAccess.WRITE)
	var pages: Array = seq.packet_data
	var gran: PackedInt64Array = seq.granule_positions
	fa.store_32(pages.size())
	for i in pages.size():
		var pg: Array = pages[i]
		fa.store_64(gran[i])
		fa.store_32(pg.size())
		for pkt in pg:
			fa.store_32((pkt as PackedByteArray).size())
			fa.store_buffer(pkt)
	fa.close()
	return true
