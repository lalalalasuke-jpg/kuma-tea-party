class_name Puzzle
extends Control
# 牌そろえパズル。積み重なった牌から「取れる牌」を2つずつ選んで、同じ絵柄なら消える。
#   取れる牌 = 上に何も乗っていない ＆ 左か右のどちらかが空いている
# 配り方: 全部並べた状態から「取れる2枚」を逆に抜いていって絵柄を決める → 必ず最後まで解ける。
# 行き詰まったら「まぜる」（残りを同じやり方で配り直す）。

signal cleared

const TW := 72.0      # 牌の幅（横9マスで画面に入る）
const TH := 88.0      # 牌の高さ（縦7マス）
const DEPTH := Vector2(-8, -10)  # 1段上がるごとのずれ（立体っぽく）
const ICON_SCALE := 0.74  # 絵柄の大きさ（96x118 の牌で描いた絵を縮める）
const LAYOUTS := "res://story/layouts.txt"

# 絵柄: [名前, 地の色]（絵はコードで描く）
const KINDS := [
	["teacup", "f3d9c4"], ["cake", "f7cfd8"], ["cookie", "efe0b8"], ["macaron", "d6ecd9"],
	["donut", "f9e3c0"], ["strawberry", "fbd5cf"], ["pudding", "fff0b3"], ["teapot", "d9e4f5"],
]

# 並べ方: [段, 列, 行] のリスト
static func layout_basic() -> Array:
	var cells := []
	for r in 5:
		for c in 6:
			cells.append([0, c, r])
	for r in 3:
		for c in 4:
			cells.append([1, c + 1, r + 1])
	for c in 2:
		cells.append([2, c + 2, 2])
	return cells


# story/layouts.txt から並べ方を読む → {名前: [[段, 列, 行], ...]}
static func load_layouts() -> Dictionary:
	var out := {}
	var f := FileAccess.open(LAYOUTS, FileAccess.READ)
	var name := ""
	var layer := 0
	var row := 0
	while not f.eof_reached():
		var s := f.get_line().strip_edges()
		if s.begins_with("#") and not s.contains("."):
			if s.replace("#", "") != "":
				continue  # コメント
		if s == "" or (s.begins_with("# ") or s.begins_with("#　")):
			continue
		if s.begins_with("["):
			name = s.trim_prefix("[").trim_suffix("]")
			out[name] = []
			layer = 0
			row = 0
		elif s == "---":
			layer += 1
			row = 0
		elif name != "":
			for c in s.length():
				if s[c] == "#":
					out[name].append([layer, c, row])
			row += 1
	return out


static func layout(name: String) -> Array:
	return load_layouts().get(name, layout_basic())


# 並べた形が画面の真ん中に来るように、左上の位置を決める
func center_in(area: Vector2) -> void:
	var mc := 0
	var mr := 0
	for t in tiles:
		mc = maxi(mc, t.c + 1)
		mr = maxi(mr, t.r + 1)
	origin = Vector2((area.x - mc * TW) / 2.0 + 6, (area.y - mr * TH) / 2.0 + 10)

var tiles: Array = []     # {l, c, r, kind, alive, node}
var picked := -1
var origin := Vector2(72, 40)
var busy := false
var info: Label
var hint_idx := []


func setup(cells: Array, seed_value := -1) -> void:
	if seed_value >= 0:
		seed(seed_value)
	tiles.clear()
	for p in cells:
		tiles.append({"l": p[0], "c": p[1], "r": p[2], "kind": 0, "alive": true})
	deal(range(tiles.size()))
	queue_redraw()


# ---------------------------------------------------------------- ルール
func at(l: int, c: int, r: int) -> int:
	for i in tiles.size():
		var t: Dictionary = tiles[i]
		if t.alive and t.l == l and t.c == c and t.r == r:
			return i
	return -1


func is_free(i: int) -> bool:
	var t: Dictionary = tiles[i]
	if not t.alive:
		return false
	if at(t.l + 1, t.c, t.r) >= 0:
		return false
	return at(t.l, t.c - 1, t.r) < 0 or at(t.l, t.c + 1, t.r) < 0


func free_tiles() -> Array:
	return range(tiles.size()).filter(func(i): return is_free(i))


func find_pair() -> Array:
	var free := free_tiles()
	for a in free.size():
		for b in range(a + 1, free.size()):
			if tiles[free[a]].kind == tiles[free[b]].kind:
				return [free[a], free[b]]
	return []


func left() -> int:
	return tiles.filter(func(t): return t.alive).size()


# 残っている牌（idx）に、必ず解けるように絵柄を配る
func deal(idx: Array) -> bool:
	for attempt in 200:
		var order := []
		var ok := true
		while order.size() < idx.size():
			var free := idx.filter(func(i): return tiles[i].alive and is_free(i))
			if free.size() < 2:
				ok = false
				break
			free.shuffle()
			order.append(free[0])
			order.append(free[1])
			tiles[free[0]].alive = false
			tiles[free[1]].alive = false
		for i in idx:
			tiles[i].alive = true
		if not ok:
			continue
		var pairs := order.size() / 2
		var kinds := []
		for k in pairs:
			kinds.append(k % KINDS.size())
		kinds.shuffle()
		for k in pairs:
			tiles[order[k * 2]].kind = kinds[k]
			tiles[order[k * 2 + 1]].kind = kinds[k]
		return true
	return false


