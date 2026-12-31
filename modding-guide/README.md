# Making modules for Human Nature

A module adds something to Human Nature. You keep your own files, and the mod itself stays as it is.

"Module" means two things here. Pick yours:

| | A building | A mod of your own |
|---|---|---|
| What it is | Something you built in the game, saved so it can be placed again | A small mod that adds talk, names, habits, screens and so on |
| Do you write code? | No | A little (Lua) |
| How | [The Building Copy Tool](../building-copy-tool/README.md) | This page |

Before you share anything, read **[what the licence lets you do](LICENCE-GUIDE.md)**. It is one page.

Do you want an AI to help you? Give it **[AI-GUIDE.md](AI-GUIDE.md) and nothing else of the mod**: not this page, not the example, not our code. The licence allows that one file, only for making a module.

---

## Your first module: ask survivors about their dog

You will be able to ask a survivor "Did you have a dog, before all this?" Some did, some didn't. They remember their answer, it is saved, and they tell each other about it.

The finished module is in [example/HumanNatureDogTalk](example/HumanNatureDogTalk). You may copy that folder and change it, to start a module of your own. Then give it its own name, `id`, folder names and keys.

**You need:** Project Zomboid 42.23 or newer, Human Nature installed, and a plain text editor (Notepad will do).

### Step 1: the folders

In `C:\Users\<you>\Zomboid\mods`, make this:

```
HumanNatureDogTalk
├── 42
│   └── mod.info
└── common
    └── media
        └── lua
            └── shared
                ├── HumanNatureDogTalk
                │   └── DogTalk.lua
                └── Translate
                    └── EN
                        └── IG_UI.json
```

Keep your Lua files in a folder with your module's own name. A file with the same path and name as one of ours would replace ours.

### Step 2: say what it is

`42/mod.info`:

```
name=Human Nature: Dog Talk
id=HumanNatureDogTalk
author=Your name here
description=An unofficial module for Human Nature. Ask survivors about the dog they had. Not made or supported by the makers of Human Nature.
modversion=1.0.0
versionMin=42.23.0
require=\HumanNature
```

- `name` has to begin with `Human Nature: `. That is a rule of the licence.
- `id` is yours alone. No spaces.
- `require=\HumanNature` (with the backslash) makes the game load Human Nature first. Don't leave it out.

### Step 3: see it load

Put this into `DogTalk.lua`:

```lua
-- Human Nature: Dog Talk. An example of a module: a mod of its own that adds to Human Nature.
-- You can ask survivors about the dog they had. They remember it, and they tell each other.

local HN = HumanNature
if HN == nil or HN.Thread == nil or HN.Chat == nil then
    print("[DogTalk] Human Nature is not there: nothing added")
    return
end

local Thread, Chat, Store = HN.Thread, HN.Chat, HN.Store
local NAMES = { "Duke", "Lady", "Buster", "Pepper", "Max", "Ginger" }
```

And this as the very last line. Everything from the next steps goes above it:

```lua
print("[DogTalk] loaded v1.0.0, with Human Nature " .. HN.VERSION)
```

Start the game, switch on both mods, and start a **new** Sandbox game. Then open `C:\Users\<you>\Zomboid\console.txt` and search for `DogTalk`. If you see "loaded", it works.

### Step 4: what they remember

Every survivor has a **record**: a table with all that is known about them, saved with the game. Put what is yours into **one table under your module's name**.

```lua
local function dogOf(rec)
    if rec.dogTalk == nil then
        rec.dogTalk = {}
        if ZombRand(2) == 0 then rec.dogTalk.name = NAMES[ZombRand(#NAMES) + 1] end
    end
    return rec.dogTalk
end
```

One in two had a dog. Only text, numbers, true/false and tables of those can be saved.

### Step 5: the conversation

A conversation asks **facts** (yes or no) and fills in **slots** (a word in a line):

```lua
Thread.facts["dogtalk.had"] = function(c) return dogOf(c.rec).name ~= nil end
```

```lua
Thread.slots["dogtalkName"] = function(c) return dogOf(c.rec).name end
```

`c.rec` is the survivor you are talking to. Now the conversation itself:

```lua
Thread.add({
    count = { -- how many ways there are to say each thing ("any": in any voice). Two at least.
        ["dogtalk.had"] = { any = 2 },
        ["dogtalk.never"] = { any = 2 },
        ["dogtalk.thanks"] = { any = 2 },
        ["dogtalk.tell"] = { any = 2 },
        ["dogtalk.answer"] = { any = 2 },
    },
    slots = { -- the lines that have a %1 in them, and which slot fills it
        IGUI_HNT_dogtalk_had_any_1 = { "dogtalkName" },
        IGUI_HNT_dogtalk_had_any_2 = { "dogtalkName" },
        IGUI_HNT_dogtalk_tell_any_1 = { "dogtalkName" },
        IGUI_HNT_dogtalk_tell_any_2 = { "dogtalkName" },
    },
    threads = {
        ["dogtalk.dog"] = {
            id = "dogtalk.dog",
            ask = "IGUI_HNT_you_dogtalk_dog",     -- what you say to begin it
            when = { { "-dead.near" } },          -- only with no zombie about ("-" means not)
            press = { { v = 20 } },               -- how far up the list it stands
            again = 4320,                         -- not again for so many game minutes (3 days)
            start = "start",
            steps = {
                start = {
                    they = { { t = "dogtalk.had", cond = { { "dogtalk.had" } } }, { t = "dogtalk.never" } },
                    picks = {
                        { key = "IGUI_HNT_you_dogtalk_dog_start_1", to = "thanks", does = { { "kind" } } },
                        { key = "IGUI_HNT_you_dogtalk_dog_start_2", to = "thanks" },
                    },
                },
                thanks = { they = { { t = "dogtalk.thanks" } } },
            },
        },
    },
})
```

