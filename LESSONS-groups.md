# Lessons from the groups work (night of 2026-12-25)

These belong at the end of `LESSONS.md`, in this order. They are kept apart here because several chats worked that night and each would have added to the end of the same file. Numbers are left as G1, G2 ... for whoever joins them up.

## G1. A group nobody made (groups)

**What we built.** Survivors who live or travel together now count as a group, and the group remembers what other people did to its members, and why. Nobody is put in a group. Once a game hour the mod looks at who lives with whom and who walks with whom, and reads the groups off that.

**How do you find "everybody who is linked to everybody"?** Ann lives with Ben. Cara walks with Ben. So all three are one group, though Ann and Cara have nothing to do with each other. The trick is very old and very short: every person starts by pointing at themselves, and linking two people makes one point at the other.

```lua
local function find(x)
    if parent[x] == nil then parent[x] = x end
    while parent[x] ~= x do
        parent[x] = parent[parent[x]]
        x = parent[x]
    end
    return x
end
local function link(a, b)
    local ra, rb = find(a), find(b)
    if ra ~= rb then parent[ra] = rb end
end
```

`find` follows the pointing until it reaches somebody who points at themselves: that one stands for the whole group. Two people are in the same group when `find` gives the same answer for both. A house is put in the same table under a name of its own (`"H:" .. id`), so "lives in this house" is just one more link.

**Wrapping instead of changing.** The group has to hear about every blow, theft and gift. Those all end up in one place already, `Grudge.add`. So `HN_Group.lua` keeps the old function, puts its own in its place, and calls the old one first:

```lua
local add = Grudge.add
Grudge.add = function(rec, who, harm, now, how)
    local out = add(rec, who, harm, now, how)
    -- ... and now the group hears of it too
    return out
end
```

Not one line of `HN_Grudge.lua` changed. That matters when several people work on the same mod on the same night.

**What went wrong.**
- When a group broke up, what it had done was meant to be held against each of its people from then on. It was not. The code asked "is that group gone?" by looking in the list of groups, and the group was only taken off that list three lines later. A check found it. When you ask "is it gone?", make sure you ask after it has gone, or keep your own note of what is going.
- A gun and a sewing needle both had a field called `mt`: the gun's magazine, the needle's thread. So a pistol counted as something to treat wounds with. Short names are quick to type and easy to use twice.

**Try it.** In `HN_Group.lua`, set `Group.NEAR = 0` and run `lua5.1 tests/test_groups.lua`: nobody ever tells the others anything, and the check "back among them, it is told" fails.

## G2. One list for the house (groups)

**What we built.** A group has stores: one list of real things that its members put into and take out of. Hungry at home, somebody takes a meal out. Home with more than they need, they put the rest by. The base builder can ask the list "how many planks?" and say "we need six".

**The same thing in two places.** Far away the stores are a list in the save. When you walk up, the list becomes real things in a real cupboard. After that, what is true: the list or the cupboard? Both would be wrong sooner or later, because you can open that cupboard and take a plank. So the rule is: near you, the cupboard is the truth, and the group only knows **what one of them last saw in it**.

```lua
local count = Larder.count
Larder.count = function(rec, obj)
    count(rec, obj)
    -- one of them stands at the cupboard: they see the rest of it too
    if g ~= nil and Larder.mine(rec, obj) then Commons.look(g, obj) end
end
```

Take a plank out while nobody is looking, and they still think it is there. The next one who opens the cupboard knows better. That is not a bug to fix: it is how it is for people too.

**Never "enough".** How short is a group of food? Not "under three days: short". That would make every group do the same thing at the same number.

```lua
food = function(h) return math.exp(-(h.food / h.heads / Pack.FOOD_DAY) / Commons.DAYS) + ... end
```

`math.exp(-x)` is 1 at nothing and gets smaller and smaller without ever reaching 0. With no food the answer is 1. With three days a head it is about a third. With nine days, about a twentieth. More always helps a little less, and it never switches off.

**What went wrong.**
- A check passed that should not have. It took all but one thing out of the stores and then looked whether a hungry member got "one thing, because food is tight". With one thing there, they would have got one thing anyway. I only saw it because I broke the rule on purpose and the check stayed green. A check you have never seen fail has not told you anything yet.

**Try it.** In `HN_Commons.lua`, set `Commons.PRICE = 0` and run the checks: somebody from a starving house now sells you their bread as cheaply as somebody who lives alone.

## G4. An errand is a note in the save, not a walk (groups)

**What we built.** Groups deal with each other. A hungry household sends two people to ask friends for food. What they are given is a debt, due in a week. A group whose member was robbed sends somebody to say "stay away". Promises are kept or broken, and a truce can be made and broken. Every one of these is carried by real people who are away from home while it lasts.

