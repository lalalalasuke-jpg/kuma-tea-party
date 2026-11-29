extends Control
# くま紳士のお茶会パズル（仮） — 台本（story/story.txt）を読んで進め、@puzzle で牌そろえパズルをはさむ。
# 画面: 上に場所の帯 → 背景＋立ち絵（4:3）→ セリフの枠 → 選択肢。
# お話を直すときは story.txt だけを直せばよい（書き方は story.txt の先頭）。

const STORY := "res://story/story.txt"
const SAVE := "user://kuma_tiles.cfg"
const W := 720
const BG_Y := 80
const BG_H := 540

# エンディング: [名前, タイトル, ひとこと]
const ENDINGS := [
	["party", "ささやかなお茶会", "みんなが集まって、10周年をお祝いした"],
	["party_good", "にぎやかなお茶会", "ごほうびがお茶会を少しだけ豪華にした"],
	["party_best", "最高のお茶会", "5つのごほうびが全部そろった、10年でいちばんの日"],
]
# おまけ（エンディングを1つ見るとひらく。図鑑の数には入れない）
const BLEND := ["blend", "マスターの特製ブレンド", "くま紳士の顔に並んだ茶葉の缶を、ぜんぶそろえた"]
const PLACE := {"home": "ららすけの家", "outside": "カードショップ", "oripa": "カードショップ",
	"shop": "カードショップ", "register": "カードショップ", "showcase": "カードショップ",
	"cafe": "喫茶店", "cafe_party": "喫茶店", "pon_match": "喫茶店", "party_best": "喫茶店", "park": "公園", "park_bench": "公園", "park_rain": "公園"}

const NO_FLIP := []  # 左に置いても反転しない立ち絵の名前（正面向きの絵など）
static var save_path := SAVE  # テスト用に差し替えられるように

var ops: Array = []          # 台本を1行ずつにしたもの
var labels := {}             # *名前 → 行番号
var pc := 0
var flags := {}
var words := {}             # @let で覚えた言葉（$名前 で使う）
var visited := {}
var seen := {}               # 見たエンディング
var mode := "title"          # title / say / menu / ending / gallery
var typing := false
var tw: Tween

var bg_rect: TextureRect
var rain: Rain
var char_layer: Control
var place_label: Label
var text_panel: Panel
var name_label: Label
var text_label: Label
var next_mark: Label
var choice_box: GridContainer
var overlay: Control
var menu_btn: Button

# ---- 音（効果音 sfx/・BGM bgm/。tools/make_sounds.py で作ったもの）
const VOICE := {"ららすけ": 0.72, "うさぎ": 1.35, "たぬき": 1.18, "きつね": 1.02, "ふくろう": 0.58,
	"ポン吉": 0.66, "マスター": 0.85, "テレビ": 1.25, "？？？": 0.95}  # 文字の音の高さ（話す人ごと）
var sound_on := true
var sound_btn: Button
var sfx_players: Array = []
var sfx_next := 0
var sfx_cache := {}
var bgm_player: AudioStreamPlayer
var amb_player: AudioStreamPlayer
var bgm_name := ""
var amb_on := false
var blip_pitch := 0.0
var last_chars := 0


func _ready() -> void:
	load_save()
	parse_story()
	build_ui()
	setup_audio()
	show_title()


# ---------------------------------------------------------------- 台本の読み込み
func parse_story() -> void:
	var f := FileAccess.open(STORY, FileAccess.READ)
	var re := RegEx.new()
	re.compile("^(.+?)「(.*)」$")
	while not f.eof_reached():
		var s := f.get_line().strip_edges()
		if s == "" or s.begins_with("#"):
			continue
		if s.begins_with("*"):
			labels[s.substr(1)] = ops.size()
		elif s.begins_with("@"):
			var parts := s.substr(1).split(" ", false, 1)
			ops.append({"t": "cmd", "c": parts[0], "a": parts[1] if parts.size() > 1 else ""})
		elif s.begins_with("- "):
			var body := s.substr(2)
			var cond := ""
			if body.contains(" ? "):
				cond = body.get_slice(" ? ", 1).strip_edges()
				body = body.get_slice(" ? ", 0)
			ops.append({"t": "opt", "text": body.get_slice(" -> ", 0).strip_edges(),
				"to": body.get_slice(" -> ", 1).strip_edges(), "cond": cond})
		else:
			var m := re.search(s)
			if m:
				ops.append({"t": "say", "who": m.get_string(1), "text": m.get_string(2)})
			else:
				ops.append({"t": "say", "who": "", "text": s})


