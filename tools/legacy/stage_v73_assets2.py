#!/usr/bin/env python3
"""Living Realms v7.3.0 — Stage assets2 fantasy props/soldiers & edit chaotic-world character variants.

- Stages crisp nature & settlement props from c:/Users/Neian/Downloads/assets2/Assets/
  (skips modern vending machines, trashbins, cardboard boxes, hydrants, and modern apartments).
- Converts Light Pole.png into a glowing wrought-iron fantasy street lantern (a2_lantern.png).
- Packs 11 distinct 4-dir (D, U, L, R; dir_mode=2) animated regiments from TopDownSoldiers,
  palette-edited to fit the chaotic dark-fantasy world while preserving crisp outlines & skin tones.
- Creates 11 battle-worn / corrupted / gilded chaotic-world palette variations of existing
  assets/races/ & assets/enemies/ characters (keeping exact original sheet geometry).
- Outputs visual contact sheets for mandatory inspection.
"""

from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw

ASSETS2_ROOT = Path(r"c:\Users\Neian\Downloads\assets2")
TDS_ROOT = ASSETS2_ROOT / "TopDownSoldiers"
A2_ASSETS = ASSETS2_ROOT / "Assets"
PROJ_ASSETS = Path(r"c:\Users\Neian\Downloads\MyApps\jungle-bonfire\assets")
OUT_TREES = PROJ_ASSETS / "trees"
OUT_PROPS = PROJ_ASSETS / "props"
OUT_RACES = PROJ_ASSETS / "races"
OUT_ENEMIES = PROJ_ASSETS / "enemies"
SCRATCH = Path(r"C:\Users\Neian\.gemini\antigravity\brain\9dbfb5a4-7e58-441f-946d-be1407137ff5\scratch")


def crop_rgba(im: Image.Image, pad: int = 1) -> Image.Image:
    im = im.convert("RGBA")
    bbox = im.getbbox()
    if bbox is None:
        return im
    x0 = max(0, bbox[0] - pad)
    y0 = max(0, bbox[1] - pad)
    x1 = min(im.width, bbox[2] + pad)
    y1 = min(im.height, bbox[3] + pad)
    return im.crop((x0, y0, x1, y1))


def rgb_to_hsv_np(rgb: np.ndarray):
    # rgb float32 in [0, 1], shape (..., 3)
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    mx = np.maximum(np.maximum(r, g), b)
    mn = np.minimum(np.minimum(r, g), b)
    df = mx - mn
    h = np.zeros_like(mx)
    nz = df > 1e-6
    rm = nz & (mx == r)
    gm = nz & (mx == g)
    bm = nz & (mx == b)
    h[rm] = ((g[rm] - b[rm]) / df[rm]) % 6.0
    h[gm] = ((b[gm] - r[gm]) / df[gm]) + 2.0
    h[bm] = ((r[bm] - g[bm]) / df[bm]) + 4.0
    h = h / 6.0
    s = np.where(mx > 1e-6, df / np.maximum(mx, 1e-6), 0.0)
    v = mx
    return h, s, v


def hsv_to_rgb_np(h: np.ndarray, s: np.ndarray, v: np.ndarray) -> np.ndarray:
    h = h % 1.0
    s = np.clip(s, 0.0, 1.0)
    v = np.clip(v, 0.0, 1.0)
    i = np.floor(h * 6.0).astype(np.int32)
    f = h * 6.0 - i
    p = v * (1.0 - s)
    q = v * (1.0 - f * s)
    t = v * (1.0 - (1.0 - f) * s)
    i = i % 6
    out = np.zeros(h.shape + (3,), dtype=np.float32)
    for k, (rc, gc, bc) in enumerate([
        (v, t, p), (q, v, p), (p, v, t),
        (p, q, v), (t, p, v), (v, p, q),
    ]):
        m = (i == k)
        out[m, 0] = rc[m]
        out[m, 1] = gc[m]
        out[m, 2] = bc[m]
    return out


