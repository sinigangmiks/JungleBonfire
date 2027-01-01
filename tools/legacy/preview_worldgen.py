"""Living Realms v15.1.0 — Faithful offline preview of WorldGen.gd (6 fantasy-atlas archetypes).

Matches the exact smooth circular/metaball continent lobes, circular ring atoll,
rounded crescent bays, barrier islets, gentle organic warp, 1-3 tile cove beaches,
stepped bathymetry rings, craggy snow-capped mountain ridge spines, and cohesive
biome provinces implemented in src/world/WorldGen.gd.

Output: C:/Users/Neian/.gemini/antigravity/brain/edd88e4d-ded9-4352-b6ec-a94d22875cc8/v15_1_worlds_preview.png
"""
import math
import os
import random
import numpy as np
from PIL import Image, ImageDraw, ImageFont

OUT_PATH = r"C:\Users\Neian\.gemini\antigravity\brain\edd88e4d-ded9-4352-b6ec-a94d22875cc8\v15_1_worlds_preview.png"

# Biome IDs matching RealmWorldGen.Biome
DEEP_OCEAN = 0
SHALLOW_WATER = 1
RIVER = 2
SAND_BEACH = 3
GRASSLAND = 4
RAINFOREST = 5
DESERT = 6
HIGHLAND = 7
MOUNTAIN = 8
SNOW_PEAK = 9
ASH_SWAMP = 10
BLIGHT = 11
VOLCANO_LAVA = 12
VOLCANIC_ASH = 13
TUNDRA = 14
SAVANNA = 15
BADLANDS = 16
BLOSSOM_GROVE = 17
OASIS = 18

ARCH_NAMES = [
    "Pangaea Bay",
    "Twin Continents",
    "Archipelago",
    "Ring Atoll",
    "Fractured Plates",
    "Heartland Isles",
]


def _hash2(ix: np.ndarray, iy: np.ndarray, seed: int) -> np.ndarray:
    n = (ix.astype(np.int64) * 374761393 + iy.astype(np.int64) * 668265263 + seed * 1442695041) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    n = n ^ (n >> 16)
    return (n.astype(np.float32) / 2147483648.0) - 1.0


def value_noise(x: np.ndarray, y: np.ndarray, freq: float, seed: int, octaves: int = 1) -> np.ndarray:
    total = np.zeros_like(x, dtype=np.float32)
    amp = 1.0
    norm = 0.0
    f = freq
    for o in range(octaves):
        sx = x * f
        sy = y * f
        ix = np.floor(sx).astype(np.int32)
        iy = np.floor(sy).astype(np.int32)
        fx = sx - ix
        fy = sy - iy
        ux = fx * fx * (3.0 - 2.0 * fx)
        uy = fy * fy * (3.0 - 2.0 * fy)
        v00 = _hash2(ix, iy, seed + o * 1013)
        v10 = _hash2(ix + 1, iy, seed + o * 1013)
        v01 = _hash2(ix, iy + 1, seed + o * 1013)
        v11 = _hash2(ix + 1, iy + 1, seed + o * 1013)
        a = v00 + (v10 - v00) * ux
        b = v01 + (v11 - v01) * ux
        total += (a + (b - a) * uy) * amp
        norm += amp
        amp *= 0.5
        f *= 2.03
    return total / max(norm, 1e-6)


def lerp3(a, b, t):
    t = np.clip(t, 0.0, 1.0)[..., None]
    return np.array(a, dtype=np.float32) * (1.0 - t) + np.array(b, dtype=np.float32) * t