func check(cond: String) -> bool:
	if cond == "":
		return true
	for any in cond.split("|"):
		var ok := true
		for a in any.split("&"):
			a = a.strip_edges()
			if a.begins_with("!"):
				ok = ok and int(flags.get(a.substr(1), 0)) == 0
			elif a.contains(">="):
				ok = ok and int(flags.get(a.get_slice(">=", 0), 0)) >= int(a.get_slice(">=", 1))
			elif a.contains("="):  # first=usagi（@let で覚えた言葉とくらべる）
				ok = ok and str(words.get(a.get_slice("=", 0), "")) == a.get_slice("=", 1)
			else:
				ok = ok and int(flags.get(a, 0)) != 0
		if ok:
			return true
	return false


func jump(label: String) -> void:
	if not labels.has(label):
		push_error("台本に *%s がない" % label)
		return
	visited[label] = true
	pc = labels[label]


# ---------------------------------------------------------------- 進める
func start_game() -> void:
	menu_btn.text = Tr.t("タイトルへ")  # ことばを切り替えたあとでも合うように
	flags = {}
	words = {}
	visited = {}
	clear_overlay()
	text_panel.show()
	jump("start")
	step()


func step() -> void:
	clear_choices()
	while pc < ops.size():
		var op: Dictionary = ops[pc]
		match op.t:
			"say":
				pc += 1
				show_line(op.who, op.text)
				return
			"opt":
				var opts := []
				while pc < ops.size() and ops[pc].t == "opt":
					if check(ops[pc].cond):
						opts.append(ops[pc])
					pc += 1
				show_choices(opts)
				return
			"cmd":
				pc += 1
				var a: String = op.a
				match op.c:
					"bg": set_bg(a)
					"ch": set_chars(a)
					"set": flags[a] = 1
					"let":  # @let 名前 値 → あとで $名前 で使える（例: 最初に招待状を渡した人）
						words[a.get_slice(" ", 0)] = a.get_slice(" ", 1)
					"se": sfx(a)
					"add": flags[a] = int(flags.get(a, 0)) + 1
					"goto":
						jump(a)
					"if":
						if check(a.get_slice("->", 0).strip_edges()):
							jump(a.get_slice("->", 1).strip_edges())
					"end":
						show_ending(a)
						return
					"puzzle":
						show_puzzle(a)
						return
					_:
						push_error("知らない命令 @%s" % op.c)


func tap() -> void:
	if mode != "say":
		return
	if typing:
		finish_typing()
	else:
		step()


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		tap()


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_accept"):
		tap()


# ---------------------------------------------------------------- 画面
func build_ui() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var base := ColorRect.new()
	base.color = Color("f6efe4")
	base.size = Vector2(W, 1280)
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(base)

	var bar := ColorRect.new()
	bar.color = Color("5a4636")
	bar.size = Vector2(W, BG_Y)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bar)
	place_label = label("", 30, Color.WHITE)
	place_label.position = Vector2(24, 18)
	add_child(place_label)
	menu_btn = button("タイトルへ", 22)
	menu_btn.position = Vector2(W - 170, 14)
	menu_btn.size = Vector2(150, 52)
	menu_btn.pressed.connect(show_title)
	add_child(menu_btn)
	sound_btn = button("♪", 26)
	sound_btn.position = Vector2(W - 240, 14)
	sound_btn.size = Vector2(56, 52)
	sound_btn.pressed.connect(toggle_sound)
	add_child(sound_btn)

	var stage := Control.new()
	stage.position = Vector2(0, BG_Y)
	stage.size = Vector2(W, BG_H)
	stage.clip_contents = true
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stage)
	bg_rect = TextureRect.new()
	bg_rect.size = Vector2(W, BG_H)
	bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(bg_rect)
	char_layer = Control.new()
	char_layer.size = Vector2(W, BG_H)
	char_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(char_layer)
	rain = Rain.new()
	rain.size = Vector2(W, BG_H)
	rain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rain.hide()
	stage.add_child(rain)

	text_panel = Panel.new()
	text_panel.position = Vector2(16, BG_Y + BG_H + 16)
	text_panel.size = Vector2(W - 32, 280)
	text_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_panel.add_theme_stylebox_override("panel", box(Color("fffaf2"), Color("5a4636")))
	add_child(text_panel)
	name_label = label("", 26, Color("a0522d"))
	name_label.position = Vector2(24, 14)
	text_panel.add_child(name_label)
	text_label = label("", 31, Color("3a2a20"))
	text_label.position = Vector2(24, 56)
	text_label.size = Vector2(W - 32 - 48, 210)
	text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_panel.add_child(text_label)
	next_mark = label("▼", 22, Color("a0522d"))
	next_mark.position = Vector2(W - 32 - 44, 244)
	text_panel.add_child(next_mark)

	choice_box = GridContainer.new()
	choice_box.position = Vector2(16, BG_Y + BG_H + 312)
	choice_box.size = Vector2(W - 32, 0)
	choice_box.add_theme_constant_override("h_separation", 10)
	choice_box.add_theme_constant_override("v_separation", 6)
	add_child(choice_box)

	overlay = Control.new()
	overlay.size = Vector2(W, 1280)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(overlay)


