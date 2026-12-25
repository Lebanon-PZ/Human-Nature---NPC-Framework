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
