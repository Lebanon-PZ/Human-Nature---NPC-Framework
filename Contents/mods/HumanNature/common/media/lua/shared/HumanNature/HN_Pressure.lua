local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Panic = require "HumanNature/HN_Panic"
local Health = require "HumanNature/HN_Health"
local Needs = require "HumanNature/HN_Needs"
local Carry = require "HumanNature/HN_Carry"
local Flee = require "HumanNature/HN_Flee"
local Fight = require "HumanNature/HN_Fight"
local Traits = require "HumanNature/HN_Traits"
local Breath = require "HumanNature/HN_Breath"
local SizeUp = require "HumanNature/HN_SizeUp"
local Grey = require "HumanNature/HN_Grey"

local Pressure = {}
HN.Pressure = Pressure

Pressure.NEAR = 3
Pressure.FAR = 8
Pressure.KNOWN_R = 20
Pressure.W_NEAR = 1
Pressure.W_FAR = 0.5
Pressure.MID = 6.5
Pressure.W_OFF = 0.25
Pressure.W_UNAWARE = 0.25
Pressure.CRAWLER = 0.5
Pressure.HURT = 0.5
Pressure.BLEED = 0.25
Pressure.BITE = 1
Pressure.HANDS = 0.5
Pressure.ARMED = 1.5
Pressure.SKILL = 0.05
Pressure.LONG_REACH = 1.3
Pressure.LONG = 0.25
Pressure.FLOORED = 0.25
Pressure.CLOSE_R = 1.5
Pressure.CLOSE = 0.5
Pressure.SIDES = { 0, 0.5, 1, 1 }
Pressure.BEHIND = 0.25
Pressure.WALLED = 0.5
Pressure.LYING = 1
Pressure.DARK = 0.25
Pressure.DARK_LEVEL = 0.25
Pressure.LOUD = 0.5
Pressure.LOUD_MS = 10000
Pressure.CROWD = 0.25
Pressure.WORN = 0.25
Pressure.WORN_AT = 0.2
Pressure.KILLS = 0.01
Pressure.KILLS_MAX = 0.25
Pressure.LIMB = 0.1
Pressure.LIMB_AT = 60
Pressure.NIGHT_ALONE = 1.1
Pressure.MONTH = 0.05
Pressure.MONTHS_MAX = 5
Pressure.FRIEND = 0.25
Pressure.FRIEND_R = 10
Pressure.FRIEND_MIN = 0.5
Pressure.SPEED_TOP = 5
Pressure.SHAKE = 0.35
Pressure.SHAKE_BROKE = 6
Pressure.SHAKE_MIN = 3
Pressure.SHAKE_MAX = 25
Pressure.SHAKE_FADE = 2
Pressure.SHAKE_ROOM = 2
Pressure.SHAKE_DARE = 0.08
Pressure.DARE = 5
Pressure.NEED_MS = 2000
Pressure.WAYS = { [0] = 8, 4, 2 }
Pressure.WAY_TILES = 5
Pressure.WAY_COS = 0.7
Pressure.STUCK = 2
Pressure.FUTILE = 2
Pressure.WANT = { 1, 2, 5, 10 }
Pressure.WANT_OFF = 0.5
Pressure.WANT_LATER = 0.25
Pressure.WANT_THING = 1
Pressure.WANT_NEAR = 4
Pressure.WITH = 1.5
Pressure.STAKE = 0.04
Pressure.GAP_TO = 8
Pressure.GAP_IN = 4.5
Pressure.REST_LV = 2
Pressure.REST_TO = 10
Pressure.REST_IN = 3
Pressure.REST_WORTH = 0.5
Pressure.STAND_GREY = 0.75
Pressure.GAP_GREY = 1
Pressure.REST_TO_GREY = 1.5
Pressure.REST_GREY = 0.15
Pressure.LINES_GREY = 0.1
Pressure.RISE = 6
Pressure.FALL = 4
Pressure.GAP = 6
Pressure.GAP_MULT = 2
Pressure.CLEAR = 10
Pressure.PANIC = { [0] = 1, 1.25, 1.5, 2, 3 }
Pressure.MOOD = 0.1
Pressure.MOOD_HALF = 0.05
Pressure.UP = { 40, 70 }
Pressure.DOWN = { 30, 50 }
Pressure.TOP = 95
Pressure.HOLD_MS = 1500
Pressure.MAX_GAP_S = 15
Pressure.BANDS = { [0] = "holding", "making distance", "broken" }

Pressure.EVENTS = { bitten = 30, cut = 20, scratched = 12, beatenOff = 5, weaponBroke = 20, down = 40,
    surprised = 10, behind = 10, cornered = 10, shot = 10, norest = 15,
    kill = -15, floored = -6, bandaged = -5,
    dry = 8, jammed = 10, noRounds = 15, reloaded = -8 }
Pressure.WORDS = { bitten = "bitten", cut = "cut", scratched = "scratched", beatenOff = "beat a bite off",
    weaponBroke = "their weapon broke", down = "knocked down", kill = "a kill", floored = "put one on the floor",
    bandaged = "a wound bandaged", surprised = "one right beside them, unseen", behind = "hurt from behind",
    cornered = "their back to the wall", shot = "a gunshot", norest = "no time to get their breath back",
    dry = "the gun ran dry", jammed = "the gun jammed", noRounds = "no rounds left for the gun", reloaded = "the gun loaded again" }
Pressure.FIGHT_ONLY = { down = true, shot = true }

Pressure.TAKE = { 0.7, 1.3 }
Pressure.BUILD = { 0.5, 1.5 }
Pressure.SHED = { 0.5, 1.5 }

Pressure.quiet = false

local function rollOne(r)
    return math.floor((r(101) + r(101)) / 2 + 0.5)
end

function Pressure.make(rec, r)
    local m = rec.pr
    if m ~= nil then return m end
    r = r or ZombRand
    m = { t = rollOne(r), b = rollOne(r), s = rollOne(r) }
    rec.pr = m
    return m