def build_atlas_geometry(arch_id: int, rng: random.Random):
    """Deterministic circular/metaball lobes, rounded bay carves, and mountain ridge spines."""
    lobes = []
    carves = []
    ridges = []

    if arch_id == 0:
        # Pangaea Bay: sweeping grand C-shaped supercontinent enclosing a rounded inland bay + 3 islets
        bay_ang = rng.uniform(0.0, math.tau)
        for i in range(7):
            ang = bay_ang + 0.58 + (float(i) / 6.0) * (math.tau - 1.16)
            rr = rng.uniform(0.40, 0.50)
            rad = rng.uniform(0.48, 0.58)
            lobes.append((math.cos(ang) * rr, math.sin(ang) * rr, rad, 0.94))
        lobes.append((math.cos(bay_ang + math.pi) * 0.24, math.sin(bay_ang + math.pi) * 0.24, 0.56, 0.95))
        # Crisp rounded inland bay opening cleanly to the sea
        carves.append((math.cos(bay_ang) * 0.22, math.sin(bay_ang) * 0.22, 0.36, 0.95))
        carves.append((math.cos(bay_ang) * 0.52, math.sin(bay_ang) * 0.52, 0.36, 0.95))
        carves.append((math.cos(bay_ang) * 0.80, math.sin(bay_ang) * 0.80, 0.38, 0.95))
        for k in range(3):
            ia = bay_ang + (0.0 if k == 0 else (1.22 if k == 1 else -1.22)) + rng.uniform(-0.18, 0.18)
            idist = rng.uniform(0.70, 0.82)
            lobes.append((math.cos(ia) * idist, math.sin(ia) * idist, rng.uniform(0.20, 0.27), 0.82))
        ra0 = bay_ang + 1.28
        ra1 = bay_ang + 3.15
        ra2 = bay_ang + 4.98
        ridges.append((math.cos(ra0) * 0.46, math.sin(ra0) * 0.46, math.cos(ra1) * 0.52, math.sin(ra1) * 0.52, 0.145, 0.48))
        ridges.append((math.cos(ra1) * 0.52, math.sin(ra1) * 0.52, math.cos(ra2) * 0.45, math.sin(ra2) * 0.45, 0.135, 0.44))

    elif arch_id == 1:
        # Twin Continents: two vast rounded realms separated by a clean sweeping ocean strait
        for side in (-1.0, 1.0):
            cx_s = side * rng.uniform(0.47, 0.53)
            lobes.append((cx_s, -0.32 + rng.uniform(-0.05, 0.05), rng.uniform(0.51, 0.58), 0.94))
            lobes.append((cx_s + side * 0.04, 0.24 + rng.uniform(-0.05, 0.05), rng.uniform(0.49, 0.56), 0.94))
            lobes.append((cx_s - side * 0.04, -0.04 + rng.uniform(-0.05, 0.05), rng.uniform(0.44, 0.50), 0.90))
            ridges.append((cx_s + side * 0.06, -0.44, cx_s - side * 0.05, 0.05, 0.135, 0.48))
            ridges.append((cx_s - side * 0.05, 0.05, cx_s + side * 0.08, 0.40, 0.125, 0.42))
        lobes.append((rng.uniform(-0.04, 0.04), rng.uniform(-0.16, 0.16), rng.uniform(0.21, 0.26), 0.84))
        lobes.append((rng.uniform(-0.10, 0.10), rng.uniform(0.48, 0.58), rng.uniform(0.18, 0.23), 0.78))
        carves.append((0.0, -0.60, 0.30, 0.88))
        carves.append((0.0, 0.66, 0.28, 0.84))

    elif arch_id == 2:
        # Archipelago: 10 crisp well-spaced circular/rounded islands filling turquoise seas
        placed = []
        specs = [
            (0.49, 0.96), (0.45, 0.95), (0.39, 0.92), (0.36, 0.90),
            (0.32, 0.88), (0.29, 0.86), (0.27, 0.84), (0.25, 0.84),
            (0.22, 0.82), (0.20, 0.80),
        ]
        for idx_i, (rad, wt) in enumerate(specs):
            for _att in range(80):
                if idx_i < 2:
                    ang = idx_i * math.pi + rng.uniform(-0.45, 0.45)
                    d = rng.uniform(0.38, 0.50)
                else:
                    ang = (float(idx_i - 2) / 8.0) * math.tau + rng.uniform(-0.30, 0.30)
                    d = rng.uniform(0.18, 0.78)
                px, py = math.cos(ang) * d, math.sin(ang) * d
                if all(math.hypot(px - qx, py - qy) >= (rad + qr) * 0.72 for qx, qy, qr in placed):
                    placed.append((px, py, rad))
                    lobes.append((px, py, rad, wt))
                    if idx_i < 5:
                        ra = rng.uniform(0.0, math.tau)
                        rl = rad * 0.48
                        ridges.append((px - math.cos(ra) * rl, py - math.sin(ra) * rl, px + math.cos(ra) * rl, py + math.sin(ra) * rl, 0.115, 0.45))
                    break
        for qx, qy, qr in placed[:2]:
            ba = rng.uniform(0.0, math.tau)
            lobes.append((qx + math.cos(ba + 1.9) * qr * 0.48, qy + math.sin(ba + 1.9) * qr * 0.48, qr * 0.70, 0.82))
            carves.append((qx + math.cos(ba) * qr * 0.86, qy + math.sin(ba) * qr * 0.86, qr * 0.48, 0.65))

    elif arch_id == 3:
        # Ring Atoll: iconic circular ring + central citadel isle + 3 OPEN ocean breach channels
        for k in range(5):
            oa = (float(k) / 5.0) * math.tau + rng.uniform(0.20, 0.50)
            od = rng.uniform(0.80, 0.88)
            lobes.append((math.cos(oa) * od, math.sin(oa) * od, rng.uniform(0.15, 0.20), 0.78))
        for b_i in range(3):
            ba = (float(b_i) / 3.0) * math.tau + rng.uniform(-0.22, 0.22)
            # Pair inner + outer carve circles along radial ray so straits open cleanly to the ocean!
            carves.append((math.cos(ba) * 0.54, math.sin(ba) * 0.54, 0.19, 1.05))
            carves.append((math.cos(ba) * 0.78, math.sin(ba) * 0.78, 0.22, 1.05))
        for r_i in range(3):
            ra = (float(r_i) / 3.0) * math.tau + 1.05
            ridges.append((math.cos(ra - 0.36) * 0.60, math.sin(ra - 0.36) * 0.60, math.cos(ra + 0.36) * 0.60, math.sin(ra + 0.36) * 0.60, 0.11, 0.44))

    elif arch_id == 4:
        # Fractured Plates: 4 bold rounded quadrant continents + central crossroads isle
        quads = [(-0.46, -0.42), (0.48, -0.40), (-0.42, 0.46), (0.45, 0.43)]
        for qx, qy in quads:
            jx = qx + rng.uniform(-0.04, 0.04)
            jy = qy + rng.uniform(-0.04, 0.04)
            rad = rng.uniform(0.46, 0.53)
            lobes.append((jx, jy, rad, 0.94))
            la = rng.uniform(0.0, math.tau)
            lobes.append((jx + math.cos(la) * 0.22, jy + math.sin(la) * 0.22, rad * 0.74, 0.84))
            ra = la + math.pi * 0.45
            ridges.append((jx - math.cos(ra) * 0.26, jy - math.sin(ra) * 0.26, jx + math.cos(ra) * 0.26, jy + math.sin(ra) * 0.26, 0.130, 0.46))
        lobes.append((rng.uniform(-0.05, 0.05), rng.uniform(-0.05, 0.05), 0.26, 0.86))

    else:
        # Heartland Isles: grand rounded heartland continent + graceful crescent chain of 6 circular barrier islets
        lobes.append((0.0, 0.0, 0.68, 0.98))
        for i in range(5):
            ang = (float(i) / 5.0) * math.tau + rng.uniform(-0.22, 0.22)
            lobes.append((math.cos(ang) * 0.36, math.sin(ang) * 0.36, rng.uniform(0.42, 0.49), 0.88))
        cb = rng.uniform(0.0, math.tau)
        carves.append((math.cos(cb) * 0.56, math.sin(cb) * 0.56, 0.28, 0.82))
        arc0 = cb - 1.55
        for k in range(6):
            ka = arc0 + float(k) * 0.62 + rng.uniform(-0.08, 0.08)
            kd = rng.uniform(0.79, 0.86)
            lobes.append((math.cos(ka) * kd, math.sin(ka) * kd, rng.uniform(0.20, 0.25), 0.86))
        sa = cb + math.pi * 0.72
        ridges.append((math.cos(sa) * 0.38, math.sin(sa) * 0.38, -math.cos(sa + 0.45) * 0.36, -math.sin(sa + 0.45) * 0.36, 0.145, 0.50))
        ridges.append((math.cos(sa + 1.45) * 0.10, math.sin(sa + 1.45) * 0.10, math.cos(sa + 1.75) * 0.44, math.sin(sa + 1.75) * 0.44, 0.125, 0.42))

    return lobes, carves, ridges


