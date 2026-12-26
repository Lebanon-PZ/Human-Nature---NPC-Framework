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


def arms(d):  # a knife
    d.shape((10, 54), (16, 60), (34, 42), (28, 36))
    d.shape((28, 34), (46, 10), (54, 6), (54, 16), (36, 42), w=4)


def ammo(d):  # rounds
    for x in (12, 28, 44):
        d.shape((x, 24), (x + 4, 12), (x + 8, 24), (x + 8, 54), (x, 54), w=3.5)
        d.line((x, 44), (x + 8, 44), w=3)


def meds(d):  # a cross
    d.shape((24, 9), (40, 9), (40, 24), (55, 24), (55, 40), (40, 40), (40, 55), (24, 55), (24, 40), (9, 40), (9, 24), (24, 24))


def tools(d):  # a spanner
    d.shape((9, 48), (32, 25), (31, 13), (41, 6), (45, 8), (40, 15), (43, 21), (50, 23), (56, 17), (58, 22), (52, 32), (40, 33), (17, 56), (10, 55), w=4)


def mats(d):  # planks
    d.shape((6, 42), (46, 42), (58, 32), (18, 32), w=4)
    d.shape((6, 42), (46, 42), (46, 52), (6, 52), w=4)
    d.shape((46, 42), (58, 32), (58, 42), (46, 52), w=4)
    d.line((14, 22), (50, 22), w=4)
    d.line((20, 12), (54, 12), w=4)


def clothes(d):  # a shirt
    d.shape((22, 10), (28, 15), (36, 15), (42, 10), (58, 20), (52, 32), (45, 28), (45, 55), (19, 55), (19, 28), (12, 32), (6, 20), w=4)


def drop(d):  # into the box
    d.line((32, 5), (32, 32), (22, 23))
    d.line((32, 32), (42, 23))
    d.line((14, 28), (8, 28), (8, 56), (56, 56), (56, 28), (50, 28))


def beds(d):
    d.line((7, 14), (7, 54))
    d.line((7, 46), (57, 46), (57, 54))
    d.shape((7, 34), (57, 34), (57, 46), (7, 46))
    d.shape((13, 24), (26, 24), (26, 34), (13, 34), w=4)


def sick(d):  # a bed with a cross over it
    d.line((7, 26), (7, 56))
    d.line((57, 48), (57, 56))
    d.shape((7, 38), (57, 38), (57, 49), (7, 49))
    d.line((38, 6), (38, 28), w=6)
    d.line((27, 17), (49, 17), w=6)


def mineonly(d):  # a key
    d.ring(20, 32, 11)
    d.line((31, 32), (57, 32))
    d.line((56, 32), (56, 43))
    d.line((45, 32), (45, 41))


def dump(d):  # a grave
    d.shape((16, 52), (16, 24), (22, 14), (32, 10), (42, 14), (48, 24), (48, 52))
    d.line((32, 20), (32, 40), w=4)
    d.line((25, 27), (39, 27), w=4)
    d.line((6, 55), (58, 55))


def wood(d):  # a tree
    d.shape((32, 6), (50, 30), (42, 30), (54, 46), (10, 46), (22, 30), (14, 30))
    d.line((32, 46), (32, 58), w=6)


def patrol(d):  # a way with corners
    d.line((12, 50), (12, 18), (40, 18), (40, 40), (52, 40))
    d.dot(12, 51, 6)
    d.line((46, 31), (55, 40), (46, 49))


def bell(d):
    d.shape((14, 46), (18, 38), (19, 24), (25, 15), (39, 15), (45, 24), (46, 38), (50, 46))
    d.line((32, 8), (32, 13))
    d.line((26, 54), (38, 54), w=5)


def yard(d):  # a fence
    for x in (9, 27, 45):
        d.shape((x, 20), (x + 5, 12), (x + 10, 20), (x + 10, 55), (x, 55), w=3.5)
    d.line((4, 29), (60, 29), w=4)
    d.line((4, 44), (60, 44), w=4)


def size(d):  # pulled at the corner
    d.shape((8, 8), (38, 8), (38, 38), (8, 38))
    d.line((38, 38), (57, 57))
    d.line((57, 43), (57, 57), (43, 57))


def job(d):  # a badge
    d.shape((32, 6), (54, 14), (52, 38), (32, 58), (12, 38), (10, 14))
    d.line((22, 30), (30, 39), (43, 22), w=5)


# The soft shades of the sleek look: white, from top to nothing. Laid over the dark ground.
def shade(name, a0, a1, h=64, curve=1.0):
    im = Image.new("RGBA", (4, h))
    for y in range(h):
        t = (y / (h - 1)) ** curve
        for x in range(4):
            im.putpixel((x, y), (255, 255, 255, int(a0 + (a1 - a0) * t)))
    im.save(os.path.join(OUT, name + ".png"))


def home(d):  # numbers going up
    d.line((8, 8), (8, 56), (57, 56))
    d.shape((17, 38), (25, 38), (25, 50), (17, 50), w=3.5)
    d.shape((31, 26), (39, 26), (39, 50), (31, 50), w=3.5)
    d.shape((45, 13), (53, 13), (53, 50), (45, 50), w=3.5)


def hours(d):  # a clock
    d.ring(32, 32, 24)
    d.line((32, 17), (32, 33), (43, 39))


