extends SceneTree
# のんびり/ふつうの画面・タイマー・ひつじさんのヒント・クリア（早い/おそい）の画面写真を build/shots/ に撮る
#   godot --path . --resolution 720x1280 --script tools/shot_timer.gd


func shot(name: String) -> void:
	for f in 10:
		await process_frame
	root.get_texture().get_image().save_png("res://build/shots/%s.png" % name)


func to_puzzle(m, label: String) -> void:
	m.start_game()
	m.jump(label)
	while m.mode != "puzzle":
		m.step()


func solve(p: Puzzle) -> void:
	while p.left() > 0:
		var pr := p.find_pair()
		if pr.is_empty():
			p.shuffle_left()
			continue
		p.picked = -1
		p.tap(pr[0])
		p.tap(pr[1])
		for f in 18:
			await process_frame


func _initialize() -> void:
	var Main = load("res://scenes/main.gd")
	Main.save_path = "user://shot_tmp.cfg"
	var m = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	await process_frame
	Tr.lang = "ja"
	DirAccess.make_dir_recursive_absolute("res://build/shots")
	m.show_pace_select()
	await shot("pace_select")
	# ふつう: 早く解く → 旗が立つ
	m.pace = "normal"
	to_puzzle(m, "letter")
	var p: Puzzle = m.puzzle
	await shot("timer_normal")
	p.idle = 999.0
	await shot("sheep_hint")
	# 2組取って1手もどす
	for k in 2:
		var pr := p.find_pair()
		p.tap(pr[0])
		p.tap(pr[1])
		await create_timer(0.4).timeout
	var before := p.left()
	p.undo()
	print("undo: ", before, " -> ", p.left())
	await create_timer(0.1).timeout
	await shot("undo_fx")
	await solve(p)
	await create_timer(0.5).timeout
	await shot("clear_fast")
	print("fast_letter = ", m.flags.get("fast_letter", 0), "  elapsed=", p.elapsed, " target=", p.target())
	# のんびり: 目標をこえた → 旗なし
	m.pace = "relax"
	to_puzzle(m, "letter")
	p = m.puzzle
	p.elapsed = 1000.0
	await shot("timer_relax")
	await solve(p)
	await shot("clear_slow")
	print("relax slow: fast_letter = ", m.flags.get("fast_letter", 0), "  target=", p.target())
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://shot_tmp.cfg"))
	quit()
