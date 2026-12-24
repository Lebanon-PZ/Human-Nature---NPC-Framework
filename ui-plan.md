# The player's side: what you click and see

Written 2026-12-23 at Human Nature v0.2.104. Joe, 2026-12-23: "its time to start building UI too". Until now the mod has had no screen of its own for a player, only the test window. This is the plan for the windows and menus that `interaction-plan.md` and `dialogue-plan.md` need, built alongside their first stages, not left for the end.

## 1. In very simple words

- You right-click a survivor and get what the game gives you for another player: **Talk**, **Trade**, **Medical check**.
- Each opens one window in the game's own look. Three windows in all, and Trade and Medical open beside Talk, not on top of it.
- Looking at a survivor shows their name, or "Stranger".
- Everything works with a mouse, with number keys, and with a controller.
- No bars, no numbers, no extra pages.

## 2. The rules

| Rule | From |
| --- | --- |
| **Three looks, one toggle: Sleek, Vanilla, CleanUI.** Every window is built once and dressed three ways | Joe, 2026-12-23: "with ui, we have 3 looks with a toggle. Sleek, Vanilla, and CleanUI" |
| **Whatever the look, it is sized from the player's font setting** and behaves the same | Vanilla first |
| **Few places.** One way to do each thing. Joe's earlier mod ended with about forty windows and menus, the same people on six pages, and eight places to give an order; its own notes call that a mistake | His earlier mod |
| **Never a number** for what someone thinks of you, in any mode | Joe, 2026-12-23 |
| **The world keeps running** while a window is open, and danger closes it | The game never pauses for a window |
| **Mouse, keys and controller from the first build**, not added after | A finished copy |
| **Every window has a door for add-ons**: a side panel, extra rows | "This is a framework" |
| **A window only shows what is true**: a row that cannot be used is not there, or says why | Dialogue's first rule |

## 2b. Three looks

Joe, 2026-12-23: "with ui, we have 3 looks with a toggle. Sleek, Vanilla, and CleanUI. i cacn send you a copy of CleanUi to match".

| Look | What it is | Matched against |
| --- | --- | --- |
| **Vanilla** | The game's own panels, borders, buttons and fonts, untouched | The game |
| **CleanUI** | The look of the CleanUI mod, so our windows sit beside its windows without standing out | CleanUI itself. It is already on this PC (`C:\Steam\steamapps\workshop\content\108600\3437629766\mods\CleanUI`), so no copy is needed. Read only: its look is matched with our own drawing, nothing of it is copied, and its licence is read first |
| **Sleek** | A look of our own | Nothing yet: Joe's choice 6. A picture of all three side by side comes before U1 is finished |

**How it is built.** A window is put together from a handful of our own parts (frame, title, text box, a pick row, a button, the portrait frame, a divider). No part holds a colour or a size of its own: each asks the current look for it. A look is one small table of colours, borders, spacings, corner and button styles. So:
- a new window gets all three looks for nothing;
- a fourth look is one more table, and an add-on can bring its own (the framework rule);
- switching look happens at once, with no restart.

**The toggle** is in the game's own mod options, per player. It changes looks only: what a window does, and what it shows, is the same in all three.

**One thing to check with CleanUI switched on:** it restyles the game's own windows. A window of ours built from the game's parts might be restyled by it as well, on top of our own CleanUI look. U1 tries both mods together.

## 3. What the game gives us

Read from the game on 2026-12-23 (details in `dialogue-plan.md`, section 3).

- **Windows:** the game's panel with controller support, its wrapped-text box and its buttons. Its small message boxes are the model. One trap: the game's ready-made message box sets the game back to normal speed when it closes, so ours is built from the parts, not from that box.
- **Right-click:** the game looks only for players under the mouse. For a survivor's body we look ourselves at the squares round the click, as the debug menu already does. With a controller, the same goes for the Interact list.
- **Keys:** a window can take the number keys and Esc for itself. A key of our own can be added to the game's key list, so a player can rebind it.
- **A face:** the game can draw a 3D portrait in a window and should take a survivor's body. Not proven until tried.
- **A name over a head:** the game shows a player's name on mouse-over, by a world setting. A survivor's body is not a player, so ours is drawn by us.
- **Trade and Medical check** exist in the game between two players only. Ours follow the same steps in windows of our own.