How to read it:

- **they**: what the survivor says. The first line whose fact is true is taken, so the last one must have no `cond`.
- **picks**: what you can answer, and which step it leads to.
- **does**: what your answer does. `kind` is one of ours: it counts as a kind word.
- A step with no picks ends the conversation.

### Step 6: the words

All words go into `IG_UI.json`, so that they can be translated:

```json
{
  "IGUI_HNT_you_dogtalk_dog": "Did you have a dog, before all this?",
  "IGUI_HNT_you_dogtalk_dog_start_1": "Thank you for telling me.",
  "IGUI_HNT_you_dogtalk_dog_start_2": "I was only wondering.",
  "IGUI_HNT_dogtalk_had_any_1": "I did. %1. Slept on my feet every night.",
  "IGUI_HNT_dogtalk_had_any_2": "%1. Best company I ever had.",
  "IGUI_HNT_dogtalk_never_any_1": "No. I always meant to get one.",
  "IGUI_HNT_dogtalk_never_any_2": "Never had the room for one.",
  "IGUI_HNT_dogtalk_thanks_any_1": "It's good to talk about something else.",
  "IGUI_HNT_dogtalk_thanks_any_2": "Nobody has asked me that in a long time.",
  "IGUI_HNT_dogtalk_tell_any_1": "I keep thinking of my dog. %1.",
  "IGUI_HNT_dogtalk_tell_any_2": "I had a dog, you know. %1.",
  "IGUI_HNT_dogtalk_answer_any_1": "I'd give a lot to hear one bark.",
  "IGUI_HNT_dogtalk_answer_any_2": "You must miss that."
}
```

The key of a survivor's line is always `IGUI_HNT_` + the thing said, with `_` for the dot + `_any_` + its number. So `dogtalk.had`, second way, is `IGUI_HNT_dogtalk_had_any_2`. Keep a line under 75 letters, with the name filled in, or it won't fit the bubble.

### Step 7: they tell each other

Survivors who stand together talk by themselves. This gives them your subject:

```lua
Chat.topics[#Chat.topics + 1] = {
    name = "dogtalk", key = "dogtalk.tell", re = "dogtalk.answer",
    find = function(p) -- p.ra: who speaks, p.rb: who listens (their records), p.a and p.b: their ids
        local dog = dogOf(p.ra)
        if dog.name == nil or (dog.told ~= nil and dog.told[p.b]) then return nil end
        return 14, dog
    end,
    slots = function(p, dog) return { dogtalkName = dog.name } end,
    news = function(p, dog)
        dog.told = dog.told or {}
        dog.told[p.b] = true
        return true
    end,
}
```

`find` says how much it is on their mind: `nil` for not at all, about 10 for small talk, 40 for danger near by.

### Step 8: try it

1. Start the game with `-debug` (Steam: right-click the game, Properties, Launch Options). Start a new Sandbox game with both mods.
2. Press **K** for Human Nature's test window, and make a survivor with its spawn button.
3. Stand in front of them and press **T**. Your question is in the list, or behind "Something else...".

After you change a file, leave to the main menu and load the game again.

---

## What else you can add

All of these were tried from a separate mod. How each is written is in [AI-GUIDE.md](AI-GUIDE.md), which people can read as well.

| You want | Easy? |
|---|---|
| More names for survivors | One line |
| Say what an item is worth when they trade | One line |
| A building that comes with your mod | One line, and its text from the copy tool |
| New conversations, or new subjects among survivors | As above |
| A new subject on the radio, or a new kind of news | A little more |
| Something survivors do by themselves | More: you write each step they take |
| Make them warier or easier with you | A little. Keep what was there before |
| A tab in the base screen, a panel beside the talk, a new look for the windows | More |

**What does not work:** a new *voice* (a way of speaking, like "terse" or "warm"). Most of our lines are written for our eight voices only, so a survivor with a new one would show codes instead of words.

## Good manners

- **Go easy on slow computers.** Do nothing every frame. If something has to be looked at again and again, once a second is plenty.
- **Keep what was there.** Some of our hooks hold one function only. If you put yours there, call the old one too, or you switch off a part of the mod. The AI guide shows how.
- **Think of saved games.** People may take your module out again. Keep your things in your own table, and nothing breaks.
- **Don't change our numbers or functions** when there is a hook for it. Those change from version to version.

## When something is wrong

| What you see | What it is |
|---|---|
| No `[DogTalk]` line in console.txt | The mod isn't switched on, or the folders are not as in step 1 |
| "Human Nature is not there" | `require=\HumanNature` is missing from mod.info |
| `talk: ...` lines in console.txt | Something in your conversation doesn't fit together. The line says what. That conversation is left out |
| Codes like `IGUI_HNT_...` instead of words | That key is missing from `IG_UI.json`, or a comma is missing in it |
| "... failed, disabled for this session" | Your function had an error. It is switched off until the game is loaded again; the line says why |
| It worked, and after an update it doesn't | We may have changed something. Look in the AI guide of the new version |

Next: [what the licence lets you do, and the checklist for your page](LICENCE-GUIDE.md).
