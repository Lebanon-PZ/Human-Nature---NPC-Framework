local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Traits = require "HumanNature/HN_Traits"
local Dice = require "HumanNature/HN_Dice"
local Places = require "HumanNature/HN_Places"
local Goals = require "HumanNature/HN_Goals"
local Walk = require "HumanNature/HN_Walk"
local Body = require "HumanNature/HN_Body"
local Grudge = require "HumanNature/HN_Grudge"
local Meet = require "HumanNature/HN_Meet"
local Bond = require "HumanNature/HN_Bond"
local Party = require "HumanNature/HN_Party"
local Mood = require "HumanNature/HN_Mood"
local Past = require "HumanNature/HN_Past"
local Folk = require "HumanNature/HN_Folk"
local Flow = require "HumanNature/HN_Flow"
local Band = require "HumanNature/HN_Band"
local WalkUp = require "HumanNature/HN_WalkUp"
local Chat = require "HumanNature/HN_Chat"
local Thread = require "HumanNature/HN_Thread"
local Talk = require "HumanNature/HN_Talk"

local Heart = {}
HN.Heart = Heart

Heart.ON = true
Heart.WEEK = 7
Heart.DAYS, Heart.WARY, Heart.DAYS_MOST = 21, 1.1, 90
Heart.WIDOW = 1.5
Heart.NEVER = 0.1
Heart.SUIT = 40
Heart.OTHER, Heart.SAME = 0.87, 0.06
Heart.BASE, Heart.LOVE, Heart.LOVE_MOST, Heart.WELL = 20, 0.5, 60, 0.3
Heart.GRIEF, Heart.FEAR = 0.5, 1
Heart.FOND, Heart.YES = 36, 45
Heart.SHY = 0.2
Heart.HELD = 5
Heart.AWKWARD = 4 * 1440
Heart.AGAIN = 14 * 1440
Heart.PRESS = 4
Heart.HURT, Heart.HURT_BAD, Heart.BADLY = 18, 32, 5
Heart.GLAD, Heart.WITH, Heart.STIFF = 8, 12, 14
Heart.WAITS = 30 * 1440
Heart.KEEP = 12
Heart.SCORE, Heart.R0, Heart.R, Heart.STAY_MS, Heart.EVERY = 14, 5, 25, 120000, 60
Heart.ALONE = 5
Heart.more = nil
Heart.testing = false
Heart.last = nil

local function pe(rec, what) return Traits.personality(rec, what) end
local function you(who) return Store.get(who) == nil end
local function player(who)
    local p = getSpecificPlayer(0)
    return p ~= nil and Grudge.key(p) == who and p or nil
end
local function name(who) local r = Store.get(who) return r ~= nil and Store.fullName(r) or "you" end
local function female(who)
    local r = Store.get(who)
    if r ~= nil then return r.female == true end
    local p = player(who)
    return p ~= nil and p:isFemale() == true
end
local function of(rec)
    if rec.heart == nil then rec.heart = {} end
    return rec.heart
end
local function did(a, b, what, why) Heart.last = { a = a, b = b, what = what, why = why, at = HN.now() } end

function Heart.leans(rec)
    local r = Dice.for01(rec, "heart.lean", 1)
    return r < Heart.OTHER and "other" or r < Heart.OTHER + Heart.SAME and "same" or "both"
end
function Heart.drawn(rec, who)
    local l = Heart.leans(rec)
    if l == "both" then return true end
    return (female(who) == (rec.female == true)) == (l == "same")
end

function Heart.suit(rec, who)
    local o = Store.get(who)
    local a, b = tostring(rec.id), tostring(who)
    if b < a then a, b = b, a end
    local v = Dice.roll01(a .. "|heart|" .. b) * 100
    local n = o ~= nil and 0.5 or 1
    v = v + (pe(rec, "kindness") - 50) * 0.2 * n - math.max(0, pe(rec, "loner") - 50) * 0.3 * n
    if o ~= nil then
        v = v + (pe(o, "kindness") - 50) * 0.2 * n - math.max(0, pe(o, "loner") - 50) * 0.3 * n
        v = v - math.max(0, pe(rec, "temper") - 50) * math.max(0, pe(o, "temper") - 50) / 60
    end
    return v
end

local function blood(rec, who)
    local k = Band.kin(rec, who)
    return k == "sibling" or k == "cousin"