def recolor_sprite(
    im: Image.Image,
    target_hue: float = None,
    hue_shift: float = 0.0,
    sat_mult: float = 1.0,
    val_mult: float = 1.0,
    keep_skin: bool = True,
    tint_rgb=None,
    tint_strength: float = 0.0,
    shadow_shift=None,
    min_sat_for_hue: float = 0.14,
    only_hue_range=None,
    glow_eye_col=None,
) -> Image.Image:
    """Crisp pixel-art palette editor preserving dark outlines (#1A1410) and optional warm skin tones."""
    arr = np.array(im.convert("RGBA"), dtype=np.float32) / 255.0
    rgb = arr[..., :3]
    a = arr[..., 3]
    opaque = a > 0.10
    h, s, v = rgb_to_hsv_np(rgb)

    # Preserve dark outlines crisp & readable
    outline = v < 0.19
    skin = np.zeros_like(opaque)
    if keep_skin:
        skin = (h > 0.03) & (h < 0.115) & (s > 0.18) & (s < 0.68) & (v > 0.42) & (v < 0.96)

    edit_mask = opaque & (~outline) & (~skin)
    if only_hue_range is not None:
        lo, hi = only_hue_range
        if lo <= hi:
            edit_mask &= (h >= lo) & (h <= hi)
        else:
            edit_mask &= ((h >= lo) | (h <= hi))

    h_new = h.copy()
    s_new = s.copy()
    v_new = v.copy()

    if target_hue is not None:
        sel = edit_mask & (s >= min_sat_for_hue)
        h_new[sel] = target_hue + (h[sel] - np.mean(h[sel])) * 0.18 if np.any(sel) else target_hue
    else:
        sel = edit_mask & (s >= min_sat_for_hue)
        h_new[sel] = (h[sel] + hue_shift) % 1.0

    s_new[edit_mask] = np.clip(s[edit_mask] * sat_mult, 0.0, 1.0)
    v_new[edit_mask] = np.clip(v[edit_mask] * val_mult, 0.0, 1.0)

    out_rgb = hsv_to_rgb_np(h_new, s_new, v_new)

    if tint_rgb is not None and tint_strength > 0.0:
        tr = np.array(tint_rgb, dtype=np.float32)
        tm = edit_mask
        out_rgb[tm] = out_rgb[tm] * (1.0 - tint_strength) + (out_rgb[tm] * 0.45 + tr * 0.55) * tint_strength

    if shadow_shift is not None:
        sm = opaque & (~outline) & (~skin) & (v < 0.46)
        ss = np.array(shadow_shift, dtype=np.float32)
        out_rgb[sm] = np.clip(out_rgb[sm] * ss, 0.0, 1.0)

    if glow_eye_col is not None:
        # Highlight very bright non-skin accent specks as subtle faction glow
        gm = opaque & (~skin) & (v > 0.86) & (s < 0.30)
        gc = np.array(glow_eye_col, dtype=np.float32)
        out_rgb[gm] = out_rgb[gm] * 0.25 + gc * 0.75

    # Warm-dark crisp outline harmonize
    out_rgb[opaque & outline] = np.minimum(out_rgb[opaque & outline], np.array([0.13, 0.10, 0.09], dtype=np.float32))

    res = np.concatenate([np.clip(out_rgb, 0.0, 1.0), a[..., None]], axis=-1)
    return Image.fromarray((res * 255.0 + 0.5).astype(np.uint8), "RGBA")


