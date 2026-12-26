-- HN_Weather.lua (weather-food-plan.md W1): cold, heat, rain, and catching a cold.
--
-- Until now the weather was something survivors saw and talked about. It did nothing to
-- them. Now it does what it does to a player, by the game's own sums.
--
-- The game's rules, read from the 42.23 jar (Thermoregulator, ClothingWetness, BodyDamage,
-- Moodle, defines.lua). A "unit" is the wound clock's (Health.units).
--  * Body heat. The game sums 17 body parts every frame: what the air takes through the
--    clothes, what the body makes by what it is doing, what it sweats or shivers. We do the
--    same sum for the body as ONE part, once a game minute. Set side by side outside the
--    game for five sets of clothes, ten temperatures, wet and dry, standing and walking:
--    the same moodle nearly every time, and mostly within a degree once it is cold.
--  * Clothes count by what they cover: insulation v is worth 2v + v^3 / 2, and 0.05 a layer.
--    Heat goes out where there is least on, so the parts are put together by 1 / (1 + v).
--    Wet clothes keep out up to three quarters less.
--  * The moodles by body heat: Chilly under 36.5, Cold 35, Freezing 30, Hypothermia 25;
--    Unpleasantly Hot over 37.5, Overheated 39, Sunstruck 40, Hyperthermia 41.
--  * Pace: x 0.66 from the second level, 0.33 from the third. (A player at the fourth can not
--    move at all. Ours crawl along at 0.2: a player still has somebody to think for them.)
--  * Hypothermia with the air under freezing kills, in two game hours at the soonest. Out of it
--    the harm is gone in a minute and a half. Hyperthermia takes 30 health at most.
--  * Rain: 0.015 a unit x how hard it rains, into the clothes, less what they keep out. Once
--    they are half soaked the skin gets wet, half as fast. Under a roof, or with no rain, both
--    dry: 0.01 a unit x (0.1 + a tenth for each degree over 5). Snow wets nobody.
--  * Wet: Moist 15, Wet 40, Soaking 70, Drenched 90.
--  * A cold: cold skin, worse when wet, adds up; at 100 they have one. It gets worse out of
--    doors, or wet, chilly, tired, hungry or thirsty, and better at rest under a roof. Prone to
--    Illness, Resilient and Outdoorsy count as for a player. From the Sniffles on they sneeze and cough as
--    often as a player does, and zombies hear it.
-- Left out: umbrellas, sweat wetting the clothes, body weight.
--
-- What they do about it (the "shelter" goal): out in the rain, wet, cold or in the heat they
-- go into the nearest building and stay until it is better. How much rain sends somebody in is
-- a matter of who they are (caution) and blurred (HN_Grey). In bad weather they put off going
-- out for supplies (HN_Stock), but not eating and drinking. Somebody who goes with others does
-- not leave them for a shower, only when it gets dangerous.
--
-- Where it lives: rec.wx = { at = game minute, c = body heat, s = skin, m = the body's work,
-- w = wet skin, cw = wet clothes (0 to 100), k = catching a cold (0 to 100), cs = how bad the cold
-- is (nil: none), d = harm by frost or heat (0 to 1) } and rec.clo = { i, w, r = what their clothes
-- keep out of cold, wind and water }.
--
-- Call rate: Weather.minute rides one job a game second for everybody together: one clock read
-- unless a game minute has passed. Then for each survivor with a body: 4 game calls (the square,
-- under a roof, two temperatures), one step of sums and two for the whole
-- world (rain). Their clothes: read when a body is built or they change (about 10 calls for each kind
-- of garment, once a session). Without a body: once a game hour, up to 60 steps of plain math.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Traits = require "HumanNature/HN_Traits"
local Needs = require "HumanNature/HN_Needs"
local Moods = require "HumanNature/HN_Moods"
local Health = require "HumanNature/HN_Health"
local Sound = require "HumanNature/HN_Sound"
local Places = require "HumanNature/HN_Places"
local Grey = require "HumanNature/HN_Grey"
local Carry = require "HumanNature/HN_Carry"
local Goals = require "HumanNature/HN_Goals"
local Stock = require "HumanNature/HN_Stock"