end
function Heart.with(rec)
    local h = rec.heart
    if h ~= nil and h.w ~= nil then return h.w end
    if h ~= nil and h.over then return nil end
    for id, k in pairs(rec.kin or {}) do if k == "partner" and Store.get(id) ~= nil then return id end end
    return nil
end
function Heart.yours(key)
    for id, r in pairs(Store.records()) do if r.heart ~= nil and r.heart.w == key then return id end end
    return nil
end
local function partner(who)
    local o = Store.get(who)
    if o ~= nil then return Heart.with(o) end
    return Heart.yours(who)
end

function Heart.widowed(rec) return rec.heart ~= nil and rec.heart.lost ~= nil or Past.lost(rec) == "partner" end
function Heart.never(rec) return Heart.widowed(rec) and Dice.for01(rec, "heart.never", 1) < Heart.NEVER end
function Heart.held(rec, who)
    if rec.held ~= nil or Bond.fear(rec, who) >= Heart.HELD then return true end
    local p = rec.party
    if p ~= nil and p.lost == nil and p.why == "fear" and p.w == who then return true end
    return rec.hh ~= nil and rec.hhWhy == "fear" and Party.kin(rec, who)
end

function Heart.days(rec, who) return rec.heart ~= nil and rec.heart.d ~= nil and rec.heart.d[who] or 0 end
function Heart.needs(rec)
    local n = Heart.DAYS + math.max(0, 75 - pe(rec, "trust")) * Heart.WARY
    if Heart.widowed(rec) then n = n * Heart.WIDOW end
    return math.min(Heart.DAYS_MOST, n)
end
function Heart.sum(rec, who)
    local v = Heart.BASE + Heart.LOVE * math.min(Heart.LOVE_MOST, Bond.love(rec, who)) + Heart.WELL * (Heart.suit(rec, who) - 50)
    v = v * math.min(1, Heart.days(rec, who) / Heart.needs(rec))
    v = v - Mood.grieving(rec) * Heart.GRIEF - Bond.fear(rec, who) * Heart.FEAR
    if Heart.more ~= nil then v = v + (HN.tryOnce("heart.more", Heart.more, rec, who) or 0) end
    return v
end
function Heart.could(rec, who)
    return who ~= rec.id and not blood(rec, who) and Heart.drawn(rec, who) and Heart.suit(rec, who) >= Heart.SUIT and not Heart.never(rec)
end
function Heart.fond(rec, who)
    if not Heart.ON or Heart.days(rec, who) < Heart.WEEK then return false end
    if Heart.with(rec) ~= nil or not Bond.friend(rec, who) or not Heart.could(rec, who) or Heart.held(rec, who) then return false end
    return Heart.sum(rec, who) >= Heart.FOND
end
function Heart.whom(rec)
    local w = Heart.with(rec)
    if w ~= nil then return w end
    local best, bv = nil, nil
    for who in pairs(rec.heart ~= nil and rec.heart.d or {}) do
        if Heart.fond(rec, who) then
            local v = Heart.sum(rec, who)
            if bv == nil or v > bv or v == bv and tostring(who) < tostring(best) then best, bv = who, v end
        end
    end
    return best
end

function Heart.hour(rec, now)
    if not Heart.ON then return end
    now = now or Places.now()
    local h = rec.heart
    if h ~= nil and h.w ~= nil and h.mine ~= true and Store.get(h.w) == nil then
        h.gone = h.gone or now
        if now - h.gone > Heart.WAITS then h.w, h.at, h.gone, h.lost = nil, nil, nil, now end
    end
    if h ~= nil and h.was ~= nil and h.w == nil then
        local o, m = Store.get(h.was), Meet.met(rec, h.was)
        if o ~= nil and m ~= nil and m.l > h.lost then
            if o.heart ~= nil and o.heart.w == rec.id then h.w, h.at = o.id, o.heart.at end
            h.was, h.lost, h.over = nil, nil, nil
        end
    end
    if rec.gr == nil then return end
    local day = math.floor(now / 1440)
    if h ~= nil and h.day == day then return end
    local n = 0
    for who in pairs(h ~= nil and h.d or {}) do n = n + 1 if rec.gr[who] == nil then h.d[who] = nil n = n - 1 end end
    for who in pairs(rec.gr) do
        if Bond.friend(rec, who) and not blood(rec, who) then
            local m = Meet.met(rec, who)
            if Party.kin(rec, who) or m ~= nil and now - m.l <= 1440 then
                h = of(rec)
                h.d = h.d or {}
                if h.d[who] ~= nil or n < Heart.KEEP then
                    if h.d[who] == nil then n = n + 1 end
                    h.d[who] = (h.d[who] or 0) + 1
                end
            end
        end
    end
    if h ~= nil then h.day = day end
