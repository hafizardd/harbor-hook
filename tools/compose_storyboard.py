"""Composites 12 posed diorama PNGs (S1-S12) into docs/storyboard/storyboard_sheet.png
with shot titles, camera-move arrows, and beat captions.

Usage:
    python tools/compose_storyboard.py <raw_dir> docs/storyboard/storyboard_sheet.png
"""
import math
import os
import sys
from PIL import Image, ImageDraw, ImageFont

PANELS = [
    ("s01_ferry_arrival.png", "S1  Ferry Arrival", "Low sea arc, 36mm  /  Dawn", "Ferry horn, dark lighthouse, Solveig's letter.", (0.82, 0.42), (0.48, 0.48)),
    ("s02_the_shack.png", "S2  Aunt Solveig's Desk", "Macro push, 24mm  /  Morning", "Dust on the logbook; first promise choice.", (0.76, 0.72), (0.50, 0.48)),
    ("s03_first_catch.png", "S3  First Catch", "Water-skim OTS, 33mm  /  Day", "Silver splash into the net; journal opens.", (0.22, 0.62), (0.64, 0.44)),
    ("s04_tarp_off.png", "S4  Tarp Off", "Lateral dolly, 28mm  /  Afternoon", "Gunnar: 'She will float. Probably.'", (0.18, 0.54), (0.82, 0.50)),
    ("s05_pella_cafe.png", "S5  Lights in the Cafe", "Uphill crane, 30mm  /  Golden Hr", "Chimney curls; awning lifts; cafe reopens.", (0.28, 0.76), (0.56, 0.36)),
    ("s06_festival_y1.png", "S6  Festival Year 1", "Twilight orbit, 33mm  /  Dusk", "Lanterns glow; Mara & Mayor toast the dock.", (0.18, 0.46), (0.82, 0.40)),
    ("s07_the_offer.png", "S7  The Offer", "Low outer quay, 35mm  /  Late Dusk", "Calder Voss brings Northgate buyout #1.", (0.78, 0.68), (0.44, 0.38)),
    ("s08_lighthouse_lit.png", "S8  Lighthouse Lit", "Headland sweep, 30mm  /  Night", "Beacon sweeps the cove; town lights answer.", (0.24, 0.58), (0.72, 0.32)),
    ("s09_empty_nets.png", "S9  Empty Nets", "High pullback, 34mm  /  Cool Morn", "Outer Shelf crash; Dr. Haddad arrives.", (0.48, 0.48), (0.80, 0.22)),
    ("s10_the_ferry.png", "S10  The Ferry", "Wharf track, 29mm  /  Crisp Day", "Juno departs with crates for branch harbor.", (0.78, 0.56), (0.20, 0.46)),
    ("s11_council_vote.png", "S11  Council Vote", "Slope descent, 27mm  /  Night", "All 9 townsfolk light lanterns for the vote.", (0.50, 0.22), (0.50, 0.68)),
    ("s12_epilogue.png", "S12  Epilogue", "Wide orbit, 34mm  /  Golden Sunset", "Ending A/B/C montage into Endless Mode.", (0.20, 0.36), (0.78, 0.36)),
]


def load_font(size: int, bold: bool = False):
    candidates = [
        "game/ui/fonts/Nunito-800.ttf" if bold else "game/ui/fonts/Nunito-600.ttf",
        "C:/Windows/Fonts/segoeuib.ttf" if bold else "C:/Windows/Fonts/segoeui.ttf",
        "C:/Windows/Fonts/arialbd.ttf" if bold else "C:/Windows/Fonts/arial.ttf",
    ]
    for path in candidates:
        if os.path.exists(path):
            try:
                return ImageFont.truetype(path, size)
            except Exception:
                pass
    return ImageFont.load_default()


def draw_arrow(draw: ImageDraw.ImageDraw, p0: tuple[float, float], p1: tuple[float, float], color=(242, 102, 43, 235)):
    x0, y0 = p0
    x1, y1 = p1
    draw.line((x0, y0, x1, y1), fill=(255, 255, 255, 210), width=7)
    draw.line((x0, y0, x1, y1), fill=color, width=4)
    ang = math.atan2(y1 - y0, x1 - x0)
    head = 15.0
    a1 = ang + math.pi * 0.80
    a2 = ang - math.pi * 0.80
    pts = [(x1, y1), (x1 + math.cos(a1) * head, y1 + math.sin(a1) * head), (x1 + math.cos(a2) * head, y1 + math.sin(a2) * head)]
    draw.polygon(pts, fill=color, outline=(255, 255, 255, 220))


def main():
    raw_dir = sys.argv[1]
    out_path = sys.argv[2]
    os.makedirs(os.path.dirname(os.path.abspath(out_path)), exist_ok=True)

    cols, rows = 4, 3
    cell_w, img_h, cap_h = 420, 236, 74
    pad, gap, hdr_h = 28, 18, 86
    total_w = pad * 2 + cols * cell_w + (cols - 1) * gap
    total_h = hdr_h + pad + rows * (img_h + cap_h) + (rows - 1) * gap + pad

    bg = (247, 241, 226)
    ink = (28, 43, 48)
    muted = (86, 104, 108)
    orange = (242, 102, 43)
    border = (204, 179, 140)

    sheet = Image.new("RGB", (total_w, total_h), bg)
    draw = ImageDraw.Draw(sheet, "RGBA")

    f_h1 = load_font(30, True)
    f_sub = load_font(15, False)
    f_title = load_font(15, True)
    f_meta = load_font(11, True)
    f_beat = load_font(12, False)

    draw.text((pad, 22), "HARBOR HOOK  -  12-PANEL STORYBOARD (S1-S12)", font=f_h1, fill=orange)
    draw.text((pad, 58), "Skarra Isle  /  Lyngvik  /  Northgate Trawling Co.  -  Locked camera moves and story beats (Milestone 13 #72)", font=f_sub, fill=muted)
    draw.line((pad, hdr_h - 4, total_w - pad, hdr_h - 4), fill=border, width=2)

    for idx, (fname, title, meta, beat, a0, a1) in enumerate(PANELS):
        c = idx % cols
        r = idx // cols
        x = pad + c * (cell_w + gap)
        y = hdr_h + pad + r * (img_h + cap_h + gap)

        # Card backing
        draw.rounded_rectangle((x, y, x + cell_w, y + img_h + cap_h), radius=10, fill=(252, 248, 238), outline=border, width=2)

        img_path = os.path.join(raw_dir, fname)
        if os.path.exists(img_path):
            im = Image.open(img_path).convert("RGB").resize((cell_w - 4, img_h - 2), Image.Resampling.LANCZOS)
            sheet.paste(im, (x + 2, y + 2))
            draw_arrow(
                draw,
                (x + 2 + a0[0] * (cell_w - 4), y + 2 + a0[1] * (img_h - 2)),
                (x + 2 + a1[0] * (cell_w - 4), y + 2 + a1[1] * (img_h - 2)),
            )

        cy = y + img_h + 8
        draw.text((x + 12, cy), title, font=f_title, fill=orange)
        draw.text((x + 12, cy + 20), meta, font=f_meta, fill=muted)
        draw.text((x + 12, cy + 38), beat, font=f_beat, fill=ink)

    sheet.save(out_path, "PNG")
    print(f"STORYBOARD_SHEET_OK: {out_path} ({total_w}x{total_h})")


if __name__ == "__main__":
    main()