**How does somebody walk for an hour when nobody is there to see it?** They do not. Far away nothing moves. An errand is one small table in the save:

```lua
local t = { id = nextId("t"), k = kind, from = gid, to = to, who = {}, at = now, arrive = now + walk, stage = "out", ... }
```

`arrive` is just a time: now, plus how long the walk would take. Once a game hour the mod looks at every errand and asks "is it that time yet?". If yes, the people are put at the other house, the talking happens in one go, and the errand is turned round: `stage = "back"`, with a new time. An hour or two later they are put back home. In between, each of them carries a mark (`rec.pp`) that tells the rest of the mod "this one is out, leave them alone".

So a walk of an hour costs one compare an hour. That is why a hundred people can be travelling on a weak PC.

**One list of rules, tried in order.** What does a group do today? Pay a debt, warn somebody, ask for food, bring a gift. They are tried in that order and the first one that fits is the day's one thing:

```lua
Envoy.thinkers = { Envoy.think }
for i = 1, #Envoy.thinkers do
    local did = Envoy.thinkers[i](gid, g, now)
    if did ~= nil then return end
end
```

A list of functions is a list like any other. Later files put their own function in it: war goes in front, trade at the back. Nobody has to edit this file to add a new kind of thing a group can do.

**What went wrong.**
- My first checks all failed at once: nobody ever arrived. The two test houses were 300 tiles apart, which is an hour and a half of walking, and the check looked after one hour. The code was right and the test was wrong. When everything fails together, suspect the set-up before the code.
- I wanted to change `40000, 40300` into `40000, 40100` in twenty places with one search pattern, and nothing changed. In the pattern, `\1300` did not mean "the first match, then 300": the tool read the digits together as something else. It said nothing; I only saw it because the same checks failed again. After a search-and-replace, look at what it did.
- Two checks could not fail. "Badly hurt people stay home" passed with that rule taken out, because another rule (hurt people are less willing) happened to keep the same two at home. I made them very brave, and then only the real rule could keep them in.

**Try it.** In `HN_Envoy.lua`, set `Envoy.DOUBLE = 1` and run `lua5.1 tests/test_groups.lua`: doing the same thing again after a warning is no worse than the first time, and the check for it fails.

## G5. A price nobody wrote down (groups)

**What we built.** Groups trade. A household with too many apples and no bandages sends two people, apples in their packs, to a house that has bandages. There is no money and no price list anywhere in the mod.

**So where does the price come from?** From one small function that answers: what is this thing worth to this group, right now?

```lua
v = Commons.amount(e, kind, now) * (Barter.UNIT[kind] or 0.1) * (Barter.LEAST + Commons.short(gid, kind, now))
```

How much of it there is, times how short they are of that kind. An apple is worth a lot to hungry people and next to nothing to people with a full cellar. Then the swap is a loop: the hosts put one thing after another on the table **as long as it is still worth it to them**, and then the callers look at the pile and say yes or no.

```lua
if (lossB + cost) * (1 + edgeB) <= gainB then ... get[#get + 1] = stock[i] end
```

In the checks, a hungry house gave six bandages for eight apples. A house full of food gave one bandage for three. Nobody typed "a bandage costs three apples": it came out of the two houses' needs. That is what Joe asked for on 2026-12-24: prices that follow what people need.

**Each one more counts for less.** The first bandage you get is worth more to you than the sixth. `Barter.NEXT ^ (i - 1)` does that: 1, then 0.85, then 0.72 ... The `^` is "to the power of". Without it, somebody would swap everything they own for one kind of thing.

**What went wrong.**
- The first check said a group with apples wanted "food" and looked for bandages. It wanted weapons, and water even more: my made-up people had neither. The code was right again. In a test, everything you did not set up is still there, being zero, and zero water is a very loud need.
- I had written a check "a full house will not swap bandages for apples". It failed, and it was the check that was wrong: of course they will, for more apples. I had expected a wall where there is a slope. The check now says "they want a good many more", which is the thing worth checking.

**Try it.** In `HN_Barter.lua`, set `Barter.NEXT = 1` and `Barter.DEAR = 1` and run `lua5.1 tests/test_groups.lua`: look at the line with "apples into their stores" to see how the swap changes when the sixth bandage is worth as much as the first.

## G6. A fight with nobody watching (groups)

**What we built.** Groups can come to blows. Always in the same order: a warning, a demand at the door, and only after a refusal a raid. Each member decides for themselves whether to go. Far away the fight is worked out, with real wounds, and afterwards the losers come back for more, ask for a truce, or pack up and leave. Every wound and every lost fight is added up, so in the end people are tired of it.

**How do you work out a fight nobody sees?** In rounds. Each round, add up each side's strength and give each side some luck:

