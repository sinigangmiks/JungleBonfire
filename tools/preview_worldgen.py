"""Living Realms v13.0.0 — Offline faithful preview of WorldGen.gd (6 seeds).

Renders a 3x2 grid of 6 seeds showing:
- Two-stage domain-warped continents with bays, peninsulas, archipelagos & ranges
- Smooth elevation+moisture+macro gradients with texel-level neighbor blending
- NW directional hillshade & ridge ambient occlusion
- Turquoise shallows -> wet sand -> sunlit golden sand -> dry dunes
- Winding mountain-sourced rivers w/ wet soil banks & coastal deltas
- Clustered vegetation canopy dots, flower meadows, dry patches, snow drifts, ash fields
- Volcano calderas & glowing lava cores

Output: C:/Users/Neian/.gemini/antigravity/brain/9dbfb5a4-7e58-441f-946d-be1407137ff5/audit_v13_worlds.png
"""
import math
import os
import random
import numpy as np
from PIL import Image, ImageDraw, ImageFont

OUT_PATH = r"C:\Users\Neian\.gemini\antigravity\brain\9dbfb5a4-7e58-441f-946d-be1407137ff5\audit_v13_worlds.png"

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

    lat_ang = rng.uniform(-0.55, 0.55)
    if rng.random() < 0.25:
        lat_ang = rng.random() * math.tau
    lc, ls = math.cos(lat_ang), math.sin(lat_ang)
    moist_bias = rng.uniform(-0.06, 0.06)
    ridge_amp = rng.uniform(0.15, 0.22)
    wind_ang = rng.random() * math.tau
    wdx, wdy = math.cos(wind_ang), math.sin(wind_ang)

    w1x = value_noise(fx + 420.0, fy - 280.0, 0.0042, world_seed + 511, 3)
    w1y = value_noise(fx - 310.0, fy + 510.0, 0.0045, world_seed + 1777, 2)
    w2x = value_noise(fx + w1x * 165.0 + 910.0, fy + w1y * 165.0 - 440.0, 0.0040, world_seed + 991, 3)
    w2y = value_noise(fx + w1x * 145.0 - 670.0, fy + w1y * 145.0 + 380.0, 0.0046, world_seed + 3301, 3)

    dx = dx_r + w1x * 0.22 + w2x * 0.14
    dy = dy_r + w1y * 0.22 + w2y * 0.14
    dist = np.sqrt(dx * dx + dy * dy)
    base = value_noise(fx + w1x * 80.0, fy + w1y * 80.0, 0.0056, world_seed, 4) * 0.5 + 0.5

    if arch_id == 0:
        e = 0.45 + (base - 0.5) * 1.15
        inland_d = np.sqrt(dx * dx * 0.92 + dy * dy * 1.38)
        m = inland_d < 0.62
        sc0 = np.clip(1.0 - inland_d / 0.62, 0.0, 1.0)
        e = np.where(m, e - sc0 * sc0 * 0.58, e)
        e = np.where(w2x < -0.26, e - (-0.26 - w2x) * 0.42, e)
    elif arch_id == 1:
        e = 0.49 + (base - 0.5) * 1.15
        ds = np.abs(dx + w2x * 0.18)
        sc1 = np.clip(1.0 - ds / 0.36, 0.0, 1.0)
        e = np.where(ds < 0.36, e - sc1 * sc1 * 0.56, e)
        e = np.where((ds < 0.18) & (base > 0.60), e + 0.20, e)
    elif arch_id == 2:
        an = value_noise(fx + w1x * 95.0 + 110.0, fy + w1y * 95.0 - 180.0, 0.0078, world_seed + 2203, 3) * 0.5 + 0.5
        e = 0.41 + ((an * 0.60 + base * 0.40) - 0.5) * 1.50
    elif arch_id == 3:
        ring_d = np.abs(dist - 0.62)
        e = 0.52 + (base - 0.5) * 1.08 - np.maximum(0.0, ring_d - 0.15) * 0.94
        e = np.where((dist < 0.34) & (base > 0.58), e + 0.20, e)
        e = np.where((ring_d < 0.22) & (w2y < -0.35), e - 0.26, e)
    elif arch_id == 4:
        p1 = value_noise(fx + w1x * 70.0 - 260.0, fy + w1y * 70.0 + 170.0, 0.0046, world_seed + 3301, 3) * 0.5 + 0.5
        p2 = np.abs(value_noise(fx + w1x * 90.0 + 180.0, fy + w1y * 90.0 - 340.0, 0.0038, world_seed + 4409, 2))
        e = 0.48 + (base - 0.5) * 1.12 + (p1 - 0.5) * 0.34
        e = np.where(p2 < 0.22, e - (0.22 - p2) * 1.48, e)
    else:
        e = 0.56 + (base - 0.5) * 1.10 - np.power(dist, 2.05) * 0.36
        arc_d = np.abs(dist - 0.86)
        e = np.where((arc_d < 0.10) & (base > 0.48), e + (0.10 - arc_d) * 2.2, e)

    edge_d = np.maximum(np.abs(dx0), np.abs(dy0))
    et = np.clip((edge_d - 0.80) / 0.20, 0.0, 1.0)
    barrier = np.where((w2x > 0.32) & (base > 0.52), 0.14, 0.0)
    e = np.where(edge_d > 0.80, e - et * et * 0.32 + barrier, e)

    # Coherent NARROW ridged mountain belts with craggy peaks & passable saddles
    belt = value_noise(fx + 840.0, fy - 540.0, 0.0042, world_seed + 991, 3) * 0.5 + 0.5
    r1 = 1.0 - np.abs(value_noise(fx + w1x * 58.0, fy + w1y * 54.0, 0.0074, world_seed + 3109, 2))
    saddle = value_noise(fx - 620.0, fy + 360.0, 0.0090, world_seed + 6143, 2) * 0.5 + 0.5
    r_mask = np.clip((belt - 0.60) * 3.4, 0.0, 1.0)
    amp = np.where(saddle > 0.60, ridge_amp * 0.38, ridge_amp * 1.05)
    e = np.where(e > 0.34, e + np.power(np.clip(r1, 0.0, 1.0), 3.1) * r_mask * amp, e)

    n_moist = value_noise(fx, fy, 0.0075, world_seed + 1337, 3) * 0.5 + 0.5
    n_temp = value_noise(fx, fy, 0.0050, world_seed + 7919, 2)
    n_grove = value_noise(fx, fy, 0.0110, world_seed + 8291, 2) * 0.5 + 0.5
    n_detail = value_noise(fx, fy, 0.045, world_seed + 4243, 1)
    n_macro = value_noise(fx, fy, 0.021, world_seed + 9187, 1)
    n_patch = value_noise(fx, fy, 0.032, world_seed + 5501, 2) * 0.5 + 0.5

    m = np.clip(n_moist + moist_bias, 0.0, 1.0)
    # Rain-shadow moisture along prevailing wind
    up1x = np.clip((xx - wdx * 14.0 / scale).astype(np.int32), 0, sz - 1)
    up1y = np.clip((yy - wdy * 14.0 / scale).astype(np.int32), 0, sz - 1)
    up2x = np.clip((xx - wdx * 32.0 / scale).astype(np.int32), 0, sz - 1)
    up2y = np.clip((yy - wdy * 32.0 / scale).astype(np.int32), 0, sz - 1)
    up_e = np.maximum(e[up1y, up1x], e[up2y, up2x])
    shadow = np.maximum(0.0, up_e - e - 0.06) * 1.85
    m = np.where(e < 0.62, np.clip(m - shadow * 0.30 + np.where(up_e < 0.305, 0.06, 0.0), 0.0, 1.0), m)

    lat = np.abs(dx0 * ls + dy0 * lc)
    dith = n_detail * 0.042
    # Warped natural temperature (ZERO ruler-straight latitude lines!)
    temp = (1.0 - lat * 0.68) + n_temp * 0.34 + w1x * 0.14 + dith * 0.85
    md = m + dith

    # Biome classification
    b = np.full((sz, sz), GRASSLAND, dtype=np.int32)
    b = np.where(e < 0.305, SHALLOW_WATER, b)
    b = np.where(e < 0.20, DEEP_OCEAN, b)

    land = e >= 0.305
    tundra_m = land & (e <= 0.59) & (temp < 0.34)
    desert_m = land & (e <= 0.59) & (~tundra_m) & (temp > 0.59) & (md < 0.35)
    bad_m = land & (e <= 0.59) & (~tundra_m) & (~desert_m) & (temp > 0.56) & (md < 0.44) & (e >= 0.44) & (saddle > 0.52)
    sav_m = land & (e <= 0.59) & (~tundra_m) & (~desert_m) & (~bad_m) & (temp > 0.54) & (md >= 0.35) & (md <= 0.52)
    rf_m = land & (e <= 0.59) & (~tundra_m) & (~desert_m) & (~bad_m) & (~sav_m) & (md > 0.54) & (temp > 0.35)
    blos_m = rf_m & (temp < 0.66) & (e >= 0.36) & (n_grove > 0.72)
    swamp_m = land & (e <= 0.45) & (~tundra_m) & (~rf_m) & (md > 0.49) & (n_temp > 0.14)
    b = np.where(tundra_m, TUNDRA, b)
    b = np.where(desert_m, DESERT, b)
    b = np.where(bad_m, BADLANDS, b)
    b = np.where(sav_m, SAVANNA, b)
    b = np.where(rf_m, RAINFOREST, b)
    b = np.where(blos_m, BLOSSOM_GROVE, b)
    b = np.where(swamp_m, ASH_SWAMP, b)
    b = np.where(land & (e > 0.59), HIGHLAND, b)
    b = np.where(land & (e > 0.69), MOUNTAIN, b)
    b = np.where(land & (e > 0.80), np.where(temp < 0.74, SNOW_PEAK, MOUNTAIN), b)

    # Distance from ocean (simple BFS/chamfer)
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
    beach_w = np.where(arch_id == 2, 10 + (n_macro * 0.5 + 0.5) * 10, 12 + (n_macro * 0.5 + 0.5) * 14)
    beach_w = np.where(b == HIGHLAND, np.maximum(8, beach_w - 8), beach_w)
    is_beach = (cd_world > 0) & (cd_world <= beach_w) & (e < 0.58) & (b != MOUNTAIN) & (b != SNOW_PEAK) & ~((b == TUNDRA) & (lat > 0.78))
    b = np.where(is_beach, SAND_BEACH, b)

    # Carve 8-12 winding mountain-sourced rivers
    rivers = 0
    for _ in range(320):
        if rivers >= 10:
            break
        rx = rng.randint(12, sz - 13)
        ry = rng.randint(12, sz - 13)
        if b[ry, rx] not in (HIGHLAND, MOUNTAIN) or e[ry, rx] < 0.59:
            continue
        rivers += 1
        pdx, pdy = 0.0, 0.0
        for step_i in range(220):
            if rx <= 2 or ry <= 2 or rx >= sz - 3 or ry >= sz - 3:
                break
            if b[ry, rx] in (DEEP_OCEAN, SHALLOW_WATER):
                break
            b[ry, rx] = RIVER
            bx, by, bs = rx, ry, e[ry, rx] + 0.018
            for dxn, dyn in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (-1, 1), (1, -1), (-1, -1)):
                nx, ny = rx + dxn, ry + dyn
                if b[ny, nx] == RIVER:
                    continue
                dlen = 1.0 if (dxn == 0 or dyn == 0) else 1.414
                meand = math.sin(float(step_i) * 0.32 + float(rivers) * 1.9) * 0.018 + n_detail[ny, nx] * 0.022
                mom = ((dxn * pdx + dyn * pdy) / dlen) * 0.004
                sc = e[ny, nx] - mom + meand * (0.6 if dxn != 0 else -0.6)
                if sc < bs:
                    bs, bx, by = sc, nx, ny
            if cd_world[ry, rx] <= 10 or (step_i > 16 and e[ry, rx] < 0.43):
                for oy in (-1, 0, 1):
                    for ox in (-1, 0, 1):
                        if ox * ox + oy * oy <= 1 and 0 <= ry + oy < sz and 0 <= rx + ox < sz:
                            if b[ry + oy, rx + ox] not in (DEEP_OCEAN, SHALLOW_WATER, MOUNTAIN, SNOW_PEAK):
                                b[ry + oy, rx + ox] = RIVER
            if bx == rx and by == ry:
                break
            pdx, pdy = float(bx - rx), float(by - ry)
            rx, ry = bx, by

    # Place 2-3 volcanoes with ash fields
    volcs = []
    for _ in range(250):
        if len(volcs) >= 2:
            break
        vx, vy = rng.randint(24, sz - 25), rng.randint(24, sz - 25)
        if b[vy, vx] in (DEEP_OCEAN, SHALLOW_WATER, RIVER) or cd_world[vy, vx] < 20:
            continue
        if any(math.hypot(vx - px, vy - py) < 60 for px, py in volcs):
            continue
        volcs.append((vx, vy))
        cr_r = 2.0
        ash_r = 9.0
        for oy in range(-11, 12):
            for ox in range(-11, 12):
                px, py = vx + ox, vy + oy
                if 0 <= px < sz and 0 <= py < sz and b[py, px] not in (DEEP_OCEAN, SHALLOW_WATER, RIVER):
                    d = math.hypot(ox, oy) + n_detail[py, px] * 1.4
                    if d <= cr_r:
                        b[py, px] = VOLCANO_LAVA
                        e[py, px] = 0.86
                    elif d <= cr_r + 2.2:
                        b[py, px] = MOUNTAIN
                        e[py, px] = max(e[py, px], 0.75)
                    elif d <= ash_r:
                        b[py, px] = VOLCANIC_ASH

    # Hand-painted fantasy atlas palette (smooth elevation+moisture+macro gradients!)
    t = np.clip(n_detail * 0.25 + n_macro * 0.35 + 0.5, 0.0, 1.0)
    rgb = np.zeros((sz, sz, 3), dtype=np.float32)

    rgb = np.where((b == DEEP_OCEAN)[..., None], lerp3((0.038, 0.135, 0.245), (0.088, 0.295, 0.435), (e - 0.02) * 5.2), rgb)
    rgb = np.where((b == SHALLOW_WATER)[..., None], lerp3((0.125, 0.455, 0.555), (0.315, 0.745, 0.710), (e - 0.20) * 8.8 + n_macro * 0.15), rgb)
    rgb = np.where((b == RIVER)[..., None], lerp3((0.155, 0.495, 0.605), (0.305, 0.705, 0.715), t), rgb)

    beach_wet = lerp3((0.585, 0.470, 0.315), (0.665, 0.545, 0.375), t)
    beach_mid = lerp3((0.835, 0.715, 0.475), (0.875, 0.768, 0.530), t)
    beach_dry = lerp3((0.905, 0.825, 0.620), (0.935, 0.865, 0.680), t)
    beach_col = np.where((cd_world <= 4)[..., None], beach_wet, np.where((cd_world <= 13)[..., None], beach_mid, beach_dry))
    # Subtle wind ripples on dunes
    ripple = (np.sin(fx * 0.24 + fy * 0.46 + np.sin(fx * 0.045) * 1.6) * 0.018)[..., None]
    rgb = np.where((b == SAND_BEACH)[..., None], np.clip(beach_col + np.where((cd_world > 10)[..., None], ripple, 0.0), 0, 1), rgb)

    grass_col = lerp3((0.265, 0.468, 0.228), (0.455, 0.618, 0.278), np.clip(t * 0.65 + (1.0 - m) * 0.35, 0, 1))
    # Flower meadow & dry-grass patches
    meadow = (n_patch > 0.76) & (b == GRASSLAND)
    grass_col = np.where(meadow[..., None], lerp3((0.46, 0.62, 0.29), (0.72, 0.69, 0.33), (n_patch - 0.76) * 4.0), grass_col)
    rgb = np.where((b == GRASSLAND)[..., None], grass_col, rgb)

    rgb = np.where((b == RAINFOREST)[..., None], lerp3((0.118, 0.295, 0.185), (0.215, 0.425, 0.225), t), rgb)
    rgb = np.where((b == DESERT)[..., None], lerp3((0.790, 0.598, 0.335), (0.880, 0.732, 0.462), t) + ripple * 0.9, rgb)
    rgb = np.where((b == HIGHLAND)[..., None], lerp3((0.365, 0.425, 0.305), (0.505, 0.502, 0.415), np.clip((e - 0.59) * 9.0, 0, 1)), rgb)
    rgb = np.where((b == MOUNTAIN)[..., None], lerp3((0.335, 0.365, 0.422), (0.558, 0.585, 0.635), np.clip((e - 0.69) * 8.5, 0, 1)), rgb)
    rgb = np.where((b == SNOW_PEAK)[..., None], lerp3((0.835, 0.885, 0.945), (0.955, 0.975, 0.995), t), rgb)
    rgb = np.where((b == ASH_SWAMP)[..., None], lerp3((0.235, 0.220, 0.295), (0.335, 0.305, 0.365), t), rgb)
    rgb = np.where((b == TUNDRA)[..., None], lerp3((0.535, 0.618, 0.612), (0.715, 0.775, 0.768), t), rgb)
    rgb = np.where((b == SAVANNA)[..., None], lerp3((0.618, 0.578, 0.285), (0.768, 0.678, 0.362), t), rgb)
    rgb = np.where((b == BADLANDS)[..., None], lerp3((0.625, 0.335, 0.228), (0.765, 0.462, 0.305), t), rgb)
    rgb = np.where((b == BLOSSOM_GROVE)[..., None], lerp3((0.465, 0.615, 0.380), (0.865, 0.640, 0.735), np.clip(n_grove * 1.4 - 0.45, 0, 1)), rgb)
    rgb = np.where((b == VOLCANIC_ASH)[..., None], lerp3((0.205, 0.190, 0.205), (0.345, 0.310, 0.305), t), rgb)
    rgb = np.where((b == VOLCANO_LAVA)[..., None], lerp3((0.920, 0.280, 0.080), (1.000, 0.720, 0.200), t), rgb)

    # River wet-soil banks
    river_nb = (
        (np.roll(b, 1, 0) == RIVER) | (np.roll(b, -1, 0) == RIVER) |
        (np.roll(b, 1, 1) == RIVER) | (np.roll(b, -1, 1) == RIVER)
    ) & (b != RIVER) & (b != DEEP_OCEAN) & (b != SHALLOW_WATER) & (b != VOLCANO_LAVA)
    rgb = np.where(river_nb[..., None], rgb * 0.78 + np.array((0.08, 0.10, 0.05), dtype=np.float32), rgb)

    # Soft coastal surf foam line on SHALLOW_WATER adjacent to land
    land_nb = (
        ((np.roll(b, 1, 0) >= SAND_BEACH) & (np.roll(b, 1, 0) != VOLCANO_LAVA)) |
        ((np.roll(b, -1, 0) >= SAND_BEACH) & (np.roll(b, -1, 0) != VOLCANO_LAVA)) |
        ((np.roll(b, 1, 1) >= SAND_BEACH) & (np.roll(b, 1, 1) != VOLCANO_LAVA)) |
        ((np.roll(b, -1, 1) >= SAND_BEACH) & (np.roll(b, -1, 1) != VOLCANO_LAVA))
    ) & (b == SHALLOW_WATER)
    rgb = np.where(land_nb[..., None], rgb * 0.45 + np.array((0.50, 0.52, 0.52), dtype=np.float32), rgb)

    # Smooth neighbor color blending (simulates texel-level bilinear edge feather!)
    blur = (np.roll(rgb, 1, 0) + np.roll(rgb, -1, 0) + np.roll(rgb, 1, 1) + np.roll(rgb, -1, 1)) * 0.25
    is_water = (b == DEEP_OCEAN) | (b == SHALLOW_WATER) | (b == RIVER)
    rgb = np.where(is_water[..., None], rgb * 0.80 + blur * 0.20, rgb * 0.68 + blur * 0.32)

    # NW directional hillshade + valley AO for crisp relief!
    e_nw = np.roll(np.roll(e, 1, 0), 1, 1)
    e_se = np.roll(np.roll(e, -1, 0), -1, 1)
    slope = (e - e_nw) * 4.2 + (e_se - e) * -1.4
    shade = np.clip(slope, -0.22, 0.24)[..., None]
    rgb = np.where((~is_water & (b != VOLCANO_LAVA))[..., None], np.clip(rgb + shade, 0.0, 1.0), rgb)

    # Cool blue-slate shadow on shaded snow faces
    snow_sh = (b == SNOW_PEAK) & (e_nw > e + 0.004)
    rgb = np.where(snow_sh[..., None], rgb * 0.50 + np.array((0.28, 0.34, 0.42), dtype=np.float32), rgb)

    # Clustered canopy flecks (shows natural forest density vs open meadows!)
    canopy_n = value_noise(fx, fy, 0.024, world_seed + 7001, 2) * 0.5 + 0.5
    dense_rf = (b == RAINFOREST) & (canopy_n > 0.48) & (n_detail > 0.05)
    dense_gr = (b == GRASSLAND) & (canopy_n > 0.66) & (n_detail > 0.22)
    rgb = np.where(dense_rf[..., None], rgb * 0.72, rgb)
    rgb = np.where(dense_gr[..., None], rgb * 0.76, rgb)

    land_pct = float(np.mean(~is_water)) * 100.0
    mtn_pct = float(np.mean((b == MOUNTAIN) | (b == SNOW_PEAK))) * 100.0
    img = Image.fromarray((np.clip(rgb, 0.0, 1.0) * 255.0).astype(np.uint8), mode="RGB")
    return img, land_pct, mtn_pct, rivers, len(volcs)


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
        f_title = ImageFont.truetype(r"c:\Users\Neian\Downloads\MyApps\jungle-bonfire\assets\fonts\Cinzel-Bold.ttf", 22)
        f_sub = ImageFont.truetype(r"c:\Users\Neian\Downloads\MyApps\jungle-bonfire\assets\fonts\Inter-SemiBold.ttf", 12)
    except Exception:
        f_title = ImageFont.load_default()
        f_sub = ImageFont.load_default()

    draw.text((pad, 14), "LIVING REALMS v13.0.0 — BEAUTIFUL WORLDS PREVIEW (6 SEEDS)", fill=(232, 184, 74), font=f_title)

    seeds = [104729, 224737, 350377, 479909, 611953, 746773]
    for i, sd in enumerate(seeds):
        r, c = divmod(i, cols)
        x0 = pad + c * cw
        y0 = hdr + r * ch
        img, land_p, mtn_p, riv, nvolc = generate_preview(sz, sd, i)
        canvas.paste(img, (x0, y0))
        draw.rectangle([x0 - 1, y0 - 1, x0 + sz, y0 + sz], outline=(232, 184, 74, 180), width=1)
        label = f"#{i} {ARCH_NAMES[i]} · Land {land_p:.0f}% · Mtn {mtn_p:.0f}% · R{riv} V{nvolc}"
        draw.text((x0 + 2, y0 + sz + 6), label, fill=(220, 224, 232), font=f_sub)
        print(f"Seed {sd} ({ARCH_NAMES[i]}): land={land_p:.1f}% mtn={mtn_p:.1f}% rivers={riv} volcs={nvolc}")

    os.makedirs(os.path.dirname(OUT_PATH), exist_ok=True)
    canvas.save(OUT_PATH, "PNG", optimize=True)
    print(f"Saved: {OUT_PATH} ({canvas.size}, {os.path.getsize(OUT_PATH)} B)")


if __name__ == "__main__":
    main()
