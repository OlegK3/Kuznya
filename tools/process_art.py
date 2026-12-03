#!/usr/bin/env python3
"""Подготовка присланной графики (art_src/) к игровому миру 720 px.

Что делает:
  * масштабирует PNG до размера в мире (LANCZOS) и возвращает жёсткие ступенчатые края
    (альфа по порогу), чтобы картинка не выглядела сглаженной;
  * ставит общую опору: у собаки — линия лап, у предметов — основание;
  * для молота считает точки хвата и удара; для наковальни — рабочую точку;
  * режет кузнеца: тело без молотовой руки (дыра закрашена) + отдельная рука с точкой кулака;
  * пишет scripts/art_meta.gd — числа, по которым игра выставляет позы.

Запуск:  python3 -I tools/process_art.py
"""
import json
import math
import os
import sys

import numpy as np
from PIL import Image

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
SRC = os.path.join(ROOT, "art_src")
OUT = os.path.join(ROOT, "art")
os.makedirs(OUT, exist_ok=True)

# масштабы «исходник -> мир» (мир: сцена 720 px шириной)
SC = dict(hammer=0.50, anvil=0.67, smith=1.0, dog=0.45, bed=0.50, bowl=0.26, bag=0.34, treat=0.30,
          lamp=0.58, plant=0.80, win_lamp=0.24, win_plant=0.34)

meta = {}


def load(name):
    return Image.open(os.path.join(SRC, name + ".png")).convert("RGBA")


def crisp(im, alpha_thr=120):
    a = np.array(im)
    a[:, :, 3] = np.where(a[:, :, 3] >= alpha_thr, 255, 0)
    a[a[:, :, 3] == 0] = 0
    return Image.fromarray(a)


def scaled(im, s):
    if abs(s - 1.0) < 1e-6:
        return crisp(im)
    w, h = max(1, round(im.width * s)), max(1, round(im.height * s))
    return crisp(im.resize((w, h), Image.LANCZOS))


def trim(im):
    bb = im.getbbox()
    return im.crop(bb), bb


def save(im, name):
    im.save(os.path.join(OUT, name + ".png"))


# ---------------------------------------------------------------- молоты
def hammer_geometry(im):
    a = np.array(im)[:, :, 3] > 40
    ys, xs = np.nonzero(a)
    yb = ys.max()
    B = np.array([xs[ys >= yb - 3].mean(), yb])
    ytop = ys.min()
    m = ys < ytop + 0.42 * (yb - ytop)
    H = np.array([xs[m].mean(), ys[m].mean()])
    d = H - B
    L = np.linalg.norm(d)
    d /= L
    n = np.array([-d[1], d[0]])
    if n[0] < 0:
        n = -n
    P = np.stack([xs - B[0], ys - B[1]], 1)
    along = P @ d
    hm = along > 0.60 * L
    perp = (P[hm] - np.outer(along[hm], d)) @ n
    fm = hm.copy()
    fm[hm] = perp > perp.max() - 5
    F = np.array([xs[fm].mean(), ys[fm].mean()])
    G = B + d * 0.20 * L
    return B, H, F, G, math.degrees(math.atan2(d[1], d[0])), L


def do_hammers():
    for i in range(1, 5):
        im = load("hammer_%d" % i)
        B, H, F, G, ang, L = hammer_geometry(im)
        s = SC["hammer"]
        out = scaled(im, s)
        save(out, "hammer_t%d" % i)
        meta["hammer_t%d" % i] = dict(size=[out.width, out.height], grip=(G * s).tolist(), face=(F * s).tolist(),
                                      butt=(B * s).tolist(), ang=ang)
        # крупный вариант для карточки мастерской — исходник без потерь
        save(im, "hammer_big_t%d" % i)


