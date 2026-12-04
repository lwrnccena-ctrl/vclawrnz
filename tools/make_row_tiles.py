# Draws the wide "row" slabs of the menu pages (tiles stacked in a column on the right): app/src/main/assets/tiles/tile_row_<h>.png and _f.png
# Only the slab (shadow, edge, border, gloss, bevel) is a picture; the texts and floating cards are drawn by the game on top.
# Run from the project root:  python tools/make_row_tiles.py app/src/main/assets
import os, sys
from PIL import Image, ImageDraw, ImageChops
SS = 3
W = 1040
BG, GOLD, DK, DK2 = (0x1A, 0x07, 0x10), (0xF2, 0xC1, 0x4E), (0x8A, 0x64, 0x18), (0x5A, 0x40, 0x0C)
def mask(size, box, r):
    m = Image.new("L", (size[0]*SS, size[1]*SS), 0)
    ImageDraw.Draw(m).rounded_rectangle([round(v*SS) for v in box], round(r*SS), fill=255)
    return m
def solid(size, rgb, alpha, m):
    layer = Image.new("RGBA", (size[0]*SS, size[1]*SS), rgb + (255,))
    layer.putalpha(m.point(lambda v: v * alpha // 255))
    return layer
def slab(path, H, focused):
    CW, CH = W + 20, H + 40
    size = (CW, CH)
    img = Image.new("RGBA", (CW*SS, CH*SS), (0, 0, 0, 0))
    img = Image.alpha_composite(img, solid(size, (0, 0, 0), round(255 * (0.30 if focused else 0.45)), mask(size, (14, 34, 14+W, 34+H), 22)))
    img = Image.alpha_composite(img, solid(size, DK if focused else DK2, 255, mask(size, (0, 16, W, 16+H), 22)))
    face = mask(size, (0, 0, W, H), 22)
    img = Image.alpha_composite(img, solid(size, BG, 255, face))
    over = Image.new("RGBA", img.size, (0, 0, 0, 0)); o = ImageDraw.Draw(over)
    bw = 8 if focused else 4
    o.rounded_rectangle([0, 0, W*SS-1, H*SS-1], 22*SS, outline=(255, 255, 255, 255) if focused else GOLD + (255,), width=bw*SS)
    o.rounded_rectangle([14*SS, 14*SS, (W-14)*SS, (H-14)*SS], 14*SS, outline=GOLD + (77,), width=2*SS)
    img = Image.alpha_composite(img, over)
    gh = min(170, H // 2)
    gloss = Image.new("L", img.size, 0); g = ImageDraw.Draw(gloss)
    for y in range(gh*SS): g.line([(0, y), (W*SS, y)], fill=round(255 * 0.09 * (1 - y/(gh*SS))))
    gl = Image.new("RGBA", img.size, (255, 255, 255, 255)); gl.putalpha(ImageChops.multiply(gloss, face))
    img = Image.alpha_composite(img, gl)
    img.resize((CW, CH), Image.LANCZOS).save(path, optimize=True)
if __name__ == "__main__":
    out = os.path.join(sys.argv[1] if len(sys.argv) > 1 else "app/src/main/assets", "tiles")
    for H in (214, 330):
        slab(os.path.join(out, f"tile_row_{H}.png"), H, False)
        slab(os.path.join(out, f"tile_row_{H}_f.png"), H, True)
    print("done")
