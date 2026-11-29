class_name Tr

# ことばの切り替え。日本語をそのまま「見出し」にして、英語のときは英語を出す。
#   画面の文字（ボタン・図鑑など） → 下の UI
#   お話の文（台本 story.txt）      → story/story_en.txt（ja: と en: の組）
# 辞書にない文はそのまま日本語で出る。

static var lang := "ja"  # "ja" / "en"
static var story_en := {}


static func t(s: String) -> String:
	if lang == "ja":
		return s
	if UI.has(s):
		return UI[s]
	if story_en.is_empty():
		load_story_en()
	return story_en.get(s, s)


static func has_en(s: String) -> bool:
	if story_en.is_empty():
		load_story_en()
	return UI.has(s) or story_en.has(s)


static func load_story_en() -> void:
	var f := FileAccess.open("res://story/story_en.txt", FileAccess.READ)
	if f == null:
		return
	var ja := ""
	while not f.eof_reached():
		var l := f.get_line()
		if l.begins_with("ja: "):
			ja = l.substr(4).strip_edges()
		elif l.begins_with("en: ") and ja != "":
			story_en[ja] = l.substr(4).strip_edges()
			ja = ""


const UI := {
	# タイトル・メニュー
	"くま紳士の\nお茶会パズル": "The Bear Gentleman's\nTea Party Puzzle",
	"はじめから": "New Game",
	"エンディング図鑑（%d/%d）": "Endings (%d/%d)",
	"おまけ：マスターの特製ブレンド": "Bonus: The Master's Special Blend",
	"タイトルへ": "Title",
	"エンディング図鑑": "Endings",
	"もどる": "Back",
	"まだ見ていないエンディング": "An ending you haven't seen yet",
	"エンディング図鑑に登録しました（%d/%d）": "Added to Endings (%d/%d)",
	"おまけ「マスターの特製ブレンド」がひらきました！": "Bonus unlocked: The Master's Special Blend!",
	"あそんでくれて、ありがとうございました": "Thank you for playing!",
	"おしまい": "The End",
	"おまけ：": "Bonus: ",
	"タイトルの「おまけ」から挑戦できます": "Try it from \"Bonus\" on the title screen.",
	# あそびかた
	"あそびかたを選んでね": "Choose how you'd like to play",
	"のんびり": "Relaxed",
	"ふつう": "Normal",
	"目標タイムはゆったり。\n手が止まったら、ひつじさんがすぐにヒントをくれます": "Generous target times.\nIf you get stuck, the Master gives you a hint right away.",
	"目標タイムがあります。\n早くそろえるほど、お茶会がにぎやかに": "There are target times.\nThe faster you match, the livelier the tea party.",
	"どちらでも、ヒントと「まぜる」は何回でも使えます": "Either way, Hint and Shuffle can be used as often as you like.",
	# パズル
	"%sの形": "Shape: %s",
	"封筒": "Envelope", "うさぎさんの顔": "Bunny's Face", "たぬきくんの顔": "Tanuki's Face", "きつねくんの顔": "Fox's Face",
	"ふくろうさんの顔": "Mr. Owl's Face", "ティーポット": "Teapot", "ケーキ": "Cake", "マスターの顔": "The Master's Face",
	"くま紳士の顔": "The Bear Gentleman's Face",
	"おなじ絵柄を2つずつ選んでね。上に何も乗っていなくて、左か右があいている牌だけ取れます": "Match tiles in pairs. You can only take a tile with nothing on top and a free left or right side.",
	"のこり %d 枚": "%d tiles left",
	"タイム %s ／ 目標 %s": "Time %s / Target %s", "タイム %s": "Time %s",
	"もどす": "Undo", "ヒント": "Hint", "まぜる": "Shuffle", "つぎへ": "Next",
	"取れる組がなくなりました。「まぜる」を押してね": "No more pairs to take. Press \"Shuffle\"!",
	"ぜんぶそろいました！": "All matched!",
	"目標より早くそろいました！": "Faster than the target time!",
	"光っている2枚、そろいそうだよ": "Those two glowing tiles look like a match.",
	"ゆっくりで大丈夫。光っているところを見てみて": "Take your time. Try the glowing ones.",
	"その2枚、おそろいみたいだね": "Looks like those two go together.",
	# ごほうび
	"ごほうび": "Reward", "ごほうび ": "Rewards ",
	"みんなのおめかし": "Everyone Dressed Up", "招待状に合わせて、お客さんがおめかしして来てくれる": "The guests dress up to match the lovely invitations.",
	"とびきりのお祝い": "A Wonderful Gift", "最初に招待状を届けた相手が、お祝いを持ってきてくれる": "The first friend you invited brings a gift.",
	"とっておきの紅茶": "The Special Tea", "マスターが、棚の奥の茶葉を開けてくれる": "The Master opens the tea hidden at the back of the shelf.",
	"10周年のケーキ": "Anniversary Cake", "マスターが、大きなケーキを焼いてくれる": "The Master bakes a big cake.",
	"花のアーチ": "Flower Arch", "お店の入り口に、花のアーチができる": "A flower arch goes up at the cafe entrance.",
	# 場所
	"ららすけの家": "Lalasuke's Home", "カードショップ": "Card Shop", "喫茶店": "Cafe", "公園": "Park",
	# エンディング
	"ささやかなお茶会": "A Modest Tea Party", "みんなが集まって、10周年をお祝いした": "Everyone gathered to celebrate ten years.",
	"にぎやかなお茶会": "A Lively Tea Party", "ごほうびがお茶会を少しだけ豪華にした": "The rewards made the party a little more special.",
	"最高のお茶会": "The Best Tea Party", "5つのごほうびが全部そろった、10年でいちばんの日": "All five rewards came together for the best day in ten years.",
	"マスターの特製ブレンド": "The Master's Special Blend", "くま紳士の顔に並んだ茶葉の缶を、ぜんぶそろえた": "You matched every tea tin lined up in the shape of your own face.",
}