# ---------------------------------------------------------------- наковальни
def do_anvils():
    for i in range(1, 5):
        im = load("anvil_%d" % i)
        a = np.array(im)[:, :, 3] > 40
        ys, xs = np.nonzero(a)
        y0 = ys.min()
        row = np.nonzero(a[y0 + 16])[0]
        W = np.array([(row.min() + row.max()) / 2.0, y0 + 16])
        s = SC["anvil"]
        out = scaled(im, s)
        bb = out.getbbox()
        save(out, "anvil_t%d" % i)
        meta["anvil_t%d" % i] = dict(size=[out.width, out.height], work=(W * s).tolist(), bottom=bb[3])
        save(im, "anvil_big_t%d" % i)


# ---------------------------------------------------------------- кузнец
ARM_LEFT = [(96, 126), (112, 134), (130, 138), (150, 139), (170, 141), (190, 143), (215, 143), (240, 143)]
ARM_TOP = 94
PIVOT = (150.0, 102.0)


ARM_BOTTOM = 220
TIER_DX = {1: 0, 2: 5, 3: 8, 4: 9}   # у фартуков 2–4 пояс/шестерня выходят правее


def arm_left_edge(y, tier=1):
    pts = ARM_LEFT
    if y >= 130:
        return arm_left_edge_base(y) + TIER_DX[tier]
    return arm_left_edge_base(y)


def arm_left_edge_base(y):
    pts = ARM_LEFT
    if y <= pts[0][0]:
        return pts[0][1]
    for (y0, x0), (y1, x1) in zip(pts, pts[1:]):
        if y0 <= y <= y1:
            return x0 + (x1 - x0) * (y - y0) / (y1 - y0)
    return pts[-1][1]


def do_smiths():
    for i in range(1, 5):
        im = load("smith_%d" % i)
        a = np.array(im)
        h, w = a.shape[:2]
        arm = np.zeros_like(a)
        body = a.copy()
        for y in range(ARM_TOP, ARM_BOTTOM):
            xl = int(round(arm_left_edge(y, i)))
            for x in range(xl, w):
                if a[y, x, 3] > 0:
                    arm[y, x] = a[y, x]
        # тело: убираем руку и закрываем дыру цветом соседних пикселей слева
        for y in range(ARM_TOP, ARM_BOTTOM):
            xl = int(round(arm_left_edge(y, i)))
            donor = None
            for x in range(xl - 1, xl - 12, -1):
                if body[y, x, 3] > 0:
                    donor = body[y, x].copy()
                    break
            body[y, xl:] = 0
            if donor is not None and y > 130:
                for x in range(xl, xl + 2):
                    body[y, x] = donor
        # плечевая «шапка»: рукав выше линии разреза остаётся на теле
        # (arm содержит пересечение от ARM_TOP, поэтому шов закрыт)
        bodyim = Image.fromarray(body)
        armim = Image.fromarray(arm)
        # обрезаем руку по её bbox, запоминаем смещение
        bb = armim.getbbox()
        arm_c = armim.crop(bb)
        fist_mask = np.array(arm_c)[:, :, 3] > 0
        ys, xs = np.nonzero(fist_mask)
        sel = ys > (190 - bb[1])
        fist = np.array([xs[sel].mean() + bb[0], ys[sel].mean() + bb[1]])
        save(bodyim, "smith_body_t%d" % i)
        save(arm_c, "smith_arm_t%d" % i)
        save(load("smith_%d" % i), "smith_big_t%d" % i)
        meta["smith_t%d" % i] = dict(size=[w, h], arm_offset=[bb[0], bb[1]], arm_size=[arm_c.width, arm_c.height],
                                     pivot=list(PIVOT), fist=fist.tolist(),
                                     rest_angle=math.degrees(math.atan2(fist[1] - PIVOT[1], fist[0] - PIVOT[0])),
                                     arm_len=float(np.linalg.norm(fist - np.array(PIVOT))))


# ---------------------------------------------------------------- собака, миска, лежанки
def bottom_anchor(im):
    a = np.array(im)[:, :, 3] > 40
    ys, xs = np.nonzero(a)
    yb = ys.max()
    sel = ys >= yb - max(6, int(0.06 * (yb - ys.min())))
    return float(xs[sel].mean()), float(yb)


