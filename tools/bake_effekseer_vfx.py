#!/usr/bin/env python3
"""Offline Effekseer 1.80.5 -> Pixel-Art VFX Atlas Baker for Living Realms.

Dev-only offline asset pipeline (NEVER shipped in the Android APK).
Workflow:
  1. Converts curated CC-0 .efkefc/.efkproj effects from Effekseer1.80.5Win/Sample
     to temporary runtime .efk binaries via `Tool/bin/Effekseer.exe -cui`.
  2. Drives `Tool/bin/Viewer.dll` headlessly (DX11 on a hidden Win32 HWND, zero
     visible GUI window) using Effekseer's SWIG EffectRecorder API to capture
     dense RGBA sprite strips with generated blend+add alpha (`Transparence=Generate`).
  3. Auto-trims empty lead/tail frames so frame 0 has immediate action and peak
     energy lands in frames 2-5, computes a unified stable square crop per clip,
     BOX-downscales to 48x48, applies warm chiaroscuro pixel harmony + FASTOCTREE
     quantization (16-24 colors) + crisp alpha thresholding (`a < 28 -> 0`).
  4. Packs all 8 clips (8 frames each, 2px transparent padding) into:
       assets/fx/v159_effekseer_vfx.png
       assets/fx/v159_effekseer_vfx.json
"""

from __future__ import annotations

import argparse
import ctypes
import json
import os
import pathlib
import subprocess
import sys
import tempfile
from ctypes import wintypes
from dataclasses import dataclass
from typing import Dict, List, Tuple

from PIL import Image, ImageEnhance

REPO_ROOT = pathlib.Path(__file__).resolve().parents[1]
DEFAULT_EFFEKSEER_ROOT = pathlib.Path(
    r"C:\Users\Neian\Downloads\Effekseer1.80.5Win\Effekseer1.80.5Win"
)
OUT_PNG = REPO_ROOT / "assets" / "fx" / "v159_effekseer_vfx.png"
OUT_JSON = REPO_ROOT / "assets" / "fx" / "v159_effekseer_vfx.json"

CELL_W = 48
CELL_H = 48
PAD = 2
TARGET_FRAMES = 8
RENDER_RES = 256


@dataclass(frozen=True)
class ClipSpec:
    name: str
    sample_rel: str
    fps: float
    distance: float = 16.0
    angle_x: float = 20.0
    angle_y: float = 0.0
    focus_y: float = 0.0
    capture_count: int = 36
    capture_offset: int = 1
    capture_freq: int = 2
    palette_colors: int = 20
    warm_tint: Tuple[float, float, float] = (1.03, 1.00, 0.96)
    contrast: float = 1.10
    saturation: float = 1.08
    min_lead_ratio: float = 0.08
    min_tail_ratio: float = 0.08
    max_span_frames: int = 24


