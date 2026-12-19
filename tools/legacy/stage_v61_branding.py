"""Stage Living Realms v6.1.0 opening splash art & Android launcher/adaptive icons."""
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFont

ART = r"C:\Users\Neian\.gemini\antigravity\brain\9dbfb5a4-7e58-441f-946d-be1407137ff5"
JB = r"c:\Users\Neian\Downloads\MyApps\jungle-bonfire"
BRAND = os.path.join(JB, "assets", "branding")
os.makedirs(BRAND, exist_ok=True)


def center_zoom(im: Image.Image, zoom: float, out_sz: int) -> Image.Image:
    w, h = im.size
    side = int(round(min(w, h) / zoom))
    x0 = (w - side) // 2
    y0 = (h - side) // 2
    return im.crop((x0, y0, x0 + side, y0 + side)).resize((out_sz, out_sz), Image.Resampling.LANCZOS)


def main() -> None:
    splash_src = Image.open(os.path.join(ART, "living_realms_splash_1797664516910.jpg")).convert("RGB")
    icon_src = Image.open(os.path.join(ART, "icon_raw_1797664571087.jpg")).convert("RGB")
    print("RAW SIZES:", "splash=", splash_src.size, "icon=", icon_src.size)

    # 1. Splash BG (1280x720 center-crop cover fit)
    sw, sh = splash_src.size
    target_ar = 1280.0 / 720.0
    src_ar = sw / sh
    if src_ar > target_ar:
        nw = int(round(sh * target_ar))
        x0 = (sw - nw) // 2
        splash_crop = splash_src.crop((x0, 0, x0 + nw, sh))
    else:
        nh = int(round(sw / target_ar))
        y0 = (sh - nh) // 2
        splash_crop = splash_src.crop((0, y0, sw, y0 + nh))
    splash_1280 = splash_crop.resize((1280, 720), Image.Resampling.LANCZOS)
    splash_1280.save(os.path.join(BRAND, "splash_bg.png"), optimize=True)

    # 2. Legacy / Master Icons (1.18x zoom fills launcher boldly!)
    icon_512 = center_zoom(icon_src, 1.18, 512).convert("RGBA")
    icon_512.save(os.path.join(JB, "icon.png"), optimize=True)
    icon_192 = center_zoom(icon_src, 1.18, 192).convert("RGBA")
    icon_192.save(os.path.join(BRAND, "icon_192.png"), optimize=True)

    # 3. Android Adaptive Icon (432x432):
    # Background = pure deep sapphire-obsidian radial glow matching outer edge color
    arr_i = np.array(icon_src, dtype=np.float32)
    edge_col = np.median(np.concatenate([arr_i[0], arr_i[-1], arr_i[:, 0], arr_i[:, -1]], axis=0), axis=0)
    print("ICON EDGE COL RGB:", np.round(edge_col, 1))
    yy, xx = np.mgrid[0:432, 0:432]
    rr = np.sqrt(((xx - 215.5) / 216.0) ** 2 + ((yy - 215.5) / 216.0) ** 2)
    bg = np.zeros((432, 432, 4), dtype=np.uint8)
    center_glow = np.clip(1.0 - rr * 0.9, 0.0, 1.0) ** 1.8
    bg_rgb = np.clip(edge_col[None, None, :] + center_glow[:, :, None] * np.array([10.0, 26.0, 34.0]), 0, 255)
    bg[:, :, :3] = bg_rgb.astype(np.uint8)
    bg[:, :, 3] = 255
    bg_img = Image.fromarray(bg, "RGBA")
    bg_img.save(os.path.join(BRAND, "icon_adaptive_bg.png"), optimize=True)

    # Foreground = compass-crown scaled to 0.86 so ALL compass spikes & crown breathe cleanly inside the 66% circle mask!
    fg_scaled_sz = int(round(432 * 0.86))
    fg_inner = icon_src.resize((fg_scaled_sz, fg_scaled_sz), Image.Resampling.LANCZOS).convert("RGBA")
    fg_src = Image.new("RGBA", (432, 432), (0, 0, 0, 0))
    pad_fg = (432 - fg_scaled_sz) // 2
    fg_src.paste(fg_inner, (pad_fg, pad_fg))
    fg_arr = np.array(fg_src, dtype=np.float32)
    r_px = rr * 216.0
    soft_a = np.clip((164.0 - r_px) / 30.0, 0.0, 1.0)
    fg_arr[:, :, 3] = fg_arr[:, :, 3] * soft_a
    fg_img = Image.fromarray(fg_arr.astype(np.uint8), "RGBA")
    fg_img.save(os.path.join(BRAND, "icon_adaptive_fg.png"), optimize=True)

    # 4. Audit Sheet: Icon masks (full 512, Circle 66%, Squircle, 96px, 48px) + Splash layout mockup
    canvas = Image.new("RGBA", (1100, 740), (16, 18, 22, 255))
    dr = ImageDraw.Draw(canvas)
    dr.text((16, 10), "Living Realms v6.1.0 - Branding Audit (APK Icon Masks + 1280x720 Splash Screen)", fill=(248, 220, 130, 255))

    comp = Image.alpha_composite(bg_img, fg_img)

    dr.text((20, 42), "icon.png (512px)", fill=(210, 200, 180, 255))
    canvas.alpha_composite(icon_512.resize((180, 180), Image.Resampling.LANCZOS), (20, 62))

    def crop_safe(im: Image.Image, out_sz: int) -> Image.Image:
        c0 = (432 - 288) // 2
        return im.crop((c0, c0, c0 + 288, c0 + 288)).resize((out_sz, out_sz), Image.Resampling.LANCZOS)

    circ_base = crop_safe(comp, 180)
    circ_mask = Image.new("L", (180, 180), 0)
    ImageDraw.Draw(circ_mask).ellipse((0, 0, 179, 179), fill=255)
    dr.text((225, 42), "Android Circle (66%)", fill=(210, 200, 180, 255))
    canvas.paste(circ_base, (225, 62), circ_mask)

    sq_base = crop_safe(comp, 180)
    sq_mask = Image.new("L", (180, 180), 0)
    ImageDraw.Draw(sq_mask).rounded_rectangle((0, 0, 179, 179), radius=40, fill=255)
    dr.text((430, 42), "Squircle / Rounded", fill=(210, 200, 180, 255))
    canvas.paste(sq_base, (430, 62), sq_mask)

    dr.text((640, 42), "Launcher 96px / 48px", fill=(210, 200, 180, 255))
    c96 = crop_safe(comp, 96)
    m96 = Image.new("L", (96, 96), 0)
    ImageDraw.Draw(m96).rounded_rectangle((0, 0, 95, 95), radius=22, fill=255)
    canvas.paste(c96, (640, 74), m96)

    c48 = crop_safe(comp, 48)
    m48 = Image.new("L", (48, 48), 0)
    ImageDraw.Draw(m48).rounded_rectangle((0, 0, 47, 47), radius=11, fill=255)
    canvas.paste(c48, (760, 98), m48)

    # Splash mockup (896x504 = 0.7x of 1280x720)
    sp_prev = splash_1280.resize((896, 504), Image.Resampling.LANCZOS).convert("RGBA")
    scrim = Image.new("RGBA", (896, 504), (0, 0, 0, 0))
    sd = ImageDraw.Draw(scrim)
    for y in range(280, 504):
        t = (y - 280) / 224.0
        sd.line((0, y, 896, y), fill=(8, 7, 10, int(208 * (t ** 1.4))))
    sp_prev = Image.alpha_composite(sp_prev, scrim)
    try:
        f_title = ImageFont.truetype(os.path.join(JB, "assets", "fonts", "Cinzel-Variable.ttf"), 46)
        f_sub = ImageFont.truetype(os.path.join(JB, "assets", "fonts", "Inter-Variable.ttf"), 14)
    except Exception:
        f_title = ImageFont.load_default()
        f_sub = ImageFont.load_default()
    sp_d = ImageDraw.Draw(sp_prev)
    title = "LIVING REALMS"
    bb = sp_d.textbbox((0, 0), title, font=f_title)
    tx = (896 - (bb[2] - bb[0])) // 2
    sp_d.text((tx + 2, 362), title, fill=(8, 6, 4, 220), font=f_title)
    sp_d.text((tx, 360), title, fill=(252, 220, 114, 255), font=f_title)
    bx0, by0, bx1, by1 = 228, 434, 668, 448
    sp_d.rounded_rectangle((bx0 - 2, by0 - 2, bx1 + 2, by1 + 2), radius=5, fill=(18, 14, 10, 235), outline=(228, 182, 78, 255), width=2)
    sp_d.rounded_rectangle((bx0 + 2, by0 + 2, bx0 + 300, by1 - 2), radius=3, fill=(242, 196, 86, 255))
    stxt = "Awakening 12 Realms & Building Capitals...   68%"
    sb = sp_d.textbbox((0, 0), stxt, font=f_sub)
    sp_d.text(((896 - (sb[2] - sb[0])) // 2, 458), stxt, fill=(236, 226, 200, 235), font=f_sub)

    dr.text((20, 260), "Splash & Loading Screen Layout Preview (1280x720)", fill=(210, 200, 180, 255))
    canvas.alpha_composite(sp_prev, (20, 280))

    for nm in ("splash_bg.png", "icon_192.png", "icon_adaptive_bg.png", "icon_adaptive_fg.png"):
        fp = os.path.join(BRAND, nm)
        print(f"  {nm}: {Image.open(fp).size} ({os.path.getsize(fp) / 1024:.1f} KB)")
    ic_fp = os.path.join(JB, "icon.png")
    print(f"  icon.png: {Image.open(ic_fp).size} ({os.path.getsize(ic_fp) / 1024:.1f} KB)")

    out = os.path.join(ART, "audit_v61_branding.png")
    canvas.save(out)
    print("SAVED AUDIT:", out)


if __name__ == "__main__":
    main()
