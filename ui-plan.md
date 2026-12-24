# The player's side: what you click and see

Written 2026-12-23 at Human Nature v0.2.104. Joe, 2026-12-23: "its time to start building UI too". Until now the mod has had no screen of its own for a player, only the test window. This is the plan for the windows and menus that `interaction-plan.md` and `dialogue-plan.md` need, built alongside their first stages, not left for the end.

## 1. In very simple words

- **No right-click menus** (Joe, 2026-12-23: "i want to avoid using context menus for ui. keybinds or buttons on screen are the way to go for virality"). When you stand facing a survivor, small buttons show on screen: **Talk**, **Trade**, **Medical**, each with its key on it. Press the key or click the button.
- Each opens one window in the game's own look. Three windows in all, and Trade and Medical open beside Talk, not on top of it.
- Looking at a survivor shows their name, or "Stranger".
- Everything works with a mouse, with number keys, and with a controller.
- No bars, no numbers, no extra pages.

## 2. The rules

| Rule | From |
| --- | --- |
| **Keys and on-screen buttons, never a right-click menu.** Everything a player does with a survivor is a button they can see, with its key shown on it | Joe, 2026-12-23. What is on screen is what people see in a clip, and what a new player finds without being told |
| **Three looks, one toggle: Sleek, Vanilla, CleanUI.** Every window is built once and dressed three ways | Joe, 2026-12-23: "with ui, we have 3 looks with a toggle. Sleek, Vanilla, and CleanUI" |
| **Colour by the 70 / 25 / 5 rule.** About 70% one main colour, about 25% a second, and a third colour only on the most important action: the reply you are about to pick, the Talk key | Joe, 2026-12-23: "its like 70% primary color, 25% 2nd color, and only the most important actions be a third color" |
| **Sleek is the signature look**, the one people know the mod by | Joe, 2026-12-23: "sleek ui, which will be our signature ui" |
| **Whatever the look, it is sized from the player's font setting** and behaves the same | Vanilla first |
| **Few places.** One way to do each thing. Joe's earlier mod ended with about forty windows and menus, the same people on six pages, and eight places to give an order; its own notes call that a mistake | His earlier mod |
| **Never a number** for what someone thinks of you, in any mode | Joe, 2026-12-23 |
| **The world keeps running** while a window is open, and danger closes it. An option stops the game while you talk (single player, off at first) | Joe, 2026-12-23: "Player's choice" |
| **Mouse, keys and controller from the first build**, not added after | A finished copy |
| **Every window has a door for add-ons**: a side panel, extra rows | "This is a framework" |
| **A window only shows what is true**: a row that cannot be used is not there, or says why | Dialogue's first rule |

## 2b. Three looks

Joe, 2026-12-23: "with ui, we have 3 looks with a toggle. Sleek, Vanilla, and CleanUI. i cacn send you a copy of CleanUi to match".

| Look | What it is | Matched against |
| --- | --- | --- |
| **Vanilla** | The game's own panels, borders, buttons and fonts, untouched | The game |
| **CleanUI** | The look of the CleanUI mod, so our windows sit beside its windows without standing out | CleanUI itself. It is already on this PC (`C:\Steam\steamapps\workshop\content\108600\3437629766\mods\CleanUI`), so no copy is needed. Read only: its look is matched with our own drawing, nothing of it is copied, and its licence is read first |
| **Sleek** | A look of our own, and the mod's signature | Four directions were drawn on 2026-12-23 for Joe to choose from, each by the 70 / 25 / 5 rule: `mockups/sleek-1-eye-line.png` (no window, subtitles under a strip of their eyes), `sleek-2-flyer.png` (a photocopied notice, answers as tear-off strips), `sleek-3-pager.png` (a 1993 pager screen), `sleek-4-lamp.png` (a quiet dark panel). Joe's choice 6 |

**How it is built.** A window is put together from a handful of our own parts (frame, title, text box, a pick row, a button, the portrait frame, a divider). No part holds a colour or a size of its own: each asks the current look for it. A look is one small table of colours, borders, spacings, corner and button styles. So:
- a new window gets all three looks for nothing;
- a fourth look is one more table, and an add-on can bring its own (the framework rule);
- switching look happens at once, with no restart.