func set_bg(a: String) -> void:
	var name := a.get_slice(" ", 0)
	bg_rect.texture = load("res://art/bg/%s.jpg" % name)
	place_label.text = Tr.t(PLACE.get(name, ""))
	rain.visible = a.contains("rain")  # rain: 雨を降らせて暗く（外の絵で使う）
	var dark := a.contains("rain") or a.contains("dark")  # dark: 暗くするだけ（雨の日の店内）
	bg_rect.modulate = Color(0.62, 0.66, 0.78) if dark else Color.WHITE
	if dark:  # 雨の日は音楽を止めて雨の音だけ
		play_bgm("")
	elif name.begins_with("park"):
		play_bgm("evening")
	else:
		play_bgm("day")
	set_amb(dark)


func set_chars(a: String) -> void:
	for c in char_layer.get_children():
		c.queue_free()
	if a.strip_edges() == "-":
		return
	var names := a.split(" ", false)
	# 2人のときは、くまをいつも右に（モノクルがあるので反転しない）。左の人は反転して右向き＝くまと向かい合う
	if names.size() == 2 and names[0].begins_with("kuma"):
		names = PackedStringArray([names[1], names[0]])
	var xs := [W / 2.0] if names.size() == 1 else [W * 0.28, W * 0.72]
	for i in names.size():
		var tex: Texture2D = load("res://art/ch/%s.png" % names[i])
		var h := 420.0
		var sc := h / tex.get_height()
		var t := TextureRect.new()
		t.texture = tex
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.size = Vector2(tex.get_width() * sc, h)
		t.position = Vector2(xs[i] - t.size.x / 2, BG_H - h - 6)
		t.flip_h = names.size() == 2 and i == 0 and not names[i] in NO_FLIP
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		char_layer.add_child(t)


func show_line(who: String, text: String) -> void:
	mode = "say"
	name_label.text = Tr.t(who)
	blip_pitch = VOICE.get(who, 0.0)  # 地の文は音なし
	last_chars = 0
	text_label.text = Tr.t(text).replace("\\n", "\n")  # 台本の \n で改行
	text_label.visible_characters = 0
	next_mark.hide()
	typing = true
	if tw:
		tw.kill()
	tw = create_tween()
	var n := text_label.get_total_character_count()
	tw.tween_property(text_label, "visible_characters", n, n * 0.035)
	tw.tween_callback(finish_typing)


func finish_typing() -> void:
	if tw:
		tw.kill()
	typing = false
	text_label.visible_characters = -1
	next_mark.visible = mode == "say"


func show_choices(opts: Array) -> void:
	mode = "menu"
	finish_typing()
	next_mark.hide()
	choice_box.columns = 2 if opts.size() > 5 else 1
	var bw := (W - 32 - 10) / 2.0 if choice_box.columns == 2 else W - 32.0
	for o in opts:
		var b := button(o.text, 25)
		b.custom_minimum_size = Vector2(bw, 60 if opts.size() <= 5 or opts.size() > 8 else 70)
		if visited.has(o.to):  # もう見た選択肢は少しうすく
			b.add_theme_color_override("font_color", Color("9a8a7c"))
		b.pressed.connect(func(): choose(o.to))
		choice_box.add_child(b)


func choose(to: String) -> void:
	jump(to)
	step()


func clear_choices() -> void:
	for c in choice_box.get_children():
		c.queue_free()


# ---------------------------------------------------------------- タイトル・エンディング・図鑑
func clear_overlay() -> void:
	for c in overlay.get_children():
		c.queue_free()
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE


func cover(col: Color) -> Control:
	clear_overlay()
	clear_choices()
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	var r := ColorRect.new()
	r.color = col
	r.size = Vector2(W, 1280)
	overlay.add_child(r)
	return r


func show_title() -> void:
	mode = "title"
	play_bgm("day")
	set_amb(false)
	text_panel.hide()
	if tw:
		tw.kill()
	cover(Color("f6efe4"))
	var pic := TextureRect.new()
	pic.texture = load("res://art/bg/cafe.jpg")
	pic.position = Vector2(0, 0)
	pic.size = Vector2(W, BG_H)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	overlay.add_child(pic)
	var kuma := TextureRect.new()
	kuma.texture = load("res://art/ch/kuma_koucha.png")
	kuma.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	kuma.size = Vector2(300, 360)
	kuma.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	kuma.position = Vector2(W / 2.0 - 150, BG_H - 340)
	overlay.add_child(kuma)
	var t := label("くま紳士の\nお茶会パズル", 64 if Tr.lang == "ja" else 52, Color("5a4636"))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	t.position = Vector2(0, BG_H + 30)
	t.size = Vector2(W, 180)
	overlay.add_child(t)
	var y := BG_H + 250
	var items := [["はじめから", show_pace_select], [Tr.t("エンディング図鑑（%d/%d）") % [endings_seen(), ENDINGS.size()], show_gallery]]
	if endings_seen() > 0:  # エンディングを1つ見たら、おまけの面がひらく
		items.append(["おまけ：マスターの特製ブレンド", start_blend])
	for item in items:
		var b := button(item[0], 30)
		b.position = Vector2(120, y)
		b.size = Vector2(W - 240, 90)
		b.pressed.connect(item[1])
		overlay.add_child(b)
		y += 115
	# ことばの切り替え（右下の小さなボタン）
	var lb := button("English" if Tr.lang == "ja" else "日本語", 24)
	lb.position = Vector2(W - 200, 1280 - 80)
	lb.size = Vector2(180, 60)
	lb.pressed.connect(toggle_lang)
	overlay.add_child(lb)
	var sb := button(sound_text(), 24)  # 音のオン・オフ（左下）
	sb.position = Vector2(20, 1280 - 80)
	sb.size = Vector2(180, 60)
	sb.pressed.connect(func():
		toggle_sound()
		sb.text = sound_text())
	overlay.add_child(sb)


# のんびり／ふつう（はじめからを押したあと）。目標タイムのゆるさと、ひつじさんがヒントを出すまでの時間が変わる
var pace := "normal"


func show_pace_select() -> void:
	mode = "title"
	cover(Color("f6efe4"))
	var t := label("あそびかたを選んでね", 40, Color("5a4636"))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.position = Vector2(0, 200)
	t.size = Vector2(W, 70)
	overlay.add_child(t)
	var y := 330
	for item in [["relax", "のんびり", "目標タイムはゆったり。\n手が止まったら、ひつじさんがすぐにヒントをくれます"],
			["normal", "ふつう", "目標タイムがあります。\n早くそろえるほど、お茶会がにぎやかに"]]:
		var b := button(item[1], 36)
		b.position = Vector2(120, y)
		b.size = Vector2(W - 240, 100)
		var p: String = item[0]
		b.pressed.connect(func():
			pace = p
			start_game())
		overlay.add_child(b)
		var d := label(item[2], 24, Color("8a7464"))
		d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		d.position = Vector2(40, y + 110)
		d.size = Vector2(W - 80, 80)
		overlay.add_child(d)
		y += 260
	var note := label("どちらでも、ヒントと「まぜる」は何回でも使えます", 24, Color("8a7464"))
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.position = Vector2(0, y + 20)
	note.size = Vector2(W, 40)
	overlay.add_child(note)
	var back := button("もどる", 28)
	back.position = Vector2(200, 1100)
	back.size = Vector2(W - 400, 80)
	back.pressed.connect(show_title)
	overlay.add_child(back)


func toggle_lang() -> void:
	Tr.lang = "en" if Tr.lang == "ja" else "ja"
	write_save()
	show_title()


func all_seen() -> bool:
	return ENDINGS.all(func(x): return seen.has(x[0]))


func endings_seen() -> int:
	return ENDINGS.filter(func(x): return seen.has(x[0])).size()


func start_blend() -> void:
	pace = "normal"
	start_game()
	jump("blend")
	step()