def stage_assets2_props():
    OUT_TREES.mkdir(parents=True, exist_ok=True)
    OUT_PROPS.mkdir(parents=True, exist_ok=True)
    staged = []

    tree_map = {
        "Tree1.png": "a2_tree1.png",
        "Tree2.png": "a2_tree2.png",
        "Tree3.png": "a2_tree3.png",
    }
    for src_n, dst_n in tree_map.items():
        p = A2_ASSETS / src_n
        if p.exists():
            im = crop_rgba(Image.open(p), pad=1)
            # Slightly deepen shadow side for painterly richness
            im = recolor_sprite(im, hue_shift=0.0, sat_mult=1.08, val_mult=0.96, keep_skin=False, shadow_shift=(0.88, 0.92, 0.98))
            im.save(OUT_TREES / dst_n, optimize=True)
            staged.append((dst_n, im))

    prop_map = {
        "Bush1.png": "a2_bush1.png",
        "Bush2.png": "a2_bush2.png",
        "Plant1.png": "a2_plant1.png",
        "Plant2.png": "a2_plant2.png",
        "Plant3.png": "a2_plant3.png",
        "Plant4.png": "a2_plant4.png",
        "Plant5.png": "a2_plant5.png",
        "Sign1.png": "a2_sign1.png",
        "Sign2.png": "a2_sign2.png",
    }
    for src_n, dst_n in prop_map.items():
        p = A2_ASSETS / src_n
        if p.exists():
            im = crop_rgba(Image.open(p), pad=1)
            im = recolor_sprite(im, sat_mult=1.06, val_mult=0.96, keep_skin=False)
            im.save(OUT_PROPS / dst_n, optimize=True)
            staged.append((dst_n, im))

    # Convert Light Pole.png into a glowing dark wrought-iron fantasy lantern!
    lp = A2_ASSETS / "Light Pole.png"
    if lp.exists():
        im = crop_rgba(Image.open(lp), pad=1)
        arr = np.array(im, dtype=np.uint8)
        h_px, w_px = arr.shape[:2]
        # Darken metal post slightly to weathered wrought iron, warm-glow top lamp pixels
        for y in range(h_px):
            for x in range(w_px):
                r, g, b, al = arr[y, x]
                if al < 20:
                    continue
                if y < int(h_px * 0.28) and (int(r) + int(g) + int(b)) > 360:
                    arr[y, x] = (255, 224, 130, 255)
                elif (int(r) + int(g) + int(b)) > 160:
                    arr[y, x] = (max(0, int(r * 0.72)), max(0, int(g * 0.68)), max(0, int(b * 0.62)), al)
        im_out = Image.fromarray(arr, "RGBA")
        im_out.save(OUT_PROPS / "a2_lantern.png", optimize=True)
        staged.append(("a2_lantern.png", im_out))

    # Extra corrupted / autumn bush & tree variants for chaotic biomes!
    for base_n, out_n, args in [
        ("a2_tree3.png", "a2_tree_autumn.png", dict(target_hue=0.065, sat_mult=1.18, val_mult=0.96, keep_skin=False, only_hue_range=(0.15, 0.48))),
        ("a2_tree1.png", "a2_tree_blight.png", dict(target_hue=0.77, sat_mult=1.05, val_mult=0.80, keep_skin=False, only_hue_range=(0.15, 0.48), tint_rgb=(0.48, 0.22, 0.68), tint_strength=0.22)),
    ]:
        src = OUT_TREES / base_n
        if src.exists():
            im = recolor_sprite(Image.open(src), **args)
            im.save(OUT_TREES / out_n, optimize=True)
            staged.append((out_n, im))

    return staged


def pack_tds_4dir(folder_name: str, action_suffix: str, cols: int, frame_indices=None) -> Image.Image:
    """Packs South/North/West/East (dir_mode=2 -> 0=D, 1=U, 2=L, 3=R) into a crisp cols*64 x 256 sheet."""
    d = TDS_ROOT / folder_name
    dirs = ["South", "North", "West", "East"]
    sheet = Image.new("RGBA", (cols * 64, 4 * 64), (0, 0, 0, 0))
    for r, dr in enumerate(dirs):
        fp = d / f"{dr}{folder_name}.png"
        if not fp.exists():
            raise FileNotFoundError(f"Missing {fp}")
        im = Image.open(fp).convert("RGBA")
        max_c = im.width // 64
        idxs = frame_indices if frame_indices is not None else list(range(min(cols, max_c)))
        for c, fi in enumerate(idxs[:cols]):
            fi_c = min(fi, max_c - 1)
            cell = im.crop((fi_c * 64, 0, fi_c * 64 + 64, 64))
            sheet.alpha_composite(cell, (c * 64, r * 64))
    return sheet


