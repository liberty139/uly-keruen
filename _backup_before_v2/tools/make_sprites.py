"""Пиксель-арт игры «Ұлы керуен»: все спрайты рисуются кодом (свои, без чужих ассетов).
Стиль: чиби-персонажи 16x24, тёмный тёплый контур, тайлы 16x16, тёплая палитра.
Запуск: python tools/make_sprites.py → assets/sprites/*.png, assets/ui/*.png
"""
import os, random
from PIL import Image, ImageDraw

ROOT = os.path.join(os.path.dirname(__file__), "..")
SP = os.path.join(ROOT, "assets", "sprites")
UI = os.path.join(ROOT, "assets", "ui")
os.makedirs(SP, exist_ok=True); os.makedirs(UI, exist_ok=True)

OUT = (43, 24, 18, 255)


def C(h, a=255):
    h = h.lstrip("#")
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), a)


def shade(c, k):
    """k>0 темнее, k<0 светлее"""
    r, g, b, a = c
    if k > 0:
        return (int(r * (1 - k)), int(g * (1 - k)), int(b * (1 - k)), a)
    k = -k
    return (int(r + (255 - r) * k), int(g + (255 - g) * k), int(b + (255 - b) * k), a)


class Pix:
    def __init__(self, w, h):
        self.im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.im)
        self.w, self.h = w, h

    def r(self, x0, y0, x1, y1, c):  # включительно
        if x1 < x0 or y1 < y0: return
        self.d.rectangle([x0, y0, x1, y1], fill=c)

    def e(self, x0, y0, x1, y1, c):
        self.d.ellipse([x0, y0, x1, y1], fill=c)

    def p(self, x, y, c):
        if 0 <= x < self.w and 0 <= y < self.h:
            self.im.putpixel((x, y), c)

    def poly(self, pts, c):
        self.d.polygon(pts, fill=c)

    def line(self, pts, c, w=1):
        self.d.line(pts, fill=c, width=w)

    def outline(self, col=OUT):
        src = self.im.copy(); px = src.load(); dst = self.im.load()
        for y in range(self.h):
            for x in range(self.w):
                if px[x, y][3] == 0:
                    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                        nx, ny = x + dx, y + dy
                        if 0 <= nx < self.w and 0 <= ny < self.h and px[nx, ny][3] > 0 and px[nx, ny] != col:
                            dst[x, y] = col
                            break
        return self

    def speckle(self, x0, y0, x1, y1, cols, n, seed=1):
        rnd = random.Random(seed)
        for _ in range(n):
            x, y = rnd.randint(x0, x1), rnd.randint(y0, y1)
            if self.im.getpixel((x, y))[3] > 0:
                self.p(x, y, rnd.choice(cols))

    def save(self, name, folder=SP):
        self.im.save(os.path.join(folder, name + ".png"))


