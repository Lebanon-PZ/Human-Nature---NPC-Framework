# make_wheel_art.py (v0.3.4): draws the wheel of things to ask (HN_Wheel.lua): eight slices and
# eight plain white pictures; the game tints them. Our own drawings. Run from the mod's folder:
#   python tools/make_wheel_art.py
from PIL import Image, ImageDraw
import math
OUT = 'Contents/mods/HumanNature/common/media/ui/HumanNature/'
N, K = 8, 4
def slices():
    s = 512 * K // 2
    for i in range(N):
        a = Image.new('L', (s, s), 0); d = ImageDraw.Draw(a); c = s / 2
        mid = -90 + i * 360 / N; half = 180 / N
        R, r, gap = c - 2, c * 0.40, s * 0.006
        def arc(rad, f, t, n=40):
            g = math.degrees(gap / rad)
            return [(c + rad * math.cos(math.radians(f + g + (t - f - 2 * g) * k / n)), c + rad * math.sin(math.radians(f + g + (t - f - 2 * g) * k / n))) for k in range(n + 1)]
        d.polygon(arc(R, mid - half, mid + half) + arc(r, mid - half, mid + half)[::-1], fill=255)
        a = a.resize((512, 512), Image.LANCZOS)
        im = Image.new('RGBA', (512, 512), (255, 255, 255, 0)); im.putalpha(a); im.save(OUT + 'slice_%d.png' % (i + 1))
    a = Image.new('L', (s, s), 0); c = s / 2; r = c * 0.385
    ImageDraw.Draw(a).ellipse((c - r, c - r, c + r, c + r), fill=255); a = a.resize((512, 512), Image.LANCZOS)
    im = Image.new('RGBA', (512, 512), (255, 255, 255, 0)); im.putalpha(a); im.save(OUT + 'slice_mid.png')
class P:
    def __init__(s): s.a = Image.new('L', (1024, 1024), 0); s.d = ImageDraw.Draw(s.a)
    def u(s, *p): return [(x * 10.24, y * 10.24) for x, y in p]
    def line(s, w, *p, f=255):
        q = s.u(*p); s.d.line(q, fill=f, width=int(w * 10.24), joint='curve')
        for x, y in q: r = w * 5.12; s.d.ellipse((x - r, y - r, x + r, y + r), fill=f)
    def poly(s, *p, f=255): s.d.polygon(s.u(*p), fill=f)
    def dot(s, x, y, r, f=255): s.d.ellipse((*s.u((x - r, y - r))[0], *s.u((x + r, y + r))[0]), fill=f)
    def box(s, x, y, X, Y, r=0, f=255): s.d.rounded_rectangle((*s.u((x, y))[0], *s.u((X, Y))[0]), r * 10.24, fill=f)
    def ring(s, x, y, r, w): s.dot(x, y, r); s.dot(x, y, r - w, 0)
    def save(s, n, turn=0):
        a = s.a.rotate(turn, Image.BICUBIC) if turn else s.a
        a = a.resize((128, 128), Image.LANCZOS); im = Image.new('RGBA', (128, 128), (255, 255, 255, 0)); im.putalpha(a); im.save(OUT + n + '.png')
def pictures():
    p = P(); p.dot(74, 24, 11); p.box(58, 39, 90, 86, 14)                      # come on: to me
    p.line(9, (8, 58), (44, 58)); p.poly((36, 40), (54, 58), (36, 76)); p.save('with')
    p = P(); p.line(15, (62, 62), (88, 88)); p.ring(41, 41, 31, 10); p.save('search')
    p = P(); p.box(27, 34, 34, 92, 3); p.box(16, 10, 21, 36, 2); p.box(28, 10, 33, 36, 2); p.box(40, 10, 45, 36, 2); p.box(16, 32, 45, 44, 6)  # fork, and a drop
    p.dot(73, 62, 19); p.poly((73, 16), (55.5, 55), (90.5, 55)); p.save('feed')
    p = P(); p.box(24, 42, 72, 92, 16)                                        # wait: an open hand
    for x, t in ((24, 20), (36.5, 11), (49, 11), (61.5, 18)): p.box(x, t, x + 10.5, 66, 5)
    p.line(11, (68, 76), (86, 54)); p.save('hold')
    p = P(); p.box(4, 33, 96, 67, 17); p.box(35, 33, 38, 67, 0, 0); p.box(62, 33, 65, 67, 0, 0)  # a plaster
    for x, y in ((45, 45), (55, 45), (45, 55), (55, 55)): p.dot(x, y, 2.6, 0)
    p.save('tend', 40)
    p = P(); p.dot(66, 14, 10); p.line(14, (56, 34), (46, 58))                 # run
    p.line(9, (56, 32), (36, 34), (26, 50)); p.line(9, (58, 34), (70, 48), (86, 44))
    p.line(10, (47, 58), (64, 70), (60, 92)); p.line(10, (45, 60), (34, 78), (12, 78)); p.save('run')
    p = P(); p.poly((50, 6), (97, 90), (3, 90)); p.box(45.5, 34, 54.5, 64, 4, 0); p.dot(50, 76, 5.5, 0); p.save('help')  # help!
def more():
    p = P()
    for x in (22, 50, 78): p.dot(x, 50, 10)
    p.save('more')
    p = P(); p.line(11, (30, 50), (88, 50)); p.poly((42, 24), (10, 50), (42, 76)); p.save('back')
    p = P(); p.d.ellipse((*p.u((3, 22))[0], *p.u((97, 78))[0]), fill=255); p.d.ellipse((*p.u((13, 31))[0], *p.u((87, 69))[0]), fill=0)  # an eye
    p.dot(50, 50, 16); p.dot(56, 44, 5, 0); p.save('ahead')
    p = P(); p.poly((50, 8), (96, 48), (4, 48)); p.box(16, 46, 84, 92, 3); p.line(8, (34, 66), (46, 78), (68, 54), f=0); p.save('clear')  # a house, ticked
    p = P(); p.poly((50, 6), (88, 20), (88, 50), (50, 95), (12, 50), (12, 20)); p.poly((50, 17), (78, 27), (78, 48), (50, 82), f=0); p.save('rear')  # a shield
    p = P(); p.dot(68, 50, 13); p.line(9, (12, 88), (12, 40), (24, 16), (52, 10), (72, 12)); p.poly((66, -2), (94, 16), (64, 27)); p.save('flank')
    p = P(); p.dot(33, 24, 11); p.box(18, 39, 48, 88, 13); p.dot(67, 24, 11); p.box(52, 39, 82, 88, 13); p.save('close')
    p = P(); gun(p); p.line(15, (16, 90), (86, 12), f=0); p.line(8, (16, 90), (86, 12)); p.save('quiet')
    p = P(); gun(p); p.save('fire')
def gun(p):
    p.box(6, 26, 94, 48, 3); p.poly((14, 44), (40, 44), (32, 86), (8, 86)); p.ring(48, 54, 13, 6); p.box(30, 30, 70, 46, 2)
slices(); pictures(); more()