def seg_dist(px, py, ax, ay, bx, by):
    abx = bx - ax
    aby = by - ay
    l2 = abx * abx + aby * aby + 1e-8
    t = np.clip(((px - ax) * abx + (py - ay) * aby) / l2, 0.0, 1.0)
    return np.hypot(px - (ax + abx * t), py - (ay + aby * t)), t


def generate_preview(sz: int, world_seed: int, arch_id: int):
    rng = random.Random(world_seed)
    scale = 768.0 / float(sz)

    yy, xx = np.mgrid[0:sz, 0:sz].astype(np.float32)
    fx = xx * scale
    fy = yy * scale
    half = 384.0
    dx0 = (fx - half) / half
    dy0 = (fy - half) / half

    rot_ang = rng.random() * math.tau
    cr, sr = math.cos(rot_ang), math.sin(rot_ang)
    dx_r = dx0 * cr - dy0 * sr
    dy_r = dx0 * sr + dy0 * cr

    lat_ang = rng.uniform(-0.52, 0.52)
    if rng.random() < 0.25:
        lat_ang = rng.random() * math.tau
    lc, ls = math.cos(lat_ang), math.sin(lat_ang)
    moist_bias = rng.uniform(-0.05, 0.05)
    ring_phase = rng.uniform(0.0, math.tau)

    lobes, carves, ridges = build_atlas_geometry(arch_id, rng)

    # Gentle organic warp: smooth curved fantasy-atlas headlands & coves (zero jagged static!)
    w1x = value_noise(fx + 380.0, fy - 260.0, 0.0028, world_seed + 511, 2)
    w1y = value_noise(fx - 290.0, fy + 440.0, 0.0028, world_seed + 1777, 2)
    w2x = value_noise(fx + w1x * 95.0 + 720.0, fy + w1y * 95.0 - 380.0, 0.0058, world_seed + 991, 2)
    w2y = value_noise(fx + w1x * 95.0 - 540.0, fy + w1y * 95.0 + 310.0, 0.0058, world_seed + 3301, 2)
    w3 = value_noise(fx + 140.0, fy - 90.0, 0.0115, world_seed + 6143, 1)

    dx = dx_r + w1x * 0.115 + w2x * 0.052 + w3 * 0.018
    dy = dy_r + w1y * 0.115 + w2y * 0.052 - w3 * 0.018
    dist = np.hypot(dx, dy)

    # Broad smooth-plateau metaball field so continents fill ~42-56% cleanly w/ stepped shelves
    land_f = np.zeros_like(dx, dtype=np.float32)
    if arch_id == 3:
        ang_d = np.arctan2(dy, dx)
        ring_r = 0.60 + np.sin(ang_d * 3.0 + ring_phase) * 0.032
        ring_d = np.abs(dist - ring_r)
        ring_t = np.clip(1.0 - (ring_d / 0.26) ** 2, 0.0, 1.0)
        land_f = np.maximum(land_f, ring_t * (3.0 - 2.0 * ring_t) * 0.86)
        ctr_t = np.clip(1.0 - (dist / 0.36) ** 2, 0.0, 1.0)
        land_f = np.maximum(land_f, ctr_t * (3.0 - 2.0 * ctr_t) * 0.90)

    for cx, cy, rad, wt in lobes:
        ld = np.hypot(dx - cx, dy - cy)
        lt = np.clip(1.0 - (ld / rad) ** 2, 0.0, 1.0)
        c_val = lt * lt * (3.0 - 2.0 * lt) * wt
        land_f = np.maximum(land_f, c_val) + np.minimum(land_f, c_val) * 0.18

    for cx, cy, rad, wt in carves:
        cd_l = np.hypot(dx - cx, dy - cy)
        ct = np.clip(1.0 - (cd_l / rad) ** 2, 0.0, 1.0)
        land_f -= ct * ct * (3.0 - 2.0 * ct) * wt

    gentle_h = value_noise(fx + w1x * 45.0, fy + w1y * 45.0, 0.0052, world_seed, 4) * 0.5 + 0.5
    e = 0.09 + np.clip(land_f, 0.0, 1.15) * 0.48 + (gentle_h - 0.5) * 0.17

    # Soft outer ocean frame (keeps continents framed cleanly inside the map)
    frame_d = np.maximum(np.maximum(np.abs(dx0), np.abs(dy0)), dist * 0.86)
    et = np.clip((frame_d - 0.89) / 0.11, 0.0, 1.0)
    e -= et * et * 0.32

    # Craggy organic mountain ridge spines (warped + serrated multi-octave peaks + passes)
    r_wx = dx + w1x * 0.075 + w2x * 0.055
    r_wy = dy + w1y * 0.075 + w2y * 0.055
    ridge_n1 = 1.0 - np.abs(value_noise(fx + w1x * 48.0, fy + w1y * 48.0, 0.0135, world_seed + 3109, 3))
    ridge_n2 = value_noise(fx - 310.0, fy + 270.0, 0.0185, world_seed + 7001, 2) * 0.5 + 0.5
    ridge_add = np.zeros_like(e)
    for ax, ay, bx, by, rw, rh in ridges:
        rd, rt_seg = seg_dist(r_wx, r_wy, ax, ay, bx, by)
        end_taper = np.clip(np.sin(rt_seg * math.pi) * 1.45, 0.0, 1.0)
        eff_w = rw * (0.55 + 0.62 * ridge_n2)
        rt = np.clip(1.0 - rd / np.maximum(eff_w, 0.025), 0.0, 1.0)
        crag = 0.22 + 1.25 * (ridge_n1 ** 2.9)
        spine = (rt * rt) * rh * end_taper * crag
        ridge_add = np.maximum(ridge_add, spine)
    if arch_id == 3:
        pd = np.hypot(r_wx, r_wy)
        pt = np.clip(1.0 - pd / 0.22, 0.0, 1.0)
        ridge_add = np.maximum(ridge_add, pt * pt * 0.50 * (0.45 + 0.85 * (ridge_n1 ** 2.4)))
    e = np.where(e > 0.32, e + ridge_add, e)

    # Larger cohesive biome provinces (low-freq climate fields + smooth edges)
    n_moist = value_noise(fx, fy, 0.0036, world_seed + 1337, 2) * 0.5 + 0.5
    n_temp = value_noise(fx, fy, 0.0028, world_seed + 7919, 1)
    n_grove = value_noise(fx, fy, 0.0044, world_seed + 8291, 1) * 0.5 + 0.5
    n_detail = value_noise(fx, fy, 0.045, world_seed + 4243, 1)
    n_macro = value_noise(fx, fy, 0.018, world_seed + 9187, 1)

    m = np.clip(n_moist + moist_bias, 0.0, 1.0)
    lat = np.abs(dx0 * ls + dy0 * lc)
    dith = n_detail * 0.010
    temp = (1.0 - lat * 0.64) + n_temp * 0.28 + w1x * 0.06 + dith
    md = m + dith

    b = np.full((sz, sz), GRASSLAND, dtype=np.int32)
    b = np.where(e < 0.305, SHALLOW_WATER, b)
    b = np.where(e < 0.20, DEEP_OCEAN, b)

    land = e >= 0.305
    tundra_m = land & (e <= 0.56) & (temp < 0.37)
    desert_m = land & (e <= 0.56) & (~tundra_m) & (temp > 0.57) & (md < 0.38)
    bad_m = land & (e <= 0.56) & (~tundra_m) & (~desert_m) & (temp > 0.54) & (md < 0.45) & (e >= 0.43)
    sav_m = land & (e <= 0.56) & (~tundra_m) & (~desert_m) & (~bad_m) & (temp > 0.53) & (md >= 0.38) & (md <= 0.53)
    rf_m = land & (e <= 0.56) & (~tundra_m) & (~desert_m) & (~bad_m) & (~sav_m) & (md > 0.53) & (temp > 0.37)
    blos_m = (rf_m | (land & (e <= 0.56) & (~tundra_m) & (~desert_m) & (~bad_m) & (~sav_m))) & (temp >= 0.37) & (temp < 0.66) & (e >= 0.34) & (n_grove > 0.72)
    swamp_m = land & (e <= 0.41) & (~tundra_m) & (~rf_m) & (~blos_m) & (md > 0.51) & (n_temp > 0.16)
    b = np.where(tundra_m, TUNDRA, b)
    b = np.where(desert_m, DESERT, b)
    b = np.where(bad_m, BADLANDS, b)
    b = np.where(sav_m, SAVANNA, b)
    b = np.where(rf_m, RAINFOREST, b)
    b = np.where(blos_m, BLOSSOM_GROVE, b)
    b = np.where(swamp_m, ASH_SWAMP, b)
    b = np.where(land & (e > 0.56), HIGHLAND, b)
    b = np.where(land & (e > 0.65), MOUNTAIN, b)
    b = np.where(land & (e > 0.75), np.where(temp < 0.85, SNOW_PEAK, MOUNTAIN), b)

    # Coast distance (scaled to 768 world tiles)
    cd = np.where((b == DEEP_OCEAN) | (b == SHALLOW_WATER), 0, 200).astype(np.int32)
    for y in range(sz):
        for x in range(sz):
            if cd[y, x] == 0:
                continue
            best = cd[y, x]
            if x > 0 and cd[y, x - 1] + 1 < best:
                best = cd[y, x - 1] + 1
            if y > 0 and cd[y - 1, x] + 1 < best:
                best = cd[y - 1, x] + 1
            cd[y, x] = best
    for y in range(sz - 1, -1, -1):
        for x in range(sz - 1, -1, -1):
            if cd[y, x] == 0:
                continue
            best = cd[y, x]
            if x < sz - 1 and cd[y, x + 1] + 1 < best:
                best = cd[y, x + 1] + 1
            if y < sz - 1 and cd[y + 1, x] + 1 < best:
                best = cd[y + 1, x] + 1
            cd[y, x] = best

    cd_world = cd * scale
    # Crisp 1-3 tile sandy shoreline fringes on gentle coves ONLY!
    n_cove = value_noise(fx + 240.0, fy - 160.0, 0.0085, world_seed + 9187, 1) * 0.5 + 0.5
    beach_w = np.clip(1.0 + (n_cove - 0.34) * 3.8, 1.0, 3.0)
    is_beach = (
        (cd_world > 0.0) & (cd_world <= np.maximum(beach_w, scale))
        & (e < 0.42) & (n_cove > 0.36)
        & (b != MOUNTAIN) & (b != SNOW_PEAK) & (b != HIGHLAND) & (b != TUNDRA)
    )
    b = np.where(is_beach, SAND_BEACH, b)

    # Winding mountain-sourced rivers w/ organic sine+noise meander
    rivers = 0
    for _ in range(420):
        if rivers >= 10:
            break
        rx = rng.randint(14, sz - 15)
        ry = rng.randint(14, sz - 15)
        if b[ry, rx] not in (HIGHLAND, MOUNTAIN) or e[ry, rx] < 0.56:
            continue
        rivers += 1
        pdx, pdy = 0.0, 0.0
        for step_i in range(220):
            if rx <= 2 or ry <= 2 or rx >= sz - 3 or ry >= sz - 3:
                break
            if b[ry, rx] in (DEEP_OCEAN, SHALLOW_WATER):
                break
            if b[ry, rx] != SNOW_PEAK:
                b[ry, rx] = RIVER
            bx, by, bs = rx, ry, e[ry, rx] + 0.030
            for dxn, dyn in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (-1, 1), (1, -1), (-1, -1)):
                nx, ny = rx + dxn, ry + dyn
                if b[ny, nx] == RIVER:
                    continue
                dlen = 1.0 if (dxn == 0 or dyn == 0) else 1.414
                meand = math.sin(float(step_i) * 0.35 + float(rivers) * 2.1) * 0.022 + n_detail[ny, nx] * 0.018
                mom = ((dxn * pdx + dyn * pdy) / dlen) * 0.004
                sc = e[ny, nx] - mom + meand * (0.6 if dxn != 0 else -0.6)
                if sc < bs:
                    bs, bx, by = sc, nx, ny
            if bx == rx and by == ry:
                break
            pdx, pdy = float(bx - rx), float(by - ry)
            rx, ry = bx, by

    # Crisp stepped fantasy-atlas bathymetry palette
    t = np.clip(n_detail * 0.16 + n_macro * 0.24 + 0.5, 0.0, 1.0)
    rgb = np.zeros((sz, sz, 3), dtype=np.float32)

    deep_col = np.where((e < 0.135)[..., None], np.array((0.032, 0.108, 0.235)), np.array((0.062, 0.215, 0.388)))
    shallow_col = np.where(
        (e < 0.238)[..., None],
        np.array((0.118, 0.445, 0.578)),
        np.where(
            (e < 0.276)[..., None],
            np.array((0.205, 0.635, 0.695)),
            np.array((0.355, 0.805, 0.775)),
        ),
    )
    rgb = np.where((b == DEEP_OCEAN)[..., None], deep_col, rgb)
    rgb = np.where((b == SHALLOW_WATER)[..., None], shallow_col, rgb)
    rgb = np.where((b == RIVER)[..., None], lerp3((0.155, 0.525, 0.655), (0.315, 0.765, 0.775), t), rgb)

    rgb = np.where((b == SAND_BEACH)[..., None], lerp3((0.835, 0.725, 0.495), (0.925, 0.845, 0.640), t), rgb)
    rgb = np.where((b == GRASSLAND)[..., None], lerp3((0.245, 0.498, 0.215), (0.425, 0.648, 0.265), t), rgb)
    rgb = np.where((b == RAINFOREST)[..., None], lerp3((0.105, 0.325, 0.188), (0.195, 0.465, 0.228), t), rgb)
    rgb = np.where((b == DESERT)[..., None], lerp3((0.825, 0.638, 0.358), (0.915, 0.775, 0.488), t), rgb)
    rgb = np.where((b == HIGHLAND)[..., None], lerp3((0.345, 0.452, 0.295), (0.505, 0.515, 0.405), np.clip((e - 0.56) * 10.0, 0, 1)), rgb)
    rgb = np.where((b == MOUNTAIN)[..., None], lerp3((0.345, 0.372, 0.442), (0.615, 0.645, 0.708), np.clip((e - 0.65) * 9.5, 0, 1)), rgb)
    rgb = np.where((b == SNOW_PEAK)[..., None], lerp3((0.865, 0.912, 0.972), (0.980, 0.992, 1.000), t), rgb)
    rgb = np.where((b == ASH_SWAMP)[..., None], lerp3((0.225, 0.215, 0.305), (0.325, 0.300, 0.375), t), rgb)
    rgb = np.where((b == TUNDRA)[..., None], lerp3((0.565, 0.658, 0.672), (0.768, 0.832, 0.848), t), rgb)
    rgb = np.where((b == SAVANNA)[..., None], lerp3((0.665, 0.608, 0.292), (0.822, 0.728, 0.382), t), rgb)
    rgb = np.where((b == BADLANDS)[..., None], lerp3((0.665, 0.355, 0.225), (0.818, 0.492, 0.312), t), rgb)
    rgb = np.where((b == BLOSSOM_GROVE)[..., None], lerp3((0.468, 0.648, 0.390), (0.942, 0.672, 0.778), t), rgb)

    # River wet banks + crisp surf foam line
    river_nb = (
        (np.roll(b, 1, 0) == RIVER) | (np.roll(b, -1, 0) == RIVER) |
        (np.roll(b, 1, 1) == RIVER) | (np.roll(b, -1, 1) == RIVER)
    ) & (b != RIVER) & (b != DEEP_OCEAN) & (b != SHALLOW_WATER)
    rgb = np.where(river_nb[..., None], rgb * 0.76 + np.array((0.06, 0.08, 0.05), dtype=np.float32), rgb)

    land_nb = (
        (np.roll(b, 1, 0) >= SAND_BEACH) | (np.roll(b, -1, 0) >= SAND_BEACH) |
        (np.roll(b, 1, 1) >= SAND_BEACH) | (np.roll(b, -1, 1) >= SAND_BEACH)
    ) & (b == SHALLOW_WATER)
    rgb = np.where(land_nb[..., None], rgb * 0.45 + np.array((0.52, 0.54, 0.54), dtype=np.float32), rgb)

    is_water = (b == DEEP_OCEAN) | (b == SHALLOW_WATER) | (b == RIVER)
    e_nw = np.roll(np.roll(e, 1, 0), 1, 1)
    e_se = np.roll(np.roll(e, -1, 0), -1, 1)
    slope = (e - e_nw) * 4.5 - (e_se - e) * 1.4
    shade = np.clip(slope, -0.24, 0.25)[..., None]
    rgb = np.where((~is_water)[..., None], np.clip(rgb + shade, 0.0, 1.0), rgb)

    snow_sh = (b == SNOW_PEAK) & (e_nw > e + 0.004)
    rgb = np.where(snow_sh[..., None], rgb * 0.52 + np.array((0.28, 0.34, 0.42), dtype=np.float32), rgb)

    land_pct = float(np.mean(~is_water)) * 100.0
    mtn_pct = float(np.mean((b == MOUNTAIN) | (b == SNOW_PEAK))) * 100.0
    beach_pct = float(np.mean(b == SAND_BEACH)) * 100.0
    img = Image.fromarray((np.clip(rgb, 0.0, 1.0) * 255.0).astype(np.uint8), mode="RGB")
    return img, land_pct, mtn_pct, beach_pct, rivers