def sheet(frames, cols, name):
    w, h = frames[0].w, frames[0].h
    rows = (len(frames) + cols - 1) // cols
    im = Image.new("RGBA", (w * cols, h * rows), (0, 0, 0, 0))
    for i, f in enumerate(frames):
        im.paste(f.im, ((i % cols) * w, (i // cols) * h))
    im.save(os.path.join(SP, name + ".png"))


# ======================= персонажи 16x24 =======================
def char_frame(P, d, f):
    """d: 0 вниз, 1 влево, 2 вправо, 3 вверх; f: кадр 0..3"""
    if d == 1:
        im = char_frame(P, 2, f)
        im.im = im.im.transpose(Image.FLIP_LEFT_RIGHT)
        return im
    s = Pix(16, 24)
    step = f in (1, 3)
    by = -1 if step else 0  # покачивание
    sk, sks = P["skin"], shade(P["skin"], 0.15)
    robe, robes, trim = P["robe"], shade(P["robe"], 0.22), P["trim"]
    # ноги
    boots = P["boots"]
    if d in (0, 3):
        ll = 0 if f != 1 else -1
        rl = 0 if f != 3 else -1
        s.r(5, 20 + ll, 6, 22 + ll, boots); s.r(9, 20 + rl, 10, 22 + rl, boots)
    else:
        a = [0, 1, 0, -1][f]
        s.r(6 + a, 20, 7 + a, 22, boots); s.r(9 - a, 20, 10 - a, 22, shade(boots, 0.25))
    # халат
    if d in (0, 3):
        s.r(4, 13 + by, 11, 19 + by, robe)
        s.r(3, 18 + by, 12, 19 + by, robe)
        s.r(10, 13 + by, 11, 19 + by, robes); s.r(3, 19 + by, 12, 19 + by, robes)
        if d == 0:
            s.r(7, 13 + by, 8, 19 + by, trim)
        s.r(4, 16 + by, 11, 16 + by, P["belt"])
        if d == 0:
            s.p(7, 16 + by, C("#ffd27a")); s.p(8, 16 + by, C("#ffd27a"))
        # руки
        ay = [0, -1, 0, 1][f]
        s.r(3, 13 + by, 3, 16 + by + ay, robes); s.r(12, 13 + by, 12, 16 + by - ay, robes)
        s.p(3, 17 + by + ay, sk); s.p(12, 17 + by - ay, sk)
    else:
        s.r(5, 13 + by, 11, 19 + by, robe)
        s.r(4, 18 + by, 11, 19 + by, robe)
        s.r(5, 13 + by, 5, 19 + by, robes); s.r(4, 19 + by, 11, 19 + by, robes)
        s.r(11, 13 + by, 11, 18 + by, trim)
        s.r(5, 16 + by, 11, 16 + by, P["belt"])
        a = [0, 1, 0, -1][f]
        s.r(7 + a, 13 + by, 8 + a, 16 + by, robes)
        s.p(8 + a, 17 + by, sk)
    # голова
    hy = by
    s.r(3, 4 + hy, 12, 12 + hy, sk)
    for (x, y) in ((3, 4), (12, 4), (3, 12), (12, 12)):
        s.p(x, y + hy, (0, 0, 0, 0))
    hair, hairs = P["hair"], shade(P["hair"], 0.25)
    if d == 0:
        s.r(3, 12 + hy, 12, 12 + hy, sks); s.p(3, 12 + hy, (0, 0, 0, 0)); s.p(12, 12 + hy, (0, 0, 0, 0))
        s.r(3, 5 + hy, 3, 9 + hy, hair); s.r(12, 5 + hy, 12, 9 + hy, hair)
        s.r(4, 5 + hy, 11, 6 + hy, hair)
        s.r(6, 8 + hy, 6, 9 + hy, C("#2a1a1e")); s.r(9, 8 + hy, 9, 9 + hy, C("#2a1a1e"))
        s.p(6, 8 + hy, C("#5a4040")); s.p(9, 8 + hy, C("#5a4040"))
        if P.get("blush"):
            s.p(5, 10 + hy, P["blush"]); s.p(10, 10 + hy, P["blush"])
        if P.get("beard"):
            s.r(5, 11 + hy, 10, 12 + hy, P["beard"]); s.r(6, 13 + hy, 9, 13 + hy, P["beard"])
        else:
            s.p(7, 11 + hy, shade(sk, 0.3)); s.p(8, 11 + hy, shade(sk, 0.3))
    elif d == 2:
        s.r(3, 4 + hy, 7, 12 + hy, hair); s.r(3, 10 + hy, 6, 12 + hy, hairs)
        s.r(8, 5 + hy, 12, 6 + hy, hair)
        s.r(10, 8 + hy, 10, 9 + hy, C("#2a1a1e"))
        if P.get("blush"): s.p(11, 10 + hy, P["blush"])
        if P.get("beard"):
            s.r(8, 11 + hy, 12, 12 + hy, P["beard"]); s.r(9, 13 + hy, 11, 13 + hy, P["beard"])
    else:
        s.r(3, 4 + hy, 12, 12 + hy, hair); s.r(3, 11 + hy, 12, 12 + hy, hairs)
        for (x, y) in ((3, 4), (12, 4), (3, 12), (12, 12)):
            s.p(x, y + hy, (0, 0, 0, 0))
    # головной убор
    hat, hs, ht = P["hat"], shade(P["hat"], 0.2), P.get("hattrim", C("#2b1a14"))
    k = P["hattype"]
    side = d == 2
    if k == "kalpak":  # ақ қалпақ: белый войлок, отвёрнутые поля с чёрной подкладкой
        s.r(6, 0 + hy, 9, 1 + hy, hat); s.r(5, 2 + hy, 10, 3 + hy, hat); s.r(4, 4 + hy, 11, 4 + hy, hat)
        s.r(9, 0 + hy, 9, 3 + hy, hs)
        s.r(3, 5 + hy, 12, 5 + hy, ht)
        if side:
            s.r(11, 3 + hy, 13, 4 + hy, ht)
        else:
            s.p(3, 4 + hy, ht); s.p(12, 4 + hy, ht)
    elif k == "fur":  # бөрік: мех и бархатный верх
        s.r(5, 0 + hy, 10, 2 + hy, P.get("crown", C("#b8323a")))
        s.r(3, 3 + hy, 12, 5 + hy, hat); s.r(2, 4 + hy, 13, 5 + hy, hat)
        s.speckle(2, 3 + hy, 13, 5 + hy, [hs, shade(hat, -0.15)], 10, 3)
    elif k == "turban":
        s.r(3, 1 + hy, 12, 5 + hy, hat); s.r(2, 3 + hy, 13, 5 + hy, hat)
        s.p(2, 1 + hy, (0, 0, 0, 0)); s.p(13, 1 + hy, (0, 0, 0, 0))
        s.line([(3, 4 + hy), (12, 2 + hy)], hs); s.line([(3, 2 + hy), (9, 5 + hy)], hs)
        s.p(7, 3 + hy, P.get("gem", C("#e8a93a")))
    elif k == "taqiya":
        s.r(4, 2 + hy, 11, 4 + hy, hat); s.r(5, 1 + hy, 10, 1 + hy, hat)
        for x in (5, 8, 11):
            s.p(x, 3 + hy, C("#fff1d6"))
        s.r(3, 5 + hy, 12, 5 + hy, hair)
    elif k == "scarf":
        s.r(3, 2 + hy, 12, 5 + hy, hat); s.r(2, 4 + hy, 13, 12 + hy, hat)
        if d == 0:
            s.r(4, 6 + hy, 11, 12 + hy, sk); s.r(6, 8 + hy, 6, 9 + hy, C("#2a1a1e")); s.r(9, 8 + hy, 9, 9 + hy, C("#2a1a1e"))
            if P.get("blush"): s.p(5, 10 + hy, P["blush"]); s.p(10, 10 + hy, P["blush"])
        elif d == 2:
            s.r(8, 6 + hy, 12, 12 + hy, sk); s.r(10, 8 + hy, 10, 9 + hy, C("#2a1a1e"))
        s.speckle(2, 2 + hy, 13, 12 + hy, [hs], 6, 5)
    s.outline()
    return s


CHARS = {
    "p1": dict(skin=C("#e8b58c"), hair=C("#1e1418"), robe=C("#f09a2c"), trim=C("#ffe0a0"), belt=C("#7a3a1a"), boots=C("#4a2a1a"), hat=C("#fff4e0"), hattype="kalpak"),
    "p2": dict(skin=C("#e2aa80"), hair=C("#2a1a14"), robe=C("#c0353e"), trim=C("#f6c873"), belt=C("#3b2317"), boots=C("#3b2317"), hat=C("#6a4028"), crown=C("#e8a93a"), hattype="fur", blush=C("#f08a7a")),
    "nomad": dict(skin=C("#d79b6c"), hair=C("#1e1418"), robe=C("#8a5530"), trim=C("#e0b070"), belt=C("#3b2317"), boots=C("#3b2317"), hat=C("#5a3a26"), crown=C("#2f6f68"), hattype="fur", beard=C("#2a1a14")),
    "craft": dict(skin=C("#dca47a"), hair=C("#2a1a14"), robe=C("#3f7f86"), trim=C("#e6d2b0"), belt=C("#6b4026"), boots=C("#4a2a1a"), hat=C("#2f5f66"), hattype="taqiya", beard=C("#3a2416")),
    "farmer": dict(skin=C("#e2aa80"), hair=C("#2a1a14"), robe=C("#9a7a3a"), trim=C("#f3dcae"), belt=C("#c2653b"), boots=C("#5a3a26"), hat=C("#f3e3c0"), hattype="scarf", blush=C("#f09080")),
    "foreign": dict(skin=C("#c98f62"), hair=C("#1e1418"), robe=C("#7a3a72"), trim=C("#ffd27a"), belt=C("#e8a93a"), boots=C("#3b2317"), hat=C("#fff4e0"), gem=C("#c0353e"), hattype="turban", beard=C("#1e1418")),
    "camelman": dict(skin=C("#d79b6c"), hair=C("#1e1418"), robe=C("#6b4a2a"), trim=C("#c2653b"), belt=C("#e8a93a"), boots=C("#3b2317"), hat=C("#fff4e0"), hattype="kalpak", beard=C("#3a2a20")),
    "town1": dict(skin=C("#e8b58c"), hair=C("#3a2416"), robe=C("#c2653b"), trim=C("#f3dcae"), belt=C("#3b2317"), boots=C("#4a2a1a"), hat=C("#5a8a3a"), hattype="taqiya"),
    "town2": dict(skin=C("#dca47a"), hair=C("#1e1418"), robe=C("#5a6a3a"), trim=C("#e0c890"), belt=C("#6b4026"), boots=C("#3b2317"), hat=C("#d8c8a8"), hattype="turban", gem=C("#3f8f86")),
    "town3": dict(skin=C("#e8b58c"), hair=C("#2a1a14"), robe=C("#b8566a"), trim=C("#ffd8c0"), belt=C("#e8a93a"), boots=C("#5a3a26"), hat=C("#e8a93a"), hattype="scarf", blush=C("#f08a7a")),
    "town4": dict(skin=C("#c98f62"), hair=C("#1e1418"), robe=C("#4a5a8a"), trim=C("#e6d2b0"), belt=C("#3b2317"), boots=C("#3b2317"), hat=C("#fff4e0"), hattype="kalpak", beard=C("#2a1a14")),
    "town5": dict(skin=C("#e2aa80"), hair=C("#5a3218"), robe=C("#d9a441"), trim=C("#fff1d6"), belt=C("#7a3a1a"), boots=C("#4a2a1a"), hat=C("#8a3a2a"), hattype="fur", crown=C("#3f7f86")),
    "town6": dict(skin=C("#dca47a"), hair=C("#1e1418"), robe=C("#7a4a3a"), trim=C("#e0b070"), belt=C("#e8a93a"), boots=C("#3b2317"), hat=C("#3f8f86"), hattype="scarf"),
}


def make_chars():
    for name, P in CHARS.items():
        frames = [char_frame(P, d, f) for d in range(4) for f in range(4)]
        sheet(frames, 4, "ch_" + name)


# ======================= животные =======================
CAMEL = C("#c99a5e"); CAMEL_S = C("#a87a44"); CAMEL_L = C("#e2b97e")


def camel_frame(f, loaded):
    s = Pix(34, 28)
    a = [0, 1, 0, -1][f]
    # ноги (дальние темнее)
    for x, ph in ((9, a), (23, -a)):
        s.r(x + ph, 18, x + 1 + ph, 26, CAMEL_S)
    for x, ph in ((12, -a), (26, a)):
        s.r(x + ph, 18, x + 1 + ph, 26, CAMEL)
        s.r(x + ph, 26, x + 1 + ph, 26, shade(CAMEL, 0.4))
    s.e(6, 10, 29, 20, CAMEL)
    s.e(9, 4, 16, 13, CAMEL); s.e(17, 4, 24, 13, CAMEL)
    s.r(7, 17, 28, 19, CAMEL_S)
    s.p(11, 6, CAMEL_L); s.p(12, 5, CAMEL_L); s.p(19, 6, CAMEL_L); s.p(20, 5, CAMEL_L)
    # шея и голова
    s.line([(27, 14), (29, 9), (30, 5)], CAMEL, 3)
    s.e(28, 2, 33, 7, CAMEL)
    s.p(31, 3, OUT); s.p(29, 1, CAMEL_S)
    s.p(33, 6, CAMEL_S)
    # хвост
    s.line([(6, 12), (4, 16)], CAMEL_S, 1)
    if loaded:
        s.r(13, 8, 20, 14, C("#b8323a")); s.r(13, 10, 20, 10, C("#e8a93a"))
        s.r(9, 13, 14, 19, C("#8c5a34")); s.r(9, 15, 14, 15, C("#e8a93a"))
        s.r(20, 13, 25, 19, C("#8c5a34")); s.r(20, 15, 25, 15, C("#e8a93a"))
    else:
        s.r(14, 11, 19, 13, C("#b8323a"))
    s.outline()
    return s


def make_animals():
    sheet([camel_frame(f, False) for f in range(4)] + [camel_frame(f, True) for f in range(4)], 4, "camel")
    frames = []
    for col in (C("#8a5530"), C("#5a3a26"), C("#d8c8a8")):
        for f in range(2):
            s = Pix(28, 22)
            cs = shade(col, 0.2)
            a = f
            for x, ph in ((7, a), (19, -a)):
                s.r(x + ph, 14, x + 1 + ph, 20, cs)
            for x, ph in ((10, -a), (22, a)):
                s.r(x + ph, 14, x + 1 + ph, 20, col)
            s.e(5, 8, 25, 16, col)
            s.line([(22, 10), (24, 5)], col, 4)
            s.e(23, 2, 27, 7, col)
            s.r(21, 4, 22, 9, C("#2b1a14"))
            s.p(25, 3, OUT)
            s.line([(5, 10), (3, 16)], C("#2b1a14"), 2)
            s.outline()
            frames.append(s)
    sheet(frames, 2, "horse")


# ======================= постройки =======================
ADOBE = C("#dba46a"); ADOBE_L = C("#efc58e"); ADOBE_D = C("#b97c46"); BROWN = C("#6b4026")
TERRA = C("#c2653b"); BRICK = C("#a4532f"); GOLD = C("#e8a93a"); GOLD_L = C("#ffd27a")
CREAM = C("#fff1d6"); CRIMSON = C("#b8323a"); TILE = C("#3f8f86"); LEAF = C("#8a9a3c"); LEAF_D = C("#66762c"); LEAF_L = C("#b0be58")


def roof_box(s, x0, y0, x1, y1, roof, wall, depth):
    """крыша (верхняя грань) + передняя стена"""
    s.r(x0, y0, x1, y0 + depth, roof)
    s.r(x0, y0 + depth + 1, x1, y1, wall)
    s.r(x0, y0 + depth, x1, y0 + depth, shade(roof, 0.18))
    s.r(x0, y1 - 1, x1, y1, shade(wall, 0.15))
    s.speckle(x0, y0, x1, y0 + depth - 1, [shade(roof, 0.06), shade(roof, -0.1)], (x1 - x0) * depth // 8, x0 + y0)
    s.speckle(x0, y0 + depth + 1, x1, y1, [shade(wall, 0.08), shade(wall, -0.08)], (x1 - x0) * (y1 - y0 - depth) // 10, x1 + y1)


def arch(s, cx, y1, w, h, col):
    s.r(cx - w // 2, y1 - h + w // 2, cx + w // 2 - (1 - w % 2), y1, col)
    s.e(cx - w // 2, y1 - h, cx + w // 2 - (1 - w % 2), y1 - h + w, col)


def house(name, w, h, wall, roof, dome=None, seed=0):
    s = Pix(w, h)
    depth = 14
    top = 2 if not dome else 12
    roof_box(s, 1, top, w - 2, h - 2, roof, wall, depth)
    # парапет
    s.r(1, top, w - 2, top, shade(roof, -0.15))
    # балки
    for x in range(5, w - 4, 7):
        s.r(x, top + depth + 2, x + 1, top + depth + 3, BROWN)
    arch(s, w // 2, h - 3, 8, 13, C("#4a2a1a"))
    s.r(w // 2 - 3, h - 9, w // 2 + 2, h - 3, C("#8a5530"))
    s.r(w // 2, h - 9, w // 2, h - 3, C("#6b4026"))
    if w > 40:
        for wx in (7, w - 12):
            s.r(wx, top + depth + 6, wx + 4, top + depth + 9, C("#4a2a1a"))
            s.r(wx, top + depth + 10, wx + 4, top + depth + 10, shade(wall, -0.2))
    if dome:
        s.e(w // 2 - 11, 1, w // 2 + 10, top + 16, dome)
        s.r(w // 2 - 11, top + 6, w // 2 + 10, top + 9, dome)
        s.e(w // 2 - 7, 3, w // 2 - 3, 8, shade(dome, -0.3))
        s.p(w // 2, 0, GOLD)
    s.outline()
    s.save(name)


def mausoleum():
    w, h = 80, 84
    s = Pix(w, h)
    col = C("#cf8a52"); cd = shade(col, 0.15)
    # барабан и купол
    s.e(18, 2, 61, 40, C("#b97a46"))
    s.e(24, 6, 34, 16, shade(C("#b97a46"), -0.25))
    s.r(16, 26, 63, 38, cd)
    # основание
    roof_box(s, 6, 34, 73, 82, shade(col, -0.1), cd, 8)
    # башни по углам
    for x in (2, 70):
        s.r(x, 24, x + 7, 82, cd); s.r(x, 22, x + 7, 25, col)
        for y in range(30, 80, 6):
            s.r(x, y, x + 7, y, shade(cd, 0.15))
    # портал с терракотой
    s.r(22, 18, 57, 82, col)
    for y in range(20, 80, 4):
        for x in range(24 + (y // 4 % 2) * 2, 56, 4):
            s.p(x, y, shade(col, 0.22))
    arch(s, 40, 82, 18, 46, C("#5a2f1c"))
    arch(s, 40, 82, 12, 36, C("#3b1d12"))
    s.r(22, 18, 57, 19, shade(col, -0.2))
    s.outline(); s.save("mausoleum")


def minaret():
    s = Pix(20, 80)
    col = C("#d8a26a")
    for y in range(14, 79):
        k = (y - 14) / 65
        hw = int(4 + k * 4)
        s.r(10 - hw, y, 9 + hw, y, col)
        s.r(9 + hw - 1, y, 9 + hw, y, shade(col, 0.18))
    for y in range(20, 78, 5):
        for x in range(2, 18):
            if s.im.getpixel((x, y))[3]:
                s.p(x, y, shade(col, 0.12))
    for y in (30, 50, 66):
        for x in range(1, 19):
            if s.im.getpixel((x, y))[3]:
                s.p(x, y, TERRA); s.p(x, y + 1, TILE)
    s.r(4, 10, 15, 14, shade(col, -0.1)); s.r(3, 13, 16, 14, BROWN)
    s.e(6, 3, 13, 12, TERRA); s.p(9, 1, GOLD); s.p(9, 2, GOLD)
    s.outline(); s.save("minaret")


def gate():
    s = Pix(64, 64)
    for x in (2, 46):
        s.r(x, 8, x + 15, 62, ADOBE_D); s.r(x, 6, x + 15, 11, ADOBE)
        for xx in range(x, x + 16, 4):
            s.r(xx, 2, xx + 1, 5, ADOBE)
        s.r(x + 6, 20, x + 9, 26, C("#4a2a1a"))
    roof_box(s, 14, 14, 49, 62, ADOBE_L, ADOBE, 6)
    for xx in range(14, 50, 5):
        s.r(xx, 10, xx + 2, 13, ADOBE_L)
    arch(s, 32, 62, 18, 34, C("#4a2a1a"))
    s.r(24, 44, 39, 62, C("#8a5530")); s.r(31, 44, 32, 62, BROWN)
    for y in (48, 55):
        s.r(24, y, 39, y, C("#5a3a20"))
    s.outline(); s.save("gate")


def wall_seg():
    s = Pix(16, 36)
    roof_box(s, 0, 8, 15, 35, ADOBE_L, ADOBE_D, 7)
    for x in (0, 8):
        s.r(x + 1, 3, x + 5, 8, ADOBE_L)
    for y in range(19, 34, 5):
        for x in range((y // 5 % 2) * 4, 16, 8):
            s.r(x, y, x + 3, y, shade(ADOBE_D, 0.12))
    s.save("wall")  # без контура — сегменты стыкуются


def tower():
    s = Pix(30, 50)
    s.r(3, 12, 26, 48, ADOBE_D); s.r(19, 12, 26, 48, shade(ADOBE_D, 0.15))
    s.e(3, 6, 26, 16, ADOBE)
    for x in range(3, 27, 5):
        s.r(x, 1, x + 2, 8, ADOBE_L)
    s.r(12, 22, 16, 30, C("#4a2a1a"))
    for y in range(20, 48, 6):
        s.r(3, y, 26, y, shade(ADOBE_D, 0.1))
    s.outline(); s.save("tower")


def citadel():
    s = Pix(130, 80)
    s.e(0, 54, 129, 79, C("#cfa268"))
    s.r(10, 30, 119, 66, ADOBE_D)
    s.r(10, 26, 119, 31, ADOBE)
    for x in range(10, 120, 6):
        s.r(x, 21, x + 3, 26, ADOBE)
    for x in (4, 56, 108):
        s.r(x, 18, x + 17, 68, shade(ADOBE_D, 0.06)); s.e(x, 13, x + 17, 22, ADOBE)
        s.r(x + 6, 30, x + 10, 36, C("#4a2a1a"))
    arch(s, 65, 66, 12, 20, C("#3b1d12"))
    # крепость-дворец наверху
    s.r(40, 4, 89, 22, ADOBE_L); s.r(40, 14, 89, 22, ADOBE)
    s.r(60, 15, 68, 22, C("#4a2a1a"))
    s.speckle(10, 30, 119, 66, [shade(ADOBE_D, 0.1), shade(ADOBE_D, -0.08)], 220, 7)
    s.outline(); s.save("citadel")


def rabat():
    s = Pix(110, 70)
    s.r(4, 4, 105, 30, ADOBE_L)
    s.r(14, 10, 95, 26, C("#cfa268"))  # двор
    for i, x in enumerate((24, 50, 74)):
        s.e(x, 14, x + 12, 22, CAMEL); s.e(x + 2, 11, x + 6, 16, CAMEL); s.e(x + 6, 11, x + 10, 16, CAMEL)
    s.r(4, 31, 105, 68, ADOBE_D)
    s.r(4, 30, 105, 30, shade(ADOBE_L, 0.18))
    for x in range(10, 100, 12):
        arch(s, x + 3, 62, 7, 16, C("#5a2f1c"))
    s.r(38, 12, 71, 68, ADOBE)
    for y in range(14, 66, 4):
        for x in range(40 + (y // 4 % 2) * 2, 70, 4):
            s.p(x, y, shade(ADOBE, 0.15))
    arch(s, 55, 68, 16, 40, C("#3b1d12"))
    for x in (0, 98):
        s.r(x, 2, x + 11, 68, shade(ADOBE_D, 0.05)); s.e(x, 0, x + 11, 6, ADOBE)
    s.outline(); s.save("rabat")


def temple():
    s = Pix(72, 76)
    for i, (w, col) in enumerate(((68, ADOBE_D), (52, ADOBE), (36, ADOBE_D))):
        y1 = 74 - i * 12
        s.r(36 - w // 2, y1 - 11, 35 + w // 2, y1, col)
        s.r(36 - w // 2, y1 - 11, 35 + w // 2, y1 - 10, shade(col, -0.15))
    s.e(20, 20, 51, 50, CREAM); s.r(20, 36, 51, 42, CREAM)
    s.e(25, 24, 31, 32, C("#ffffff"))
    s.r(33, 6, 38, 22, GOLD)
    for i in range(4):
        s.r(32 - (3 - i), 8 + i * 4, 39 + (3 - i), 9 + i * 4, GOLD_L)
    s.p(35, 3, GOLD_L); s.p(35, 4, GOLD_L)
    arch(s, 36, 74, 10, 16, C("#6a1d1d"))
    s.outline(); s.save("temple")


def kiln():
    s = Pix(56, 36)
    for x0, y0 in ((2, 6), (26, 10)):
        s.e(x0, y0, x0 + 26, y0 + 24, BRICK)
        s.r(x0, y0 + 14, x0 + 26, y0 + 24, shade(BRICK, 0.1))
        s.e(x0 + 9, y0 + 12, x0 + 17, y0 + 20, C("#ff8a2a")); s.e(x0 + 11, y0 + 14, x0 + 15, y0 + 18, GOLD_L)
        s.e(x0 + 4, y0 + 3, x0 + 9, y0 + 7, shade(BRICK, -0.25))
    s.outline(); s.save("kiln")


def bath():
    s = Pix(90, 50)
    roof_box(s, 2, 16, 87, 48, ADOBE_L, ADOBE, 10)
    for cx in (20, 45, 70):
        s.e(cx - 9, 6, cx + 9, 26, ADOBE_D); s.e(cx - 6, 9, cx - 2, 13, shade(ADOBE_D, -0.25))
    arch(s, 45, 48, 8, 12, C("#4a2a1a"))
    s.outline(); s.save("bath")


def yurt():
    s = Pix(42, 36)
    felt = C("#f6ead2"); fs = shade(felt, 0.12)
    s.r(3, 16, 38, 34, felt); s.r(30, 16, 38, 34, fs)
    s.e(2, 2, 39, 30, felt); s.e(26, 6, 39, 28, fs)
    s.r(3, 16, 38, 18, CRIMSON)
    for x in range(4, 38, 4):
        s.p(x, 17, GOLD)
    s.e(15, 1, 26, 5, shade(felt, 0.2))
    s.r(16, 22, 25, 34, C("#9c4a2a")); s.r(20, 22, 21, 34, GOLD)
    s.outline(); s.save("yurt")


def trees():
    for name, fruit in (("tree", False), ("tree_apple", True)):
        s = Pix(28, 34)
        s.r(12, 20, 15, 33, BROWN); s.r(14, 20, 15, 33, shade(BROWN, 0.2))
        for (x0, y0, x1, y1, c) in ((2, 8, 16, 22, LEAF_D), (11, 6, 26, 22, LEAF_D), (5, 1, 22, 15, LEAF), (3, 9, 13, 19, LEAF), (14, 9, 24, 19, LEAF), (8, 2, 16, 9, LEAF_L), (15, 11, 19, 14, LEAF_L)):
            s.e(x0, y0, x1, y1, c)
        if fruit:
            for (x, y) in ((6, 12), (18, 7), (21, 16), (11, 17), (14, 5), (8, 6)):
                s.r(x, y, x + 1, y + 1, CRIMSON); s.p(x, y, C("#ff6a5a"))
        s.outline(); s.save(name)
    s = Pix(14, 44)
    s.r(6, 34, 7, 43, BROWN)
    s.e(1, 2, 12, 38, LEAF_D); s.e(2, 4, 8, 32, LEAF); s.e(3, 6, 5, 20, LEAF_L)
    s.outline(); s.save("poplar")


def stalls():
    for name, aw in (("stall_crimson", CRIMSON), ("stall_teal", C("#3f7f86")), ("stall_gold", C("#d9922a")), ("stall_purple", C("#7a3a72")), ("stall_olive", C("#8a7a2a")), ("stall_terra", TERRA)):
        s = Pix(46, 42)
        for x in (3, 41):
            s.r(x, 10, x + 1, 40, BROWN)
        s.r(1, 26, 44, 40, C("#9a6238")); s.r(1, 26, 44, 28, C("#c08a52"))
        for x in range(4, 44, 6):
            s.r(x, 31, x + 3, 38, shade(C("#9a6238"), 0.12))
        for i in range(7):
            col = aw if i % 2 == 0 else CREAM
            s.r(1 + i * 6, 4, 6 + i * 6, 14, col)
            s.e(1 + i * 6, 11, 6 + i * 6, 17, col)
        s.r(1, 4, 44, 5, shade(aw, 0.25))
        s.outline(); s.save(name)


def small_props():
    s = Pix(30, 22)
    for (x, y, sc) in ((2, 8, 1), (11, 9, 1), (20, 8, 1), (7, 2, 0), (16, 2, 0)):
        s.e(x, y, x + 8, y + 11, TERRA); s.r(x + 2, y - 1, x + 6, y + 1, BRICK)
        s.p(x + 2, y + 3, shade(TERRA, -0.3)); s.p(x + 2, y + 4, shade(TERRA, -0.3))
    s.outline(); s.save("pots")
    s = Pix(26, 18)
    for (x, y) in ((1, 6), (13, 6), (7, 1)):
        s.e(x, y, x + 11, y + 11, C("#d8b878")); s.r(x + 4, y, x + 7, y + 1, C("#a08048"))
        s.p(x + 5, y + 5, C("#e8a93a"))
    s.outline(); s.save("sacks")
    s = Pix(44, 14)
    for i, col in enumerate((CRIMSON, TERRA, C("#8c3a4a"))):
        s.r(1 + i * 14, 2 + (i % 2) * 2, 13 + i * 14, 11 + (i % 2) * 2, col)
        s.r(3 + i * 14, 4 + (i % 2) * 2, 11 + i * 14, 9 + (i % 2) * 2, GOLD)
        s.r(4 + i * 14, 5 + (i % 2) * 2, 10 + i * 14, 8 + (i % 2) * 2, col)
    s.outline(); s.save("rugs")
    s = Pix(20, 22)
    clay = C("#c98a55")
    s.poly([(2, 21), (17, 21), (14, 4), (5, 4)], clay); s.r(12, 4, 15, 21, shade(clay, 0.15))
    s.e(4, 1, 15, 7, shade(clay, 0.1)); s.e(6, 2, 13, 5, C("#4a2010"))
    s.r(3, 14, 16, 14, shade(clay, 0.25))
    s.outline(); s.save("tandyr")
    frames = []
    for f in range(2):
        s = Pix(28, 30)
        s.r(1, 24, 26, 29, BROWN); s.r(1, 24, 26, 25, shade(BROWN, -0.2))
        s.poly([(4, 25), (23, 25), (19, 6), (8, 6)], GOLD); s.r(17, 6, 21, 25, shade(GOLD, 0.15))
        s.e(6, 2, 21, 9, shade(GOLD, 0.1)); s.e(9, 3, 18, 7, C("#ff8a2a")); s.e(11, 4, 16, 6, GOLD_L)
        s.r(5, 16, 22, 16, shade(GOLD, 0.25))
        s.r(9, 10, 10, 20, GOLD_L)
        if f == 1:
            for (x, y) in ((3, 4), (24, 10), (13, 0)):
                s.p(x, y, C("#ffffff"))
        s.outline()
        if f == 1:
            for (x, y) in ((2, 4), (4, 4), (3, 3), (3, 5), (23, 10), (25, 10), (24, 9), (24, 11)):
                s.p(x, y, GOLD_L)
        frames.append(s)
    sheet(frames, 2, "tandyr_gold")
    frames = []
    for f in range(3):
        s = Pix(16, 18)
        s.r(1, 14, 14, 16, C("#5a3a20")); s.line([(1, 16), (14, 13)], BROWN, 2)
        hs = [(4, 6 + f), (8, 3 + (f + 1) % 3), (11, 7 - f)]
        for (x, y) in hs:
            s.poly([(x - 3, 14), (x, y), (x + 3, 14)], C("#ff8a2a"))
            s.poly([(x - 1, 14), (x, y + 4), (x + 1, 14)], GOLD_L)
        s.outline(); frames.append(s)
    sheet(frames, 3, "fire")
    s = Pix(10, 26)
    s.r(4, 8, 5, 25, BROWN); s.r(2, 2, 7, 9, GOLD); s.r(3, 3, 6, 8, C("#ffe9a0")); s.r(4, 0, 5, 1, BROWN)
    s.outline(); s.save("lantern")
    s = Pix(18, 16)
    for x in (1, 15):
        s.r(x, 2, x + 1, 15, BROWN)
    s.r(0, 5, 17, 6, C("#8a5530")); s.r(0, 11, 17, 12, C("#8a5530"))
    s.outline(); s.save("fence")
    s = Pix(22, 24)
    s.e(1, 10, 20, 22, C("#9a8a7a")); s.e(4, 12, 17, 19, C("#2f4f4a")); s.e(6, 13, 12, 16, C("#6fb0a2"))
    s.r(2, 2, 3, 15, BROWN); s.r(18, 2, 19, 15, BROWN); s.r(1, 1, 20, 3, BROWN)
    s.outline(); s.save("well")


# ======================= тайлы 16x16 =======================
def tiles():
    T = Image.new("RGBA", (16 * 16, 16), (0, 0, 0, 0))
    rnd = random.Random(4)

    def tile(i, base, specks, n, extra=None):
        t = Pix(16, 16); t.r(0, 0, 15, 15, base)
        for _ in range(n):
            t.p(rnd.randint(0, 15), rnd.randint(0, 15), rnd.choice(specks))
        if extra: extra(t)
        T.paste(t.im, (i * 16, 0))

    sand = C("#e9c891")
    sp = [C("#dcb57c"), C("#f3d9a8"), C("#d6ab6c")]
    for i in range(3):
        tile(i, sand, sp, 10 + i * 4)
    tile(3, sand, sp, 8, lambda t: (t.r(5, 9, 7, 10, C("#c9a070")), t.p(5, 9, C("#e8d0a8")), t.p(11, 4, C("#c9a070"))))

    def pave(t, seed):
        r2 = random.Random(seed)
        t.r(0, 0, 15, 15, C("#c4955e"))
        for (x0, y0, x1, y1) in ((0, 0, 7, 6), (8, 0, 15, 6), (0, 7, 4, 15), (5, 7, 11, 15), (12, 7, 15, 15)):
            col = r2.choice([C("#e6c08a"), C("#ddb47c"), C("#ecc898")])
            t.r(x0, y0, x1 - 1, y1 - 1, col)
            t.r(x0, y0, x1 - 1, y0, shade(col, -0.15))
    for i, sd in ((4, 1), (5, 2), (6, 3)):
        tile(i, C("#c4955e"), [], 0, lambda t, sd=sd: pave(t, sd))
    road = C("#ddb07a")
    tile(7, road, [C("#cf9f68"), C("#e8c08a")], 18)
    tile(8, road, [C("#cf9f68"), C("#e8c08a")], 18, lambda t: (t.r(0, 4, 15, 4, C("#cf9f68")), t.r(0, 11, 15, 11, C("#cf9f68"))))
    gs = C("#d9c084")

    def tuft(t):
        for (x, y) in ((3, 5), (10, 11), (12, 3)):
            t.p(x, y, C("#7a8a34")); t.p(x + 1, y - 1, C("#9aac44")); t.p(x - 1, y - 1, C("#9aac44"))
    tile(9, gs, [C("#c9b074"), C("#a8a85a")], 14, tuft)
    tile(10, gs, [C("#c9b074"), C("#a8a85a"), C("#8a9a3c")], 22)
    for i, ph in ((11, 0), (12, 4)):
        def wv(t, ph=ph):
            t.r(0, 0, 15, 15, C("#6fb0a2"))
            for y in (3, 9, 14):
                x = (ph + y * 3) % 16
                t.r(x, y, min(15, x + 3), y, C("#a8dccf"))
            t.p((ph + 7) % 16, 6, C("#5a9a8e"))
        tile(i, C("#6fb0a2"), [], 0, wv)
    # берег: песок сверху, вода снизу
    def shore(t):
        t.r(0, 0, 15, 15, sand); t.r(0, 9, 15, 15, C("#6fb0a2")); t.r(0, 8, 15, 8, C("#c9a070"))
        t.r(2, 12, 5, 12, C("#a8dccf"))
    tile(13, sand, [], 0, shore)
    # арык (вода в канавке)
    def aryk(t):
        t.r(0, 0, 15, 15, sand); t.r(0, 5, 15, 10, C("#b9895a")); t.r(0, 6, 15, 9, C("#6fb0a2")); t.r(3, 7, 6, 7, C("#a8dccf"))
    tile(14, sand, [], 0, aryk)
    T.save(os.path.join(SP, "tiles.png"))


# ======================= значки товаров 14x14 =======================
def icons():
    names = ["silk", "spice", "metal", "ceramic", "wool", "leather", "grain", "horse", "camel", "coin", "tandyr", "map", "weight", "box", "sun", "scroll", "star", "star_off", "pin"]
    I = Image.new("RGBA", (14 * len(names), 14), (0, 0, 0, 0))
    for i, n in enumerate(names):
        s = Pix(14, 14)
        if n == "silk":
            s.r(2, 3, 11, 10, C("#d8404a")); s.r(2, 3, 11, 4, C("#ff8a8a")); s.r(9, 3, 11, 10, C("#a82a34")); s.line([(3, 8), (10, 6)], GOLD_L)
        elif n == "spice":
            s.e(2, 5, 11, 12, C("#e08a2a")); s.e(4, 2, 9, 8, C("#f0a840")); s.p(5, 4, GOLD_L); s.p(8, 9, C("#b8323a")); s.p(4, 9, C("#b8323a"))
        elif n == "metal":
            s.e(2, 5, 11, 12, C("#6a6e78")); s.r(2, 5, 11, 7, C("#8a8e98")); s.r(1, 4, 12, 5, C("#4a4e58")); s.p(4, 8, C("#b0b4c0"))
        elif n == "ceramic":
            s.e(3, 4, 10, 12, TERRA); s.r(5, 1, 8, 4, BRICK); s.r(3, 7, 10, 7, TILE); s.p(5, 6, shade(TERRA, -0.3))
        elif n == "wool":
            s.e(1, 3, 12, 11, C("#f3ead6")); s.e(3, 5, 7, 9, C("#d8c8a8")); s.r(6, 3, 6, 11, C("#c2653b"))
        elif n == "leather":
            s.poly([(2, 3), (11, 2), (12, 11), (6, 12), (1, 9)], C("#8a5530")); s.p(5, 6, C("#a8743f")); s.p(8, 8, C("#a8743f"))
        elif n == "grain":
            s.e(2, 4, 11, 12, C("#d8b878")); s.r(5, 2, 8, 4, C("#a08048")); s.line([(4, 1), (6, 4)], C("#e8c040")); s.line([(9, 1), (7, 4)], C("#e8c040"))
        elif n == "horse":
            s.line([(4, 12), (6, 5), (10, 2)], C("#8a5530"), 3); s.e(8, 1, 12, 5, C("#8a5530")); s.r(4, 4, 5, 9, C("#2b1a14"))
        elif n == "camel":
            s.e(1, 5, 11, 10, CAMEL); s.e(3, 2, 6, 6, CAMEL); s.e(6, 2, 9, 6, CAMEL); s.line([(10, 7), (12, 3)], CAMEL, 2); s.r(3, 10, 3, 12, CAMEL_S); s.r(8, 10, 8, 12, CAMEL_S)
        elif n == "coin":
            s.e(2, 2, 11, 11, GOLD); s.e(4, 4, 9, 9, GOLD_L); s.r(6, 5, 7, 8, shade(GOLD, 0.2))
        elif n == "tandyr":
            s.poly([(2, 12), (11, 12), (9, 3), (4, 3)], GOLD); s.e(3, 1, 10, 5, shade(GOLD, 0.1)); s.e(5, 2, 8, 4, C("#ff8a2a"))
        elif n == "map":
            s.r(1, 2, 12, 11, C("#f3d9a8")); s.line([(3, 9), (6, 5), (10, 7)], CRIMSON); s.p(10, 7, C("#2b1a14")); s.r(1, 2, 1, 11, BROWN)
        elif n == "weight":
            s.poly([(2, 12), (11, 12), (10, 5), (3, 5)], C("#5a5e68")); s.r(9, 5, 10, 12, C("#3e4250"))
            s.e(4, 1, 9, 6, C("#5a5e68")); s.e(5, 2, 8, 4, (0, 0, 0, 0)); s.r(4, 7, 5, 9, C("#8a8e98"))
        elif n == "box":
            s.r(1, 4, 12, 12, C("#a8743f")); s.r(1, 2, 12, 4, C("#c99a5e")); s.r(9, 4, 12, 12, C("#8a5a30"))
            s.r(1, 7, 12, 7, C("#6b4026")); s.r(6, 2, 7, 12, C("#e8a93a"))
        elif n == "sun":
            s.e(3, 3, 10, 10, GOLD); s.e(4, 4, 7, 7, GOLD_L)
            for (x, y) in ((6, 0), (7, 0), (6, 13), (7, 13), (0, 6), (0, 7), (13, 6), (13, 7), (2, 2), (11, 2), (2, 11), (11, 11)):
                s.p(x, y, C("#f09a2c"))
        elif n == "scroll":
            s.r(3, 2, 10, 11, C("#f3d9a8")); s.r(2, 1, 11, 2, C("#c99a5e")); s.r(2, 11, 11, 12, C("#c99a5e"))
            for y in (4, 6, 8):
                s.r(4, y, 9, y, C("#a07a5a"))
        elif n == "star":
            s.poly([(6, 0), (8, 4), (13, 5), (9, 8), (10, 13), (6, 10), (3, 13), (4, 8), (0, 5), (5, 4)], GOLD); s.p(6, 3, GOLD_L); s.p(6, 4, GOLD_L)
        elif n == "star_off":
            s.poly([(6, 0), (8, 4), (13, 5), (9, 8), (10, 13), (6, 10), (3, 13), (4, 8), (0, 5), (5, 4)], C("#8a6a4a"))
        elif n == "pin":
            s.e(3, 0, 10, 7, CRIMSON); s.poly([(4, 6), (9, 6), (6, 12)], CRIMSON); s.e(5, 2, 8, 5, CREAM)
        s.outline()
        I.paste(s.im, (i * 14, 0))
    I.save(os.path.join(SP, "icons.png"))
    with open(os.path.join(SP, "icons.txt"), "w") as f:
        f.write(",".join(names))


# ======================= рамки интерфейса (уже ×3) =======================
def frame9(name, bg, light, dark, border=OUT, k=3):
    n = 16
    s = Pix(n, n)
    s.r(0, 0, n - 1, n - 1, border)
    s.r(1, 1, n - 2, n - 2, dark)
    s.r(1, 1, n - 3, n - 3, light)
    s.r(2, 2, n - 3, n - 3, bg)
    for (x, y) in ((0, 0), (n - 1, 0), (0, n - 1), (n - 1, n - 1)):
        s.p(x, y, (0, 0, 0, 0))
    im = s.im.resize((n * k, n * k), Image.NEAREST)
    im.save(os.path.join(UI, name + ".png"))


def ui_frames():
    frame9("panel", C("#f6e2b8"), C("#fff4d8"), C("#d9b47c"))
    frame9("panel_dark", C("#4a2c1c"), C("#6b4026"), C("#2f1a10"))
    frame9("row_sel", C("#f6c873"), C("#ffe2a0"), C("#d99a3a"))
    frame9("row", C("#efd6a6"), C("#f9e8c4"), C("#d9b47c"), border=C("#c49a64"))
    frame9("toast", C("#b8323a"), C("#e05a5a"), C("#7a1a20"))
    frame9("gold", C("#e8a93a"), C("#ffd27a"), C("#b87a1a"))


# ======================= фон меню и карта =======================
def menu_bg():
    w, h = 428, 240
    s = Pix(w, h)
    bands = [C("#f7c98a"), C("#f4b878"), C("#f0a868"), C("#ea9660"), C("#e3875a")]
    for i, c in enumerate(bands):
        s.r(0, i * 26, w - 1, i * 26 + 25, c)
    s.e(282, 72, 346, 136, C("#ffe1a0")); s.e(288, 78, 340, 130, C("#fff0c8"))
    rnd = random.Random(2)
    # силуэт города
    sil = C("#c97a4e")
    for (x, ww, hh) in ((40, 30, 28), (68, 22, 20), (88, 36, 34), (122, 20, 24), (300, 40, 30), (338, 26, 22), (362, 30, 36)):
        s.r(x, 130 - hh, x + ww, 132, sil)
    s.e(96, 86, 116, 106, sil); s.r(104, 80, 105, 86, sil); s.r(140, 70, 145, 132, sil); s.e(138, 64, 147, 73, sil)
    s.e(368, 84, 388, 104, sil)
    import math
    for (base, col, fr, amp, ph) in ((140, C("#dc9558"), 0.02, 9, 0), (170, C("#cd7f48"), 0.028, 8, 2), (200, C("#bd6c3c"), 0.035, 7, 4)):
        for x in range(w):
            y = int(base + math.sin(x * fr + ph) * amp)
            s.r(x, y, x, h - 1, col)
    for _ in range(60):
        x, y = rnd.randint(0, w - 1), rnd.randint(150, h - 1)
        s.p(x, y, C("#e0a060"))
    s.save("menu_bg", UI)


def map_img():
    """карта 234x128: пространство data.gd (0..700, 20..400) / 3"""
    w, h = 234, 128
    s = Pix(w, h)
    s.r(0, 0, w - 1, h - 1, C("#f0d29c"))
    rnd = random.Random(9)
    for _ in range(260):
        x, y = rnd.randint(0, w - 1), rnd.randint(0, h - 1)
        s.p(x, y, rnd.choice([C("#e4c288"), C("#f8e2b4"), C("#dcb67a")]))
    T = lambda x, y: (int(x / 3), int((y - 20) / 3))
    # Балхаш
    cx, cy = T(460, 34)
    s.e(cx - 50, cy - 6, cx + 50, cy + 6, C("#6fb0a2")); s.r(cx - 30, cy - 1, cx - 20, cy - 1, C("#a8dccf"))
    def river(pts, wdt=2):
        s.line([T(*p) for p in pts], C("#5aa092"), wdt)
    river([(130, 400), (85, 330), (40, 290), (0, 240)])
    river([(190, 345), (203, 300), (225, 230), (250, 180)], 1)
    river([(700, 250), (600, 215), (520, 160), (480, 90), (460, 48)])
    def ridge(a, b, n):
        for i in range(n):
            t = (i + 0.5) / n
            x, y = T(a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)
            hh = 5 + (i % 3) * 2
            s.poly([(x - 5, y + 2), (x, y + 2 - hh), (x + 5, y + 2)], C("#b58a66"))
            s.poly([(x - 1, y + 3 - hh), (x, y + 2 - hh), (x + 1, y + 3 - hh)], CREAM)
    ridge((20, 170), (150, 260), 6); ridge((170, 360), (380, 335), 8); ridge((400, 300), (640, 290), 10); ridge((600, 150), (700, 100), 4)
    for _ in range(25):
        x, y = rnd.randint(0, w - 1), rnd.randint(0, h - 1)
        if s.im.getpixel((x, y))[:3] == (240, 210, 156):
            s.p(x, y, C("#a8a85a")); s.p(x + 1, y - 1, C("#a8a85a"))
    s.r(0, 0, w - 1, 0, BROWN); s.r(0, h - 1, w - 1, h - 1, BROWN); s.r(0, 0, 0, h - 1, BROWN); s.r(w - 1, 0, w - 1, h - 1, BROWN)
    s.save("map", UI)
    # значок города
    c = Pix(13, 13)
    c.r(1, 5, 11, 11, ADOBE); c.r(1, 3, 3, 5, ADOBE); c.r(9, 3, 11, 5, ADOBE); c.r(5, 2, 7, 5, ADOBE)
    c.r(5, 8, 7, 11, C("#4a2a1a")); c.e(4, 0, 8, 4, TERRA)
    c.outline(); c.save("city_icon")


if __name__ == "__main__":
    make_chars(); make_animals()
    house("house_a", 48, 42, ADOBE, ADOBE_L, seed=1)
    house("house_b", 38, 38, C("#d29a62"), C("#e8bc86"), seed=2)
    house("house_c", 56, 44, C("#cf9058"), C("#e6b27a"), seed=3)
    house("house_dome", 48, 52, ADOBE, ADOBE_L, dome=C("#c2803e"), seed=4)
    mausoleum(); minaret(); gate(); wall_seg(); tower(); citadel(); rabat(); temple(); kiln(); bath(); yurt(); trees(); stalls(); small_props()
    tiles(); icons(); ui_frames(); menu_bg(); map_img()
    print("ok", len(os.listdir(SP)), "sprites,", len(os.listdir(UI)), "ui")
