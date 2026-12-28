#!/usr/bin/env python3
"""Membuat aset merek TagZero dari branding/tagzero-logo-source.jpg.

Jalankan ulang setelah mengganti logo sumber:
    python3 tool/generate_branding_assets.py
    dart run flutter_launcher_icons
    dart run flutter_native_splash:create
"""

from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "branding" / "tagzero-logo-source.jpg"
BRAND_DIR = ROOT / "assets" / "branding"
ICON_DIR = ROOT / "assets" / "icon"

CREAM = (243, 240, 231)
PANEL = 1024


def resize_rgba(image: Image.Image, size: tuple[int, int]) -> Image.Image:
    """Resize RGBA dengan alpha premultiplied agar tepi tidak berbayang krem."""
    arr = np.asarray(image.convert("RGBA")).astype(np.float32)
    alpha = arr[..., 3:4] / 255.0
    premultiplied = np.concatenate([arr[..., :3] * alpha, arr[..., 3:4]], axis=-1)
    channels = [
        np.asarray(
            Image.fromarray(premultiplied[..., i], mode="F").resize(
                size, Image.Resampling.LANCZOS
            )
        )
        for i in range(4)
    ]
    out = np.stack(channels, axis=-1)
    a = np.clip(out[..., 3:4], 0, 255)
    rgb = np.where(a > 0, out[..., :3] * 255.0 / np.maximum(a, 1e-3), 0)
    result = np.clip(np.concatenate([rgb, a], axis=-1), 0, 255).astype(np.uint8)
    return Image.fromarray(result, mode="RGBA")


def fit_rgba(image: Image.Image, max_w: int, max_h: int) -> Image.Image:
    scale = min(max_w / image.width, max_h / image.height)
    size = (max(1, round(image.width * scale)), max(1, round(image.height * scale)))
    return resize_rgba(image, size)


def paste_center(canvas: Image.Image, overlay: Image.Image) -> Image.Image:
    x = (canvas.width - overlay.width) // 2
    y = (canvas.height - overlay.height) // 2
    canvas.alpha_composite(overlay, (x, y))
    return canvas


def transparent_canvas(size: int) -> Image.Image:
    return Image.new("RGBA", (size, size), (0, 0, 0, 0))


def build_ticket_cutout(source: Image.Image) -> Image.Image:
    rgb = np.asarray(source.convert("RGB")).astype(np.int16)
    bg = np.median(np.concatenate([rgb[:24, :24].reshape(-1, 3), rgb[:24, -24:].reshape(-1, 3)]), axis=0)
    diff = np.abs(rgb - bg.astype(np.int16)).max(axis=2)

    candidate = Image.fromarray(((diff <= 28) * 255).astype(np.uint8), mode="L").copy()
    w, h = candidate.size
    for seed in ((0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1)):
        if candidate.getpixel(seed) == 255:
            ImageDraw.floodfill(candidate, seed, 128, thresh=0)
    exterior = np.asarray(candidate) == 128
    object_mask = (~exterior).astype(np.uint8) * 255

    ys, xs = np.where(object_mask > 0)
    bbox = (xs.min(), ys.min(), xs.max() + 1, ys.max() + 1)
    alpha = Image.fromarray(object_mask, mode="L").crop(bbox)
    cropped = source.convert("RGB").crop(bbox)
    cutout = cropped.convert("RGBA")
    cutout.putalpha(alpha)
    return cutout


