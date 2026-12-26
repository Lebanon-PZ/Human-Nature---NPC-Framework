-- Human Nature: the test window. A small floating window with one button per test
-- command, opened and closed with a key (default K). Only when the Debug tools
-- sandbox setting is on, or the game runs in debug mode.
--
-- The key can be changed: Options, Mods tab, "Human Nature". The game keeps mod keys
-- there (PZAPI.ModOptions, vanilla since Build 42) and saves them itself.
--
-- "Pick a tile" buttons (send a survivor, make a zombie) arm the game's own tile
-- cursor (ISSelectCursor, the one vanilla's Horde Manager uses): click the button,
-- then click the ground. The zombie one stays armed so several can be placed;
-- right-click stops it.
--
-- Everything the buttons do lives in HN_Runtime and HN_Tests. This file only calls it.
--
-- Skills (v0.1.56): a list of every skill of the survivor nearest you, with their
-- level and XP, in your game's language. Click a skill, then "+1 level". The list is
-- filled when the window opens and on the two skill buttons, never while it is open.
-- v0.1.58: the list starts with who they are: profession, traits, the points sum and
-- their personality.
--
-- v0.1.68: hunger, thirst and tiredness: the about lines show the three numbers and
-- their moodles; "Hungrier", "Thirstier" and "More tired" add one moodle level.
-- v0.1.70: breath: shown after panic; "Wind them" sets it to 20 (Excessive Exertion).
-- v0.1.69: panic: shown after the three needs; "Frighten" sets it to 65 (Frightened).
-- v0.1.105: background work: the scheduler's self-test, the job timings (shown in
-- the list and the console) and the budget (1, 2, 3, 4, 6, 8 ms a frame, this session).
-- v0.1.108: the old Test A and Test C buttons are gone (see HN_Tests).
-- v0.1.110: "Eat test", next to "Drink test". v0.1.114: "Sleep test".
-- v0.1.67: "Run all checks" at the top runs every self-test in a row on one survivor
-- and prints one pass/fail list to the console (HN_Checks).
--
-- Tabs (2026-12-20). The buttons are sorted into pages; a column of tabs on the left picks
-- the page, so only a handful of buttons show at once. The list and the status line
-- are always in view. The window measures the screen and the font when it is built
-- (Win.layout) and sizes itself to fit: the list beside the buttons on a wide screen,
-- under them on a narrow one, and shorter on a low one. Green buttons are tests that
-- answer for themselves; grey ones do or show something.
--
-- Call rate: OnKeyPressed fires once per key press and returns after one number
-- compare unless it is our key. A button or a tab runs once per click. The window is
-- built once per session, the first time it is opened, and once more after the screen
-- size changes (OnResolutionChange, which fires only then); while open, the game draws
-- it like any other window and none of our code runs per frame.
--
-- Read from vanilla 42.23 Lua: ISCollapsableWindow (createChildren, close,
-- titleBarHeight, setResizable), ISButton:new(x, y, w, h, title, target, onclick) and
-- its click call onclick(target, button), ISScrollingListBox (new, setFont, clear,
-- addItem(text, item), selected, items[i].item), ISPanel (new, background colours),
-- ISButton's backgroundColor / backgroundColorMouseOver / textColor tables,
-- ISUIElement setX / setY / setVisible, getCore():getScreenWidth() / getScreenHeight(),
-- getTextManager():MeasureStringX(font, text), ISSelectCursor (calls ui:onSquareSelected
-- and needs ui.cursor set), PZAPI.ModOptions (create, addKeyBind, getValue, load).

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_Tests"
require "HumanNature/HN_Checks"
require "HumanNature/HN_Options"
require "ISUI/ISCollapsableWindow"
require "ISUI/ISButton"
require "ISUI/ISLabel"
require "ISUI/ISPanel"
require "ISUI/ISScrollingListBox"

local HN = HumanNature

local Win = ISCollapsableWindow:derive("HNTestWindow")
HN.TestWindow = Win

Win.PAD = 10
Win.GAP = 4              -- between two buttons
Win.COLS = 2             -- buttons side by side on a page
Win.LIST_ROWS = 18       -- list height in rows when the screen has room
Win.LIST_ROWS_UNDER = 12 -- the same, when the list sits under the buttons
Win.LIST_MIN_ROWS = 4
Win.LIST_MIN_W = 300     -- list width, beside the buttons
Win.LIST_MAX_W = 460
Win.EDGE_W = 40          -- screen kept free left and right of the window
Win.EDGE_H = 80          -- and above and below