end
function Heart.step(rec, st, now)
    if st.heartAt == nil then st.heartAt = now + 10000 end
    if now < st.heartAt then return end
    st.heartAt = now + 30000
    local min = Places.now()
    if st.heartMin ~= nil and min - st.heartMin < 60 then return end
    st.heartMin = min
    Heart.hour(rec, min)
end

local function told(rec, who) return rec.heart ~= nil and rec.heart.no ~= nil and rec.heart.no[who] or nil end
function Heart.awkward(rec, who)
    local n = told(rec, who)
    return n ~= nil and not (n.me and n.why == "soon" and you(who)) and Places.now() - n.at < Heart.AWKWARD * (0.6 + pe(rec, "pride") / 125)
end
function Heart.pressing(rec, who)
    local n = told(rec, who)
    return n ~= nil and not n.me and Places.now() - n.at < Heart.AGAIN
end

function Heart.answer(rec, who)
    if Heart.with(rec) ~= nil then return false, "taken" end
    if partner(who) ~= nil then return false, "yours" end
    if Heart.held(rec, who) then return false, "held" end
    if not Heart.could(rec, who) then return false, Heart.never(rec) and "never" or "friend" end
    local days, needs = Heart.days(rec, who), Heart.needs(rec)
    if days < Heart.WEEK then return false, "soon" end
    if Heart.sum(rec, who) >= Heart.YES then return true end
    if Mood.grieving(rec) * Heart.GRIEF >= 8 then return false, "grief" end
    if days < needs then return false, "soon" end
    return false, "not"
end

function Heart.dares(rec, who)
    if not Heart.fond(rec, who) or partner(who) ~= nil or told(rec, who) ~= nil and Places.now() - told(rec, who).at < Heart.AGAIN * 2 then return false end
    local o = Store.get(who)
    if o ~= nil and Heart.held(o, rec.id) then return false end
    return Heart.sum(rec, who) >= Heart.YES + ((50 - pe(rec, "nerve")) + (pe(rec, "pride") - 50) * 0.5) * Heart.SHY
end

function Heart.begin(rec, who)
    local now, o = Places.now(), Store.get(who)
    if Heart.with(rec) ~= nil or partner(who) ~= nil then return false end
    for _, x in ipairs({ { rec, who }, { o, rec.id } }) do
        if x[1] ~= nil then
            local h = of(x[1])
            local was = h.was ~= nil and Store.get(h.was) or nil
            if was ~= nil and was.heart ~= nil and was.heart.w == x[1].id then was.heart.w, was.heart.at = nil, nil end
            h.w, h.at, h.over, h.mine, h.was = x[2], now, nil, you(x[2]) or nil, nil
            if h.no ~= nil then h.no[x[2]] = nil end
            local m = Mood.of(x[1])
            m.un, m.lo = math.max(0, m.un - 25), 0
            Goals.news(x[1].id)
        end
    end
    did(rec.id, who, "together")
    HN.log(Store.fullName(rec) .. " and " .. name(who) .. " are together now")
    return true
end

local function note(rec, who, why, me)
    local h = of(rec)
    h.no = h.no or {}
    local old = h.no[who]
    h.no[who] = { at = Places.now(), n = (old ~= nil and old.n or 0) + 1, why = why, me = me or nil }
end
function Heart.turnedDown(rec, who, why, bad)
    note(rec, who, why, true)
    local m = Mood.of(rec)
    m.un = math.min(100, m.un + (bad and Heart.HURT_BAD or Heart.HURT) * (0.6 + pe(rec, "pride") / 125))
    if bad then Grudge.add(rec, who, Heart.BADLY * Bond.forgive(rec, who), nil, { k = "struck", what = "how they were turned down" }) end
    did(rec.id, who, "turned down", why)
    HN.log(Store.fullName(rec) .. " told " .. name(who) .. " how they feel, and was turned down (" .. tostring(why) .. (bad and ", badly" or "") .. ")")
end
function Heart.refuses(rec, who, why)
    if Heart.pressing(rec, who) then Heart.pressed(rec, who) end
    note(rec, who, why)
    did(who, rec.id, "refused", why)
    HN.log(Store.fullName(rec) .. " says no to " .. name(who) .. " (" .. tostring(why) .. ")")