def stage_tds_regiments():
    OUT_RACES.mkdir(parents=True, exist_ok=True)
    # 11 distinct chaotic-fantasy regiments from assets2 TopDownSoldiers
    # (out_id, src_base, has_fire, recolor_kwargs)
    specs = [
        ("a2_vanguard_gold", "Vanguard", True, dict(hue_shift=-0.10, sat_mult=1.22, val_mult=1.04, tint_rgb=(0.98, 0.78, 0.28), tint_strength=0.22)),
        ("a2_vanguard_iron", "VanguardGrey", True, dict(sat_mult=1.05, val_mult=0.96, tint_rgb=(0.45, 0.72, 0.96), tint_strength=0.18, glow_eye_col=(0.45, 0.90, 1.0))),
        ("a2_vanguard_blood", "VanguardRed", True, dict(sat_mult=1.28, val_mult=0.92, tint_rgb=(0.92, 0.22, 0.18), tint_strength=0.24, glow_eye_col=(1.0, 0.56, 0.22))),
        ("a2_vanguard_void", "VanguardNavy", True, dict(hue_shift=0.12, sat_mult=1.18, val_mult=0.88, tint_rgb=(0.66, 0.34, 0.94), tint_strength=0.26, glow_eye_col=(0.90, 0.45, 1.0))),
        ("a2_armored_sylvan", "ArmoredSoldier", True, dict(hue_shift=0.05, sat_mult=1.25, val_mult=0.98, tint_rgb=(0.24, 0.80, 0.46), tint_strength=0.22)),
        ("a2_armored_iron", "ArmoredSoldierNavy", True, dict(sat_mult=1.08, val_mult=0.98, tint_rgb=(0.42, 0.68, 0.98), tint_strength=0.18)),
        ("a2_armored_crimson", "ArmoredSoldierRed", True, dict(sat_mult=1.26, val_mult=0.90, tint_rgb=(0.86, 0.26, 0.16), tint_strength=0.22, glow_eye_col=(1.0, 0.72, 0.26))),
        ("a2_rifle_ash", "RifleSoldierGrey", True, dict(sat_mult=0.90, val_mult=0.88, tint_rgb=(0.74, 0.62, 0.78), tint_strength=0.20, glow_eye_col=(1.0, 0.82, 0.38))),
        ("a2_rifle_gold", "RifleSoldier", True, dict(hue_shift=-0.08, sat_mult=1.16, val_mult=1.02, tint_rgb=(0.94, 0.76, 0.30), tint_strength=0.18)),
        ("a2_classic_scout", "ClassicSoldier", False, dict(hue_shift=0.04, sat_mult=1.18, val_mult=1.0, tint_rgb=(0.30, 0.78, 0.46), tint_strength=0.18)),
        ("a2_classic_blight", "ClassicSoldierGrey", False, dict(target_hue=0.28, sat_mult=1.25, val_mult=0.90, keep_skin=False, tint_rgb=(0.46, 0.96, 0.22), tint_strength=0.24, glow_eye_col=(0.68, 1.0, 0.26))),
    ]

    previews = []
    for out_id, src_base, has_fire, rc_kw in specs:
        idle_im = recolor_sprite(pack_tds_4dir(f"{src_base}Idle", "Idle", 4), **rc_kw)
        walk_im = recolor_sprite(pack_tds_4dir(f"{src_base}Walking", "Walking", 8), **rc_kw)
        if has_fire:
            atk_im = recolor_sprite(pack_tds_4dir(f"{src_base}Fire", "Fire", 4), **rc_kw)
        else:
            atk_im = recolor_sprite(pack_tds_4dir(f"{src_base}Walking", "Walking", 4, [0, 2, 4, 6]), **rc_kw)
        idle_im.save(OUT_RACES / f"{out_id}_idle.png", optimize=True)
        walk_im.save(OUT_RACES / f"{out_id}_walk.png", optimize=True)
        atk_im.save(OUT_RACES / f"{out_id}_atk.png", optimize=True)
        previews.append((out_id, idle_im.crop((0, 0, 64, 64)), atk_im.crop((0, 192, 64, 256))))
    return previews


