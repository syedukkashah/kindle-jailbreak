#!/usr/bin/env python3
"""Prepare film stills as Kindle sleep screens (linkss ScreenSavers hack or KOReader).

Output follows the linkss rules for FW 5.x: PNG, exact device resolution, 8-bit grayscale
(PNG8, 256 levels) dithered down to 16 gray levels but NOT indexed to 16 colours, and no ICC profile.
A single wrong file makes the framework stop showing screensavers until a reboot, so
`--check` validates a folder before it goes to the device.

Usage:
  python slideshow/prepare.py SRC_DIR [-o OUT_DIR] [--mode auto|fit|crop|rotate] [--no-caption]
                                      [--captions captions.csv] [--font FONT.ttf] [--push]
  python slideshow/prepare.py --check DIR

Modes:
  auto    (default) portrait images -> crop (they nearly match the screen), landscape -> fit.
  fit     whole still, centred on black, caption in the bar below; portrait screen.
  crop    centre-crop to fill the portrait screen (loses most of a wide frame).
  rotate  rotate landscape stills 90 degrees to fill the screen (read with the Kindle sideways).

Crop limit: --max-crop PCT (all images) or SRC_DIR/crop.csv "filename,PCT" (per image). Instead of cutting more
  than PCT% off the overhanging side, the rest becomes thin bands in the image's own edge tone.
  Use 0 for posters whose lettering runs to the edge.

Captions: captions.csv in SRC_DIR (filename,caption) wins. Otherwise the filename is parsed:
  "Title (1999) - Director[ - anything].jpg"  ->  "Title · 1999 · Director"
  other names                                 ->  no caption
"""
from __future__ import annotations

import argparse
import csv
import io
import re
import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageCms, ImageDraw, ImageFont, ImageOps, ImageStat

W, H = 1072, 1448                 # Kindle Paperwhite 3, 300 ppi
LEVELS = 16                       # what the e-ink panel can show
EXTS = {".jpg", ".jpeg", ".png", ".webp", ".bmp", ".tif", ".tiff"}
FONT_CANDIDATES = [
    "C:/Windows/Fonts/georgia.ttf",
    "/usr/share/fonts/truetype/dejavu/DejaVuSerif.ttf",
    "/System/Library/Fonts/Supplemental/Georgia.ttf",
]
NAME_RE = re.compile(r"^(?P<title>.+?)\s*\((?P<year>\d{4})\)\s*-\s*(?P<director>[^-]+?)(?:\s*-.*)?$")


def load_font(path: str | None, size: int) -> ImageFont.ImageFont:
    for p in ([path] if path else []) + FONT_CANDIDATES:
        if p and Path(p).is_file():
            return ImageFont.truetype(p, size)
    return ImageFont.load_default(size=size)


def caption_for(img_path: Path, table: dict[str, str]) -> str:
    if img_path.name in table:
        return table[img_path.name]
    m = NAME_RE.match(img_path.stem)
    return f"{m['title']} · {m['year']} · {m['director'].strip()}" if m else ""


def quantize16(im: Image.Image) -> Image.Image:
    """Floyd-Steinberg dither to 16 evenly spaced grays, returned as 8-bit 'L' (not indexed)."""
    pal = Image.new("P", (1, 1))
    grays = [round(i * 255 / (LEVELS - 1)) for i in range(LEVELS)]
    pal.putpalette([g for v in grays for g in (v, v, v)] + [0, 0, 0] * (256 - LEVELS))
    return im.convert("RGB").quantize(palette=pal, dither=Image.Dither.FLOYDSTEINBERG).convert("L")


