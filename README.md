# Human Nature (v1.1.0.1)

NPC survivors for Project Zomboid Build 42. Up to 450 people live in Knox County with their own homes, pasts and plans, whether you ever meet them or not.

Build 42.23, single player. Best on a new save. Don't use it with other NPC mods.

[Steam Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=3864059613) | [Discord](https://discord.gg/nduA6qGVsE) | [Ko-fi](https://ko-fi.com/LebanonPZ) | [Changelog](CHANGELOG.md)

## What you can do

- Talk and trade with people
- Take them in, give them orders, send them out for supplies
- Have one of your people drive you somewhere
- Run a base
- Use the radio
- Take prisoners, or get taken

Groups are family, friends, neighbors and coworkers. There are no factions.

## Keys

| Key | What it does |
|---|---|
| T | talk |
| Caps Lock (hold) | command wheel |
| ; | your bases |
| ' | missions, on the world map |
| . | people you know |
| , | radio |

All of them can be changed under Options, Mods.

## Installing from here

The Steam Workshop version is the easy way. From GitHub: **Code**, **Download ZIP**, unzip, and copy `Contents/mods/HumanNature` into `C:\Users\<you>\Zomboid\mods`. Then switch it on under Mods.

The download leaves out the reload-while-walking animations, because they are built from the game's own files. To build them, run `python tools/make_upper_clips.py` in the unzipped folder before you copy it. If your game is not in `C:\Steam`, add its folder after the command.

When the mod is running, console.txt says `[HumanNature] loaded v1.1.0.1`.

## Coming from A-Life?

You can keep your world. Make a copy of your save first, then see [ALIFE-CONVERTER.md](ALIFE-CONVERTER.md).

## Modding

See the [modding guide](modding-guide) and the [Building Copy Tool](building-copy-tool/README.md).

## License

All rights reserved. Modules are welcome under the rules in [LICENSE.txt](LICENSE.txt).