local Weather = {}
HN.Weather = Weather

Weather.ON = true
Moods.LINES.Wet = { 15, 40, 70, 90 }
Moods.EN.Wet = { "Moist", "Wet", "Soaking", "Drenched" }
Moods.LINES.HasACold = { 20, 40, 60, 75 }
Moods.EN.HasACold = { "Runny Nose", "The Sniffles", "Head Cold", "Nasty Cold" }
Moods.EN.Hypothermia = { "Chilly", "Cold", "Freezing", "Hypothermia" }
Moods.EN.Hyperthermia = { "Unpleasantly Hot", "Overheated", "Sunstruck", "Hyperthermia" }
Weather.COLD = { 36.5, 35, 30, 25 }  -- at or under
Weather.HOT = { 37.5, 39, 40, 41 }   -- at or over
Weather.SET = 37
Weather.WORK = { asleep = 0.8, still = 1.5, walk = 3.1, run = 6.9 } -- what the body makes (Metabolics)
Weather.PACE = { [0] = 1, 1, 0.66, 0.33, 0.2 }
Weather.STEP = 120                   -- units a step, at most
Weather.FAR_STEP = 720               -- ... and for somebody far away, whom nobody sees shiver (in the worst frost or heat half a degree off; mostly far less)
Weather.SAME = { air = 3, need = 0.2, c = 0.15 } -- far away, no more than chilly or a little hot, dry and well: until the air, their hunger or thirst has changed by so much, the sums are left alone
Weather.WETS, Weather.DRIES = 0.015, 0.01
Weather.CATCH, Weather.SHAKE_OFF = 0.003, 0.22 -- (the game takes 0.175 off a frame: 60 frames are 48 units)
Weather.COLD_START, Weather.COLD_RATE = 20, 0.0112
Weather.SKIN = 4.08                  -- the game's weights for where cold skin counts, put together
Weather.SNEEZE_MS = { [2] = { 10000, 13300 }, [3] = { 5000, 10000 }, [4] = { 3300, 5000 } } -- (600 to 800 frames and so on)
Weather.BARE = { i = 0.36, w = 0.15, r = 0 } -- before anybody has looked: a shirt, jeans and shoes
-- how much of the skin each part is (BodyPartType)
Weather.PART = { Hand_L = 0.01, Hand_R = 0.01, ForeArm_L = 0.035, ForeArm_R = 0.035, UpperArm_L = 0.045, UpperArm_R = 0.045, Torso_Upper = 0.18, Torso_Lower = 0.12,
    Head = 0.08, Neck = 0.02, Groin = 0.06, UpperLeg_L = 0.09, UpperLeg_R = 0.09, LowerLeg_L = 0.07, LowerLeg_R = 0.07, Foot_L = 0.02, Foot_R = 0.02 }
-- the goal
Weather.SCORE = { cold = { 14, 45, 75, 91 }, wet = { 0, 14, 24, 34 }, hot = { 12, 40, 70, 90 } }
Weather.RAIN = 34                    -- the hardest rain, to an ordinary person
Weather.GREY = 5
Weather.STOCK = { rain = 16, cold = 7, wet = 4 } -- off going out for supplies: the hardest rain, each level
Weather.STAY_H = 6                   -- game hours in one place, at most, before they think of something else
Weather.LOOK_MS = 10000              -- under a roof: is it better? this often (game time)
Weather.test = nil                   -- { air, wind, rain }: a test's own weather
Weather.FAIR = { air = 18, rain = 0 } -- while a one-press test about people runs (RT.talkTesting): nobody walks out of it to get warm
local function test() return Weather.test or HN.RT ~= nil and HN.RT.talkTesting ~= nil and Weather.FAIR or nil end

local levels = {}                    -- session: id -> { cold, hot, wet, nose }
local lastMin = nil
local sky = { rain = 0, air = 15 }

local function name(rec) return Store.fullName(rec) end
local function clamp(v, a, b) if v < a then return a end if v > b then return b end return v end
local function lerp(a, b, t) return a + (b - a) * t end
local function soft(a, b, t) return lerp(a, b, (1 - math.cos(t * math.pi)) / 2) end

