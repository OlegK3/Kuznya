#!/usr/bin/env python3
"""Детальный мир «Кузни» в плотности сцены 720 px (старые координаты ×4).

Нарисованы заново: кирпич, пол, верстак, небо, балкон, окно, гараж, печь, балки, лампа, бумага.
Мелкие предметы (почтовый ящик, ящики, растения, детали заказов, мебель) берутся из старых
спрайтов tools/make_sprites.py и «дорисовываются»: Scale2x ×2 (диагонали без ступенек в 4 px),
зерно, фаски света/тени и срез толстой обводки.

Запуск:  python3 -I tools/make_sprites.py && python3 -I tools/make_world.py
"""
import math
import os
import random
import sys

import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_sprites as ms  # noqa: E402  (палитра и Spr)

OUT = ms.OUT
S = 4


def rgb(h):
    h = h.lstrip("#")
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16))


def mix(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


def lum(c, d):
    return tuple(max(0, min(255, c[i] + d)) for i in range(3))


class Cv:
    def __init__(self, w, h, bg=(0, 0, 0, 0)):
        self.w, self.h = w, h
        self.im = Image.new("RGBA", (w, h), bg)
        self.d = ImageDraw.Draw(self.im)

    def r(self, x0, y0, x1, y1, c):
        self.d.rectangle([x0, y0, x1, y1], fill=c if len(c) == 4 else c + (255,))

    def poly(self, pts, c):
        self.d.polygon(pts, fill=c if len(c) == 4 else c + (255,))

    def line(self, x0, y0, x1, y1, c, w=1):
        self.d.line([(x0, y0), (x1, y1)], fill=c if len(c) == 4 else c + (255,), width=w)

    def ell(self, x0, y0, x1, y1, c):
        self.d.ellipse([x0, y0, x1, y1], fill=c if len(c) == 4 else c + (255,))

    def p(self, x, y, c):
        if 0 <= x < self.w and 0 <= y < self.h:
            self.im.putpixel((int(x), int(y)), c if len(c) == 4 else c + (255,))

    def a(self):
        return np.array(self.im).astype(np.int16)

    def set(self, a):
        self.im = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))
        self.d = ImageDraw.Draw(self.im)

    def save(self, name):
        self.im.save(os.path.join(OUT, name + ".png"))


