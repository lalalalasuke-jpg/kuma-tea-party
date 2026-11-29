class_name Puzzle
extends Control
# 牌そろえパズル。積み重なった牌から「取れる牌」を2つずつ選んで、同じ絵柄なら消える。
#   取れる牌 = 上に何も乗っていない ＆ 左か右のどちらかが空いている
# 配り方: 全部並べた状態から「取れる2枚」を逆に抜いていって絵柄を決める → 必ず最後まで解ける。
# 行き詰まったら「まぜる」（残りを同じやり方で配り直す）。

signal cleared
signal idle_hint   # しばらく1組も取れていない → main がひつじさんのヒントを出す

# ---- タイマー（2026-11-29）: 1組あたりの秒数 × 組の数 = 目標タイム。早く解けたら main が fast_<絵柄> の旗を立てる
const PACE := {"normal": {"per_pair": 6.0, "idle": 30.0}, "relax": {"per_pair": 10.0, "idle": 15.0}}
var pace := "normal"
var elapsed := 0.0
var idle := 0.0
var running := false
var timer_label: Label
var show_target := true  # おまけの面は目標タイムを出さない

const TW := 72.0      # 牌の幅（横9マスで画面に入る）
const TH := 88.0      # 牌の高さ（縦7マス）
const DEPTH := Vector2(-8, -10)  # 1段上がるごとのずれ（立体っぽく）
const ICON_SCALE := 0.74  # 絵柄の大きさ（96x118 の牌で描いた絵を縮める）
const LAYOUTS := "res://story/layouts.txt"

# 絵柄のセット（面ごと）: [名前, 地の色]（絵はコードで描く → draw_icon）
const SETS := {
	"letter": [["envelope", "f3e6cf"], ["stamp", "d9e4f5"], ["pen", "dde3ee"], ["ribbon", "f7cfd8"],
		["seal", "f6d6c8"], ["paper", "eef0e2"], ["pencil", "fff0b3"], ["sticker", "e6dcf5"]],
	"friends": [["usagi", "f7e1ea"], ["tanuki", "eadcc8"], ["kitsune", "fbe3c8"], ["fukurou", "e2dccd"],
		["carrot", "fde2c4"], ["leaf", "d6ecd9"], ["card", "dfe6f7"], ["old_letter", "f3e6cf"]],
	"drink": [["teacup", "f3d9c4"], ["teapot", "d9e4f5"], ["milk", "e3eef7"], ["lemon", "fbf3c4"],
		["sugar", "efe6f2"], ["tin", "d6e6dc"], ["mint", "dcf0dc"], ["honey", "fbe6c0"]],
	"sweets": [["teacup", "f3d9c4"], ["cake", "f7cfd8"], ["cookie", "efe0b8"], ["macaron", "d6ecd9"],
		["donut", "f9e3c0"], ["strawberry", "fbd5cf"], ["pudding", "fff0b3"], ["teapot", "d9e4f5"]],
	"deco": [["flower", "f7d9e4"], ["candle", "f6ecd8"], ["bunting", "e3eef7"], ["lamp", "fbecc4"],
		["ribbon", "f7cfd8"], ["star", "e6dcf5"], ["heart", "fbd5cf"], ["teacup", "f3d9c4"]],
	# おまけ「特製ブレンド」: 12種（似た色が多くて見分けがむずかしい）
	"blend": [["teacup", "f3d9c4"], ["teapot", "d9e4f5"], ["cake", "f7cfd8"], ["cookie", "efe0b8"],
		["macaron", "d6ecd9"], ["strawberry", "fbd5cf"], ["lemon", "fbf3c4"], ["honey", "fbe6c0"],
		["envelope", "f3e6cf"], ["star", "e6dcf5"], ["flower", "f7d9e4"], ["mint", "dcf0dc"]],
}
var kinds: Array = SETS["sweets"]


func use_set(name: String) -> void:
	kinds = SETS.get(name, SETS["sweets"])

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
	elapsed = 0.0
	idle = 0.0
	running = true
	queue_redraw()


