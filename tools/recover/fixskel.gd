extends SceneTree
func _initialize() -> void:
	for f in DirAccess.get_files_at("res://assets/models"):
		if not f.ends_with(".scn"):
			continue
		var p := "res://assets/models/" + f
		var root: Node = (load(p) as PackedScene).instantiate()
		var fixed := 0
		for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			if mi.skin != null and (mi.skeleton == NodePath("") or mi.get_node_or_null(mi.skeleton) == null):
				var sk := mi.get_parent()
				while sk and not (sk is Skeleton3D):
					sk = sk.get_parent()
				if sk:
					mi.skeleton = mi.get_path_to(sk)
					fixed += 1
		if fixed:
			var ps := PackedScene.new()
			ps.pack(root)
			print(f, " fixed ", fixed, " save=", ResourceSaver.save(ps, p, ResourceSaver.FLAG_COMPRESS))
		root.free()
	quit()
