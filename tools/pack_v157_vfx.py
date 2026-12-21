"""Living Realms v15.7.0 — Dedicated Arena VFX Atlas Packer (Grid-Aware).

Extracts real pixel-art animated VFX strips from read-only New Assets (including
Fire Effect 2.rar via Windows built-in tar.exe), flattens multi-row grids into
clean horizontal strips, shelf-packs into ONE lossless RGBA8 atlas <= 2048x2048
with 2px padding + 1px edge extrusion:
  assets/arena_kitbash/v157_vfx_atlas.png
  assets/arena_kitbash/v157_vfx_atlas.json
"""
import json
import os
import shutil
import subprocess
import tempfile
import zipfile
from PIL import Image, ImageDraw

REPO = r"C:\Users\Neian\Downloads\MyApps\jungle-bonfire"
NEW_ASSETS = r"C:\Users\Neian\Downloads\New Assets"
OUT_DIR = os.path.join(REPO, "assets", "arena_kitbash")
OUT_PNG = os.path.join(OUT_DIR, "v157_vfx_atlas.png")
OUT_JSON = os.path.join(OUT_DIR, "v157_vfx_atlas.json")
MAX_DIM = 2048
PAD = 2


def extrude_paste(atlas: Image.Image, tile: Image.Image, x: int, y: int) -> None:
    atlas.paste(tile, (x, y))
    w, h = tile.size
    if w <= 0 or h <= 0:
        return
    atlas.paste(tile.crop((0, 0, w, 1)), (x, y - 1))
    atlas.paste(tile.crop((0, h - 1, w, h)), (x, y + h))
    atlas.paste(tile.crop((0, 0, 1, h)), (x - 1, y))
    atlas.paste(tile.crop((w - 1, 0, w, h)), (x + w, y))


