# Draws the pictures of the main page tiles: app/src/main/assets/tiles/
#   tile_classic.png, tile_joker.png (+ _f for the focused look): the whole slab with its shadow, edge, border and ALL its text
#   card_<rank>_<suit>.png: the floating cards of the fans, each with its cast shadow and edge
# The game moves these pictures (float, sway, lift) and does no text layout or shape drawing for them.
# Run from the project root:  python tools/make_tiles.py app/src/main/assets
import os, sys, math
from PIL import Image, ImageDraw, ImageFont, ImageChops
SS = 3
W, H = 680, 520            # the slab
CW, CH = 700, 560          # the picture: the slab plus its cast shadow
BG, GOLD, CREAM, DK, DK2 = (0x1A, 0x07, 0x10), (0xF2, 0xC1, 0x4E), (0xF6, 0xEB, 0xCB), (0x8A, 0x64, 0x18), (0x5A, 0x40, 0x0C)
STATIC = {900: ["Roboto-Black.ttf", "Roboto-Bold.ttf"], 700: ["Roboto-Bold.ttf"], 500: ["Roboto-Medium.ttf", "Roboto-Regular.ttf"]}
DIRS = ["/system/fonts", "/system/product/fonts", "/usr/share/fonts/truetype/dejavu"]
def font(px, weight):
    for n in STATIC[weight]:
        for d in DIRS:
            p = os.path.join(d, n)
            if os.path.exists(p): return ImageFont.truetype(p, int(px))
    for n in ("Roboto-Regular.ttf", "Roboto[wdth,wght].ttf", "RobotoStatic-Regular.ttf"):     # the system's variable Roboto
        for d in DIRS:
            p = os.path.join(d, n)
            if os.path.exists(p):
                f = ImageFont.truetype(p, int(px))
                try: f.set_variation_by_axes([weight])
                except Exception:
                    try: f.set_variation_by_axes([100, weight])
                    except Exception: pass
                return f
    p = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
    return ImageFont.truetype(p, int(px)) if os.path.exists(p) else ImageFont.load_default(int(px))
ASC = 0.928   # Roboto ascent: where the baseline sits below the top of a text line

def mask(size, box, r):
    m = Image.new("L", (size[0]*SS, size[1]*SS), 0)
    ImageDraw.Draw(m).rounded_rectangle([round(v*SS) for v in box], round(r*SS), fill=255)
    return m
