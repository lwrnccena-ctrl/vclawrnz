# Draws the wide row tiles of the menu pages (tiles stacked in a column on the right): app/src/main/assets/tiles/row_<name>.png and row_<name>_f.png
# The slab (shadow, edge, border, gloss, bevel) and the tile's name are all in the picture; only the floating cards are drawn by the game on top.
# Run from the project root:  python tools/make_row_tiles.py app/src/main/assets
import os, sys
from PIL import Image, ImageDraw, ImageChops, ImageFont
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
RP = "/usr/share/fonts/truetype/google-fonts/ofl/roboto/Roboto[wdth,wght].ttf"
SYS = ["/system/fonts/Roboto-Black.ttf", "/system/fonts/Roboto-Bold.ttf"]
def font(px, weight=900):
    for p in SYS:
        if os.path.exists(p): return ImageFont.truetype(p, int(px))
    if os.path.exists(RP):
        f = ImageFont.truetype(RP, int(px))
        try:
            vals = []
            for a in f.get_variation_axes():
                n = a["name"] if isinstance(a["name"], str) else a["name"].decode()
                vals.append(weight if "eight" in n else 100)
            f.set_variation_by_axes(vals)
        except Exception: pass
        return f
    return ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", int(px))
def text_width(d, t, f, sp): return sum(d.textlength(c, font=f) + sp for c in t) - sp
def slab(path, H, focused, title):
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
    # the name: gold with a dark shadow, as large as fits, centred vertically in the part right of the cards
    big = H > 300
    tx = (450 if big else 440) * SS
    avail = (W - (450 if big else 440) - 34) * SS
    txt = Image.new("RGBA", img.size, (0, 0, 0, 0)); td = ImageDraw.Draw(txt)
    sp = 4 * SS
    px = (96 if big else 70) * SS
    while px > 20 * SS and text_width(td, title, font(px), sp) > avail: px -= SS
    f = font(px); top = (H * SS - f.getbbox("H")[3]) / 2 - f.getbbox("H")[1] / 2
    x0 = tx + (avail - text_width(td, title, f, sp)) / 2      # centred in the part right of the cards
    for off, col in ((3 * SS, DK2 + (255,)), (0, GOLD + (255,))):
        x = x0
        for ch in title:
            td.text((x + off, top + off), ch, font=f, fill=col); x += td.textlength(ch, font=f) + sp
    img = Image.alpha_composite(img, txt)
    img.resize((CW, CH), Image.LANCZOS).save(path, optimize=True)
TILES = {   # name -> (height, title)
    "play_offline": (330, "PLAY OFFLINE"), "play_online": (330, "PLAY ONLINE"),
    "classic": (214, "CLASSIC"), "joker_saga": (214, "JOKER SAGA"), "time_trial": (214, "TIME TRIAL"),
    "quick_match": (214, "QUICK MATCH"), "create_room": (214, "CREATE ROOM"), "join_room": (214, "JOIN ROOM"),
}
if __name__ == "__main__":
    out = os.path.join(sys.argv[1] if len(sys.argv) > 1 else "app/src/main/assets", "tiles")
    for name, (H, title) in TILES.items():
        slab(os.path.join(out, f"row_{name}.png"), H, False, title)
        slab(os.path.join(out, f"row_{name}_f.png"), H, True, title)
    print("done")
