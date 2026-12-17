# Draws the Human Nature thumbnail (words only, worn and grimy). Run from this folder: python make_thumbnail.py
import random
from PIL import Image, ImageDraw, ImageFont, ImageFilter, ImageChops

random.seed(5)
S = 1024
WHITE, RED, GREY = (222, 218, 205), (158, 22, 18), (150, 146, 136)

def noise(scale, sigma=64):
    n = Image.effect_noise((S // scale, S // scale), sigma)
    return n.resize((S, S), Image.BICUBIC)

# black, stained background
img = Image.new("RGB", (S, S), (9, 9, 9))
img = Image.composite(Image.new("RGB", (S, S), (34, 30, 26)), img, noise(64).point(lambda v: max(0, v - 118) * 3))
grime = ImageChops.multiply(noise(16), noise(4)).point(lambda v: max(0, v - 70) * 2)
img = Image.composite(Image.new("RGB", (S, S), (30, 27, 23)), img, grime)

def splatter(cx, cy, r, count):
    d = ImageDraw.Draw(img)
    for _ in range(count):
        x, y = random.gauss(cx, r), random.gauss(cy, r * .6)
        s = abs(random.gauss(0, 5)) + 1
        d.ellipse((x - s, y - s, x + s, y + s), fill=(random.randint(62, 100), 8, 7))
    for _ in range(3):  # drips
        x, y = random.gauss(cx, r * .6), cy + random.gauss(0, 10)
        length = random.randint(40, 110)
        d.line((x, y, x, y + length), fill=(78, 9, 8), width=6)
        d.ellipse((x - 5, y + length - 5, x + 5, y + length + 6), fill=(78, 9, 8))

splatter(850, 760, 60, 170)
splatter(170, 270, 40, 80)

# worn paint: holes and scratches eaten out of the lettering
wear = ImageChops.multiply(noise(4), noise(20)).point(lambda v: 0 if v > 118 else 255)
wd = ImageDraw.Draw(wear)
for _ in range(90):
    x, y = random.randint(0, S), random.randint(0, S)
    wd.line((x, y, x + random.randint(-70, 70), y + random.randint(-16, 16)), fill=0, width=random.choice((1, 1, 2, 3)))

def words(text, y, size, fill, gap=0, worn=True):
    f = ImageFont.truetype("C:/Windows/Fonts/impact.ttf", size)
    mask = Image.new("L", (S, S), 0)
    d = ImageDraw.Draw(mask)
    widths = [d.textlength(c, font=f) for c in text]
    x = (S - sum(widths) - gap * (len(text) - 1)) / 2
    for c, w in zip(text, widths):
        jitter = random.randint(-4, 4) if size > 100 else 0
        d.text((x, y + jitter), c, font=f, fill=255, anchor="lm")
        x += w + gap
    shadow = ImageChops.offset(mask, 7, 9).filter(ImageFilter.GaussianBlur(5))
    img.paste((0, 0, 0), (0, 0), shadow)
    if worn:
        mask = ImageChops.multiply(mask, wear)
    img.paste(fill, (0, 0), mask)

words("PROJECT ZOMBOID", 205, 54, GREY, 16, worn=False)
words("HUMAN", 375, 265, WHITE, 8)
words("NATURE", 645, 265, RED, 8)
words("NPC FRAMEWORK", 850, 66, WHITE, 8, worn=False)

# film grain and dark corners
img = Image.blend(img, ImageChops.overlay(img, Image.effect_noise((S, S), 40).convert("RGB")), .5)
dark = Image.new("L", (S, S), 0)
ImageDraw.Draw(dark).ellipse((-60, -60, S + 60, S + 60), fill=255)
img = Image.composite(img, Image.new("RGB", (S, S), (0, 0, 0)), dark.filter(ImageFilter.GaussianBlur(110)))

img.save("avatar_1024.png")
img.resize((256, 256), Image.LANCZOS).save("../preview.png")
img.resize((512, 512), Image.LANCZOS).save("../Contents/mods/HumanNature/42/poster.png")
