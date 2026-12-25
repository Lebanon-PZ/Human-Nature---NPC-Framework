# make_base_art.py: the pictures of the base mode (HN_BaseMode): white lines on nothing, tinted in the
# game. Drawn here by hand, four times too big, and made smaller. Run: python tools/make_base_art.py
from PIL import Image, ImageDraw
import os

OUT = os.path.join(os.path.dirname(__file__), "..", "Contents", "mods", "HumanNature", "common", "media", "ui", "HumanNature")
N, K = 64, 6
W = (255, 255, 255, 255)
SOFT = (255, 255, 255, 90)


def pic(name, draw):
    im = Image.new("RGBA", (N * K, N * K), (255, 255, 255, 0))
    d = ImageDraw.Draw(im)

    def p(l):
        return [(x * K, y * K) for x, y in l]

    class D:
        def line(self, *l, w=4.5):
            d.line(p(l), fill=W, width=int(w * K), joint="curve")
            for x, y in (l[0], l[-1]):
                r = w / 2
                d.ellipse([(x - r) * K, (y - r) * K, (x + r) * K, (y + r) * K], fill=W)

        def fill(self, *l, c=W):
            d.polygon(p(l), fill=c)

        def shape(self, *l, w=4.5, c=SOFT):
            d.polygon(p(l), fill=c)
            self.line(*l, l[0], w=w)

        def dot(self, x, y, r, c=W):
            d.ellipse([(x - r) * K, (y - r) * K, (x + r) * K, (y + r) * K], fill=c)

        def ring(self, x, y, r, w=4.5, c=SOFT):
            d.ellipse([(x - r) * K, (y - r) * K, (x + r) * K, (y + r) * K], fill=c, outline=W, width=int(w * K))

    draw(D())
    im.resize((N, N), Image.LANCZOS).save(os.path.join(OUT, "base_" + name + ".png"))


def build(d):  # a hammer
    d.line((12, 54), (36, 27), w=6)
    d.shape((26, 18), (36, 9), (55, 24), (46, 36), w=4)


def zones(d):  # two squares, one marked
    d.shape((8, 8), (30, 8), (30, 30), (8, 30))
    d.shape((34, 34), (56, 34), (56, 56), (34, 56), c=(255, 255, 255, 0))
    d.line((40, 8), (56, 8), (56, 24))
    d.line((8, 40), (8, 56), (24, 56))


def people(d):
    d.ring(24, 19, 9)
    d.shape((8, 55), (10, 40), (18, 34), (30, 34), (38, 40), (40, 55))
    d.line((42, 12), (48, 15), (49, 22), (44, 27))
    d.line((47, 36), (54, 41), (56, 55))


def stores(d):  # a crate
    d.shape((9, 20), (55, 20), (55, 54), (9, 54))
    d.line((9, 20), (15, 10), (49, 10), (55, 20))
    d.line((25, 32), (39, 32))


def plans(d):  # a rolled drawing
    d.shape((12, 8), (42, 8), (52, 18), (52, 56), (12, 56))
    d.line((21, 26), (42, 26), w=4)
    d.line((21, 36), (42, 36), w=4)
    d.line((21, 46), (34, 46), w=4)


def land(d):  # a folded map
    d.shape((7, 16), (24, 9), (40, 16), (57, 9), (57, 47), (40, 54), (24, 47), (7, 54))
    d.line((24, 9), (24, 47), w=3.5)
    d.line((40, 16), (40, 54), w=3.5)


def warn(d):
    d.shape((32, 8), (58, 54), (6, 54))
    d.line((32, 24), (32, 38), w=5)
    d.dot(32, 46, 3)


def food(d):  # a tin
    d.shape((16, 16), (48, 16), (48, 54), (16, 54))
    d.line((16, 26), (48, 26), w=3.5)
    d.line((16, 45), (48, 45), w=3.5)
    d.line((22, 9), (42, 9), w=4)


def post(d):  # eyes on the way out
    d.shape((6, 32), (20, 18), (44, 18), (58, 32), (44, 46), (20, 46))
    d.dot(32, 32, 8)


def house(d):
    d.shape((12, 30), (12, 55), (52, 55), (52, 30), (32, 10))
    d.line((5, 34), (32, 8), (59, 34))
    d.fill((27, 55), (27, 40), (37, 40), (37, 55))


def draw(d):  # a rectangle being drawn
    for a, b in (((8, 8), (20, 8)), ((30, 8), (42, 8)), ((8, 8), (8, 20)), ((8, 30), (8, 42)), ((50, 20), (50, 28)), ((18, 50), (28, 50))):
        d.line(a, b)
    d.shape((36, 34), (56, 42), (47, 46), (43, 56), w=3.5, c=W)


def more(d):
    d.shape((8, 8), (34, 8), (34, 34), (8, 34))
    d.line((46, 34), (46, 58), w=5)
    d.line((34, 46), (58, 46), w=5)


def name(d):  # a pencil
    d.shape((10, 54), (13, 42), (42, 12), (52, 22), (22, 51))
    d.line((36, 18), (46, 28), w=3.5)


def leave(d):  # a door, and out
    d.shape((10, 8), (36, 8), (36, 56), (10, 56))
    d.line((30, 32), (57, 32))
    d.line((48, 22), (58, 32), (48, 42))


def away(d):  # taken away
    d.line((14, 14), (50, 50), w=6)
    d.line((50, 14), (14, 50), w=6)


def mine(d):  # a hand
    d.shape((20, 56), (12, 38), (16, 34), (22, 40), (22, 12), (28, 12), (29, 30), (30, 8), (36, 8), (36, 30), (38, 11), (44, 12), (43, 32), (46, 19), (52, 20), (49, 44), (44, 56), w=3.5)


def others(d):  # two houses
    d.shape((5, 34), (16, 24), (27, 34))
    d.shape((8, 34), (8, 52), (24, 52), (24, 34))
    d.shape((33, 26), (46, 14), (59, 26))
    d.shape((36, 26), (36, 46), (56, 46), (56, 26))


def go_trade(d):  # there and back
    d.line((8, 22), (52, 22), (42, 12))
    d.line((52, 22), (42, 32))
    d.line((56, 44), (12, 44), (22, 34))
    d.line((12, 44), (22, 54))


def go_visit(d):  # a wave
    d.ring(22, 18, 9)
    d.shape((8, 55), (10, 40), (17, 33), (28, 33), (35, 40), (37, 55))
    d.line((38, 38), (48, 26), (50, 12))
    d.line((56, 14), (57, 24))


def go_peace(d):  # a flag
    d.line((14, 8), (14, 58))
    d.shape((14, 10), (54, 14), (46, 24), (54, 34), (14, 36))


def go_demand(d):  # give
    d.ring(32, 18, 10)
    d.line((8, 40), (24, 50), (42, 50), (56, 38))
    d.line((32, 32), (32, 42))


def go_raid(d):  # two blades
    d.line((10, 10), (50, 50))
    d.line((54, 10), (14, 50))
    d.line((40, 54), (54, 40))
    d.line((24, 54), (10, 40))


for f in (others, go_trade, go_visit, go_peace, go_demand, go_raid, build, zones, people, stores, plans, land, warn, food, post, house, draw, more, name, leave, away, mine):
    pic(f.__name__, f)
print("16 pictures")
