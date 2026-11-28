extends SceneTree
# 絵柄のセットを全部ならべた写真 → build/shots/icons.png
#   godot --path . --resolution 720x1280 --script tools/shot_icons.gd


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("res://build/shots")
	var bg := ColorRect.new()
	bg.color = Color("f6efe4")
	bg.size = Vector2(720, 1280)
	root.add_child(bg)
	var y := 20.0
	for set_name in Puzzle.SETS:
		var l := Label.new()
		l.text = set_name
		l.add_theme_font_size_override("font_size", 22)
		l.add_theme_color_override("font_color", Color("5a4636"))
		l.position = Vector2(20, y)
		root.add_child(l)
		var p := Puzzle.new()
		p.position = Vector2(0, y + 20)
		p.size = Vector2(720, 220)
		p.origin = Vector2(20, 10)
		p.use_set(set_name)
		var cells := []
		for k in 8:
			cells.append([0, k, 0])
		p.setup(cells, 1)
		for k in 8:  # 1列に並べて、全部「取れる」見た目にする
			p.tiles[k].kind = k
			p.tiles[k].c = k * 1.2
		root.add_child(p)
		y += 125
	for f in 8:
		await process_frame
	root.get_texture().get_image().save_png("res://build/shots/icons.png")
	quit()
