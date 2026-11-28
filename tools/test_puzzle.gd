extends SceneTree
# パズルの自動テスト: いろんな配り方で「取れる組を取っていく」を最後までやって、
#   ・まぜるなしで最後まで行けた回数 ・行き詰まってまぜた回数 を数える
#   godot --headless --path . --script tools/test_puzzle.gd


func _initialize() -> void:
	var total := 300
	var clean := 0
	var shuffles := 0
	var fails := 0
	for s in total:
		var p := Puzzle.new()
		p.setup(Puzzle.layout_basic(), s)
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
	print("配り方 %d 通り: まぜずに完走 %d / まぜた回数の合計 %d / 解けなかった %d" % [total, clean, shuffles, fails])
	print("牌の数 %d 枚" % Puzzle.layout_basic().size())
	quit()
