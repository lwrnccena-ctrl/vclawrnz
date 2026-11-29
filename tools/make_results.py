# Draws the two round-end screens as PNG frames (no text that changes): app/src/main/assets/results/results.png and payout.png
# The game puts only the changing numbers, names and portraits on top, so the panels are one bitmap each instead of many layers.
import os, sys
from PIL import Image, ImageDraw, ImageFont
SS = 3
FONTS = ["/system/fonts/NotoSerif-Bold.ttf", "/system/fonts/NotoSerif-Black.ttf", "/system/fonts/DroidSerif-Bold.ttf",
         "/system/fonts/NotoSerif-Regular.ttf", "/usr/share/fonts/truetype/dejavu/DejaVuSerif-Bold.ttf"]
def font(px):
    for p in FONTS:
        if os.path.exists(p):
            f = ImageFont.truetype(p, int(px))
            try: f.set_variation_by_axes([800])
            except Exception: pass
            return f
    return ImageFont.load_default(int(px))
BODY, CELL, LABEL = (0x15, 0x10, 0x12, 255), (0x0C, 0x08, 0x0A, 255), (0x24, 0x1D, 0x20, 255)
BRONZE, GOLD, CREAM, PINK, LINE = (0x8A, 0x5A, 0x2B, 255), (0xF2, 0xC1, 0x4E, 255), (0xF6, 0xEB, 0xCB, 255), (0xE9, 0xA0, 0xA0, 255), (0x3A, 0x33, 0x38, 255)

class Canvas:
    def __init__(self, w, h):
        self.w, self.h = w, h
        self.img = Image.new("RGBA", (w*SS, h*SS), (0, 0, 0, 0)); self.d = ImageDraw.Draw(self.img)
    def s(self, v): return [round(x*SS) for x in v]
    def rrect(self, box, r, fill=None, outline=None, width=0):
        self.d.rounded_rectangle(self.s(box), round(r*SS), fill=fill, outline=outline, width=round(width*SS))
    def rect(self, box, fill): self.d.rectangle(self.s(box), fill=fill)
    def line(self, p, fill, width): self.d.line(self.s(p), fill=fill, width=round(width*SS))
    def text(self, xy, t, px, fill, anchor="mm", spacing=0):
        f = font(px*SS)
        if not spacing: self.d.text((xy[0]*SS, xy[1]*SS), t, font=f, fill=fill, anchor=anchor); return
        widths = [self.d.textlength(c, font=f) for c in t]; total = sum(widths) + spacing*SS*(len(t)-1)
        x = xy[0]*SS - total/2
        for c, cw in zip(t, widths): self.d.text((x, xy[1]*SS), c, font=f, fill=fill, anchor="lm"); x += cw + spacing*SS
    def plate(self, cx, top, w, h, title):
        x0, x1, c = cx-w/2, cx+w/2, 26
        pts = [(x0+c, top), (x1-c, top), (x1, top+h/2), (x1-c, top+h), (x0+c, top+h), (x0, top+h/2)]
        self.d.polygon([(round(x*SS), round(y*SS)) for x, y in pts], fill=(0x0C, 0x08, 0x0A, 255), outline=GOLD, width=3*SS)
        self.text((cx, top+h/2+2), title, 44, CREAM, spacing=5)
    def frame(self, top):
        self.rrect((2, top, self.w-2, self.h-2), 16, fill=BODY, outline=BRONZE, width=5)
        self.rrect((11, top+9, self.w-11, self.h-11), 12, outline=(0xF2, 0xC1, 0x4E, 200), width=2)
    def save(self, path):
        os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
        self.img.resize((self.w, self.h), Image.LANCZOS).save(path, optimize=True)
        print("drew", path, os.path.getsize(path)//1024, "KB")

def results(path):
    c = Canvas(1500, 920); c.frame(40)
    for x0, x1 in ((30, 750), (750, 1470)): c.rrect((x0+6, 112, x1-6, 490), 10, fill=CELL, outline=LINE, width=2)
    c.rrect((36, 508, 1464, 774), 10, fill=CELL, outline=LINE, width=2)
    for cx in (390, 1110): c.rrect((cx-71, 154, cx+71, 296), 8, outline=BRONZE, width=4)
    c.rrect((750-61, 522, 750+61, 644), 8, outline=BRONZE, width=4)
    for cx, y in ((390, 358), (1110, 358), (750, 702)): c.text((cx, y), "HAND'S VALUE", 24, (0xD9, 0xCD, 0xB3, 255), spacing=2)
    c.text((270, 574), "BALANCE", 26, (0xD9, 0xCD, 0xB3, 255), spacing=3)
    c.text((1230, 574), "TOTAL EARNINGS", 26, (0xD9, 0xCD, 0xB3, 255), spacing=3)
    c.plate(750, 0, 640, 84, "GAME RESULTS")
    c.save(path)

ROWS = ["Normal Win", "Bonus Cards", "Four of a Kind", "Fight", "Burned Players", "Hitter's Pot"]
def payout(path):
    c = Canvas(1520, 920); c.frame(40)
    for cx in (645, 985, 1325): c.rrect((cx-49, 132, cx+49, 230), 8, outline=BRONZE, width=4)
    for i, name in enumerate(ROWS + ["Total"]):
        y = 276 + i*70 + (4 if i == 6 else 0)
        c.rect((30, y, 470, y+60), (0x1B, 0x15, 0x17, 255))
        c.text((452, y+31), name, 30, PINK if i < 6 else GOLD, anchor="rm")
        for x in (480, 820, 1160): c.rect((x, y, x+330, y+60), LABEL)
    c.plate(760, 0, 700, 84, "PAYOUT DETAILS")
    c.save(path)

out = sys.argv[1] if len(sys.argv) > 1 else "app/src/main/assets/results"
results(os.path.join(out, "results.png")); payout(os.path.join(out, "payout.png"))
