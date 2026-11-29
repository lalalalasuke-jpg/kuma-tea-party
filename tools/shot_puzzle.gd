extends SceneTree
# タイトル・お話・パズル・クリアの画面写真を build/shots/ に撮る（ウィンドウありで実行）
#   godot --path . --resolution 720x1280 --script tools/shot_puzzle.gd


func shot(name: String) -> void:
	for f in 10:
		await process_frame
	root.get_texture().get_image().save_png("res://build/shots/%s.png" % name)


func _initialize() -> void:
	var Main = load("res://scenes/main.gd")
	Main.save_path = "user://shot_tmp.cfg"
	var m = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	await process_frame
	Tr.lang = "ja"
	DirAccess.make_dir_recursive_absolute("res://build/shots")
	m.show_title()
	await shot("title")
	m.start_game()
	m.step()
	m.finish_typing()
	await shot("story")
	m.jump("letter")
	m.step()
	m.step()
	await shot("puzzle")
	var p: Puzzle = m.puzzle
	# 何組か取って、1枚選んだ状態とヒントを見せる
	for k in 6:
		var pair := p.find_pair()
		p.tap(pair[0])
		p.tap(pair[1])
		for f in 20:
			await process_frame
	var pair2 := p.find_pair()
	p.tap(pair2[0])
	await shot("puzzle_mid")
	while p.left() > 0:
		var pr := p.find_pair()
		if pr.is_empty():
			p.shuffle_left()
			continue
		p.picked = -1
		p.tap(pr[0])
		p.tap(pr[1])
		for f in 20:
			await process_frame
	await shot("puzzle_clear")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://shot_tmp.cfg"))
	quit()
