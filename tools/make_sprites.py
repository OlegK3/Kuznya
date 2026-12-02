#!/usr/bin/env python3
"""Генератор пиксельных слоёв «Кузни».

Макеты в kit/screens — плоские картинки, поэтому слои (фон, персонаж, молот, наковальня,
эффекты, предметы дома) перерисованы здесь кодом в той же палитре и композиции.
Запуск:  python3 tools/make_sprites.py   -> art/*.png
Каждый PNG — независимый слой в «логических» пикселях; в игре масштабируется целым
коэффициентом с фильтром NEAREST.
"""
import math
import os
import random
import sys

from PIL import Image, ImageDraw

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "art")
os.makedirs(OUT, exist_ok=True)


def hx(c):
    if isinstance(c, tuple):
        return c if len(c) == 4 else c + (255,)
    c = c.lstrip("#")
    return (int(c[0:2], 16), int(c[2:4], 16), int(c[4:6], 16), 255)


# ---------- палитра (подобрана по макету 01-forge) ----------
P = dict(
    k0="#0a1026", n1="#10183f", n2="#16236a", n3="#1d3a95", n4="#2a55b8",
    s0="#1b2238", s1="#2b3656", s2="#3f4e78", s3="#5f74a0", s4="#9fb4d4", s5="#d2e0f0",
    b0="#3a1c28", b1="#6e2a30", b2="#8d3836", b3="#a94a3d", b4="#c2603f",
    w0="#33201a", w1="#583822", w2="#7a4f2e", w3="#a56d3c", w4="#c98b4e",
    f0="#7a1d0f", f1="#d9481a", f2="#ff8a1e", f3="#ffc94a", f4="#fff1a8",
    g0="#1c4429", g1="#2d7a3a", g2="#48a046", g3="#7cc85a",
    skin="#d19068", skin2="#a96c4b", hair="#5a3626", hair2="#35201a",
    shirt="#c6d4e2", shirt2="#93a7c0", shirt3="#6c829f",
    apron="#9c6338", apron2="#6e4224", pants="#3d4363", pants2="#2a2f47",
    boot="#7b4b2a", boot2="#472a17", mint="#7ee8c0", mint2="#4fb893",
    paper="#e8d3a6", paper2="#cdb184", paper3="#a88c60", ink="#2a1f3a",
    clay="#b8603a", clay2="#8a4228", gold="#ffc94a", gold2="#e0952a",
    dark="#0e1430",
)
C = {k: hx(v) for k, v in P.items()}
A0 = (0, 0, 0, 0)


class Spr:
    def __init__(self, w, h, bg=A0):
        self.w, self.h = w, h
        if isinstance(bg, str):
            bg = C[bg] if bg in C else hx(bg)
        self.im = Image.new("RGBA", (w, h), bg)
        self.d = ImageDraw.Draw(self.im)

    def c(self, col):
        return C[col] if isinstance(col, str) and col in C else hx(col)

    def p(self, x, y, col):
        if 0 <= x < self.w and 0 <= y < self.h:
            self.im.putpixel((int(x), int(y)), self.c(col))

    def r(self, x0, y0, x1, y1, col):  # включительно
        self.d.rectangle([x0, y0, x1, y1], fill=self.c(col))

    def poly(self, pts, col):
        self.d.polygon([(float(x), float(y)) for x, y in pts], fill=self.c(col))

    def line(self, x0, y0, x1, y1, col, w=1):
        self.d.line([(x0, y0), (x1, y1)], fill=self.c(col), width=w)

    def ell(self, x0, y0, x1, y1, col):
        self.d.ellipse([x0, y0, x1, y1], fill=self.c(col))

    def thick(self, x0, y0, x1, y1, wd, col):
        dx, dy = x1 - x0, y1 - y0
        L = math.hypot(dx, dy) or 1
        nx, ny = -dy / L * wd / 2, dx / L * wd / 2
        self.poly([(x0 + nx, y0 + ny), (x1 + nx, y1 + ny), (x1 - nx, y1 - ny), (x0 - nx, y0 - ny)], col)

    def paste(self, other, x, y):
        self.im.alpha_composite(other.im, (int(x), int(y)))

    def outline(self, col="k0", only_bottom=False):
        src = self.im.copy()
        oc = self.c(col)
        for y in range(self.h):
            for x in range(self.w):
                if src.getpixel((x, y))[3] == 0:
                    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                        nx, ny = x + dx, y + dy
                        if 0 <= nx < self.w and 0 <= ny < self.h and src.getpixel((nx, ny))[3] > 0:
                            self.im.putpixel((x, y), oc)
                            break

    def save(self, name):
        self.im.save(os.path.join(OUT, name + ".png"))


def dither(s, x0, y0, x1, y1, col, density=0.5, seed=1):
    rnd = random.Random(seed)
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            if rnd.random() < density:
                s.p(x, y, col)


# =====================================================================
# Тайлы
# =====================================================================
def brick_tile():
    s = Spr(30, 20, C["b0"])
    rnd = random.Random(7)
    cols = ["b1", "b2", "b2", "b3", "b1"]
    for row in range(4):
        off = 5 if row % 2 else 0
        for i in range(-1, 4):
            x0 = off + i * 10
            col = rnd.choice(cols)
            for yy in range(row * 5, row * 5 + 4):
                for xx in range(x0, x0 + 9):
                    s.p(xx % 30, yy, col)
            for xx in range(x0, x0 + 9):  # блик сверху
                s.p(xx % 30, row * 5, "b4" if rnd.random() < 0.35 else col)
            for xx in range(x0, x0 + 9):
                if rnd.random() < 0.25:
                    s.p(xx % 30, row * 5 + 3, "b0")
    s.save("brick_tile")


