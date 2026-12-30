#!/usr/bin/env python3
"""Generate Xia Music iOS Universal app icons and brand assets from brand/xia_icon_1024.jpg & brand/xia_mark.svg."""
import json
import os
import shutil
from PIL import Image, ImageEnhance, ImageOps

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
BRAND_DIR = os.path.join(REPO_ROOT, "brand")
ASSETS_DIR = os.path.join(REPO_ROOT, "XiaMusic-iOS-Universal", "Assets", "Assets.xcassets")

SRC_ICON = os.path.join(BRAND_DIR, "xia_icon_1024.jpg")
SRC_MARK_SVG = os.path.join(BRAND_DIR, "xia_mark.svg")
SRC_MONO_SVG = os.path.join(BRAND_DIR, "xia_mono.svg")

IOS_ICON_SLOTS = [
    ("iphone", "20x20", "2x", 40),
    ("iphone", "20x20", "3x", 60),
    ("iphone", "29x29", "2x", 58),
    ("iphone", "29x29", "3x", 87),
    ("iphone", "40x40", "2x", 80),
    ("iphone", "40x40", "3x", 120),
    ("iphone", "60x60", "2x", 120),
    ("iphone", "60x60", "3x", 180),
    ("ipad", "20x20", "1x", 20),
    ("ipad", "20x20", "2x", 40),
    ("ipad", "29x29", "1x", 29),
    ("ipad", "29x29", "2x", 58),
    ("ipad", "40x40", "1x", 40),
    ("ipad", "40x40", "2x", 80),
    ("ipad", "76x76", "1x", 76),
    ("ipad", "76x76", "2x", 152),
    ("ipad", "83.5x83.5", "2x", 167),
    ("ios-marketing", "1024x1024", "1x", 1024),
]

def write_appiconset(folder_name: str, base_image: Image.Image):
    target = os.path.join(ASSETS_DIR, folder_name)
    os.makedirs(target, exist_ok=True)
    for f in os.listdir(target):
        if f.endswith(".png"):
            os.remove(os.path.join(target, f))

    images_meta = []
    written = {}
    for idiom, size_str, scale, px in IOS_ICON_SLOTS:
        filename = f"icon_{px}.png"
        if px not in written:
            resized = base_image.resize((px, px), Image.Resampling.LANCZOS)
            resized.save(os.path.join(target, filename), format="PNG", optimize=True)
            written[px] = filename
        images_meta.append({
            "idiom": idiom,
            "size": size_str,
            "scale": scale,
            "filename": written[px],
        })

    # Also add universal iOS 16+ 1024 entry compatibility
    with open(os.path.join(target, "Contents.json"), "w", encoding="utf-8") as fh:
        json.dump({"images": images_meta, "info": {"author": "xcode", "version": 1}}, fh, indent=2)

def write_preview_imageset(folder_name: str, base_image: Image.Image):
    target = os.path.join(ASSETS_DIR, folder_name)
    os.makedirs(target, exist_ok=True)
    for scale, px in [("1x", 120), ("2x", 240), ("3x", 360)]:
        fname = f"preview_{scale}.png"
        base_image.resize((px, px), Image.Resampling.LANCZOS).save(os.path.join(target, fname), format="PNG", optimize=True)
    with open(os.path.join(target, "Contents.json"), "w", encoding="utf-8") as fh:
        json.dump({
            "images": [
                {"filename": "preview_1x.png", "idiom": "universal", "scale": "1x"},
                {"filename": "preview_2x.png", "idiom": "universal", "scale": "2x"},
                {"filename": "preview_3x.png", "idiom": "universal", "scale": "3x"},
            ],
            "info": {"author": "xcode", "version": 1},
        }, fh, indent=2)

def main():
    base = Image.open(SRC_ICON).convert("RGB")
    if base.size != (1024, 1024):
        base = base.resize((1024, 1024), Image.Resampling.LANCZOS)

    # 1. Default Aurora Prism AppIcon
    write_appiconset("AppIcon.appiconset", base)
    write_preview_imageset("AppIconPreviewDefaultPreview.imageset", base)

    # 2. Monochrome AppIcon (desaturated high-contrast obsidian)
    mono = ImageOps.grayscale(base)
    mono = ImageEnhance.Contrast(mono).enhance(1.35).convert("RGB")
    write_appiconset("AppIconMonochrome.appiconset", mono)
    write_preview_imageset("AppIconMonochromePreview.imageset", mono)

    # 3. Midnight (deep #070B12 darkened glass tint)
    midnight = ImageEnhance.Brightness(base).enhance(0.82)
    midnight = ImageEnhance.Color(midnight).enhance(1.15)
    write_appiconset("AppIconGlassDark.appiconset", midnight)
    write_preview_imageset("AppIconGlassDarkPreview.imageset", midnight)

    # 4. Graphite (slate silver-cyan tint)
    graphite = ImageEnhance.Color(base).enhance(0.45)
    graphite = ImageEnhance.Brightness(graphite).enhance(1.06)
    write_appiconset("AppIconGlassClear.appiconset", graphite)
    write_preview_imageset("AppIconGlassClearPreview.imageset", graphite)

    # 5. LaunchScreen & Brand SVG assets
    brand_set = os.path.join(ASSETS_DIR, "xia-logo-brand.imageset")
    os.makedirs(brand_set, exist_ok=True)
    shutil.copyfile(SRC_MARK_SVG, os.path.join(brand_set, "xia-logo-brand.svg"))
    with open(os.path.join(brand_set, "Contents.json"), "w", encoding="utf-8") as fh:
        json.dump({
            "images": [{"filename": "xia-logo-brand.svg", "idiom": "universal"}],
            "info": {"author": "xcode", "version": 1},
            "properties": {"preserves-vector-representation": True},
        }, fh, indent=2)

    mono_set = os.path.join(ASSETS_DIR, "xia-logo-mono.imageset")
    os.makedirs(mono_set, exist_ok=True)
    shutil.copyfile(SRC_MONO_SVG, os.path.join(mono_set, "xia-logo-mono.svg"))
    with open(os.path.join(mono_set, "Contents.json"), "w", encoding="utf-8") as fh:
        json.dump({
            "images": [{"filename": "xia-logo-mono.svg", "idiom": "universal"}],
            "info": {"author": "xcode", "version": 1},
            "properties": {"preserves-vector-representation": True, "template-rendering-intent": "template"},
        }, fh, indent=2)

    # Ensure bch-logo.imageset uses Xia Music's monochrome SVG so all legacy callers render Xia's emblem
    bch_logo_dir = os.path.join(ASSETS_DIR, "bch-logo.imageset")
    if os.path.isdir(bch_logo_dir):
        shutil.copyfile(SRC_MONO_SVG, os.path.join(bch_logo_dir, "bch-logo.svg"))

    print("Generated Xia Music AppIcons, previews, and vector marks successfully.")

if __name__ == "__main__":
    main()