def stage_existing_chaotic_variants():
    # Edit 11 existing character sheets into chaotic-world variations preserving EXACT original dimensions!
    specs = [
        # (out_id, folder, [(src_file, out_file)], recolor_kwargs, cell_w, cell_h, atk_row)
        ("orc_blood", OUT_RACES, [
            ("orc2_idle.png", "orc_blood_idle.png"),
            ("orc2_walk.png", "orc_blood_walk.png"),
            ("orc2_attack.png", "orc_blood_atk.png"),
        ], dict(target_hue=0.015, sat_mult=1.30, val_mult=0.92, keep_skin=False, tint_rgb=(0.90, 0.22, 0.18), tint_strength=0.28, glow_eye_col=(1.0, 0.80, 0.24)), 64, 64, 3),

        ("orc_ash", OUT_RACES, [
            ("orc3_idle.png", "orc_ash_idle.png"),
            ("orc3_walk.png", "orc_ash_walk.png"),
            ("orc3_attack.png", "orc_ash_atk.png"),
        ], dict(sat_mult=0.42, val_mult=0.80, keep_skin=False, tint_rgb=(0.94, 0.42, 0.16), tint_strength=0.24, glow_eye_col=(1.0, 0.62, 0.20)), 64, 64, 3),

        ("vamp_gold", OUT_RACES, [
            ("vamp3_idle.png", "vamp_gold_idle.png"),
            ("vamp3_walk.png", "vamp_gold_walk.png"),
            ("vamp3_attack.png", "vamp_gold_atk.png"),
        ], dict(hue_shift=0.10, sat_mult=1.18, val_mult=1.08, keep_skin=True, tint_rgb=(0.98, 0.82, 0.36), tint_strength=0.24), 64, 64, 3),

        ("vamp_frost", OUT_RACES, [
            ("vamp2_idle.png", "vamp_frost_idle.png"),
            ("vamp2_walk.png", "vamp_frost_walk.png"),
            ("vamp2_attack.png", "vamp_frost_atk.png"),
        ], dict(target_hue=0.56, sat_mult=1.22, val_mult=1.06, keep_skin=False, tint_rgb=(0.48, 0.84, 1.0), tint_strength=0.24), 64, 64, 3),

        ("hakon_ember", OUT_RACES, [
            ("hakon_idle.png", "hakon_ember_idle.png"),
            ("hakon_walk.png", "hakon_ember_walk.png"),
            ("hakon_atk.png", "hakon_ember_atk.png"),
        ], dict(hue_shift=-0.06, sat_mult=1.26, val_mult=0.92, keep_skin=True, tint_rgb=(0.96, 0.44, 0.18), tint_strength=0.28, glow_eye_col=(1.0, 0.78, 0.28)), 56, 56, 3),

        ("cult_blight", OUT_RACES, [
            ("cultist4_idle.png", "cult_blight_idle.png"),
            ("cultist4_walk.png", "cult_blight_walk.png"),
            ("cultist4_pray.png", "cult_blight_pray.png"),
        ], dict(target_hue=0.29, sat_mult=1.25, val_mult=0.94, keep_skin=False, tint_rgb=(0.50, 0.94, 0.26), tint_strength=0.24), 32, 32, 2),

        ("cult_ember", OUT_RACES, [
            ("cultist3_idle.png", "cult_ember_idle.png"),
            ("cultist3_walk.png", "cult_ember_walk.png"),
            ("cultist3_pray.png", "cult_ember_pray.png"),
        ], dict(target_hue=0.04, sat_mult=1.28, val_mult=0.96, keep_skin=False, tint_rgb=(0.98, 0.48, 0.18), tint_strength=0.26), 32, 32, 2),

        ("slime_magma", OUT_ENEMIES, [
            ("slime3_idle.png", "slime_magma_idle.png"),
            ("slime3_walk.png", "slime_magma_walk.png"),
            ("slime3_attack.png", "slime_magma_atk.png"),
        ], dict(target_hue=0.045, sat_mult=1.35, val_mult=1.08, keep_skin=False, tint_rgb=(1.0, 0.48, 0.12), tint_strength=0.34, glow_eye_col=(1.0, 0.92, 0.36)), 64, 64, 3),

        ("slime_void", OUT_ENEMIES, [
            ("slime2_idle.png", "slime_void_idle.png"),
            ("slime2_walk.png", "slime_void_walk.png"),
            ("slime2_attack.png", "slime_void_atk.png"),
        ], dict(target_hue=0.77, sat_mult=1.32, val_mult=0.96, keep_skin=False, tint_rgb=(0.66, 0.26, 0.98), tint_strength=0.30, glow_eye_col=(0.45, 0.96, 1.0)), 64, 64, 3),

        ("champ_chaos", OUT_RACES, [
            ("champ_r0_idle.png", "champ_chaos_idle.png"),
            ("champ_r0_walk.png", "champ_chaos_walk.png"),
            ("champ_r0_atk.png", "champ_chaos_atk.png"),
        ], dict(target_hue=0.99, sat_mult=1.18, val_mult=0.80, keep_skin=True, tint_rgb=(0.88, 0.22, 0.24), tint_strength=0.32, glow_eye_col=(1.0, 0.56, 0.22)), 64, 64, 2),

        ("champ_dawn", OUT_RACES, [
            ("champ_r1_idle.png", "champ_dawn_idle.png"),
            ("champ_r1_walk.png", "champ_dawn_walk.png"),
            ("champ_r1_atk.png", "champ_dawn_atk.png"),
        ], dict(target_hue=0.13, sat_mult=1.12, val_mult=1.12, keep_skin=True, tint_rgb=(1.0, 0.90, 0.50), tint_strength=0.28), 64, 64, 2),
    ]

    previews = []
    for out_id, folder, file_pairs, rc_kw, cw, ch, atk_r in specs:
        idle_p = None
        atk_p = None
        for src_fn, dst_fn in file_pairs:
            sp = folder / src_fn
            if not sp.exists():
                raise FileNotFoundError(f"Missing existing sheet {sp}")
            im = recolor_sprite(Image.open(sp), **rc_kw)
            im.save(folder / dst_fn, optimize=True)
            if "idle" in dst_fn:
                idle_p = im.crop((0, 0, cw, ch))
            if "atk" in dst_fn or "pray" in dst_fn:
                y0 = min(atk_r * ch, max(0, im.height - ch))
                atk_p = im.crop((0, y0, cw, y0 + ch))
        previews.append((out_id, idle_p, atk_p))
    return previews