def main():
    sz = 256
    pad = 16
    hdr = 52
    cols, rows = 3, 2
    cw = sz + pad
    ch = sz + 28 + pad
    W = cols * cw + pad
    H = hdr + rows * ch + pad

    canvas = Image.new("RGB", (W, H), (14, 16, 22))
    draw = ImageDraw.Draw(canvas)
    try:
        f_title = ImageFont.truetype(r"c:\Users\Neian\Downloads\MyApps\jungle-bonfire\assets\fonts\Cinzel-Bold.ttf", 21)
        f_sub = ImageFont.truetype(r"c:\Users\Neian\Downloads\MyApps\jungle-bonfire\assets\fonts\Inter-SemiBold.ttf", 11)
    except Exception:
        f_title = ImageFont.load_default()
        f_sub = ImageFont.load_default()

    draw.text((pad, 14), "LIVING REALMS v15.1.0 — FANTASY ATLAS WORLDGEN (6 ARCHETYPES)", fill=(232, 184, 74), font=f_title)

    seeds = [104729, 224737, 350377, 479909, 611953, 746773]
    for i, sd in enumerate(seeds):
        r, c = divmod(i, cols)
        x0 = pad + c * cw
        y0 = hdr + r * ch
        img, land_p, mtn_p, beach_p, riv = generate_preview(sz, sd, i)
        canvas.paste(img, (x0, y0))
        draw.rectangle([x0 - 1, y0 - 1, x0 + sz, y0 + sz], outline=(232, 184, 74, 180), width=1)
        label = f"#{i} {ARCH_NAMES[i]} · L{land_p:.0f}% M{mtn_p:.0f}% B{beach_p:.1f}% R{riv}"
        draw.text((x0 + 2, y0 + sz + 6), label, fill=(220, 224, 232), font=f_sub)
        print(f"Seed {sd} ({ARCH_NAMES[i]}): land={land_p:.1f}% mtn={mtn_p:.1f}% beach={beach_p:.1f}% rivers={riv}")

    os.makedirs(os.path.dirname(OUT_PATH), exist_ok=True)
    canvas.save(OUT_PATH, "PNG", optimize=True)
    print(f"Saved: {OUT_PATH} ({canvas.size}, {os.path.getsize(OUT_PATH)} B)")


if __name__ == "__main__":
    main()
