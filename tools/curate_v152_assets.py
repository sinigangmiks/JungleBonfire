#!/usr/bin/env python3
"""Curates fonts and studio audio for Living Realms v15.2.0.

Extracts lightweight static TTF fonts and transcodes/copies curated CC0 &
commercial-free audio from ../incoming_assets into assets/fonts/ and
assets/audio/, keeping total newly added bytes well under 10 MB.
"""

from __future__ import annotations

import os
import shutil
import subprocess
import sys
import zipfile
from pathlib import Path
from typing import List, Optional, Tuple

import imageio_ffmpeg

ROOT = Path(__file__).resolve().parent.parent
INCOMING = ROOT.parent / "incoming_assets"
FONTS_OUT = ROOT / "assets" / "fonts"
AUDIO_OUT = ROOT / "assets" / "audio"
CREDITS_PATH = ROOT / "CREDITS.txt"

FFMPEG = imageio_ffmpeg.get_ffmpeg_exe()
MAX_TOTAL_BYTES = 10 * 1024 * 1024  # 10 MB hard constraint


def run_ffmpeg_ogg(
    src: Path,
    dst: Path,
    bitrate: str = "64k",
    start: Optional[float] = None,
    duration: Optional[float] = None,
    fade_in: float = 0.0,
    fade_out: float = 0.0,
    loudnorm: bool = False,
    mono: bool = True,
    rate: int = 44100,
    trim_silence: bool = False,
    extra_af: Optional[str] = None,
) -> int:
    dst.parent.mkdir(parents=True, exist_ok=True)
    if not src.is_file():
        raise FileNotFoundError(f"Missing source audio: {src}")
    cmd: List[str] = [FFMPEG, "-y", "-hide_banner", "-loglevel", "error"]
    if start is not None:
        cmd += ["-ss", f"{start:.3f}"]
    cmd += ["-i", str(src)]
    if duration is not None:
        cmd += ["-t", f"{duration:.3f}"]

    af_parts: List[str] = []
    if trim_silence:
        af_parts.append("silenceremove=start_periods=1:start_threshold=-48dB:start_silence=0.01")
    if extra_af:
        af_parts.append(extra_af)
    if fade_in > 0.0:
        af_parts.append(f"afade=t=in:st=0:d={fade_in:.3f}")
    if fade_out > 0.0 and duration is not None:
        fo_st = max(0.0, duration - fade_out)
        af_parts.append(f"afade=t=out:st={fo_st:.3f}:d={fade_out:.3f}")
    if loudnorm:
        af_parts.append("dynaudnorm=f=150:g=11:p=0.90")
    if af_parts:
        cmd += ["-af", ",".join(af_parts)]

    cmd += [
        "-vn",
        "-ac", "1" if mono else "2",
        "-ar", str(rate),
        "-c:a", "libvorbis",
        "-b:a", bitrate,
        str(dst),
    ]
    res = subprocess.run(cmd, capture_output=True, text=True)
    if res.returncode != 0:
        raise RuntimeError(f"ffmpeg failed for {src} -> {dst}:\n{res.stderr}")
    return dst.stat().st_size


def copy_ogg(src: Path, dst: Path) -> int:
    dst.parent.mkdir(parents=True, exist_ok=True)
    if not src.is_file():
        raise FileNotFoundError(f"Missing source ogg: {src}")
    shutil.copy2(src, dst)
    return dst.stat().st_size


def extract_zip_member(zip_path: Path, member: str, dst: Path) -> int:
    dst.parent.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(zip_path, "r") as zf:
        data = zf.read(member)
    dst.write_bytes(data)
    return len(data)


