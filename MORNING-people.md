# People who matter to each other: what is on this branch

Branch `night/people`, cut from `night/hub` (v0.3.40). Local commits only, nothing pushed. The version number is untouched: whoever merges sets it.

**Checked at the desk only. Nothing here has run in the game yet:** a game was open all the while.

## What is in

| | You see it when |
|---|---|
| **Missed** | Somebody from a house is late. They ask each other and you. Someone goes to look. At a friend's body they stop, say a word and stand a while. Point at somebody dead whose name you knew: the name shows |
| **Bitten** | Somebody tells you, or hides it until it shows. Another sits with them, keeps clear, wants them gone, or gets ready. They may ask you to promise they won't get up, or leave a note and go in the night |
| **Turned** | A friend says the name of a zombie. They can push it off, but not strike it for a moment. Put it down yourself: some thank you, some can't look at you |
| **You bitten** | Whoever saw it says so at once. One comes and sits with you, one keeps a few steps off, one tells you they are leaving and goes, one says they will see to it that you don't get up. You can tell them, ask for a promise, or lie and have it held against you |
| **Scan** | The whole dial takes nearly three minutes, you hear nothing of your own channel meanwhile, and it stops where somebody talked within the last minute |
| **Places** | "A pharmacy on Oak St in West Point", with the street names of your own map |
| **News** | You ask "Heard any news?", then "How do you know?" and "Anything else?". It goes on your map. Afterwards you can say if it was so |

## To try in the game

Test window, page "People who matter". Stand in the open, by day.

1. Matter self-test (all steps OK)
2. Missed test
3. Face test
4. Bitten test
5. You-bitten test
6. Turned test (Invisible on first)
7. News test

For a self-run the names are `matterSelf missed face bitten youbit turned news`, and `radioSelf` for the streets. Things only the game can show:
- does the note on a corpse reach the zombie that gets up (the Turned test says so);
- the same after a save and a load: make somebody turn, save, load, point at them;
- how the standing and sitting by somebody looks.

## For the merge

- New files: `HN_Missed`, `HN_Bitten`, `HN_Turned`, `HN_Heard`, `HN_YouBit`, `HN_Where` (shared), `HN_FaceTag`, `HN_MatterTest` (client), `writing/people.txt`, `tests/test_people.lua`, `LESSONS-people.md` (belongs at the end of LESSONS.md).
- Shared files touched: `HN_Runtime.lua` (four require lines after `HN_LastWords`), `HN_NameTag.lua` (a hook, so that a tag can show somebody who is none of the living), `HN_Air.lua` (one word: the id of a dead friend goes with the name), `tools/talk.lua` (FILES, ENGINE), `writing/ui.txt`, thread news in `writing/round1/asking.txt`, and the talk about bites in `meeting.txt`, `help.txt`, `feelings.txt`, `together.txt`.
- `HN_TalkData.lua` and `IG_UI.json`: never merge by hand, run `tools/talk.lua`.
- `tests/test_bootstrap1.lua`: four more background jobs (missed.faces, turned.look, heard.been, youbit.look) and three more hourly ones. The counts have to be added up with the other branches'.
- With the burying branch: both put the same mark on a corpse (`HNDead`). A body that is buried is off our list by itself. If somebody you made a promise to is buried before they get up, and you are there, the promise counts as kept.
- Both wrap `RT.die`/`Folk.died`; the order does not matter.

## Left for later

- Somebody bitten can still ask strangers to come along; nobody asks to see an arm first.
- A group told about the news of another group: that is the groups' own way.