def build_monochrome(cutout: Image.Image) -> Image.Image:
    rgba = np.asarray(cutout)
    alpha = rgba[..., 3] > 0
    luminance = np.asarray(cutout.convert("L"))

    dark = (alpha & (luminance < 105)).astype(np.uint8) * 255
    dark_img = Image.fromarray(dark, mode="L").copy()
    dw, dh = dark_img.size
    border_seeds = (
        [(x, 0) for x in range(dw)]
        + [(x, dh - 1) for x in range(dw)]
        + [(0, y) for y in range(dh)]
        + [(dw - 1, y) for y in range(dh)]
    )
    outline_seed = None
    for x, y in border_seeds:
        if dark_img.getpixel((x, y)) == 255:
            outline_seed = (x, y)
            break
    if outline_seed is not None:
        ImageDraw.floodfill(dark_img, outline_seed, 128, thresh=0)
    outer_outline = np.asarray(dark_img) == 128
    interior_dark = (dark > 0) & ~outer_outline

    silhouette = np.full(rgba.shape[:2], 255, dtype=np.uint8)
    silhouette[~alpha] = 0
    silhouette[interior_dark] = 0
    alpha_img = Image.fromarray(silhouette, mode="L").filter(ImageFilter.GaussianBlur(0.6))
    mono = Image.new("RGBA", cutout.size, (255, 255, 255, 0))
    mono.putalpha(alpha_img)
    return mono


def splash_plate(ticket: Image.Image, canvas_size: int, circle: int, ticket_w: int) -> Image.Image:
    scale = 2
    plate = Image.new("RGBA", (canvas_size * scale, canvas_size * scale), (0, 0, 0, 0))
    draw = ImageDraw.Draw(plate)
    pad = (canvas_size * scale - circle * scale) // 2
    bounds = (pad, pad, canvas_size * scale - pad, canvas_size * scale - pad)
    draw.ellipse(bounds, fill=CREAM + (255,))
    plate = plate.resize((canvas_size, canvas_size), Image.Resampling.LANCZOS)

    fitted = fit_rgba(ticket, ticket_w, ticket_w)
    paste_center(plate, fitted)
    return plate


def main() -> None:
    BRAND_DIR.mkdir(parents=True, exist_ok=True)
    ICON_DIR.mkdir(parents=True, exist_ok=True)

    source = Image.open(SOURCE).convert("RGB")
    source.resize((PANEL, PANEL), Image.Resampling.LANCZOS).save(
        BRAND_DIR / "tagzero_logo.png", optimize=True
    )

    ticket = build_ticket_cutout(source)
    print(f"Ticket cutout: {ticket.width}x{ticket.height}")

    mark = transparent_canvas(PANEL)
    paste_center(mark, fit_rgba(ticket, 900, 900))
    mark.save(BRAND_DIR / "tagzero_mark.png", optimize=True)

    # Ikon legacy penuh: latar krem merek + tiket, aman untuk masker launcher.
    legacy = Image.new("RGBA", (PANEL, PANEL), CREAM + (255,))
    paste_center(legacy, fit_rgba(ticket, 760, 760))
    legacy.convert("RGB").save(ICON_DIR / "tagzero_icon.png", optimize=True)

    # Foreground adaptive: tiket di dalam safe zone 66% (676x676 px dari 1024).
    foreground = transparent_canvas(PANEL)
    paste_center(foreground, fit_rgba(ticket, 676, 676))
    foreground.save(ICON_DIR / "tagzero_foreground.png", optimize=True)

    monochrome = transparent_canvas(PANEL)
    paste_center(monochrome, fit_rgba(build_monochrome(ticket), 676, 676))
    monochrome.save(ICON_DIR / "tagzero_monochrome.png", optimize=True)

    # Splash Android 12+: kanvas 1152x1152, isi berada dalam lingkaran 768 px.
    splash12 = splash_plate(ticket, canvas_size=1152, circle=720, ticket_w=580)
    splash12.save(ICON_DIR / "tagzero_splash_android12.png", optimize=True)

    # Splash Android < 12: kanvas 768x768 (digunakan pada 192 dp di 4x density).
    splash = splash_plate(ticket, canvas_size=768, circle=640, ticket_w=510)
    splash.save(ICON_DIR / "tagzero_splash.png", optimize=True)


if __name__ == "__main__":
    main()