CLIP_SPECS: List[ClipSpec] = [
    ClipSpec(
        name="meteo_blast",
        sample_rel=r"01_NextSoft01\MagicMeteo.efkproj",
        fps=14.0,
        distance=18.0,
        angle_x=26.0,
        angle_y=0.0,
        focus_y=1.0,
        capture_count=40,
        capture_offset=1,
        capture_freq=2,
        palette_colors=22,
        warm_tint=(1.06, 1.00, 0.92),
        contrast=1.14,
        max_span_frames=26,
    ),
    ClipSpec(
        name="lightning_strike",
        sample_rel=r"01_NextSoft01\MagicThunder.efkproj",
        fps=16.0,
        distance=18.0,
        angle_x=14.0,
        angle_y=0.0,
        focus_y=2.2,
        capture_count=32,
        capture_offset=1,
        capture_freq=2,
        palette_colors=20,
        warm_tint=(1.00, 1.02, 1.05),
        contrast=1.16,
        max_span_frames=18,
    ),
    ClipSpec(
        name="tornado_swirl",
        sample_rel=r"01_NextSoft01\MagicTornade.efkproj",
        fps=14.0,
        distance=20.0,
        angle_x=22.0,
        angle_y=0.0,
        focus_y=2.2,
        capture_count=40,
        capture_offset=1,
        capture_freq=2,
        palette_colors=20,
        warm_tint=(1.02, 1.01, 0.98),
        contrast=1.12,
        max_span_frames=26,
    ),
    ClipSpec(
        name="divine_bless",
        sample_rel=r"01_Pierre02\Benediction.efkproj",
        fps=13.0,
        distance=26.0,
        angle_x=22.0,
        angle_y=0.0,
        focus_y=1.5,
        capture_count=44,
        capture_offset=1,
        capture_freq=2,
        palette_colors=22,
        warm_tint=(1.06, 1.02, 0.92),
        contrast=1.12,
        min_lead_ratio=0.10,
        min_tail_ratio=0.12,
        max_span_frames=26,
    ),
    ClipSpec(
        name="ko_nova",
        sample_rel=r"02_Tktk03\ToonHit.efkefc",
        fps=16.0,
        distance=13.0,
        angle_x=15.0,
        angle_y=0.0,
        focus_y=0.0,
        capture_count=32,
        capture_offset=1,
        capture_freq=2,
        palette_colors=22,
        warm_tint=(1.06, 1.00, 0.92),
        contrast=1.14,
        max_span_frames=22,
    ),
    ClipSpec(
        name="fire_burst",
        sample_rel=r"01_Pierre02\FireBall.efkproj",
        fps=15.0,
        distance=22.0,
        angle_x=18.0,
        angle_y=0.0,
        focus_y=0.0,
        capture_count=36,
        capture_offset=1,
        capture_freq=2,
        palette_colors=22,
        warm_tint=(1.06, 1.00, 0.92),
        contrast=1.14,
        min_lead_ratio=0.12,
        max_span_frames=22,
    ),
    ClipSpec(
        name="water_splash",
        sample_rel=r"02_Tktk03\ToonWater.efkefc",
        fps=15.0,
        distance=20.0,
        angle_x=20.0,
        angle_y=0.0,
        focus_y=1.0,
        capture_count=42,
        capture_offset=1,
        capture_freq=2,
        palette_colors=20,
        warm_tint=(0.99, 1.01, 1.03),
        contrast=1.12,
        max_span_frames=26,
    ),
    ClipSpec(
        name="holy_shield",
        sample_rel=r"00_Version16\Barrior01.efkefc",
        fps=12.0,
        distance=16.5,
        angle_x=20.0,
        angle_y=0.0,
        focus_y=0.2,
        capture_count=40,
        capture_offset=1,
        capture_freq=2,
        palette_colors=20,
        warm_tint=(1.02, 1.04, 1.02),
        contrast=1.12,
        max_span_frames=26,
    ),
]