-- The changeable key: Options, Mods tab (v0.2.105: the page is HN_Options.lua's).
function Win.key() return HN.Options.testKey() end

-- The rows: a heading, or a button { title, id }. A heading starts a new page: tab is
-- the short name on its tab, head the line shown above its buttons. sp = single player
-- only, like the old right-click menu. Two buttons sit side by side.
Win.ROWS = {
    { tab = "Start", head = "Run everything (about a minute), or set up a scene" },
    { "Run all checks", "checkAll", sp = true },
    { "Reload the world (reads new mod files)", "reload", sp = true },
    { "Spawn a survivor near me", "spawn", sp = true },
    { "Remove all survivors", "removeAll", sp = true },
    { "List survivors (console)", "list", sp = true },
    { "Send nearest survivor to a tile (click one)", "pickWalk", sp = true },
    { "Make zombies on tiles (click them)", "pickZombie", sp = true },
    { tab = "Senses", head = "Zombies and sight; noise, hearing and voices" },
    { "Zombie self-test", "zombieTest", sp = true },
    { "Sight self-test", "sightTest", sp = true },
    { "Sight check: why am I (not) seen?", "sightCheck", sp = true },
    { "Zombie by the nearest survivor", "flee", sp = true },
    { "Chase test: does a zombie come?", "chase", sp = true },
    { "Leap test: zombies leap a low fence at somebody (near a fence)", "leap", sp = true },
    { "Noise test: do zombies hear?", "noise", sp = true },
    { "Alarm test: do they get away from it?", "alarm", sp = true },
    { "Hearing self-test", "hearTest", sp = true },
    { "Voice self-test", "voiceTest", sp = true },
    { "Nearest survivor coughs", "cough", sp = true },
    { "Nearest survivor sneezes", "sneeze", sp = true },
    { tab = "Behaviour", head = "What survivors do: the answer shows over your head" },
    { "Escape test: do they lose the zombies?", "escape", sp = true },
    { "Hide test: do they hide behind a door?", "hide", sp = true },
    { "Ally test: do they run to you?", "ally", sp = true },
    { "Creep test: do they back away quietly?", "creep", sp = true },
    { "Indoors test: do they stay in?", "stay", sp = true },
    { "Way-back test: do they avoid the spot?", "back", sp = true },
    { "Come-out test: do they look out first?", "out", sp = true },
    { tab = "Fighting", head = "Fighting" },
    { "Hit test: does a shove push a zombie?", "hit", sp = true },
    { "Shove test: do they shove one off themselves?", "shove", sp = true },
    { "Bite test: does a zombie hurt them?", "bite", sp = true },
    { "Turn test: do the infected get up?", "turn", sp = true },
    { "Bandage test: do they bandage a wound?", "bandage", sp = true },
    { "Weapon test: do they pick one up and use it?", "weapon", sp = true },
    { "Stand test: armed, do they face one zombie?", "stand", sp = true },
    { "Crowd test: do they leave ten alone?", "crowd", sp = true },
    { "Pressure test: the number, and their make-up", "pressure", sp = true },
    { "Combat self-test: shooting, pain, and the game's own gun calls", "combat", sp = true },
    { "Backstep test: can they walk backwards?", "backstep", sp = true },
    { "Down test: a zombie on someone who is down", "down", sp = true },
    { "Stomp test: do they stamp a floored zombie dead?", "stomp", sp = true },
    { "Kite test: do they back off facing it, and hit it?", "kite", sp = true },
    { "Wall test: back to a wall, do they stay out of it?", "wall", sp = true },
    { "Gap test: three zombies, do they make distance and turn?", "gap", sp = true },
    { "Winded test: out of breath, do they back off to rest?", "windedTest", sp = true },
    { "Company test: does it build slower beside you?", "company", sp = true },
    { "Size-up test: do they tell a runner and a tough one apart?", "sizeUp", sp = true },
    { "Pace test: how fast do they walk, run and sprint?", "pace", sp = true },
    { "Runner test: does a runner get at them from behind?", "runner", sp = true },
    { "Tough test: do they give up one that will not die?", "tough", sp = true },
    { "Kind test: do they know a dangerous kind by its clothes?", "kind", sp = true },
    { "Their lines right now: where each choice turns (console)", "greyList", sp = true },
    { tab = "People", head = "People against people" },
    { "Hit-me test: does a survivor's blow wound YOU? (god mode off)", "hitMe", sp = true },
    { "Struck test: your hit on a survivor, handled by the mod (they get hurt)", "struck", sp = true },
    { "Grudge test: do they remember who hurt them? (they get hurt)", "grudge", sp = true },
    { "Self-defence test: struck, do they get away or fight back? (they get hurt)", "defend", sp = true },
    { "Witness test: one who sees you strike someone acts on it", "witness", sp = true },
    { "Amends test: does a good deed mend a grudge?", "amends", sp = true },
    { "Get-away test: do they use cover to get away? (they get hurt)", "getAway", sp = true },
    { "Duel test: one who turns on you fights, gives ground, breaks off (YOU get hit)", "duel", sp = true },
    { "Shove-over test: can your push put them on the floor?", "shoveOver", sp = true },
    { "Pinned test: can one you stand on throw you off? (you stagger)", "pin", sp = true },
    { "Shove-me test: a survivor shoves YOU back, then over", "shoveMe", sp = true },
    { "Hostile test: a hostile one warns you, then comes at you", "hostile", sp = true },
    { "Threat test: a gun held on them: do they back away, or warn you to lower it?", "threat", sp = true },
    { "Talk test: they stop, talk, close, go on; and a lost window lets them go", "talk", sp = true },
    { "Prompt test: of three people, is the one you face picked? (they are made round you)", "prompt", sp = true },
    { "Notice test: do survivors see each other, and not through walls or behind them?", "notice", sp = true },
    { "Stranger test: what do three kinds of people make of you? (Invisible off)", "stranger", sp = true },
    { "Name test: \"Stranger\", and their name once they have told you", "name", sp = true },
    { "Trust test: good deeds, blows, fear and need: does each count? (put back after)", "trust", sp = true },
    { "Thread test: do they talk about what is true?", "thread", sp = true },
    { "Sign test: a wave, stop, come here, hands up: do they read them? (Invisible off)", "sign", sp = true },
    { "Caller test: another group comes to your door, three times (near a house)", "visitcall", sp = true },
    { "Raid test: three come at you, and you leave them the house (near a house)", "visitraid", sp = true },
    { "Their-door test: you ask another group for food (near a house)", "visitdoor", sp = true },
    { "Second test: you name a second, go out, and they answer the door (near a house)", "visitsecond", sp = true },
    { tab = "Company", head = "Helping and going along" },
    { "Give test: bread to a hungry one, to a full one; a pencil; and you ask for food", "give", sp = true },
    { "Prices test: are real things worth what they should be, to three kinds of people? (reads only)", "prices", sp = true },
    { "Trade test: water for beans, a pencil refused (in the open)", "trade", sp = true },
    { "Flow test: does one thing lead to the next, and does a talk end by itself?", "flow", sp = true },
    { "Word test: a promise kept, news told, a lie found out (in the open)", "word", sp = true },
    { "Tend test: you treat a deep wound through the panel, and they bandage your arm", "tend", sp = true },
    { "Kin test: does one survivor help another who is bleeding, or hungry?", "kin", sp = true },
    { "Together test: does somebody come along, keep up, wait and part? (you are walked; Invisible off)", "together", sp = true },
    { "Feud test: a grudge comes to blows; a robber asks first", "feud", sp = true },
    { "Trespass test: a stranger in a home is told to go (near a building)", "trespass", sp = true },
    { "Household test: friends share a home, and stand by each other (near a building)", "house", sp = true },
    { "Overhear test: two survivors talk, and what they say is news (in the open)", "chat", sp = true },
    { "Gossip test: two hungry survivors talk, and nobody told them what to say", "gab", sp = true },
    { "Walk-up test: somebody comes to you with something to say; a friend of theirs joins in", "walkup", sp = true },
    { "Mood test: somebody bored goes to see a friend (in the open)", "mood", sp = true },
    { "Neighbors test: eight people far away live a month with each other", "farfolk", sp = true },
    { tab = "Guns", head = "Guns" },
    { "Gun test: a pistol, rounds and a magazine in their pockets", "gun", sp = true },
    { "Swap test: bat away, gun out, and back: is each shown?", "swap", sp = true },
    { "Shot test: do they hit a zombie 6 tiles off? (Invisible on)", "shot", sp = true },
    { "Reload test: an empty pistol and loose rounds", "gunReload", sp = true },
    { "Gunfight test: one zombie, then several: bat or gun? (Invisible on)", "gunfight", sp = true },
    { "Coming test: the lot from 14 tiles off: do they shoot before it arrives? (Invisible on)", "coming", sp = true },
    { "Shoot-me test: they turn on you and shoot (god mode off; you are really shot)", "shootMe", sp = true },
    { "Hand the nearest survivor a loaded pistol", "givePistol", sp = true },
    { "Hand the nearest survivor a loaded shotgun", "giveShotgun", sp = true },
    { "Hand the nearest survivor a loaded revolver", "giveRevolver", sp = true },
    { tab = "Carrying", head = "What survivors carry" },
    { "Carry test: do they pick a thing up?", "carry", sp = true },
    { "What they carry (console)", "carryList", sp = true },
    { "Pack test: do they eat and drink out of their pockets?", "pack", sp = true },
    { "Larder test: do they keep spare food at home? (in or near a house)", "larder", sp = true },
    { "Bag test: do they put on a bag, and swap it for a better one?", "bag", sp = true },
    { "Stock test: do they go and stock up by themselves? (by day, near houses)", "stock", sp = true },
    { "Hand the nearest survivor an empty water bottle", "giveBottle", sp = true },
    { "Hand the nearest survivor a can of beans and an opener", "giveCan", sp = true },
    { tab = "Skills", head = "Nearest survivor: who they are, skills, health and body parts" },
    { "Show them (and list in console)", "skills", sp = true },
    { "+1 level to the picked skill", "skillUp", sp = true },
    { "XP x100 on/off (learn fast)", "xp100", sp = true },
    { "Learning self-test", "learnTest", sp = true },
    { "Who they are self-test", "whoTest", sp = true },
    { "Ears and eyes self-test", "senseTest", sp = true },
    { "Body parts (console)", "body", sp = true },
    { "Trip them (the fall can hurt)", "trip", sp = true },
    { "Health self-test", "healthTest", sp = true },
    { tab = "Needs", head = "Nearest survivor: needs, panic and breath" },
    { "Hungrier", "hungry", sp = true },
    { "Thirstier", "thirsty", sp = true },
    { "More tired", "tired", sp = true },
    { "Needs self-test", "needsTest", sp = true },
    { "Frighten (panic 65)", "frighten", sp = true },
    { "Panic self-test", "panicTest", sp = true },
    { "Wind them (breath 20)", "winded", sp = true },
    { "Breath self-test", "breathTest", sp = true },
    { "Drink test: do they find water?", "drink", sp = true },
    { "Eat test: do they find food?", "eat", sp = true },
    { "Sleep test: do they find a bed?", "sleep", sp = true },
    { "Treatment test: a bullet wound: out, disinfected, stitched, bandaged?", "treat", sp = true },
    { "Ill test: rotten food: sick, lying down, better again?", "ill", sp = true },
    { "Home test: do they find a home, shut it and come back to it? (near houses)", "home", sp = true },
    { "Dead tired test: do they lie down where they are?", "floor", sp = true },
    { "Starve test: what does dying of thirst take?", "starve", sp = true },
    { "Far test: three people live two days far away: do they manage?", "far", sp = true },
    { "Living self-test", "living", sp = true },
    { "Weather and food self-test", "wild", sp = true },
    { "Weather test: do they go in, and put a jacket on? (near a house)", "wildWeather", sp = true },
    { "Cook test: do they cook a steak? (near a kitchen, power on)", "wildCook", sp = true },
    { "Garden test: do they dig, sow and water a bed? (in a house, by day)", "wildGarden", sp = true },
    { "Interaction self-test", "social", sp = true },
    { "Groups self-test", "groups", sp = true },
    { "Dialogue self-test", "dialogue", sp = true },
    { "Controller checklist: what to try from the couch", "pad", sp = true },
    { "Goals self-test", "goalsTest", sp = true },
    { tab = "World", head = "The world away from you: who is in it, and who is on the road" },
    { "World self-test: does the game answer for roads, houses and the map's edge?", "worldSelf", sp = true },
    { "Spawn test: 40 people made as a new world makes them", "spawnStart", sp = true },
    { "Journey test: somebody walks the road past you (by day)", "journey", sp = true },
    { "Month test: eight people far away live a month, with travel and newcomers", "month", sp = true },
    { "World of 300: fill the world as a new one is filled, and say how long it took", "world300", sp = true },
    { "World of 1500: the same, for a stress test (debug mode only; else 450)", "world1500", sp = true },
    { tab = "Routes", head = "Nearest survivor: routes; and walking together" },
    { "Walk-together test: three in file, a door, a hurt leg (near a building)", "pair", sp = true },
    { "Shape test: five walk in eight shapes (near a wide open place)", "shape", sp = true },
    { "Out-of-my-way test: you walk at three people in a row (you are walked)", "way", sp = true },
    { "Order test: hold, come on, behind me, go ahead (you are walked; Invisible off)", "order", sp = true },
    { "Pass test: two who meet head-on let each other by", "pass", sp = true },
    { "Flank test: posts to the side, over the road, at houses; moving up", "flank", sp = true },
    { "Scout test: 50 tiles out, a look round, back, a report", "scout", sp = true },
    { "Hold test: sharing out, covering, a door, swapping (in a town; Invisible off)", "hold", sp = true },
    { "Back-off test: nine zombies, they back off in turns (in the open; Invisible off)", "backOff", sp = true },
    { "Get-up test: one is knocked over, a friend pulls them up", "getUp", sp = true },
    { "Meeting-place test: they agree on one, lose you, and go there", "meetPlace", sp = true },
    { "Draw-off test: far too many, and one leads them away (Invisible off)", "drawOff", sp = true },
    { "Firefight test: two bands of three, with cover (in a town; you only watch)", "firefight", sp = true },
    { "Gang-up test: four with bats against one, two at a time (you only watch)", "gangUp", sp = true },
    { "Going-round test: one comes from the side: is it noticed? (in a town; you only watch)", "goingRound", sp = true },
    { "Role test: who walks where, who treats, who carries, who takes over", "role", sp = true },
    { "Ask test: help me, patch me up, clear a building (in a town; Invisible off)", "ask", sp = true },
    { "Over the nearest low fence", "fence", sp = true },
    { "Through the nearest window", "window", sp = true },
    { "Take the nearest stairs", "stairs", sp = true },
    { tab = "Base", head = "A base, the homes of others, and the land round them" },
    { "Base test: a house made yours, its window, land drawn, a watch, given up", "base", sp = true },
    { "Set-up test: a base set up in one press", "setup", sp = true },
    { "Work test: who does what, by numbers", "work", sp = true },
    { "Zones test: stores, the dead, wood and the alarm of a base", "zones", sp = true },
    { "Build test: things planned as ghosts, built by one of them", "build", sp = true },
    { "Copy test: a cabin copied, kept, and built again", "copy", sp = true },
    { "Homes test: what others make of the house they live in", "homes", sp = true },
    { "Trade test: your people go and trade with another group", "deal", sp = true },
    { "Clearing test: do they clear the dead from round the house? (in a house, by day)", "landClear", sp = true },
    { "Burying test: do they bury one of theirs? (in a house with grass round it, by day)", "landBury", sp = true },
    { "Fire test: a pile of the dead, burnt and watched (ONLY in a world you can lose; in a house, by day)", "landFire", sp = true },
    { tab = "Cars", head = "Cars: riding along, driving, and a car that leaves your sight" },
    { "Ride test: two who are with you get into your car, ride and get out", "ride", sp = true },
    { "Drive test: somebody drives a car round a corner, and stops for one in the way", "drive", sp = true },
    { "Road test: you ride while somebody drives you down the road (near a road)", "road", sp = true },
    { "Car test: a car is taken out of the world and set down again, the same car", "car", sp = true },
    { "Trip test: two drive off down the road, out of sight, and come back (near a road, by day)", "cartrip", sp = true },
    { tab = "Tools", head = "Background work, logs (console) and old tests" },
    { "Scheduler self-test", "schedTest", sp = true },
    { "Show job timings (and console)", "schedReport", sp = true },
    { "Change the budget (ms a frame)", "schedBudget", sp = true },
    { "Movement log on/off", "moveLog", sp = true },
    { "Movement detail on/off", "moveDetail", sp = true },
    { "Movement probe", "probe", sp = true },
    { "Room-and-door map here", "routeMap", sp = true },
    { "Test B: population cap", "testB", sp = true },
    { "Day test: 12 survivors live a whole day on fast forward (near houses, Invisible and god on)", "day", sp = true },
    { "Stress test: 20 survivors and 40 zombies for a minute: what does it cost? (Invisible and god on)", "stress", sp = true },
}

-- What each button does. Runs once per click. Returns the status line, or nil.
Win.ACTIONS = {
    checkAll = function(win, p) return HN.Checks.start(p) end,
    reload = function() return HN.Reload.now() end, -- (v0.2.29, HN_Reload.lua)
    spawn = function(win, p) HN.RT.spawnNear(p) end,
    removeAll = function() HN.RT.removeAll() end,
    list = function() HN.RT.list() return "Survivor list is in the console" end,
    pickWalk = function(win) return win:pick("walk") end,
    pickZombie = function(win) return win:pick("zombie") end,
    zombieTest = function(win, p) HN.RT.zombieSelfTest(p) end,
    sightTest = function(win, p) HN.RT.sightSelfTest(p) end,
    sightCheck = function(win, p) HN.RT.sightTest(p) end,
    flee = function(win, p) HN.RT.fleeTest(p) end,
    escape = function(win, p) HN.RT.escapeTest(p) return "Escape test: the answer shows over your head in under 45 seconds" end,
    hide = function(win, p) HN.RT.hideTest(p) return "Hide test: the answer shows over your head in under a minute" end,
    ally = function(win, p) HN.RT.allyTest(p) return "Ally test: the answer shows over your head in under 30 seconds" end,
    creep = function(win, p) HN.RT.creepTest(p) return "Creep test: the answer shows over your head in under 10 seconds" end,
    stay = function(win, p) HN.RT.stayTest(p) return "Indoors test: the answer shows over your head in under 10 seconds" end,
    back = function(win, p) HN.RT.backTest(p) return "Way-back test: the stand still, no zooming; the answer shows over your head in about two minutes" end,
    out = function(win, p) HN.RT.outTest(p) return "Come-out test: the answer shows over your head in under 3 minutes" end,
    carry = function(win, p) HN.RT.carryTest(p) return "Carry test: the answer shows over your head in under 25 seconds" end,
    carryList = function(win, p) HN.RT.carryList(p) return "What they carry is in the console" end,
    bite = function(win, p) HN.RT.biteTest(p) return "Bite test: the answer shows over your head in under 25 seconds" end,
    turn = function(win, p) HN.RT.turnTest(p) return "Turn test: the answer shows over your head in under 45 seconds" end,
    living = function(win, p) HN.RT.livingTest(p) end, -- (v0.2.104)
    wild = function(win, p) HN.WildTest.selfTest(p) end, -- (weather-food-plan.md)
    wildWeather = function(win, p) HN.WildTest.weather(p) return "Weather test: the answer shows over your head in under 5 minutes" end,
    wildCook = function(win, p) HN.WildTest.cook(p) return "Cook test: the answer shows over your head in under 5 minutes" end,
    wildGarden = function(win, p) HN.WildTest.garden(p) return "Garden test: the answer shows over your head in under 5 minutes" end,
    landClear = function(win, p) HN.LandTest.clear(p) return "Clearing test: the answer shows over your head in under 7 minutes" end,
    landBury = function(win, p) HN.LandTest.bury(p) return "Burying test: the answer shows over your head in under 7 minutes" end,
    landFire = function(win, p) HN.LandTest.pyre(p) return "Fire test: the answer shows over your head in under 7 minutes" end,
    day = function(win, p) HN.RT.dayTest(p) return "Day test: a day and an hour on fast forward, a few minutes" end, -- (v0.2.104)
    far = function(win, p) HN.RT.farTest(p) return "Far test: the answer is over your head, the two days in the console" end, -- (v0.2.103)
    worldSelf = function(win, p) HN.SpawnTest.world(p) return "World self-test: the answer is over your head, what the game said in the console" end,
    spawnStart = function(win, p) HN.SpawnTest.spawn(p) return "Spawn test: the answer shows over your head" end,
    journey = function(win, p) HN.SpawnTest.journey(p) return "Journey test: watch the road; the answer comes within five minutes" end,
    month = function(win, p) HN.SpawnTest.month(p) return "Month test: the answer shows over your head" end,
    world300 = function(win, p) HN.SpawnTest.fill(p, 300) return "World of 300: filling; the answer comes when they are all there" end,
    world1500 = function(win, p) HN.SpawnTest.fill(p, 1500) return "World of 1500: filling; the answer comes when they are all there (a few minutes)" end,
    farReal = function(win, p) HN.RT.farReal(p) return "two people far away" end, -- (v0.2.103: for self-runs only, no button)
    visit = function(win, p) HN.RT.visitTest(p) return "Visit test" end, -- (v0.2.103: for self-runs only, no button)
    ill = function(win, p) HN.RT.illTest(p) return "Ill test: the answer shows over your head in under 4 minutes" end, -- (v0.2.102)
    treat = function(win, p) HN.RT.treatTest(p) return "Treatment test: the answer shows over your head in under a minute" end, -- (v0.2.101)
    bandage = function(win, p) HN.RT.bandageTest(p) return "Bandage test: the answer shows over your head in under 12 seconds" end,
    weapon = function(win, p) HN.RT.weaponTest(p) return "Weapon test: the answer shows over your head in under 45 seconds" end,
    stand = function(win, p) HN.RT.standTest(p) return "Stand test: the answer shows over your head in under 30 seconds" end,
    crowd = function(win, p) HN.RT.crowdTest(p) return "Crowd test: the answer shows over your head in under 10 seconds" end,
    kite = function(win, p) HN.RT.kiteTest(p) return "Kite test: the answer shows over your head in under 45 seconds" end,
    wall = function(win, p) HN.RT.wallTest(p) return "Wall test: the answer shows over your head in under 45 seconds" end,
    gap = function(win, p) HN.RT.gapTest(p) return "Gap test: the answer shows over your head in under 30 seconds" end,
    company = function(win, p) HN.RT.companyTest(p) return "Company test: the answer shows over your head" end,
    sizeUp = function(win, p) HN.RT.sizeTest(p) return "Size-up test: the answer shows over your head in under 40 seconds" end,
    pace = function(win, p) HN.RT.paceTest(p) return "Pace test: the answer shows over your head in under a minute" end,
    runner = function(win, p) HN.RT.runnerTest(p) return "Runner test: the answer shows over your head in under 30 seconds" end,
    tough = function(win, p) HN.RT.toughTest(p) return "Tough test: the answer shows over your head in under 150 seconds" end,
    kind = function(win, p) HN.RT.kindTest(p) return "Kind test: the answer shows over your head in under 30 seconds" end,
    greyList = function(win, p) HN.RT.greyList(p) return "Their lines: the list is in the console" end,
    hitMe = function(win, p) HN.RT.hitMeTest(p) return "Hit-me test: stand still; the answer shows over your head" end,
    struck = function(win, p) HN.RT.struckTest(p) return "Struck test: the answer shows over your head" end,
    grudge = function(win, p) HN.RT.grudgeTest(p) return "Grudge test: the answer shows over your head" end,
    defend = function(win, p) HN.RT.defendTest(p) return "Self-defence test: the answer shows over your head in a few seconds" end,
    duel = function(win, p) HN.RT.duelTest(p) return "Duel test: stand still; the answer shows over your head" end,
    getAway = function(win, p) HN.RT.getAwayTest(p) return "Get-away test: stand still; the answer shows over your head" end,
    gun = function(win, p) HN.RT.gunTest(p) return "Gun test: the answer shows over your head" end,
    shot = function(win, p) HN.RT.shotTest(p) return "Shot test: the answer shows over your head" end,
    gunReload = function(win, p) HN.RT.reloadTest(p) return "Reload test: the answer shows over your head" end,
    gunfight = function(win, p) HN.RT.gunfightTest(p) return "Gunfight test: the answer shows over your head" end,
    threat = function(win, p) HN.RT.threatTest(p) return "Threat test: the answer shows over your head" end,
    talk = function(win, p) HN.TalkTest.talk(p) return "Talk test: stand still; the answer shows over your head in under 40 seconds" end, -- (v0.2.105)
    talkShow = function(win, p) return HN.TalkTest.show(p) end, -- (these four: for self-runs only, no button)
    lookSleek = function() HN.Options.list.look:setValue(1) end,
    lookVanilla = function() HN.Options.list.look:setValue(2) end,
    lookClean = function() HN.Options.list.look:setValue(3) end,
    feud = function(win, p) HN.FeudTest.feud(p) return "Feud test: the answer shows over your head in about a minute" end, -- (v0.2.114)
    house = function(win, p) HN.HouseTest.house(p) return "Household test: the answer shows over your head in about a minute" end, -- (v0.2.115)
    chat = function(win, p) HN.ChatTest.chat(p) return "Overhear test: the answer shows over your head in about half a minute" end, -- (v0.2.116)
    prices = function(win, p) return HN.PriceTest.run(p) end, -- (prices-plan.md)
    trade = function(win, p) HN.TradeTest.trade(p) return "Trade test: the swap is done by itself; the answer shows over your head" end, -- (v0.2.117)
    gab = function(win, p) HN.GabTest.gab(p) return "Gossip test: read what they say; under a minute and a half" end, -- (v0.3.1)
    walkup = function(win, p) HN.WalkUpTest.walkup(p) return "Walk-up test: stand still; the answer shows over your head in about half a minute" end, -- (v0.2.119)
    flow = function(win, p) HN.FlowTest.flow(p) return "Flow test: stand still; the talk goes by itself, under a minute" end, -- (v0.3.0)
    word = function(win, p) HN.WordTest.word(p) return "Word test: stand still; the answer shows over your head in under half a minute" end, -- (v0.2.120)
    mood = function(win, p) HN.MoodTest.mood(p) return "Mood test: the answer shows over your head in about a minute" end, -- (v0.2.121)
    farfolk = function(win, p) HN.FarFolkTest.far(p) return "Neighbors test: the answer shows over your head" end, -- (v0.2.122)
    groups = function(win, p) local l = HN.GroupCheck.selfTest() return l[#l] end, -- (groups-plan.md)
    visitcall = function(win, p) HN.VisitTest.call(p) return "Caller test: the answer shows over your head in a few minutes" end, -- (groups-near-plan.md)
    visitraid = function(win, p) HN.VisitTest.raid(p) return "Raid test: the answer shows over your head in a few minutes" end,
    visitdoor = function(win, p) HN.VisitTest.door(p) return "Their-door test: the answer shows over your head" end,
    visitsecond = function(win, p) HN.VisitTest.second(p) return "Second test: the answer shows over your head in a few minutes" end, -- (HN_Lead)
    social = function(win, p) HN.RT.socialTest(p, "selfTest") end, -- (v0.2.123)
    dialogue = function(win, p) HN.RT.socialTest(p, "talkTest") end,
    leap = function(win, p) HN.LeapTest.leap(p) return "Leap test: the answer shows over your head in under a minute" end, -- (v0.2.124)
    pad = function(win, p) HN.Pad.checklist(p) end, -- (v0.2.124)
    trespass = function(win, p) HN.FeudTest.trespass(p) return "Trespass test: the answer shows over your head in under a minute" end, -- (v0.2.114)
    together = function(win, p) HN.TogetherTest.together(p) return "Together test: you are walked about; the answer shows over your head in about a minute" end, -- (v0.2.113)
    pair = function(win, p) HN.PairTest.pair(p) return "Walk-together test: the answer shows over your head in about two minutes" end, -- (v0.3.2)
    copy = function(win, p) HN.CopyTest.go(p) return "Copy test: the answer shows over your head in up to ten minutes" end, -- (v0.3.48)
    build = function(win, p) HN.BuildTest.go(p) return "Build test: the answer shows over your head in up to four minutes" end, -- (v0.3.10)
    homes = function(win, p) HN.SettleTest.go(p) return "Homes test: the answer shows over your head in a minute and a half" end, -- (v0.3.11)
    work = function(win, p) HN.ZoneTest.go(p, "work") return "Work test: the answer shows over your head in up to three minutes" end, -- (v0.3.43)
    setup = function(win, p) HN.SetupTest.go(p) return "Set-up test: the answer shows over your head in up to three minutes" end, -- (v0.3.42)
    deal = function(win, p) HN.DealTest.go(p) return "Trade test: the answer shows over your head in up to seven minutes" end, -- (v0.3.40)
    zones = function(win, p) HN.ZoneTest.go(p) return "Zones test: the answer shows over your head in up to six minutes" end, -- (v0.3.32)
    pass = function(win, p) HN.PassTest.go(p) return "Pass test: the answer shows over your head in a minute" end, -- (v0.3.12)
    ride = function(win, p) HN.RideTest.go(p) return "Ride test: the answer shows over your head in about a minute" end, -- (v0.3.42)
    drive = function(win, p) HN.DriveTest.go(p) return "Drive test: the answer shows over your head in about a minute" end, -- (v0.3.43)
    road = function(win, p) HN.DriveTest.road(p) return "Road test: the answer shows over your head in about a minute" end, -- (v0.3.43)
    car = function(win, p) HN.DriveTest.car(p) return "Car test: the answer shows over your head in a few seconds" end, -- (v0.3.45)
    cartrip = function(win, p) HN.DriveTest.trip(p) return "Trip test: the answer shows over your head in some minutes" end, -- (v0.3.45)
    base = function(win, p) HN.BaseTest.go(p) return "Base test: the answer shows over your head within a minute" end, -- (v0.3.10)
    flank = function(win, p) HN.FlankTest.go(p) return "Flank test: the answer shows over your head in up to four minutes" end, -- (v0.3.9)
    backOff = function(win, p) HN.SquadTest.go(p, "back", 4) return "Back-off test: the answer shows over your head in about a minute" end, -- (T6)
    getUp = function(win, p) HN.SquadTest.go(p, "up", 3) return "Get-up test: the answer shows over your head in under half a minute" end,
    meetPlace = function(win, p) HN.SquadTest.go(p, "meet", 3) return "Meeting-place test: the answer shows over your head in about a minute and a half" end,
    drawOff = function(win, p) HN.SquadTest.go(p, "lure", 4) return "Draw-off test: the answer shows over your head in about a minute" end,
    firefight = function(win, p) HN.SquadTest.fight(p, "fire") return "Firefight test: the answer shows over your head in under a minute" end, -- (T7)
    gangUp = function(win, p) HN.SquadTest.fight(p, "gang") return "Gang-up test: the answer shows over your head in about half a minute" end,
    goingRound = function(win, p) HN.SquadTest.fight(p, "eyes") return "Going-round test: the answer shows over your head in under a minute" end, -- (T8)
    scout = function(win, p) HN.ScoutTest.go(p) return "Scout test: the answer shows over your head in up to five minutes" end, -- (v0.3.8)
    hold = function(win, p) HN.StandTest.stand(p) return "Hold test: the answer shows over your head in up to four minutes" end, -- (v0.3.7)
    role = function(win, p) HN.RoleTest.role(p) return "Role test: the answer shows over your head in about two minutes" end, -- (v0.3.6)
    ask = function(win, p) HN.AskTest.ask(p) return "Ask test: the answer shows over your head in up to nine minutes" end, -- (v0.3.4)
    order = function(win, p) HN.OrderTest.order(p) return "Order test: the answer shows over your head in about a minute" end, -- (v0.3.4)
    way = function(win, p) HN.WayTest.way(p) return "Out-of-my-way test: the answer shows over your head in under half a minute" end, -- (v0.3.3)
    shape = function(win, p) HN.ShapeTest.shape(p) return "Shape test: the answer shows over your head in about two minutes" end, -- (v0.3.3)
    give = function(win, p) HN.HelpTest.give(p) return "Give test: the answer shows over your head in under half a minute" end, -- (v0.2.112)
    tend = function(win, p) HN.HelpTest.tend(p) return "Tend test: the answer shows over your head in under a minute" end, -- (v0.2.112)
    kin = function(win, p) HN.HelpTest.kin(p) return "Kin test: the answer shows over your head in about half a minute" end, -- (v0.2.112)
    sign = function(win, p) HN.PeopleTest.sign(p) return "Sign test: the answer shows over your head in under half a minute" end, -- (v0.2.111)
    thread = function(win, p) HN.PeopleTest.thread(p) return "Thread test: the answer shows over your head in about 10 seconds" end, -- (v0.2.110)
    trust = function(win, p) HN.PeopleTest.trust(p) return "Trust test: the answer shows over your head in a few seconds" end, -- (v0.2.109)
    name = function(win, p) HN.PeopleTest.name(p) return "Name test: the answer shows over your head in about 10 seconds" end, -- (v0.2.108)
    stranger = function(win, p) HN.PeopleTest.stranger(p) return "Stranger test: stand still; the answer shows over your head in under a minute" end, -- (v0.2.107)
    notice = function(win, p) HN.PeopleTest.notice(p) return "Notice test: the answer shows over your head in under half a minute" end, -- (v0.2.106)
    prompt = function(win, p) HN.TalkTest.prompt(p) return "Prompt test: stand still; the answer shows over your head" end, -- (v0.2.105)
    swap = function(win, p) HN.RT.swapTest(p) return "Swap test: the answer shows over your head" end,
    coming = function(win, p) HN.RT.comingTest(p) return "Coming test: the answer shows over your head" end,
    shootMe = function(win, p) HN.RT.shootMeTest(p) return "Shoot-me test: stand still; the answer shows over your head" end,
    home = function(win, p) HN.RT.homeTest(p) return "Home test: the answer shows over your head in under 5 minutes" end, -- (v0.2.99)
    larder = function(win, p) HN.RT.larderTest(p) return "Larder test: the answer shows over your head in under 3 minutes" end, -- (v0.2.100)
    illShow = function(win, p) HN.RT.illShow(p) return "every move of being ill" end, -- (v0.2.102: for self-runs only, no button)
    river = function(win, p) HN.RT.riverTest(p) return "River test: the answer comes in under 90 seconds" end, -- (v0.2.102: for self-runs only, no button)
    corpse = function(win, p) HN.RT.corpseTest(p) return "Corpse test: the nearest survivor dies; the answer comes in 25 seconds" end, -- (v0.2.101: for self-runs only, no button)
    bag = function(win, p) HN.RT.bagTest(p) return "Bag test: the answer shows over your head in under 2 minutes" end, -- (v0.2.98)
    stock = function(win, p) HN.RT.stockTest(p) return "Stock test: the answer shows over your head in under 3 minutes" end, -- (v0.2.97)
    giveBottle = function(win, p) HN.RT.handThings(p, "bottle") end, -- (v0.2.93)
    giveCan = function(win, p) HN.RT.handThings(p, "can") end,
    givePistol = function(win, p) HN.RT.giveGun(p, "Base.Pistol") end,
    giveShotgun = function(win, p) HN.RT.giveGun(p, "Base.Shotgun") end,
    giveRevolver = function(win, p) HN.RT.giveGun(p, "Base.Revolver") end,
    witness = function(win, p) HN.RT.witnessTest(p) return "Witness test: the answer shows over your head" end,
    amends = function(win, p) HN.RT.amendsTest(p) return "Amends test: the answer shows over your head" end,
    shoveOver = function(win, p) HN.RT.shoveOverTest(p) return "Shove-over test: the answer shows over your head" end,
    pin = function(win, p) HN.RT.pinTest(p) return "Pinned test: the answer shows over your head in a few seconds" end,
    shoveMe = function(win, p) HN.RT.shoveMeTest(p) return "Shove-me test: stand still; the answer shows over your head" end,
    hostile = function(win, p) HN.RT.hostileTest(p) return "Hostile test: stand still; the answer shows over your head" end,
    windedTest = function(win, p) HN.RT.windedTest(p) return "Winded test: the answer shows over your head in under 40 seconds" end,
    down = function(win, p) HN.RT.downTest(p) return "Down test: the answer shows over your head in under 25 seconds" end,
    stomp = function(win, p) HN.RT.stompTest(p) return "Stomp test: the answer shows over your head in under 25 seconds" end,
    backstep = function(win, p) HN.RT.backstepTest(p) return "Backstep test: the answer shows over your head in under 14 seconds" end,
    combat = function(win, p) HN.RT.combatTest(p) return "Combat self-test: the answer shows over your head; the sums are in the console" end,
    pressure = function(win, p) HN.RT.pressureTest(p) return "Pressure test: the answer shows over your head; the sums are in the console" end,
    shove = function(win, p) HN.RT.shoveTest(p) return "Shove test: the answer shows over your head in under 8 seconds" end,
    hit = function(win, p) HN.RT.hitTest(p) return "Hit test: the answer shows over your head in 8 seconds" end,
    chase = function(win, p) HN.RT.chaseTest(p) return "Chase test: the answer shows over your head in 12 seconds" end,
    noise = function(win, p) HN.RT.noiseTest(p) return "Noise test: the answer shows over your head in 12 seconds" end,
    alarm = function(win, p) HN.RT.alarmTest(p) return "Alarm test: the answer shows over your head in under 20 seconds" end,
    hearTest = function(win, p) HN.RT.hearSelfTest(p) end,
    voiceTest = function(win, p) HN.RT.voiceTest(p) end,
    cough = function(win, p) HN.RT.coughTest(p, "cough") end,
    sneeze = function(win, p) HN.RT.coughTest(p, "sneeze") end,
    skills = function(win, p)
        HN.RT.skillsList(p)
        return win:fillSkills(p)
    end,
    skillUp = function(win, p)
        local id = win:pickedSkill()
        if id == nil then return "Click a skill in the list first" end
        local lv = HN.RT.skillUp(id, p)
        win:fillSkills(p)
        if lv == nil then return "+1 level: nothing changed (see the console)" end
        return "+1 level: " .. tostring(win.skillName) .. " is now " .. tostring(lv)
    end,
    xp100 = function()
        local on = HN.Skills.debugMult == 1
        HN.xp100(on)
        if on then return "XP x100 is on" end
        return "XP x100 is off"
    end,
    learnTest = function(win, p) HN.RT.learnTest(p) end,
    whoTest = function(win, p) HN.RT.whoTest(p) end,
    senseTest = function(win, p) HN.RT.senseTest(p) end,
    hungry = function(win, p) local t = HN.RT.needUp("hunger", p); win:fillSkills(p); return t end,
    thirsty = function(win, p) local t = HN.RT.needUp("thirst", p); win:fillSkills(p); return t end,
    tired = function(win, p) local t = HN.RT.needUp("fatigue", p); win:fillSkills(p); return t end,
    needsTest = function(win, p) HN.RT.needsTest(p) end,
    frighten = function(win, p) local t = HN.RT.frighten(p); win:fillSkills(p); return t end,
    panicTest = function(win, p) HN.RT.panicTest(p) end,
    winded = function(win, p) local t = HN.RT.winded(p); win:fillSkills(p); return t end,
    breathTest = function(win, p) HN.RT.breathTest(p) end,
    drink = function(win, p) HN.RT.drinkTest(p) return "Drink test: the answer shows over your head in under 3 minutes" end,
    eat = function(win, p) HN.RT.eatTest(p) return "Eat test: the answer shows over your head in under 3 minutes" end,
    floor = function(win, p) HN.RT.floorTest(p) return "Dead tired test: the answer shows over your head in under 30 seconds" end,
    pack = function(win, p) HN.RT.packTest(p) return "Pack test: the answer shows over your head in under a minute" end,
    starve = function(win, p) HN.RT.starveTest(p) return "Starve test: the answer shows over your head in about 10 seconds" end,
    sleep = function(win, p) HN.RT.sleepTest(p) return "Sleep test: the answer shows over your head in under 3 minutes" end,
    goalsTest = function(win, p) HN.RT.goalsTest(p) end,
    body = function(win, p) return HN.RT.bodyParts(p) end,
    trip = function(win, p) local t = HN.RT.trip(p); win:fillSkills(p); return t end,
    healthTest = function(win, p) HN.RT.healthTest(p) end,
    fence = function(win, p) HN.RT.routeTest("fence", p) end,
    window = function(win, p) HN.RT.routeTest("window", p) end,
    stairs = function(win, p) HN.RT.routeTest("stairs", p) end,
    moveLog = function()
        HN.moveLog(not HN.Move.on)
        if HN.Move.on then return "Movement log is on" end
        return "Movement log is off"
    end,
    moveDetail = function()
        if HN.Move.detail then HN.moveLog(true) return "Movement detail lines are off" end
        HN.moveLog("detail")
        return "Movement detail lines are on"
    end,
    probe = function() HN.moveProbe() return "Movement probe is in the console" end,
    routeMap = function() HN.routeMap() return "Room-and-door map is in the console" end,
    schedTest = function(win, p) return HN.RT.schedTest(p) end,
    schedReport = function(win)
        local lines = HN.RT.schedReport()
        win:fillLines("Background jobs", lines)
        return "Job timings: in the list below and the console"
    end,
    schedBudget = function()
        local ms = HN.RT.schedBudget()
        return "Background work budget: " .. tostring(ms) .. " ms a frame (this session)"
    end,
    testB = function(win, p) HN.Tests.testB(p) end,
    stress = function(win, p) HN.RT.stressTest(p) return "Stress test: stand still, no zooming; the answer shows over your head in about two and a half minutes" end,
}

-- The skill picked in the list (its id), or nil.
function Win:pickedSkill()
    local list = self.skillList
    if list == nil or list.items == nil then return nil end
    local it = list.items[list.selected]
    if it == nil then return nil end
    self.skillName = it.skillName
    return it.item
end

-- Fill the skill list for the survivor nearest the player, keeping the picked skill
-- picked. On opening the window and on the skill buttons only. Returns a status line.
function Win:fillSkills(p)
    local list = self.skillList
    if list == nil then return nil end
    local keep = self:pickedSkill()
    list:clear()
    local name, rows, about = HN.RT.skillRows(p or self.chr)
    if name == nil or rows == nil then
        self.skillHead:setName("Skills: no survivor nearby")
        return "No survivor nearby"
    end
    self.skillHead:setName("Who and skills: " .. name)
    about = about or {}
    for i = 1, #about do list:addItem(about[i], nil) end
    for i = 1, #rows do
        local r = rows[i]
        local it = list:addItem(r.text, r.id)
        it.skillName = r.name
        if r.id == keep then list.selected = #about + i end
    end
    return name .. ": " .. #rows .. " skills"
end

-- Show plain lines in the list (the job timings). The skill buttons refill it.
function Win:fillLines(head, lines)
    local list = self.skillList
    if list == nil then return end
    list:clear()
    self.skillHead:setName(head)
    for i = 1, #lines do list:addItem(lines[i], nil) end
end

function Win:setStatus(text)
    self.statusText = text
    if self.status ~= nil then self.status:setName(text) end
end

-- A button was clicked (ISButton calls onclick(target, button)).
function Win:onButton(button)
    local fn = Win.ACTIONS[button.internal]
    if fn == nil then return end
    self:stopPick()
    -- HN.try: a button whose command throws is logged once and switched off, and
    -- the status line says so instead of pretending it worked
    local said, ok = HN.try("win." .. button.internal, fn, self, self.chr)
    if not ok then
        self:setStatus("That button failed and is off for this session (see the console)")
        return
    end
    if said == nil then said = button.title end
    self:setStatus("Last: " .. said)
end

-- Arm the game's tile cursor. what = "walk" or "zombie".
function Win:pick(what)
    self.pickWhat = what
    self.cursor = ISSelectCursor:new(self.chr, self, self.onSquareSelected)
    getCell():setDrag(self.cursor, self.chr:getPlayerNum())
    if what == "zombie" then return "Click tiles to make zombies. Right-click to stop" end
    return "Click the tile to send the nearest survivor to"
end

function Win:stopPick()
    if self.cursor == nil then return end
    self.cursor = nil
    self.pickWhat = nil
    getCell():setDrag(nil, self.chr:getPlayerNum())
end

-- The tile cursor calls this with the clicked square (it has dropped itself first).
function Win:onSquareSelected(square)
    local what = self.pickWhat
    self.cursor, self.pickWhat = nil, nil
    if square == nil or what == nil then return end
    local x, y, z = square:getX(), square:getY(), square:getZ()
    if what == "walk" then
        HN.RT.walkTo(x, y, z, self.chr)
        self:setStatus("Last: sent the nearest survivor to " .. x .. "," .. y)
    elseif what == "zombie" then
        HN.RT.zombieHere(x, y, z, self.chr)
        self:setStatus("Zombie made at " .. x .. "," .. y .. ". Click another tile, or right-click to stop")
        self:pick("zombie") -- stay armed for the next one
    end
end

-- Where everything goes, for one screen and font. Plain numbers in, a table of plain
-- numbers out; nothing here touches the game. Once per window build.
--   sw, sh: screen size.  fontH: height of a line of small text.  titleH: title bar.
--   sideW: width of the tab column.  colW: width one button wants.
--   tabs: how many tabs.  pageRows: button rows on the fullest page.
function Win.layout(sw, sh, fontH, titleH, sideW, colW, tabs, pageRows)
    local pad, gap, cols = Win.PAD, Win.GAP, Win.COLS
    local L = {}
    L.btnH = fontH + 8
    L.rowH = fontH + 4
    L.headH = fontH + 6
    local availW = math.max(320, sw - Win.EDGE_W)
    local availH = math.max(240, sh - Win.EDGE_H)
    local function pageWidth(cw) return cw * cols + gap * (cols - 1) end
    local fixedW = pad + sideW + pad + pageWidth(colW) + pad
    L.wide = fixedW + Win.LIST_MIN_W + pad <= availW
    if not L.wide then
        -- narrow screen: the buttons give up width before the window leaves the screen
        local most = math.floor((availW - sideW - pad * 3 - gap * (cols - 1)) / cols)
        if colW > most then colW = math.max(60, most) end
    end
    L.colW = colW
    L.sideW = sideW
    L.pageW = pageWidth(colW)
    L.top = titleH + pad
    L.sideX = pad
    L.pageX = pad + sideW + pad
    local sideH = tabs * (L.btnH + gap) - gap + 8
    local pageH = L.headH + pageRows * (L.btnH + gap)
    local statusH = fontH + pad
    local mostBody = availH - L.top - pad - statusH
    local rows
    if L.wide then
        L.listW = math.min(Win.LIST_MAX_W, availW - fixedW - pad)
        L.listX = L.pageX + L.pageW + pad
        L.listHeadY = L.top
        rows = Win.LIST_ROWS
        local need = math.max(sideH, pageH)
        local body = math.max(need, L.headH + rows * L.rowH)
        if body > mostBody then body = math.max(need, L.headH + Win.LIST_MIN_ROWS * L.rowH, mostBody) end
        L.bodyH = body
        L.listH = body - L.headH
        L.width = L.listX + L.listW + pad
    else
        L.listW = L.pageW
        L.listX = L.pageX
        L.listHeadY = L.top + pageH + 2
        rows = Win.LIST_ROWS_UNDER
        local room = mostBody - pageH - 2 - L.headH
        if rows * L.rowH > room then rows = math.max(Win.LIST_MIN_ROWS, math.floor(room / L.rowH)) end
        L.listH = rows * L.rowH
        L.bodyH = math.max(sideH, pageH + 2 + L.headH + L.listH)
        L.width = L.pageX + L.pageW + pad
    end
    L.listY = L.listHeadY + L.headH
    L.statusY = L.top + L.bodyH + 6
    L.height = L.statusY + statusH
    L.x = math.max(0, math.floor((sw - L.width) / 2))
    L.y = math.max(0, math.floor((sh - L.height) / 2))
    return L
end

-- What the rows need: how many tabs, the fullest page, and the widest texts on this
-- font. Once per window build.
function Win.measure()
    local tm = getTextManager()
    local tabs, onPage, most, sideW, colW, headW = 0, 0, 0, 0, 0, 0
    for _, row in ipairs(Win.ROWS) do
        if row.head ~= nil then
            tabs = tabs + 1
            onPage = 0
            sideW = math.max(sideW, tm:MeasureStringX(UIFont.Small, row.tab))
            headW = math.max(headW, tm:MeasureStringX(UIFont.Small, row.head))
        else
            onPage = onPage + 1
            if onPage > most then most = onPage end
            colW = math.max(colW, tm:MeasureStringX(UIFont.Small, row[1]))
        end
    end
    colW = colW + 20
    -- a page is at least as wide as its longest heading
    local forHead = math.floor((headW - Win.GAP * (Win.COLS - 1)) / Win.COLS) + 1
    if forHead > colW then colW = forHead end
    return tabs, math.floor((most + Win.COLS - 1) / Win.COLS), sideW + 28, colW
end

-- Button colours. Tables made once, when this file loads; every button shares them.
Win.COLOR = {
    test = { r = 0.10, g = 0.24, b = 0.15, a = 0.9 },      -- answers PASS or FAIL itself
    testOver = { r = 0.18, g = 0.42, b = 0.26, a = 1 },
    plain = { r = 0.13, g = 0.13, b = 0.15, a = 0.9 },
    plainOver = { r = 0.30, g = 0.30, b = 0.34, a = 1 },
    border = { r = 1, g = 1, b = 1, a = 0.2 },
    tab = { r = 0, g = 0, b = 0, a = 0 },
    tabOn = { r = 0.20, g = 0.38, b = 0.60, a = 0.9 },
    tabOver = { r = 0.26, g = 0.46, b = 0.70, a = 1 },
    tabBorder = { r = 1, g = 1, b = 1, a = 0 },
    tabBorderOn = { r = 0.6, g = 0.8, b = 1, a = 0.7 },
    tabText = { r = 0.75, g = 0.75, b = 0.75, a = 1 },
    tabTextOn = { r = 1, g = 1, b = 1, a = 1 },
}

-- Is this button a test (green)? By its title.
function Win.isTest(title)
    return string.find(title, "test", 1, true) ~= nil or string.find(title, "check", 1, true) ~= nil
end

-- Show one page: its buttons, its heading, its tab lit. Once per tab click.
function Win:showTab(i)
    local C = Win.COLOR
    if self.tabButtons[i] == nil then i = 1 end
    self.tab = i
    for _, b in pairs(self.buttons) do b:setVisible(b.tab == i) end
    for j, t in ipairs(self.tabButtons) do
        local on = (j == i)
        t.backgroundColor = on and C.tabOn or C.tab
        t.borderColor = on and C.tabBorderOn or C.tabBorder
        t.textColor = on and C.tabTextOn or C.tabText
    end
    self.pageHead:setName(self.tabButtons[i].head)
end

function Win:onTab(button)
    self:stopPick()
    self:showTab(button.tabIndex)
end

function Win:createChildren()
    ISCollapsableWindow.createChildren(self)
    local C = Win.COLOR
    local fontH = getTextManager():getFontHeight(UIFont.Small)
    local tabs, pageRows, sideW, colW = Win.measure()
    local core = getCore()
    local L = Win.layout(core:getScreenWidth(), core:getScreenHeight(), fontH, self:titleBarHeight(), sideW, colW, tabs, pageRows)
    self.lay = L
    local single = HN.isSinglePlayer()
    local gap = Win.GAP

    -- the tab column, on its own dark strip
    local side = ISPanel:new(L.sideX, L.top, L.sideW, L.bodyH)
    side:initialise()
    side.backgroundColor = { r = 0, g = 0, b = 0, a = 0.35 }
    side.borderColor = { r = 1, g = 1, b = 1, a = 0.12 }
    self:addChild(side)
    self.side = side

    self.pageHead = ISLabel:new(L.pageX, L.top, fontH, "", 0.7, 0.85, 1, 1, UIFont.Small, true)
    self.pageHead:initialise()
    self:addChild(self.pageHead)

    self.buttons = {}
    self.tabButtons = {}
    local tab, n = 0, 0
    for _, row in ipairs(Win.ROWS) do
        if row.head ~= nil then
            tab = tab + 1
            n = 0
            local t = ISButton:new(4, 4 + (tab - 1) * (L.btnH + gap), L.sideW - 8, L.btnH, row.tab, self, Win.onTab)
            t.tabIndex = tab
            t.head = row.head
            t:initialise()
            t:instantiate()
            t.backgroundColorMouseOver = C.tabOver
            side:addChild(t)
            self.tabButtons[tab] = t
        else
            local col = HN.mod(n, Win.COLS)
            local line = math.floor(n / Win.COLS)
            n = n + 1
            local x = L.pageX + col * (L.colW + gap)
            local y = L.top + L.headH + line * (L.btnH + gap)
            local b = ISButton:new(x, y, L.colW, L.btnH, row[1], self, Win.onButton)
            b.internal = row[2]
            b.tab = tab
            b:initialise()
            b:instantiate()
            local test = Win.isTest(row[1])
            b.backgroundColor = test and C.test or C.plain
            b.backgroundColorMouseOver = test and C.testOver or C.plainOver
            b.borderColor = C.border
            self:addChild(b)
            if row.sp and not single then b:setEnable(false) end
            self.buttons[row[2]] = b
        end
    end

    -- the list: who the nearest survivor is and their skills, or the job timings
    self.skillHead = ISLabel:new(L.listX, L.listHeadY, fontH, "Skills", 0.7, 0.85, 1, 1, UIFont.Small, true)
    self.skillHead:initialise()
    self:addChild(self.skillHead)
    local list = ISScrollingListBox:new(L.listX, L.listY, L.listW, L.listH)
    list:initialise()
    list:instantiate()
    list:setFont(UIFont.Small, 2)
    list.drawBorder = true
    self:addChild(list)
    self.skillList = list

    self.status = ISLabel:new(Win.PAD, L.statusY, fontH, self.statusText or "", 1, 1, 0.6, 1, UIFont.Small, true)
    self.status:initialise()
    self:addChild(self.status)

    self:setWidth(L.width)
    self:setHeight(L.height)
    self:setX(L.x)
    self:setY(L.y)
    self:showTab(self.tab or 1)
end

function Win:close()
    self:stopPick()
    self:setVisible(false)
    self:removeFromUIManager()
end

function Win:new(x, y, character)
    local o = ISCollapsableWindow.new(self, x, y, 600, 400) -- sized to the screen in createChildren
    o.chr = character
    o.title = "Human Nature tests"
    o.moveWithMouse = true
    o:setResizable(false)
    o.statusText = "Press " .. Win.keyName() .. " to close. Change the key in Options, Mods"
    return o
end

function Win.keyName()
    return HN.tryOnce("win.keyName", function() return getKeyName(Win.key()) end) or "the key"
end

-- Open it, or close it if it is open. Built once per session (and again after the
-- screen size changes); it keeps its place and its tab.
function Win.toggle(playerObj)
    if not HN.debug then return end
    playerObj = playerObj or getSpecificPlayer(0)
    if playerObj == nil then return end
    local w = Win.instance
    if w ~= nil and w:getIsVisible() then
        w:close()
        return
    end
    if w == nil then
        w = Win:new(80, 120, playerObj)
        w:initialise()
        Win.instance = w
    end
    w.chr = playerObj
    w:addToUIManager()
    w:setVisible(true)
    w:bringToTop()
    if HN.isSinglePlayer() then HN.tryOnce("win.fillSkills", w.fillSkills, w, playerObj) end
end

-- Once per key press. One compare unless it is our key.
function Win.onKeyPressed(key)
    if key ~= Win.key() then return end
    HN.tryOnce("win.toggle", Win.toggle)
end

-- A new game or a reload: the old window belongs to the old session.
function Win.onGameStart()
    Win.instance = nil
end

-- The screen size changed (the game fires this only then): the window was measured
-- for the old screen, so put it away; the next key press builds one that fits.
function Win.onResolutionChange()
    local w = Win.instance
    if w == nil then return end
    Win.instance = nil
    HN.tryOnce("win.resize", function() if w:getIsVisible() then w:close() end end)
end

Events.OnKeyPressed.Add(Win.onKeyPressed)
Events.OnResolutionChange.Add(Win.onResolutionChange)
Events.OnGameStart.Add(Win.onGameStart)

return Win