func target() -> float:
	return PACE[pace].per_pair * tiles.size() / 2.0


func beat_target() -> bool:
	return elapsed <= target()


static func clock(sec: float) -> String:
	var s := int(sec)
	return "%d:%02d" % [s / 60, s % 60]


func _process(delta: float) -> void:
	update_fx(delta)
	if not running:
		return
	elapsed += delta
	idle += delta
	if idle >= PACE[pace].idle:
		idle = 0.0
		idle_hint.emit()
	update_timer()


func update_timer() -> void:
	if timer_label == null:
		return
	if pace == "normal" and show_target:
		timer_label.text = Tr.t("タイム %s ／ 目標 %s") % [clock(elapsed), clock(target())]
		timer_label.modulate = Color(1, 1, 1, 1) if beat_target() else Color(1, 1, 1, 0.5)
	else:
		timer_label.text = Tr.t("タイム %s") % clock(elapsed)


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
		var ks := []
		for k in pairs:
			ks.append(k % kinds.size())
		ks.shuffle()
		for k in pairs:
			tiles[order[k * 2]].kind = ks[k]
			tiles[order[k * 2 + 1]].kind = ks[k]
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
		pop(i)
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
		pop(i)
		owner_sfx("click")
	queue_redraw()


# ---------------------------------------------------------------- 1手もどす（2026-11-29）
var history := []   # 取った組 [a, b] の順番。「まぜる」で絵柄が変わるので、まぜたら空にする


func can_undo() -> bool:
	return not history.is_empty() and not busy and running


func undo() -> void:
	if not can_undo():
		return
	var pr: Array = history.pop_back()
	for i in pr:
		tiles[i].alive = true
		sparkle(i, Color("9ad0c8"))
	picked = -1
	hint_idx = []
	idle = 0.0
	update_info()
	queue_redraw()
	moved.emit()


# ---------------------------------------------------------------- キラキラ（選んだとき・消えたとき）
var parts := []     # {p, v, life, max, col, r}
var rings := []     # {c, life}


func pop(i: int) -> void:
	rings.append({"c": tile_rect(tiles[i]).get_center(), "life": 0.3})


func sparkle(i: int, col := Color("ffd76a")) -> void:
	var c := tile_rect(tiles[i]).get_center()
	for k in 10:
		var ang := TAU * k / 10.0 + randf() * 0.4
		var sp := randf_range(90.0, 170.0)
		var life := randf_range(0.4, 0.6)
		parts.append({"p": c, "v": Vector2(cos(ang), sin(ang)) * sp, "life": life, "max": life,
			"col": col if k % 2 == 0 else Color("fff4d0"), "r": randf_range(5.0, 9.0)})


func update_fx(delta: float) -> void:
	if parts.is_empty() and rings.is_empty():
		return
	for p in parts:
		p.life -= delta
		p.p += p.v * delta
		p.v *= 0.9
	parts = parts.filter(func(p): return p.life > 0.0)
	for r in rings:
		r.life -= delta
	rings = rings.filter(func(r): return r.life > 0.0)
	queue_redraw()


func draw_fx() -> void:
	for r in rings:
		var k: float = 1.0 - r.life / 0.3
		draw_arc(r.c, 30.0 + 26.0 * k, 0.0, TAU, 32, Color("e0702a", 0.7 * (1.0 - k)), 4.0)
	for p in parts:
		var k: float = p.life / p.max
		var col: Color = p.col
		col.a = k
		draw_colored_polygon(PackedVector2Array(star_pts(p.p, p.r * (0.6 + 0.4 * k), p.r * 0.45)), col)


func remove_pair(a: int, b: int) -> void:
	busy = true
	tiles[a].alive = false
	tiles[b].alive = false
	history.append([a, b])
	sparkle(a)
	sparkle(b)
	idle = 0.0  # 1組取れたら「手が止まった」の数え直し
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
		running = false
		update_timer()
		cleared.emit()
		return
	if find_pair().is_empty():
		stuck.emit()
	else:
		moved.emit()
	update_info()


