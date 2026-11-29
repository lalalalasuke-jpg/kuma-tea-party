"""投稿ページ用の表紙（630x500）を docs/store/images/cover_ja.png・cover_en.png に作る。
使い方: uv run --with pillow python tools/make_cover.py"""
from PIL import Image, ImageDraw, ImageFilter, ImageFont

W, H = 630, 500
FONT = "fonts/NotoSansJP-Subset.ttf"  # ゲームと同じフォント
INK = (90, 70, 54)

bg = Image.open("art/bg/cafe_party.jpg").convert("RGB")
s = max(W / bg.width, H / bg.height)
bg = bg.resize((int(bg.width * s), int(bg.height * s)), Image.LANCZOS)
bg = bg.crop(((bg.width - W) // 2, 0, (bg.width - W) // 2 + W, H)).filter(ImageFilter.GaussianBlur(1.2))
kuma = Image.open("art/ch/kuma_koucha.png").convert("RGBA")
kuma = kuma.resize((int(kuma.width * 330 / kuma.height), 330), Image.LANCZOS)
hitsuji = Image.open("art/ch/hitsuji_egao.png").convert("RGBA")
hitsuji = hitsuji.resize((int(hitsuji.width * 300 / hitsuji.height), 300), Image.LANCZOS).transpose(Image.FLIP_LEFT_RIGHT)

for lang, lines, size in [("ja", ["くま紳士の", "お茶会パズル"], 50), ("en", ["The Bear Gentleman's", "Tea Party Puzzle"], 36)]:
    im = bg.copy().convert("RGBA")
    im.alpha_composite(hitsuji, (W - hitsuji.width - 10, H - hitsuji.height - 10))
    im.alpha_composite(kuma, (W - hitsuji.width - kuma.width + 40, H - kuma.height - 4))
    d = ImageDraw.Draw(im)
    f = ImageFont.truetype(FONT, size)
    tw = max(d.textlength(l, font=f) for l in lines)
    d.rounded_rectangle((22, 26, 22 + tw + 44, 26 + 40 + len(lines) * (size + 16)), 22, fill=(255, 248, 236, 235), outline=(160, 82, 45), width=4)
    y = 46
    for l in lines:
        d.text((42, y), l, font=f, fill=INK)
        y += size + 16
    im.convert("RGB").save(f"docs/store/images/cover_{lang}.png")
print("ok")