func show_ending(id: String) -> void:
	mode = "ending"
	var epi := id == "blend"  # おまけは図鑑の数には入れない（図鑑の下に別に出す）
	var first := false
	if not epi:
		first = not seen.has(id)
	seen[id] = true
	write_save()
	text_panel.hide()
	var e: Array = BLEND if epi else ENDINGS.filter(func(x): return x[0] == id)[0]
	if is_inside_tree():
		await get_tree().create_timer(0.4).timeout
	play_bgm("")
	set_amb(false)
	sfx("jingle")
	cover(Color(0.2, 0.15, 0.1, 0.94))
	var quote := "「%s」" if Tr.lang == "ja" else "\"%s\""
	var t := label((Tr.t("おしまい") if epi else "END") + "\n" + quote % Tr.t(e[1]), 52 if Tr.lang == "ja" else 44, Color.WHITE)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.position = Vector2(0, 360)
	t.size = Vector2(W, 200)
	overlay.add_child(t)
	var s := label(Tr.t(e[2]), 26, Color("f0e0c8"))
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	s.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	s.position = Vector2(60, 580)
	s.size = Vector2(W - 120, 120)
	overlay.add_child(s)
	if first:
		var n := label(Tr.t("エンディング図鑑に登録しました（%d/%d）") % [endings_seen(), ENDINGS.size()], 24, Color("ffd27a"))
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		n.position = Vector2(0, 720)
		n.size = Vector2(W, 40)
		overlay.add_child(n)
		if endings_seen() == 1:  # はじめてのエンディング → おまけがひらく
			var u := label("おまけ「マスターの特製ブレンド」がひらきました！", 24, Color("ffd27a"))
			u.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			u.position = Vector2(0, 770)
			u.size = Vector2(W, 40)
			overlay.add_child(u)
	if epi:
		var u := label("あそんでくれて、ありがとうございました", 26, Color("ffd27a"))
		u.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		u.position = Vector2(0, 730)
		u.size = Vector2(W, 40)
		overlay.add_child(u)
	var b := button("タイトルへ", 30)
	b.position = Vector2(160, 860)
	b.size = Vector2(W - 320, 90)
	b.pressed.connect(show_title)
	overlay.add_child(b)


func show_gallery() -> void:
	mode = "gallery"
	cover(Color("f6efe4"))
	var t := label("エンディング図鑑", 44, Color("5a4636"))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.position = Vector2(0, 60)
	t.size = Vector2(W, 60)
	overlay.add_child(t)
	var y := 150
	for i in ENDINGS.size():
		var e: Array = ENDINGS[i]
		var got := seen.has(e[0])
		var p := Panel.new()
		p.position = Vector2(40, y)
		p.size = Vector2(W - 80, 158)
		p.add_theme_stylebox_override("panel", box(Color("fffaf2") if got else Color("e6ddd0"), Color("5a4636")))
		overlay.add_child(p)
		var head := label("%d. %s" % [i + 1, Tr.t(e[1]) if got else Tr.t("？？？")], 32, Color("5a4636"))
		head.position = Vector2(24, 20)
		p.add_child(head)
		var body := label(Tr.t(e[2]) if got else "まだ見ていないエンディング", 24, Color("6a5a4c"))
		body.position = Vector2(24, 70)
		body.size = Vector2(W - 128, 80)
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		p.add_child(body)
		y += 172
	# おまけ（ひらいていたら）
	if endings_seen() > 0:
		var got_b := seen.has(BLEND[0])
		var pb := Panel.new()
		pb.position = Vector2(40, y + 10)
		pb.size = Vector2(W - 80, 130)
		pb.add_theme_stylebox_override("panel", box(Color("fff6dc") if got_b else Color("e6ddd0"), Color("b07a1e")))
		overlay.add_child(pb)
		var hb := label(Tr.t("おまけ：") + (Tr.t(BLEND[1]) if got_b else Tr.t("？？？")), 28, Color("5a4636"))
		hb.position = Vector2(24, 16)
		pb.add_child(hb)
		var bb := label(Tr.t(BLEND[2]) if got_b else "タイトルの「おまけ」から挑戦できます", 22, Color("6a5a4c"))
		bb.position = Vector2(24, 62)
		bb.size = Vector2(W - 128, 60)
		bb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		pb.add_child(bb)
	var b := button("もどる", 30)
	b.position = Vector2(160, 1040 + 50)
	b.size = Vector2(W - 320, 90)
	b.pressed.connect(show_title)
	overlay.add_child(b)


