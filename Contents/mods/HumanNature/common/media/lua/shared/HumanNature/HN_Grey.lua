-- HN_Grey.lua (v0.2.39, Joe, Dec 22: "i'm seeing a lot of black and white, and no grey,
-- when it comes to checks ... a situation should never be clear cut").
--
-- Nearly every choice a survivor makes comes down to "is this number past that line":
-- is the zombie within 5 tiles, is the fight worth more than it costs, is a shove
-- likelier to floor it than the bat. With the line in one fixed place, everybody does
-- exactly the same thing at exactly the same number, every time.
--
-- Here the LINE is blurred, not the answer. For each kind of choice each person has a
-- line of their own, somewhere within the grey either side of the number in the code:
--   * half of where it sits is the person: the same way every time (this one always
--     leaves a little early, that one always hangs on);
--   * half is the moment: it moves to a new place every Grey.PERIOD_MS or so of game
--     time (today they feel bolder than yesterday).
-- Well outside the grey the answer is what it always was. Inside it, it depends on who
-- is asked and when.
--
-- Why the line and not a coin: a coin thrown every second would have a survivor at the
-- edge leave, stay, leave, stay. A line that sits still for a while is crossed once as
-- the situation moves, so they make up their mind and keep to it; and later, or for
-- the next person, it sits somewhere else.
--
--   Grey.line(rec, st, key, width, now) -> where their line sits now, from -width to
--                                          +width (most people near 0, the ends rare)
--   Grey.over(rec, st, key, x, width, now) -> is x past it (x = how far past the plain
--                                          line the situation is; over 0 was "yes")
--   Grey.under(rec, st, key, x, width, now) -> is x short of it (under 0 was "no")
--   Grey.close(x, width) -> was it a close call (x inside the grey)? For the console.
--   Grey.once(rec, st, key, width, n) -> the same, for a choice made once and acted on
--                                          at once (this blow, this step): the moment is
--                                          the n-th such choice, not the time. One seeded
--                                          roll (a short string) per call.
--   Grey.own(rec, st, key) -> only the person's half, -1 to 1: a habit that never
--                                          changes (which side they step to).
--
-- key names the kind of choice ("flee.leave", "fight.stand"). width is in the units of
-- that comparison (tiles, zombies, points), a named number next to the line it blurs.
--
-- Call rate: on demand, inside checks that already run (once or four times a second
-- per survivor in a fight or leaving). Per ask: two table reads, one division, a
-- compare. A new place for a line costs two seeded rolls (two short strings), at most
-- once per kind of choice per person per Grey.PERIOD_MS, and only for choices that are
-- really being asked. Nothing runs on a timer.
--
-- Kept for the session (st.grey). Nothing is saved: the person's half comes from their
-- id, so it is the same after a reload.

local HN = require "HumanNature/HN_Core"
local Dice = require "HumanNature/HN_Dice"

local Grey = {}
HN.Grey = Grey

Grey.PERIOD_MS = 40000 -- a line stays where it is for this long (game time), then moves
Grey.OWN = 0.5         -- the share of the blur that is the person; the rest is the moment
-- true: every line sits exactly on its number. For checks that are about the numbers
-- themselves (the harness's older tests). Never set in play.
Grey.exact = false
-- Set by HN_Runtime: fn() -> true while a one-press test is running. Those tests give
-- PASS or FAIL against the numbers in the code, so while one runs every line sits on its
-- number. One call per ask; nil: never.
Grey.testHook = nil

-- How wide this person's grey is for this kind of choice. The hook for traits (a steady
-- person: narrower; a nervous one: wider).
function Grey.width(rec, key, width)
    return width
end

-- What is kept per person and kind of choice (made the first time it is asked for).
local function entry(rec, st, key)
    local g = st.grey
    if g == nil then
        g = {}
        st.grey = g
    end
    local e = g[key]
    if e == nil then
        -- their own lean, and when their moments change (so not everybody's do at once)
        e = { own = 2 * Dice.for01(rec, key, "own") - 1,
              off = math.floor(Dice.for01(rec, key, "when") * Grey.PERIOD_MS), n = nil, u = 0 }
        g[key] = e
    end
    return e
end

-- (v0.2.40) For a choice made once and acted on at once: where their line sits for the
-- n-th such choice. Nothing to hold still, so each one is its own moment.
function Grey.once(rec, st, key, width, n)
    if Grey.exact or width == nil or width == 0 then return 0 end
    if Grey.testHook ~= nil and Grey.testHook() == true then return 0 end
    local e = entry(rec, st, key)
    return (Grey.OWN * e.own + (1 - Grey.OWN) * (2 * Dice.for01(rec, key, "#" .. tostring(n)) - 1)) * Grey.width(rec, key, width)
end

-- (v0.2.40) Only the person's half: a habit, the same for life. -1 to 1.
function Grey.own(rec, st, key)
    if Grey.exact then return 0 end
    if Grey.testHook ~= nil and Grey.testHook() == true then return 0 end
    return entry(rec, st, key).own
end

-- Where this person's line for this kind of choice sits now: -width to +width.
function Grey.line(rec, st, key, width, now)
    if Grey.exact or width == nil or width == 0 then return 0 end
    if Grey.testHook ~= nil and Grey.testHook() == true then return 0 end
    local e = entry(rec, st, key)
    local n = math.floor((now + e.off) / Grey.PERIOD_MS)
    if n ~= e.n then
        e.n = n
        e.u = Grey.OWN * e.own + (1 - Grey.OWN) * (2 * Dice.for01(rec, key, n) - 1)
    end
    return e.u * Grey.width(rec, key, width)
end

-- Is x past their line? x = how far past the plain line the situation is.
function Grey.over(rec, st, key, x, width, now)
    return x > Grey.line(rec, st, key, width, now)
end

-- Is x short of their line?
function Grey.under(rec, st, key, x, width, now)
    return x < Grey.line(rec, st, key, width, now)
end

-- Was it a close call: could it have gone the other way for someone else, or on
-- another day? For the console.
function Grey.close(x, width)
    return width ~= nil and x >= -width and x <= width
end

return Grey