# 残りが「重なった2枚だけ」のように、どう配っても取れない形のときは、
# 残りの牌をいちばん下の段に平らに並べ直す（1列なら両はしが必ず取れるので、必ず解ける）
func flatten(idx: Array) -> void:
	var per_row := 6
	var rows := ceili(idx.size() / float(per_row))
	for k in idx.size():
		var r := k / per_row
		var n_in_row := mini(per_row, idx.size() - r * per_row)
		var t: Dictionary = tiles[idx[k]]
		t.l = 0
		t.r = r + (5 - rows) / 2
		t.c = (k % per_row) + (per_row - n_in_row) / 2


# ---------------------------------------------------------------- 操作
func tile_rect(t: Dictionary) -> Rect2:
	return Rect2(origin + Vector2(t.c * TW, t.r * TH) + DEPTH * t.l, Vector2(TW, TH))


func _gui_input(e: InputEvent) -> void:
	if busy or not (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT):
		return
	# 上の段から順に当たりを調べる
	var hit := -1
	var best := -1
	for i in tiles.size():
		var t: Dictionary = tiles[i]
		if t.alive and tile_rect(t).has_point(e.position) and t.l > best:
			best = t.l
			hit = i
	if hit < 0:
		return
	tap(hit)


func tap(i: int) -> void:
	hint_idx = []
	if not is_free(i):
		owner_sfx("ng")
		shake(i)
		return
	if picked == -1:
		picked = i
		owner_sfx("click")
	elif picked == i:
		picked = -1
	elif tiles[picked].kind == tiles[i].kind:
		var a := picked
		picked = -1
		owner_sfx("ok")
		remove_pair(a, i)
	else:
		picked = i
		owner_sfx("click")
	queue_redraw()


func remove_pair(a: int, b: int) -> void:
	busy = true
	tiles[a].alive = false
	tiles[b].alive = false
	fading = [a, b]
	fade = 1.0
	var tw := create_tween()
	tw.tween_property(self, "fade", 0.0, 0.25)
	tw.tween_callback(func():
		fading = []
		busy = false
		queue_redraw()
		after_move())


var fading := []
var fade := 1.0:
	set(v):
		fade = v
		queue_redraw()


func after_move() -> void:
	update_info()
	if left() == 0:
		cleared.emit()
		return
	if find_pair().is_empty():
		stuck.emit()
	update_info()


signal stuck


func shuffle_left() -> void:
	picked = -1
	hint_idx = []
	var idx := range(tiles.size()).filter(func(i): return tiles[i].alive)
	if not deal(idx):
		flatten(idx)
		deal(idx)
	update_info()
	queue_redraw()


func hint() -> void:
	hint_idx = find_pair()
	queue_redraw()


func update_info() -> void:
	if info:
		info.text = Tr.t("のこり %d 枚") % left()


var shake_i := -1
var shake_x := 0.0:
	set(v):
		shake_x = v
		queue_redraw()


func shake(i: int) -> void:
	shake_i = i
	var tw := create_tween()
	for x in [8.0, -8.0, 5.0, -3.0, 0.0]:
		tw.tween_property(self, "shake_x", x, 0.04)


func owner_sfx(name: String) -> void:
	var m = get_meta("main", null)
	if m:
		m.sfx(name if name != "ok" else "click", 1.4 if name == "ok" else (0.7 if name == "ng" else 1.0))


# ---------------------------------------------------------------- 描く
func _draw() -> void:
	# 下の段から、奥（右上）から手前へ描くと重なりが自然
	var order := range(tiles.size())
	order.sort_custom(func(a, b):
		var ta: Dictionary = tiles[a]
		var tb: Dictionary = tiles[b]
		if ta.l != tb.l:
			return ta.l < tb.l
		if ta.r != tb.r:
			return ta.r < tb.r
		return ta.c > tb.c)
	for i in order:
		var t: Dictionary = tiles[i]
		if not t.alive and not i in fading:
			continue
		var a := fade if i in fading else 1.0
		var rc := tile_rect(t)
		if i == shake_i:
			rc.position.x += shake_x
		draw_tile(rc, t, i, a)