-- (v0.3.47) id -> { air, work, roof, h, t }: what somebody far away has settled in. Nothing of it changed since: they are as warm
-- as they were, and none of the sums are done. Most hours of most people are like that.
local settled = {}
Weather.count = { done = 0, left = 0 } -- hours worked out, and left alone
function Weather.reset() levels, lastMin, settled = {}, nil, {} end
function Weather.forget(id) levels[id], settled[id] = nil, nil end

---------------------------------------------------------------------------
-- Clothes
---------------------------------------------------------------------------

local kinds = {}
-- What a garment of this type keeps out, and where: { i, w, r, on = { part names } }, or false.
function Weather.garment(t)
    if t == nil then return false end
    local k = kinds[t]
    if k ~= nil then return k end
    k = false
    local item = instanceItem(t)
    if item ~= nil and instanceof(item, "Clothing") then
        local i, w = item:getInsulation(), item:getWindresistance()
        k = { i = 2 * i + 0.5 * i * i * i + 0.05, w = w + 0.5 * w * w + 0.05, r = item:getWaterResistance(), on = {} }
        local parts = item:getCoveredParts()
        for n = 0, (parts ~= nil and parts:size() or 0) - 1 do
            local p = tostring(parts:get(n))
            if Weather.PART[p] ~= nil then k.on[#k.on + 1] = p end
        end
    end
    kinds[t] = k
    return k
end

-- A list of garments (Weather.garment), all worn together: { i, w, r }.
function Weather.together(list)
    local ins, wind, dry = {}, {}, {}
    for _, g in ipairs(list) do
        for _, p in ipairs(g.on) do
            ins[p], wind[p] = (ins[p] or 0) + g.i, (wind[p] or 0) + g.w
            dry[p] = math.max(dry[p] or 0, g.r)
        end
    end
    local out, w, r = 0, 0, 0
    for p, s in pairs(Weather.PART) do
        out = out + s / (1 + (ins[p] or 0))
        w = w + s / (1 + (wind[p] or 0))
        r = r + s * math.min(1, dry[p] or 0)
    end
    return { i = HN.round((1 / out - 1) * 100) / 100, w = HN.round((1 / w - 1) * 100) / 100, r = HN.round(r * 100) / 100 }
end

function Weather.worn(body)
    local list, iv = {}, body:getItemVisuals()
    for i = 0, (iv ~= nil and iv:size() or 0) - 1 do
        local v = iv:get(i)
        local g = v ~= nil and Weather.garment(v:getItemType()) or false
        if g then list[#list + 1] = g end
    end
    return list
end
function Weather.look(body, rec)
    rec.clo = Weather.together(Weather.worn(body))
    return true
end

---------------------------------------------------------------------------
-- The sums (plain math)
---------------------------------------------------------------------------

function Weather.ensure(rec, now)
    if rec.wx == nil then rec.wx = { at = now, c = Weather.SET, s = 33, m = 1.5, w = 0, cw = 0, k = 0, d = 0 } end
    return rec.wx
end

local function level(lines, v, under)
    local lv = 0
    for i = 1, 4 do if (under and v <= lines[i]) or (not under and v >= lines[i]) then lv = i end end
    return lv
end
function Weather.coldLevel(rec) return rec.wx ~= nil and level(Weather.COLD, rec.wx.c, true) or 0 end
function Weather.hotLevel(rec) return rec.wx ~= nil and level(Weather.HOT, rec.wx.c, false) or 0 end
function Weather.wetLevel(rec) return rec.wx ~= nil and Moods.level("Wet", rec.wx.w) or 0 end
function Weather.noseLevel(rec) return rec.wx ~= nil and rec.wx.cs ~= nil and Moods.level("HasACold", rec.wx.cs) or 0 end

-- One step of u units (Weather.STEP at most). e = { air, wind = how cold it feels in the wind,
-- rain = 0 to 1 on them, roof, work }. hunger, thirst: 0 to 1.
function Weather.step(rec, x, e, u, hunger, thirst)
    local clo = rec.clo or Weather.BARE
    local wet, soaked = clamp(x.w / 100, 0, 1), clamp(x.cw / 100, 0, 1)
    local ins, wr = clo.i * (1 - 0.75 * soaked), clo.w * (1 - 0.45 * soaked)
    -- body heat
    local lvc = level(Weather.COLD, x.c, true)
    local energy = clamp(1 - (0.4 * hunger + 0.6 * hunger * hunger), 0, 1)
    local fluids = clamp(1 - thirst, 0, 1)
    x.m = x.m + (e.work - x.m) * math.min(1, (e.work > x.m and 0.001 or 0.0004) * u)
    local made = x.m * (0.2 + 0.8 * energy * (lvc >= 4 and 0 or Weather.PACE[lvc]))
    local h = x.c - Weather.SET
    if h < 0 then
        h = -h
        if h <= 1 then h = -0.8 * h else h = -0.8 - 0.2 * (clamp(h, 1, 11) - 1) / 10 end
    end
    h = clamp(h, -1, 1)
    local p = clamp(h < 0 and h * 1.34 or h * 1.66, -1, 1) -- (0.34: how far the skin is from the middle, on the whole)
    local q = math.abs(p * p * p)
    local air = e.air
    if e.wind < air then air = air - (air - e.wind) / (1 + wr) end
    local d = air - x.s
    if d <= 0 then d = d * (1 + 0.75 * wet) else d = d / (1 + 3 * wet) end
    d = d * 0.3 / (1 + ins)
    if p > 0 then
        local dry = 1
        if e.wind > 35 then dry = clamp(1 - (e.air - 35) / 4, 0, 1) end
        d = d - 1.5 * p / (1 + ins) * (0.2 + 0.8 * fluids) * (0.1 + 0.9 * dry) - 7.725 * q / (1 + ins) * (0.1 + 0.9 * fluids)
    else
        d = d - 1.5 * p * (0.2 + 0.8 * energy) + 1.5 * q * (0.1 + 0.9 * energy)
    end
    d = (d + made) * 0.00025 * u
    if d < 0 and x.c > Weather.SET then d = d * (1 + (x.c - Weather.SET) / 2) elseif d > 0 and x.c < Weather.SET then d = d * (1 + (Weather.SET - x.c) / 4) end
    x.c = clamp(x.c + d, 20, 42)
    -- the skin follows
    local lo, hi = x.c - 20, x.c
    if lo < e.air then lo = e.air < 33 and e.air or math.min(clamp(33 + (e.air - 33) * 0.53, 33, e.air), hi - 0.25) end
    local to = x.c - 4
    if p < 0 then to = soft(to, to - 7.2 / (1 + ins), -p) else to = soft(to, math.min(to + 3.2 * math.max((1 + ins) * 0.4, 1), hi), p) end
    to = clamp(to, lo, hi)
    x.s = x.s + (to - x.s) * math.min(1, 0.0025 * u * (((to < x.s) == (x.s > 33)) and 3 or 1))
    -- wet and dry
    if e.rain > 0 then
        local r = Weather.WETS * e.rain * (1 - clo.r) * u
        if x.cw >= 50 then x.w = math.min(100, x.w + r / 2) end
        x.cw = math.min(100, x.cw + r)
    elseif x.cw > 0 or x.w > 0 then
        local r = Weather.DRIES * (0.1 + math.max(0, e.air - 5) / 10) * u
        if x.cw <= 50 then x.w = math.max(0, x.w - r) end
        x.cw = math.max(0, x.cw - r)
    end
    -- a cold
    local n = 0
    if x.s < 33 then
        n = 1 - clamp((x.s - 20) / 13, 0, 1)
        n = 0.25 * n * n * Weather.SKIN * (1 + x.w / 100) * (x.cw > 50 and x.cw / 50 or 1)
        if lvc > 1 then n = n * lvc end
    end
    if x.cs == nil then
        if n > 0.1 then
            if Traits.has(rec, "base:pronetoillness") then n = n * 1.7 end
            if Traits.has(rec, "base:resilient") then n = n * 0.45 end
            if Traits.has(rec, "base:outdoorsman") then n = n * 0.25 end
            x.k = x.k + Weather.CATCH * n * u
            if x.k >= 100 then x.k, x.cs = 0, Weather.COLD_START end
        elseif x.k > 0 then
            x.k = math.max(0, x.k - Weather.SHAKE_OFF * u)
        end
    else
        local easy = e.roof and x.w < Moods.LINES.Wet[1] and lvc < 1 and (e.tired or 0) <= 0.5 and hunger <= 0.25 and thirst <= 0.25
        local r = Weather.COLD_RATE * u
        if easy then
            if Traits.has(rec, "base:pronetoillness") then r = r * 0.5 elseif Traits.has(rec, "base:resilient") then r = r * 1.5 end
            x.cs = x.cs - r
            if x.cs <= 0 then x.cs, x.k = nil, 0 end
        else
            if Traits.has(rec, "base:pronetoillness") then r = r * 1.2 elseif Traits.has(rec, "base:resilient") then r = r * 0.8 end
            x.cs = math.min(100, x.cs + r)
        end
    end
end

-- What frost and heat do, over so many game seconds. d: how much of them is gone, 0 to 1.
function Weather.harm(x, e, s)
    if x.c <= Weather.COLD[4] and e.wind < 0 then
        x.ds = (x.ds or 0) + s
        x.d = math.min(1, x.ds / 7200, x.d + s / (120 + 480 * (1 - (x.c - 20) / 5)) * clamp(-e.wind / 10, 0, 1) * 1.2)
    elseif x.c >= Weather.HOT[4] and e.wind > Weather.SET then
        x.d, x.ds = math.min(0.3, x.d + s / 120 * clamp((e.wind - Weather.SET) / 8, 0, 1)), nil
    else
        x.d, x.ds = math.max(0, x.d - s / 90), nil
    end
end

---------------------------------------------------------------------------
-- A person, up to now
---------------------------------------------------------------------------

-- Bring them up to game minute now in weather e.
function Weather.advance(rec, now, e, step)
    step = step or Weather.STEP
    local x = Weather.ensure(rec, now)
    local mins = math.min(now - x.at, 24 * 60)
    x.at = now
    if mins <= 0 then return x end
    local n = math.max(1, math.ceil(mins * Health.units() / step))
    if n > 400 then n = 400 end -- (a day of long days: no more than this in one go)
    local u = math.min(step, mins * Health.units() / n)
    local h, t = Needs.value(rec, "hunger", now), Needs.value(rec, "thirst", now)
    e.tired = Needs.value(rec, "fatigue", now)
    for _ = 1, n do
        Weather.step(rec, x, e, u, h, t)
        Weather.harm(x, e, mins * 60 / n)
        if x.d >= 1 then break end
    end
    return x
end

local WORDS = { "Hypothermia", "Hyperthermia", "Wet", "HasACold" }
-- News: a line for each moodle that changed. Returns true when they died of it.
function Weather.tell(rec, x)
    local new = { Weather.coldLevel(rec), Weather.hotLevel(rec), Weather.wetLevel(rec), Weather.noseLevel(rec) }
    local old = levels[rec.id]
    levels[rec.id] = new
    if x.d >= 1 and not rec.dead then
        rec.dead = true
        if Health.onZero ~= nil then HN.tryOnce("weather.onZero", Health.onZero, rec, "of the cold") end
        return true
    end
    if old == nil then return false end
    for i = 1, 4 do
        if new[i] ~= old[i] then
            HN.log(name(rec) .. (new[i] > 0 and " is " .. (i == 4 and "ill with a cold: " or "") .. Moods.name(WORDS[i], new[i]) or " is no longer " .. Moods.name(WORDS[i], old[i])))
            Moods.tell(rec, WORDS[i], new[i], old[i])
        end
    end
    return false
end

-- The weather where this body stands (4 game calls).
function Weather.at(body, rec, st)
    local e = { rain = 0 }
    local sq = body:getCurrentSquare()
    local car = rec.ride ~= nil and HN.Ride ~= nil and HN.Ride.cars[rec.id] or nil
    e.roof = sq == nil or sq:isInARoom() or not sq:isOutside() or car ~= nil and car:hasRoof(rec.ride.seat) == true
    if test() ~= nil then
        e.air, e.wind, e.rain = test().air, test().wind or test().air, e.roof and 0 or test().rain or 0
    else
        local cm = getClimateManager()
        e.air, e.wind = cm:getAirTemperatureForCharacter(body, false), cm:getAirTemperatureForCharacter(body, true)
        if not e.roof and sky.rain >= 0.1 then e.rain = sky.rain end
    end
    local work = Weather.WORK.still
    if st.asleep then work = Weather.WORK.asleep elseif rec.goalX ~= nil then work = (HN.Body.paces[body] or 0) >= 1 and Weather.WORK.run or Weather.WORK.walk end
    local limit = Carry.limit(rec)
    local r = limit > 0 and math.min(1, Carry.load(rec) / limit) or 1
    e.work = work * (1 + 0.35 * r * r)
    return e
end

-- Everybody with a body, once a game minute. The job runs once a game second.
function Weather.minute()
    if not Weather.ON then return end
    local now = Needs.now()
    local m = math.floor(now)
    if m == lastMin then return end
    lastMin = m
    local cm = getClimateManager()
    sky.rain, sky.air = cm:getRainIntensity(), cm:getTemperature()
    local all = {}
    for id in pairs(HN.RT.bodies) do all[#all + 1] = id end -- (somebody may die of it: not while walking the list)
    for i = 1, #all do
        local rec, body = Store.get(all[i]), HN.RT.bodies[all[i]]
        if rec ~= nil and body ~= nil and body:getCurrentSquare() ~= nil then HN.tryOnce("weather.person", Weather.person, rec, body, now) end
    end
end
function Weather.person(rec, body, now)
    local st = HN.RT.walkState(rec.id)
    if st.wxBody ~= body or st.wxNew then
        st.wxBody, st.wxNew = body, nil
        HN.tryOnce("weather.look", Weather.look, body, rec)
    end
    local e = Weather.at(body, rec, st)
    st.wx = e
    Weather.tell(rec, Weather.advance(rec, now, e))
end

-- Without a body, once a game hour. Under a roof unless they are on the way somewhere; a roof
-- without power is the game's own 40 to 60 in 100 of the way to 22 degrees.
function Weather.indoors(air)
    local v = air + (22 - air) * 0.5
    return v + (22 - v) * 0.4
end
function Weather.paper(id)
    if not Weather.ON then return end
    if HN.RT.bodies[id] ~= nil then settled[id] = nil return end
    local rec = Store.get(id)
    if rec == nil then return end
    local now = Needs.now()
    local x = Weather.ensure(rec, now)
    local cm = getClimateManager()
    local air, rain = cm:getTemperature(), cm:getRainIntensity()
    local out = rec.pp ~= nil and (rec.pp.from == nil or now < rec.pp.from or now > rec.pp.to)
    local e = { roof = not out, rain = 0, work = Needs.asleep(rec) and Weather.WORK.asleep or out and Weather.WORK.walk or Weather.WORK.still }
    e.air = out and air or Weather.indoors(air)
    e.wind = e.air
    if out and rain >= 0.1 then e.rain = rain end
    -- far away nobody stands in the frost until it kills them: they would find something to put on
    -- or a fire, and there is no telling which. They get as cold as Freezing and no colder.
    local h, t = Needs.value(rec, "hunger", now), Needs.value(rec, "thirst", now)
    local was, S = settled[id], Weather.SAME
    if was ~= nil and x.c == was.c and x.w == 0 and x.cw == 0 and x.cs == nil and was.work == e.work and was.roof == e.roof and math.abs(was.air - e.air) <= S.air and math.abs(was.h - h) <= S.need and math.abs(was.t - t) <= S.need then
        x.at = now
        Weather.count.left = Weather.count.left + 1
        return
    end
    settled[id] = nil
    Weather.count.done = Weather.count.done + 1
    local c0 = x.c
    Weather.advance(rec, now, e, Weather.FAR_STEP)
    -- (dry, well, and no different from an hour ago)
    if e.rain == 0 and x.w == 0 and x.cw == 0 and x.cs == nil and x.k < 1 and math.abs(x.c - c0) <= S.c and Weather.coldLevel(rec) <= 1 and Weather.hotLevel(rec) <= 1 then
        settled[id] = { air = e.air, work = e.work, roof = e.roof, h = h, t = t, c = x.c }
    end
    if x.c < 27 then x.c = 27 end
    x.d, x.ds = 0, nil
    Weather.tell(rec, x)
end

function Weather.describe(rec)
    local x = rec.wx
    if x == nil then return nil end
    local t = HN.round(x.c * 10)
    local parts = { "Body heat " .. math.floor(t / 10) .. "." .. HN.mod(t, 10) }
    local lv = { Weather.coldLevel(rec), Weather.hotLevel(rec), Weather.wetLevel(rec), Weather.noseLevel(rec) }
    for i = 1, 4 do if lv[i] > 0 then parts[#parts + 1] = Moods.name(WORDS[i], lv[i]) end end
    local c = rec.clo or Weather.BARE
    parts[#parts + 1] = "clothes keep out " .. HN.round(c.i * 100) .. " of cold and " .. HN.round(c.r * 100) .. " of rain, " .. HN.round(x.cw) .. " in 100 wet"
    return table.concat(parts, ", ")
end

---------------------------------------------------------------------------
-- What it does to them
---------------------------------------------------------------------------

function Weather.pace(rec)
    return Weather.ON and rec.wx ~= nil and Weather.PACE[math.max(Weather.coldLevel(rec), Weather.hotLevel(rec))] or 1
end
local walkPace, runPace, overall = Health.walkPace, Health.runPace, Health.overall
Health.walkPace = function(rec, lift) return walkPace(rec, lift) * Weather.pace(rec) end
Health.runPace = function(rec) return runPace(rec) * Weather.pace(rec) end
Health.overall = function(rec, now)
    local v = overall(rec, now)
    local x = rec.wx
    if x ~= nil and x.d > 0 then return math.min(v, 100 - 100 * x.d) end
    return v
end

-- A cold: sneezing and coughing as often as a player with one. One compare for the rest.
local cough = Sound.cough
Sound.cough = function(body, rec, st, now)
    local t = Weather.SNEEZE_MS[Weather.noseLevel(rec)]
    if t == nil or not Weather.ON then
        st.noseAt = nil
        return cough(body, rec, st, now)
    end
    if st.noseAt == nil then st.noseAt = now + t[1] + ZombRand(t[2] - t[1]) return end
    if now < st.noseAt then return end
    st.noseAt = now + t[1] + ZombRand(t[2] - t[1])
    local kind = "sneeze"
    if Weather.noseLevel(rec) > 2 and ZombRand(2) == 0 then kind = "cough" end
    if st.quiet then kind = "muffled" end
    Sound.coughNow(body, rec, st, now, kind)
end

-- The air out of doors, as last read.
function Weather.outside()
    if test() ~= nil then return test().air end
    return sky.air
end

-- Not a day for going out.
function Weather.putOff(rec, st)
    if not Weather.ON or rec.wx == nil then return 0 end
    local rain = test() ~= nil and test().rain or sky.rain
    return Weather.STOCK.rain * rain + Weather.STOCK.cold * math.max(Weather.coldLevel(rec), Weather.hotLevel(rec)) + Weather.STOCK.wet * Weather.wetLevel(rec)
end
local stockScore = Stock.score
Stock.score = function(rec, st, nowMin, x, y, z)
    local s, want, word = stockScore(rec, st, nowMin, x, y, z)
    if s > 0 then s = math.max(0, s - Weather.putOff(rec, st)) end
    return s, want, word
end

---------------------------------------------------------------------------
-- Under a roof
---------------------------------------------------------------------------

Places.ROOMS.roof = { "livingroom", "kitchen", "bedroom" }
Places.TEST.roof = function() return true end -- (they are in the room: that is all there is to it)

-- How much they want to be indoors now, 0 to 91, and why.
function Weather.want(rec, st)
    local x, e = rec.wx, st ~= nil and st.wx or nil
    if x == nil or e == nil then return 0 end
    local best, why = 0, nil
    local function weigh(s, w) if s ~= nil and s > best then best, why = s, w end end
    weigh(Weather.SCORE.cold[Weather.coldLevel(rec)], "cold")
    weigh(Weather.SCORE.hot[Weather.hotLevel(rec)], "hot")
    weigh(Weather.SCORE.wet[Weather.wetLevel(rec)], "wet")
    local rain = test() ~= nil and test().rain or sky.rain
    if rain ~= nil and rain >= 0.1 then
        local keeps = (rec.clo or Weather.BARE).r
        weigh(Weather.RAIN * rain * (1 - keeps) * (0.7 + 0.6 * Traits.personality(rec, "caution") / 100), "rain")
    end
    return best, why
end
Weather.WHY = { cold = "the cold", hot = "the heat", wet = "wet through", rain = "the rain" }

function Weather.score(rec, st, nowMin, x, y)
    if not Weather.ON or st == nil or st.wx == nil or st.asleep then return 0 end
    local g = st.goal
    local at = g ~= nil and g.name == "shelter"
    if not at then -- (a roof is not a place worth keeping in mind: there is always another)
        for i = rec.places ~= nil and #rec.places or 0, 1, -1 do if rec.places[i].k == "roof" then table.remove(rec.places, i) end end
    end
    if not at and st.wx.roof then return 0 end -- (indoors already)
    if not at and rec.gNo ~= nil and rec.gNo.shelter ~= nil and nowMin < rec.gNo.shelter then return 0 end
    local s, why = Weather.want(rec, st)
    -- in there, they stay until it is really better, not only just over the line: or they would
    -- be in and out of the door all day
    if at and st.wx.roof and not Weather.better(rec, st) then return math.max(s, Weather.SCORE.cold[1]) end
    if s <= 0 then return 0 end
    if why == "rain" or why == "wet" then s = s - Grey.line(rec, st, "weather.in", Weather.GREY, HN.now()) end
    if s < 0 then return 0 end
    return s
end

-- Good enough to go out again?
function Weather.better(rec, st)
    if rec.wx == nil then return true end
    local s = Weather.want(rec, st)
    return s <= Goals.CARRY_ON and rec.wx.cw < 50 and rec.wx.w < 30 and rec.wx.c > Weather.COLD[1] + 0.1 and rec.wx.c < Weather.HOT[1] - 0.1
end

Goals.add({
    name = "shelter", kind = "roof", word = "shelter", forWord = "somewhere to shelter", restMin = 20,
    why = function(rec)
        local _, w = Weather.want(rec, HN.RT.walkState(rec.id))
        return Weather.WHY[w or "rain"]
    end,
    found = function() return "shelter" end,
    score = Weather.score,
    prepare = function(body, rec, st, g, obj)
        g.useFor = Weather.LOOK_MS
        g.till = g.till or Places.now() + Weather.STAY_H * 60
        return false
    end,
    use = function(body, rec, st, g, obj, nowMin)
        local sq = body:getCurrentSquare()
        if sq == nil or not sq:isInARoom() then return nil end -- (near enough to the spot, but outside the wall: another one)
        if not Weather.better(rec, st) and nowMin < g.till then return false end
        if g.place ~= nil then Places.forget(rec, g.place) end -- (any roof will do another time)
        rec.gNo = rec.gNo or {}
        rec.gNo.shelter = nowMin + 10
        return name(rec) .. (Weather.better(rec, st) and " has sheltered long enough" or " has had enough of waiting")
    end,
})

-- With others they stay with them, until it is dangerous.
local may = Goals.mayHook
Goals.mayHook = function(rec, st, goal)
    if goal.name == "shelter" and rec.party ~= nil and rec.party.lost == nil then
        return Weather.coldLevel(rec) >= 3 or Weather.hotLevel(rec) >= 3
    end
    if may ~= nil then return may(rec, st, goal) end
end

return Weather