**Dressing the game's own windows (Joe, 2026-12-23: "i also plan to hook vanilla ui to change it").** The look is meant to reach past our windows to the game's: inventory, health, and so on. So a look is written as something any window can ask, not only ours, and each drawing of Sleek shows a backpack list beside the talk window to prove the look carries. This is its own later stage (U7), with three cautions: the game's windows are wrapped, never replaced; other UI mods restyle the same windows (CleanUI among them), so ours stands down where one is active; and a restyle must not add work to every frame.

**Type.** The drawings use stand-in typefaces. In game a look can use the game's own: its plain face, its typewriter face, its handwriting face. Whether a mod can bring a face of its own is to be checked before a look depends on one.

**The toggle** is in the game's own mod options, per player. Sleek is on at first (Joe, 2026-12-23). It changes looks only: what a window does, and what it shows, is the same in all three.

**One thing to check with CleanUI switched on:** it restyles the game's own windows. A window of ours built from the game's parts might be restyled by it as well, on top of our own CleanUI look. U1 tries both mods together.

A picture of the prompt and the talk window in the three looks is in `mockups/talk-window-looks.png` (a drawing, made to choose from, not a screenshot).

## 2c. Where it sits, and how big

Joe, 2026-12-23: "when we place the ui, it shouldnt be centered, cuz it blocks view. place it just above the hotbar, scaled to match depending on resolution and ui scaling".

