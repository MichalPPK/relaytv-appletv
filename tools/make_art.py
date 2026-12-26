#!/usr/bin/env python3
"""Draws the demo's channel logos and posters and the Mac icon. pip install cairocffi pillow; run from the project folder."""
import io, json, math, os
import cairocffi as cairo
from PIL import Image

INFO = {"author": "xcode", "version": 1}

def save_set(folder, name, surface, jpg=False):
    d = f"{folder}/{name}.imageset"; os.makedirs(d, exist_ok=True)
    b = io.BytesIO(); surface.write_to_png(b); im = Image.open(b)
    fn = name.lower() + (".jpg" if jpg else ".png")
    (im.convert("RGB").save(f"{d}/{fn}", quality=88) if jpg else im.save(f"{d}/{fn}"))
    json.dump({"images": [{"idiom": "universal", "filename": fn}], "info": INFO}, open(f"{d}/Contents.json", "w"), indent=2)

def rgb(h): return tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))
def grad(c, w, h, a, b):
    g = cairo.LinearGradient(0, 0, w * .3, h); g.add_color_stop_rgb(0, *rgb(a)); g.add_color_stop_rgb(1, *rgb(b)); c.set_source(g); c.paint()
def circle(c, x, y, r, col, a=1): c.arc(x, y, r, 0, 7); c.set_source_rgba(*rgb(col), a); c.fill()
def hill(c, w, h, y, amp, phase, col):
    c.move_to(0, h)
    for x in range(0, w + 5, 5): c.line_to(x, y + amp * math.sin(x / w * 6.28 + phase))
    c.line_to(w, h); c.close_path(); c.set_source_rgb(*rgb(col)); c.fill()
def text(c, s, x, y, size, col="FFFFFF", bold=True):
    c.select_font_face("DejaVu Sans", cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_BOLD if bold else cairo.FONT_WEIGHT_NORMAL)
    c.set_font_size(size); e = c.text_extents(s); c.move_to(x - e[2] / 2 - e[0], y); c.set_source_rgb(*rgb(col)); c.show_text(s)

SHARED = "Resources/Shared.xcassets"
# ---- channel logos, 240 x 168 ----
def logo(name, bg, draw):
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, 240, 168); c = cairo.Context(s)
    r = 26
    for x, y, a in ((240 - r, r, -90), (240 - r, 168 - r, 0), (r, 168 - r, 90), (r, r, 180)):
        c.arc(x, y, r, math.radians(a), math.radians(a + 90))
    c.close_path(); c.clip(); grad(c, 240, 168, *bg); draw(c); save_set(SHARED, f"Demo-{name}", s)
def meadow(c):
    circle(c, 178, 52, 26, "FFE08A"); hill(c, 240, 168, 118, 12, 0, "2F8F5B"); hill(c, 240, 168, 138, 9, 2, "1F6B43")
def llama(c):
    c.set_source_rgb(1, 1, 1); c.set_line_width(16); c.set_line_cap(cairo.LINE_CAP_ROUND); c.set_line_join(cairo.LINE_JOIN_ROUND)
    c.move_to(74, 132); c.line_to(74, 96); c.line_to(136, 96); c.line_to(136, 132); c.move_to(136, 96); c.line_to(136, 48); c.line_to(160, 48); c.stroke()
    c.set_line_width(8); c.move_to(132, 44); c.line_to(130, 26); c.stroke()
def canal(c):
    c.set_line_width(9); c.set_source_rgb(1, 1, 1); c.arc(120, 118, 64, math.pi, 0); c.stroke(); c.move_to(34, 118); c.line_to(206, 118); c.stroke()
    circle(c, 120, 84, 13, "6FD3FF")
def matinee(c):
    c.set_source_rgb(1, 1, 1); c.rectangle(58, 46, 124, 76); c.fill()
    c.set_source_rgb(*rgb("8E2B52")); c.move_to(104, 62); c.line_to(104, 106); c.line_to(142, 84); c.close_path(); c.fill()
def bars(cols):
    def f(c):
        for i, k in enumerate(cols): c.set_source_rgb(*rgb(k)); c.rectangle(i * 240 / len(cols), 0, 240 / len(cols) + 1, 168); c.fill()
        c.set_source_rgba(0, 0, 0, .75); c.rectangle(0, 112, 240, 56); c.fill()
    return f