def do_dog_and_home():
    s = SC["dog"]
    for pose in ("idle", "hungry", "bark", "leave"):
        im = load("dog_" + pose)
        out = scaled(im, s)
        ax, ay = bottom_anchor(out)
        save(out, "dog_%s" % pose)
        meta["dog_%s" % pose] = dict(size=[out.width, out.height], anchor=[ax, ay])
        # зеркальная копия — пёс смотрит вправо (уходит вправо)
        flip = out.transpose(Image.FLIP_LEFT_RIGHT)
        save(flip, "dog_%s_r" % pose)
        meta["dog_%s_r" % pose] = dict(size=[out.width, out.height], anchor=[out.width - ax, ay])
    for i in range(1, 5):
        out = scaled(load("dog_bed_%d" % i), SC["bed"])
        ax, ay = bottom_anchor(out)
        save(out, "bed_t%d" % i)
        meta["bed_t%d" % i] = dict(size=[out.width, out.height], anchor=[out.width / 2.0, ay])
    for n, k in (("bowl_empty", "bowl"), ("bowl_full", "bowl"), ("food_bag", "bag"), ("treat", "treat")):
        out = scaled(load(n), SC[k])
        ax, ay = bottom_anchor(out)
        save(out, n)
        meta[n] = dict(size=[out.width, out.height], anchor=[out.width / 2.0, ay])
    save(load("bowl_full"), "bowl_full_big")
    save(load("food_bag"), "food_bag_big")
    for i in range(1, 5):
        out = scaled(load("lamp_%d" % i), SC["lamp"])
        ax, ay = bottom_anchor(out)
        save(out, "lamp_t%d" % i)
        meta["lamp_t%d" % i] = dict(size=[out.width, out.height], anchor=[ax, ay])
        save(load("lamp_%d" % i), "lamp_big_t%d" % i)
        # в окно кузни — маленькие версии
        w = scaled(load("lamp_%d" % i), SC["win_lamp"])
        save(w, "win_lamp_t%d" % i)
        meta["win_lamp_t%d" % i] = dict(size=[w.width, w.height])
        out = scaled(load("plant_%d" % i), SC["plant"])
        ax, ay = bottom_anchor(out)
        save(out, "plant_t%d" % i)
        meta["plant_t%d" % i] = dict(size=[out.width, out.height], anchor=[ax, ay])
        save(load("plant_%d" % i), "plant_big_t%d" % i)
        w = scaled(load("plant_%d" % i), SC["win_plant"])
        save(w, "win_plant_t%d" % i)
        meta["win_plant_t%d" % i] = dict(size=[w.width, w.height])
    for i in range(1, 5):
        save(load("dog_bed_%d" % i), "bed_big_t%d" % i)


def gd_value(v):
    if isinstance(v, dict):
        return "{" + ", ".join('"%s": %s' % (k, gd_value(x)) for k, x in v.items()) + "}"
    if isinstance(v, (list, tuple)):
        if len(v) == 2 and all(isinstance(x, (int, float)) for x in v):
            return "Vector2(%.2f, %.2f)" % (v[0], v[1])
        return "[" + ", ".join(gd_value(x) for x in v) + "]"
    if isinstance(v, float):
        return "%.3f" % v
    return str(v)


def write_meta():
    lines = ["# Сгенерировано tools/process_art.py — не править руками.",
             "class_name ArtMeta", "extends RefCounted", "", "const SC := " + gd_value(SC), "",
             "const M := {"]
    for k, v in meta.items():
        lines.append('\t"%s": %s,' % (k, gd_value(v)))
    lines.append("}")
    with open(os.path.join(ROOT, "scripts", "art_meta.gd"), "w") as f:
        f.write("\n".join(lines) + "\n")


def main():
    do_hammers()
    do_anvils()
    do_smiths()
    do_dog_and_home()
    write_meta()
    print("ok:", len(meta), "записей метаданных")


if __name__ == "__main__":
    sys.exit(main())