def grain(cv, amp, seed=1, block=1):
    a = cv.a()
    rnd = np.random.RandomState(seed)
    n = rnd.randint(-amp, amp + 1, size=(cv.h // block + 1, cv.w // block + 1)).astype(np.int16)
    n = np.kron(n, np.ones((block, block), dtype=np.int16))[: cv.h, : cv.w]
    m = a[:, :, 3] > 0
    for ch in range(3):
        a[:, :, ch] = np.where(m, a[:, :, ch] + n, a[:, :, ch])
    cv.set(a)


def bevel(cv, hi=26, lo=34, depth=2, thr=40):
    """Светлая кромка сверху/слева, тёмная снизу/справа — по краю альфы."""
    a = cv.a()
    m = a[:, :, 3] > thr
    out = a.copy()
    for k in range(1, depth + 1):
        up = np.zeros_like(m); up[k:] = ~m[:-k]
        lf = np.zeros_like(m); lf[:, k:] = ~m[:, :-k]
        dn = np.zeros_like(m); dn[:-k] = ~m[k:]
        rt = np.zeros_like(m); rt[:, :-k] = ~m[:, k:]
        f = (depth - k + 1) / depth
        l = m & (up | lf)
        d = m & (dn | rt)
        for ch in range(3):
            out[:, :, ch] = np.where(l, out[:, :, ch] + hi * f, out[:, :, ch])
            out[:, :, ch] = np.where(d, out[:, :, ch] - lo * f, out[:, :, ch])
    cv.set(out)


def outline(cv, col=(10, 16, 38), px=2):
    a = np.array(cv.im)
    m = a[:, :, 3] > 40
    grow = m.copy()
    for _ in range(px):
        g = grow.copy()
        g[1:] |= grow[:-1]; g[:-1] |= grow[1:]; g[:, 1:] |= grow[:, :-1]; g[:, :-1] |= grow[:, 1:]
        grow = g
    ring = grow & ~m
    a[ring] = (*col, 255)
    cv.im = Image.fromarray(a)
    cv.d = ImageDraw.Draw(cv.im)


# ---------------------------------------------------------------- сглаживание старых спрайтов
def epx(a):
    """Scale2x по RGBA-массиву uint8."""
    h, w = a.shape[:2]
    P = np.pad(a, ((1, 1), (1, 1), (0, 0)), mode="edge")
    A = P[:-2, 1:-1]; B = P[1:-1, 2:]; C = P[1:-1, :-2]; D = P[2:, 1:-1]; E = P[1:-1, 1:-1]
    def eq(x, y):
        return np.all(x == y, axis=2)
    out = np.zeros((h * 2, w * 2, 4), dtype=np.uint8)
    e0 = np.where((eq(C, A) & ~eq(C, D) & ~eq(A, B))[..., None], A, E)
    e1 = np.where((eq(A, B) & ~eq(A, C) & ~eq(B, D))[..., None], B, E)
    e2 = np.where((eq(D, C) & ~eq(D, B) & ~eq(C, A))[..., None], C, E)
    e3 = np.where((eq(B, D) & ~eq(B, A) & ~eq(D, C))[..., None], D, E)
    out[0::2, 0::2] = e0; out[0::2, 1::2] = e1; out[1::2, 0::2] = e2; out[1::2, 1::2] = e3
    return out


def detail_up(name, grain_amp=7, trim_outline=True, seed=3, out_name=None, keep_dark=(10, 16, 38)):
    src = Image.open(os.path.join(OUT, name + ".png")).convert("RGBA")
    a = epx(epx(np.array(src)))
    cv = Cv(a.shape[1], a.shape[0])
    cv.im = Image.fromarray(a)
    cv.d = ImageDraw.Draw(cv.im)
    if trim_outline:
        a = np.array(cv.im)
        dark = (np.abs(a[:, :, :3].astype(int) - np.array(keep_dark)).sum(axis=2) < 60) & (a[:, :, 3] > 0)
        m = a[:, :, 3] > 0
        edge = np.zeros_like(m)
        for k in (1, 2):
            e = np.zeros_like(m); e[k:] |= ~m[:-k]; e[:-k] |= ~m[k:]; e[:, k:] |= ~m[:, :-k]; e[:, :-k] |= ~m[:, k:]
            edge |= e
        kill = dark & edge
        a[kill] = 0
        cv.im = Image.fromarray(a)
        cv.d = ImageDraw.Draw(cv.im)
    grain(cv, grain_amp, seed)
    bevel(cv, hi=22, lo=30, depth=3)
    cv.save(out_name or name)


# ---------------------------------------------------------------- тайлы
def brick_tile():
    W, H = 120, 80
    cv = Cv(W, H, rgb("#3a1c28") + (255,))
    rnd = random.Random(7)
    base = [rgb(x) for x in ("#8d3836", "#a94a3d", "#7d3032", "#9a4038", "#b8523f", "#8a3a34")]
    a = cv.a()
    for row in range(4):
        off = 20 if row % 2 else 0
        for i in range(-1, 4):
            x0 = off + i * 40
            c = rnd.choice(base)
            c = lum(c, rnd.randint(-8, 8))
            for yy in range(row * 20 + 2, row * 20 + 19):
                for xx in range(x0 + 2, x0 + 39):
                    a[yy, xx % W, :3] = c
                    a[yy, xx % W, 3] = 255
            # свет/тень граней
            for xx in range(x0 + 2, x0 + 39):
                for k, dl in ((2, 28), (3, 16)):
                    a[row * 20 + k, xx % W, :3] = np.clip(np.array(c) + dl, 0, 255)
                for k, dl in ((18, -30), (17, -16)):
                    a[row * 20 + k, xx % W, :3] = np.clip(np.array(c) + dl, 0, 255)
            for yy in range(row * 20 + 2, row * 20 + 19):
                a[yy, (x0 + 2) % W, :3] = np.clip(np.array(c) + 14, 0, 255)
                a[yy, (x0 + 38) % W, :3] = np.clip(np.array(c) - 22, 0, 255)
            # сколы
            for _ in range(rnd.randint(0, 3)):
                cx = x0 + rnd.randint(4, 36)
                cy = row * 20 + rnd.randint(4, 15)
                for dy in range(rnd.randint(1, 3)):
                    for dx in range(rnd.randint(2, 5)):
                        a[cy + dy, (cx + dx) % W, :3] = np.clip(np.array(c) - 38, 0, 255)
    cv.set(a)
    grain(cv, 9, 11)
    cv.save("brick_tile")


def floor_tile():
    W, H = 128, 64
    cv = Cv(W, H, rgb("#20203c") + (255,))
    rnd = random.Random(3)
    a = cv.a()
    for row in range(2):
        off = 64 if row else 0
        for i in range(-1, 3):
            x0 = off + i * 128
            c = lum(rgb("#3a3a66"), rnd.randint(-8, 8))
            for yy in range(row * 32 + 2, row * 32 + 31):
                for xx in range(x0 + 2, x0 + 126):
                    a[yy, xx % W, :3] = c
            for xx in range(x0 + 2, x0 + 126):
                a[row * 32 + 2, xx % W, :3] = lum(c, 22)
                a[row * 32 + 3, xx % W, :3] = lum(c, 12)
                a[row * 32 + 30, xx % W, :3] = lum(c, -22)
    cv.set(a)
    grain(cv, 8, 5)
    # трещины и камушки
    for _ in range(9):
        x = rnd.randint(0, W - 1); y = rnd.randint(0, H - 1)
        for k in range(rnd.randint(4, 10)):
            cv.p((x + k) % W, (y + k // 2) % H, rgb("#2a2a4c") + (255,))
    cv.save("floor_tile")


def wood_tile():
    W, H = 128, 48
    cv = Cv(W, H, rgb("#33201a") + (255,))
    rnd = random.Random(5)
    a = cv.a()
    for row in range(2):
        c = lum(rgb("#7a4f2e"), rnd.randint(-6, 6))
        for yy in range(row * 24 + 2, row * 24 + 24):
            t = (yy - row * 24) / 22
            a[yy, :, :3] = lum(c, int(14 - 30 * t))
        for xx in range(W):
            a[row * 24 + 2, xx, :3] = rgb("#c98b4e")
    cv.set(a)
    # волокна
    for _ in range(70):
        x = rnd.randint(0, W - 1); y = rnd.randint(2, H - 3)
        L = rnd.randint(8, 40)
        for k in range(L):
            yy = y + (1 if k % 13 == 0 else 0)
            if y % 24 > 2 and yy % 24 > 2:
                cv.p((x + k) % W, yy, lum(rgb("#6a4126"), rnd.randint(-6, 6)) + (255,))
    for x in (30, 90):
        for yy in range(2, 24):
            cv.p(x, yy, rgb("#3a2418") + (255,))
        for yy in range(26, 48):
            cv.p((x + 50) % W, yy, rgb("#3a2418") + (255,))
    grain(cv, 5, 9)
    cv.save("wood_tile")


# ---------------------------------------------------------------- фон кузни
def skyline():
    W, H = 240, 264
    cv = Cv(W, H)
    a = cv.a()
    for y in range(H):
        t = y / (H - 1)
        c = mix(rgb("#1c3c96"), rgb("#0c1a50"), t)
        a[y, :, :3] = c
        a[y, :, 3] = 255
    cv.set(a)
    rnd = random.Random(5)
    for _ in range(40):
        cv.p(rnd.randint(30, W - 1), rnd.randint(0, 90), (200, 220, 255, 255))
    bl = [(8, 96, 44), (56, 40, 56), (112, 120, 52), (164, 72, 48), (208, 144, 32), (30, 150, 30)]
    shade = [rgb("#101a52"), rgb("#0e1848"), rgb("#121f5c")]
    for i, (x, top, w) in enumerate(bl):
        c = shade[i % 3]
        cv.r(x, top, x + w, H, c)
        cv.r(x, top, x + w, top + 3, lum(c, 18))
        cv.r(x + w - 3, top, x + w, H, lum(c, -8))
        for wy in range(top + 14, H - 6, 16):
            for wx in range(x + 6, x + w - 8, 12):
                if rnd.random() < 0.34:
                    wc = rgb("#e6f0c0") if rnd.random() < 0.55 else rgb("#7ee8c0")
                    cv.r(wx, wy, wx + 5, wy + 8, wc)
                    cv.r(wx, wy + 8, wx + 5, wy + 9, lum(wc, -60))
                else:
                    cv.r(wx, wy, wx + 5, wy + 8, lum(c, -10))
    cv.line(120, 100, 120, 124, rgb("#101a52"), 3)
    cv.p(120, 98, (255, 60, 60, 255))
    # леса слева
    sc = rgb("#1c2a70")
    for x in (0, 22):
        cv.r(x, 0, x + 5, H, sc)
        cv.r(x, 0, x + 1, H, lum(sc, 22))
    for y in range(8, H, 40):
        cv.r(0, y, 27, y + 3, sc)
        cv.line(0, y, 27, y + 40, lum(sc, -6), 2)
    grain(cv, 4, 2)
    cv.save("skyline")


def balcony():
    W, H = 432, 104
    cv = Cv(W, H)
    s2, s3, s1, s4 = rgb("#3f4e78"), rgb("#5f74a0"), rgb("#2b3656"), rgb("#9fb4d4")
    cv.r(0, 0, W - 1, 7, s3)
    cv.r(0, 0, W - 1, 1, s4)
    cv.r(0, 6, W - 1, 8, s1)
    for x in range(4, W, 48):
        cv.r(x, 8, x + 7, 62, s2)
        cv.r(x, 8, x + 1, 62, s3)
        cv.r(x + 6, 8, x + 7, 62, s1)
        cv.r(x - 2, 0, x + 9, 4, s4)
    cv.r(0, 32, W - 1, 35, s2)
    cv.r(0, 32, W - 1, 32, s3)
    # плита
    cv.r(0, 64, W - 1, 82, s2)
    cv.r(0, 64, W - 1, 66, s4)
    cv.r(0, 80, W - 1, 84, s1)
    for x in range(14, W, 36):
        cv.ell(x, 72, x + 5, 77, s4)
        cv.ell(x + 1, 73, x + 4, 76, lum(s2, -20))
    for x in range(32, W, 88):
        cv.poly([(x, 84), (x + 40, 84), (x + 6, 104), (x, 104)], s1)
        cv.line(x + 8, 86, x + 34, 86, s2, 2)
    grain(cv, 5, 4)
    cv.save("balcony")


def window(lit):
    W, H = 176, 160
    cv = Cv(W, H, rgb("#3f4e78") + (255,))
    cv.r(0, 0, W - 1, 3, rgb("#5f74a0"))
    cv.r(0, H - 5, W - 1, H - 1, rgb("#2b3656"))
    a = cv.a()
    for y in range(12, H - 12):
        t = (y - 12) / (H - 24)
        c = mix(rgb("#ffe0a0"), rgb("#d98a44"), t) if lit else mix(rgb("#1c2a60"), rgb("#101a40"), t)
        a[y, 12:W - 12, :3] = c
    cv.set(a)
    if lit:
        # мягкое свечение
        for k in range(10):
            cv.r(12 + k, 12 + k, W - 12 - k, 14 + k, mix(rgb("#fff0c0"), rgb("#ffe0a0"), k / 10) + (60,))
        cv.r(30, 118, 60, 148, rgb("#b0724a"))       # комод за окном
        cv.r(30, 118, 60, 122, rgb("#c98b5e"))
        cv.r(110, 106, 150, 148, rgb("#c08050"))
        cv.r(110, 106, 150, 110, rgb("#d99a66"))
    else:
        for k in range(10):
            cv.line(100 + k * 6, 20, 130 + k * 6, 60, (80, 100, 170, 40), 3)
        cv.r(30, 118, 60, 148, rgb("#16204a"))
        cv.r(110, 106, 150, 148, rgb("#141c44"))
    # переплёт
    cv.r(82, 12, 93, H - 12, rgb("#3f4e78"))
    cv.r(82, 12, 83, H - 12, rgb("#5f74a0"))
    cv.r(12, 76, W - 12, 87, rgb("#3f4e78"))
    cv.r(12, 76, W - 12, 77, rgb("#5f74a0"))
    cv.r(12, 12, W - 12, 15, rgb("#2b3656"))
    cv.r(12, 12, 15, H - 12, rgb("#2b3656"))
    grain(cv, 4, 6)
    cv.save("window_lit" if lit else "window_dark")


def window_sill():
    cv = Cv(224, 24)
    cv.r(0, 0, 223, 15, rgb("#5f74a0"))
    cv.r(0, 0, 223, 2, rgb("#9fb4d4"))
    cv.r(0, 16, 223, 23, rgb("#2b3656"))
    grain(cv, 5, 8)
    cv.save("window_sill")


def drainpipe():
    cv = Cv(24, 480)
    cv.r(4, 0, 19, 479, rgb("#3f4e78"))
    cv.r(4, 0, 7, 479, rgb("#6f84ad"))
    cv.r(16, 0, 19, 479, rgb("#2b3656"))
    for y in (60, 200, 340, 460):
        cv.r(0, y, 23, y + 10, rgb("#5f74a0"))
        cv.r(0, y, 23, y + 2, rgb("#9fb4d4"))
        cv.r(0, y + 9, 23, y + 10, rgb("#2b3656"))
    grain(cv, 4, 4)
    cv.save("drainpipe")


def garage_back():
    W, H = 496, 384
    cv = Cv(W, H)
    a = cv.a()
    for y in range(H):
        t = y / (H - 1)
        a[y, :, :3] = mix(rgb("#14224c"), rgb("#1d2a54"), t)
        a[y, :, 3] = 255
    cv.set(a)
    seam = rgb("#101a3c")
    for x in range(0, W, 62):
        cv.r(x, 0, x + 2, H, seam)
        cv.r(x + 3, 0, x + 3, H, rgb("#26366a"))
        for y in range(20, H, 52):
            cv.ell(x + 8, y, x + 12, y + 4, rgb("#2e3e74"))
    for y in (96, 220):
        cv.r(0, y, W, y + 2, seam)
        cv.r(0, y + 3, W, y + 3, rgb("#26366a"))
    # трубы вверху справа
    pc, ph, ps = rgb("#2b3656"), rgb("#5f74a0"), rgb("#1b2238")
    cv.r(320, 16, 448, 30, pc); cv.r(320, 16, 448, 19, ph); cv.r(320, 28, 448, 30, ps)
    cv.r(424, 16, 440, 88, pc); cv.r(424, 16, 427, 88, ph); cv.r(438, 16, 440, 88, ps)
    cv.r(336, 48, 400, 56, pc); cv.r(336, 48, 400, 49, ph)
    for fx, fy in ((320, 22), (392, 22), (432, 60), (432, 84)):
        cv.r(fx - 5, fy - 8, fx + 5, fy + 8, ph) if fx < 400 else cv.r(fx - 10, fy - 3, fx + 10, fy + 3, ph)
        for k in (-5, 5):
            cv.p(fx + k, fy, (230, 240, 255, 255))
    # полка
    cv.r(32, 84, 152, 94, rgb("#7a4f2e")); cv.r(32, 84, 152, 86, rgb("#a56d3c")); cv.r(32, 93, 152, 94, rgb("#33201a"))
    for bx, bw, bh, bc in ((40, 36, 44, "#2f5a78"), (88, 44, 30, "#3a6e70"), (118, 28, 20, "#4a6a88")):
        cv.r(bx, 84 - bh, bx + bw, 83, rgb(bc))
        cv.r(bx, 84 - bh, bx + bw, 84 - bh + 3, lum(rgb(bc), 40))
        cv.r(bx, 82, bx + bw, 83, lum(rgb(bc), -30))
        cv.r(bx + bw // 2 - 1, 84 - bh + 4, bx + bw // 2 + 1, 82, lum(rgb(bc), -26))
    # потёки и пыль
    rnd = random.Random(2)
    for _ in range(26):
        x = rnd.randint(0, W - 1); y = rnd.randint(0, 200); L = rnd.randint(14, 60)
        for k in range(L):
            cv.p(x, y + k, (8, 14, 36, 70))
    grain(cv, 4, 12)
    cv.save("garage_back")


def tools_wall():
    W, H = 136, 144
    cv = Cv(W, H)
    wd, wh = rgb("#7a4f2e"), rgb("#a56d3c")
    for i, x in enumerate((16, 44, 72, 100)):
        cv.r(x + 3, 26, x + 9, 120, wd); cv.r(x + 3, 26, x + 4, 120, wh)
        hc = rgb("#6f84ad")
        cv.r(x - 8, 24, x + 20, 44, hc)
        cv.r(x - 8, 24, x + 20, 27, rgb("#b8c8e8"))
        cv.r(x - 8, 41, x + 20, 44, rgb("#2b3656"))
        cv.line(x + 6, 6, x + 6, 22, rgb("#2b3656"), 3)
    cv.r(122, 8, 130, 136, rgb("#3f4e78")); cv.r(122, 8, 123, 136, rgb("#6f84ad"))
    cv.r(112, 8, 133, 18, rgb("#3f4e78"))
    cv.r(0, 0, 135, 5, rgb("#2b3656"))
    outline(cv, (10, 16, 38), 2)
    grain(cv, 5, 3)
    cv.save("tools_wall")


def furnace(frame):
    W, H = 96, 136
    cv = Cv(W, H)
    sc, sh, ss = rgb("#3f4e78"), rgb("#6f84ad"), rgb("#1f2a4c")
    cv.r(0, 36, W - 1, H - 1, sc)
    cv.r(8, 16, W - 9, 40, sc)
    cv.r(20, 0, W - 21, 18, sc)
    cv.r(0, 36, 3, H - 1, sh); cv.r(W - 4, 36, W - 1, H - 1, ss)
    cv.r(20, 0, 23, 18, sh)
    # кирпичная арка
    cv.poly([(14, H - 20), (14, 60), (24, 40), (W - 25, 40), (W - 15, 60), (W - 15, H - 20)], rgb("#6a2a30"))
    for ky in range(46, H - 22, 12):
        cv.line(15, ky, W - 16, ky, rgb("#3a1c28"), 1)
    # жерло
    cv.poly([(22, H - 24), (22, 64), (30, 50), (W - 31, 50), (W - 23, 64), (W - 23, H - 24)], rgb("#120a0c"))
    for y in range(52, H - 24):
        t = (y - 52) / (H - 76)
        c = mix(rgb("#8a2410"), rgb("#ffb030"), t ** 0.8)
        cv.r(26, y, W - 27, y, c)
    cv.poly([(26, H - 24), (W - 27, H - 24), (W - 27, H - 36), (26, H - 36)], rgb("#ffd060"))
    cv.r(36, H - 40, W - 37, H - 25, rgb("#fff0a0"))
    if frame:
        for fx, fh in ((32, 22), (48, 36), (62, 18)):
            cv.poly([(fx, H - 30), (fx + 6, H - 30 - fh), (fx + 12, H - 30)], rgb("#ffc94a"))
    else:
        for fx, fh in ((34, 30), (50, 20), (60, 34)):
            cv.poly([(fx, H - 30), (fx + 6, H - 30 - fh), (fx + 12, H - 30)], rgb("#ffc94a"))
    # угли
    rnd = random.Random(4 + frame)
    for _ in range(18):
        x = rnd.randint(28, W - 38); y = rnd.randint(H - 36, H - 26)
        cv.r(x, y, x + 5, y + 3, mix(rgb("#ff7a1e"), rgb("#3a1008"), rnd.random()))
    # колосник
    for gx in range(30, W - 30, 8):
        cv.r(gx, H - 26, gx + 2, H - 22, rgb("#1b2238"))
    # заклёпки
    for rx, ry in ((6, 46), (W - 8, 46), (6, 90), (W - 8, 90), (12, 22), (W - 13, 22)):
        cv.ell(rx - 2, ry - 2, rx + 2, ry + 2, sh)
    # дымоход
    cv.r(36, 0, W - 37, 6, sh)
    grain(cv, 4, 3 + frame)
    cv.save("furnace_%d" % frame)


def furnace_base():
    W, H = 88, 56
    cv = Cv(W, H)
    cv.r(0, 0, W - 1, H - 1, rgb("#2b3656"))
    cv.r(0, 0, W - 1, 6, rgb("#6f84ad"))
    cv.r(0, H - 5, W - 1, H - 1, rgb("#1b2238"))
    for x in range(20, W, 24):
        cv.r(x, 8, x + 1, H - 6, rgb("#1b2238"))
    cv.r(10, 22, 36, 44, rgb("#1f2a4c"))
    cv.r(54, 22, 80, 44, rgb("#1f2a4c"))
    grain(cv, 5, 7)
    cv.save("furnace_base")


def column():
    cv = Cv(24, 384)
    cv.r(0, 0, 23, 383, rgb("#3f4e78"))
    cv.r(0, 0, 5, 383, rgb("#6f84ad"))
    cv.r(19, 0, 23, 383, rgb("#1f2a4c"))
    cv.r(6, 0, 6, 383, rgb("#2b3656"))
    for y in range(18, 384, 46):
        cv.ell(8, y, 15, y + 7, rgb("#9fb4d4"))
        cv.ell(10, y + 2, 13, y + 5, rgb("#2b3656"))
    grain(cv, 5, 6)
    cv.save("column")


def beam():
    W, H = 688, 72
    cv = Cv(W, H)
    cv.r(0, 0, W - 1, 14, rgb("#6f84ad"))
    cv.r(0, 0, W - 1, 3, rgb("#b8c8e8"))
    cv.r(0, 15, W - 1, 52, rgb("#3f4e78"))
    cv.r(0, 53, W - 1, 62, rgb("#2b3656"))
    cv.r(0, 63, W - 1, 71, rgb("#1b2238"))
    for x in range(14, W, 40):
        cv.ell(x, 30, x + 7, 37, rgb("#9fb4d4"))
        cv.ell(x + 2, 32, x + 5, 35, rgb("#2b3656"))
    for x in range(0, W, 120):
        cv.r(x, 15, x + 3, 52, rgb("#2b3656"))
    grain(cv, 5, 8)
    cv.save("beam")


def brace(flip):
    W, H = 88, 64
    cv = Cv(W, H)
    for i in range(H):
        x = i * (W - 20) // H
        cv.r(x, i, x + 17, i, rgb("#5f74a0"))
        cv.r(x + 17, i, x + 20, i, rgb("#2b3656"))
    if flip:
        cv.im = cv.im.transpose(Image.FLIP_LEFT_RIGHT)
    grain(cv, 4, 2)
    cv.save("brace_%s" % ("r" if flip else "l"))


def lamp_hang():
    W, H = 144, 120
    cv = Cv(W, H)
    cv.r(68, 0, 75, 30, rgb("#2b3656"))
    cv.r(60, 26, 83, 40, rgb("#3f4e78"))
    # абажур
    for y in range(32, 92):
        t = (y - 32) / 59
        half = int(10 + 58 * t)
        c = mix(rgb("#6f9aa8"), rgb("#3a5664"), t * 0.8)
        cv.r(72 - half, y, 72 + half, y, c)
    for y in range(32, 92):
        t = (y - 32) / 59
        half = int(10 + 58 * t)
        cv.r(72 + half // 3, y, 72 + half, y, mix(rgb("#3a5664"), rgb("#2a4048"), t))
        cv.r(72 - half, y, 72 - half + 3, y, rgb("#9cc4cc"))
    cv.r(4, 88, 140, 95, rgb("#bcd8d8"))
    cv.r(4, 88, 140, 90, rgb("#e4ffff"))
    cv.r(10, 95, 134, 98, rgb("#2b3656"))
    cv.ell(34, 96, 110, 118, rgb("#d8fff0"))
    cv.ell(46, 98, 98, 118, rgb("#f6fff6"))
    cv.ell(56, 100, 88, 116, (255, 255, 255, 255))
    cv.line(58, 44, 40, 80, rgb("#a8d4dc"), 3)
    outline(cv, (10, 16, 38), 1)
    grain(cv, 4, 4)
    cv.save("lamp_hang")


def paper():
    W, H = 512, 600
    cv = Cv(W, H)
    rnd = np.random.RandomState(11)
    a = np.zeros((H, W, 4), dtype=np.int16)
    base = np.array([232, 211, 166])
    a[..., :3] = base
    a[..., 3] = 255
    fib = rnd.randint(-9, 10, size=(H, W // 8 + 1)).astype(np.int16)
    fib = np.kron(fib, np.ones((1, 8), dtype=np.int16))[:, :W]
    a[..., :3] += fib[..., None]
    cv.set(a)
    # складка и тень
    for dy in range(-6, 7):
        t = 1 - abs(dy) / 6
        cv.r(8, 300 + dy, W - 9, 300 + dy, (120, 90, 50, int(60 * t)))
    # линии чертежа
    for x in range(40, W - 30, 24):
        cv.r(x, 26, x + 2, 28, rgb("#a88c60"))
    for y in range(40, H - 20, 24):
        cv.r(30, y, 32, y + 2, rgb("#a88c60"))
        cv.r(W - 34, y, W - 32, y + 2, rgb("#a88c60"))
    # рваный край: подрезаем альфу
    ar = np.array(cv.im)
    r2 = random.Random(5)
    for x in range(W):
        d = r2.randint(2, 9)
        ar[:d, x, 3] = 0
        d = r2.randint(2, 9)
        ar[H - d:, x, 3] = 0
    for y in range(H):
        d = r2.randint(2, 9)
        ar[y, :d, 3] = 0
        d = r2.randint(2, 9)
        ar[y, W - d:, 3] = 0
    cv.im = Image.fromarray(ar)
    cv.d = ImageDraw.Draw(cv.im)
    outline(cv, (106, 74, 48), 3)
    cv.save("paper")


# ---------------------------------------------------------------- прочие
def workpiece():
    W, H = 104, 22
    cv = Cv(W, H)
    for x in range(W):
        for y in range(H):
            pass
    cv.poly([(4, 6), (W - 6, 4), (W - 2, 11), (W - 6, 18), (4, 17), (0, 11)], rgb("#ff8a1e"))
    cv.r(6, 6, W - 8, 9, rgb("#ffc94a"))
    cv.r(14, 9, W - 16, 12, rgb("#fff1a8"))
    cv.r(6, 15, W - 8, 17, rgb("#d9481a"))
    grain(cv, 8, 2)
    cv.save("workpiece")


def tongs():
    cv = Cv(150, 36)
    cv.line(0, 22, 110, 14, rgb("#3a4468"), 6)
    cv.line(0, 26, 110, 18, rgb("#58648c"), 3)
    cv.line(100, 10, 128, 12, rgb("#3a4468"), 5)
    cv.line(100, 20, 128, 20, rgb("#3a4468"), 5)
    outline(cv, (10, 16, 38), 1)
    cv.save("tongs")


def gauge_frame():
    cv = Cv(44, 140)
    cv.r(4, 0, 39, 139, rgb("#cfe8e0"))
    cv.r(9, 5, 34, 134, rgb("#141b3c"))
    cv.r(0, 8, 3, 130, rgb("#cfe8e0"))
    cv.r(40, 8, 43, 130, rgb("#cfe8e0"))
    cv.r(12, 8, 14, 132, rgb("#1d2650"))
    for y in range(14, 130, 22):
        cv.r(30, y, 34, y + 1, rgb("#9fb4d4"))
    grain(cv, 3, 2)
    cv.save("gauge_frame")


# новые детали заказов (подковы, скобы, прутья, топор)
def part_horseshoe():
    cv = Cv(64, 64)
    cv.d.arc([6, 6, 58, 70], 200, 340, fill=rgb("#7a88b0") + (255,), width=0)
    cv.ell(6, 6, 57, 57, rgb("#7a88b0"))
    cv.ell(18, 14, 45, 60, (0, 0, 0, 0))
    cv.r(0, 40, 63, 63, (0, 0, 0, 0))
    cv.r(6, 38, 17, 52, rgb("#7a88b0"))
    cv.r(46, 38, 57, 52, rgb("#7a88b0"))
    for x, y in ((12, 22), (51, 22), (9, 38), (54, 38)):
        cv.ell(x - 2, y - 2, x + 2, y + 2, rgb("#1b2238"))
    outline(cv, (10, 16, 38), 2)
    grain(cv, 6, 3)
    bevel(cv, 26, 30, 2)
    cv.save("part_horseshoe")


def part_bracket():
    cv = Cv(56, 64)
    cv.r(4, 4, 52, 16, rgb("#58648c"))
    cv.r(4, 4, 52, 6, rgb("#b0c0e0"))
    cv.r(4, 4, 16, 60, rgb("#58648c"))
    cv.r(4, 4, 6, 60, rgb("#b0c0e0"))
    cv.r(40, 4, 52, 60, rgb("#58648c"))
    for x, y in ((10, 10), (46, 10), (10, 52), (46, 52)):
        cv.ell(x - 2, y - 2, x + 2, y + 2, rgb("#1b2238"))
    outline(cv, (10, 16, 38), 2)
    grain(cv, 6, 3)
    bevel(cv, 26, 30, 2)
    cv.save("part_bracket")


def part_bar():
    cv = Cv(96, 24)
    cv.r(2, 6, 93, 17, rgb("#7a88b0"))
    cv.r(2, 6, 93, 8, rgb("#b0c0e0"))
    cv.r(2, 15, 93, 17, rgb("#3f4a70"))
    for x in (14, 46, 78):
        cv.r(x, 2, x + 6, 21, rgb("#58648c"))
    outline(cv, (10, 16, 38), 2)
    grain(cv, 6, 3)
    cv.save("part_bar")


def part_axe():
    cv = Cv(88, 68)
    cv.r(8, 28, 78, 36, rgb("#a56d3c"))
    cv.r(8, 28, 78, 30, rgb("#c98b4e"))
    cv.poly([(50, 6), (80, 14), (84, 62), (70, 52), (52, 40), (50, 24)], rgb("#8a9ac0"))
    cv.poly([(50, 6), (58, 8), (60, 42), (50, 40)], rgb("#c8d8f0"))
    cv.ell(52, 30, 60, 40, rgb("#d9a840"))
    outline(cv, (10, 16, 38), 2)
    grain(cv, 6, 3)
    cv.save("part_axe")


def sketch_extra():
    # эскизы на бумаге для новых изделий — тем же приёмом, что и старые
    for name, fn in (("horseshoe", part_horseshoe), ("bracket", part_bracket), ("bar", part_bar), ("axe", part_axe)):
        src = Image.open(os.path.join(OUT, "part_%s.png" % name)).convert("RGBA")
        k = 2 if name != "bar" else 2
        src.resize((src.width * k, src.height * k), Image.NEAREST).save(os.path.join(OUT, "sketch_%s.png" % name))


def main():
    brick_tile(); floor_tile(); wood_tile(); skyline(); balcony(); window(True); window(False)
    window_sill(); drainpipe(); garage_back(); tools_wall(); furnace(0); furnace(1); furnace_base()
    column(); beam(); brace(False); brace(True); lamp_hang(); paper(); workpiece(); tongs(); gauge_frame()
    part_horseshoe(); part_bracket(); part_bar(); part_axe(); sketch_extra()
    # мелочь из старых спрайтов — через Scale2x ×2 + зерно + фаски
    for n in ("mailbox", "crates", "plant_box", "plant_pot", "plant_hang", "part_hinge", "part_handle", "part_hook",
              "inkwell", "mug", "shelf_boxes", "sofa", "table", "rug", "pic_frame", "room_window", "floor_plant",
              "room_lamp", "coin", "envelope", "envelope_ui", "red_dot", "quill", "swoosh"):
        detail_up(n, grain_amp=6, out_name=n)
    for n in ("sketch_hinge", "sketch_handle", "sketch_hooks"):
        detail_up(n, grain_amp=5, out_name=n)
    print("ok мир")


if __name__ == "__main__":
    sys.exit(main())