```lua
local function power(s)
    local v = 0
    for i = 1, #s.all do if not s.all[i].out then v = v + Group.might(s.all[i].r) * s.all[i].f end end
    return v * (1 + (roll() * 2 - 1) * War.LUCK)
end
```

`roll()` is a number from 0 to 1. Times two, less one, it runs from -1 to 1. Times `War.LUCK` (0.4) it is "up to 40 in 100 more or less". Whoever has less that round has somebody wounded, by the same wound rules as a survivor standing next to you. Two wounds and you are out of it. A third of a side out: that side breaks.

In the checks, people with bare hands fought people with knives sixty times and won eighteen. That was Joe's rule in his earlier mod: real upsets for the smaller side, not "stronger wins".

**Nobody decides for the group.** `War.wouldGo` is asked of each person: their own anger, hunger, nerve and loyalty, against their fear and what the quarrel has cost. If nobody says yes, nobody goes, and that evening counts as one more thing the quarrel has cost. There is no line of code that says "the group attacks".

**What went wrong.** The best find of the night, and I did not go looking for it.
- A check about frightened people kept passing when I took the fear out of the code. So I printed one person's numbers: what they held against the others was about nothing, and their fear was 343. The cause was two rules I had written hours earlier. A group keeps at most sixteen reasons about a side and drops the lightest. And every fright was written down as a reason of its own. Eighteen frights at 36 each pushed out six beatings at 24 each. The group remembered being scared and forgot what for.
- Two fixes. A fright is now kept **with** the thing that caused it, not next to it. And fear does not add up like deeds do: the worst fright counts whole, the rest a quarter.
- The lesson is about the breaking-on-purpose check. It did not find a bug in the line I broke. It found one somewhere else, because a number that should have mattered did not.
- Three people with axes lost to three people with knives. I thought that was a bug too. It was the rule "those who fight for their own house count for more" doing its job. Before you fix a surprising result, work it out by hand once.

**Try it.** In `HN_War.lua`, set `War.HOME = 1` and run `lua5.1 tests/test_groups.lua`: the check "those who fight for their own house hold it" fails, because now nobody has a reason to stay behind their own door.

## G7. Somebody else reads it (groups)

**What we built.** A Groups self-test for the game, a made-up month of six households, and then two helpers who had not written any of it read the code and looked only for faults a player would meet. They found eighteen. Every one is fixed and has a check of its own now.

**Why did 300 green checks miss eighteen faults?** Because I wrote the checks, and I only checked what I had thought of. Three of theirs show the kinds:

- **"The part that keeps the house keeps the stores."** I wrote that in the plan and then wrote code that gave the group to whichever set of people came first in a sorted list. Two people moved out, had lower numbers than the two who stayed, and took the group and its whole larder with them. My check had three stay and one leave, so the bigger half won, and it looked right. The rule is now what the plan says: the house first.

```lua
for _, c in ipairs(order) do
    for _, hid in ipairs(c.hh) do
        local gid = byHouse[hid]
        if gid ~= nil and not claimed[gid] and (c.gid == nil or older(gid, c.gid)) then c.gid = gid end
    end
end
```

- **A debt "paid" with empty hands, every day, for ever.** A group counted its food (pockets, cupboard, list), found it had enough, and sent somebody to pay. But only what is on the list can be carried far away, and the list was empty. So he walked over with nothing, the debt stayed, and the next day he went again. And because paying is the first thing a group thinks about, it never did anything else. One question asked in two places with two different answers: "do we have it?" and "can we carry it?".

- **Things aimed at you happened only in their heads.** A group that meant to warn you counted you as warned at once, and what you did afterwards counted double, though nobody had said a word to you. Then it "demanded", then it was "refused", all by itself. Now nothing counts until one of them has said it to your face (`Envoy.told`), and a no is only a no when you gave it (`Envoy.refused`).

**The made-up month.** Before the helpers, one long run showed something no single check could: hungry groups walking to equally hungry neighbours, being turned away, and resenting it, over and over. Each step was right. The whole was silly. Now a group that hears "we have none to spare" does not hold it against anybody, remembers it, and stays home that week.

**What to take from it.**
- A check proves the case you thought of. Somebody else thinks of other cases. Do both.
- When a rule is in the plan in one sentence, write that sentence as a check, word for word, before the code.
- Ask the reader for proof. Every one of the eighteen came with "this situation, this line, this is what the player ends up with". That is why none of them was an argument.

**Try it.** In `HN_Group.lua`, in `Group.sync`, change `if n * 2 > (olds[gid] or 0)` to `if n > 0` and run `lua5.1 tests/test_groups.lua`: one of a pair moves in with you, and your group suddenly has the pair's things.