end
function Heart.pressed(rec, who)
    Grudge.add(rec, who, Heart.PRESS, nil, { k = "struck", what = "not taking no for an answer" })
    HN.log(Store.fullName(rec) .. " does not like being pressed")
end
function Heart.part(rec, by)
    local who = Heart.with(rec)
    if who == nil then return false end
    local o = Store.get(who)
    for _, x in ipairs({ { rec, who }, { o, rec.id } }) do
        if x[1] ~= nil then
            local h = of(x[1])
            h.w, h.at, h.mine, h.over = nil, nil, nil, true
            note(x[1], x[2], "over", true)
            local m = Mood.of(x[1])
            m.un = math.min(100, m.un + (by == x[1].id and Heart.HURT or Heart.HURT_BAD))
        end
    end
    did(rec.id, who, "over")
    HN.log(Store.fullName(rec) .. " and " .. name(who) .. " are no longer together")
    return true
end

local learns = Folk.learns
Folk.learns = function(r, dead, name, ...)
    local mine = r.heart ~= nil and r.heart.w == dead or Heart.with(r) == nil and Band.kin(r, dead) == "partner" or Heart.with(r) == dead
    if mine then
        local h = of(r)
        h.w, h.at, h.mine, h.gone, h.over, h.lost, h.was = nil, nil, nil, nil, true, Places.now(), dead
    end
    learns(r, dead, name, ...)
    if mine and (r.grief == nil or r.grief.who ~= name) then Mood.grief(r, name) end
end
function Heart.youDied(key)
    for _, r in pairs(Store.records()) do
        local h = r.heart
        if h ~= nil then
            if h.w == key then
                h.w, h.at, h.mine, h.lost = nil, nil, nil, Places.now()
                local p = getSpecificPlayer(0)
                Mood.grief(r, HN.tryOnce("heart.name", function() return p:getDescriptor():getForename() end) or "you")
            end
            if h.d ~= nil then h.d[key] = nil end
            if h.no ~= nil then h.no[key] = nil end
        end
    end
end

local stay = Flow.moreHook
Flow.moreHook = function(rec, st, who)
    local v = stay ~= nil and stay(rec, st, who) or 0
    if not Heart.ON or rec.heart == nil then return v end
    if Heart.awkward(rec, who) then return v - Heart.STIFF end
    if Heart.with(rec) == who then return v + Heart.WITH end
    return Heart.fond(rec, who) and v + Heart.GLAD or v
end
local may = WalkUp.mayHook
WalkUp.mayHook = function(rec, st, id)
    if may ~= nil and may(rec, st, id) == false then return false end
    local p = getSpecificPlayer(0)
    if Heart.ON and rec.heart ~= nil and p ~= nil and Heart.awkward(rec, Grudge.key(p)) and not Flow.free(id) then return false end
    return nil
end
table.insert(Talk.SHOWS, 1, { "heart.stiff", "stiff" })
table.insert(Talk.SHOWS, 2, { "heart.shows", "heart" })
for _, x in ipairs(Talk.SHOWS) do if x[1] == "they.fond" then x[1] = "heart.easy" end end

local function where(rec, st, who)
    local now = HN.now()
    local p = player(who)
    if p ~= nil then
        if not st.seesPlayer or p:isDead() or p:getVehicle() ~= nil then return nil end
        return p:getX(), p:getY(), math.floor(p:getZ())
    end
    local b, e = HN.RT.bodies[who], st.ppl ~= nil and st.ppl[who] or nil
    if b == nil or e == nil or now - e.at > Meet.FORGET_MS then return nil end
    return b:getX(), b:getY(), math.floor(b:getZ())
end
function Heart.near(rec, st, nowMin, x, y)
    if not Heart.ON or rec.heart == nil and rec.kin == nil or st == nil or st.asleep or rec.party ~= nil and rec.party.lost == nil then return 0 end
    if rec.nearAt ~= nil and nowMin - rec.nearAt < Heart.EVERY or Goals.isNight() and not Heart.testing then return 0 end
    local who = Heart.whom(rec)
    if who == nil or Heart.awkward(rec, who) then return 0 end
    local ox, oy, oz = where(rec, st, who)
    if ox == nil or oz ~= math.floor(rec.z or 0) then return 0 end
    local d2 = HN.dist2(x, y, ox, oy)
    if d2 < Heart.R0 * Heart.R0 or d2 > Heart.R * Heart.R then return 0 end
    return Heart.SCORE