- **Just above the hotbar**, centred on it, with a small gap. It grows upward from there as replies are added, never down over the hotbar. You and the person you are talking to stay in view.
- **The prompt buttons sit in the same place** when no talk is open, so your eye always goes to one spot.
- **Every size is a multiple of one number: the height of the player's chosen font.** Width, padding, the portrait, each row. So it follows the player's font setting, and anything the game does to scale its own UI.
- **Limits by the screen, not by fixed pixels:** no wider than about two fifths of the screen and no taller than about a third. If the replies would not fit, the list scrolls; the window does not climb into the middle.
- **It follows the hotbar.** Its place is worked out again when the resolution changes and when the hotbar changes size (more slots, or another mod's hotbar). If there is no hotbar, it sits where one would be.
- **It can be dragged, and remembers its spot** (Joe, 2026-12-23). By anything but the replies. A button in the options takes it back above the hotbar. The prompt buttons stay by the hotbar.
- Docked panels (trade, medical) open to the side of it, still along the bottom.

Rate: the place is worked out when the window opens and on a resolution or hotbar change, not every frame.

## 3. What the game gives us

Read from the game on 2026-12-23 (details in `dialogue-plan.md`, section 3).

- **Windows:** the game's panel with controller support, its wrapped-text box and its buttons. Its small message boxes are the model. One trap: the game's ready-made message box sets the game back to normal speed when it closes, so ours is built from the parts, not from that box.
- **Who you mean:** the game's own right-click only ever finds players, and its menus are not used here. The person the buttons are for is worked out by us: the survivor you are facing, nearest first, within a few tiles and in sight. With a controller it is the same person, and the buttons show the controller's pictures.
- **Keys:** a window can take the number keys and Esc for itself. A key of our own can be added to the game's key list, so a player can rebind it.
- **A face:** the game can draw a 3D portrait in a window and should take a survivor's body. Not proven until tried.
- **A name over a head:** the game shows a player's name on mouse-over, by a world setting. A survivor's body is not a player, so ours is drawn by us.
- **Trade and Medical check** exist in the game between two players only. Ours follow the same steps in windows of our own.

## 4. The pieces

| Piece | What it is | Belongs to |
| --- | --- | --- |
| **The prompt** | Small buttons that show when you face a survivor within a few tiles: Talk, Trade, Medical, each with its key. A button that cannot be used now is dimmed and says why in a word ("too far", "won't talk"). Gone when nobody is near, so the screen stays clean | All three plans |
| **The name** | On mouse-over: their name if you know it, else "Stranger" | Interaction choice 2 |
| **The talk window** | Their face, their line, a grey stage direction, your picks with number keys, a row for "something else", and room at the side for a docked panel | Dialogue D1 |
| **The trade panel** | Two columns, yours and theirs, up to 20 things a side, seal and done, as the game's own. Docked beside the talk window, so they can answer in words | Interaction P6 |
| **The medical panel** | Their body, part by part, with what your First Aid lets you see, and the treatments you carry. As the game's own health window | Interaction P5 |
| **Keys and options** | A key for "talk to the nearest person facing me", in the game's key list | U1 |

Left out on purpose: a page of people you know, a page for your camp, a wheel of orders. Each may earn its place later; none is needed to talk, trade or treat. Joe's choice 1.

## 5. The stages

One commit, one test button and one lesson each.

| # | Stage | You will see | One-press test | Leans on |
| --- | --- | --- | --- | --- |
| U1 | **The door and the window** | The three looks and their toggle. Face a survivor: the prompt shows. Press the Talk key or click its button. They stop and face you. The window opens with their face, a line, and picks you can click, press by number, or choose on a controller. What is said shows in the window; over their head only once it is gone (Joe, 2026-12-23: "Blurbs above their head should only pop up if you arent in a dialogue window with them"). It closes when you walk off, when danger comes, or on Esc, and they go back to what they were doing | "Talk test": opens on the nearest survivor, plays a short exchange by itself, closes; PASS when each step happened and they resumed | Nothing new. Built now, on what exists |
| U2 | **The name** | "Stranger" or a name when you point at someone | "Name test" | Interaction P1 |
| U3 | **The medical panel** | The Medical button or key; they agree or not; their wounds as far as your skill shows them; you treat one | "Tend test" | Interaction P5 |
| U4 (built, v0.2.117) | **The trade panel** | The Trade button or key; two columns; they refuse a bad deal in words | "Trade test" | Interaction P6 |
| U5 (built, v0.2.124; to be tried with a real controller) | **Controller pass** | Every window from the couch: focus, button pictures, the Interact list | Done by hand with a controller; a checklist in the test window | U1 to U4 |
| U6 (done, 2026-12-24, by helpers; real players still to come) | **A read-through by fresh eyes** | Nothing new: two helpers and then real players try to get lost or stuck in the windows | none | All |
| U7 | **The game's own windows in our look** | Inventory, health and the like dressed in Sleek when the player picks it; untouched in Vanilla; left to CleanUI when that is on | By eye, window by window; a checklist in the test window | U1, and Joe's word on which windows first |

**U3 is built (v0.2.112, 2026-12-24):** the Medical button opens the talk at "Let me see to that wound"; if they agree, the panel docks beside the window (`HN_SidePanel.lua`; the give list uses the same one, and trade will). Mouse only until U5. Their portrait and words stay in the talk window, so a "no" is said there.

**U2 is built (v0.2.108, 2026-12-23):** the tag over their head, and "What do they call you?" in the talk window. Learning a name by hearing somebody say it waits for survivors who talk to each other (dialogue D9): `Talk.knowName` is the way in.

**U1 is built (v0.2.105, 2026-12-23).** What the game said, by self-run: words over a survivor's own head draw and go away again (2.4 s for a goodbye); the portrait takes a survivor's body and shows their real face and clothes; the buttons pick the person faced, after one fix (being off to the side adds tiles, it does not multiply the distance); a lost window lets them go after 3.4 s; with the CleanUI mod on, our three looks are drawn as they should be. Left for later: opening it from a controller (U5; once open, a controller works it), talk as noise that draws zombies (with the talk engine, D2), and one local player only.

It was the first thing to build, and could be built before any Interaction stage: survivors already see you, and a few lines of small talk are enough to prove the window, the hold, the bubbles, the face and the keys. Whether someone is willing to talk plugs in later through one hook.

**Four things U1 settles in game before anything is written on top of them:** a line of text over a survivor's own head; the portrait drawn from a survivor's body; the prompt picking the right person in a crowd; the window letting go of the person if it is lost.

## 6. The order of everything

| Step | Build |
| --- | --- |
| 1 | U1 the door and the window (with dialogue's frame, D1) |
| 2 | Interaction P1 seeing each other, P2 sizing up, P3 the memory; U2 the name |
| 3 | Dialogue D2 to D4: the engine, voices, memory of talk |
| 4 | Interaction P4 signs; dialogue's first round of writing |
| 5 | Interaction P5 with U3, P6 with U4; dialogue D6 and its second round |
| 6 | Interaction P7 to P9: partying up, falling out, a shared home; dialogue's third round |
| 7 | The rest: word of mouth, mood, far away; U5, U6; the long runs |

## 7. How often things run

| Thing | How often | Why |
| --- | --- | --- |
| The prompt | "Who am I facing" about four times a second, and only when a survivor's body is within a few tiles; nothing at all otherwise | It must feel instant when you turn to someone, and a quarter second does. It is a distance and a facing sum per nearby body |
| The name on mouse-over | A few times a second, only while the mouse is over the world and a survivor's body is near it | It has to follow the mouse; it is one distance sum per body near the pointer |
| An open window | Drawn each frame by the game, as every window is; our own work in it only when a line or a pick changes | Drawing is the game's; thinking is on events |
| The hold | Refreshed about once a second while a window is open | So a lost window lets them go |

## 8. Joe's choices

| # | The choice | The options | Suggestion, and why |
| --- | --- | --- | --- |
| 1 | A page of people you have met (names, where, what you know of them, no numbers) | Not now / yes, one page | **Not now.** It is the first step toward the forty windows of the earlier mod. If play shows you lose track of people, it is one page, later |
| 2 | How you reach Talk, Trade and Medical | A right-click menu / keys and on-screen buttons | **Settled by Joe, 2026-12-23:** "i want to avoid using context menus for ui. keybinds or buttons on screen are the way to go for virality". The keys can be rebound; which keys they are at first is choice 8 |
| 3 | Where the talk window sits | Middle of the screen / above the hotbar / where you last left it | **Settled by Joe, 2026-12-23:** "it shouldnt be centered, cuz it blocks view. place it just above the hotbar, scaled to match depending on resolution and ui scaling". See section 2c; the drawing is `mockups/placement.png` |
| 4 | Trade and Medical | Docked beside the talk window / their own separate windows | **Docked.** They can then say why they refuse, in the same place |
| 5 | The name on mouse-over | Always / only within a few tiles / never, only in the talk window | **Settled by Joe, 2026-12-23:** "If you know them, when you set them. If you don't, stranger shows when near". Read as: pointing at them, a known name whenever they are in sight, "Stranger" only within a few tiles (5) |
| 6 | What Sleek looks like | Eight drawings, then five merges | **Settled by Joe, 2026-12-23: "the answer is D".** Eye line merged with Lamp, with a portrait: a see-through dusk olive panel, one pale line across the top, the portrait on the left with their line beside it, replies as full-width rows, bone type, and ember only on your pick and the Talk key. The drawing is `mockups/sleek-merge-d.png`. The others are kept in `mockups/` for the record |
| 7 | Which look is on at first | Vanilla / Sleek / CleanUI when that mod is on, else Vanilla | **Settled by Joe, 2026-12-23: Sleek,** whatever other mods are on |
| 8 | The keys at first | Three keys of their own (the picture shows Y, U, H as stand-ins) / one key that opens Talk, with Trade and Medical as buttons inside it | **Settled by Joe, 2026-12-23:** "T Key by default, rebindable to deal with Multiplayer keybind conflicts". One key; Trade and Medical are clicked. (Y, U and H in the drawings are all the game's own: walk to, car mechanics, health) |

## Notes: what the read-through found (U6, 2026-12-24, v0.2.124)

Fresh eyes found ten faults, all mended: a controller left without a window after danger with a panel open; a controller frozen with "Pause while talking" on; the swap panel over the talk window on screens up to 4K (the talk now moves over while the panel is open, and back after); no sign that there were more replies (a mark at the side now); something dragged out of your bag onto a panel handed over whatever row it was let go on; a talk begun on the fastest speed shut at once (a talk now puts the pace back to normal); T opened a talk over the game's menu; the foot of the window said the wrong buttons with a panel open; two orange bars at once; a panel stuck when you were dragging a body.

- **Joe's call:** on a 1280x720 screen only 2 or 3 of 5 replies are in sight, because of the rule that the window stays a third of the screen high. The mark shows there are more, and Esc always leaves. `UI.MIN_ROWS` (2) is the number to change.
- Not tried: a real controller; quitting to the menu and loading another world in the middle of a talk; split screen (the mod is for the first player only).