# ---------------------------------------------------------------- パズル
var puzzle: Puzzle


func show_puzzle(name: String) -> void:
	mode = "puzzle"
	text_panel.hide()
	play_bgm("day")
	cover(Color("f6efe4"))
	# @puzzle 並べ方 絵柄  （例: @puzzle teapot drink ／ @puzzle $first friends）
	var args := Array(name.split(" ", false)).map(func(s): return words.get(s.substr(1), "usagi") if s.begins_with("$") else s)
	puzzle_set = args[1] if args.size() > 1 else "sweets"
	# 集めたごほうび（左上）
	var rw := label(reward_text(), 24, Color("b07a1e"))
	reward_label = rw
	rw.visible = REWARDS.has(puzzle_set)
	rw.position = Vector2(30, 26)
	rw.size = Vector2(400, 40)
	overlay.add_child(rw)
	# 見出し = 今回の並べ方の形（せっかくの形に気づいてもらう）
	var head := label(Tr.t("%sの形") % Tr.t(SHAPES.get(args[0], "")), 34, Color("5a4636"))
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.position = Vector2(0, 92)
	head.size = Vector2(W, 50)
	overlay.add_child(head)
	var rule := label("おなじ絵柄を2つずつ選んでね。上に何も乗っていなくて、左か右があいている牌だけ取れます", 20, Color("8a7464"))
	rule.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rule.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rule.position = Vector2(40, 142)
	rule.size = Vector2(W - 80, 56)
	overlay.add_child(rule)
	puzzle = Puzzle.new()
	puzzle.set_meta("main", self)
	puzzle.position = Vector2(0, 230)
	puzzle.size = Vector2(W, 680)
	overlay.add_child(puzzle)
	puzzle.use_set(puzzle_set)
	puzzle.pace = pace
	puzzle.show_target = REWARDS.has(puzzle_set)
	puzzle.setup(Puzzle.layout(args[0]))
	puzzle.center_in(puzzle.size)
	var info := label("", 24, Color("5a4636"))
	info.position = Vector2(30, 204)
	info.size = Vector2(300, 36)
	overlay.add_child(info)
	puzzle.info = info
	puzzle.update_info()
	# ボタン: もどす（1手）・ヒント・まぜる（どれも何回でも、罰なし）
	var bx := 40
	for item in [["もどす", puzzle.undo], ["ヒント", puzzle.hint], ["まぜる", puzzle.shuffle_left]]:
		var b := button(item[0], 28)
		b.position = Vector2(bx, 930)
		b.size = Vector2(200, 70)
		b.pressed.connect(item[1])
		overlay.add_child(b)
		bx += 220
	var msg := label("", 30, Color("c0502a"))
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg.position = Vector2(0, 1030)
	msg.size = Vector2(W, 50)
	overlay.add_child(msg)
	# タイマー（右上に小さく。のんびりは目標を出さず、さらに小さく）
	var tl := label("", 26 if pace == "normal" else 22, Color("8a7464"))
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tl.position = Vector2(W - 360, 204)
	tl.size = Vector2(340, 36)
	overlay.add_child(tl)
	puzzle.timer_label = tl
	puzzle.update_timer()
	# 手が止まったら、ひつじさんがヒント（左下に顔と吹き出し）
	var sheep := Control.new()
	sheep.position = Vector2(20, 1010)
	sheep.size = Vector2(W - 40, 150)
	sheep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheep.hide()
	overlay.add_child(sheep)
	var face := TextureRect.new()
	face.texture = load("res://art/ch/hitsuji_egao.png")
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	face.size = Vector2(130, 150)
	sheep.add_child(face)
	var bubble := Panel.new()
	bubble.add_theme_stylebox_override("panel", box(Color("fffaf0"), Color("a0522d")))
	bubble.position = Vector2(140, 25)
	bubble.size = Vector2(W - 200, 100)
	sheep.add_child(bubble)
	var say := label("", 26, Color("5a4636"))
	say.position = Vector2(20, 10)
	say.size = Vector2(W - 240, 80)
	say.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	say.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bubble.add_child(say)
	puzzle.idle_hint.connect(func():
		puzzle.hint()
		say.text = Tr.t(SHEEP_HINTS[randi() % SHEEP_HINTS.size()])
		msg.text = ""
		sheep.show()
		sfx("click", 1.3))
	puzzle.stuck.connect(func():
		sheep.hide()
		msg.text = Tr.t("取れる組がなくなりました。「まぜる」を押してね"))
	puzzle.moved.connect(func():  # 1組取れた・まぜた → 「まぜてね」の文とひつじさんを消す
		sheep.hide()
		msg.text = "")
	puzzle.cleared.connect(func():
		sheep.hide()
		puzzle_done(msg))