class EffekseerHeadlessRenderer:
    """Thin ctypes wrapper over Effekseer 1.80.5 Tool/bin/Viewer.dll (DX11 hidden HWND)."""

    def __init__(self, efk_root: pathlib.Path) -> None:
        self.efk_root = efk_root
        self.bin_dir = efk_root / "Tool" / "bin"
        self.efk_exe = self.bin_dir / "Effekseer.exe"
        self.viewer_dll_path = self.bin_dir / "Viewer.dll"
        if not self.efk_exe.is_file() or not self.viewer_dll_path.is_file():
            raise FileNotFoundError(
                f"Effekseer binaries not found under {self.bin_dir}"
            )
        self._dll_dir_handle = os.add_dll_directory(str(self.bin_dir))
        self.dll = ctypes.CDLL(str(self.viewer_dll_path))
        self._bind()
        self._hwnd = self._create_hidden_hwnd()
        self._io_initialize()
        # DeviceType.DirectX11 = 0
        self._gd = self._gd_create(
            ctypes.c_void_p(self._hwnd), RENDER_RES, RENDER_RES, False, 0
        )
        if not self._gd:
            raise RuntimeError("Failed to create Effekseer DX11 GraphicsDevice")
        self._sd = self._sd_create()
        self._setting = self._setting_create(self._gd, self._sd)
        self._factory = self._new_factory(self._setting)

    def _fn(self, name: str, argtypes: list, restype=ctypes.c_void_p):
        f = getattr(self.dll, f"CSharp_Effekseerfswig_{name}___")
        f.argtypes = argtypes
        f.restype = restype
        return f

    def _bind(self) -> None:
        vp = ctypes.c_void_p
        i32 = ctypes.c_int32
        u8 = ctypes.c_uint8
        f32 = ctypes.c_float
        bl = ctypes.c_bool
        wstr = ctypes.c_wchar_p

        self._io_initialize = self._fn("IO_Initialize__SWIG_1", [], None)
        self._io_terminate = self._fn("IO_Terminate", [], None)
        self._sd_create = self._fn("SoundDevice_Create", [], vp)
        self._gd_create = self._fn("GraphicsDevice_Create", [vp, i32, i32, bl, i32], vp)
        self._setting_create = self._fn("EffectSetting_Create", [vp, vp], vp)
        self._new_factory = self._fn("new_EffectFactory", [vp], vp)
        self._load_effect = self._fn(
            "EffectFactory_LoadEffect", [vp, vp, i32, wstr], vp
        )

        self._new_vec3 = self._fn("new_Vector3F__SWIG_1", [f32, f32, f32], vp)
        self._new_vec2i = self._fn("new_Vector2I__SWIG_1", [i32, i32], vp)
        self._new_color = self._fn("new_Color__SWIG_1", [u8, u8, u8, u8], vp)
        self._new_post = self._fn("new_PostEffectParameter", [], vp)
        self._new_beh = self._fn("new_ViewerEffectBehavior", [], vp)
        self._new_ext = self._fn("new_ViewerExternalModelVector__SWIG_0", [], vp)

        self._new_vpc = self._fn("new_ViewPointController", [], vp)
        self._vpc_set_size = self._fn(
            "ViewPointController_SetScreenSize", [vp, i32, i32], None
        )
        self._vpc_set_dist = self._fn(
            "ViewPointController_SetDistance", [vp, f32], None
        )
        self._vpc_set_ang_x = self._fn(
            "ViewPointController_SetAngleX", [vp, f32], None
        )
        self._vpc_set_ang_y = self._fn(
            "ViewPointController_SetAngleY", [vp, f32], None
        )
        self._vpc_set_focus = self._fn(
            "ViewPointController_SetFocusPosition", [vp, vp], None
        )
        self._vpc_update = self._fn("ViewPointController_Update", [vp], None)
        self._vpc_cam = self._fn("ViewPointController_GetCameraMatrix", [vp], vp)
        self._vpc_proj = self._fn("ViewPointController_GetProjectionMatrix", [vp], vp)

        self._new_erp = self._fn("new_EffectRendererParameter", [], vp)
        self._erp_cam = self._fn(
            "EffectRendererParameter_CameraMatrix_set", [vp, vp], None
        )
        self._erp_proj = self._fn(
            "EffectRendererParameter_ProjectionMatrix_set", [vp, vp], None
        )
        self._erp_bg = self._fn(
            "EffectRendererParameter_BackgroundColor_set", [vp, vp], None
        )

        self._new_rp = self._fn("new_RecordingParameter", [], vp)
        self._rp_path = self._fn("RecordingParameter_SetPath", [vp, wstr], None)
        self._rp_ext = self._fn("RecordingParameter_SetExt", [vp, wstr], None)
        self._rp_mode = self._fn("RecordingParameter_RecordingMode_set", [vp, i32], None)
        self._rp_count = self._fn("RecordingParameter_Count_set", [vp, i32], None)
        self._rp_hcount = self._fn(
            "RecordingParameter_HorizontalCount_set", [vp, i32], None
        )
        self._rp_offset = self._fn(
            "RecordingParameter_OffsetFrame_set", [vp, i32], None
        )
        self._rp_freq = self._fn("RecordingParameter_Freq_set", [vp, i32], None)
        self._rp_trans = self._fn("RecordingParameter_Transparence_set", [vp, i32], None)
        self._rp_scale = self._fn("RecordingParameter_Scale_set", [vp, i32], None)

        self._new_rec = self._fn("new_EffectRecorder", [], vp)
        self._rec_begin = self._fn(
            "EffectRecorder_Begin",
            [vp, i32, vp, vp, vp, vp, vp, vp, bl, vp, vp, vp, vp],
            bl,
        )
        self._rec_step = self._fn("EffectRecorder_Step", [vp, i32], bl)
        self._rec_done = self._fn("EffectRecorder_IsCompleted", [vp], bl)
        self._rec_end = self._fn("EffectRecorder_End", [vp], bl)

    def _create_hidden_hwnd(self) -> int:
        user32 = ctypes.windll.user32
        kernel32 = ctypes.windll.kernel32
        user32.DefWindowProcW.argtypes = [
            wintypes.HWND,
            wintypes.UINT,
            wintypes.WPARAM,
            wintypes.LPARAM,
        ]
        user32.DefWindowProcW.restype = ctypes.c_ssize_t
        wndproc_t = ctypes.WINFUNCTYPE(
            ctypes.c_ssize_t,
            wintypes.HWND,
            wintypes.UINT,
            wintypes.WPARAM,
            wintypes.LPARAM,
        )

        class WNDCLASSW(ctypes.Structure):
            _fields_ = [
                ("style", wintypes.UINT),
                ("lpfnWndProc", wndproc_t),
                ("cbClsExtra", ctypes.c_int),
                ("cbWndExtra", ctypes.c_int),
                ("hInstance", wintypes.HINSTANCE),
                ("hIcon", wintypes.HICON),
                ("hCursor", wintypes.HICON),
                ("hbrBackground", wintypes.HBRUSH),
                ("lpszMenuName", wintypes.LPCWSTR),
                ("lpszClassName", wintypes.LPCWSTR),
            ]

        self._wndproc = wndproc_t(
            lambda h, m, w, l: user32.DefWindowProcW(h, m, w, l)
        )
        hinst = kernel32.GetModuleHandleW(None)
        cls_name = f"EfkBakerHidden_{os.getpid()}"
        wc = WNDCLASSW(
            0, self._wndproc, 0, 0, hinst, None, None, None, None, cls_name
        )
        user32.RegisterClassW(ctypes.byref(wc))
        hwnd = user32.CreateWindowExW(
            0, cls_name, "EfkBakerHidden", 0, 0, 0, RENDER_RES, RENDER_RES,
            None, None, hinst, None
        )
        if not hwnd:
            raise RuntimeError("CreateWindowExW failed for hidden DX11 HWND")
        return hwnd

    def convert_to_efk(self, src_path: pathlib.Path, dst_efk: pathlib.Path) -> None:
        proc = subprocess.run(
            [str(self.efk_exe), "-cui", "-in", str(src_path), "-e", str(dst_efk)],
            capture_output=True,
            text=True,
            check=False,
        )
        if proc.returncode != 0 or not dst_efk.is_file():
            raise RuntimeError(
                f"Effekseer -cui conversion failed for {src_path} "
                f"(rc={proc.returncode}): {proc.stdout}\n{proc.stderr}"
            )

    def render_dense_frames(
        self, spec: ClipSpec, src_path: pathlib.Path, tmp_dir: pathlib.Path
    ) -> List[Image.Image]:
        efk_path = tmp_dir / f"{spec.name}.efk"
        self.convert_to_efk(src_path, efk_path)

        efk_bytes = efk_path.read_bytes()
        buf = ctypes.create_string_buffer(efk_bytes, len(efk_bytes))
        eff = self._load_effect(
            self._factory, ctypes.cast(buf, ctypes.c_void_p), len(efk_bytes), str(src_path)
        )
        if not eff:
            raise RuntimeError(f"EffectFactory_LoadEffect failed for {src_path}")

        vpc = self._new_vpc()
        self._vpc_set_size(vpc, RENDER_RES, RENDER_RES)
        self._vpc_set_dist(vpc, float(spec.distance))
        self._vpc_set_ang_x(vpc, float(spec.angle_x))
        self._vpc_set_ang_y(vpc, float(spec.angle_y))
        self._vpc_set_focus(vpc, self._new_vec3(0.0, float(spec.focus_y), 0.0))
        self._vpc_update(vpc)

        erp = self._new_erp()
        self._erp_cam(erp, self._vpc_cam(vpc))
        self._erp_proj(erp, self._vpc_proj(vpc))
        self._erp_bg(erp, self._new_color(0, 0, 0, 0))

        out_base = tmp_dir / f"{spec.name}_raw"
        rp = self._new_rp()
        self._rp_path(rp, str(out_base))
        self._rp_ext(rp, ".png")
        self._rp_mode(rp, 1)  # RecordingModeType.SpriteSheet
        self._rp_count(rp, spec.capture_count)
        self._rp_hcount(rp, spec.capture_count)
        self._rp_offset(rp, spec.capture_offset)
        self._rp_freq(rp, spec.capture_freq)
        self._rp_trans(rp, 2)  # TransparenceType.Generate (single merged RGBA)
        self._rp_scale(rp, 1)

        sz = self._new_vec2i(RENDER_RES, RENDER_RES)
        rec = self._new_rec()
        ok = self._rec_begin(
            rec,
            12000,
            erp,
            sz,
            self._gd,
            self._setting,
            rp,
            sz,
            False,
            self._new_beh(),
            self._new_ext(),
            self._new_post(),
            eff,
        )
        if not ok:
            raise RuntimeError(f"EffectRecorder_Begin failed for {spec.name}")

        guard = 0
        while not self._rec_done(rec) and guard < 1000:
            self._rec_step(rec, 1)
            guard += 1
        if not self._rec_end(rec):
            raise RuntimeError(f"EffectRecorder_End failed for {spec.name}")

        sheet_path = tmp_dir / f"{spec.name}_raw.png"
        if not sheet_path.is_file():
            raise RuntimeError(f"Expected rendered sheet missing: {sheet_path}")

        with Image.open(sheet_path) as raw_im:
            sheet = raw_im.convert("RGBA")

        frames: List[Image.Image] = []
        for idx in range(spec.capture_count):
            x0 = idx * RENDER_RES
            frames.append(sheet.crop((x0, 0, x0 + RENDER_RES, RENDER_RES)))
        return frames

    def close(self) -> None:
        try:
            self._io_terminate()
        finally:
            if self._hwnd:
                ctypes.windll.user32.DestroyWindow(self._hwnd)
                self._hwnd = 0
            if self._dll_dir_handle is not None:
                self._dll_dir_handle.close()
                self._dll_dir_handle = None