def main() -> int:
    if not INCOMING.is_dir():
        print(f"ERROR: incoming_assets not found at {INCOMING}")
        return 1

    created: List[Tuple[Path, int]] = []

    # 1. Static TTF fonts
    fonts_dir = INCOMING / "fonts"
    font_specs = [
        (fonts_dir / "Cinzel.zip", "static/Cinzel-Bold.ttf", FONTS_OUT / "display_bold.ttf"),
        (fonts_dir / "Alegreya,Crimson_Pro.zip", "Crimson_Pro/static/CrimsonPro-Medium.ttf", FONTS_OUT / "body_regular.ttf"),
        (fonts_dir / "Alegreya,Crimson_Pro.zip", "Crimson_Pro/static/CrimsonPro-Bold.ttf", FONTS_OUT / "body_bold.ttf"),
        (fonts_dir / "alagard.zip", "alagard.ttf", FONTS_OUT / "pixel_combat.ttf"),
    ]
    for zpath, member, out_p in font_specs:
        sz = extract_zip_member(zpath, member, out_p)
        created.append((out_p, sz))
        print(f"  [FONT] {out_p.relative_to(ROOT)} ({sz // 1024} KB)")

    # Also save Crimson Pro OFL license text alongside existing Cinzel/Inter OFL files
    extract_zip_member(fonts_dir / "Alegreya,Crimson_Pro.zip", "Crimson_Pro/OFL.txt", FONTS_OUT / "CrimsonPro-OFL.txt")

    # 2. Music (5 curated medieval/fantasy tracks, 44.1kHz mono OGG @ 56 kbps, ~90-105s seamless loops)
    pf_loops = INCOMING / "Pixel Fantasy 30 Tracks Music Pack" / "Loops" / "ogg"
    music_specs = [
        ("overworld_peace_1.ogg", pf_loops / "13. The Forgotten Grove.ogg", 96.0, "56k"),
        ("overworld_peace_2.ogg", pf_loops / "21. The Silent Lake.ogg", 96.0, "56k"),
        ("world_war.ogg", pf_loops / "12. March of Iron.ogg", 92.0, "56k"),
        ("coliseum_battle_1.ogg", pf_loops / "24. Blood and Honor.ogg", 92.0, "60k"),
        ("coliseum_victory.ogg", pf_loops / "17. Hymn of Valor.ogg", 72.0, "56k"),
    ]
    for name, src, dur, br in music_specs:
        dst = AUDIO_OUT / "music" / name
        sz = run_ffmpeg_ogg(src, dst, bitrate=br, start=0.0, duration=dur, fade_in=1.2, fade_out=2.2)
        created.append((dst, sz))
        print(f"  [MUSIC] {dst.relative_to(ROOT)} ({sz // 1024} KB)")

    # 3. Ambience (3 compact seamless-ish beds, 44.1kHz mono OGG @ 48 kbps)
    amb_specs = [
        ("amb_wind.ogg", INCOMING / "Minifantasy_Forgotten_Plains_SFX" / "14_Wind_loop.wav", 1.0, 20.0, "48k"),
        ("amb_ocean.ogg", INCOMING / "Minifantasy_Forgotten_Plains_SFX" / "09_Water_1_loop.wav", 1.0, 20.0, "48k"),
        ("amb_town.ogg", INCOMING / "Sonniss.com-GDC2026-GameAudioBundle4of5" / "Sonik Sound Library - Spanish Wallas" / "CRWDWalla_Crowd, Walla, Dense Immersive Group of Adults, After or Befor a Show, Exterior, Spanish-Stereo_KSL_KS014.wav", 4.0, 18.0, "48k"),
    ]
    for name, src, st, dur, br in amb_specs:
        dst = AUDIO_OUT / "ambience" / name
        sz = run_ffmpeg_ogg(src, dst, bitrate=br, start=st, duration=dur, fade_in=0.8, fade_out=0.8, loudnorm=True)
        created.append((dst, sz))
        print(f"  [AMB] {dst.relative_to(ROOT)} ({sz // 1024} KB)")

    # 4. UI SFX (Kenney CC0 + UI Soundpack + RPG Audio + Shapeforms)
    k_ui = INCOMING / "kenney_interface-sounds" / "Audio"
    k_rpg = INCOMING / "kenney_rpg-audio" / "Audio"
    k_imp = INCOMING / "kenney_impact-sounds" / "Audio"
    ui_sp = INCOMING / "UI Soundpack" / "UI Soundpack" / "OGG"
    sf_base = INCOMING / "Shapeforms Audio Free Sound Effects" / "Shapeforms Audio Free Sound Effects"
    rpg_e = INCOMING / "RPG_Essentials_Free"
    mf_d = INCOMING / "Minifantasy_Dungeon_SFX"
    mf_p = INCOMING / "Minifantasy_Forgotten_Plains_SFX"

    # Prefer direct copy for tiny CC0 Kenney OGGs
    ui_copy_specs = [
        ("click_1.ogg", ui_sp / "Wood Block1.ogg"),
        ("click_2.ogg", ui_sp / "Wood Block2.ogg"),
        ("hover.ogg", k_ui / "tick_001.ogg"),
        ("drawer_open.ogg", k_rpg / "bookOpen.ogg"),
        ("drawer_close.ogg", k_rpg / "bookClose.ogg"),
        ("tab.ogg", k_rpg / "bookFlip1.ogg"),
        ("coin.ogg", k_rpg / "handleCoins.ogg"),
        ("save.ogg", k_ui / "confirmation_002.ogg"),
        ("era_chime.ogg", k_imp / "impactBell_heavy_001.ogg"),
        ("grasp_pick.ogg", k_rpg / "cloth1.ogg"),
        ("grasp_drop.ogg", k_rpg / "dropLeather.ogg"),
    ]
    for name, src in ui_copy_specs:
        dst = AUDIO_OUT / "sfx" / "ui" / name
        sz = copy_ogg(src, dst)
        created.append((dst, sz))
        print(f"  [UI] {dst.relative_to(ROOT)} ({max(1, sz // 1024)} KB)")

    # 5. World SFX (powers, horn, city founding)
    world_specs = [
        ("meteor.ogg", rpg_e / "8_Atk_Magic_SFX" / "04_Fire_explosion_04_medium.wav", None, 1.4, False, "64k"),
        ("lightning.ogg", rpg_e / "8_Atk_Magic_SFX" / "18_Thunder_02.wav", None, 1.8, False, "64k"),
        ("quake.ogg", rpg_e / "8_Atk_Magic_SFX" / "30_Earth_02.wav", None, 1.6, False, "64k"),
        ("bless.ogg", rpg_e / "8_Buffs_Heals_SFX" / "02_Heal_02.wav", None, 1.2, False, "64k"),
        ("war_horn.ogg", INCOMING / "Sonniss.com-GDC2026-GameAudioBundle3of5" / "Jake Fielding - Cinematic Horn Braams" / "DSGNBram____Cinematic Horn Braam, Epic, Cinematic, Dark, Instrument, Huge-32.wav", 0.2, 2.4, True, "64k"),
        ("city_founded.ogg", INCOMING / "Sonniss.com-GDC2026-GameAudioBundle3of5" / "Ivo Vicic - Church Bells" / "04 Church Bells, Near Distance, In Church Tower-3 Different Bell 02.wav", 1.0, 2.2, True, "64k"),
    ]
    for name, src, st, dur, ln, br in world_specs:
        dst = AUDIO_OUT / "sfx" / "world" / name
        sz = run_ffmpeg_ogg(src, dst, bitrate=br, start=st, duration=dur, fade_in=0.02, fade_out=0.35, loudnorm=ln)
        created.append((dst, sz))
        print(f"  [WORLD] {dst.relative_to(ROOT)} ({sz // 1024} KB)")

    # 6. Arena SFX (impact variations, parry, bows, spells, dodge, crit, KO, crowd, lava)
    arena_transcode_specs = [
        ("sword_hit_1.ogg", mf_d / "26_sword_hit_1.wav", None, 0.55, False, "64k"),
        ("sword_hit_2.ogg", mf_d / "26_sword_hit_2.wav", None, 0.55, False, "64k"),
        ("sword_hit_3.ogg", mf_d / "26_sword_hit_3.wav", None, 0.55, False, "64k"),
        ("heavy_hit_1.ogg", sf_base / "Hit and Punch Preview" / "AUDIO" / "PUNCH_DESIGNED_HEAVY_23.wav", None, 0.65, False, "64k"),
        ("heavy_hit_2.ogg", sf_base / "Hit and Punch Preview" / "AUDIO" / "PUNCH_DESIGNED_HEAVY_74.wav", None, 0.65, False, "64k"),
        ("bow_release_1.ogg", mf_d / "27_sword_miss_1.wav", None, 0.45, False, "64k"),
        ("bow_release_2.ogg", mf_d / "27_sword_miss_2.wav", None, 0.45, False, "64k"),
        ("arrow_hit_1.ogg", rpg_e / "10_Battle_SFX" / "15_Impact_flesh_02.wav", None, 0.45, False, "64k"),
        ("arrow_hit_2.ogg", rpg_e / "10_Battle_SFX" / "77_flesh_02.wav", None, 0.45, False, "64k"),
        ("spell_cast_1.ogg", sf_base / "Arcane Activations Preview" / "AUDIO" / "Arcane Beacon.wav", None, 0.90, False, "64k"),
        ("spell_cast_2.ogg", sf_base / "Arcane Activations Preview" / "AUDIO" / "Glyph Activation Light 01.wav", None, 0.90, False, "64k"),
        ("spell_hit_1.ogg", rpg_e / "8_Atk_Magic_SFX" / "13_Ice_explosion_01.wav", None, 0.85, False, "64k"),
        ("spell_hit_2.ogg", rpg_e / "8_Atk_Magic_SFX" / "22_Water_02.wav", None, 0.85, False, "64k"),
        ("dodge_whoosh.ogg", sf_base / "Hack and Slash Melee Combat Preview" / "Whoosh Short Light 03.wav", None, 0.45, False, "64k"),
        ("crit_impact.ogg", sf_base / "Hack and Slash Melee Combat Preview" / "Blade Metal Impact Recoil 01.wav", None, 0.85, True, "64k"),
        ("ko_boom.ogg", sf_base / "Dystopia – Ambience and Drone Preview" / "AUDIO" / "SUB_DROP_DEEP.wav", None, 1.4, False, "64k"),
        ("bout_horn.ogg", INCOMING / "Sonniss.com-GDC2026-GameAudioBundle3of5" / "Jake Fielding - Cinematic Horn Braams" / "DSGNBram____Cinematic Horn Braam, Epic, Cinematic, Dark, Instrument, Huge-67.wav", 0.1, 1.9, True, "64k"),
        ("crowd_cheer_1.ogg", INCOMING / "Sonniss.com-GDC2026-GameAudioBundle4of5" / "Sonik Sound Library - Spanish Crowds" / "CRWDCheer_Small Club, 50 People, Crowd, Spanish, Cheering and Applause-Surround_KSL_KS015.wav", 2.0, 2.2, True, "56k"),
        ("crowd_cheer_2.ogg", INCOMING / "Sonniss.com-GDC2026-GameAudioBundle4of5" / "Sonik Sound Library - Spanish Crowds" / "CRWDCheer_Small Club, 50 People, Crowd, Spanish, Cheering and Applause-Surround_KSL_KS015.wav", 9.0, 2.2, True, "56k"),
        ("crowd_gasp.ogg", INCOMING / "Sonniss.com-GDC2026-GameAudioBundle2of5" / "Epic Stock Media - AAA Game Character Police Officer" / "HMNBrth_Police Officer Gasp Vocal Male Shocked Alert 1.wav", 0.0, 0.75, True, "64k"),
        ("lava_vent.ogg", rpg_e / "8_Atk_Magic_SFX" / "46_Poison_01.wav", None, 1.0, False, "64k"),
    ]
    # Note: handle encoding mismatch in Shapeforms Dystopia en-dash directory if present
    fixed_specs = []
    for item in arena_transcode_specs:
        name, src, st, dur, ln, br = item
        if not src.is_file() and "Dystopia" in str(src):
            matches = list(sf_base.rglob("SUB_DROP_DEEP.wav"))
            if matches:
                src = matches[0]
        fixed_specs.append((name, src, st, dur, ln, br))

    for name, src, st, dur, ln, br in fixed_specs:
        dst = AUDIO_OUT / "sfx" / "arena" / name
        sz = run_ffmpeg_ogg(src, dst, bitrate=br, start=st, duration=dur, fade_in=0.01, fade_out=0.20, loudnorm=ln, trim_silence=False)
        created.append((dst, sz))
        print(f"  [ARENA] {dst.relative_to(ROOT)} ({max(1, sz // 1024)} KB)")

    # Direct CC0 copies for metallic parry clangs
    for name, src in [
        ("parry_clang_1.ogg", k_imp / "impactMetal_heavy_001.ogg"),
        ("parry_clang_2.ogg", k_imp / "impactMetal_medium_002.ogg"),
    ]:
        dst = AUDIO_OUT / "sfx" / "arena" / name
        sz = copy_ogg(src, dst)
        created.append((dst, sz))
        print(f"  [ARENA] {dst.relative_to(ROOT)} ({max(1, sz // 1024)} KB)")

    total_bytes = sum(sz for _, sz in created)
    total_mb = total_bytes / (1024.0 * 1024.0)
    print(f"\nTOTAL NEW v15.2.0 ASSETS: {len(created)} files, {total_bytes:,} bytes ({total_mb:.2f} MB)")
    if total_bytes > MAX_TOTAL_BYTES:
        print(f"ERROR: Exceeds 10 MB hard budget ({total_mb:.2f} MB > 10.00 MB)!")
        return 1

    # Write CREDITS.txt
    credits = """# Living Realms (jungle-bonfire) — Asset Credits & Licenses

## Typography (`assets/fonts/`)
- **Cinzel** (`display_bold.ttf`, `Cinzel-Variable.ttf`) — SIL Open Font License 1.1 (`Cinzel-OFL.txt`)
- **Crimson Pro** (`body_regular.ttf`, `body_bold.ttf`) — SIL Open Font License 1.1 (`CrimsonPro-OFL.txt`)
- **Inter** (`Inter-Variable.ttf`) — SIL Open Font License 1.1 (`Inter-OFL.txt`)
- **Alagard** (`pixel_combat.ttf`) — Hewett Tsoi, free for personal & commercial use (with credit)

## Studio Music (`assets/audio/music/`)
- **Pixel Fantasy 30 Tracks Music Pack** (curated & transcoded to compact mono OGG loops:
  `overworld_peace_1.ogg`, `overworld_peace_2.ogg`, `world_war.ogg`,
  `coliseum_battle_1.ogg`, `coliseum_victory.ogg`)

## Ambience (`assets/audio/ambience/`)
- **Minifantasy Forgotten Plains SFX** (Leohpaz) — `amb_wind.ogg`, `amb_ocean.ogg`
- **Sonniss GDC 2026 GameAudio Bundle** (Sonik Sound Library, royalty-free commercial license) — `amb_town.ogg`

## Sound Effects (`assets/audio/sfx/`)
- **Kenney Interface Sounds 1.0** (Kenney.nl) — CC0 1.0 (`hover.ogg`, `save.ogg`)
- **Kenney Impact Sounds 1.0** (Kenney.nl) — CC0 1.0 (`era_chime.ogg`, `parry_clang_1..2.ogg`)
- **Kenney RPG Audio** (Kenney.nl) — CC0 1.0 (`drawer_open.ogg`, `drawer_close.ogg`, `tab.ogg`, `coin.ogg`, `grasp_pick.ogg`, `grasp_drop.ogg`)
- **UI Soundpack** — `click_1.ogg`, `click_2.ogg`
- **Minifantasy Dungeon SFX** (Leohpaz) — `sword_hit_1..3.ogg`, `bow_release_1..2.ogg`
- **RPG Essentials Free** (Leohpaz) — `meteor.ogg`, `lightning.ogg`, `quake.ogg`, `bless.ogg`, `arrow_hit_1..2.ogg`, `spell_hit_1..2.ogg`, `lava_vent.ogg`
- **Shapeforms Audio Free Sound Effects** — `heavy_hit_1..2.ogg`, `spell_cast_1..2.ogg`, `dodge_whoosh.ogg`, `crit_impact.ogg`, `ko_boom.ogg`
- **Sonniss GDC 2026 GameAudio Bundle** (royalty-free commercial license: Jake Fielding, Ivo Vicic, Sonik Sound Library, Epic Stock Media) — `war_horn.ogg`, `city_founded.ogg`, `bout_horn.ogg`, `crowd_cheer_1..2.ogg`, `crowd_gasp.ogg`
"""
    CREDITS_PATH.write_text(credits, encoding="utf-8")
    print(f"Wrote {CREDITS_PATH.relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
