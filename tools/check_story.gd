extends SceneTree
# 台本のチェック＋自動で遊んで、エンディングに着くか確かめる。
#   godot --headless --path . --script tools/check_story.gd
# 選択肢は文字で指定（その時点で出ていない選択肢を選ぼうとしたら NG。"!" をつけると「出ていないこと」を確かめる）。
# パズルは解けたことにして進む。「早く解けたことにする面」は fast_<絵柄> の旗を立てる。

const ASK := "「どうかなさいましたか」と声をかける"
const HELP := "「わたくしでよければ、お手伝いいたしますぞ」"
const BACK := "喫茶店にもどる"
const U := "うさぎさん（カードショップ）に届ける"
const T := "たぬきくん（カードショップ）に届ける"
const K := "きつねさん（カードショップ）に届ける"
const F := "ふくろうさん（公園）に届ける"
const ALL_FAST := ["letter", "friends", "drink", "sweets", "deco"]
# [選んでいく選択肢, 早く解けたことにする面, 着くはずのエンディング]
const ROUTES := {
	"min": [[ASK, HELP, "!" + BACK, U, BACK], [], "party"],
	"later_order": [["まずはいつもの紅茶を注文する", "「カードショップの帰りでもよろしければ」", F, BACK], ["drink"], "party_good"],
	"all_fast": [[ASK, HELP, T, K, U, F, BACK], ALL_FAST, "party_best"],
	"kitsune_first": [[ASK, HELP, K, BACK], ["sweets", "deco"], "party_good"],
	"four_fast": [[ASK, HELP, F, T, BACK], ["letter", "friends", "drink", "sweets"], "party_good", "pon_seen"],
	# かくし要素（ポン吉おじいちゃん）: たぬき or ふくろうが最初 ＆ 2面を早く解いたときだけ
	"pon_tanuki": [[ASK, HELP, T, BACK], ["friends"], "party_good", "pon_seen"],
	"pon_fukurou": [[ASK, HELP, F, U, BACK], ["friends"], "party_good", "pon_seen"],
	"no_pon_slow": [[ASK, HELP, T, F, BACK], ["drink"], "party_good", "!pon_seen"],
	"no_pon_usagi": [[ASK, HELP, U, T, F, BACK], ["friends"], "party_good", "!pon_seen"],
}
const CHECK_EN := false  # 英語版を作ったら true に
var ng := 0


func _initialize() -> void:
	var Main = load("res://scenes/main.gd")
	Main.save_path = "user://check_tmp.cfg"
	var m = Main.new()
	Tr.lang = "ja"  # 選択肢を日本語の文字で選ぶので
	m.parse_story()
	m.build_ui()
	root.add_child(m)
	var layouts := Puzzle.load_layouts()
	# 行き先・絵・パズルがあるか
	for op in m.ops:
		var to := ""
		if op.t == "opt": to = op.to
		elif op.t == "cmd" and op.c in ["goto"]: to = op.a
		elif op.t == "cmd" and op.c == "if": to = op.a.get_slice("->", 1).strip_edges()
		if to != "" and not m.labels.has(to):
			bad("行き先がない: " + to)
		if op.t == "cmd" and op.c == "bg" and not ResourceLoader.exists("res://art/bg/%s.jpg" % op.a.get_slice(" ", 0)):
			bad("背景がない: " + op.a)
		if op.t == "cmd" and op.c == "ch" and op.a != "-":
			for n in op.a.split(" ", false):
				if not ResourceLoader.exists("res://art/ch/%s.png" % n):
					bad("立ち絵がない: " + n)
		if op.t == "cmd" and op.c == "se" and not ResourceLoader.exists("res://sfx/%s.wav" % op.a):
			bad("効果音がない: " + op.a)
		if op.t == "cmd" and op.c == "puzzle":
			var a: Array = Array(op.a.split(" ", false))
			if not a[0].begins_with("$") and not layouts.has(a[0]):
				bad("並べ方がない: " + a[0])
			if a.size() < 2 or not Puzzle.SETS.has(a[1]):
				bad("絵柄がない: " + op.a)
		if CHECK_EN and op.t == "say" and not Tr.has_en(op.text):
			bad("英訳がない: " + op.text)
		if CHECK_EN and op.t == "opt" and not Tr.has_en(op.text):
			bad("選択肢の英訳がない: " + op.text)
	for r in ROUTES:
		var res := play(m, ROUTES[r][0], ROUTES[r][1])
		var want: String = ROUTES[r][2]
		var need: String = ROUTES[r][3] if ROUTES[r].size() > 3 else ""
		var has_flag := need != "" and int(m.flags.get(need.trim_prefix("!"), 0)) != 0
		if res[0] != want:
			bad("%s: 着いたのは %s" % [r, res[0]])
		elif need != "" and has_flag == need.begins_with("!"):
			bad("%s: 旗 %s がちがう" % [r, need])
		else:
			print("OK %s → %s（セリフ %d 行・パズル %d 面）" % [r, want, res[1], res[2]])
	print("ops=%d labels=%d" % [m.ops.size(), m.labels.size()])
	print("ALL OK" if ng == 0 else "NG %d" % ng)
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://check_tmp.cfg"))
	quit(1 if ng else 0)


func play(m, picks: Array, fast: Array, from := "start") -> Array:
	m.flags = {}
	m.words = {}
	m.visited = {}
	m.jump(from)
	var said := 0
	var puzzles := 0
	var i := 0
	m.step()
	for guard in 3000:
		if m.mode == "say":
			said += 1
			m.finish_typing()
			m.step()
		elif m.mode == "puzzle":
			puzzles += 1
			var set_name: String = Array(m.ops[m.pc - 1].a.split(" ", false))[-1]
			if set_name in fast:
				m.flags["fast_" + set_name] = 1
			m.clear_overlay()
			m.text_panel.show()
			m.mode = "say"
			m.step()
		elif m.mode == "menu":
			var texts := []
			for b in m.choice_box.get_children():
				if not b.is_queued_for_deletion():
					texts.append(b.text)
			if i >= picks.size():
				return ["(選択肢で止まった: %s)" % ", ".join(texts), said, puzzles]
			var want: String = picks[i]
			i += 1
			if want.begins_with("!"):
				if want.substr(1) in texts:
					return ["(出てはいけない選択肢: %s)" % want, said, puzzles]
				continue
			if not want in texts:
				return ["(選択肢が無い: %s / 出ていたもの: %s)" % [want, ", ".join(texts)], said, puzzles]
			m.choose(_target(m, want))
		elif m.mode == "ending":
			return [m.ops[m.pc - 1].a, said, puzzles]
	return ["(終わらなかった)", said, puzzles]


func _target(m, text: String) -> String:
	var p: int = m.pc - 1
	while p >= 0 and m.ops[p].t == "opt":
		if m.ops[p].text == text:
			return m.ops[p].to
		p -= 1
	return ""


func bad(s: String) -> void:
	ng += 1
	print("NG " + s)