def frame_energy(im: Image.Image, alpha_thresh: int = 28) -> Tuple[int, int]:
    alpha = im.getchannel("A")
    data = alpha.get_flattened_data()
    active = 0
    total = 0
    for a in data:
        if a >= alpha_thresh:
            active += 1
            total += a
    return active, total


def select_action_frames(
    frames: List[Image.Image], spec: ClipSpec
) -> Tuple[List[Image.Image], List[int], int]:
    """Select 8 evenly-spaced frames: visible action on frame 0, peak in frames 2-5."""
    energies = [frame_energy(f) for f in frames]
    peak_idx = max(range(len(frames)), key=lambda i: energies[i][1])
    peak_total = energies[peak_idx][1]
    if peak_total <= 0:
        raise RuntimeError(f"Clip {spec.name} rendered completely blank!")

    lead_cut = max(20, int(peak_total * spec.min_lead_ratio))
    tail_cut = max(20, int(peak_total * spec.min_tail_ratio))
    nonzero_cut = max(40, int(peak_total * 0.04))

    first_nonzero = next((i for i, (_, t) in enumerate(energies) if t >= nonzero_cut), 0)
    first = next((i for i, (_, t) in enumerate(energies) if t >= lead_cut), first_nonzero)
    last = next(
        (i for i in range(len(frames) - 1, -1, -1) if energies[i][1] >= tail_cut),
        len(frames) - 1,
    )

    # Keep span tight enough that impact doesn't linger in tiny embers
    if last - first > spec.max_span_frames:
        # Center window around peak_idx biased slightly forward (peak at ~35-55%)
        before = int(spec.max_span_frames * 0.40)
        first = max(first, peak_idx - before)
        last = min(last, first + spec.max_span_frames)

    # Guarantee at least TARGET_FRAMES frames without ever backing into empty frames
    if last - first < TARGET_FRAMES - 1:
        pad_needed = (TARGET_FRAMES - 1) - (last - first)
        first = max(first_nonzero, first - pad_needed // 2)
        last = min(len(frames) - 1, first + TARGET_FRAMES - 1)
        first = max(first_nonzero, last - (TARGET_FRAMES - 1))

    # Adjust window if peak falls too early (< slot 2) or too late (> slot 5),
    # while never pulling frame 0 back into empty lead frames
    span = max(1, last - first)
    rel_peak = (peak_idx - first) / float(span)
    if rel_peak > 0.72 and last < len(frames) - 1:
        shift = min(len(frames) - 1 - last, int(span * (rel_peak - 0.55)))
        last += shift
    elif rel_peak < 0.22 and first > first_nonzero:
        shift = min(first - first_nonzero, int(span * (0.35 - rel_peak)))
        first -= shift

    indices: List[int] = []
    for k in range(TARGET_FRAMES):
        t = k / float(TARGET_FRAMES - 1)
        idx = int(round(first + t * (last - first)))
        idx = max(0, min(len(frames) - 1, idx))
        indices.append(idx)

    selected = [frames[i] for i in indices]
    sel_peak_slot = max(range(TARGET_FRAMES), key=lambda k: energies[indices[k]][1])
    return selected, indices, sel_peak_slot


def crop_and_stylize_strip(
    selected: List[Image.Image], spec: ClipSpec
) -> Tuple[List[Image.Image], Tuple[int, int, int, int]]:
    """Compute unified stable square bbox across all 8 frames, downscale to 48x48,
    apply subtle warm chiaroscuro harmony, FASTOCTREE quantize, and crisp alpha cutoff."""
    x0, y0, x1, y1 = RENDER_RES, RENDER_RES, 0, 0
    for im in selected:
        # Use alpha >= 24 mask for clean tight bounds (ignores faint 1-alpha haze)
        a_mask = im.getchannel("A").point(lambda a: 255 if a >= 24 else 0)
        bb = a_mask.getbbox()
        if bb is not None:
            x0 = min(x0, bb[0])
            y0 = min(y0, bb[1])
            x1 = max(x1, bb[2])
            y1 = max(y1, bb[3])

    if x1 <= x0 or y1 <= y0:
        x0, y0, x1, y1 = 0, 0, RENDER_RES, RENDER_RES

    bw = x1 - x0
    bh = y1 - y0
    side = max(bw, bh)
    # Add ~8% breathing margin so sparks never kiss cell edges
    side = int(round(side * 1.12))
    side = max(64, min(RENDER_RES, side))
    cx = (x0 + x1) * 0.5
    cy = (y0 + y1) * 0.5
    sx0 = int(round(cx - side * 0.5))
    sy0 = int(round(cy - side * 0.5))
    sx0 = max(0, min(RENDER_RES - side, sx0))
    sy0 = max(0, min(RENDER_RES - side, sy0))
    crop_box = (sx0, sy0, sx0 + side, sy0 + side)

    # Assemble 8 downscaled frames side-by-side for unified palette quantization
    strip_w = CELL_W * TARGET_FRAMES
    strip = Image.new("RGBA", (strip_w, CELL_H), (0, 0, 0, 0))
    for k, im in enumerate(selected):
        cropped = im.crop(crop_box)
        small = cropped.resize((CELL_W, CELL_H), Image.Resampling.BOX)
        strip.paste(small, (k * CELL_W, 0))

    # Subtle warm chiaroscuro harmony on RGB while preserving alpha
    r_ch, g_ch, b_ch, a_ch = strip.split()
    rgb = Image.merge("RGB", (r_ch, g_ch, b_ch))
    rgb = ImageEnhance.Contrast(rgb).enhance(spec.contrast)
    rgb = ImageEnhance.Color(rgb).enhance(spec.saturation)
    wr, wg, wb = spec.warm_tint
    r_c, g_c, b_c = rgb.split()
    r_c = r_c.point(lambda v: min(255, int(round(v * wr))))
    g_c = g_c.point(lambda v: min(255, int(round(v * wg))))
    b_c = b_c.point(lambda v: min(255, int(round(v * wb))))
    harmonized = Image.merge("RGBA", (r_c, g_c, b_c, a_ch))

    # Quantize RGB+A jointly with FASTOCTREE (16-24 colors), then apply crisp pixel alpha
    # Pre-zero transparent pixels before quantization so dead RGB never pollutes palette
    h_px = harmonized.load()
    for y in range(CELL_H):
        for x in range(strip_w):
            r, g, b, a = h_px[x, y]
            if a < 28:
                h_px[x, y] = (0, 0, 0, 0)

    quantized = harmonized.quantize(
        colors=spec.palette_colors, method=Image.Quantize.FASTOCTREE
    ).convert("RGBA")

    q_px = quantized.load()
    for y in range(CELL_H):
        for x in range(strip_w):
            _, _, _, orig_a = h_px[x, y]
            if orig_a < 28:
                q_px[x, y] = (0, 0, 0, 0)
            else:
                qr, qg, qb, _ = q_px[x, y]
                # Stepped crisp pixel-art alpha: clean silhouette + bright core
                if orig_a >= 190:
                    qa = 255
                elif orig_a >= 110:
                    qa = 224
                else:
                    qa = 148
                q_px[x, y] = (qr, qg, qb, qa)

    out_frames: List[Image.Image] = []
    for k in range(TARGET_FRAMES):
        out_frames.append(quantized.crop((k * CELL_W, 0, (k + 1) * CELL_W, CELL_H)))
    return out_frames, crop_box


def bake_atlas(efk_root: pathlib.Path, out_png: pathlib.Path, out_json: pathlib.Path) -> None:
    sample_root = efk_root / "Sample"
    num_clips = len(CLIP_SPECS)
    atlas_w = PAD + TARGET_FRAMES * (CELL_W + PAD)  # 402
    atlas_h = PAD + num_clips * (CELL_H + PAD)      # 402
    atlas = Image.new("RGBA", (atlas_w, atlas_h), (0, 0, 0, 0))

    clips_meta: Dict[str, dict] = {}
    renderer = EffekseerHeadlessRenderer(efk_root)
    try:
        with tempfile.TemporaryDirectory(prefix="efk_bake_") as tmp:
            tmp_dir = pathlib.Path(tmp)
            for row, spec in enumerate(CLIP_SPECS):
                src_path = sample_root / spec.sample_rel
                if not src_path.is_file():
                    raise FileNotFoundError(f"Missing CC-0 sample: {src_path}")

                dense = renderer.render_dense_frames(spec, src_path, tmp_dir)
                selected, indices, peak_slot = select_action_frames(dense, spec)
                styled, crop_box = crop_and_stylize_strip(selected, spec)

                row_y = PAD + row * (CELL_H + PAD)
                frames_rects: List[dict] = []
                active_counts: List[int] = []
                for col, frm in enumerate(styled):
                    cell_x = PAD + col * (CELL_W + PAD)
                    atlas.paste(frm, (cell_x, row_y))
                    frames_rects.append(
                        {"x": cell_x, "y": row_y, "w": CELL_W, "h": CELL_H}
                    )
                    act, _ = frame_energy(frm, alpha_thresh=1)
                    active_counts.append(act)

                clips_meta[spec.name] = {
                    "x": PAD,
                    "y": row_y,
                    "w": TARGET_FRAMES * (CELL_W + PAD) - PAD,
                    "h": CELL_H,
                    "cw": CELL_W,
                    "ch": CELL_H,
                    "pad": PAD,
                    "frames": TARGET_FRAMES,
                    "fps": spec.fps,
                    "frames_rects": frames_rects,
                    "source": spec.sample_rel.replace("\\", "/"),
                }
                print(
                    f"[OK] {spec.name:17s} src={spec.sample_rel:36s} "
                    f"idx={indices} peak_slot={peak_slot} crop={crop_box} "
                    f"px/frame={active_counts}"
                )
    finally:
        renderer.close()

    out_png.parent.mkdir(parents=True, exist_ok=True)
    atlas.save(out_png, format="PNG", optimize=True)
    png_bytes = out_png.stat().st_size

    meta = {
        "version": "15.9.0",
        "atlas": out_png.name,
        "width": atlas_w,
        "height": atlas_h,
        "cell_w": CELL_W,
        "cell_h": CELL_H,
        "padding": PAD,
        "license": "CC-0 (baked from Effekseer 1.80.5 Sample Pack)",
        "clips": clips_meta,
    }
    out_json.write_text(json.dumps(meta, indent=2) + "\n", encoding="utf-8")
    print(
        f"\nBaked atlas: {out_png} ({atlas_w}x{atlas_h}, {png_bytes:,} bytes / "
        f"{png_bytes / 1024.0:.1f} KB) + {out_json.name}"
    )


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Bake curated CC-0 Effekseer 1.80.5 effects into Living Realms pixel atlas."
    )
    parser.add_argument(
        "--effekseer-root",
        type=pathlib.Path,
        default=DEFAULT_EFFEKSEER_ROOT,
        help="Path to Effekseer1.80.5Win directory containing Tool/ and Sample/.",
    )
    parser.add_argument("--out-png", type=pathlib.Path, default=OUT_PNG)
    parser.add_argument("--out-json", type=pathlib.Path, default=OUT_JSON)
    args = parser.parse_args()
    bake_atlas(args.effekseer_root, args.out_png, args.out_json)
    return 0


if __name__ == "__main__":
    sys.exit(main())
