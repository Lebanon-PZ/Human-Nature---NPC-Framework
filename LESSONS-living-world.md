# Lessons: the living world

Written on the night branch `night/living-world` (2026-12-25) in its own file, so that six chats adding to the end of `LESSONS.md` at once don't trip over each other. To be folded into `LESSONS.md` when the branches are joined.

## W1. Roads: reading the game's map without loading it

**What we built.** `HN_Roads.lua`. Far-away people need roads to walk on. The game keeps a list of zones for the whole map from the moment a world starts: roads are zones of type "Nav", towns are "TownZone". We cut the map into squares of 16 tiles and note for each: road, town or water. Then we look for the cheapest way over the squares.

**The idea: a cache.** A cache is a table where you keep an answer so you never have to work it out twice. Reading the zones of a piece of map costs a game call and a loop, so we do it the first time somebody asks and keep the result:

```lua
function Roads.cell(cx, cy)
    local k = cx * 4096 + cy
    local c = cells[k]
    if c ~= nil then return c end        -- asked before: hand back what we kept
    c = { road = {}, town = {}, water = {}, px = {}, py = {} }
    cells[k] = c                         -- keep it BEFORE the read ...
    HN.tryOnce("roads.read", read, c, cx, cy)
    return c
end
```

**Why it works.** The key `cx * 4096 + cy` turns two numbers into one, so the table needs no string made for every lookup (strings cost memory each time; numbers don't). And the cell goes into the table before it is read: if the game call fails, the empty cell stays, and the next ask does not try again and fail again. An empty cell just means "open country here", so people walk straight lines. Nothing breaks.

**The second idea: work in slices.** A long route looks at thousands of squares. Done in one go, the game would stutter. So the search is an object you can come back to: `Roads.plan(...)` starts it, `Roads.work(job, 300)` does 300 squares and says whether it is done. All it needs for that is to keep its lists in the job table and not in local variables.

**What went wrong.** The first version let a route leave the straight line by only 160 tiles. A test with a river and a bridge 200 tiles downstream failed: the person swam. Widened to 320 tiles, and the search was made greedier so the wider strip costs no more work.

**Try it yourself.** In `HN_Roads.lua`, change `Roads.COST.open` from 2.5 to 1. Roads now cost the same as fields, so everybody walks straight lines. Run `lua5.1 tests/test_livingworld.lua` and see which checks notice.
