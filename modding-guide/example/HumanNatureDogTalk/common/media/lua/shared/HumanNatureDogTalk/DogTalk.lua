-- Human Nature: Dog Talk. An example of a module: a mod of its own that adds to Human Nature.
-- You can ask survivors about the dog they had. They remember it, and they tell each other.

local HN = HumanNature
if HN == nil or HN.Thread == nil or HN.Chat == nil then
    print("[DogTalk] Human Nature is not there: nothing added")
    return
end

local Thread, Chat, Store = HN.Thread, HN.Chat, HN.Store
local NAMES = { "Duke", "Lady", "Buster", "Pepper", "Max", "Ginger" }

-- 1. What this module knows about a person. It is kept in one table of our own on their record,
--    and the game saves it with them. Made the first time somebody asks.
local function dogOf(rec)
    if rec.dogTalk == nil then
        rec.dogTalk = {}
        if ZombRand(2) == 0 then rec.dogTalk.name = NAMES[ZombRand(#NAMES) + 1] end
    end
    return rec.dogTalk
end

-- 2. A fact: a yes or no that a conversation can ask about.
Thread.facts["dogtalk.had"] = function(c) return dogOf(c.rec).name ~= nil end

-- 3. A slot: a word that is put into a line in place of %1.
Thread.slots["dogtalkName"] = function(c) return dogOf(c.rec).name end

-- 4. The conversation. The words themselves are in Translate/EN/IG_UI.json.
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

-- 5. Survivors tell each other. find gives a number (how much it is on their mind) or nil.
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

print("[DogTalk] loaded v1.0.0, with Human Nature " .. HN.VERSION)
