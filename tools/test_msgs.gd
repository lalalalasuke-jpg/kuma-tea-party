extends SceneTree
# 「まぜてね」の文とひつじさんの吹き出しが、1組取ったり「まぜる」を押したりしたら消えるかの確認
#   godot --headless --path . --script tools/test_msgs.gd


func _initialize() -> void:
	var Main = load("res://scenes/main.gd")
	Main.save_path = "user://test_tmp.cfg"
	var m = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	await process_frame
	m.start_game()
	m.jump("letter")
	while m.mode != "puzzle":
		m.step()
	var p: Puzzle = m.puzzle
	var msg: Label = null
	var sheep: Control = null
	for c in m.overlay.get_children():
		if c is Label and c.position.y == 1030:
			msg = c
		if c is Control and not (c is Label) and c.position == Vector2(20, 1010):
			sheep = c
	var ok := true
	# ひつじさん → 1組取る → 消える
	p.idle = 999.0
	await process_frame
	await process_frame
	print("sheep shown: ", sheep.visible)
	var pr := p.find_pair()
	p.tap(pr[0])
	p.tap(pr[1])
	await create_timer(0.6).timeout
	print("after pair, sheep: ", sheep.visible, " msg: '", msg.text, "'")
	ok = ok and not sheep.visible
	# 行き詰まり → 文が出る → まぜる → 消える
	p.stuck.emit()
	p.idle = 999.0
	await process_frame
	await process_frame
	m.puzzle.stuck.emit()
	print("stuck msg: '", msg.text, "'")
	p.shuffle_left()
	await process_frame
	print("after shuffle, sheep: ", sheep.visible, " msg: '", msg.text, "'")
	ok = ok and not sheep.visible and msg.text == ""
	print("ALL OK" if ok else "NG")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_tmp.cfg"))
	quit()