end
function Heart.stay(body, rec, st, g, now)
    g.rec, g.onBody = rec, body
    if g.who == nil then
        g.who, g.since = Heart.whom(rec), now
        rec.nearAt = Places.now()
        if g.who == nil then return "has nobody to stay by" end
    end
    local x, y, z = where(rec, st, g.who)
    if x == nil or z ~= math.floor(body:getZ()) then
        if g.lostAt == nil then g.lostAt = now end
        return now - g.lostAt > 5000 and "has lost sight of them" or nil
    end
    g.lostAt = nil
    local d2 = HN.dist2(body:getX(), body:getY(), x, y)
    if d2 <= (g.there ~= nil and 16 or 6.8) then
        if rec.goalX ~= nil and g.there == nil then Walk.halt(body, rec) end
        if g.there == nil then
            g.there = now
            HN.tryOnce("heart.face", function() body:faceLocationF(x, y) end)
            did(rec.id, g.who, "near")
            HN.log(Store.fullName(rec) .. " stays near " .. name(g.who))
        end
        return now - g.there > Heart.STAY_MS and "has been near them a while" or nil
    end
    if now - (g.there or g.since) > Heart.STAY_MS then return "has been near them a while" end
    if rec.goalX == nil and (g.goAt == nil or now - g.goAt > 3000) then
        g.goAt, g.tries = now, (g.tries or 0) + 1
        if g.tries > 8 then return "can't get to them" end
        local d = math.max(0.1, math.sqrt(d2))
        local sq = Body.findFreeSquare(math.floor(x + (body:getX() - x) / d * 2), math.floor(y + (body:getY() - y) / d * 2), z, 0, 1)
        if sq ~= nil then Walk.go(body, rec, st, sq:getX(), sq:getY(), sq:getZ(), nil, nil, "to be near somebody") end
    end
    return nil
end
Goals.add({ name = "near", kind = "company", word = "company", keep = 4, score = Heart.near, own = Heart.stay,
    ownStop = function(g) if g.rec ~= nil and g.rec.goalX ~= nil then Walk.halt(g.onBody, g.rec) end end,
    setOut = function() return "would rather be near somebody" end })
Flow.NOT.near = true

local function quiet(c)
    if Thread.fact(c, "dead.near") or Thread.fact(c, "shaken") or c.st.fleeing then return false end
    return Meet.near(c.st, c.body:getX(), c.body:getY(), Heart.ALONE, c.now) == 0
end
local function answer(c)
    if c.heart == nil then
        local ok, why = Heart.answer(c.rec, c.who)
        c.heart = { ok = ok, why = why, pressing = Heart.pressing(c.rec, c.who) }
    end
    return c.heart
end
local function no(why) return function(c) local a = answer(c) return not a.ok and a.why == why end end
Thread.facts["heart.quiet"] = quiet
Thread.facts["heart.with"] = function(c) return Heart.ON and Heart.with(c.rec) == c.who end
Thread.facts["heart.fond"] = function(c) return Heart.fond(c.rec, c.who) end
Thread.facts["heart.stiff"] = function(c) return Heart.awkward(c.rec, c.who) end
Thread.facts["heart.shows"] = function(c) return not Heart.awkward(c.rec, c.who) and (Heart.with(c.rec) == c.who or Heart.fond(c.rec, c.who)) end
Thread.facts["heart.easy"] = function(c) return Thread.fact(c, "they.fond") and not Heart.awkward(c.rec, c.who) end
Thread.facts["heart.dares"] = function(c) return Heart.dares(c.rec, c.who) end
Thread.facts["heart.may"] = function(c) return Heart.ON and Heart.with(c.rec) ~= c.who and Bond.friend(c.rec, c.who) and not blood(c.rec, c.who) end
Thread.facts["heart.yes"] = function(c) return answer(c).ok end
Thread.facts["heart.pressing"] = function(c) return answer(c).pressing end
Thread.facts["heart.no.yours"] = no("yours")
Thread.facts["heart.no.taken"] = no("taken")
Thread.facts["heart.no.held"] = no("held")
Thread.facts["heart.no.never"] = no("never")
Thread.facts["heart.no.friend"] = no("friend")
Thread.facts["heart.no.soon"] = no("soon")
Thread.facts["heart.no.grief"] = no("grief")
Thread.facts["heart.has"] = function(c) local w = Heart.with(c.rec) return w ~= nil and w ~= c.who end
Thread.facts["heart.you.have"] = function(c) return Heart.yours(c.who) ~= nil end
Thread.facts["heart.widowed"] = function(c) return Heart.widowed(c.rec) end
Thread.facts["heart.leans.same"] = function(c) return Heart.leans(c.rec) == "same" end
Thread.slots["partner"] = function(c)
    local w = Heart.with(c.rec)
    if w == nil or w == c.who then w = Heart.yours(c.who) end
    local o = w ~= nil and Store.get(w) or nil
    return o ~= nil and tostring(o.first) or nil