def floor_tile():
    s = Spr(32, 16, "#34345c")
    rnd = random.Random(3)
    for row in range(2):
        off = 16 if row else 0
        for i in range(-1, 3):
            x0 = off + i * 32
            col = rnd.choice(["#3a3a66", "#35355d", "#40406c"])
            for yy in range(row * 8, row * 8 + 7):
                for xx in range(x0, x0 + 31):
                    s.p(xx % 32, yy, col)
            for xx in range(x0, x0 + 31):
                s.p(xx % 32, row * 8, "#4a4a7c")
    s.save("floor_tile")


def wood_tile():  # столешница/пол
    s = Spr(32, 12, "w1")
    for row in range(2):
        for x in range(32):
            s.p(x, row * 6, "w0")
            s.p(x, row * 6 + 1, "w3")
            for y in range(2, 6):
                s.p(x, row * 6 + y, "w2" if (x * 7 + y * 3 + row * 5) % 11 else "w1")
    s.save("wood_tile")


# =====================================================================
# Фон
# =====================================================================
def skyline():
    s = Spr(60, 66)
    for y in range(66):  # градиент неба
        t = y / 65
        col = (int(28 + (12 - 28) * t), int(60 + (26 - 60) * t), int(150 + (80 - 150) * t), 255)
        s.r(0, y, 59, y, col)
    rnd = random.Random(5)
    bl = [(2, 24, 12), (14, 10, 14), (28, 30, 13), (41, 18, 12), (52, 36, 10)]
    for x, top, w in bl:
        s.r(x, 66 - (66 - top - 6), x + w, 65, "#0f1a4a")
        for wy in range(top + 14, 62, 6):
            for wx in range(x + 2, x + w - 2, 4):
                if rnd.random() < 0.28:
                    s.r(wx, wy, wx + 1, wy + 2, "#e6f0c0" if rnd.random() < 0.5 else "#7ee8c0")
    s.r(30, 26, 31, 29, "#0f1a4a")
    s.r(30, 20, 30, 26, "#0f1a4a")  # антенна
    # леса слева
    for x in (0, 6):
        s.r(x, 0, x + 1, 65, "#1a2860")
    for y in range(4, 66, 10):
        s.r(0, y, 7, y, "#1a2860")
    s.save("skyline")


def balcony():
    s = Spr(108, 26)
    # перила
    s.r(0, 0, 107, 1, "s3")
    s.r(0, 2, 107, 2, "s1")
    for x in range(1, 108, 12):
        s.r(x, 3, x + 1, 15, "s2")
        s.r(x, 3, x, 15, "s3")
    s.r(0, 8, 107, 8, "s2")
    # плита
    s.r(0, 16, 107, 20, "s2")
    s.r(0, 16, 107, 16, "s4")
    s.r(0, 21, 107, 22, "s1")
    for x in range(8, 108, 22):  # кронштейны
        s.poly([(x, 22), (x + 10, 22), (x + 2, 26), (x, 26)], "s1")
    s.save("balcony")


def window(lit):
    s = Spr(44, 40)
    s.r(0, 0, 43, 39, "s2")
    s.r(0, 0, 43, 0, "s3")
    if lit:
        for y in range(3, 37):
            t = (y - 3) / 33
            s.r(3, y, 40, y, (int(255 - 40 * t), int(214 - 80 * t), int(130 - 60 * t), 255))
        # лампа и растение
        s.r(21, 3, 21, 9, "#6a4a30")
        s.poly([(17, 11), (26, 11), (28, 14), (15, 14)], "#f8ead0")
        s.r(8, 27, 13, 36, "#7a4a6a")
        for (x, y) in ((8, 20), (12, 18), (14, 22), (6, 24), (10, 22)):
            s.r(x, y, x + 3, y + 3, "g2")
        s.r(28, 28, 38, 36, "#b0724a")
        s.r(30, 25, 36, 28, "#c98b5e")
    else:
        for y in range(3, 37):
            t = (y - 3) / 33
            s.r(3, y, 40, y, (int(24 + 8 * t), int(34 + 6 * t), int(78 + 4 * t), 255))
        s.r(8, 27, 13, 36, "#1c2548")
        for (x, y) in ((8, 20), (12, 18), (14, 22), (6, 24), (10, 22)):
            s.r(x, y, x + 3, y + 3, "#16304a")
        s.line(30, 6, 36, 14, "#31407a")  # отражение
    # переплёт
    s.r(21, 3, 22, 36, "s2")
    s.r(3, 19, 40, 20, "s2")
    s.r(0, 38, 43, 39, "s1")
    s.save("window_lit" if lit else "window_dark")


def window_sill():
    s = Spr(56, 6)
    s.r(0, 0, 55, 3, "s3")
    s.r(0, 0, 55, 0, "s4")
    s.r(0, 4, 55, 5, "s1")
    s.save("window_sill")


def drainpipe():
    s = Spr(6, 120)
    s.r(1, 0, 4, 119, "s2")
    s.r(1, 0, 1, 119, "s3")
    s.r(4, 0, 4, 119, "s1")
    for y in (20, 60, 100):
        s.r(0, y, 5, y + 2, "s3")
    s.save("drainpipe")


