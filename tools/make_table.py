# Draws the green felt (gradient, woven texture, two rows of stitches, faint LWRNZ CASINO) as one PNG: app/src/main/assets/table/felt.png
import os, sys
from PIL import Image, ImageDraw, ImageFont
W, H, SS = 1920, 385, 3
FONTS = ["/system/fonts/NotoSerif-Bold.ttf", "/system/fonts/NotoSerif-Black.ttf", "/system/fonts/DroidSerif-Bold.ttf",
         "/system/fonts/NotoSerif-Regular.ttf", "/usr/share/fonts/truetype/dejavu/DejaVuSerif-Bold.ttf"]
def font(px):
    for p in FONTS:
        if os.path.exists(p):
            f = ImageFont.truetype(p, int(px))
            try: f.set_variation_by_axes([900])
            except Exception: pass
            return f
    return ImageFont.load_default(int(px))
w, h = W*SS, H*SS
top, bot = (0x12, 0x3D, 0x28), (0x0C, 0x2A, 0x1B)
img = Image.new("RGB", (w, h)); d = ImageDraw.Draw(img)
for y in range(h):
    t = y/(h-1); d.line([(0, y), (w, y)], fill=tuple(round(top[i]+(bot[i]-top[i])*t) for i in range(3)))
# faint gold name, 10% visible, 96 units, letter spacing 14, centred in the felt
f = font(96*SS); text = "LWRNZ CASINO"; sp = 14*SS
widths = [d.textlength(c, font=f) for c in text]; total = sum(widths) + sp*len(text)
x = (w - total)/2; layer = Image.new("RGBA", (w, h), (0,0,0,0)); ld = ImageDraw.Draw(layer)
for c, cw in zip(text, widths):
    ld.text((x, h*192/385), c, font=f, fill=(0xF2, 0xC1, 0x4E, 26), anchor="lm"); x += cw + sp
img = Image.alpha_composite(img.convert("RGBA"), layer); d = ImageDraw.Draw(img)
# stitches: two rows, 12 long, 3 thick, every 26
x = 24
while x < 1900:
    for y in (20, 362): d.line([((x-6)*SS, y*SS), ((x+6)*SS, y*SS)], fill=(0,0,0,255), width=3*SS)
    x += 26
img = img.convert("RGB").resize((W, H), Image.LANCZOS).convert("RGBA")
# the fine woven texture of the felt (the same 128x128 tile the game used on HIGH graphics), repeated over the whole felt
import random
rnd = random.Random(7); tile = Image.new("RGBA", (128, 128)); tp = tile.load()
for ty in range(128):
    for tx in range(128):
        v = (5.0 if (((tx >> 1) + (ty >> 1)) & 1) == 0 else -5.0) + rnd.gauss(0, 9)
        a = int(min(34.0, abs(v)*1.6)); tp[tx, ty] = (255, 255, 255, a) if v > 0 else (0, 0, 0, a)
weave = Image.new("RGBA", (W, H))
for ox in range(0, W, 128):
    for oy in range(0, H, 128): weave.paste(tile, (ox, oy))
img = Image.alpha_composite(img, weave).convert("RGB")
os.makedirs(os.path.dirname(sys.argv[1]) or ".", exist_ok=True)
img.save(sys.argv[1], optimize=True)
print("felt drawn:", os.path.getsize(sys.argv[1])//1024, "KB")
