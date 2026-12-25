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
