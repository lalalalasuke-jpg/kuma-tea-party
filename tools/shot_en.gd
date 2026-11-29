extends SceneTree
# 英語モードの画面写真（タイトル・あそびかた・お話・パズル・ごほうび・エンディング・図鑑）を build/shots/en_*.png に撮る
#   godot --path . --resolution 720x1280 --script tools/shot_en.gd


func shot(name: String) -> void:
	for f in 10:
		await process_frame
	root.get_texture().get_image().save_png("res://build/shots/en_%s.png" % name)


func _initialize() -> void:
	var Main = load("res://scenes/main.gd")
	Main.save_path = "user://shot_en.cfg"
	var m = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	await process_frame
	Tr.lang = "en"
	DirAccess.make_dir_recursive_absolute("res://build/shots")
	m.seen = {"party": true}
	m.show_title()
	await shot("title")
	m.show_pace_select()
	await shot("pace")
	m.pace = "normal"
	m.start_game()
	m.jump("start")
	m.step()
	m.step()
	m.finish_typing()
	await shot("story")
	m.jump("letter")
	while m.mode != "puzzle":
		m.step()
	await shot("puzzle")
	var p: Puzzle = m.puzzle
	p.idle = 999.0
	await shot("hint")
	while p.left() > 0:
		var pr := p.find_pair()
		if pr.is_empty():
			p.shuffle_left()
			continue
		p.picked = -1
		p.tap(pr[0])
		p.tap(pr[1])
		await create_timer(0.3).timeout
	await create_timer(0.5).timeout
	await shot("reward")
	m.show_gallery()
	await shot("gallery")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://shot_en.cfg"))
	quit()