def crop_fill(im: Image.Image, max_crop: float) -> Image.Image:
    """Fill the screen, cutting at most `max_crop` percent of the overhanging dimension.
    Whatever is left over becomes thin bands in the image's own edge tone (top/bottom or left/right)."""
    target, aspect = W / H, im.width / im.height
    wide = aspect > target
    cut = (1 - target / aspect) if wide else (1 - aspect / target)
    if cut * 100 <= max_crop:
        return ImageOps.fit(im, (W, H), Image.Resampling.LANCZOS)
    keep = 1 - max_crop / 100
    if wide:   # trim width a little, fit to screen width, pad top/bottom
        cw = round(im.width * keep)
        im = im.crop(((im.width - cw) // 2, 0, (im.width - cw) // 2 + cw, im.height))
        size = (W, round(W * im.height / im.width))
        bands = (im.crop((0, 0, im.width, 6)), im.crop((0, im.height - 6, im.width, im.height)))
    else:      # trim height a little, fit to screen height, pad left/right
        ch = round(im.height * keep)
        im = im.crop((0, (im.height - ch) // 2, im.width, (im.height - ch) // 2 + ch))
        size = (round(H * im.width / im.height), H)
        bands = (im.crop((0, 0, 6, im.height)), im.crop((im.width - 6, 0, im.width, im.height)))
    stats = [ImageStat.Stat(b) for b in bands]
    tone_a, tone_b = (round(s.median[0]) for s in stats)
    sd_a, sd_b = (s.stddev[0] for s in stats)
    fitted = im.resize(size, Image.Resampling.LANCZOS)
    out = Image.new("L", (W, H), tone_a)
    # Put the padding where the edge is plain: a busy edge (e.g. half background, half jacket)
    # next to a flat band looks like a letterbox; a flat edge just continues seamlessly.
    share = 0.0 if sd_a < 0.5 * sd_b else 1.0 if sd_b < 0.5 * sd_a else 0.5   # fraction of padding on side b
    x = round((W - fitted.width) * (1 - share)) if not wide else 0
    y = round((H - fitted.height) * (1 - share)) if wide else 0
    if wide:
        out.paste(tone_b, (0, y + fitted.height, W, H))
    else:
        out.paste(tone_b, (x + fitted.width, 0, W, H))
    out.paste(fitted, (x, y))
    return out


def render(src: Path, mode: str, caption: str, font_path: str | None, max_crop: float = 100) -> Image.Image:
    im = ImageOps.exif_transpose(Image.open(src))
    icc = im.info.get("icc_profile")
    if icc and im.mode in ("RGB", "RGBA", "CMYK"):   # honour the embedded profile, then drop it
        src_prof = ImageCms.ImageCmsProfile(io.BytesIO(icc))
        im = ImageCms.profileToProfile(im.convert("RGB") if im.mode == "RGBA" else im,
                                       src_prof, ImageCms.createProfile("sRGB"), outputMode="RGB")
    im = im.convert("L")
    im.info.clear()
    im = ImageOps.autocontrast(im, cutoff=0.5)
    if mode == "auto":
        mode = "crop" if im.height >= im.width else "fit"
    if mode == "rotate":
        if im.width > im.height:
            im = im.rotate(90, expand=True)
        mode = "crop"
    if mode == "crop":
        out = crop_fill(im, max_crop)
        if caption:
            draw_caption(out, caption, font_path, y_center=H - 60, band=True)
        return out
    # fit: whole frame across the width, slightly above centre, caption underneath
    out = Image.new("L", (W, H), 0)
    margin = 24
    scale = min((W - 2 * margin) / im.width, (H - 2 * margin - 160) / im.height)
    fitted = im.resize((round(im.width * scale), round(im.height * scale)), Image.Resampling.LANCZOS)
    top = (H - fitted.height) // 2 - 60
    out.paste(fitted, ((W - fitted.width) // 2, top))
    if caption:
        draw_caption(out, caption, font_path, y_center=top + fitted.height + 70, band=False)
    return out


def draw_caption(img: Image.Image, text: str, font_path: str | None, y_center: int, band: bool) -> None:
    d = ImageDraw.Draw(img)
    size = 34
    font = load_font(font_path, size)
    while d.textlength(text, font=font) > W - 80 and size > 18:
        size -= 2
        font = load_font(font_path, size)
    tw = d.textlength(text, font=font)
    if band:
        d.rectangle([0, y_center - size, W, y_center + size], fill=0)
    d.text(((W - tw) / 2, y_center), text, font=font, fill=230, anchor="lm")


def check(folder: Path) -> int:
    bad = 0
    files = sorted(p for p in folder.iterdir() if p.is_file())
    for p in files:
        problems = []
        if p.suffix != ".png":
            problems.append("not a lowercase .png")
        else:
            with Image.open(p) as im:
                if im.format != "PNG":
                    problems.append(f"format {im.format}")
                if im.size != (W, H):
                    problems.append(f"size {im.size}")
                if im.mode != "L":
                    problems.append(f"mode {im.mode} (want L, 8-bit gray)")
                if "icc_profile" in im.info:
                    problems.append("has ICC profile")
        if problems:
            bad += 1
            print(f"BAD  {p.name}: {', '.join(problems)}")
    print(f"{len(files) - bad}/{len(files)} OK in {folder}")
    return 1 if bad or not files else 0


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("src", nargs="?", type=Path)
    ap.add_argument("-o", "--out", type=Path)
    ap.add_argument("--mode", choices=["auto", "fit", "crop", "rotate"], default="auto")
    ap.add_argument("--no-caption", action="store_true")
    ap.add_argument("--captions", type=Path, help="CSV filename,caption (default: SRC/captions.csv)")
    ap.add_argument("--font")
    ap.add_argument("--max-crop", type=float, default=100, metavar="PCT",
                    help="crop mode: cut at most PCT%% of the overhanging side, pad the rest (default 100 = no limit)")
    ap.add_argument("--check", type=Path, metavar="DIR")
    ap.add_argument("--push", action="store_true",
                    help="replace /mnt/us/linkss/screensavers/ on the Kindle over SSH")
    ap.add_argument("--host", default="kindle-ko",
                    help="SSH alias for --push (default kindle-ko = KOReader's SSH; kindle = USBNetwork)")
    a = ap.parse_args()

    if a.check:
        return check(a.check)
    if not a.src or not a.src.is_dir():
        ap.error("SRC_DIR is required and must be a folder")
    out = a.out or a.src.parent / "out"
    out.mkdir(parents=True, exist_ok=True)

    table: dict[str, str] = {}
    cap_csv = a.captions or a.src / "captions.csv"
    if cap_csv.is_file():
        with cap_csv.open(newline="", encoding="utf-8") as f:
            table = {row[0]: row[1] for row in csv.reader(f) if len(row) >= 2}
    # Per-image crop limit: SRC/crop.csv with lines "filename,max_crop_percent" (e.g. "poster.jpg,0").
    crops: dict[str, float] = {}
    crop_csv = a.src / "crop.csv"
    if crop_csv.is_file():
        with crop_csv.open(newline="", encoding="utf-8") as f:
            crops = {row[0].strip(): float(row[1]) for row in csv.reader(f)
                     if len(row) >= 2 and not row[0].startswith("#")}

    srcs = sorted(p for p in a.src.iterdir() if p.suffix.lower() in EXTS)
    if not srcs:
        print(f"no images in {a.src}")
        return 1
    for old in out.glob("*.png"):
        old.unlink()
    for i, p in enumerate(srcs, 1):
        cap = "" if a.no_caption else caption_for(p, table)
        img = quantize16(render(p, a.mode, cap, a.font, crops.get(p.name, a.max_crop)))
        img.info.clear()
        dst = out / f"ss_{i:03d}.png"
        img.save(dst, optimize=True)   # mode L -> 8-bit grayscale PNG, no ICC
        print(f"{p.name} -> {dst.name}" + (f"  [{cap}]" if cap else ""))

    if check(out):
        return 1
    if a.push:
        remote = "/mnt/us/linkss/screensavers"
        r = subprocess.run(["ssh", a.host, f"test -d {remote} && rm -f {remote}/*.png && echo ok"],
                           check=False, capture_output=True, text=True)
        if "ok" not in r.stdout:
            print(f"ERROR: {remote} missing on the Kindle (linkss not installed?) or ssh failed")
            return 1
        pngs = [str(p) for p in sorted(out.glob("*.png"))]
        if subprocess.run(["scp", "-q", *pngs, f"{a.host}:{remote}/"], check=False).returncode:
            print("ERROR: scp failed")
            return 1
        print(f"pushed {len(pngs)} files to {remote}. KOReader picks them up at the next sleep; the stock (linkss) sleep screen needs an unplugged restart.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