def garage_back():
    s = Spr(124, 96)
    for y in range(96):
        t = y / 95
        s.r(0, y, 123, y, (int(18 + 8 * t), int(34 + 8 * t), int(80 - 18 * t), 255))
    # трубы вверху справа
    s.r(80, 4, 112, 7, "s1")
    s.r(80, 4, 112, 4, "s2")
    s.r(106, 4, 109, 22, "s1")
    s.r(84, 12, 100, 14, "#22305a")
    # лёгкая кладка
    for y in range(24, 96, 8):
        for x in range(0, 124, 16):
            s.p(x + (y // 8 % 2) * 8, y, "#1c2c60")
    # полка с коробками
    s.r(8, 21, 38, 23, "w2")
    s.r(8, 21, 38, 21, "w3")
    s.r(10, 8, 20, 20, "#2f5a78")
    s.r(10, 8, 20, 9, "#4a8aa0")
    s.r(22, 12, 34, 20, "#3a6e70")
    s.r(22, 12, 34, 13, "#5aa08e")
    s.r(24, 16, 32, 16, "#2a4e58")
    s.save("garage_back")


def tools_wall():
    s = Spr(34, 36)
    # крючки с молотками и клещами
    for i, x in enumerate((4, 11, 18, 25)):
        s.r(x + 1, 6, x + 2, 28, "w2")
        s.r(x - 2, 6, x + 5, 11, "s3")
        s.r(x - 2, 6, x + 5, 6, "s4")
        s.r(x - 2, 11, x + 5, 11, "s1")
    s.r(30, 3, 31, 34, "s2")  # клещи/лом
    s.r(28, 3, 33, 5, "s2")
    s.r(0, 0, 33, 1, "s1")
    s.outline("k0")
    s.save("tools_wall")


def furnace(frame):
    s = Spr(24, 34)
    s.r(0, 8, 23, 33, "s2")
    s.r(2, 4, 21, 8, "s2")
    s.r(5, 0, 18, 4, "s2")
    s.r(0, 8, 0, 33, "s3")
    s.r(23, 8, 23, 33, "s1")
    s.r(4, 8, 19, 30, "k0")
    for y in range(8, 30):
        t = (y - 8) / 22
        s.r(4, y, 19, y, (int(90 + 150 * t), int(20 + 70 * t), 14, 255))
    s.r(6, 18, 17, 29, "f2")
    s.r(8, 14, 15, 29, "f3")
    s.r(10, 20, 13, 29, "f4")
    if frame:
        s.r(9, 10, 11, 18, "f2")
        s.r(14, 12, 15, 20, "f3")
        s.r(7, 20, 8, 25, "f3")
    else:
        s.r(12, 9, 14, 17, "f2")
        s.r(8, 14, 9, 19, "f3")
        s.r(16, 17, 17, 23, "f3")
    s.r(2, 30, 21, 33, "s1")
    s.r(2, 30, 21, 30, "s3")
    s.save("furnace_%d" % frame)


def lamp_hang():
    s = Spr(36, 30)
    s.r(17, 0, 18, 7, "s1")
    s.poly([(18, 8), (30, 8), (35, 22), (1, 22), (6, 8)], "#4a6a7a")
    s.poly([(18, 8), (30, 8), (35, 22), (18, 22)], "#3a5664")
    s.r(8, 8, 28, 9, "#7aa0a8")
    s.r(3, 22, 33, 23, "#9ab8b8")
    s.r(7, 24, 29, 26, "#d8fff0")
    s.r(11, 24, 25, 28, "#f4fff4")
    s.save("lamp_hang")


def beam():
    s = Spr(172, 18)
    s.r(0, 0, 171, 3, "s3")
    s.r(0, 0, 171, 0, "s4")
    s.r(0, 4, 171, 13, "s2")
    s.r(0, 14, 171, 15, "s1")
    for x in range(4, 172, 14):
        s.p(x, 8, "s4")
        s.p(x, 9, "s1")
    # нижние ребра
    s.r(0, 16, 171, 17, "s0")
    s.save("beam")


def column():
    s = Spr(6, 96)
    s.r(0, 0, 5, 95, "s2")
    s.r(0, 0, 1, 95, "s3")
    s.r(5, 0, 5, 95, "s1")
    for y in range(6, 96, 14):
        s.r(1, y, 4, y, "s1")
    s.save("column")


def brace(flip):
    s = Spr(22, 16)
    for i in range(16):
        x = i * 22 // 16
        s.r(x, i, x + 4, i, "s3")
    for i in range(16):
        x = i * 22 // 16
        s.p(x + 5, i, "s1")
    if flip:
        s.im = s.im.transpose(Image.FLIP_LEFT_RIGHT)
    s.save("brace_%s" % ("r" if flip else "l"))


def mailbox():
    s = Spr(18, 22)
    s.r(0, 4, 17, 19, "#2c3e68")
    s.r(0, 4, 17, 5, "#52659a")
    s.r(0, 19, 17, 19, "#1a2646")
    s.r(1, 6, 16, 18, "#33497a")
    s.r(2, 8, 15, 16, "#2c3e68")
    s.r(7, 11, 10, 13, "gold2")
    s.p(7, 11, "gold")
    s.r(6, 19, 11, 21, "s1")
    s.outline("k0")
    s.save("mailbox")


def envelope():
    s = Spr(14, 9)
    s.r(0, 0, 13, 8, "#f6ead0")
    s.line(0, 0, 6, 5, "#d7bf92")
    s.line(13, 0, 7, 5, "#d7bf92")
    s.r(0, 8, 13, 8, "#d7bf92")
    s.outline("#6a4a38")
    s.save("envelope")


def envelope_ui():
    s = Spr(26, 18)
    s.r(1, 1, 24, 16, "#f6dca8")
    s.r(1, 1, 24, 2, "#fdecc4")
    s.line(1, 1, 12, 10, "#d7a86a")
    s.line(24, 1, 13, 10, "#d7a86a")
    s.r(1, 16, 24, 16, "#d7a86a")
    s.r(11, 9, 14, 12, "#e0552a")
    s.p(11, 9, "#ff8a5a")
    s.outline("#5a3a2a")
    s.save("envelope_ui")


def red_dot():
    s = Spr(6, 6)
    s.ell(0, 0, 5, 5, "#e0452a")
    s.p(1, 1, "#ff9a7a")
    s.save("red_dot")


def crates():
    s = Spr(24, 28)
    s.r(2, 12, 21, 27, "w2")
    s.r(2, 12, 21, 13, "w3")
    s.r(2, 12, 3, 27, "w1")
    s.r(10, 12, 11, 27, "w1")
    s.r(2, 19, 21, 19, "w1")
    s.r(5, 0, 18, 12, "w3")
    s.r(5, 0, 18, 1, "w4")
    s.r(5, 5, 18, 5, "w2")
    s.r(11, 0, 12, 12, "w2")
    s.outline("w0")
    s.save("crates")


def plant_box():
    s = Spr(26, 42)
    # ящик
    s.r(2, 24, 23, 41, "w2")
    s.r(2, 24, 23, 25, "w3")
    s.r(2, 24, 3, 41, "w1")
    s.r(22, 24, 23, 41, "w1")
    for x in (8, 14, 19):
        s.r(x, 26, x, 41, "w1")
    # листья
    rnd = random.Random(2)
    for _ in range(14):
        a = rnd.uniform(-1.2, 1.2)
        L = rnd.randint(9, 18)
        x1, y1 = 13 + math.sin(a) * L, 24 - math.cos(a) * L
        s.thick(13, 25, x1, y1, 3, rnd.choice(["g1", "g2", "g2", "g3"]))
    s.outline("g0")
    s.save("plant_box")


def plant_pot():  # на балконе
    s = Spr(18, 22)
    s.poly([(3, 12), (15, 12), (13, 21), (5, 21)], "clay")
    s.r(2, 10, 16, 12, "clay")
    s.r(2, 10, 16, 10, "#d98a5a")
    rnd = random.Random(4)
    for _ in range(9):
        a = rnd.uniform(-1.3, 1.3)
        L = rnd.randint(6, 12)
        s.thick(9, 11, 9 + math.sin(a) * L, 11 - math.cos(a) * L, 3, rnd.choice(["g1", "g2", "g3"]))
    s.outline("g0")
    s.save("plant_pot")


def plant_hang():
    s = Spr(22, 52)
    rnd = random.Random(8)
    s.thick(2, 0, 4, 18, 2, "g1")
    for i in range(16):
        y = 2 + i * 3
        x = 3 + math.sin(i * 0.7) * 3
        s.ell(int(x) - 3, y, int(x) + 3, y + 4, rnd.choice(["g1", "g2", "g3", "g1"]))
    for i in range(10):
        y = 6 + i * 4
        x = 14 + math.sin(i) * 3
        s.ell(int(x) - 3, y, int(x) + 3, y + 4, rnd.choice(["g1", "g2", "g3"]))
    s.outline("g0")
    s.save("plant_hang")


# =====================================================================
# Наковальня
# =====================================================================
def anvil(level):
    s = Spr(50, 34)
    if level == 0:
        top, mid, low, hi, base = "#4a5478", "#363f63", "#262d4a", "#7a88b0", "#2e3656"
    else:
        top, mid, low, hi, base = "#5d78b0", "#42598c", "#2f4170", "#a9c4f0", "#35487c"
    # рог
    s.poly([(0, 6), (16, 3), (16, 10), (7, 9)], top)
    # плита
    s.r(14, 2, 48, 9, top)
    s.r(14, 2, 48, 3, hi)
    s.r(14, 9, 48, 10, mid)
    s.r(46, 2, 49, 4, top)
    # талия
    s.poly([(18, 10), (44, 10), (40, 22), (24, 22)], mid)
    s.poly([(30, 10), (44, 10), (40, 22), (30, 22)], low)
    # основание
    s.r(16, 22, 46, 33, base)
    s.r(16, 22, 46, 23, mid)
    s.r(16, 31, 46, 33, low)
    s.p(21, 27, hi)
    s.p(41, 27, hi)
    s.outline("k0")
    s.save("anvil_%d" % level)


def workpiece():
    s = Spr(24, 5)
    s.r(1, 1, 22, 3, "f2")
    s.r(1, 1, 22, 1, "f3")
    s.r(4, 2, 18, 2, "f4")
    s.r(0, 2, 0, 2, "f1")
    s.r(23, 2, 23, 2, "f1")
    s.save("workpiece")


# =====================================================================
# Персонаж
# =====================================================================
def character_body():
    s = Spr(72, 78)
    # --- задняя нога (уходит назад-влево)
    s.thick(30, 50, 14, 68, 9, "pants2")
    s.poly([(4, 74), (18, 74), (19, 66), (9, 66)], "boot2")
    s.r(3, 73, 19, 77, "boot2")
    s.r(5, 71, 17, 73, "boot")
    s.r(8, 64, 16, 66, "shirt2")  # манжета/носок
    # --- передняя нога
    s.thick(34, 50, 42, 66, 10, "pants")
    s.thick(34, 50, 42, 66, 3, "#4a5478")
    s.r(37, 66, 45, 70, "shirt2")
    s.poly([(34, 70), (52, 70), (54, 77), (32, 77)], "boot")
    s.r(32, 74, 54, 77, "boot2")
    s.r(34, 70, 52, 71, "#9b6238")
    # --- торс (наклон вперёд)
    s.poly([(28, 20), (46, 22), (50, 36), (44, 52), (26, 52), (24, 34)], "shirt")
    s.poly([(38, 22), (46, 22), (50, 36), (44, 52), (38, 52)], "shirt2")
    s.line(30, 22, 36, 22, "#e6eef8", 2)
    # --- фартук
    s.poly([(28, 32), (43, 32), (47, 64), (24, 64)], "apron")
    s.poly([(38, 32), (43, 32), (47, 64), (36, 64)], "apron2")
    s.r(26, 50, 46, 53, "w0")  # ремень
    s.r(26, 50, 46, 50, "w1")
    s.r(34, 50, 37, 53, "gold2")
    s.r(24, 52, 30, 60, "w1")  # подсумок
    s.r(24, 52, 30, 53, "w2")
    # --- шея и голова
    s.r(38, 14, 44, 22, "skin2")
    s.r(37, 3, 51, 18, "skin")
    s.r(37, 3, 38, 18, "skin")
    s.r(50, 5, 52, 12, "skin")  # нос
    s.p(53, 9, "skin")
    # борода
    s.poly([(38, 12), (52, 11), (50, 21), (42, 23), (37, 19)], "hair")
    s.r(42, 17, 49, 19, "hair2")
    s.r(46, 11, 50, 12, "skin2")
    # волосы + пучок
    s.poly([(36, 6), (40, 1), (50, 2), (52, 7), (46, 6), (40, 8)], "hair")
    s.r(38, 2, 48, 3, "#7a4e34")
    s.ell(33, -1 + 2, 39, 5, "hair")
    s.r(34, 1, 37, 3, "#7a4e34")
    # глаз
    s.r(47, 8, 48, 9, "k0")
    s.r(46, 6, 49, 6, "hair2")
    # --- левая рука с клещами (ближняя к зрителю, вниз к наковальне)
    s.thick(40, 28, 48, 42, 7, "shirt2")
    s.thick(40, 28, 48, 42, 3, "shirt")
    s.thick(48, 42, 58, 50, 5, "skin")
    s.ell(58, 47, 62, 52, "skin2")
    # клещи
    s.line(56, 49, 70, 55, "#3a4468", 2)
    s.line(56, 51, 70, 57, "#58648c", 1)
    s.save("character_body")


HAMMER_FRAMES = {
    # name: (hand_dx, hand_dy, angle_deg)  — относительно плеча; угол 0 = вправо, − = вверх
    "idle": (12, 5, -38),
    "wind": (9, -5, -78),
    "strike": (12, 11, 0),
    "rebound": (11, 2, -55),
}


def hammer_arm(name):
    hx_, hy_, ang = HAMMER_FRAMES[name]
    s = Spr(54, 60)
    ax, ay = 8, 33  # плечо в спрайте
    hand = (ax + hx_, ay + hy_)
    elbow = (ax + hx_ * 0.45 - 1, ay + hy_ * 0.5 + 5)
    # плечо -> локоть -> кисть
    s.thick(ax, ay, elbow[0], elbow[1], 7, "shirt2")
    s.thick(ax, ay, elbow[0], elbow[1], 3, "shirt")
    s.thick(elbow[0], elbow[1], hand[0], hand[1], 5, "skin")
    s.thick(elbow[0], elbow[1], hand[0], hand[1], 2, "#e0a07a")
    # молот
    a = math.radians(ang)
    dx, dy = math.cos(a), math.sin(a)
    L = 19
    tip = (hand[0] + dx * L, hand[1] + dy * L)
    s.thick(hand[0] - dx * 3, hand[1] - dy * 3, tip[0], tip[1], 3, "w3")
    s.thick(hand[0] - dx * 3, hand[1] - dy * 3, tip[0], tip[1], 1, "w4")
    # боёк: толщина 7 вдоль ручки, длина 14 поперёк
    nx, ny = -dy, dx
    cx, cy = tip[0] + dx * 1, tip[1] + dy * 1
    hw, hl = 4, 7
    pts = [(cx - dx * hw + nx * hl, cy - dy * hw + ny * hl), (cx + dx * hw + nx * hl, cy + dy * hw + ny * hl),
           (cx + dx * hw - nx * hl, cy + dy * hw - ny * hl), (cx - dx * hw - nx * hl, cy - dy * hw - ny * hl)]
    s.poly(pts, "#56628a")
    hi = [(cx - dx * hw + nx * hl, cy - dy * hw + ny * hl), (cx + dx * hw + nx * hl, cy + dy * hw + ny * hl),
          (cx + dx * hw + nx * (hl - 3), cy + dy * hw + ny * (hl - 3)), (cx - dx * hw + nx * (hl - 3), cy - dy * hw + ny * (hl - 3))]
    s.poly(hi, "#8fa0c8")
    s.ell(int(hand[0]) - 2, int(hand[1]) - 2, int(hand[0]) + 2, int(hand[1]) + 2, "skin")
    s.outline("k0")
    s.save("arm_" + name)


def swoosh():
    s = Spr(22, 30)
    for i, (x, y) in enumerate([(18, 2), (14, 5), (11, 9), (9, 14), (8, 20), (9, 26)]):
        s.r(x, y, x + 1, y + 3, "#c8b090" if i % 2 else "#a89070")
    s.save("swoosh")


def gauge_frame():
    s = Spr(10, 32)
    s.r(1, 0, 8, 31, "#cfe8e0")
    s.r(2, 1, 7, 30, "#1a2246")
    s.r(0, 2, 0, 29, "#cfe8e0")
    s.r(9, 2, 9, 29, "#cfe8e0")
    s.r(3, 2, 3, 29, "#222c58")
    s.save("gauge_frame")


# =====================================================================
# Детали заказов, пёс, иконки
# =====================================================================
def hinge():
    s = Spr(16, 8)
    s.r(0, 0, 3, 7, "#4a5478")
    s.r(0, 0, 3, 0, "#8fa0c8")
    s.r(4, 2, 14, 5, "#58648c")
    s.r(4, 2, 14, 2, "#8fa0c8")
    s.poly([(14, 2), (15, 3), (15, 4), (14, 5)], "#58648c")
    for x in (6, 9, 12):
        s.p(x, 3, "k0")
    s.outline("k0")
    s.save("part_hinge")


def handle():
    s = Spr(14, 10)
    s.r(0, 3, 3, 8, "#58648c")
    s.r(3, 4, 12, 6, "#7a88b0")
    s.r(3, 4, 12, 4, "#b0c0e0")
    s.ell(10, 2, 13, 8, "#58648c")
    s.outline("k0")
    s.save("part_handle")


def hook():
    s = Spr(9, 12)
    s.r(3, 0, 5, 7, "#7a88b0")
    s.r(3, 0, 3, 7, "#b0c0e0")
    s.r(1, 7, 5, 9, "#7a88b0")
    s.r(0, 5, 1, 8, "#7a88b0")
    s.outline("k0")
    s.save("part_hook")


def dog(frame):
    s = Spr(26, 20)
    # тело сидит
    s.poly([(6, 8), (16, 6), (20, 18), (4, 18)], "#b98a58")
    s.poly([(12, 8), (16, 6), (20, 18), (12, 18)], "#9a6e42")
    # голова
    s.r(14, 1, 23, 9, "#c89a64")
    s.r(22, 5, 25, 8, "#8a5e38")  # морда
    s.p(25, 5, "k0")
    s.poly([(14, 0), (17, 0), (16, 5), (13, 5)], "#6a4428")  # ухо
    s.p(20, 3, "k0")
    # лапы
    s.r(14, 15, 17, 19, "#e8d4a8")
    s.r(8, 17, 12, 19, "#e8d4a8")
    # хвост
    if frame:
        s.thick(5, 15, 1, 10, 3, "#9a6e42")
    else:
        s.thick(5, 16, 0, 14, 3, "#9a6e42")
    s.outline("k0")
    s.save("dog_%d" % frame)


def coin():
    s = Spr(10, 10)
    s.ell(0, 0, 9, 9, "gold2")
    s.ell(1, 1, 8, 8, "gold")
    s.r(4, 2, 5, 7, "gold2")
    s.p(2, 2, "#fff0a8")
    s.p(3, 1, "#fff0a8")
    s.outline("#7a4a10")
    s.save("coin")


def spark():
    s = Spr(5, 5)
    s.r(2, 0, 2, 4, "f3")
    s.r(0, 2, 4, 2, "f3")
    s.p(2, 2, "f4")
    s.save("spark")


# =====================================================================
# Письмо / мастерская
# =====================================================================
def paper():
    W, H = 128, 150
    s = Spr(W, H)
    rnd = random.Random(11)
    s.r(2, 2, W - 3, H - 3, "paper")
    for _ in range(420):
        s.p(rnd.randint(2, W - 3), rnd.randint(2, H - 3), "paper2")
    s.r(2, 2, W - 3, 3, "#f3e4bc")
    for x in range(0, W):
        d = rnd.randint(0, 2)
        for y in range(0, d):
            s.p(x, y, A0)
        for y in range(H - 1 - d, H):
            s.p(x, y, A0)
    for y in range(0, H):
        d = rnd.randint(0, 2)
        for x in range(0, d):
            s.p(x, y, A0)
        for x in range(W - 1 - d, W):
            s.p(x, y, A0)
    for x in range(10, W - 8, 6):  # линии чертежа
        s.p(x, 7, "paper3")
    for y in range(9, H - 6, 6):
        s.p(8, y, "paper3")
        s.p(W - 9, y, "paper3")
    s.r(2, 76, W - 3, 76, "paper2")  # складка
    s.outline("#6a4a30")
    s.save("paper")


def hammer_item():
    s = Spr(46, 18)
    s.thick(2, 12, 30, 9, 4, "w3")
    s.thick(2, 12, 30, 9, 1, "w4")
    s.r(28, 0, 40, 12, "#56628a")
    s.r(28, 0, 40, 2, "#8fa0c8")
    s.r(38, 0, 40, 12, "#3f4a70")
    s.r(40, 3, 44, 9, "#56628a")
    s.outline("k0")
    s.save("hammer_item")


def sketch(kind):
    if kind == "hinge":
        s = Spr(52, 12)
        s.r(0, 0, 9, 11, "#4a5478")
        s.r(0, 0, 9, 1, "#8fa0c8")
        s.r(10, 3, 46, 8, "#58648c")
        s.r(10, 3, 46, 4, "#8fa0c8")
        s.poly([(46, 3), (51, 5), (51, 6), (46, 8)], "#58648c")
        for x in (14, 22, 30, 38):
            s.r(x, 5, x + 1, 6, "#cfd8f0")
        for y in (2, 9):
            s.p(4, y, "#cfd8f0")
    elif kind == "handle":
        s = Spr(40, 20)
        s.r(0, 5, 8, 17, "#58648c")
        s.r(8, 8, 30, 14, "#7a88b0")
        s.r(8, 8, 30, 9, "#b0c0e0")
        s.ell(26, 3, 38, 18, "#58648c")
        s.ell(30, 7, 34, 13, "#7a88b0")
        s.p(3, 8, "#cfd8f0")
        s.p(3, 14, "#cfd8f0")
    else:
        s = Spr(40, 20)
        for i, x in enumerate((2, 15, 28)):
            s.r(x + 3, 0, x + 6, 11, "#7a88b0")
            s.r(x + 3, 0, x + 3, 11, "#b0c0e0")
            s.r(x, 11, x + 6, 14, "#7a88b0")
            s.r(x, 8, x + 2, 14, "#7a88b0")
    s.outline("k0")
    s.save("sketch_" + kind)


def inkwell():
    s = Spr(20, 22)
    s.r(2, 10, 17, 21, "#1c2246")
    s.r(2, 10, 17, 11, "#3a4478")
    s.r(6, 6, 13, 10, "#1c2246")
    s.p(4, 14, "#6a78b0")
    # перо
    s.line(14, 8, 18, 0, "#f0e4cc", 2)
    s.line(14, 8, 10, -2, "#d0c0a0", 1)
    s.outline("k0")
    s.save("inkwell")


def quill():
    s = Spr(22, 40)
    for i in range(30):
        x = 4 + int(i * 0.15)
        s.r(x, 36 - i, x + 7 - abs(i - 15) // 3, 36 - i, "#f0e4cc" if i % 3 else "#d8c8a8")
    s.line(5, 36, 3, 40, "#a08868", 1)
    s.outline("#5a4a38")
    s.save("quill")


def mug():
    s = Spr(18, 18)
    s.r(2, 4, 13, 16, "#a0723e")
    s.r(2, 4, 13, 5, "#c89258")
    s.r(13, 7, 16, 12, "#a0723e")
    s.r(14, 8, 15, 11, A0)
    s.r(3, 5, 12, 6, "#3a2218")
    s.outline("k0")
    s.save("mug")


def shelf_boxes():
    s = Spr(60, 22)
    s.r(0, 18, 59, 21, "w2")
    s.r(0, 18, 59, 18, "w3")
    s.r(4, 8, 18, 17, "#8a5e3a")
    s.r(4, 8, 18, 9, "#b07a4a")
    s.r(22, 4, 34, 17, "#6a4630")
    s.r(22, 4, 34, 5, "#8a5e3a")
    s.r(38, 10, 54, 17, "#8a5e3a")
    s.r(38, 10, 54, 11, "#b07a4a")
    s.outline("k0")
    s.save("shelf_boxes")


# =====================================================================
# Дом
# =====================================================================
def sofa():
    s = Spr(72, 30)
    s.r(2, 4, 69, 26, "#7a4a3a")
    s.r(2, 4, 69, 6, "#9a6248")
    s.r(0, 10, 7, 28, "#6a3e30")
    s.r(64, 10, 71, 28, "#6a3e30")
    for x in (10, 28, 46):
        s.r(x, 12, x + 16, 25, "#8a5642")
        s.r(x, 12, x + 16, 13, "#a8704f")
        s.r(x + 15, 12, x + 16, 25, "#6a3e30")
    s.r(8, 27, 63, 29, "#3a2418")
    s.poly([(52, 8), (64, 8), (66, 18), (54, 18)], "#c8b8a0")  # плед
    s.poly([(52, 8), (58, 8), (60, 18), (54, 18)], "#e0d4c0")
    s.outline("k0")
    s.save("sofa")


def table():
    s = Spr(40, 20)
    s.r(0, 4, 39, 7, "w3")
    s.r(0, 4, 39, 4, "w4")
    s.r(2, 8, 4, 18, "w1")
    s.r(35, 8, 37, 18, "w1")
    s.r(14, 0, 22, 3, "#3a5a7a")  # книги
    s.r(14, 0, 22, 0, "#6a8aa8")
    s.r(24, 0, 31, 3, "#7a4a3a")
    s.r(3, -0, 9, 3, "#f0e8d8")  # кружка
    s.outline("k0")
    s.save("table")


def rug():
    s = Spr(70, 12)
    s.r(2, 2, 67, 9, "#8a5a50")
    s.r(2, 2, 67, 3, "#b08070")
    for x in range(4, 66, 4):
        s.r(x, 5, x + 1, 6, "#d8b890")
    s.r(0, 3, 1, 8, "#d8b890")
    s.r(68, 3, 69, 8, "#d8b890")
    s.save("rug")


def pic_frame():
    s = Spr(16, 18)
    s.r(0, 0, 15, 17, "w2")
    s.r(2, 2, 13, 15, "#4a4a68")
    s.r(5, 5, 10, 10, "#8a8aa8")
    s.r(4, 11, 11, 15, "#6a6a88")
    s.outline("k0")
    s.save("pic_frame")


def room_window():
    s = Spr(44, 38)
    s.r(0, 0, 43, 37, "#1b2238")
    for y in range(3, 35):
        t = (y - 3) / 31
        s.r(3, y, 40, y, (int(30 + 80 * t), int(38 + 40 * t), int(100 - 10 * t), 255))
    rnd = random.Random(13)
    for x, top, w in [(4, 20, 8), (13, 14, 9), (24, 22, 8), (33, 16, 7)]:
        s.r(x, top, x + w, 34, "#141c44")
        for wy in range(top + 3, 33, 4):
            for wx in range(x + 1, x + w - 1, 3):
                if rnd.random() < 0.5:
                    s.r(wx, wy, wx + 1, wy + 1, "#ffcf6a")
    s.p(10, 8, "#ffffff")
    s.p(28, 6, "#ffffff")
    s.p(35, 10, "#cfe0ff")
    s.r(21, 3, 22, 34, "#1b2238")
    s.r(3, 18, 40, 19, "#1b2238")
    s.save("room_window")


def floor_lamp():
    s = Spr(18, 46)
    s.poly([(4, 0), (13, 0), (17, 14), (0, 14)], "#ffd266")
    s.poly([(4, 0), (13, 0), (14, 4), (3, 4)], "#fff0a8")
    s.poly([(9, 0), (13, 0), (17, 14), (9, 14)], "#e8a63a")
    s.r(8, 14, 9, 41, "#c8962a")
    s.r(3, 42, 14, 44, "#c8962a")
    s.r(3, 42, 14, 42, "#ffd266")
    s.outline("#6a4010")
    s.save("floor_lamp")


def shelf_unit():
    s = Spr(30, 84)
    s.r(0, 0, 29, 83, "w1")
    s.r(0, 0, 1, 83, "w2")
    s.r(28, 0, 29, 83, "w0")
    for i, y in enumerate((19, 40, 61)):
        s.r(2, y, 27, y + 2, "w3")
        s.r(2, y, 27, y, "w4")
    for y0 in (2, 23, 44, 65):
        s.r(2, y0, 27, y0 + 15, "#2a1c16")
    s.outline("k0")
    s.save("shelf_unit")


def shelf_plant():
    s = Spr(16, 18)
    s.poly([(3, 10), (12, 10), (11, 17), (4, 17)], "clay")
    s.r(2, 9, 13, 10, "#d98a5a")
    rnd = random.Random(6)
    for _ in range(7):
        a = rnd.uniform(-1.2, 1.2)
        L = rnd.randint(5, 9)
        s.thick(8, 9, 8 + math.sin(a) * L, 9 - math.cos(a) * L, 3, rnd.choice(["g1", "g2", "g3"]))
    s.outline("g0")
    s.save("shelf_plant")


def floor_plant():
    s = Spr(24, 30)
    s.poly([(5, 20), (19, 20), (17, 29), (7, 29)], "clay")
    s.r(4, 18, 20, 20, "#d98a5a")
    rnd = random.Random(9)
    for _ in range(12):
        a = rnd.uniform(-1.3, 1.3)
        L = rnd.randint(8, 16)
        s.thick(12, 19, 12 + math.sin(a) * L, 19 - math.cos(a) * L, 3, rnd.choice(["g1", "g2", "g3"]))
    s.outline("g0")
    s.save("floor_plant")


def bowl():
    s = Spr(16, 9)
    s.poly([(1, 2), (14, 2), (12, 8), (3, 8)], "#4a8aa0")
    s.r(1, 2, 14, 3, "#8ac8d8")
    s.r(3, 3, 12, 4, "#5a3a22")
    s.outline("k0")
    s.save("bowl")


def room_lamp():
    s = Spr(28, 18)
    s.r(13, 0, 14, 5, "s1")
    s.poly([(14, 5), (22, 5), (27, 14), (1, 14), (6, 5)], "#3a4468")
    s.r(4, 14, 24, 15, "#cfe8e0")
    s.r(8, 15, 20, 17, "#fff3c0")
    s.save("room_lamp")


def gable():
    s = Spr(16, 16)
    s.save("_unused")  # заглушка, фронтон рисуется кодом


# ---------------------------------------------------------------------
def main():
    brick_tile(); floor_tile(); wood_tile()
    skyline(); balcony(); window(True); window(False); window_sill(); drainpipe()
    garage_back(); tools_wall(); furnace(0); furnace(1); lamp_hang(); beam(); column()
    brace(False); brace(True)
    mailbox(); envelope(); envelope_ui(); red_dot(); crates(); plant_box(); plant_pot(); plant_hang()
    anvil(0); anvil(1); workpiece()
    character_body()
    for k in HAMMER_FRAMES:
        hammer_arm(k)
    swoosh(); gauge_frame()
    hinge(); handle(); hook(); dog(0); dog(1); coin(); spark()
    paper(); sketch("hinge"); sketch("handle"); sketch("hooks"); inkwell(); quill(); mug(); shelf_boxes()
    sofa(); table(); rug(); pic_frame(); room_window(); floor_lamp(); shelf_unit(); shelf_plant()
    floor_plant(); bowl(); room_lamp(); hammer_item()
    junk = os.path.join(OUT, "_unused.png")
    if os.path.exists(junk):
        os.remove(junk)
    print("ok:", len(os.listdir(OUT)), "слоёв в", os.path.abspath(OUT))


if __name__ == "__main__":
    sys.exit(main())
