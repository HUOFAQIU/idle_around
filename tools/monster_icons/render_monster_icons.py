"""从 3D .res 怪物模型一键渲染 38° 俯视、正面朝向右下的 32x32 透明底像素图标。"""

import argparse
import json
import math
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

import numpy as np
from PIL import Image

REPO_ROOT = Path(__file__).resolve().parents[2]
MONSTERS_DIR = REPO_ROOT / "base_mods" / "core" / "monsters"
DUMP_SCRIPT = "res://tools/monster_icons/dump_monster_mesh.gd"


def render_pixel_icon_zbuf(data: dict, size: int = 32, yaw_deg: float = -38.0, pitch_deg: float = 38.0) -> Image.Image:
    V = np.array(data["verts"], dtype=np.float32).reshape(-1, 3, 3)
    N = np.array(data["norms"], dtype=np.float32).reshape(-1, 3, 3)
    C = np.array(data["cols"], dtype=np.float32).reshape(-1, 3, 4)[:, :, :3]
    tri_c = C.mean(axis=1)
    tri_n = N.mean(axis=1)
    tri_n /= (np.linalg.norm(tri_n, axis=1, keepdims=True) + 1e-8)

    yaw, pitch = math.radians(yaw_deg), math.radians(pitch_deg)
    cam_dir = np.array([
        math.sin(yaw) * math.cos(pitch),
        math.sin(pitch),
        math.cos(yaw) * math.cos(pitch),
    ], dtype=np.float32)
    up = np.array([0.0, 1.0, 0.0], dtype=np.float32)
    right = np.cross(up, cam_dir)
    right /= np.linalg.norm(right)
    cam_up = np.cross(cam_dir, right)

    px = np.einsum("ijk,k->ij", V, right)
    py = np.einsum("ijk,k->ij", V, cam_up)
    pz = np.einsum("ijk,k->ij", V, cam_dir)

    min_x, max_x = float(px.min()), float(px.max())
    min_y, max_y = float(py.min()), float(py.max())
    cx, cy = (min_x + max_x) * 0.5, (min_y + max_y) * 0.5
    span = max(max_x - min_x, max_y - min_y, 1e-4)

    margin = 2.0
    scale = (size - margin * 2.0) / span
    sx = (px - cx) * scale + size * 0.5
    sy = -(py - cy) * scale + size * 0.5

    sun = np.array([-0.45, 0.78, 0.44], dtype=np.float32)
    sun /= np.linalg.norm(sun)
    fill = np.array([0.55, 0.45, 0.70], dtype=np.float32)
    fill /= np.linalg.norm(fill)
    ndotl_sun = np.clip(np.einsum("ij,j->i", tri_n, sun), 0.0, 1.0)
    ndotl_fill = np.clip(np.einsum("ij,j->i", tri_n, fill), 0.0, 1.0)

    c_lin = np.power(np.clip(tri_c, 0.0, 1.0), 2.2)
    sun_col = np.array([1.05, 0.98, 0.85], dtype=np.float32)
    fill_col = np.array([0.45, 0.58, 0.72], dtype=np.float32)
    amb_col = np.array([0.28, 0.31, 0.30], dtype=np.float32)
    lit = c_lin * (amb_col + sun_col * (ndotl_sun[:, None] * 0.95) + fill_col * (ndotl_fill[:, None] * 0.32))
    lit_srgb = np.power(np.clip(lit, 0.0, 1.0), 1.0 / 2.2)

    zbuf = np.full((size, size), -1e9, dtype=np.float32)
    rgba = np.zeros((size, size, 4), dtype=np.uint8)
    gy, gx = np.mgrid[0:size, 0:size]
    gxf = gx.astype(np.float32) + 0.5
    gyf = gy.astype(np.float32) + 0.5

    for i in range(len(V)):
        x0, y0, z0 = sx[i, 0], sy[i, 0], pz[i, 0]
        x1, y1, z1 = sx[i, 1], sy[i, 1], pz[i, 1]
        x2, y2, z2 = sx[i, 2], sy[i, 2], pz[i, 2]
        area = (x1 - x0) * (y2 - y0) - (y1 - y0) * (x2 - x0)
        if area <= 1e-6:
            continue
        w0 = ((x1 - gxf) * (y2 - gyf) - (y1 - gyf) * (x2 - gxf)) / area
        w1 = ((x2 - gxf) * (y0 - gyf) - (y2 - gyf) * (x0 - gxf)) / area
        w2 = 1.0 - w0 - w1
        inside = (w0 >= -1e-4) & (w1 >= -1e-4) & (w2 >= -1e-4)
        if not np.any(inside):
            continue
        z_interp = w0 * z0 + w1 * z1 + w2 * z2
        hit = inside & (z_interp > zbuf)
        if np.any(hit):
            zbuf[hit] = z_interp[hit]
            rgba[hit, 0] = int(np.clip(lit_srgb[i, 0] * 255, 0, 255))
            rgba[hit, 1] = int(np.clip(lit_srgb[i, 1] * 255, 0, 255))
            rgba[hit, 2] = int(np.clip(lit_srgb[i, 2] * 255, 0, 255))
            rgba[hit, 3] = 255
    return Image.fromarray(rgba, mode="RGBA")


def main() -> None:
    parser = argparse.ArgumentParser(description="渲染怪物 32x32 俯视像素图标")
    parser.add_argument("--godot", default=os.environ.get("GODOT_BIN", shutil.which("godot") or "godot"))
    parser.add_argument("--only", nargs="*", help="仅渲染指定怪物 ID（默认渲染全部）")
    parser.add_argument("--size", type=int, default=32)
    args = parser.parse_args()

    targets = args.only if args.only else sorted(p.name for p in MONSTERS_DIR.iterdir() if p.is_dir())
    with tempfile.NamedTemporaryFile(suffix=".json", delete=False) as tf:
        tmp_json = tf.name
    try:
        cmd = [args.godot, "--headless", "--path", str(REPO_ROOT), "-s", DUMP_SCRIPT, "--", tmp_json, *targets]
        subprocess.run(cmd, check=True, stdout=subprocess.DEVNULL)
        with open(tmp_json, encoding="utf-8") as f:
            meshes = json.load(f)
        for nm, data in meshes.items():
            out_png = MONSTERS_DIR / nm / f"{nm}_icon.png"
            render_pixel_icon_zbuf(data, size=args.size).save(out_png)
            print(f"OK {out_png.relative_to(REPO_ROOT)} ({args.size}x{args.size})")
    finally:
        if os.path.exists(tmp_json):
            os.remove(tmp_json)


if __name__ == "__main__":
    main()
