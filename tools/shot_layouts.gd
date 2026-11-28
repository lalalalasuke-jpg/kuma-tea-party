extends SceneTree
# 並べ方（story/layouts.txt）を全部、1枚ずつ写真に撮る → build/shots/layout_<名前>.png
#   godot --path . --resolution 720x1280 --script tools/shot_layouts.gd


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("res://build/shots")
	var bg := ColorRect.new()
	bg.color = Color("f6efe4")
	bg.size = Vector2(720, 1280)
	root.add_child(bg)
	var title := Label.new()
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", Color("5a4636"))
	title.position = Vector2(30, 140)
	root.add_child(title)
	var layouts := Puzzle.load_layouts()
	for name in layouts:
		var p := Puzzle.new()
		p.position = Vector2(0, 230)
		p.size = Vector2(720, 680)
		root.add_child(p)
		p.setup(layouts[name], 1)
		p.center_in(p.size)
		title.text = "%s（%d枚）" % [name, layouts[name].size()]
		for f in 6:
			await process_frame
		root.get_texture().get_image().save_png("res://build/shots/layout_%s.png" % name)
		p.queue_free()
		await process_frame
	quit()
