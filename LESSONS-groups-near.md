# Lessons: groups near you

Kept apart from `LESSONS.md` so that joining the branches is easy. To be added to it, with numbers, when this is joined.

## They come to your door: wrapping a function

**What we built.** People from another group walk to your home, say what they want, and you answer. Far away they walk "on paper" (a position that moves by the clock). Near you they have a body and walk for real.

**The idea: wrap a function.** The far-away group code already decides that a group "has something in mind for you". It does that in one function, `Envoy.intend`. We did not change that function. We put a new one in its place that calls the old one first, and then does one more thing:

```lua
local intend = Envoy.intend                 -- keep the old one
Envoy.intend = function(gid, kind, side, data, now)
    local new = intend(gid, kind, side, data, now)      -- the old one does its work
    if new then HN.tryOnce("visit.plan", Visit.plan, gid, now) end   -- ours: somebody sets out
    return new                              -- and hand back what the old one said
end
```

**Why it works.** In Lua a function is a value like a number. `Envoy.intend` is just a field in a table, so you can read it, keep it in a `local`, and put another function there. Everybody who calls `Envoy.intend` afterwards gets the new one without knowing it. The old file stays as it was, which matters when six chats work on the mod in one night.

**One field says where somebody is in a trip.** A visitor has `rec.vis = { id = "v3" }` for as long as the visit lasts. The visit itself has `leg`: "in", "door", "loot" or "out". Everything else is worked out from those two. A body can be put away and built again (the game does that when you save, or walk off), so nothing that matters is kept on the body.

**What went wrong.**
- The talk about it did not load. The mod reads all its talk once, and leaves out any thread that asks about a fact nobody has defined yet. Our file loaded after that. Fix: when our file loads and sees that the talk was already read, it asks for it to be read again (`Thread.add`). Adding twice does no harm.
- A test stand-in had the wrong shape. `Commons.SHORT.food` is called with a table of what the group has, not with the group's id. Our stand-in compared it with an id, so it always said "not short". One check failed and showed it.
- Two old checks failed, and they were right to: we had changed what a hook means (it now answers "did anybody really go?"). The checks were updated to say the new rule, and one was added for the answer "no".
- Breaking the code on purpose 36 ways found six checks that did not look closely enough. Example: "an hour at the door" was never measured, so taking the wait out changed nothing in the checks. Now the minutes are counted.

- **Two readers who had not written it found 22 faults in code with 489 green checks.** The worst: the save keeps a count of how many visits there are, so that "are there any?" costs one compare. We wrote into the table directly and never told the count. After loading a save the count said "none" for the rest of the session, and no caller would ever have arrived. The fix is one line: use the store's own function to add and remove.

```lua
Store.markHouse("grpVisit", v.id, v)     -- adds it AND tells the count
-- not:  Store.houses("grpVisit")[v.id] = v   (adds it, and the count never hears)
```

- The second kind of fault: something counting before it was said. A demand was taken as refused when the callers had not even got to you (you were in a car, or the game was on fast-forward). Now it counts only once it has been said to your face, and if the talk is cut short they say it again.
- The third kind: one question asked two ways. "Who is the other side?" was sometimes your name and sometimes your household. When somebody moved in with you, your debts and truces were filed under a name nobody looked up any more. Now they move with you.

**The lesson in that.** Checks written by the one who wrote the code test what that one thought of. Somebody else thinks of other things: loading a save, a full backpack, a zombie walking in on a talk.

**Try it yourself.** In `HN_Visit.lua` change `Visit.UPS = 3` to `1`. That is how often a caller tries to speak to you before giving up. Run `lua5.1 tests/test_groups.lua` and read which check notices.

## Recruiting and groups joining: a rule that fires and a rule that works are two things

**What we built.** Groups that want more hands ask somebody in. A small group in trouble can ask to live with friends, or with you. You can ask them, too.

**The idea: add a motive, not a new rule.** Every survivor already weighs "would I live in this house?" (`House.weigh`). That function leaves a door open for other files: `House.more`. We put the group's pull through that door, so people join good groups and stay in them by the rule they always used:

```lua
local more = House.more
House.more = function(rec, id)
    local v = more ~= nil and (more(rec, id) or 0) or 0   -- whoever was there before us
    local gid = groupOf(id)                                 -- which group is this household?
    if gid == nil then return v end
    return v + Recruit.pull(rec, gid, Group.now())          -- fed and many: plus points
end
```

**Why it works.** One number, one place where it is decided. Asking somebody in, and deciding whether to stay, both go through it.

**What went wrong.**
- **It fired, and never worked.** A reader ran a long made-up world: 253 times a group walked over to ask "may we live with you?", and 253 times the answer was no. The askers went when they liked the others a little. The hosts said yes only when they liked the askers a lot. Each rule passed its own check. Nobody had checked the two against each other. Now a group only asks people it is sure of, and the hosts' line is lower.
- **A push with nowhere to go.** A hungry house pushed people out. Alone they ate no better, so more of them died. The push is gone: hunger does not make anybody leave. A fed house still pulls.
- **Two scales mixed.** "How much do they want hands" runs from about minus one to plus one. The blurred line it was put against is in points, and blurs by four. So the answer was mostly chance. Now it is turned into points first.
- **Things that vanished.** When people moved house, what they had put by at the old one was lost. Now it goes with them, and when some stay behind, those who go take their share.

