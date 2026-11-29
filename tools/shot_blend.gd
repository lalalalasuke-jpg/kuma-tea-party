extends SceneTree
# おまけ「特製ブレンド」の画面写真と、解けるかの確認（200通り）
#   godot --path . --resolution 720x1280 --script tools/shot_blend.gd


func shot(name: String) -> void:
	for f in 10:
		await process_frame
	root.get_texture().get_image().save_png("res://build/shots/%s.png" % name)


func _initialize() -> void:
	var Main = load("res://scenes/main.gd")
	Main.save_path = "user://shot_blend.cfg"
	var m = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	await process_frame
	Tr.lang = "ja"
	DirAccess.make_dir_recursive_absolute("res://build/shots")
	# 解けるか（並べ方 kuma ＋ 絵柄 blend）
	var p0 := Puzzle.new()
	p0.use_set("blend")
	var cells := Puzzle.layout("kuma")
	var bad := 0
	var shuffles := 0
	for n in 200:
		p0.setup(cells, n)
		var guard := 0
		while p0.left() > 0 and guard < 500:
			guard += 1
			var pr := p0.find_pair()
			if pr.is_empty():
				p0.shuffle_left()
				shuffles += 1
				continue
			p0.tiles[pr[0]].alive = false
			p0.tiles[pr[1]].alive = false
		if p0.left() > 0:
			bad += 1
	print("kuma/blend %d枚: 200通り 解けなかった %d / まぜた回数 %d" % [cells.size(), bad, shuffles])
	p0.free()
	m.seen = {"party": true}
	m.show_title()
	await shot("blend_title")
	m.start_blend()
	while m.mode != "puzzle":
		m.step()
	await shot("blend_puzzle")
	var p: Puzzle = m.puzzle
	while p.left() > 0:
		var pr := p.find_pair()
		if pr.is_empty():
			p.shuffle_left()
			continue
		p.picked = -1
		p.tap(pr[0])
		p.tap(pr[1])
		await create_timer(0.3).timeout
	await create_timer(0.4).timeout
	await shot("blend_clear")
	m.mode = "say"
	m.clear_overlay()
	m.text_panel.show()
	m.step()
	while m.mode == "say":
		m.finish_typing()
		m.step()
	await create_timer(0.8).timeout
	await shot("blend_end")
	m.show_gallery()
	await shot("blend_gallery")
	print("seen: ", m.seen.keys(), "  title count: ", m.endings_seen())
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://shot_blend.cfg"))
	quit()