def trade(d):  # there and back
    d.line((8, 22), (52, 22), (42, 12))
    d.line((52, 22), (42, 32))
    d.line((56, 44), (12, 44), (22, 34))
    d.line((12, 44), (22, 54))


def folk(d):  # two houses
    d.shape((5, 34), (16, 24), (27, 34))
    d.shape((8, 34), (8, 52), (24, 52), (24, 34))
    d.shape((33, 26), (46, 14), (59, 26))
    d.shape((36, 26), (36, 46), (56, 46), (56, 26))


def talk(d):  # words
    d.shape((7, 10), (57, 10), (57, 42), (30, 42), (18, 55), (18, 42), (7, 42))
    d.line((18, 21), (46, 21), w=4)
    d.line((18, 31), (38, 31), w=4)


def gift(d):
    d.shape((8, 22), (56, 22), (56, 33), (8, 33))
    d.shape((12, 33), (52, 33), (52, 56), (12, 56))
    d.line((32, 22), (32, 56))
    d.line((32, 21), (20, 8), (14, 15), (32, 21), w=4)
    d.line((32, 21), (44, 8), (50, 15), (32, 21), w=4)


def peace(d):  # a flag
    d.line((14, 8), (14, 58))
    d.shape((14, 10), (54, 14), (46, 24), (54, 34), (14, 36))


def demand(d):  # give
    d.ring(32, 18, 10)
    d.line((8, 40), (24, 50), (42, 50), (56, 38))
    d.line((32, 32), (32, 42))


def raid(d):  # two blades
    d.line((10, 10), (50, 50))
    d.line((54, 10), (14, 50))
    d.line((40, 54), (54, 40))
    d.line((24, 54), (10, 40))


def radio(d):  # a walkie-talkie
    d.shape((18, 22), (46, 22), (46, 58), (18, 58))
    d.line((40, 22), (40, 6))
    d.line((25, 32), (39, 32), w=4)
    d.line((25, 40), (39, 40), w=4)
    d.dot(32, 50, 3.5)


def pot(d):  # a pot over the fire
    d.shape((12, 24), (52, 24), (48, 46), (16, 46))
    d.line((6, 24), (58, 24))
    d.line((22, 57), (26, 51), w=4)
    d.line((32, 58), (32, 52), w=4)
    d.line((42, 57), (38, 51), w=4)
    d.line((24, 8), (24, 15), w=4)
    d.line((38, 8), (38, 15), w=4)


def garden(d):  # something growing
    d.line((6, 54), (58, 54))
    d.line((32, 54), (32, 26))
    d.shape((32, 32), (16, 28), (12, 14), (28, 18), w=4)
    d.shape((32, 26), (46, 24), (52, 9), (36, 13), w=4)


def go(d):  # off they go
    d.ring(20, 16, 8)
    d.shape((7, 55), (9, 38), (15, 31), (25, 31), (31, 38), (33, 55))
    d.line((38, 34), (59, 34))
    d.line((49, 24), (59, 34), (49, 44))


def work(d):  # a list, one line of it ticked
    d.line((8, 16), (14, 22), (24, 9), w=5)
    d.line((33, 16), (56, 16))
    d.line((9, 34), (21, 34), w=4)
    d.line((33, 34), (56, 34))
    d.line((9, 51), (21, 51), w=4)
    d.line((33, 51), (56, 51))


def copy(d):  # a house, and the same house again
    d.shape((22, 58), (22, 34), (39, 20), (57, 34), (57, 58), w=4)
    d.line((8, 44), (8, 21), (24, 8), (34, 15), w=4)
    d.line((36, 58), (36, 45), (44, 45), (44, 58), w=4)


def text(d):  # a sheet with lines on it
    d.shape((13, 6), (39, 6), (51, 18), (51, 58), (13, 58), w=4)
    d.line((22, 26), (42, 26), w=4)
    d.line((22, 36), (42, 36), w=4)
    d.line((22, 46), (34, 46), w=4)


def join(d):  # two pieces of a jigsaw
    d.shape((6, 14), (27, 14), (27, 26), (37, 26), (37, 38), (27, 38), (27, 50), (6, 50), w=4)
    d.line((37, 14), (58, 14), (58, 50), (37, 50), w=4)


def stand(d):  # somebody on their feet
    d.ring(32, 12, 7)
    d.line((32, 21), (32, 40), w=6)
    d.line((32, 40), (25, 57))
    d.line((32, 40), (39, 57))
    d.line((22, 34), (32, 24), (42, 34))


def sit(d):  # somebody on a chair
    d.ring(27, 13, 7)
    d.line((27, 22), (28, 38), (45, 38), (46, 56), w=5.5)
    d.line((15, 26), (17, 47), (36, 47), w=4)
    d.line((18, 47), (16, 58), w=4)
    d.line((35, 47), (36, 58), w=4)


NEW = (copy, text, join, stand, sit, work, go, home, hours, trade, folk, talk, gift, peace, demand, raid, radio, pot, garden, arms, ammo, meds, tools, mats, clothes, drop, beds, sick, mineonly, dump, wood, patrol, bell, yard, size, job)
shade("shade_down", 255, 0, curve=0.7)
shade("shade_up", 0, 255, curve=1.6)


for f in NEW + (build, zones, people, stores, plans, land, warn, food, post, house, draw, more, name, leave, away, mine):
    pic(f.__name__, f)
print("pictures made")
