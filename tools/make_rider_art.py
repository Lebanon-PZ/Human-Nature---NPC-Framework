# tools/make_rider_art.py: the silhouette drawn for somebody who sits in a car (HN_RiderShade.lua).
#   python tools/make_rider_art.py     (from the HumanNature folder; needs Pillow)
# A head and shoulders in one dark tone with a pale rim, 48 x 52, on nothing.
from PIL import Image, ImageDraw, ImageFilter
W, H, S = 48, 52, 4
big = Image.new("L", (W * S, H * S), 0)
d = ImageDraw.Draw(big)
d.ellipse((15 * S, 4 * S, 33 * S, 24 * S), fill=255)                      # head
d.rounded_rectangle((20 * S, 20 * S, 28 * S, 30 * S), radius=3 * S, fill=255)  # neck
d.rounded_rectangle((5 * S, 26 * S, 43 * S, 62 * S), radius=11 * S, fill=255)  # shoulders, cut off by the frame
a = big.resize((W, H), Image.LANCZOS).filter(ImageFilter.GaussianBlur(0.6))
# a pale rim round it, so that it shows on a black car as well as on a white one
rim = big.filter(ImageFilter.MaxFilter(4 * S + 1)).resize((W, H), Image.LANCZOS).filter(ImageFilter.GaussianBlur(0.8))
out = Image.new("RGBA", (W, H), (214, 216, 220, 0))
out.putalpha(rim.point(lambda v: int(v * 0.8)))
dark = Image.new("RGBA", (W, H), (18, 20, 24, 0))
dark.putalpha(a)
out = Image.alpha_composite(out, dark)
out.save("Contents/mods/HumanNature/common/media/ui/HumanNature/rider.png")
print("rider.png", out.size)