def bars_hd(c): bars(["C0C0C0", "C0C000", "00C0C0", "00C000", "C000C0", "C00000", "0000C0"])(c); text(c, "HD", 120, 153, 38)
logo("meadow", ("6FC3F7", "BDE8FF"), meadow); logo("llama", ("F2A65A", "D9643A"), llama); logo("canal", ("1B2A4A", "3B2F7F"), canal)
logo("matinee", ("C0396B", "6E1E45"), matinee); logo("test1", ("000000", "000000"), bars(["C0C0C0", "C0C000", "00C0C0", "00C000", "C000C0", "C00000", "0000C0"]))
logo("test2", ("000000", "000000"), bars_hd)

# ---- posters, 480 x 720 ----
def poster(name, a, b, draw, lines):
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, 480, 720); c = cairo.Context(s); grad(c, 480, 720, a, b); draw(c)
    y = 90
    for ln in lines: text(c, ln, 240, y, 50); y += 60
    save_set(SHARED, f"Demo-poster-{name}", s, jpg=True)
def p_bunny(c):
    circle(c, 360, 300, 60, "FFF1B8"); hill(c, 480, 720, 470, 26, 0, "4FAE6A"); hill(c, 480, 720, 540, 20, 2, "2F8F5B")
    for dx in (-26, 26): c.save(); c.translate(200 + dx, 400); c.rotate(dx / 160); c.scale(.32, 1); c.arc(0, 0, 80, 0, 7); c.restore(); c.set_source_rgb(*rgb("E9E4DA")); c.fill()
    circle(c, 200, 500, 62, "E9E4DA"); circle(c, 200, 620, 100, "E9E4DA")
def p_steel(c):
    circle(c, 240, 420, 150, "FFB067", .9); circle(c, 240, 420, 104, "2A2440"); circle(c, 240, 420, 34, "FF5A3C")
    c.set_source_rgb(*rgb("15122A"))
    for i in range(12): c.rectangle(i * 42 - 8, 560 - (i * 37 % 90), 40, 300); c.fill()
def p_llama(c):
    for i in range(60): circle(c, (i * 97) % 480, (i * 61) % 560, 2 + i % 3, "FFFFFF", .8)
    hill(c, 480, 720, 420, 40, 1, "BFD9EC"); hill(c, 480, 720, 520, 18, 3, "FFFFFF")
    c.set_source_rgb(*rgb("B5743C")); c.set_line_width(44); c.set_line_cap(cairo.LINE_CAP_ROUND); c.set_line_join(cairo.LINE_JOIN_ROUND)
    c.move_to(160, 590); c.line_to(160, 490); c.line_to(300, 490); c.line_to(300, 590); c.move_to(300, 490); c.line_to(300, 350); c.line_to(345, 350); c.stroke()
    c.set_line_width(16); c.move_to(290, 335); c.line_to(284, 296); c.stroke()
poster("bunny", "57B8F2", "BFEAFF", p_bunny, ["Big Buck", "Bunny"])
poster("steel", "2B1F4D", "7A3B5E", p_steel, ["Tears", "of Steel"])
poster("caminandes", "2D5F8B", "8DB9D8", p_llama, ["Caminandes"])

# ---- Mac icon: the iPhone icon on Apple's rounded Mac tile ----
src = Image.open("Resources/iPad.xcassets/AppIcon.appiconset/icon-1024.png").convert("RGB") if os.path.isdir("Resources/iPad.xcassets") else Image.open("Resources/Mobile.xcassets/AppIcon.appiconset/icon-1024.png").convert("RGB")
tile = src.resize((824, 824), Image.LANCZOS)
s = cairo.ImageSurface(cairo.FORMAT_ARGB32, 824, 824); c = cairo.Context(s); r = 185
for x, y, a in ((824 - r, r, -90), (824 - r, 824 - r, 0), (r, 824 - r, 90), (r, r, 180)): c.arc(x, y, r, math.radians(a), math.radians(a + 90))
c.close_path(); c.set_source_rgb(1, 1, 1); c.fill(); b = io.BytesIO(); s.write_to_png(b)
tile.putalpha(Image.open(b).split()[3]); icon = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0)); icon.paste(tile, (100, 100), tile)
d = "Resources/Mac.xcassets/AppIcon.appiconset"; os.makedirs(d, exist_ok=True); json.dump({"info": INFO}, open("Resources/Mac.xcassets/Contents.json", "w"))
imgs = []
for pt in (16, 32, 128, 256, 512):
    for k in (1, 2):
        fn = f"mac-{pt}@{k}x.png"; icon.resize((pt * k, pt * k), Image.LANCZOS).save(f"{d}/{fn}")
        imgs.append({"idiom": "mac", "size": f"{pt}x{pt}", "scale": f"{k}x", "filename": fn})
json.dump({"images": imgs, "info": INFO}, open(f"{d}/Contents.json", "w"), indent=2)