const SHEEP_HINTS := ["光っている2枚、そろいそうだよ", "ゆっくりで大丈夫。光っているところを見てみて", "その2枚、おそろいみたいだね"]
var puzzle_set := ""
var reward_label: Label


func reward_text() -> String:
	var got := 0
	for k in REWARDS:
		got += int(flags.get("fast_" + k, 0))
	return Tr.t("ごほうび ") + "★".repeat(got) + "☆".repeat(REWARDS.size() - got)

# 並べ方の名前 → 見出しの「〇〇の形」
const SHAPES := {"envelope": "封筒", "usagi": "うさぎさんの顔", "tanuki": "たぬきくんの顔", "kitsune": "きつねくんの顔",
	"fukurou": "ふくろうさんの顔", "teapot": "ティーポット", "cake": "ケーキ", "hitsuji": "マスターの顔",
	"kuma": "くま紳士の顔"}
# 絵柄（面）→ 目標より早く解けたときのお茶会のごほうび（台本 story.txt のお茶会の場面と合わせる）
const REWARDS := {"letter": ["みんなのおめかし", "招待状に合わせて、お客さんがおめかしして来てくれる"],
	"friends": ["とびきりのお祝い", "最初に招待状を届けた相手が、お祝いを持ってきてくれる"],
	"drink": ["とっておきの紅茶", "マスターが、棚の奥の茶葉を開けてくれる"],
	"sweets": ["10周年のケーキ", "マスターが、大きなケーキを焼いてくれる"],
	"deco": ["花のアーチ", "お店の入り口に、花のアーチができる"]}


func puzzle_done(msg: Label) -> void:
	sfx("jingle")
	msg.text = Tr.t("ぜんぶそろいました！")
	if REWARDS.has(puzzle_set) and puzzle.beat_target():  # 目標より早い → fast_<絵柄> の旗（台本の @if fast_letter など）
		flags["fast_" + puzzle_set] = 1
		msg.text = Tr.t("目標より早くそろいました！")
		reward_card(puzzle_set)
		reward_label.text = reward_text()
	var b := button("つぎへ", 30)
	b.position = Vector2(200, 1100)
	b.size = Vector2(W - 400, 90)
	b.pressed.connect(func():
		clear_overlay()
		text_panel.show()
		mode = "say"
		step())
	overlay.add_child(b)