def build_contact_sheets(props_staged, char_previews):
    SCRATCH.mkdir(parents=True, exist_ok=True)
    # Props sheet
    cols = 5
    cw, ch = 128, 108
    rows = (len(props_staged) + cols - 1) // cols
    sh_p = Image.new("RGBA", (cols * cw, rows * ch), (42, 54, 44, 255))
    dr_p = ImageDraw.Draw(sh_p)
    for i, (name, im) in enumerate(props_staged):
        r, c = divmod(i, cols)
        x0, y0 = c * cw, r * ch
        sc = 2 if max(im.width, im.height) <= 32 else 1
        big = im.resize((im.width * sc, im.height * sc), Image.Resampling.NEAREST)
        big.thumbnail((96, 76), Image.Resampling.NEAREST)
        sh_p.alpha_composite(big, (x0 + (cw - big.width) // 2, y0 + 8))
        dr_p.text((x0 + 6, y0 + 88), name.replace(".png", ""), fill=(242, 232, 200, 255))
    sh_p.save(SCRATCH / "audit_v73_assets2_props.png")

    # Characters sheet (idle + atk/pray side-by-side)
    cols_c = 4
    cw_c, ch_c = 190, 98
    rows_c = (len(char_previews) + cols_c - 1) // cols_c
    sh_c = Image.new("RGBA", (cols_c * cw_c, rows_c * ch_c), (36, 38, 46, 255))
    dr_c = ImageDraw.Draw(sh_c)
    for i, (cid, id_im, ak_im) in enumerate(char_previews):
        r, c = divmod(i, cols_c)
        x0, y0 = c * cw_c, r * ch_c
        dr_c.rectangle([x0 + 4, y0 + 4, x0 + cw_c - 4, y0 + ch_c - 4], outline=(72, 74, 86, 255))
        if id_im is not None:
            big1 = id_im.resize((min(68, id_im.width * (2 if id_im.width <= 32 else 1)), min(68, id_im.height * (2 if id_im.height <= 32 else 1))), Image.Resampling.NEAREST)
            sh_c.alpha_composite(big1, (x0 + 18, y0 + 8))
        if ak_im is not None:
            big2 = ak_im.resize((min(68, ak_im.width * (2 if ak_im.width <= 32 else 1)), min(68, ak_im.height * (2 if ak_im.height <= 32 else 1))), Image.Resampling.NEAREST)
            sh_c.alpha_composite(big2, (x0 + 102, y0 + 8))
        dr_c.text((x0 + 10, y0 + 78), cid, fill=(242, 232, 198, 255))
    sh_c.save(SCRATCH / "audit_v73_all_new_chars.png")


def main():
    props = stage_assets2_props()
    tds_chars = stage_tds_regiments()
    edit_chars = stage_existing_chaotic_variants()
    build_contact_sheets(props, tds_chars + edit_chars)
    print(f"STAGED: {len(props)} assets2 props/trees, {len(tds_chars)} TopDownSoldiers regiments, {len(edit_chars)} chaotic existing-char variants.")
    print(f"Total PNGs written: {len(props) + len(tds_chars)*3 + len(edit_chars)*3}")


if __name__ == "__main__":
    main()