def solid(size, rgb, alpha, m):
    layer = Image.new("RGBA", (size[0]*SS, size[1]*SS), rgb + (255,))
    layer.putalpha(m.point(lambda v: v * alpha // 255))
    return layer

def tile(path, title, tagline, lines, focused, deco=None):
    size = (CW, CH)
    img = Image.new("RGBA", (CW*SS, CH*SS), (0, 0, 0, 0))
    img = Image.alpha_composite(img, solid(size, (0, 0, 0), round(255 * (0.30 if focused else 0.45)), mask(size, (14, 34, 14+W, 34+H), 22)))   # cast shadow
    img = Image.alpha_composite(img, solid(size, DK if focused else DK2, 255, mask(size, (0, 16, W, 16+H), 22)))                              # the slab's edge
    face = mask(size, (0, 0, W, H), 22)
    img = Image.alpha_composite(img, solid(size, BG, 255, face))                                                                             # the face
    over = Image.new("RGBA", img.size, (0, 0, 0, 0)); o = ImageDraw.Draw(over)
    bw = 8 if focused else 4
    o.rounded_rectangle([0, 0, W*SS-1, H*SS-1], 22*SS, outline=(255, 255, 255, 255) if focused else GOLD + (255,), width=bw*SS)               # border, inside the shape
    o.rounded_rectangle([14*SS, 14*SS, (W-14)*SS, (H-14)*SS], 14*SS, outline=GOLD + (77,), width=2*SS)                                          # inner bevel
    img = Image.alpha_composite(img, over)
    gloss = Image.new("L", img.size, 0); g = ImageDraw.Draw(gloss)                                                                           # glossy top: white 9% fading out over 170 px
    for y in range(170*SS): g.line([(0, y), (W*SS, y)], fill=round(255 * 0.09 * (1 - y/(170*SS))))
    gl = Image.new("RGBA", img.size, (255, 255, 255, 255)); gl.putalpha(ImageChops.multiply(gloss, face))
    img = Image.alpha_composite(img, gl)
    d = ImageDraw.Draw(img)
    def text(t, top, px, weight, fill, spacing=0):
        f = font(px*SS, weight); widths = [d.textlength(c, font=f) for c in t]
        total = sum(widths) + spacing*SS*len(t)
        x = W/2*SS - total/2; y = (top + ASC*px)*SS
        for c, cw in zip(t, widths):
            d.text((x, y), c, font=f, fill=fill + (255,), anchor="ls"); x += cw + spacing*SS
    text(title, 253, 64, 900, DK2, 4); text(title, 250, 64, 900, GOLD, 4)
    text(tagline, 336, 26, 700, CREAM, 3)
    for i, l in enumerate(lines): text(l, 398 + i*44, 27, 500, CREAM)
    if deco: deco(img)
    save(img.resize((CW, CH), Image.LANCZOS), path)

def records_labels(img):
    # Time Trial tile: the two labels of the records line; the numbers are the pictures num_*.png placed by the game after them
    d = ImageDraw.Draw(img); f = font(24*SS, 700)
    for label, right in (("BEST STREAK", 300), ("FASTEST WIN", 545)):
        d.text((right*SS - d.textlength(label, font=f), (442 + ASC*24)*SS), label, font=f, fill=CREAM + (255,), anchor="ls")

def time_deco(img):
    stopwatch(img); records_labels(img)

def numeral(path, ch):
    img = Image.new("RGBA", (18*SS, 34*SS), (0, 0, 0, 0)); d = ImageDraw.Draw(img)
    d.text((9*SS, 26*SS), ch, font=font(24*SS, 900), fill=GOLD + (255,), anchor="ms")
    save(img.resize((18, 34), Image.LANCZOS), path)

def stopwatch(img):
    # Time Trial tile: a gold stopwatch on the left of the slab (the floating cards sit on its right)
    d = ImageDraw.Draw(img)
    cx, cy, r = 190, 142, 72
    p = lambda v: round(v * SS)
    d.rounded_rectangle([p(cx-12), p(cy-r-26), p(cx+12), p(cy-r-4)], p(4), fill=DK + (255,))             # the crown's stem
    d.rounded_rectangle([p(cx-22), p(cy-r-36), p(cx+22), p(cy-r-24)], p(5), fill=GOLD + (255,))          # the crown's button
    d.ellipse([p(cx-r-6), p(cy-r-6), p(cx+r+6), p(cy+r+6)], fill=DK2 + (255,))                           # case edge
    d.ellipse([p(cx-r), p(cy-r), p(cx+r), p(cy+r)], fill=GOLD + (255,))                                  # case
    d.ellipse([p(cx-r+9), p(cy-r+9), p(cx+r-9), p(cy+r-9)], fill=CREAM + (255,))                         # face
    d.pieslice([p(cx-r+16), p(cy-r+16), p(cx+r-16), p(cy+r-16)], -90, 10, fill=(0xE5, 0x48, 0x4D, 255))   # the time that ran out
    for i in range(12):
        a = math.radians(i * 30); r1 = r - 14; r2 = r - (26 if i % 3 == 0 else 21)
        d.line([p(cx + r1*math.sin(a)), p(cy - r1*math.cos(a)), p(cx + r2*math.sin(a)), p(cy - r2*math.cos(a))], fill=DK2 + (255,), width=p(3 if i % 3 == 0 else 2))
    a = math.radians(10)
    d.line([p(cx), p(cy), p(cx + 50*math.sin(a)), p(cy - 50*math.cos(a))], fill=BG + (255,), width=p(4))   # the hand
    d.ellipse([p(cx-6), p(cy-6), p(cx+6), p(cy+6)], fill=BG + (255,))                                    # the hub


def sprite(path, face_png):
    size = (120, 168)
    img = Image.new("RGBA", (120*SS, 168*SS), (0, 0, 0, 0))
    img = Image.alpha_composite(img, solid(size, (0, 0, 0), round(255 * 0.35), mask(size, (6, 10, 116, 164), 12)))     # cast shadow
    img = Image.alpha_composite(img, solid(size, (0xCF, 0xC6, 0xAE), 255, mask(size, (0, 5, 110, 159), 12)))           # the card's edge
    img = Image.alpha_composite(img, solid(size, (0xFB, 0xF7, 0xEE), 255, mask(size, (0, 0, 110, 154), 9.9)))          # the card body
    card = Image.open(face_png).convert("RGBA").resize((110*SS, 154*SS), Image.LANCZOS)
    layer = Image.new("RGBA", img.size, (0, 0, 0, 0)); layer.paste(card, (0, 0))
    img = Image.alpha_composite(img, layer)
    save(img.resize((120, 168), Image.LANCZOS), path)

def save(im, path):
    os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
    im.save(path, optimize=True); print("drew", path, os.path.getsize(path)//1024, "KB")

assets = sys.argv[1] if len(sys.argv) > 1 else "app/src/main/assets"
out = os.path.join(assets, "tiles")
TILES = [("classic", "CLASSIC", "THE TRADITIONAL GAME", ["52 cards, no jokers", "Sets and runs, sapaw, fight, Tongits"], None),
         ("joker", "JOKER SAGA", "TWO JOKERS JOIN THE DECK", ["54 cards: 2 jokers", "Jokers are wild in your hand, never dropped"], None),
         ("time", "TIME TRIAL", "BEAT THE CLOCK", ["15 sec a turn, the clock shrinks"], time_deco)]   # records line: labels here, numbers are num_*.png
for name, title, tag, lines, deco in TILES:
    tile(os.path.join(out, "tile_%s.png" % name), title, tag, lines, False, deco)
    tile(os.path.join(out, "tile_%s_f.png" % name), title, tag, lines, True, deco)
for c in ("ace_spades", "king_hearts", "queen_clubs", "joker_spades", "joker_hearts"):
    sprite(os.path.join(out, "card_%s.png" % c), os.path.join(assets, "cards", c + ".png"))
for name, ch in [(str(i), str(i)) for i in range(10)] + [("dash", "-"), ("s", "s")]:
    numeral(os.path.join(out, "num_%s.png" % name), ch)