signal stuck
signal moved   # 1組取れた／まぜた（main が「まぜてね」の文やひつじさんの吹き出しを消す）


func shuffle_left() -> void:
	picked = -1
	history.clear()  # 絵柄が配り直されるので、もどせなくする
	hint_idx = []
	var idx := range(tiles.size()).filter(func(i): return tiles[i].alive)
	if not deal(idx):
		flatten(idx)
		deal(idx)
	idle = 0.0
	update_info()
	queue_redraw()
	moved.emit()


func hint() -> void:
	idle = 0.0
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
	draw_fx()


func draw_tile(rc: Rect2, t: Dictionary, i: int, a: float) -> void:
	var free: bool = t.alive and is_free(i)
	var side := Color("b89a78", a)
	var lift: float = 6.0 + 5.0 * t.l  # 上の段ほど影を大きく（浮いて見えるように）
	draw_rect(Rect2(rc.position + Vector2(lift, lift + 2), rc.size), Color(0, 0, 0, 0.22 * a))
	draw_rect(Rect2(rc.position + Vector2(4, 5), rc.size), side)
	var face := Color(kinds[t.kind][1])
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
	draw_icon(kinds[t.kind][0], Vector2.ZERO, a * (1.0 if free else 0.7))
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
			draw_circle(p, 9, Color("f9e3c0", a))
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
		_:
			draw_icon_more(kind, p, a)


# ---- 描くための小さな道具
func poly(pts: Array, col: Color, ink: Color, w := 2.0) -> void:
	var pa := PackedVector2Array(pts)
	draw_colored_polygon(pa, col)
	pa.append(pts[0])
	draw_polyline(pa, ink, w)


func star_pts(c: Vector2, r1: float, r2: float) -> Array:
	var pts := []
	for k in 10:
		var ang := -PI / 2 + k * PI / 5
		pts.append(c + Vector2(cos(ang), sin(ang)) * (r1 if k % 2 == 0 else r2))
	return pts


func heart(c: Vector2, s: float, col: Color, ink: Color) -> void:
	draw_circle(c + Vector2(-s * 0.5, -s * 0.2), s * 0.55, col)
	draw_circle(c + Vector2(s * 0.5, -s * 0.2), s * 0.55, col)
	draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 1.02, 0), c + Vector2(s * 1.02, 0), c + Vector2(0, s * 1.1)]), col)


func eyes(c: Vector2, dx: float, r: float, a: float) -> void:
	draw_circle(c + Vector2(-dx, 0), r, Color("2b2018", a))
	draw_circle(c + Vector2(dx, 0), r, Color("2b2018", a))