func draw_tile(rc: Rect2, t: Dictionary, i: int, a: float) -> void:
	var free: bool = t.alive and is_free(i)
	var side := Color("b89a78", a)
	var lift: float = 6.0 + 5.0 * t.l  # 上の段ほど影を大きく（浮いて見えるように）
	draw_rect(Rect2(rc.position + Vector2(lift, lift + 2), rc.size), Color(0, 0, 0, 0.22 * a))
	draw_rect(Rect2(rc.position + Vector2(4, 5), rc.size), side)
	var face := Color(KINDS[t.kind][1])
	if not free:
		face = face.darkened(0.22)
	face.a = a
	draw_rect(rc, face)
	var border := Color("6b4f3a", a)
	var w := 2.0
	if i == picked:
		border = Color("e0702a", a)
		w = 5.0
	elif i in hint_idx:
		border = Color("2a9d8f", a)
		w = 5.0
	draw_rect(rc, border, false, w)
	draw_set_transform(rc.get_center(), 0.0, Vector2(ICON_SCALE, ICON_SCALE))
	draw_icon(KINDS[t.kind][0], Vector2.ZERO, a * (1.0 if free else 0.7))
	draw_set_transform(Vector2.ZERO)


func draw_icon(kind: String, p: Vector2, a: float) -> void:
	var ink := Color("5a3e2b", a)
	match kind:
		"teacup":
			draw_rect(Rect2(p + Vector2(-24, -14), Vector2(40, 30)), Color("ffffff", a))
			draw_rect(Rect2(p + Vector2(-24, -14), Vector2(40, 30)), ink, false, 2)
			draw_arc(p + Vector2(18, 0), 9, -PI / 2, PI / 2, 12, ink, 3)
			draw_line(p + Vector2(-32, 20), p + Vector2(24, 20), ink, 4)
			draw_rect(Rect2(p + Vector2(-22, -10), Vector2(36, 8)), Color("c0703a", a))
		"cake":
			var pts := PackedVector2Array([p + Vector2(-28, 22), p + Vector2(28, 22), p + Vector2(20, -12), p + Vector2(-28, -12)])
			draw_colored_polygon(pts, Color("fff4e0", a))
			draw_rect(Rect2(p + Vector2(-28, 0), Vector2(52, 6)), Color("e8738a", a))
			draw_polyline(pts + PackedVector2Array([pts[0]]), ink, 2)
			draw_circle(p + Vector2(-4, -22), 9, Color("e53e4a", a))
		"cookie":
			draw_circle(p, 27, Color("d79b55", a))
			draw_arc(p, 27, 0, TAU, 32, ink, 2)
			for d in [Vector2(-10, -8), Vector2(9, -11), Vector2(-3, 9), Vector2(12, 8), Vector2(-14, 12)]:
				draw_circle(p + d, 3.5, Color("5a3a22", a))
		"macaron":
			draw_rect(Rect2(p + Vector2(-26, -18), Vector2(52, 14)), Color("8fd19e", a))
			draw_rect(Rect2(p + Vector2(-24, -4), Vector2(48, 8)), Color("fff8ec", a))
			draw_rect(Rect2(p + Vector2(-26, 4), Vector2(52, 14)), Color("8fd19e", a))
			draw_rect(Rect2(p + Vector2(-26, -18), Vector2(52, 36)), ink, false, 2)
		"donut":
			draw_circle(p, 27, Color("e3a75a", a))
			draw_circle(p, 23, Color("f28fb0", a))
			draw_circle(p, 9, Color(KINDS[4][1], a))
			draw_arc(p, 27, 0, TAU, 32, ink, 2)
			draw_arc(p, 9, 0, TAU, 16, ink, 2)
		"strawberry":
			var pts := PackedVector2Array([p + Vector2(-22, -10), p + Vector2(22, -10), p + Vector2(0, 28)])
			draw_colored_polygon(pts, Color("e53e4a", a))
			draw_circle(p + Vector2(0, -8), 22, Color("e53e4a", a))
			draw_colored_polygon(PackedVector2Array([p + Vector2(-16, -24), p + Vector2(16, -24), p + Vector2(0, -12)]), Color("4caf50", a))
			for d in [Vector2(-8, -2), Vector2(8, -2), Vector2(0, 8), Vector2(-4, 16), Vector2(5, 16)]:
				draw_circle(p + d, 2, Color("ffe08a", a))
		"pudding":
			var pts := PackedVector2Array([p + Vector2(-26, 22), p + Vector2(26, 22), p + Vector2(16, -14), p + Vector2(-16, -14)])
			draw_colored_polygon(pts, Color("ffd36b", a))
			draw_colored_polygon(PackedVector2Array([p + Vector2(-16, -14), p + Vector2(16, -14), p + Vector2(19, -4), p + Vector2(-19, -4)]), Color("8a4b20", a))
			draw_polyline(pts + PackedVector2Array([pts[0]]), ink, 2)
			draw_circle(p + Vector2(0, -22), 6, Color("e53e4a", a))
		"teapot":
			draw_circle(p + Vector2(0, 4), 22, Color("ffffff", a))
			draw_arc(p + Vector2(0, 4), 22, 0, TAU, 32, ink, 2)
			draw_line(p + Vector2(20, 0), p + Vector2(34, -12), ink, 4)
			draw_arc(p + Vector2(-24, 4), 9, PI / 2, PI * 1.5, 12, ink, 3)
			draw_circle(p + Vector2(0, -20), 5, Color("5b8fd6", a))
			draw_line(p + Vector2(-18, 6), p + Vector2(18, 6), Color("5b8fd6", a), 4)
