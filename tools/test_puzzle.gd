extends SceneTree
# パズルの自動テスト: いろんな配り方で「取れる組を取っていく」を最後までやって、
#   ・まぜるなしで最後まで行けた回数 ・行き詰まってまぜた回数 を数える
#   godot --headless --path . --script tools/test_puzzle.gd


func _initialize() -> void:
	var layouts := Puzzle.load_layouts()
	for name in layouts:
		run(name, layouts[name])
	quit()


func run(name: String, cells: Array) -> void:
	var total := 200
	var clean := 0
	var shuffles := 0
	var fails := 0
	for s in total:
		var p := Puzzle.new()
		p.setup(cells, s)
		var used := 0
		var guard := 0
		while p.left() > 0 and guard < 200:
			guard += 1
			var pair := p.find_pair()
			if pair.is_empty():
				used += 1
				p.shuffle_left()
				continue
			p.tiles[pair[0]].alive = false
			p.tiles[pair[1]].alive = false
		if p.left() > 0:
			fails += 1
		elif used == 0:
			clean += 1
		shuffles += used
		p.free()
	print("%-9s %2d枚  配り方%d通り: まぜずに完走 %d / まぜた回数 %d / 解けなかった %d" % [name, cells.size(), total, clean, shuffles, fails])
