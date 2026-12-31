"""Human Nature: upper-body-only copies of the game's reload clips.

Why: a survivor reloading at a walk needs their legs to keep walking. The game's own
way of doing that (a rule that names which bones it drives) only works in a layered
state, and a mod cannot add one to a zombie body. What does work is a clip that simply
has no movement for the legs: played together with the walk, it moves only the bones it
has. This script makes such clips from the game's own, by leaving out every bone that
is not the upper spine or above it (and keeping the two weapon bones).

Run from the mod's folder:  python tools/make_upper_clips.py [game folder]
It reads   <game>/media/anims_X/Bob/<clip>.x
and writes Contents/mods/HumanNature/common/media/anims_X/HN_Upper_<clip without Bob_>.x

The clips are text ("xof 0303txt"): a skeleton, then one AnimationSet holding one
Animation block per bone. Nothing is changed inside a block that is kept.
"""
import os, re, sys

GAME = sys.argv[1] if len(sys.argv) > 1 else r"C:/Steam/steamapps/common/ProjectZomboid"
SRC = os.path.join(GAME, "media", "anims_X", "Bob")
OUT = os.path.join("Contents", "mods", "HumanNature", "common", "media", "anims_X")
CLIPS = ["Bob_Reload_Handgun_Load", "Bob_Reload_Rifle_Load", "Bob_IdleLoadMagazine", "Bob_Reload_Revolver_Load",
         "Bob_Reload_Shotgun_Load", "Bob_Reload_DBShotgun_Load", "Bob_Reload_Lever_Load", "Bob_Reload_Handgun_Rack",
         "Bob_Reload_Revolver_Rack", "Bob_Reload_Shotgun_Rack", "Bob_Reload_DBShotgun_Rack", "Bob_Reload_Lever_Rack",
         "Bob_Reload_Bolt_Rack"]
ROOT = "Bip01_Spine1"                    # this bone and everything under it
ALSO = ("Bip01_Prop1", "Bip01_Prop2")    # the weapon in each hand


def block_end(s, open_at):
    """Index just past the brace that closes the one at open_at."""
    depth = 0
    for i in range(open_at, len(s)):
        c = s[i]
        if c == "{":
            depth += 1
        elif c == "}":
            depth -= 1
            if depth == 0:
                return i + 1
    raise ValueError("unbalanced braces")


def upper_bones(s):
    """The bones at or under ROOT, read off the clip's own skeleton."""
    m = re.search(r"\bFrame\s+%s\s*\{" % re.escape(ROOT), s)
    if m is None:
        raise ValueError("no " + ROOT + " in the skeleton")
    body = s[m.start():block_end(s, m.end() - 1)]
    return set(re.findall(r"\bFrame\s+(\w+)\s*\{", body)) | set(ALSO)


def make(name):
    s = open(os.path.join(SRC, name + ".x"), encoding="latin-1", newline="").read()
    keep = upper_bones(s)
    m = re.search(r"\bAnimationSet\s+%s\s*\{" % re.escape(name), s)
    if m is None:
        raise ValueError("no AnimationSet " + name)
    end = block_end(s, m.end() - 1)
    inner = s[m.end():end - 1]
    out, kept, dropped, i = [], [], [], 0
    for a in re.finditer(r"\bAnimation\s*\{", inner):
        if a.start() < i:
            continue
        j = block_end(inner, a.end() - 1)
        blk = inner[a.start():j]
        bone = re.search(r"\{\s*(\w+)\s*\}", blk).group(1)
        if bone in keep:
            out.append(blk)
            kept.append(bone)
        else:
            dropped.append(bone)
        i = j
    new_name = "HN_Upper_" + name[len("Bob_"):]
    nl = "\r\n" if "\r\n" in s else "\n"
    new_set = "AnimationSet " + new_name + " {" + nl + nl.join(" " + b + nl for b in out) + "}"
    text = s[:m.start()] + new_set + s[end:]
    os.makedirs(OUT, exist_ok=True)
    open(os.path.join(OUT, new_name + ".x"), "w", encoding="latin-1", newline="").write(text)
    return new_name, kept, dropped


if __name__ == "__main__":
    for c in CLIPS:
        n, kept, dropped = make(c)
        print("%s: %d bones kept, %d left out" % (n, len(kept), len(dropped)))
    print("kept in the last one:", ", ".join(kept))
    print("left out of the last one:", ", ".join(dropped))