end

local function span(range, v)
    return range[1] + (range[2] - range[1]) * v / 100
end

function Pressure.takes(rec) return span(Pressure.TAKE, Pressure.make(rec).t) end
function Pressure.builds(rec) return span(Pressure.BUILD, Pressure.make(rec).b) end
function Pressure.sheds(rec) return span(Pressure.SHED, Pressure.make(rec).s) end

function Pressure.lines(takes)
    local up1, up2 = Pressure.UP[1] * takes, Pressure.UP[2] * takes
    if up2 > Pressure.TOP then up2 = Pressure.TOP end
    if up1 > up2 then up1 = up2 end
    return up1, up2, Pressure.DOWN[1] * takes, Pressure.DOWN[2] * takes
end

function Pressure.speedOf(panicLv, moods, halfMoods, company)
    return (Pressure.PANIC[panicLv] or 1) * (1 + moods * Pressure.MOOD + halfMoods * Pressure.MOOD_HALF) * (company or 1)
end

function Pressure.rate(over, known, best2, any, speed, builds, sheds)
    if known > 0 and over > 0 then return Pressure.RISE * over * speed * builds end
    local fall = Pressure.FALL
    if not any then
        fall = Pressure.CLEAR
    elseif best2 == nil or best2 >= Pressure.GAP * Pressure.GAP then
        fall = fall * Pressure.GAP_MULT
    end
    return -fall * sheds
end

function Pressure.bandFor(p, band, takes, heldMs, after, calm, broke)
    local up1, up2, down1, down2 = Pressure.lines(takes)
    if p >= up2 then return 2 end
    if band == 0 then
        if p >= up1 then return 1 end
        return 0
    end
    if heldMs < Pressure.HOLD_MS then return band end
    if band == 2 then
        if p < down2 and after == 0 then return 1 end
        return 2
    end
    if p < down1 and (not broke or calm) then return 0 end
    return 1
end

function Pressure.timeTo(line, rate)
    if rate <= 0 then return nil end
    return line / rate
end

function Pressure.kind(zom, rec, st, now)
    if zom:isCrawling() then return Pressure.CRAWLER, 0 end
    if zom:isOnFloor() then return Pressure.FLOORED, 0 end
    local w, f, t = SizeUp.of(rec, st, zom, now)
    return w, f, t
end

Pressure.seen = { full = 0, close = 0, sides = 0, behind = false, fast = false, fastMax = 0, toughMax = 1, n = 0, x = {}, y = {} }
function Pressure.weigh(body, rec, st, now)
    local seen = Pressure.seen
    seen.full, seen.close, seen.sides, seen.behind, seen.fast, seen.n = 0, 0, 0, false, false, 0
    seen.fastMax, seen.toughMax = 0, 1
    local n, zx, zy, zz, zo = Flee.zombies()
    if n == nil or n == 0 then return 0, 0, 0, nil, false end
    local close2, fx, fy = Pressure.CLOSE_R * Pressure.CLOSE_R, nil, nil
    local mid2, front, back = Pressure.MID * Pressure.MID, false, false
    local qe, qw, qs, qn = 0, 0, 0, 0
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local near2, far2, all2 = Pressure.NEAR * Pressure.NEAR, Pressure.FAR * Pressure.FAR, Pressure.KNOWN_R * Pressure.KNOWN_R
    local w, known, after, best, any = 0, 0, 0, nil, false
    for i = 1, n do
        if zz[i] == z then
            local d2 = HN.dist2(x, y, zx[i], zy[i])
            if d2 <= all2 and Flee.knows(st, now, zx[i], zy[i], d2, Flee.MEMORY_MS) then
                local zom = zo[i]
                if not zom:isDead() and zom:getCurrentSquare() ~= nil then
                    any = true
                    if best == nil or d2 < best then best = d2 end
                    if d2 <= far2 then
                        known = known + 1
                        local one, mine = Pressure.W_UNAWARE, false
                        if Fight.after(zom, body, rec.id) then
                            after = after + 1
                            one = Pressure.W_FAR
                            if d2 <= near2 then one = Pressure.W_NEAR elseif d2 > mid2 then one = Pressure.W_OFF end
                            mine = true
                        end
                        local kind, fast, tough = Pressure.kind(zom, rec, st, now)
                        w = w + one * kind
                        if mine and kind ~= Pressure.FLOORED then
                            seen.full = seen.full + kind
                            if fast > seen.fastMax then seen.fastMax = fast end
                            if tough ~= nil and tough > seen.toughMax then seen.toughMax = tough end
                            seen.n = seen.n + 1
                            seen.x[seen.n], seen.y[seen.n] = zx[i], zy[i]
                            if d2 <= close2 then seen.close = seen.close + 1 end
                            local dx, dy = zx[i] - x, zy[i] - y
                            if dx * dx >= dy * dy then
                                if dx > 0 then qe = 1 else qw = 1 end
                            elseif dy > 0 then qs = 1 else qn = 1 end
                            if fx == nil then
                                fx, fy = body:getDotWithForwardDirection(x + 1, y), body:getDotWithForwardDirection(x, y + 1)
                            end
                            if dx * fx + dy * fy < 0 then back = true else front = true end
                        end
                    end
                end
            end
        end
    end
    seen.sides = qe + qw + qs + qn
    seen.behind = back and front
    if seen.fastMax > 0 then
        local keep = Breath.maxPace(st)
        if keep > 1 then keep = 1 end
        seen.fast = SizeUp.paceFor(seen.fastMax, SizeUp.margin(rec, st, now)) > keep
    end
    return w, known, after, best, any
end

function Pressure.dark(body)
    local sq = body:getCurrentSquare()
    return sq ~= nil and sq:getLightLevel(0) < Pressure.DARK_LEVEL
end

