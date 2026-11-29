extends SceneTree
# 台本の文・話す人・選択肢に英訳がそろっているかの確認
#   godot --headless --path . --script tools/test_en.gd


func _initialize() -> void:
	var m = load("res://scenes/main.gd").new()
	m.parse_story()
	var miss := []
	for op in m.ops:
		if op.t == "say" and not Tr.has_en(op.text):
			miss.append(op.text)
		if op.t == "say" and op.who != "" and not Tr.has_en(op.who):
			miss.append("名前: " + op.who)
		if op.t == "opt" and not Tr.has_en(op.text):
			miss.append("選択肢: " + op.text)
	for s in miss:
		print("英訳がない: ", s)
	print("ALL OK" if miss.is_empty() else "NG %d" % miss.size())
	m.free()
	quit()