# 早く解けたときの「ごほうび」カード（パズルの場所＝もう牌は全部消えている）
func reward_card(set_name: String) -> void:
	if not REWARDS.has(set_name):
		return
	var card := Panel.new()
	card.add_theme_stylebox_override("panel", box(Color("fffaf0"), Color("c9a24a")))
	card.position = Vector2(110, 380)
	card.size = Vector2(W - 220, 380)
	card.pivot_offset = card.size / 2
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(card)
	var t := label("ごほうび", 28, Color("b07a1e"))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.position = Vector2(0, 28)
	t.size = Vector2(card.size.x, 40)
	card.add_child(t)
	var star := label("★", 72, Color("e8b53a"))
	star.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	star.position = Vector2(0, 72)
	star.size = Vector2(card.size.x, 90)
	card.add_child(star)
	var nm := label(REWARDS[set_name][0], 36, Color("5a4636"))
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nm.position = Vector2(0, 175)
	nm.size = Vector2(card.size.x, 50)
	card.add_child(nm)
	var d := label(REWARDS[set_name][1], 22, Color("8a7464"))
	d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.position = Vector2(30, 240)
	d.size = Vector2(card.size.x - 60, 110)
	card.add_child(d)
	card.scale = Vector2(0.6, 0.6)
	card.modulate.a = 0.0
	var tw2 := create_tween().set_parallel()
	tw2.tween_property(card, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw2.tween_property(card, "modulate:a", 1.0, 0.25)


# ---------------------------------------------------------------- 保存
func load_save() -> void:
	# ことばは、はじめはブラウザ/PCの言語（日本語以外なら英語）。切り替えたら保存
	Tr.lang = "ja" if OS.get_locale_language() == "ja" else "en"
	var c := ConfigFile.new()
	if c.load(save_path) == OK:
		for k in c.get_value("endings", "seen", []):
			seen[k] = true
		Tr.lang = c.get_value("settings", "lang", Tr.lang)
		sound_on = c.get_value("settings", "sound", true)


func write_save() -> void:
	var c := ConfigFile.new()
	c.set_value("endings", "seen", seen.keys())
	c.set_value("settings", "lang", Tr.lang)
	c.set_value("settings", "sound", sound_on)
	c.save(save_path)


# ---------------------------------------------------------------- 部品
func label(s: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = Tr.t(s)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func button(s: String, size: int) -> Button:
	var b := Button.new()
	b.text = Tr.t(s)
	b.pressed.connect(func(): sfx("click"))
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", Color("3a2a20"))
	b.add_theme_color_override("font_hover_color", Color("3a2a20"))
	b.add_theme_color_override("font_pressed_color", Color("3a2a20"))
	b.add_theme_stylebox_override("normal", box(Color("fff3dc"), Color("a0522d")))
	b.add_theme_stylebox_override("hover", box(Color("ffe9c2"), Color("a0522d")))
	b.add_theme_stylebox_override("pressed", box(Color("f5d9a8"), Color("a0522d")))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return b


func box(bg: Color, border: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(3)
	s.set_corner_radius_all(16)
	s.content_margin_left = 12
	s.content_margin_right = 12
	return s


# 雨（線をななめに降らせる）
class Rain extends Control:
	var drops := []

	func _ready() -> void:
		for i in 90:
			drops.append(Vector2(randf() * 760, randf() * 540))

	func _process(delta: float) -> void:
		if not visible:
			return
		for i in drops.size():
			drops[i] += Vector2(-120, 900) * delta
			if drops[i].y > 560:
				drops[i] = Vector2(randf() * 800, -20)
		queue_redraw()

	func _draw() -> void:
		for d in drops:
			draw_line(d, d + Vector2(-6, 34), Color(0.85, 0.9, 1.0, 0.55), 2.0)


# ---------------------------------------------------------------- 音
func setup_audio() -> void:
	for i in 4:
		var p := AudioStreamPlayer.new()
		add_child(p)
		sfx_players.append(p)
	bgm_player = AudioStreamPlayer.new()
	bgm_player.volume_db = -7.0
	add_child(bgm_player)
	amb_player = AudioStreamPlayer.new()
	amb_player.volume_db = -4.0
	amb_player.stream = load("res://bgm/rain.wav")
	add_child(amb_player)
	update_sound_btn()


func sfx(name: String, pitch := 1.0) -> void:
	if not sound_on or sfx_players.is_empty():
		return
	var path := "res://sfx/%s.wav" % name
	if not sfx_cache.has(path):
		sfx_cache[path] = load(path)
	var p: AudioStreamPlayer = sfx_players[sfx_next]
	sfx_next = (sfx_next + 1) % sfx_players.size()
	p.stream = sfx_cache[path]
	p.pitch_scale = pitch
	p.volume_db = -9.0 if name == "blip" else 0.0
	p.play()


func play_bgm(name: String) -> void:
	if bgm_player == null or name == bgm_name:
		return
	bgm_name = name
	if name == "":
		bgm_player.stop()
		return
	bgm_player.stream = load("res://bgm/%s.wav" % name)
	if sound_on:
		bgm_player.play()


func set_amb(on: bool) -> void:
	if amb_player == null:
		return
	amb_on = on
	if on and sound_on and not amb_player.playing:
		amb_player.play()
	elif not on:
		amb_player.stop()


func toggle_sound() -> void:
	sound_on = not sound_on
	if sound_on:
		if bgm_name != "":
			bgm_player.play()
		if amb_on:
			amb_player.play()
		sfx("click")
	else:
		bgm_player.stop()
		amb_player.stop()
	update_sound_btn()
	write_save()


func sound_text() -> String:
	return "♪ ON" if sound_on else "♪ OFF"


func update_sound_btn() -> void:
	if sound_btn:
		sound_btn.modulate = Color.WHITE if sound_on else Color(1, 1, 1, 0.45)


func _process(_d: float) -> void:
	# 文字が2つ出るごとに、話す人の高さで「ぽ」
	if typing and blip_pitch > 0.0 and text_label.visible_characters >= last_chars + 2:
		last_chars = text_label.visible_characters
		sfx("blip", blip_pitch * randf_range(0.96, 1.04))
