-- HN_Form.lua (v0.3.3, tactics-plan.md stage T2): the shape people walk in together.
--
-- HN_Party knows who goes with whom and the ground that was walked, HN_Pace how fast each goes.
-- This says where each of them wants to be. A shape is a few places, each so far back along the
-- steps of the one in front and so far out to one side of them:
--
--   getting somewhere
--     file      one behind another: indoors, between walls, creeping
--     stagger   two loose files, out of step: a street, when wary or only three
--     pairs     two by two: a street, with nothing about and four or more of them
--     wedge     the others back and out to each side: open ground
--   where the dead are
--     line      ahead: side by side, everybody with a clear way forward
--     flank     ahead, some way off yet, and enough of them: a short line, and two well out to one
--               side, to come at it from there
--     screen    to one side: strung out along that side, between it and the one in front
--     guard     behind: the last one or two hang back, and look behind them now and then
--     diamond   on more than one side: one to each side, one behind, eyes all ways
--     door      indoors, stopped, with the dead beyond a door: one in the way in, the others behind
--               them (v0.3.7, HN_Stand)
--   somebody hurt
--     box       round the badly hurt one, who is kept in the middle
--     boxed     round the one in front, when it is they who are hurt (you, too)
--   a halt
--     ring      round the one in front, facing out. With the dead known on one side they stand in
--               the shape for that and face it
--
-- Which one is weighed (Form.weigh) by how much room there is to each side of the one in front,
-- how many they are, whether they creep, are indoors, somebody is hurt, and where the dead are that
-- somebody of them knows of. The one in use
-- has a little for it (Form.KEEP), so it does not flicker.
--
--   * Nobody gives an order (that is T3). People who walk together do this by looking at each
--     other. That somebody knows of the dead, and where, is seen by how they walk and look.
--   * A place lies beside the steps, not beside the one in front: so a wedge bends round a corner.
--     It ends at whatever stands in the way: at a door everybody falls into file by themselves,
--     one after another, and spreads out again behind it.
--   * A place is a band and not a spot. People who have not been together long keep it badly
--     (Form.practice), each in their own way. At night they keep closer.
--   * Who takes which place: whoever is nearest to it, from the front back. Dealt out again when
--     the shape, the people or the way they are heading changes. By what they are good at, too: HN_Role.
--   * Far from their place they come by the steps, as ever; the shape is for those who are there.
--
-- For the session only: Form.groups[with whom] = { kind, at, slot = { [id] = number }, hx, hy ... }.
-- All numbers are Joe's to change. Hooks: Form.more (fn(w, kind, s) -> points for this shape: an
-- order, T3), Form.practice (fn(rec, w) -> 0 to 1: T3's "been through together").
--
-- Call rate: Form.step once a second for each group (every third at a long halt): up to eight
-- squares to either side, and a few sums. Form.spot once a second for each who follows: up to
-- four squares. Those who keep their place are looked at four times a second, or it is not smooth to
-- look at: the same few squares, for them only. Two people, one behind the other: the same. Nobody with anybody: nothing.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Body = require "HumanNature/HN_Body"
local Grey = require "HumanNature/HN_Grey"
local Flee = require "HumanNature/HN_Flee"
local Places = require "HumanNature/HN_Places"
local Goals = require "HumanNature/HN_Goals"
local Party = require "HumanNature/HN_Party"

local Form = {}
HN.Form = Form

Form.ON = true
Form.STEP_MS = 1000
Form.LATELY = 0.4           -- the share of the newest look in how much room there has been
Form.LOOK = 4               -- room is looked for this far to each side
Form.BACK = 1.8             -- wedge and stagger: tiles from one rank to the next
Form.SIDE = 1.8             -- wedge and line: tiles from one to the next, sideways (room to swing)
Form.STAGGER = 1.1          -- stagger: this far to each side
Form.ABREAST = 1.6          -- pairs and box: this far beside each other
Form.SHIFT = 5              -- box: it hangs back with the hurt one, up to this far
Form.HURT_HP, Form.HURT_LIMP = 45, 0.5 -- badly hurt: less than this left of 100, or a limp like that
Form.RING, Form.RING_EACH = 1.7, 0.25  -- ring: how wide, and for each one in it
Form.NIGHT = 0.75           -- closer at night
Form.LOOSE, Form.TIGHT = 1.1, 0.4      -- how far off their place they keep, strangers and old friends
Form.PRACTICE_MIN = 3 * 24 * 60        -- game minutes together until they keep it well
Form.KEEP = 3               -- for the shape they are in
Form.HOLD_MS = 3000         -- a shape is kept at least this long (but for file: a door does not wait)
Form.TURN = 0.4             -- places are dealt out again when their way turns this far (cosine)
Form.ALERT_R = 18           -- the dead known this near count; at a halt they stay on their guard
Form.WATCH_R = 9            -- nearer than this, and out of doors, nobody goes about things of their own
Form.AHEAD = 0.55           -- ahead or behind: this much along their way (cosine); the rest is to a side
Form.FLANK_R = 7            -- a flank only while the dead are further off than this
Form.FLANK_OUT = 5          -- and this far out to the side
Form.GUARD = 1.8            -- a rear guard hangs back this much more ...
Form.LOOK_MS, Form.LOOK_FOR = 6000, 800 -- ... and looks behind them this often, for this long
Form.PUTTER = 3             -- about in a room: this far from the middle of the ring is no setting off
Form.HALT_MS = 4000         -- stood still so long: a halt (a short stop is no reason to run about)
Form.PASS_ROOM = 3           -- room to both sides together: under this nobody changes places, or overtakes
Form.PASS, Form.PASS_AT = 0.95, 2.4 -- overtaking: this far to one side, from this near behind them
Form.BAND = 0.9             -- in their place at a halt: this near
Form.GO, Form.GO_SIDE = 7, 4                 -- their walk leads this far on from their place
Form.AIM = 3              -- on the move they walk toward where their place will be in a moment
Form.FAR = 6                -- further from their place than this: back by the steps
Form.more, Form.practice = nil, nil
Form.testDead = nil
Form.groups = {}
Form.count = { shapes = 0, hung = 0 }

---------------------------------------------------------------------------
-- The ground
---------------------------------------------------------------------------

-- How far out from (x, y) along (dx, dy) one can walk, up to most: clear floor, no wall between.
-- Returns the distance.
local function over(a, b) return a == nil or b == nil or a:isBlockedTo(b) or a:isHoppableTo(b) end
-- (v0.3.4, seen in game: sent ahead, two friends climbed a fence) From corner to corner the game
-- names no fence between two squares: ask round both sides of the corner.
local function slant(cell, a, b, z)
    local ax, ay, bx, by = a:getX(), a:getY(), b:getX(), b:getY()
    if ax == bx or ay == by then return false end
    local p, q = cell:getGridSquare(bx, ay, z), cell:getGridSquare(ax, by, z)
    return (over(a, p) or over(p, b)) and (over(a, q) or over(q, b))
end
function Form.room(x, y, z, dx, dy, most)
    local cell = getCell()
    local from = cell:getGridSquare(math.floor(x), math.floor(y), z)
    if from == nil then return 0 end
    local got = 0
    while got < most do
        local k = math.min(most, got + 1)
        local sq = cell:getGridSquare(math.floor(x + dx * k), math.floor(y + dy * k), z)
        if sq == nil then break end
        if sq ~= from then
            -- (nor over a low fence, nor in among trees: they would hang there)
            if not Body.isStandable(sq) or from:isBlockedTo(sq) or from:isHoppableTo(sq) or sq:HasTree() or slant(cell, from, sq, z) then break end
            from = sq
        end
        got = k
    end
    return got
end

-- A door next to this square: no place to stand about.
local function byDoor(x, y, z)
    local cell = getCell()
    local sq = cell:getGridSquare(math.floor(x), math.floor(y), z)
    if sq == nil then return false end
    for k = 1, 4 do
        local o = cell:getGridSquare(sq:getX() + (k == 1 and 1 or k == 2 and -1 or 0), sq:getY() + (k == 3 and 1 or k == 4 and -1 or 0), z)
        if o ~= nil and sq:getDoorTo(o) ~= nil then return true end
    end
    return false
end

---------------------------------------------------------------------------
-- The shapes
---------------------------------------------------------------------------

-- The places of a shape for n people: { back, side } each (side over 0: to the right of the way
-- they are heading), or for a ring { angle }. k: how close (1: the usual).
function Form.places(kind, n, k, to)
    k = k or 1
    local out = {}
    for i = 1, n do
        local rank, sign = math.ceil(i / 2), HN.mod(i, 2) == 1 and 1 or -1
        if kind == "wedge" then out[i] = { back = Form.BACK * rank * k, side = Form.SIDE * rank * sign * k }
        elseif kind == "line" then out[i] = { back = 0.3, side = Form.SIDE * rank * sign * k }
        elseif kind == "stagger" then out[i] = { back = Form.BACK * (0.5 + i * 0.75) * k, side = Form.STAGGER * sign }
        elseif kind == "pairs" then -- (the first beside the one in front, then two by two)
            local row = math.floor(i / 2)
            out[i] = { back = (row == 0 and 0.2 or Form.BACK * 1.1 * row) * k, side = HN.mod(i, 2) == 1 and Form.ABREAST or 0 }
        elseif kind == "screen" then -- (to: the side it is on)
            out[i] = { back = (i - 1) * Form.BACK - 0.6, side = (to or 1) * Form.SIDE }
        elseif kind == "guard" then
            local last = n >= 4 and 2 or 1
            local before = n - last
            if i <= before then out[i] = { back = Party.GAP + (i - 1) * Party.EACH, side = 0 }
            else out[i] = { back = Party.GAP + math.max(0, before - 1) * Party.EACH + Form.GUARD, side = last == 2 and Form.STAGGER * (i == n and -1 or 1) or 0, guard = true } end
        elseif kind == "flank" then -- (two of them out, the rest a short line)
            if i <= 2 then out[i] = { back = i == 1 and -1 or 0.8, side = (to or 1) * Form.FLANK_OUT, flank = true }
            else out[i] = { back = 0.3, side = Form.SIDE * math.ceil((i - 2) / 2) * (HN.mod(i, 2) == 1 and -(to or 1) or (to or 1)) * k } end
        elseif kind == "diamond" then -- (two to the sides, one behind; more: in the middle, then behind)
            if i <= 2 then out[i] = { back = Form.BACK * k, side = Form.SIDE * sign * k }
            elseif i == 4 then out[i] = { back = Form.BACK * k, side = 0 }
            else out[i] = { back = Form.BACK * (i == 3 and 2 or i - 2) * k, side = 0 } end
        elseif kind == "box" then -- (the first place is the hurt one's, in the middle)
            local at = i == 1 and { 1.9, 0 } or i == 2 and { 1.9, 1 } or i == 3 and { 1.9, -1 } or i == 4 and { 3.7, 0 } or { 3.7, HN.mod(i, 2) == 1 and 1 or -1 }
            out[i] = { back = at[1] * k, side = at[2] * Form.ABREAST, mid = i == 1 }
        elseif kind == "boxed" then -- (round the one in front)
            local at = i == 1 and { 0, 1 } or i == 2 and { 0, -1 } or i == 3 and { 1.9, 0 } or i == 4 and { -1.9, 0 } or { 1.9, HN.mod(i, 2) == 1 and 1 or -1 }
            out[i] = { back = at[1] * k, side = at[2] * Form.ABREAST }
        elseif kind == "door" then -- (from the square before the door, back into the room)
            if i == 1 then out[i] = { back = 0, side = 0, door = true }
            else out[i] = { back = i <= 3 and 1.7 or 1.7 + 1.4 * math.floor((i - 2) / 2), side = HN.mod(i, 2) == 0 and 1 or -1, door = true } end
        elseif kind == "ring" then out[i] = { angle = (i - 0.5) * 2 * math.pi / n }
        else out[i] = { back = Party.GAP + (i - 1) * Party.EACH, side = 0 } end
    end
    return out
end

Form.KINDS = { "door", "file", "stagger", "pairs", "wedge", "line", "flank", "screen", "guard", "diamond", "box", "boxed" }
-- s: { left, right (room to each side), n (how many follow), inside, creeps, alert (the dead
-- near), ahead, side, behind, around (where they are: one of these), far (how far the nearest is),
-- hurt (the id of a badly hurt one), hurtLead, kind (now) }. The shape, and its points.
function Form.weigh(w, s)
    local wide, thin, n = s.left + s.right, math.min(s.left, s.right), s.n or 4
    local v = {
        door = s.door ~= nil and n >= 2 and 45 or 0,
        file = 10 + (s.creeps and 20 or 0) + (s.inside and 6 or 0) + math.max(0, 3 - thin) * 2 + (wide < 3 and 10 or 0),
        stagger = wide >= 3 and 13 or 0,
        pairs = wide >= 3 and n >= 3 and not s.alert and 14.5 or 0,
        wedge = 8 + (wide - 4) * 2.5,
        line = s.ahead and 11 + wide * 1.5 or 0,
        flank = s.ahead and n >= 4 and wide >= 7 and (s.far or 0) > Form.FLANK_R and 27 or 0,
        screen = s.side and n >= 2 and wide >= 3 and 20 + (wide - 3) * 0.5 or 0,
        guard = s.behind and n >= 2 and 25 or 0,
        diamond = s.around and n >= 3 and wide >= 3 and 23 or 0,
        box = s.hurt ~= nil and n >= 3 and wide >= 3 and 31 or 0,
        boxed = s.hurtLead and n >= 2 and wide >= 3 and 32 or 0,
    }
    local best, bestV = nil, nil
    for _, kind in ipairs(Form.KINDS) do
        local p = v[kind]
        if kind == s.kind then p = p + Form.KEEP end
        if Form.more ~= nil then p = p + (HN.tryOnce("form.more", Form.more, w, kind, s) or 0) end
        if bestV == nil or p > bestV then best, bestV = kind, p end
    end
    return best, bestV
end

---------------------------------------------------------------------------
-- A group
---------------------------------------------------------------------------

-- Where are the dead that somebody of them knows of? Written on g: alert, and one of ahead, side,
-- behind, around; far and tx, ty = the nearest; to = the side it is on (1: right of their way, -1).
local function dead(g, ids, w, x, y, z, now)
    local ahead, right, lft, behind, best = false, false, false, false, nil
    local function ask(st)
        local k = st ~= nil and st.zk or nil
        if k == nil then return end
        for s = 1, Flee.SPOTS do
            local t = k.t[s]
            if t ~= nil and now - t <= Flee.MEMORY_MS and (k.z == nil or k.z[s] == nil or k.z[s] == z) then
                local dx, dy = k.x[s] - x, k.y[s] - y
                local d = math.sqrt(dx * dx + dy * dy)
                if d <= Form.ALERT_R and d > 0.1 then
                    local along, across = (dx * g.hx + dy * g.hy) / d, dy * g.hx - dx * g.hy
                    if along >= Form.AHEAD then ahead = true elseif along <= -Form.AHEAD then behind = true elseif across > 0 then right = true else lft = true end
                    if best == nil or d < best then best, g.tx, g.ty, g.to = d, k.x[s], k.y[s], across > 0 and 1 or -1 end
                end
            end
        end
    end
    if Form.testDead ~= nil then ask({ zk = Form.testDead }) end -- (the Shape test)
    ask(HN.RT.walk[w])
    for i = 1, #ids do ask(HN.RT.walk[ids[i]]) end
    local many = (ahead and 1 or 0) + (right and 1 or 0) + (lft and 1 or 0) + (behind and 1 or 0)
    g.alert, g.far, g.around = many > 0, best, many > 1
    g.watch = best ~= nil and best <= Form.WATCH_R -- (near enough to drop everything of their own for)
    g.ahead, g.side, g.behind = many == 1 and ahead, many == 1 and (right or lft), many == 1 and behind
end

-- A spot on the steps so far back, and the way they lead there (toward the one in front).
local function onTrack(t, back, fx, fy, hx, hy)
    local x, y, z, n = Party.place(t, t.last, math.max(0, back), fx, fy)
    if back < 0 then -- (ahead of them, but not through a wall)
        local got = Form.room(fx, fy, z, hx, hy, -back)
        return fx + hx * got, fy + hy * got, z, n, hx, hy
    end
    if back >= 1.5 then
        local ax, ay = Party.place(t, t.last, back - 1.5, fx, fy)
        local dx, dy = ax - x, ay - y
        local l = math.sqrt(dx * dx + dy * dy)
        -- (where the track folds back on itself, the way they go now: or right becomes left there)
        if l > 0.3 and (dx * hx + dy * hy) / l > -0.2 then return x, y, z, n, dx / l, dy / l end
    end
    return x, y, z, n, hx, hy
end

-- Where a place is now. more: this much further on along the way (Form.AIM).
local function spotOf(g, t, p, fx, fy, fz, more, dBack, dSide)
    if p.angle ~= nil then
        local r = (Form.RING + g.n * Form.RING_EACH) * g.k
        local a = p.angle + g.turn
        local dx, dy = math.cos(a), math.sin(a)
        local x0, y0 = g.cx or fx, g.cy or fy
        local got = Form.room(x0, y0, fz, dx, dy, r)
        return x0 + dx * got, y0 + dy * got, fz, t.last, dx, dy
    end
    if p.door and g.dq ~= nil then
        local q = g.dq
        local got = Form.room(q.x, q.y, q.z, -q.dx, -q.dy, p.back)
        local x, y = q.x - q.dx * got, q.y - q.dy * got
        if p.side ~= 0 then
            local sx, sy = -q.dy * p.side, q.dx * p.side
            local side = Form.room(x, y, q.z, sx, sy, 1)
            x, y = x + sx * side, y + sy * side
        end
        return x, y, q.z, t.last, q.dx, q.dy
    end
    -- (a box is round the hurt one where they really are, not where they ought to be)
    local back = p.back + (g.kind == "box" and not p.mid and g.shift or 0)
    local x, y, z, n, dx, dy = onTrack(t, back + (dBack or 0) - (more or 0), fx, fy, g.hx, g.hy)
    local side = p.side ~= 0 and p.side + (dSide or 0) or (dSide or 0) * 0.5
    if side ~= 0 then
        local sx, sy = -dy, dx
        if side < 0 then sx, sy = -sx, -sy end
        local got = Form.room(x, y, z, sx, sy, math.abs(side))
        x, y = x + sx * got, y + sy * got
    end
    return x, y, z, n, dx, dy
end

-- Each place to whoever is nearest to it, from the front back.
local function deal(g, t, ids, fx, fy, fz, calm)
    local free, slot = {}, {}
    for i = 1, #ids do free[ids[i]] = true end
    local from = 1
    if g.places[1] ~= nil and g.places[1].mid and free[g.hurt or ""] then free[g.hurt], slot[g.hurt], from = nil, 1, 2 end
    -- (v0.3.9: both at their posts out on the flank: they keep them, whichever way you turn)
    if g.kind == "flank" and g.dealt9 == "flank" then
        local one, two = nil, nil
        for id, k in pairs(g.slot) do
            if free[id] and HN.RT.walkState(id).post ~= nil then if k == 1 then one = id elseif k == 2 then two = id end end
        end
        if one ~= nil and two ~= nil then free[one], free[two], slot[one], slot[two], from = nil, nil, 1, 2, 3 end
    end
    g.dealt9 = g.kind
    -- (v0.3.6: by what they are good at, too: HN_Role)
    if HN.Role ~= nil and g.kind ~= "ring" and #ids > 1 then
        local at = {}
        for k = from, #g.places do local x, y = spotOf(g, t, g.places[k], fx, fy, fz) at[k] = { x, y } end
        local function dist(id, k)
            local b = HN.RT.bodies[id]
            return b ~= nil and at[k] ~= nil and math.sqrt(HN.dist2(b:getX(), b:getY(), at[k][1], at[k][2])) or nil
        end
        if HN.tryOnce("role.deal", HN.Role.deal, g.w, g.kind, g.places, from, free, dist, g.dealt == g.kind and g.slot or nil, slot, calm) == true then
            g.slot, g.ax, g.ay, g.dealt = slot, g.hx, g.hy, g.kind
            return
        end
    end
    for k = from, #g.places do
        local x, y = spotOf(g, t, g.places[k], fx, fy, fz)
        local best, bestD = nil, nil
        for i = 1, #ids do
            local b = free[ids[i]] and HN.RT.bodies[ids[i]] or nil
            if b ~= nil then
                local d = HN.dist2(b:getX(), b:getY(), x, y)
                if bestD == nil or d < bestD then best, bestD = ids[i], d end
            end
        end
        if best == nil then break end
        free[best], slot[best] = nil, k
    end
    g.slot, g.ax, g.ay = slot, g.hx, g.hy
end

local function sameIds(a, b)
    if #a ~= #b then return false end
    for i = 1, #a do if a[i] ~= b[i] then return false end end
    return true
end

function Form.bad(rec) return HN.Health.overall(rec) < Form.HURT_HP or math.abs(HN.Health.walkInjury(rec)) >= Form.HURT_LIMP end

-- Have they turned back on their way in the last step or two?
function Form.turnedBack(g, t, fx, fy)
    if t.last - 1 < t.first then return false end
    local dx, dy = fx - t.x[t.last - 1], fy - t.y[t.last - 1]
    local d = math.sqrt(dx * dx + dy * dy)
    return d > 0.8 and (dx * g.hx + dy * g.hy) / d < -0.3
end

function Form.think(w, now)
    local l, t = Party.of(w), Party.trails[w]
    local front, fr = Party.front(w)
    if l == nil or t == nil or t.last <= t.first or front == nil then Form.groups[w] = nil return end
    local ids = {}
    for i = 1, #l do
        local o, b = Store.get(l[i]), HN.RT.bodies[l[i]]
        if o ~= nil and b ~= nil and o.party.lost == nil and o.party.stay == nil and not HN.RT.walkState(l[i]).asleep and not (HN.Scout ~= nil and HN.Scout.away(HN.RT.walkState(l[i]))) then ids[#ids + 1] = l[i] end
    end
    if #ids == 0 then Form.groups[w] = nil return end
    local g = Form.groups[w]
    if g == nil then g = { w = w, at = now - Form.HOLD_MS, hx = 0, hy = 1, turn = 0, ids = {}, slot = {} } Form.groups[w] = g end
    local fx, fy, fz = front:getX(), front:getY(), math.floor(front:getZ())
    g.k = Goals.isNight() and Form.NIGHT or 1
    -- (a step or two at a halt, to the next cupboard, is a halt still: nobody is dealt a new place)
    local halt = now - t.movedAt >= Form.HALT_MS or g.kind == "ring" and g.cx ~= nil and HN.dist2(fx, fy, g.cx, g.cy) < Form.PUTTER * Form.PUTTER
    if not halt then
        -- the way they are heading: from four steps back
        local n = math.max(t.first, t.last - 4)
        local dx, dy = fx - t.x[n], fy - t.y[n]
        if g.kind ~= nil and Form.turnedBack(g, t, fx, fy) then dx, dy = fx - t.x[t.last - 1], fy - t.y[t.last - 1] end
        local d = math.sqrt(dx * dx + dy * dy)
        if d > 0.8 then
            -- (eased into, so that a bend does not swing the whole shape about; right about: at once)
            dx, dy = dx / d, dy / d
            local e = g.hx * dx + g.hy * dy
            if e > -0.2 and g.kind ~= nil then
                dx, dy = g.hx + dx, g.hy + dy
                local m = math.sqrt(dx * dx + dy * dy)
                if m > 0.1 then dx, dy = dx / m, dy / m end
            end
            g.hx, g.hy = dx, dy
        end
    end
    -- (how fast they really go: a limp, an easy walk; the others walk by it)
    if g.lx ~= nil and now > g.lt then
        local v = math.sqrt(HN.dist2(fx, fy, g.lx, g.ly)) * 1000 / (now - g.lt)
        g.speed = (g.speed == nil or g.halt) and v or g.speed + (v - g.speed) * 0.5
    end
    g.lx, g.ly, g.lt, g.halt = fx, fy, now, halt
    -- (one tree or parked car beside them is no passage: the room is what it has been lately)
    local rl, rr = Form.room(fx, fy, fz, g.hy, -g.hx, Form.LOOK), Form.room(fx, fy, fz, -g.hy, g.hx, Form.LOOK)
    g.left = g.left ~= nil and g.left + (rl - g.left) * Form.LATELY or rl
    g.right = g.right ~= nil and g.right + (rr - g.right) * Form.LATELY or rr
    local sq = getCell():getGridSquare(math.floor(fx), math.floor(fy), fz)
    g.inside = sq ~= nil and sq:getRoom() ~= nil
    g.creeps = fr == nil and front:isSneaking() == true
    dead(g, ids, w, fx, fy, fz, now)
    g.door = HN.Stand ~= nil and now - t.movedAt >= 1500 and HN.tryOnce("stand.door", HN.Stand.doorFor, g, front, now) or nil -- (v0.3.7)
    if g.door ~= nil then halt, g.halt = true, true end
    if g.kind == "flank" and g.toKept ~= nil then g.to = g.toKept elseif g.ahead then g.to = g.right >= g.left and 1 or -1 end
    -- (what anybody walking with them can see: a bad limp, a lot of blood)
    g.n, g.hurt = #ids, nil
    for i = 1, #ids do if g.hurt == nil and Form.bad(Store.get(ids[i])) then g.hurt = ids[i] end end
    if fr ~= nil then g.hurtLead = Form.bad(fr)
    else
        local you = HN.Stance.testYou or HN.tryOnce("form.you", HN.Stance.you, front, now)
        g.hurtLead = you ~= nil and you.hp ~= nil and you.hp < Form.HURT_HP
    end
    local kind
    local asked = HN.Order ~= nil and HN.Order.asked(ids)
    if halt and not (g.ahead or g.side or g.behind) and not g.hurtLead and g.hurt == nil and not asked then
        -- (a ring wants two people and room for it; otherwise they stand as they came)
        kind = #ids >= 2 and g.left + g.right >= 4 and "ring" or g.kind == "ring" and "file" or g.kind or "file"
    else
        local was = g.ids
        g.ids = ids -- (Form.more asks who is there now)
        kind = Form.weigh(w, g)
        g.ids = was
        if kind ~= g.kind and g.kind ~= "ring" and kind ~= "file" and kind ~= "door" and now - g.at < Form.HOLD_MS then kind = g.kind or kind end
    end
    if kind == "door" and g.door == nil then kind = "file" end -- (the dead are gone, or they walk on: no door any more)
    local new = kind ~= g.kind or not sameIds(ids, g.ids) or kind == "box" and g.hurt ~= g.mid or kind == "screen" and g.to ~= g.toKept or kind == "door" and (g.dq == nil or g.dq.x ~= g.door.x or g.dq.y ~= g.door.y)
    if kind == "door" and g.door ~= nil then g.dq = g.door end
    if new then
        if kind ~= g.kind then
            Form.count.shapes = Form.count.shapes + 1
            HN.dlog("the " .. (#ids + 1) .. " with " .. (fr ~= nil and Store.fullName(fr) or "you") .. ": " .. kind .. " (room " .. HN.round(g.left) .. " and " .. HN.round(g.right) .. (g.inside and ", inside" or "") .. (g.alert and ", the dead " .. (g.ahead and "ahead" or g.side and "to one side" or g.behind and "behind" or "all round") or "") .. ")")
            g.kind, g.at = kind, now
            if HN.Order ~= nil and not asked then HN.tryOnce("order.lead", HN.Order.lead, w, kind) end
        end
        g.ids, g.mid, g.toKept = ids, g.hurt, g.to
        if kind == "ring" then
            g.cx, g.cy = fx, fy
            -- (turned so that the first place is where the nearest of them is already)
            local bd = nil
            for i = 1, #ids do
                local b = HN.RT.bodies[ids[i]]
                local dx, dy = b:getX() - fx, b:getY() - fy
                local d = dx * dx + dy * dy
                if d > 0.1 and (bd == nil or d < bd) then bd = d g.turn = math.atan2(dy, dx) - math.pi / #ids end
            end
        else g.cx, g.cy = nil, nil end
    end
    if kind == "box" and g.hurt ~= nil then
        local b = HN.RT.bodies[g.hurt]
        local s = math.max(0, math.min(Form.SHIFT, math.sqrt(HN.dist2(fx, fy, b:getX(), b:getY())) - 1.9))
        g.shift = g.shift ~= nil and not new and g.shift + (s - g.shift) * 0.5 or s
    else g.shift = nil end
    if new or g.kk ~= g.k then g.places, g.kk = Form.places(kind, #ids, g.k, g.toKept), g.k end
    local roles = HN.Role ~= nil and HN.tryOnce("role.step", HN.Role.step, w, ids, halt, g.alert, now) == true -- (v0.3.6)
    local turned = not new and kind ~= "file" and kind ~= "ring" and g.hx * g.ax + g.hy * g.ay < Form.TURN
    roles = roles and kind ~= "ring" and not g.inside and g.left + g.right >= Form.PASS_ROOM -- (nobody changes places in a passage or a doorway)
    if new or turned or roles then deal(g, t, ids, fx, fy, fz, not new and not turned) end
    if kind == "ring" and not new and HN.dist2(fx, fy, g.cx, g.cy) >= Form.PUTTER * Form.PUTTER then g.cx, g.cy = fx, fy end
end

-- Four times a second with the steps (HN_Runtime, "talk.step"); each group once a second.
local due = {}
function Form.step(now)
    if not Form.ON then return end
    for w, t in pairs(Party.trails) do
        -- (turned back: at once, or they set out for the wrong side)
        local g0 = Form.groups[w]
        if g0 ~= nil and due[w] ~= nil and now < due[w] and g0.backN ~= t.last and now - t.movedAt < 300 then
            g0.backN = t.last
            local front = Party.front(w)
            if front ~= nil and Form.turnedBack(g0, t, front:getX(), front:getY()) then due[w] = now end
        end
        if due[w] == nil or now >= due[w] or due[w] - now > Form.STEP_MS * 3 or now - t.movedAt < 500 and due[w] - now > Form.STEP_MS then
            due[w] = now + (now - t.movedAt < 10000 and Form.STEP_MS or Form.STEP_MS * 3) -- (long at a halt: less often)
            HN.tryOnce("form.think", Form.think, w, now)
        end
    end
end

-- Those who keep a place, four times a second with the steps (Party.drive): plain sums, and the
-- squares beside their place.
function Form.drive(now)
    if not Form.ON then return end
    for w, g in pairs(Form.groups) do
        local t, front = Party.trails[w], nil
        local fr
        if t ~= nil and g.kind ~= "ring" then front, fr = Party.front(w) end
        if front ~= nil then
            for i = 1, #g.ids do HN.tryOnce("form.keep", Party.drive, g.ids[i], w, t, front, fr, now) end
        end
    end
end

---------------------------------------------------------------------------
-- One of them
---------------------------------------------------------------------------

-- How well they keep their place, 0 to 1: how long they have been together.
local function practice(rec, w)
    if Form.practice ~= nil then
        local v = HN.tryOnce("form.practice", Form.practice, rec, w)
        if v ~= nil then return v end
    end
    return math.max(0, math.min(1, (Places.now() - (rec.party.at or 0)) / Form.PRACTICE_MIN))
end
function Form.loose(rec, w) return Form.LOOSE + (Form.TIGHT - Form.LOOSE) * practice(rec, w) end

-- (v0.3.6, seen in game: the leader turned about, and the one who belongs right behind them could not
-- get past the others) Somebody whose place is further back walks before this one, on the same line:
-- they go by on the side with more room. Returns the way to that side, or nil.
local function overtake(g, rec, st, f)
    if #g.ids < 2 or g.inside or g.left + g.right < Form.PASS_ROOM then st.passSide = nil return nil end
    local b, mine = HN.RT.bodies[rec.id], g.slot[rec.id]
    if b == nil then return nil end
    local x, y = b:getX(), b:getY()
    for i = 1, #g.ids do
        local id = g.ids[i]
        local q = g.slot[id] ~= nil and g.slot[id] > mine and HN.RT.bodies[id] or nil
        if q ~= nil then
            local ox, oy = q:getX() - x, q:getY() - y
            local along, across = ox * f.dx + oy * f.dy, ox * -f.dy + oy * f.dx
            if along > -0.6 and along < Form.PASS_AT and math.abs(across) < Form.PASS + 0.25 then
                if st.passSide == nil then st.passSide = math.abs(across) > 0.3 and (across > 0 and -1 or 1) or g.right >= g.left and 1 or -1 end
                return -f.dy * st.passSide, f.dx * st.passSide
            end
        end
    end
    st.passSide = nil
    return nil
end

-- Their place in the shape: { x, y, z, n (the step it lies by), dx, dy (the way there), kind,
-- back, ax, ay (where it will be in a moment) }, or nil: they just follow. t: the steps.
function Form.spot(rec, st, w, t, front)
    if not Form.ON then return nil end
    local g = Form.groups[w]
    local p = g ~= nil and g.places ~= nil and g.slot[rec.id] ~= nil and g.places[g.slot[rec.id]] or nil
    if p == nil then return nil end
    local fx, fy, fz = front:getX(), front:getY(), math.floor(front:getZ())
    local f = { kind = g.kind, back = p.back }
    if g.kind == "door" and g.dq == nil then return nil end
    if g.kind == "ring" then
        f.x, f.y, f.z, f.n, f.dx, f.dy = spotOf(g, t, p, fx, fy, fz)
        if byDoor(f.x, f.y, f.z) or HN.dist2(f.x, f.y, fx, fy) < 2 then return nil end -- (a wall behind the one in front: no place there)
        return f
    end
    local l = Form.loose(rec, w)
    local db, ds = Grey.own(rec, st, "form.back") * l, Grey.own(rec, st, "form.side") * l
    if rec.party.gap == "close" then db = db - p.back * 0.35 end
    f.x, f.y, f.z, f.n, f.dx, f.dy = spotOf(g, t, p, fx, fy, fz, 0, db, ds)
    if HN.dist2(f.x, f.y, fx, fy) < 1 then return nil end -- (pressed onto them by a wall: they just follow)
    f.g, f.t, f.p, f.fx, f.fy, f.fz, f.db, f.ds = g, t, p, fx, fy, fz, db, ds -- (for Form.onward)
    f.guard, f.flank, f.speed = p.guard, p.flank, g.speed
    if (g.kind == "file" or g.kind == "guard") and p.side == 0 and not g.halt then
        local sx, sy = overtake(g, rec, st, f)
        if sx ~= nil then
            local got = Form.room(f.x, f.y, f.z, sx, sy, Form.PASS)
            if got >= 0.5 then f.x, f.y, f.sx, f.sy = f.x + sx * got, f.y + sy * got, sx * got, sy * got end
        end
    end
    if g.halt then -- (standing in it: they face the dead they know of, or out)
        if g.alert and not g.around and g.tx ~= nil then f.dx, f.dy = g.tx - f.x, g.ty - f.y
        else f.dx, f.dy = f.x - fx, f.y - fy end
        local l2 = math.sqrt(f.dx * f.dx + f.dy * f.dy)
        if l2 > 0.1 then f.dx, f.dy = f.dx / l2, f.dy / l2 else f.dx, f.dy = g.hx, g.hy end
        f.stand = g.alert or HN.Order ~= nil and HN.Order.asked(g.ids) or g.kind == "box" or g.kind == "boxed"
        if g.kind == "door" then f.stand = true elseif f.stand and byDoor(f.x, f.y, f.z) then return nil end
    end
    return f
end

-- Where the walk of somebody who keeps this place leads: on along the way for so many tiles, as far
-- as it is clear; along the steps where they are in file. Up to ten squares, once every few steps.
function Form.onward(f, go)
    local g = f.g
    local x, y = spotOf(g, f.t, f.p, f.fx, f.fy, f.fz, math.min(f.p.side == 0 and go or Form.AIM, math.max(0, f.back) + 0.5), f.db, f.ds)
    local more = go - math.min(f.p.side == 0 and go or Form.AIM, math.max(0, f.back) + 0.5)
    if g.inside then more = math.min(more, 1) end
    if f.sx ~= nil and Form.room(x, y, f.fz, f.sx, f.sy, 1) >= 1 then x, y = x + f.sx, y + f.sy end -- (going by somebody)
    local got = more > 0 and Form.room(x, y, f.fz, g.hx, g.hy, more) or 0
    return x + g.hx * got, y + g.hy * got
end

-- How far from the one in front this one's place is, or nil: no place.
function Form.reach(w, id)
    local g = Form.ON and Form.groups[w] or nil
    local p = g ~= nil and g.places ~= nil and g.slot[id] ~= nil and g.places[g.slot[id]] or nil
    if p == nil then return nil end
    if p.angle ~= nil then return (Form.RING + g.n * Form.RING_EACH) * g.k end
    local back = p.back + (g.kind == "box" and not p.mid and g.shift or 0)
    return math.sqrt(back * back + p.side * p.side)
end

-- Do they stay on their guard at this halt?
function Form.alert(w) return Form.ON and Form.groups[w] ~= nil and Form.groups[w].watch == true and not Form.groups[w].inside end

function Form.rings(w) return Form.ON and Form.groups[w] ~= nil and Form.groups[w].kind == "ring" end

function Form.reset()
    for k in pairs(Form.groups) do Form.groups[k] = nil end
    for k in pairs(due) do due[k] = nil end
    Form.count.shapes, Form.count.hung = 0, 0
end

return Form