## 4. The pieces

| Piece | What it is | Belongs to |
| --- | --- | --- |
| **Right-click a survivor** | Talk, Trade, Medical check, in that order, each only when it can be used; the same list on a controller's Interact button | All three plans |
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
| U1 | **The door and the window** | The three looks and their toggle. Right-click a survivor: "Talk". They stop and face you. The window opens with their face, a line, and picks you can click, press by number, or choose on a controller. What is said shows over both heads. It closes when you walk off, when danger comes, or on Esc, and they go back to what they were doing | "Talk test": opens on the nearest survivor, plays a short exchange by itself, closes; PASS when each step happened and they resumed | Nothing new. Built now, on what exists |
| U2 | **The name** | "Stranger" or a name when you point at someone | "Name test" | Interaction P1 |
| U3 | **The medical panel** | Right-click, "Medical check"; they agree or not; their wounds as far as your skill shows them; you treat one | "Tend test" | Interaction P5 |
| U4 | **The trade panel** | Right-click, "Trade"; two columns; they refuse a bad deal in words | "Trade test" | Interaction P6 |
| U5 | **Controller pass** | Every window from the couch: focus, button pictures, the Interact list | Done by hand with a controller; a checklist in the test window | U1 to U4 |
| U6 | **A read-through by fresh eyes** | Nothing new: two helpers and then real players try to get lost or stuck in the windows | none | All |

**U1 is the first thing to build**, and it can be built before any Interaction stage: survivors already see you, and a few lines of small talk are enough to prove the window, the hold, the bubbles, the face and the keys. Whether someone is willing to talk plugs in later through one hook.

**Four things U1 settles in game before anything is written on top of them:** a line of text over a survivor's own head; the portrait drawn from a survivor's body; the right-click entry finding the right person in a crowd; the window letting go of the person if it is lost.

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
| Right-click entries | Once per right-click | The game's own event |
| The name on mouse-over | A few times a second, only while the mouse is over the world and a survivor's body is near it | It has to follow the mouse; it is one distance sum per body near the pointer |
| An open window | Drawn each frame by the game, as every window is; our own work in it only when a line or a pick changes | Drawing is the game's; thinking is on events |
| The hold | Refreshed about once a second while a window is open | So a lost window lets them go |

## 8. Joe's choices

| # | The choice | The options | Suggestion, and why |
| --- | --- | --- | --- |
| 1 | A page of people you have met (names, where, what you know of them, no numbers) | Not now / yes, one page | **Not now.** It is the first step toward the forty windows of the earlier mod. If play shows you lose track of people, it is one page, later |
| 2 | A key for "talk to whoever I am facing" | Yes, rebindable / right-click only | **Yes.** Right-clicking a moving person is fiddly, and a controller has no right-click |
| 3 | Where the talk window sits | Bottom middle, above the hotbar / beside the person / where you last left it | **Bottom middle the first time, then where you left it,** as the game's own windows do |
| 4 | Trade and Medical | Docked beside the talk window / their own separate windows | **Docked.** They can then say why they refuse, in the same place |
| 5 | The name on mouse-over | Always / only within a few tiles / never, only in the talk window | **Within a few tiles.** The game hides player names behind you and at a distance by its own settings |
| 6 | What Sleek looks like | Dark and flat with thin lines / frosted and rounded / something you have a picture of | **Yours to say.** I will show the talk window in all three looks side by side, with a first guess at Sleek (dark, flat, thin borders, more room, no heavy title bar), for you to react to |
| 7 | Which look is on at first | Vanilla / Sleek / CleanUI when that mod is on, else Vanilla | **CleanUI when that mod is on, else Vanilla.** A player who chose CleanUI has already said what they want |