def flatten_grid(im: Image.Image, cols: int, rows: int, out_cw: int = 0, out_ch: int = 0, max_frames: int = 0, skip_empty: bool = True) -> tuple[Image.Image, int, int, int]:
    w, h = im.size
    cw = max(1, w // cols)
    ch = max(1, h // rows)
    frames = []
    for ry in range(rows):
        for rx in range(cols):
            cell = im.crop((rx * cw, ry * ch, (rx + 1) * cw, (ry + 1) * ch))
            if skip_empty and cell.getbbox() is None:
                continue
            frames.append(cell)
            if max_frames > 0 and len(frames) >= max_frames:
                break
        if max_frames > 0 and len(frames) >= max_frames:
            break
    if not frames:
        frames = [im.crop((0, 0, cw, ch))]
    tcw = out_cw if out_cw > 0 else cw
    tch = out_ch if out_ch > 0 else ch
    strip = Image.new("RGBA", (tcw * len(frames), tch), (0, 0, 0, 0))
    for i, f in enumerate(frames):
        if f.size != (tcw, tch):
            f = f.resize((tcw, tch), Image.NEAREST)
        strip.paste(f, (i * tcw, 0))
    return strip, len(frames), tcw, tch


def open_zip_img(zpath: str, member: str) -> Image.Image | None:
    if not os.path.exists(zpath):
        return None
    with zipfile.ZipFile(zpath) as z:
        ml = member.lower()
        for n in z.namelist():
            if n.lower().endswith(ml) and "__MACOSX" not in n:
                with z.open(n) as f:
                    return Image.open(f).convert("RGBA")
    return None


def load_frames_from_zip_dir(zpath: str, prefix: str, max_h: int = 44, limit: int = 8) -> tuple[Image.Image, int, int, int] | None:
    if not os.path.exists(zpath):
        return None
    with zipfile.ZipFile(zpath) as z:
        names = sorted(
            n for n in z.namelist()
            if n.lower().endswith(".png") and "__MACOSX" not in n and prefix.lower() in n.lower()
        )[:limit]
        if not names:
            return None
        imgs = [Image.open(z.open(n)).convert("RGBA") for n in names]
    min_x, min_y, max_x, max_y = 9999, 9999, 0, 0
    for im in imgs:
        bb = im.getbbox()
        if bb:
            min_x = min(min_x, bb[0])
            min_y = min(min_y, bb[1])
            max_x = max(max_x, bb[2])
            max_y = max(max_y, bb[3])
    if max_x <= min_x or max_y <= min_y:
        return None
    cw = max_x - min_x + 2
    ch = max_y - min_y + 2
    sc = min(1.0, max_h / float(ch)) if ch > max_h else 1.0
    ncw = max(8, int(round(cw * sc)))
    nch = max(8, int(round(ch * sc)))
    strip = Image.new("RGBA", (ncw * len(imgs), nch), (0, 0, 0, 0))
    for i, im in enumerate(imgs):
        crop = im.crop((min_x, min_y, max_x, max_y))
        if sc < 1.0:
            crop = crop.resize((ncw, nch), Image.NEAREST)
        strip.paste(crop, (i * ncw, 0))
    return strip, len(imgs), ncw, nch


def make_proc_strip(kind: str, frames: int, cw: int, ch: int) -> Image.Image:
    strip = Image.new("RGBA", (cw * frames, ch), (0, 0, 0, 0))
    d = ImageDraw.Draw(strip)
    cx, cy = cw // 2, ch // 2
    for i in range(frames):
        ox = i * cw
        t = i / max(1, frames - 1)
        if kind == "heal_ring":
            r = int(6 + t * (cw * 0.42))
            a = int(235 * (1.0 - t * 0.72))
            d.ellipse((ox + cx - r, cy - r // 2, ox + cx + r, cy + r // 2), outline=(96, 224, 255, a), width=2)
            for k in range(4):
                py = int(cy - t * 12 - k * 3)
                px = ox + cx + ((k * 7 + i * 3) % 16) - 8
                d.rectangle((px, py, px + 2, py + 3), fill=(195, 248, 255, a))
        elif kind == "ward_dome":
            a = int(170 * (0.65 + 0.35 * (1.0 - t)))
            r = int(cw * 0.38)
            d.ellipse((ox + cx - r, cy - r, ox + cx + r, cy + r), outline=(140, 232, 255, a), fill=(80, 190, 245, a // 4), width=2)
        elif kind == "gravity_vortex":
            r = int((1.0 - t * 0.72) * (cw * 0.44))
            a = int(230 * (0.4 + 0.6 * (1.0 - t)))
            d.ellipse((ox + cx - r, cy - r // 2, ox + cx + r, cy + r // 2), outline=(190, 120, 255, a), width=3)
            d.ellipse((ox + cx - max(2, r // 2), cy - max(2, r // 4), ox + cx + max(2, r // 2), cy + max(2, r // 4)), outline=(235, 210, 255, a), width=2)
        elif kind == "shockwave":
            r = int(6 + t * (cw * 0.44))
            a = int(245 * (1.0 - t))
            d.ellipse((ox + cx - r, cy - r // 3, ox + cx + r, cy + r // 3), outline=(255, 215, 120, a), width=3)
            d.ellipse((ox + cx - max(2, r - 4), cy - max(2, r // 3 - 2), ox + cx + max(2, r - 4), cy + max(2, r // 3 - 2)), outline=(255, 248, 210, a // 2), width=1)
        elif kind == "smoke_dash":
            r = int(5 + (1.0 - t * 0.5) * 11)
            a = int(210 * (1.0 - t))
            for k in range(3):
                px = ox + cx + (k - 1) * int(5 + t * 5)
                py = cy + ((k % 2) * 3 - 2)
                d.ellipse((px - r // 2, py - r // 2, px + r // 2, py + r // 2), fill=(195, 225, 215, a))
        elif kind == "slash_arc":
            a = int(255 * (1.0 - t * 0.65))
            start = -65 + int(t * 25)
            end = 65 + int(t * 35)
            d.arc((ox + 4, 4, ox + cw - 4, ch - 4), start=start, end=end, fill=(255, 248, 220, a), width=max(2, int(6 * (1.0 - t * 0.6))))
            d.arc((ox + 7, 7, ox + cw - 7, ch - 7), start=start, end=end, fill=(255, 198, 92, a), width=2)
        elif kind == "arcane_nova":
            r = int(4 + t * (cw * 0.43))
            a = int(245 * (1.0 - t))
            d.ellipse((ox + cx - r, cy - r, ox + cx + r, cy + r), outline=(170, 120, 255, a), width=3)
            d.ellipse((ox + cx - max(2, r // 2), cy - max(2, r // 2), ox + cx + max(2, r // 2), cy + max(2, r // 2)), fill=(238, 220, 255, a))
        elif kind == "soul_orb":
            r = int(7 + (1 if i % 2 == 0 else -1))
            d.ellipse((ox + cx - r - 2, cy - r - 2, ox + cx + r + 2, cy + r + 2), fill=(120, 48, 175, 120))
            d.ellipse((ox + cx - r, cy - r, ox + cx + r, cy + r), fill=(210, 150, 255, 235))
            d.ellipse((ox + cx - 3, cy - 3, ox + cx + 3, cy + 3), fill=(250, 240, 255, 255))
        elif kind == "hit_spark":
            r = int(4 + t * (cw * 0.40))
            a = int(255 * (1.0 - t))
            d.line((ox + cx - r, cy, ox + cx + r, cy), fill=(255, 244, 190, a), width=2)
            d.line((ox + cx, cy - r, ox + cx, cy + r), fill=(255, 244, 190, a), width=2)
            d.line((ox + cx - r // 2, cy - r // 2, ox + cx + r // 2, cy + r // 2), fill=(255, 180, 72, a), width=1)
            d.line((ox + cx - r // 2, cy + r // 2, ox + cx + r // 2, cy - r // 2), fill=(255, 180, 72, a), width=1)
    return strip


def main() -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    clips: dict[str, tuple[Image.Image, int, int, int, float]] = {}

    # 1. Fire Effect 2.rar via built-in Windows tar.exe
    rar_path = os.path.join(NEW_ASSETS, "Fire Effect 2.rar")
    if os.path.exists(rar_path) and shutil.which("tar"):
        tmp = tempfile.mkdtemp(prefix="v157_fire_")
        try:
            r = subprocess.run(["tar", "-xf", rar_path, "-C", tmp], capture_output=True, text=True)
            if r.returncode == 0:
                p1 = os.path.join(tmp, "Fire Effect 2", "Explosion SpriteSheet.png")
                if os.path.exists(p1):
                    st, nf, cw, ch = flatten_grid(Image.open(p1).convert("RGBA"), 4, 4, 48, 48)
                    clips["fire_explosion"] = (st, nf, cw, ch, 16.0)
                p2 = os.path.join(tmp, "Fire Effect 2", "Explosion 2 SpriteSheet.png")
                if os.path.exists(p2):
                    st, nf, cw, ch = flatten_grid(Image.open(p2).convert("RGBA"), 18, 1, 48, 48, 14)
                    clips["fire_blast_2"] = (st, nf, cw, ch, 16.0)
        finally:
            shutil.rmtree(tmp, ignore_errors=True)

    # 2. Pack-native grids from New Assets zips (exact verified dimensions!)
    z_golem = os.path.join(NEW_ASSETS, "Mecha-stone Golem 0.1.zip")
    z_exec = os.path.join(NEW_ASSETS, "Undead executioner.zip")
    z_hunt = os.path.join(NEW_ASSETS, "Huntress 2.zip")
    z_mon = os.path.join(NEW_ASSETS, "Monster_Creatures_Fantasy(Version 1.3).zip")
    z_blade = os.path.join(NEW_ASSETS, "Elementals_metal_bladekeeper_FREE_v1.1.zip")

    im_laser = open_zip_img(z_golem, "Laser_sheet.png")
    if im_laser:
        st, nf, cw, ch = flatten_grid(im_laser, 1, 15, 96, 32, 10)
        clips["golem_laser"] = (st, nf, cw, ch, 14.0)

    im_arm = open_zip_img(z_golem, "arm_projectile_glowing.png")
    if im_arm:
        st, nf, cw, ch = flatten_grid(im_arm, 3, 3, 40, 40, 6)
        clips["golem_arm_proj"] = (st, nf, cw, ch, 12.0)

    im_sa = open_zip_img(z_exec, "summonAppear.png")
    if im_sa:
        st, nf, cw, ch = flatten_grid(im_sa, 3, 2, 48, 48)
        clips["summon_portal"] = (st, nf, cw, ch, 12.0)

    im_sd = open_zip_img(z_exec, "summonDeath.png")
    if im_sd:
        st, nf, cw, ch = flatten_grid(im_sd, 3, 2, 48, 48)
        clips["summon_death"] = (st, nf, cw, ch, 14.0)

    im_arr = open_zip_img(z_hunt, "Arrow/Move.png")
    if im_arr:
        st, nf, cw, ch = flatten_grid(im_arr, 2, 1, 24, 6, 0, False)
        clips["hunt_arrow"] = (st, nf, cw, ch, 14.0)

    im_eye = open_zip_img(z_mon, "Flying eye/projectile_sprite.png")
    if im_eye:
        st, nf, cw, ch = flatten_grid(im_eye, 8, 1, 28, 28)
        clips["eye_orb"] = (st, nf, cw, ch, 12.0)

    for key, mem in [("blade_proj", "projectile_throw.png"), ("snare_throw", "trap_throw.png")]:
        im_b = open_zip_img(z_blade, mem)
        if im_b:
            bb = im_b.getbbox()
            if bb:
                im_b = im_b.crop(bb)
            clips[key] = (im_b, 1, im_b.size[0], im_b.size[1], 12.0)

    for key, pref in [("snare_trap", "trap_land/trap_land_"), ("blade_impact", "projectile_land/projectile_land_")]:
        res = load_frames_from_zip_dir(z_blade, pref, 32, 6)
        if res:
            clips[key] = (res[0], res[1], res[2], res[3], 14.0)

    # 3. Clean procedural crisp pixel VFX strips for archetype skills lacking standalone sheets
    for key, nfr, cw, ch, fps in [
        ("heal_ring", 6, 48, 32, 12.0),
        ("ward_dome", 6, 48, 48, 10.0),
        ("gravity_vortex", 6, 56, 32, 14.0),
        ("shockwave", 6, 64, 32, 16.0),
        ("smoke_dash", 6, 40, 32, 16.0),
        ("slash_arc", 5, 48, 48, 18.0),
        ("arcane_nova", 6, 48, 48, 16.0),
        ("soul_orb", 4, 28, 28, 12.0),
        ("hit_spark", 5, 36, 36, 20.0),
    ]:
        clips[key] = (make_proc_strip(key, nfr, cw, ch), nfr, cw, ch, fps)

    # 4. Shelf-pack into ONE <= 2048x2048 RGBA8 atlas with 2px pad + 1px extrusion
    items = sorted(clips.items(), key=lambda kv: -kv[1][0].size[1])
    cur_x, cur_y, shelf_h = PAD, PAD, 0
    max_w_used = 0
    placed: dict[str, dict] = {}
    for key, (im, nfr, cw, ch, fps) in items:
        w, h = im.size
        if cur_x + w + PAD > 1024:
            cur_x = PAD
            cur_y += shelf_h + PAD * 2
            shelf_h = 0
        placed[key] = {"x": cur_x, "y": cur_y, "w": w, "h": h, "cw": cw, "ch": ch, "frames": nfr, "fps": fps}
        cur_x += w + PAD * 2
        max_w_used = max(max_w_used, cur_x)
        shelf_h = max(shelf_h, h)

    atlas_w = min(MAX_DIM, max(64, max_w_used))
    atlas_h = min(MAX_DIM, max(64, cur_y + shelf_h + PAD))
    atlas = Image.new("RGBA", (atlas_w, atlas_h), (0, 0, 0, 0))
    for key, (im, _nfr, _cw, _ch, _fps) in items:
        p = placed[key]
        extrude_paste(atlas, im, p["x"], p["y"])

    atlas.save(OUT_PNG, "PNG", optimize=True)
    meta = {
        "version": "15.7.0",
        "atlas": "v157_vfx_atlas.png",
        "width": atlas_w,
        "height": atlas_h,
        "clips": placed,
    }
    with open(OUT_JSON, "w", encoding="utf-8") as f:
        json.dump(meta, f, indent=2)
    print(f"PACKED {OUT_PNG}: {atlas_w}x{atlas_h} ({os.path.getsize(OUT_PNG)/1024:.1f} KB), {len(placed)} clips")
    for k, p in placed.items():
        print(f"  - {k:16s}: {p['frames']}f @ {p['cw']}x{p['ch']} ({p['fps']:.0f}fps)")


if __name__ == "__main__":
    main()
