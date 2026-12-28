#!/usr/bin/env python3
"""Menjaga tema jendela Android tetap gelap setelah flutter_native_splash:create.

flutter_native_splash menulis ulang styles.xml dan NormalTheme memakai
?android:colorBackground (putih pada mode terang). Skrip ini:
  1. Memastikan colors.xml memiliki splash_background = #0F1115.
  2. Mengarahkan windowBackground NormalTheme ke @color/splash_background.
  3. Memastikan LaunchTheme pra-Android 12 memakai @drawable/launch_background
     dan Android 12+ memakai #0F1115 + @drawable/android12splash.

Jalankan setelah generator splash:
    dart run flutter_native_splash:create
    python3 tool/patch_splash_styles.py
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
RES = ROOT / "android" / "app" / "src" / "main" / "res"
DARK = "#0F1115"
CREAM = "#F3F0E7"

COLORS_XML = f"""<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="ic_launcher_background">{CREAM}</color>
    <color name="splash_background">{DARK}</color>
</resources>
"""

NORMAL_THEME_BG = '<item name="android:windowBackground">@color/splash_background</item>'

LAUNCH_BACKGROUND_XML = """<?xml version="1.0" encoding="utf-8"?>
<layer-list xmlns:android="http://schemas.android.com/apk/res/android">
    <item android:drawable="@color/splash_background" />
    <item>
        <bitmap android:gravity="center" android:src="@drawable/splash" />
    </item>
</layer-list>
"""


def patch_normal_theme(text: str) -> str:
    pattern = re.compile(r'(<style name="NormalTheme"[^>]*>)(.*?)(</style>)', re.S)
    match = pattern.search(text)
    if not match:
        raise ValueError("NormalTheme tidak ditemukan")
    head, body, tail = match.groups()
    bg_line = f"        {NORMAL_THEME_BG}\n"
    if 'name="android:windowBackground"' in body:
        body = re.sub(
            r'[ \t]*<item name="android:windowBackground">[^<]*</item>\n?',
            bg_line,
            body,
            count=1,
        )
    else:
        body = bg_line + body.lstrip("\n")
    return text[: match.start()] + head + body + tail + text[match.end() :]


def patch_launch_theme(text: str, v31: bool) -> str:
    pattern = re.compile(r'(<style name="LaunchTheme"[^>]*>)(.*?)(</style>)', re.S)
    match = pattern.search(text)
    if not match:
        raise ValueError("LaunchTheme tidak ditemukan")
    head, body, tail = match.groups()
    if v31:
        for name, value in (
            ("android:windowSplashScreenBackground", DARK),
            ("android:windowSplashScreenAnimatedIcon", "@drawable/android12splash"),
        ):
            item = f'        <item name="{name}">{value}</item>\n'
            if f'name="{name}"' in body:
                body = re.sub(
                    rf'[ \t]*<item name="{re.escape(name)}">[^<]*</item>\n?',
                    item,
                    body,
                    count=1,
                )
            else:
                body += item
    else:
        item = '        <item name="android:windowBackground">@drawable/launch_background</item>\n'
        if 'name="android:windowBackground"' in body:
            body = re.sub(
                r'[ \t]*<item name="android:windowBackground">[^<]*</item>\n?',
                item,
                body,
                count=1,
            )
        else:
            body = item + body.lstrip("\n")
    return text[: match.start()] + head + body + tail + text[match.end() :]


def main() -> int:
    required = [
        RES / "drawable" / "launch_background.xml",
        RES / "drawable-v21" / "launch_background.xml",
        RES / "values" / "styles.xml",
        RES / "values-night" / "styles.xml",
        RES / "values-v31" / "styles.xml",
        RES / "values-night-v31" / "styles.xml",
        RES / "drawable-xxxhdpi" / "android12splash.png",
        RES / "drawable-xxxhdpi" / "splash.png",
    ]
    missing = [str(path.relative_to(ROOT)) for path in required if not path.exists()]
    if missing:
        print("Resource splash belum lengkap. Jalankan dart run flutter_native_splash:create dulu.", file=sys.stderr)
        for path in missing:
            print(f"  - {path}", file=sys.stderr)
        return 1

    (RES / "values" / "colors.xml").write_text(COLORS_XML, encoding="utf-8")

    for relative in (
        "drawable/launch_background.xml",
        "drawable-v21/launch_background.xml",
        "drawable-night/launch_background.xml",
        "drawable-night-v21/launch_background.xml",
    ):
        path = RES / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(LAUNCH_BACKGROUND_XML, encoding="utf-8")
        print(f"Patched {relative}")

    for relative, v31 in (
        ("values/styles.xml", False),
        ("values-night/styles.xml", False),
        ("values-v31/styles.xml", True),
        ("values-night-v31/styles.xml", True),
    ):
        path = RES / relative
        text = path.read_text(encoding="utf-8")
        text = patch_launch_theme(text, v31)
        text = patch_normal_theme(text)
        path.write_text(text, encoding="utf-8")
        print(f"Patched {relative}")

    print("Tema jendela Android: latar #0F1115 untuk LaunchTheme dan NormalTheme.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
