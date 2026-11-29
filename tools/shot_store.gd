extends SceneTree
# 投稿ページ（itch.io / PLiCy）用の画面写真を docs/store/images/ に撮る（日本語と英語の両方）
#   godot --path . --resolution 720x1280 --script tools/shot_store.gd


func shot(name: String) -> void:
	for f in 10:
		await process_frame
	var lang := Tr.lang
	root.get_texture().get_image().save_png("res://docs/store/images/%s_%s.png" % [name, lang])


func story_at(m, label: String, steps: int) -> void:
	m.clear_overlay()
	m.text_panel.show()
	m.mode = "say"
	m.jump(label)
	m.step()
	for k in steps:
		m.finish_typing()
		m.step()
	m.finish_typing()


func solve_some(p: Puzzle, n: int) -> void:
	for k in n:
		var pr := p.find_pair()
		if pr.is_empty():
			return
		p.picked = -1
		p.tap(pr[0])
		p.tap(pr[1])
		await create_timer(0.3).timeout


func _initialize() -> void:
	var Main = load("res://scenes/main.gd")
	Main.save_path = "user://shot_store.cfg"
	var m = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	await process_frame
	DirAccess.make_dir_recursive_absolute("res://docs/store/images")
	for lang in ["ja", "en"]:
		Tr.lang = lang
		m.seen = {}
		m.show_title()
		await shot("1_title")
		m.pace = "normal"
		m.start_game()
		story_at(m, "start", 3)  # マスターのため息
		await shot("2_cafe")
		m.jump("letter")
		while m.mode != "puzzle":
			m.step()
		var p: Puzzle = m.puzzle
		await solve_some(p, 6)
		var pr := p.find_pair()
		p.picked = -1
		p.tap(pr[0])
		await shot("3_puzzle")
		await solve_some(p, 99)
		await create_timer(0.5).timeout
		await shot("4_reward")
		m.words["first"] = "tanuki"
		story_at(m, "d_tanuki", 1)
		await shot("5_tanuki")
		m.flags = {"fast_letter": 1}
		m.set_bg("cafe_party")
		story_at(m, "party", 2)
		await shot("6_party")
		story_at(m, "end_best", 1)
		await shot("7_cheers")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://shot_store.cfg"))
	quit()