end
Thread.effects["heartsaid"] = function(c)
    local a = answer(c)
    if a.ok then Heart.begin(c.rec, c.who) else Heart.refuses(c.rec, c.who, a.why) end
end
Thread.effects["heartbegin"] = function(c) Heart.begin(c.rec, c.who) end
Thread.effects["heartno"] = function(c, word)
    if word == "wait" then return note(c.rec, c.who, "soon", true) end
    Heart.turnedDown(c.rec, c.who, "you", word == "bad")
end
Thread.effects["heartpress"] = function(c) Heart.pressed(c.rec, c.who) end
Thread.effects["heartover"] = function(c) Heart.part(c.rec, c.who) end

local function alone(p)
    for _, x in ipairs({ { p.sa, p.a, p.b }, { p.sb, p.b, p.a } }) do
        local b = HN.RT.bodies[x[2]]
        if b == nil then return false end
        local n = Meet.near(x[1], b:getX(), b:getY(), Heart.ALONE)
        local e = x[1].ppl ~= nil and x[1].ppl[x[3]] or nil
        if n > (e ~= nil and 1 or 0) then return false end
    end
    return true
end
local T = Chat.topics
T[#T + 1] = { name = "heartask", find = function(p)
    if p.ra.heart == nil or not Heart.dares(p.ra, p.b) or not alone(p) then return nil end
    return 60, {}
end, key = "heart.oask", answer = function(p)
    local ok, why = Heart.answer(p.rb, p.a)
    if ok then Heart.begin(p.ra, p.b) return "heart.oyes" end
    note(p.rb, p.a, why)
    Heart.turnedDown(p.ra, p.b, why)
    return why == "grief" and "heart.ogrief" or why == "taken" and "heart.otaken" or why == "soon" and "heart.osoon" or "heart.ono"
end }
T[#T + 1] = { name = "heartwarm", find = function(p)
    if p.ra.heart == nil and p.ra.kin == nil or Heart.whom(p.ra) ~= p.b or Heart.awkward(p.ra, p.b) then return nil end
    return 17, {}
end, key = "heart.owarm", re = "heart.owarmre" }

function Heart.card(rec, key)
    local w = Heart.with(rec)
    if w ~= nil then
        local o = Store.get(w)
        if o == nil and w ~= key then return nil end
        return "with", o, rec.heart ~= nil and rec.heart.at ~= nil and Band.ago(Places.now() - rec.heart.at) or nil
    end
    if Heart.awkward(rec, key) then return "stiff" end
    if Heart.fond(rec, key) then return "fond" end
    return nil
end
function Heart.describe(rec, me)
    local out = {}
    local w = Heart.with(rec)
    if rec.heart == nil and w == nil then return nil end
    if w ~= nil then out[#out + 1] = "with " .. name(w) end
    if Heart.widowed(rec) then out[#out + 1] = Heart.never(rec) and "lost a partner, and never again" or "lost a partner" end
    local ids = { [me] = true }
    for who in pairs(rec.heart ~= nil and rec.heart.d or {}) do ids[who] = true end
    for who in pairs(ids) do
        if who ~= w then
            out[#out + 1] = name(who) .. ": " .. (not Heart.could(rec, who) and "only ever a friend" or Heart.fond(rec, who) and "fond" or "could be") .. ", suited " .. HN.round(Heart.suit(rec, who))
                .. ", " .. math.floor(Heart.days(rec, who)) .. " of " .. HN.round(Heart.needs(rec)) .. " days, sum " .. HN.round(Heart.sum(rec, who)) .. (Heart.awkward(rec, who) and ", awkward" or "")
        end
    end
    return "Heart: " .. table.concat(out, "; ")
end

return Heart