function Pressure.around(body, rec, st, now)
    local seen, w = Pressure.seen, 0
    local why = st.prWhy
    if why == nil then why = {} st.prWhy = why end
    for i = #why, 1, -1 do why[i] = nil end
    local function on(amount, word)
        w = w + amount
        why[#why + 1] = word
    end
    if seen.sides >= 2 then on(Pressure.SIDES[seen.sides], "from " .. seen.sides .. " sides") end
    if seen.close >= 2 then on(Pressure.CLOSE * (seen.close - 1), seen.close .. " within reach") end
    if seen.behind then on(Pressure.BEHIND, "one behind them") end
    if st.walled then on(Pressure.WALLED, "back to the wall") end
    if st.down ~= nil then on(Pressure.LYING, "on the ground") end
    st.prDark = Pressure.dark(body)
    if st.prDark then on(Pressure.DARK, "in the dark") end
    if st.loudAt ~= nil and now - st.loudAt < Pressure.LOUD_MS then on(Pressure.LOUD, "a loud noise close by")
    elseif st.shotAt ~= nil and now - st.shotAt < Pressure.LOUD_MS then on(Pressure.LOUD, "their own gunfire") end
    if (st.hCrowd or 0) > 0 and st.hAt ~= nil and now - st.hAt < Pressure.LOUD_MS then on(Pressure.CROWD * st.hCrowd, "a crowd they can hear") end
    return w
end

function Pressure.hurt(rec)
    local w = 0
    if Health.overall(rec) < 50 then w = w + Pressure.HURT end
    local hp = rec.hp
    if hp ~= nil then
        for i = 1, Health.N do
            local p = hp[i]
            if p ~= nil and p.bl ~= nil and p.ba == nil then
                w = w + Pressure.BLEED
                break
            end
        end
        if Fight.freshBite(rec) then w = w + Pressure.BITE end
    end
    return w
end

Pressure.carryHook = nil
function Pressure.carries(rec, body)
    local h = Fight.weapon(rec.id, body)
    if h == nil then return Pressure.HANDS end
    if h.gun and Pressure.carryHook ~= nil then
        local c = HN.tryOnce("pressure.carryHook", Pressure.carryHook, rec, body, h)
        if c ~= nil then return c end
    end
    local c = Pressure.ARMED + Fight.weaponLevel(rec) * Pressure.SKILL
    if Fight.reach(rec, h) >= Pressure.LONG_REACH then c = c + Pressure.LONG end
    c = c + math.min((rec.kills or 0) * Pressure.KILLS, Pressure.KILLS_MAX)
    if h.item:getCondition() <= h.item:getConditionMax() * Pressure.WORN_AT then c = c - Pressure.WORN end
    return c
end

function Pressure.shaken(rec)
    local s = rec.shk
    if s == nil then return 0 end
    local v = s.v - (Flee.worldMinutes() - s.at) / 60 * Pressure.SHAKE_FADE * Pressure.sheds(rec)
    if v < 1 then
        rec.shk = nil
        return 0
    end
    return math.min(v, Pressure.SHAKE_MAX)
end

function Pressure.shakeFrom(rec, peak, broke)
    if Traits.has(rec, "base:desensitized") then return 0 end
    local past = peak - (Pressure.lines(Pressure.takes(rec)))
    if past <= 0 then return 0 end
    return (past * Pressure.SHAKE + (broke and Pressure.SHAKE_BROKE or 0)) * Pressure.builds(rec)
end

local function settle(rec, st)
    local left = Pressure.shakeFrom(rec, st.prPeak, st.prPeakBroke)
    st.prPeak, st.prPeakBroke = nil, nil
    if left < Pressure.SHAKE_MIN then return end
    local v = math.min(Pressure.shaken(rec) + left, Pressure.SHAKE_MAX)
    rec.shk = { v = HN.round(v * 10) / 10, at = Flee.worldMinutes() }
    if not Pressure.quiet then HN.log(Store.fullName(rec) .. " is " .. Pressure.shakenText(rec)) end
end

function Pressure.shakenText(rec)
    local v = Pressure.shaken(rec)
    if v <= 0 then return nil end
    return "shaken by a bad fight (" .. HN.round(v) .. " of " .. Pressure.SHAKE_MAX .. ", gone in about " ..
        HN.round(v / (Pressure.SHAKE_FADE * Pressure.sheds(rec))) .. " game hours)"
end

function Pressure.floor(rec)
    local v = Pressure.shaken(rec)
    if v <= 0 then return 0 end
    local _, _, down = Pressure.lines(Pressure.takes(rec))
    return math.max(0, math.min(v, down - Pressure.SHAKE_ROOM))
end

function Pressure.ways(body)
    local here = body:getCurrentSquare()
    if here == nil then return 8 end
    local x, y, z = body:getX(), body:getY(), here:getZ()
    local seen, cell, open = Pressure.seen, getCell(), 0
    for dx = -1, 1 do
        for dy = -1, 1 do
            if dx ~= 0 or dy ~= 0 then
                local len = math.sqrt(dx * dx + dy * dy)
                local ok = true
                for i = 1, seen.n do
                    local zx, zy = seen.x[i] - x, seen.y[i] - y
                    if (zx * dx + zy * dy) / len > Pressure.WAY_COS * math.sqrt(zx * zx + zy * zy) then ok = false end
                end
                local from = here
                for i = 1, ok and Pressure.WAY_TILES or 0 do
                    local sq = cell:getGridSquare(here:getX() + dx * i, here:getY() + dy * i, z)
                    if sq == nil or not sq:isFree(false) or (from:isBlockedTo(sq) and not from:isHoppableTo(sq)) then
                        ok = false
                        break
                    end
                    from = sq
                end
                if ok then open = open + 1 end
            end
        end
    end
    if open == 0 and here:getRoom() ~= nil then open = 1 end
    return open
end

function Pressure.inTheWay(body, tx, ty)
    local seen, x, y = Pressure.seen, body:getX(), body:getY()
    local gx, gy = tx + 0.5 - x, ty + 0.5 - y
    local g = math.sqrt(gx * gx + gy * gy)
    for i = 1, seen.n do
        local zx, zy = seen.x[i] - x, seen.y[i] - y
        local d = math.sqrt(zx * zx + zy * zy)
        if HN.dist2(seen.x[i], seen.y[i], tx + 0.5, ty + 0.5) <= Pressure.WANT_NEAR * Pressure.WANT_NEAR then return true end
        if d <= g and zx * gx + zy * gy >= Pressure.WAY_COS * d * g then return true end
    end
    return false
end

function Pressure.reasons(body, rec, st, now)
    local why, n = st.prFor, 0
    if why == nil then why = {} st.prFor = why end
    for i = #why, 1, -1 do why[i] = nil end
    local function on(amount, word)
        n = n + amount
        why[#why + 1] = word
    end
    st.prWays = Pressure.ways(body)
    if Pressure.WAYS[st.prWays] ~= nil then
        on(Pressure.WAYS[st.prWays], st.prWays == 0 and "no way out" or ("only " .. st.prWays .. (st.prWays == 1 and " way out" or " ways out")))
    end
    local _, legs = Pressure.limbs(rec)
    if legs > 0 then on(Pressure.STUCK, "hurt legs, no running") end
    if (st.breathLv or 0) >= 3 then on(Pressure.STUCK, "too winded to run") end
    if Pressure.seen.fast then on(Pressure.STUCK, "they are faster") end
    for i = 1, #Pressure.WANTS do
        local w = Pressure.WANTS[i]
        local pts = Pressure.WANT[Needs.level(rec, w.need)]
        if pts ~= nil then
            local g = st.goal
            if g == nil or g.goal == nil or g.goal.need ~= w.need then
                on(pts * Pressure.WANT_LATER, w.word .. " soon")
            elseif g.tx ~= nil and Pressure.inTheWay(body, g.tx, g.ty) then
                on(pts, w.word .. " beyond them")
            else
                on(pts * Pressure.WANT_OFF, w.word)
            end
        end
    end
    if st.fetch ~= nil then on(Pressure.WANT_THING, "a thing they want") end
    local _, with = Pressure.company(rec, st, body, now)
    if with > 0 then on(Pressure.WITH * with, "not alone") end
    for i = 1, #Pressure.more do HN.tryOnce("pressure.more" .. i, Pressure.more[i], body, rec, st, now, on) end
    return n
end
Pressure.WANTS = { { need = "thirst", word = "water" }, { need = "hunger", word = "food" }, { need = "fatigue", word = "a place to sleep" } }

Pressure.more = {}

function Pressure.need(body, rec, st, now)
    if st.prNeed ~= nil and now - st.prNeedAt < Pressure.NEED_MS then return st.prNeed end
    local more = Pressure.reasons(body, rec, st, now)
    st.prNeedAt, st.prStake = now, 1 + more * Pressure.STAKE
    st.prNeed = Pressure.DARE * Pressure.takes(rec) - Pressure.shaken(rec) * Pressure.SHAKE_DARE + more
    return st.prNeed
end

function Pressure.futile(rec, st)
    local t = Pressure.seen.toughMax
    if t <= 1 then return 0 end
    return Pressure.FUTILE * (t - 1)
end

function Pressure.cost(body, rec, st, now)
    return Pressure.seen.full + Pressure.hurt(rec) + Pressure.around(body, rec, st, now) - Pressure.carries(rec, body)
        + Pressure.futile(rec, st)
end

local friends, fromX, fromY = 0, 0, 0
local function addFriend(x, y)
    if HN.dist2(fromX, fromY, x, y) <= Pressure.FRIEND_R * Pressure.FRIEND_R then friends = friends + 1 end
end
function Pressure.company(rec, st, body, now)
    if body == nil then return 1, 0 end
    friends, fromX, fromY = 0, body:getX(), body:getY()
    if Flee.trustPlayer[rec.id] and st.seesPlayer and st.seenX ~= nil then addFriend(st.seenX, st.seenY) end
    if Flee.alliesHook ~= nil then HN.tryOnce("pressure.allies", Flee.alliesHook, rec, st, now, addFriend) end
    return math.max(1 - friends * Pressure.FRIEND, Pressure.FRIEND_MIN), friends
end

function Pressure.limbs(rec)
    local hp, arms, legs = rec.hp, 0, 0
    if hp == nil then return 0, 0 end
    for i = 1, Health.N do
        local p = hp[i]
        if p ~= nil and (p.h or 100) < Pressure.LIMB_AT then
            if i <= 6 then arms = 1 elseif i >= 12 then legs = 1 end
        end
    end
    return arms + legs, legs
end

function Pressure.speed(rec, st, body, now)
    local moods = (st.breathLv or 0) + Needs.level(rec, "fatigue") + Carry.level(rec)
    local half = Needs.level(rec, "hunger") + Needs.level(rec, "thirst")
    local company = Pressure.company(rec, st, body, now)
    local k = Pressure.speedOf(Panic.level(st), moods, half, company)
    k = k * (1 + (Pressure.limbs(rec)) * Pressure.LIMB) * (1 - math.min(st.panicMonths or 0, Pressure.MONTHS_MAX) * Pressure.MONTH)
    if st.prDark and company >= 1 then k = k * Pressure.NIGHT_ALONE end
    if k > Pressure.SPEED_TOP then k = Pressure.SPEED_TOP end
    return k
end

function Pressure.reset(st)
    st.pr, st.prAt, st.prBand, st.prBandAt, st.prBroke = 0, nil, 0, nil, nil
    st.prW, st.prC, st.prK, st.prRate, st.prAfter, st.prKnown = nil, nil, nil, nil, nil, nil
    st.prWhy, st.prDark, st.prGap, st.gapping, st.loudAt = nil, nil, nil, nil, nil
    st.prRest, st.prRestN, st.prRestOff, st.prRestB, st.prRestT = nil, nil, nil, nil, nil
    st.prPeak, st.prPeakBroke = nil, nil
    st.prNeed, st.prNeedAt, st.prStake, st.prFor, st.prWays, st.prCost = nil, nil, nil, nil, nil, nil
end

function Pressure.value(st) return st.pr or 0 end
function Pressure.band(st) return st.prBand or 0 end

local function setBand(rec, st, now)
    if (st.pr or 0) > (st.prPeak or 0) then st.prPeak = st.pr end
    local band = st.prBand or 0
    local held = Pressure.HOLD_MS
    if st.prBandAt ~= nil then held = now - st.prBandAt end
    local takes = Pressure.takes(rec) * (st.prStake or 1)
    takes = takes * (1 + Grey.line(rec, st, "fight.lines", Pressure.LINES_GREY, now))
    local nb = Pressure.bandFor(st.pr or 0, band, takes, held, st.prAfter or 0, not st.fleeing, st.prBroke == true)
    if band == 1 and nb == 0 and st.gapping and not st.prGap then return end
    if nb == band then return end
    st.prBand, st.prBandAt = nb, now
    if nb == 2 then st.prBroke, st.prPeakBroke = true, true elseif nb == 0 then st.prBroke = nil end
    if Pressure.quiet then return end
    local up1, up2 = Pressure.lines(takes)
    local name = Store.fullName(rec)
    if nb > band then
        local line = up1
        if nb == 2 then line = up2 end
        HN.dlog(name .. "'s pressure is " .. HN.round(st.pr) .. ", past their line of " .. HN.round(line) .. ": " .. Pressure.BANDS[nb] ..
            " (" .. Pressure.whyText(st) .. ")")
    else
        HN.dlog(name .. "'s pressure is down to " .. HN.round(st.pr) .. ": " .. Pressure.BANDS[nb])
    end
end

function Pressure.shut(rec, st)
    local sh = st.shelter
    return sh ~= nil and sh.stage ~= "going" and (sh.shut == true or sh.inside == true)
end

function Pressure.update(body, rec, st, now)
    if st.sz ~= nil then HN.tryOnce("sizeup.sweep", SizeUp.sweep, st, now) end
    local p = st.pr or 0
    if p <= 0 and (st.prBand or 0) == 0 then
        if st.prPeak ~= nil then settle(rec, st) end
        local last = Flee.newestSpot(st, now)
        if last == 0 or now - last > Flee.MEMORY_MS then
            st.prAt, st.prNeed, st.prStake = nil, nil, nil
            st.prRest, st.prRestN, st.prRestOff = nil, nil, nil
            st.zFast = nil
            return
        end
    end
    local dt = 0
    if st.prAt ~= nil then dt = (now - st.prAt) / 1000 end
    if dt < 0 then dt = 0 elseif dt > Pressure.MAX_GAP_S then dt = Pressure.MAX_GAP_S end
    st.prAt = now
    local w, known, after, best, any = Pressure.weigh(body, rec, st, now)
    st.zFast = nil
    if after > 0 and Pressure.seen.fastMax > 0 then st.zFast = Pressure.seen.fastMax end
    local carry, speed = 0, 1
    if known > 0 then
        w = w + Pressure.hurt(rec) + Pressure.around(body, rec, st, now)
        carry = Pressure.carries(rec, body)
        if w > carry then speed = Pressure.speed(rec, st, body, now) end
        if after > 0 then Pressure.need(body, rec, st, now) end
    elseif st.prWhy ~= nil then
        for i = #st.prWhy, 1, -1 do st.prWhy[i] = nil end
    end
    if (best == nil or best > Pressure.NEAR * Pressure.NEAR) and Pressure.shut(rec, st) then
        w, any = 0, false
        if st.prWhy ~= nil and known > 0 then st.prWhy[#st.prWhy + 1] = "a door shut between them" end
    end
    local rate = Pressure.rate(w - carry, known, best, any, speed, Pressure.builds(rec), Pressure.sheds(rec))
    p = p + rate * dt
    if p < 0 then p = 0 elseif p > 100 then p = 100 end
    if known > 0 and rec.shk ~= nil then
        local low = Pressure.floor(rec)
        if low > 0 and st.prWhy ~= nil then st.prWhy[#st.prWhy + 1] = "still shaken" end
        if p < low then p = low end
    end
    st.pr, st.prW, st.prC, st.prK, st.prRate, st.prAfter, st.prKnown = p, w, carry, speed, rate, after, known
    setBand(rec, st, now)
end

function Pressure.add(rec, st, what, now)
    local amt = Pressure.EVENTS[what]
    if amt == nil then return end
    now = now or HN.now()
    if Pressure.FIGHT_ONLY[what] then
        local last = Flee.newestSpot(st, now)
        if last == 0 or now - last > Flee.MEMORY_MS then return end
    end
    if amt > 0 then amt = amt * Pressure.builds(rec) else amt = amt * Pressure.sheds(rec) end
    local old = st.pr or 0
    local p = old + amt
    if p < 0 then p = 0 elseif p > 100 then p = 100 end
    if p == old then return end
    st.pr = p
    if not Pressure.quiet then
        local sign = ""
        if amt > 0 then sign = "+" end
        HN.dlog(Store.fullName(rec) .. ": pressure " .. sign .. HN.round(amt) .. " (" .. (Pressure.WORDS[what] or what) .. "), now " .. HN.round(p))
    end
    setBand(rec, st, now)
end

HN.fightNews = function(rec, st, what)
    if what == "kill" then rec.kills = (rec.kills or 0) + 1 end
    Pressure.add(rec, st, what)
end

function Pressure.worthText(st)
    local t = "needs it " .. HN.round((st.prNeed or 0) * 10) / 10
    if st.prFor ~= nil and #st.prFor > 0 then t = t .. " (" .. table.concat(st.prFor, ", ") .. ")" end
    return t .. " against a cost of " .. HN.round((st.prCost or 0) * 10) / 10
end

function Pressure.winded(rec, st) return (st.breathLv or 0) >= Pressure.REST_LV end
function Pressure.rested(rec, st) return (st.breathLv or 0) < 1 end
function Pressure.restWorth(rec, st, share, now)
    return share >= Pressure.REST_WORTH + Grey.line(rec, st, "fight.rest", Pressure.REST_GREY, now or HN.now())
end

function Pressure.restShare(rec, st, now)
    local secs = (now - (st.prRestT or now)) / 1000
    local quiet = Breath.perSecond(rec, st, nil, now)
    if secs <= 0 or quiet <= 0 then return 0 end
    return ((st.breath or 1) - (st.prRestB or 1)) / (quiet * secs)
end

local function restSay(rec, text)
    if not Pressure.quiet then HN.log(Store.fullName(rec) .. text) end
end

function Pressure.rest(body, rec, st, now, aft2)
    local hg = Fight.weapon(rec.id)
    if hg ~= nil and hg.gun then
        st.prRest = nil
        return nil
    end
    if Pressure.rested(rec, st) then
        if st.prRest ~= nil then restSay(rec, " has their breath back and is ready to fight") end
        st.prRest, st.prRestN, st.prRestOff, st.prRestB, st.prRestT = nil, nil, nil, nil, nil
        return nil
    end
    if (st.prBand or 0) == 2 or st.prBroke then
        st.prRest = nil
        return nil
    end
    if st.prRestOff then return nil end
    if st.prRest == nil then
        if not Pressure.winded(rec, st) then return nil end
        st.prRest, st.prRestB, st.prRestT = "go", st.breath or 1, now
        restSay(rec, " is too out of breath to fight and backs off to get it back")
    end
    if st.prRest == "stand" then
        local inR = Pressure.REST_IN
        if (st.prBand or 0) == 1 and Pressure.GAP_IN > inR then inR = Pressure.GAP_IN end
        if aft2 >= inR * inR then return true end
        st.prRestN = (st.prRestN or 0) + 1
        Pressure.add(rec, st, "norest", now)
        if (st.prBand or 0) == 2 then
            st.prRest = nil
            return nil
        end
        local share = Pressure.restShare(rec, st, now)
        local pct = HN.round(share * 100)
        if pct < 0 then pct = 0 end
        if not Pressure.restWorth(rec, st, share, now) then
            st.prRest, st.prRestOff = nil, true
            restSay(rec, " gets too little breath back for the trouble (" .. pct .. " in 100 of a quiet rest) and stops trying")
            return nil
        end
        st.prRest, st.prRestB, st.prRestT = "go", st.breath or 1, now
        restSay(rec, " has to make room again before their breath is back (that rest was worth " .. pct .. " in 100 of a quiet one)")
    end
    local to = Pressure.REST_TO + Grey.line(rec, st, "fight.restTo", Pressure.REST_TO_GREY, now)
    if aft2 >= to * to then
        st.prRest = "stand"
        restSay(rec, " stops to get their breath back, " .. HN.round(math.sqrt(aft2)) .. " tiles from the nearest one")
        return true
    end
    return false, to + 0.5
end

function Pressure.judge(body, rec, st, now, after, aft2)
    local many = math.floor(Pressure.carries(rec, body) + (st.prNeed or Pressure.DARE * Pressure.takes(rec)))
    if after == 0 then return false, many, "none of them is after them" end
    local resting, room = Pressure.rest(body, rec, st, now, aft2)
    if resting == true then return true, many end
    if resting == false then return false, many, "out of breath: making room to rest", room end
    local band = st.prBand or 0
    if band == 2 or st.prBroke then
        st.prGap = nil
        return false, many, "it is too much for them (pressure " .. HN.round(st.pr or 0) .. ")"
    end
    if band == 1 then
        local to = Pressure.GAP_TO + Grey.line(rec, st, "fight.gap", Pressure.GAP_GREY, now)
        if aft2 >= to * to then st.prGap = true
        elseif aft2 < Pressure.GAP_IN * Pressure.GAP_IN then st.prGap = nil end
        if st.prGap then return true, many end
        return false, many, "making distance (pressure " .. HN.round(st.pr or 0) .. ")", to + 0.5
    end
    st.prGap = nil
    if st.stand and not st.prAgain then return true, many end
    st.prAgain = nil
    Pressure.weigh(body, rec, st, now)
    local need, cost = Pressure.need(body, rec, st, now), Pressure.cost(body, rec, st, now)
    st.prCost = cost
    many = math.floor(Pressure.carries(rec, body) + need)
    local close = Grey.close(need - cost, Pressure.STAND_GREY) and not Grey.exact
    st.prClose = close or nil
    if Grey.under(rec, st, "fight.stand", need - cost, Pressure.STAND_GREY, now) then
        local wont = ""
        if Pressure.seen.toughMax >= 1 + SizeUp.NOTABLE then
            wont = " (one of them takes " .. HN.round(Pressure.seen.toughMax * 10) / 10 .. " times what puts most down)"
        end
        return false, many, "not worth it" .. (close and ", a close call: " or ": ") .. Pressure.worthText(st) .. wont
    end
    return true, many
end
Fight.judge = Pressure.judge

local function two(v) return HN.round(v * 100) / 100 end
local function one(v) return HN.round(v * 10) / 10 end

function Pressure.describe(st)
    local t = "pressure " .. HN.round(st.pr or 0)
    local band = st.prBand or 0
    if band > 0 then t = t .. " (" .. Pressure.BANDS[band] .. ")" end
    return t
end

function Pressure.makeText(rec)
    local takes = Pressure.takes(rec)
    local up1, up2 = Pressure.lines(takes)
    return "takes x" .. two(takes) .. ", builds x" .. two(Pressure.builds(rec)) .. ", sheds x" .. two(Pressure.sheds(rec)) ..
        " (lines at " .. HN.round(up1) .. " and " .. HN.round(up2) .. ")" ..
        (rec.shk ~= nil and Pressure.shakenText(rec) ~= nil and ("; " .. Pressure.shakenText(rec)) or "")
end

function Pressure.whyText(st)
    if st.prRate == nil then return "nothing weighed yet" end
    local t = (st.prKnown or 0) .. " zombie(s) known, " .. (st.prAfter or 0) .. " after them: weight " .. two(st.prW or 0) ..
        " against " .. two(st.prC or 0)
    if (st.prK or 1) ~= 1 then t = t .. ", x" .. two(st.prK) .. " faster" end
    local sign = ""
    if st.prRate > 0 then sign = "+" end
    t = t .. ", " .. sign .. one(st.prRate) .. " a second"
    if st.prWhy ~= nil and #st.prWhy > 0 then t = t .. "; " .. table.concat(st.prWhy, ", ") end
    return t
end

function Pressure.selfTest(body, rec, st)
    local lines, ok, n = {}, 0, 0
    local function step(what, fn)
        n = n + 1
        Pressure.quiet = true
        local good, res, detail = pcall(fn)
        Pressure.quiet = false
        local tail = ""
        if detail ~= nil then tail = " (" .. tostring(detail) .. ")" end
        if good and res == true then
            ok = ok + 1
            lines[#lines + 1] = "pressure test " .. n .. " ok: " .. what .. tail
        elseif good then
            lines[#lines + 1] = "pressure test " .. n .. " FAIL: " .. what .. " (" .. tostring(res) .. ")"
        else
            lines[#lines + 1] = "pressure test " .. n .. " ERROR: " .. what .. " (" .. tostring(res) .. ")"
        end
    end
    local function near(a, b) return math.abs(a - b) < 0.001 end
    local function copy(t, b, s) return { id = "pressureTest", first = "Test", last = "Copy", pr = { t = t or 50, b = b or 50, s = s or 50 } } end
    local armed, hands = Pressure.ARMED, Pressure.HANDS
    local now = HN.now()
    step("one zombie close: it eases off for an armed person, and builds for bare hands", function()
        local a = Pressure.rate(1 - armed, 1, 1, true, 1, 1, 1)
        local b = Pressure.rate(1 - hands, 1, 1, true, 1, 1, 1)
        if not near(a, -Pressure.FALL) or not near(b, Pressure.RISE * 0.5) then return a .. ", " .. b end
        return true, "armed " .. a .. " a second, bare hands +" .. b
    end)
    step("more zombies, more pressure: two close build slowly, five close break them in seconds", function()
        local r2, r5 = Pressure.rate(2 - armed, 2, 1, true, 1, 1, 1), Pressure.rate(5 - armed, 5, 1, true, 1, 1, 1)
        local t2, t5 = Pressure.timeTo(Pressure.UP[1], r2), Pressure.timeTo(Pressure.UP[2], r5)
        if not near(r2, 3) or not near(r5, 21) or t5 >= 5 or t2 <= 10 then return r2 .. ", " .. r5 end
        return true, "two: the first line in " .. one(t2) .. " s; five: broken in " .. one(t5) .. " s"
    end)
    step("panic builds it fastest: Nervous x1.25, Alarmed x1.5, Frightened x2, Terrified x3", function()
        local S = Pressure.speedOf
        if not near(S(0, 0, 0), 1) or not near(S(1, 0, 0), 1.25) or not near(S(2, 0, 0), 1.5) or not near(S(3, 0, 0), 2) or not near(S(4, 0, 0), 3) then return "speeds" end
        local calm, terr = Pressure.rate(0.5, 2, 1, true, S(0, 0, 0), 1, 1), Pressure.rate(0.5, 2, 1, true, S(4, 0, 0), 1, 1)
        if not near(terr, calm * 3) then return calm .. ", " .. terr end
        if not near(Pressure.rate(-0.5, 1, 1, true, S(4, 0, 0), 1, 1), -Pressure.FALL) then return "falling changed" end
        return true, "two close: calm +" .. calm .. " a second, Terrified +" .. terr
    end)
    step("other bad moodles: a tenth faster for each level; hunger and thirst half that", function()
        local a, b = Pressure.speedOf(0, 3, 0), Pressure.speedOf(0, 0, 2)
        if not near(a, 1.3) or not near(b, 1.1) or not near(Pressure.speedOf(3, 2, 0), 2.4) then return a .. ", " .. b end
        return true
    end)
    step("things that happen land at once: bitten +30, a kill 15 off, kept between 0 and 100", function()
        local c, s = copy(), {}
        Pressure.reset(s)
        Pressure.add(c, s, "bitten", now)
        local a = s.pr
        Pressure.add(c, s, "kill", now)
        local b = s.pr
        Pressure.add(c, s, "kill", now); Pressure.add(c, s, "kill", now)
        local low = s.pr
        for i = 1, 5 do Pressure.add(c, s, "bitten", now) end
        if not near(a, 30) or not near(b, 15) or low ~= 0 or s.pr ~= 100 then return a .. ", " .. b .. ", " .. low .. ", " .. s.pr end
        return true
    end)
    step("the lines: up at 40 and 70, back down only under 30 and 50, so nobody flickers", function()
        local B = Pressure.bandFor
        local long = Pressure.HOLD_MS
        if B(39, 0, 1, long, 1, true, false) ~= 0 or B(40, 0, 1, long, 1, true, false) ~= 1 then return "up at 40" end
        if B(35, 1, 1, long, 1, true, false) ~= 1 or B(29, 1, 1, long, 1, true, false) ~= 0 then return "down under 30" end
        if B(70, 1, 1, 0, 1, true, false) ~= 2 then return "up at 70, never held back" end
        if B(60, 2, 1, long, 0, true, true) ~= 2 or B(49, 2, 1, long, 0, true, true) ~= 1 then return "down under 50" end
        if B(10, 2, 1, long, 1, true, true) ~= 2 then return "broken stays while one is after them" end
        return true
    end)
    step("coming down, a band is kept 1.5 seconds; one who broke holds again only once calm", function()
        local B = Pressure.bandFor
        if B(10, 1, 1, Pressure.HOLD_MS - 1, 0, true, false) ~= 1 or B(10, 1, 1, Pressure.HOLD_MS, 0, true, false) ~= 0 then return "kept" end
        if B(10, 1, 1, 99999, 0, false, true) ~= 1 or B(10, 1, 1, 99999, 0, true, true) ~= 0 then return "calm" end
        return true
    end)
    step("it falls 4 a second, 8 once they have a gap, 10 when they know of none", function()
        local a, b, c = Pressure.rate(-1, 1, 4, true, 1, 1, 1), Pressure.rate(-1, 1, Pressure.GAP * Pressure.GAP, true, 1, 1, 1), Pressure.rate(0, 0, nil, false, 1, 1, 1)
        if not near(a, -4) or not near(b, -8) or not near(c, -10) then return a .. ", " .. b .. ", " .. c end
        return true
    end)
    step("people differ: the same fight breaks one in seconds and another much later", function()
        local steady, jumpy = copy(100, 0, 100), copy(0, 100, 0)
        local _, upS = Pressure.lines(Pressure.takes(steady))
        local _, upJ = Pressure.lines(Pressure.takes(jumpy))
        local tS = Pressure.timeTo(upS, Pressure.rate(1.5, 3, 1, true, 1, Pressure.builds(steady), Pressure.sheds(steady)))
        local tJ = Pressure.timeTo(upJ, Pressure.rate(1.5, 3, 1, true, 1, Pressure.builds(jumpy), Pressure.sheds(jumpy)))
        if not near(upS, 91) or not near(upJ, 49) or not near(tS, 91 / 4.5) or not near(tJ, 49 / 13.5) then return upS .. ", " .. upJ .. ", " .. tS .. ", " .. tJ end
        local a, b = {}, {}
        Pressure.reset(a); Pressure.reset(b)
        Pressure.add(steady, a, "bitten", now); Pressure.add(jumpy, b, "bitten", now)
        if not near(a.pr, 15) or not near(b.pr, 45) then return a.pr .. ", " .. b.pr end
        return true, "three close: one breaks in " .. one(tJ) .. " s, the other in " .. one(tS) .. " s"
    end)
    step("a bad fight leaves them shaken: nearer their lines next time, and it fades", function()
        local c, s = copy(), {}
        Pressure.reset(s)
        s.pr = 60
        Pressure.add(c, s, "bitten", now)
        s.pr, s.prBand, s.prBroke = 0, 0, nil
        Pressure.update(body, c, s, now)
        local v = Pressure.shaken(c)
        if not near(v, 23.5) or not near(Pressure.floor(c), 23.5) then return "left " .. v end
        c.shk.at = c.shk.at - 5 * 60
        local later = Pressure.shaken(c)
        c.shk.at = c.shk.at - 10 * 60
        if not near(later, 13.5) or Pressure.shaken(c) ~= 0 then return "after 5 hours " .. later end
        local d, u = copy(), {}
        Pressure.reset(u)
        u.prPeak = 39
        Pressure.update(body, d, u, now)
        if d.shk ~= nil then return "a small fight left something" end
        return true, "broken at 90: " .. v .. ", 5 hours later " .. later
    end)
    step("a runner and a tough one in the crowd weigh more: the same three bring them to their line sooner", function()
        local T = SizeUp.threat
        local runner, tough = T(SizeUp.RUNNER, 1), T(0, 2)
        if not near(T(0, 1), 1) or not near(runner, 1.5) or not near(tough, 1.5) or not near(T(SizeUp.RUNNER, 2), 2.25) then return runner .. ", " .. tough end
        local plain = Pressure.timeTo(Pressure.UP[1], Pressure.rate(3 - armed, 3, 1, true, 1, 1, 1))
        local mixed = Pressure.timeTo(Pressure.UP[1], Pressure.rate(1 + runner + tough - armed, 3, 1, true, 1, 1, 1))
        if not near(plain, 40 / 9) or not near(mixed, 40 / 15) then return plain .. ", " .. mixed end
        return true, "three ordinary ones: the first line in " .. one(plain) .. " s; one of them a runner and one tough: " .. one(mixed) .. " s"
    end)
    step(Store.fullName(rec) .. "'s own make-up and fights can be read", function()
        local takes, builds = Pressure.takes(rec), Pressure.builds(rec)
        local up1, up2 = Pressure.lines(takes)
        local carry, speed = Pressure.HANDS, 1
        if body ~= nil then carry, speed = Pressure.carries(rec, body), Pressure.speed(rec, st) end
        local parts = {}
        for _, k in ipairs({ 1, 3, 5 }) do
            local rate = Pressure.rate(k - carry, k, 1, true, speed, builds, 1)
            if rate <= 0 then
                parts[#parts + 1] = k .. " close: it eases off"
            else
                parts[#parts + 1] = k .. " close: making distance in " .. one(Pressure.timeTo(up1, rate)) .. " s, broken in " .. one(Pressure.timeTo(up2, rate)) .. " s"
            end
        end
        return true, Pressure.describe(st) .. " now; " .. Pressure.makeText(rec) .. "; can carry " .. two(carry) .. "; " .. table.concat(parts, "; ")
    end)
    lines[#lines + 1] = "PRESSURE TEST: " .. ok .. " of " .. n .. " OK (" .. Store.fullName(rec) .. ")"
    return lines
end

return Pressure