func draw_icon_more(kind: String, p: Vector2, a: float) -> void:
	var ink := Color("5a3e2b", a)
	var white := Color("fffdf7", a)
	match kind:
		# ---------------- 招待状
		"envelope":
			poly([p + Vector2(-28, -18), p + Vector2(28, -18), p + Vector2(28, 18), p + Vector2(-28, 18)], white, ink)
			draw_polyline(PackedVector2Array([p + Vector2(-28, -18), p + Vector2(0, 4), p + Vector2(28, -18)]), ink, 2)
		"stamp":
			draw_rect(Rect2(p + Vector2(-20, -25), Vector2(40, 50)), white)
			for k in 6:  # ぎざぎざのふち
				draw_circle(p + Vector2(-20, -21 + k * 8.4), 2.5, Color("d9e4f5", a))
				draw_circle(p + Vector2(20, -21 + k * 8.4), 2.5, Color("d9e4f5", a))
			draw_rect(Rect2(p + Vector2(-13, -18), Vector2(26, 36)), Color("8fb8e8", a))
			draw_circle(p + Vector2(0, -2), 7, Color("f28fb0", a))
			draw_line(p + Vector2(0, 5), p + Vector2(0, 14), Color("4caf50", a), 3)
		"pen":
			draw_line(p + Vector2(-16, 18), p + Vector2(16, -22), Color("2f3e66", a), 11)
			draw_line(p + Vector2(-6, 6), p + Vector2(-2, 1), Color("e0b040", a), 11)
			poly([p + Vector2(-21, 15), p + Vector2(-11, 23), p + Vector2(-26, 30)], Color("e0b040", a), ink, 1.5)
		"ribbon":
			poly([p + Vector2(0, 0), p + Vector2(-26, -16), p + Vector2(-26, 14)], Color("f06a8a", a), ink)
			poly([p + Vector2(0, 0), p + Vector2(26, -16), p + Vector2(26, 14)], Color("f06a8a", a), ink)
			poly([p + Vector2(-4, 4), p + Vector2(-12, 26), p + Vector2(-4, 22)], Color("e05075", a), ink, 1.5)
			poly([p + Vector2(4, 4), p + Vector2(12, 26), p + Vector2(4, 22)], Color("e05075", a), ink, 1.5)
			draw_circle(p, 7, Color("e05075", a))
		"seal":
			draw_circle(p, 23, Color("c0392b", a))
			draw_circle(p, 15, Color("a52a1f", a))
			heart(p + Vector2(0, -2), 7, Color("e8705f", a), ink)
		"paper":
			poly([p + Vector2(-20, -27), p + Vector2(20, -27), p + Vector2(20, 27), p + Vector2(-20, 27)], white, ink)
			for k in 4:
				draw_line(p + Vector2(-13, -14 + k * 10), p + Vector2(13, -14 + k * 10), Color("b8a890", a), 2)
		"pencil":
			draw_line(p + Vector2(-14, 16), p + Vector2(18, -20), Color("f2c230", a), 12)
			draw_line(p + Vector2(18, -20), p + Vector2(22, -25), Color("f08a9a", a), 12)
			poly([p + Vector2(-19, 11), p + Vector2(-9, 21), p + Vector2(-26, 28)], Color("f1d9b0", a), ink, 1.5)
			draw_circle(p + Vector2(-24, 26), 2.5, Color("333333", a))
		"sticker":
			poly(star_pts(p, 27, 12), Color("f7d44a", a), ink)
		# ---------------- 招待するみんな
		"usagi":
			for dx in [-9, 9]:
				draw_rect(Rect2(p + Vector2(dx - 5, -32), Vector2(10, 26)), white)
				draw_rect(Rect2(p + Vector2(dx - 2, -28), Vector2(4, 18)), Color("f6b6c8", a))
			draw_circle(p + Vector2(0, 6), 21, white)
			draw_arc(p + Vector2(0, 6), 21, 0, TAU, 32, ink, 2)
			eyes(p + Vector2(0, 4), 8, 3, a)
			draw_circle(p + Vector2(0, 12), 3, Color("f28fb0", a))
		"tanuki":
			draw_circle(p + Vector2(-16, -14), 8, Color("8a6a4a", a))
			draw_circle(p + Vector2(16, -14), 8, Color("8a6a4a", a))
			draw_circle(p + Vector2(0, 4), 23, Color("a8865f", a))
			draw_circle(p + Vector2(-9, 0), 8, Color("4a3a2c", a))
			draw_circle(p + Vector2(9, 0), 8, Color("4a3a2c", a))
			draw_circle(p + Vector2(0, 14), 9, Color("f3e6cf", a))
			eyes(p + Vector2(0, 0), 9, 2.5, a)
			draw_circle(p + Vector2(-9, 0), 1.2, white)
			draw_circle(p + Vector2(9, 0), 1.2, white)
			draw_circle(p + Vector2(0, 11), 3, Color("2b2018", a))
		"kitsune":
			poly([p + Vector2(-24, -6), p + Vector2(-20, -30), p + Vector2(-6, -12)], Color("e8873a", a), ink)
			poly([p + Vector2(24, -6), p + Vector2(20, -30), p + Vector2(6, -12)], Color("e8873a", a), ink)
			poly([p + Vector2(-26, -10), p + Vector2(26, -10), p + Vector2(0, 26)], Color("e8873a", a), ink)
			poly([p + Vector2(-16, 2), p + Vector2(16, 2), p + Vector2(0, 26)], Color("fff4e6", a), ink, 1.5)
			eyes(p + Vector2(0, -2), 9, 2.5, a)
			draw_circle(p + Vector2(0, 22), 3, Color("2b2018", a))
		"fukurou":
			poly([p + Vector2(-22, -14), p + Vector2(-16, -30), p + Vector2(-8, -18)], Color("8a6a4a", a), ink, 1.5)
			poly([p + Vector2(22, -14), p + Vector2(16, -30), p + Vector2(8, -18)], Color("8a6a4a", a), ink, 1.5)
			draw_circle(p + Vector2(0, 4), 24, Color("9a7a58", a))
			draw_circle(p + Vector2(-10, 0), 10, white)
			draw_circle(p + Vector2(10, 0), 10, white)
			eyes(p + Vector2(0, 0), 10, 4.5, a)
			poly([p + Vector2(-4, 10), p + Vector2(4, 10), p + Vector2(0, 17)], Color("f0a030", a), ink, 1.5)
		"carrot":
			poly([p + Vector2(-12, -12), p + Vector2(12, -12), p + Vector2(0, 28)], Color("f08a30", a), ink)
			for d in [-8, 0, 8]:
				draw_line(p + Vector2(0, -12), p + Vector2(d, -28), Color("4caf50", a), 5)
		"leaf":
			poly([p + Vector2(0, -28), p + Vector2(18, -6), p + Vector2(10, 18), p + Vector2(0, 24), p + Vector2(-10, 18), p + Vector2(-18, -6)], Color("6cbf6a", a), ink)
			draw_line(p + Vector2(0, -22), p + Vector2(0, 30), Color("3f8a3e", a), 2)
		"card":
			poly([p + Vector2(-18, -26), p + Vector2(18, -26), p + Vector2(18, 26), p + Vector2(-18, 26)], Color("5b7fd6", a), Color("d9b040", a), 4)
			draw_rect(Rect2(p + Vector2(-12, -19), Vector2(24, 24)), Color("cfe0ff", a))
			poly(star_pts(p + Vector2(0, -7), 10, 4.5), Color("f7d44a", a), ink, 1)
			draw_line(p + Vector2(-11, 13), p + Vector2(11, 13), white, 2)
		"old_letter":
			poly([p + Vector2(-28, -17), p + Vector2(28, -17), p + Vector2(28, 17), p + Vector2(-28, 17)], Color("efe0c0", a), ink)
			draw_polyline(PackedVector2Array([p + Vector2(-28, -17), p + Vector2(0, 3), p + Vector2(28, -17)]), ink, 2)
			draw_circle(p + Vector2(0, 3), 7, Color("c0392b", a))
		# ---------------- 飲み物
		"milk":
			poly([p + Vector2(-14, -20), p + Vector2(10, -20), p + Vector2(18, -26), p + Vector2(16, -14), p + Vector2(18, 24), p + Vector2(-18, 24)], white, ink)
			draw_rect(Rect2(p + Vector2(-17, 4), Vector2(34, 7)), Color("6a9fe0", a))
			draw_arc(p + Vector2(-20, 2), 8, PI / 2, PI * 1.5, 10, ink, 3)
		"lemon":
			draw_circle(p, 24, Color("f7d44a", a))
			draw_circle(p, 19, Color("fff3a8", a))
			for k in 8:
				var ang := k * TAU / 8
				draw_line(p, p + Vector2(cos(ang), sin(ang)) * 18, Color("f7d44a", a), 2)
			draw_arc(p, 24, 0, TAU, 32, ink, 2)
		"sugar":
			poly([p + Vector2(-24, -6), p + Vector2(-2, -6), p + Vector2(-2, 16), p + Vector2(-24, 16)], white, ink)
			poly([p + Vector2(2, -2), p + Vector2(24, -2), p + Vector2(24, 20), p + Vector2(2, 20)], white, ink)
			poly([p + Vector2(-12, -26), p + Vector2(10, -26), p + Vector2(10, -6), p + Vector2(-12, -6)], white, ink)
		"tin":
			draw_rect(Rect2(p + Vector2(-18, -22), Vector2(36, 46)), Color("2e6b4f", a))
			draw_rect(Rect2(p + Vector2(-20, -27), Vector2(40, 8)), Color("c9a340", a))
			draw_rect(Rect2(p + Vector2(-12, -8), Vector2(24, 18)), Color("f3e6cf", a))
			draw_circle(p + Vector2(0, 1), 4, Color("2e6b4f", a))
			draw_rect(Rect2(p + Vector2(-18, -27), Vector2(36, 51)), ink, false, 2)
		"mint":
			poly([p + Vector2(0, 20), p + Vector2(-22, -2), p + Vector2(-14, -22), p + Vector2(-2, -8)], Color("5cc08a", a), ink)
			poly([p + Vector2(0, 20), p + Vector2(22, -6), p + Vector2(12, -26), p + Vector2(2, -8)], Color("4aa876", a), ink)
			draw_line(p + Vector2(0, 20), p + Vector2(0, 30), Color("3f8a3e", a), 3)
		"honey":
			draw_circle(p + Vector2(0, 6), 20, Color("f2b134", a))
			draw_arc(p + Vector2(0, 6), 20, 0, TAU, 32, ink, 2)
			draw_rect(Rect2(p + Vector2(-14, -20), Vector2(28, 9)), Color("c98a2b", a))
			draw_rect(Rect2(p + Vector2(-14, -20), Vector2(28, 9)), ink, false, 2)
			draw_circle(p + Vector2(8, 22), 4, Color("f2b134", a))
		# ---------------- 飾りつけ
		"flower":
			for k in 5:
				var ang := -PI / 2 + k * TAU / 5
				draw_circle(p + Vector2(cos(ang), sin(ang)) * 14, 11, Color("f48fb1", a))
			draw_circle(p, 9, Color("f7d44a", a))
		"candle":
			draw_rect(Rect2(p + Vector2(-9, -6), Vector2(18, 32)), white)
			draw_rect(Rect2(p + Vector2(-9, -6), Vector2(18, 32)), ink, false, 2)
			poly([p + Vector2(0, -28), p + Vector2(7, -16), p + Vector2(0, -9), p + Vector2(-7, -16)], Color("f6a530", a), Color("e0702a", a), 1.5)
		"bunting":
			draw_line(p + Vector2(-30, -18), p + Vector2(30, -18), ink, 2)
			var cols := ["f06a8a", "f7d44a", "6a9fe0"]
			for k in 3:
				var x := -24 + k * 20
				poly([p + Vector2(x - 8, -18), p + Vector2(x + 8, -18), p + Vector2(x, 6)], Color(cols[k], a), ink, 1.5)
			draw_line(p + Vector2(-30, 8), p + Vector2(30, 8), ink, 2)
			for k in 2:
				var x := -14 + k * 20
				poly([p + Vector2(x - 8, 8), p + Vector2(x + 8, 8), p + Vector2(x, 28)], Color(cols[k + 1], a), ink, 1.5)
		"lamp":
			draw_rect(Rect2(p + Vector2(-10, -28), Vector2(20, 6)), Color("5a4636", a))
			draw_rect(Rect2(p + Vector2(-14, -22), Vector2(28, 36)), Color("ffe48a", a))
			draw_rect(Rect2(p + Vector2(-14, -22), Vector2(28, 36)), ink, false, 2)
			draw_line(p + Vector2(0, -22), p + Vector2(0, 14), ink, 2)
			draw_rect(Rect2(p + Vector2(-16, 14), Vector2(32, 8)), Color("5a4636", a))
		"star":
			poly(star_pts(p, 28, 12), Color("f7d44a", a), ink)
			draw_circle(p + Vector2(-5, -3), 2, Color("2b2018", a))
			draw_circle(p + Vector2(5, -3), 2, Color("2b2018", a))
		"heart":
			heart(p + Vector2(0, -4), 20, Color("e8505f", a), ink)
			draw_circle(p + Vector2(-9, -10), 4, Color(1, 1, 1, 0.6 * a))