**The lesson.** Count how often a thing ends well, not only whether it can. A check that says "they ask" is not a check that says "it works".

**Try it yourself.** Run `DBG=1 lua5.1 tests/test_groups.lua 2>&1 | grep -A3 MONTH`. It prints what thirty made-up days brought: how many set out for what, and how it went.

## Who leads, and your second: one question, asked in one place

**What we built.** A survivor can lead a group, also one you live in. Your own people stay yours while you live. You name a second, or your people settle on one. When you are out, the second answers the door and tells you over the radio. When you die, the second leads.

**The idea: a hook, so one file can change the answer everywhere.** Many files ask "who speaks for this group?" (`Group.voice`). We did not touch those files. `HN_Group` got one empty slot, and `HN_Lead` puts its own function in it:

```lua
-- in HN_Group.lua
Group.leadHook = nil
function Group.voice(gid, now)
    if Group.leadHook ~= nil then
        local who = Group.leadHook(gid, now or Group.now())
        if who ~= nil then return who end      -- somebody leads: that is the voice
    end
    ...                                        -- nobody in particular: as before
end

-- in HN_Lead.lua
Group.leadHook = Lead.of
```

**Why it works.** A function is a value in Lua, like a number. A table field can hold one, and whoever loads later can fill it. `Lead.of` gives `nil` for a group with no player and no lead left to anybody, so far-away groups behave exactly as they did.

**What went wrong.**
- **Two meanings in one question.** "Is this group yours?" was asked for two reasons: "do they come to your door in person?" and "do they stop deciding for themselves?". With a survivor leading a house you live in, the answers differ. The second reason got its own question, `Group.youLead`.
- **A reason filed under the wrong name.** When the second gave food, the thanks were written down with the second as the one of theirs who saw it. The second is not one of theirs, so the group never counted it. A check on the reason itself found it.
- **Lines too long for the screen.** The first radio lines were up to 100 letters. The talk tool allows 75 and refused all of them. Short lines are also easier to understand over a radio.
- **A check that could not fail.** Seven of 45 break-it runs passed with the mistake in. One example: "a kind second gives" was only ever checked with a second who was kind and also liked the callers, so taking kindness out changed nothing. Now each is checked by itself.

**The lesson.** When one question starts getting two different answers, it was two questions all along. Split it before adding rules.

**Try it yourself.** In `HN_Lead.lua` change `Lead.GIVE = { like = 1, kind = 0.3, base = -6 }` to `base = 6`. Run `lua5.1 tests/test_groups.lua` and read which checks notice that every second now gives food away.

## Group ethics, and what two readers found: test the whole road, not each stone

**What we built.** A group has ways. The first one: who decides. Proud, ambitious people want the leader to decide. Loyal, kind people want a say. A group's way is its people's leaning, weighed by who is listened to. In your own group you set it by what you do: naming a second is deciding alone; telling them to settle it is giving them a say. People who lean the other way think a little less of you.

**The idea: keep what is yours with you, not with the group.** A group here is not a fixed thing. It is read off who lives and travels with whom, every hour. Two groups become one when two people pair up, and two again when they part. So "your second" and "your word" are saved under your own key:

```lua
function Lead.mine(key)
    local t = Store.houses("grpLead")     -- one saved table, by player
    if t[key] == nil then t[key] = {} end
    return t[key]                          -- { lt = your second, ways = what you said }
end
```

**Why it works.** A table saved under a name that never changes cannot be lost when the thing around it is rebuilt. The first version kept the second on the group, and a reader showed it vanish when one of your people went for a walk with somebody of another house.

**What went wrong (sixteen faults from two readers; these taught the most).**
- **A yes was spoken as a no.** The talk engine picks the words of a step first and runs the step's effect after. Our step did the asking and chose "yes" or "no" in one go, so it always chose from before the asking. The desk checks called the two pieces one by one and never the talk itself. Now the asking is on the line you pick, and the answer is the next step. The check runs the real talk.
- **"Heard on the radio" was our guess.** We said you heard a report when your set was on, on the channel and in reach. The game also asks: is the volume up, is it near the edge of reach (static), is the weather bad. Now nothing counts as heard until the game's own event says your set gave the words out, whole.
- **Paid, and back in two days.** The callers kept their plan in mind after the second answered, and came again. An answer now clears it, as your own answer always did.
- **Your death handed your truces to your next character.** A helper that moves agreements when you change sides ran on your death too. Now what stood between the house and others stays with the house.

**The lesson.** Pieces that each pass can still fail together. Run the real thing end to end at least once: the real talk, the game's own event.

**Try it yourself.** In `HN_Ways.lua` change `Ways.MIND = 4` to `40`. Run `lua5.1 tests/test_groups.lua` and read which checks notice that nobody minds anything you decide any more.
