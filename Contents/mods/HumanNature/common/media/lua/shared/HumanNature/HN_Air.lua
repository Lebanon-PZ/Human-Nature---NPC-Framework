-- HN_Air.lua (radio-plan.md R2 to R4, R6): what goes over the air.
--
-- Something said into a set leaves from where they stand, on one channel, as far as the set reaches.
-- Whoever has one on that channel within that reach hears it: every survivor (Radio.set), and you,
-- by the game's own rules (it carries the line to your set, garbles it far off and in bad weather,
-- and makes the noise). No voice without a living survivor and a working set behind it. Nobody has
-- to answer.
--
-- You talk (Air.say). Each who hears weighs whether to say something back (Air.will): what they make
-- of you, their nature, how lonely or short they are; to somebody they don't know one or two at
-- most. To hear each other both sets have to reach. What you can say (Air.offers) hangs on what is
-- so: who spoke last, who is yours, what you know.
--
--   anyone   is anybody there        where   where are you        help    I need help, I'm at ...
--   who      who is this             news    what have you heard  come    come to me
--   how      how are you             mine    where I am           back    never mind, stay there
--   food     I have food, come by    dead, water   what you have seen yourself
--   coming   I'm on my way (to one who called for help: a promise, HN_Word)
--   truth, pose   to those who call somebody who is dead: tell them, or say you are them
--
-- They talk. Once a game hour each who has a set may have a reason (Air.hour): in need with nothing
-- left; a word with those they live or travel with who are elsewhere; somebody lonely asks who is
-- there; somebody with plenty, or with bad things in mind, says so and where. In a fight they lose
-- they call for help at once (Air.watch). Survivors answer each other, go to each other, share what
-- they know, by the same rules.
--
-- What they know (Air.topics): the dead they ran into, water, food, who died. A table each, as in
-- HN_Chat; an add-on or a news module adds its own:
--   { name, find = fn(rec, who) -> weight, it; slots = fn(rec, it) -> things; tell = fn(o, ost, rec, it);
--     mark = kind of map mark } , with words "air.<name>"
--
-- Trust. Somebody who means harm (Defend.hostile) sounds like anybody else. They may say they have
-- food and tell you where they are; or say nothing, and set out for where you said you were
-- (Air.lurk). Somebody wary will not say where they are; somebody wary and not honest names another
-- place. You can lie: "I have food" with nothing in your bag is a promise all the same, and "I'm at"
-- can name another place. What comes of it is kept with them (HN_Word, HN_Grudge).
--
-- The dead man's walkie (Air.missing). Somebody dies out of sight with their set on. Whoever cared
-- for them and has a set does not know. They go on calling for two days or so, then say goodbye.
-- Take the set and you hear them.
--
-- For the session: Air.log = what you heard and said, Air.queue = what is about to be said. Saved
-- with them: rec.air = { next = ..., calls = ..., day = ... }, rec.missing. With your character:
-- the voices you know by channel (Air.book).
-- Hooks: Air.topics; Air.wordHook, fn(rec, thought, things) -> text (an add-on's own words);
-- Air.willHook, fn(rec, who, kind) -> points.
--
-- Call rate: something said: one pass over everybody (most: one table read, no set). Air.step once a
-- game second, once for all: one compare while nothing waits; every 5 s of it the few with a body
-- and a set are looked at (a dozen compares). Air.hour once a game hour each, queued: without a set
-- one read. Nothing per frame. All numbers are Joe's to change.
--
-- Game calls (javap, 42.23): getZomboidRadio():SendTransmission(x, y, channel, text, guid, codes, r,
-- g, b, range, isTV), getDevices; IsoPlayer.getEquipedRadio; DeviceData getIsTwoWay, getIsTurnedOn,
-- getMicIsMuted, getTransmitRange, getChannel; BaseVehicle.getPartById, VehiclePart.getDeviceData.
-- The event OnDeviceText says what your set really gave out. (guid stays empty: the game would keep
-- each in your save for good. Our number goes in the codes, as one the game has no meaning for.)

local HN = require "HumanNature/HN_Core"
require "HumanNature/HN_Sched"
local Store = require "HumanNature/HN_Store"
local Needs = require "HumanNature/HN_Needs"
local Health = require "HumanNature/HN_Health"
local Traits = require "HumanNature/HN_Traits"
local Places = require "HumanNature/HN_Places"
local Goals = require "HumanNature/HN_Goals"
local Flee = require "HumanNature/HN_Flee"
local Carry = require "HumanNature/HN_Carry"
local Defend = require "HumanNature/HN_Defend"
local Grudge = require "HumanNature/HN_Grudge"
local Meet = require "HumanNature/HN_Meet"
local Bond = require "HumanNature/HN_Bond"
local Give = require "HumanNature/HN_Give"
local Thread = require "HumanNature/HN_Thread"
local Talk = require "HumanNature/HN_Talk"
local Party = require "HumanNature/HN_Party"
local Word = require "HumanNature/HN_Word"
local Folk = require "HumanNature/HN_Folk"
local Radio = require "HumanNature/HN_Radio"
local Come = require "HumanNature/HN_Come"

local Air = {}
HN.Air = Air

Air.ON = true
Air.KEEP = 60                 -- lines kept for the window
Air.BASE = 3                  -- to answer somebody they don't know: this ...
Air.TRUST, Air.OPEN, Air.LONER, Air.CARE = 1.4, 0.2, 0.18, 0.16 -- ... each point of trust, of a trusting nature over 50, of a loner, of caution
Air.LONELY, Air.NEED, Air.KIN = 0.12, 6, 60 -- each point of loneliness, each level of hunger or thirst, one of theirs
Air.AFTER = 14                -- somebody has answered already: that much less
Air.GREY = 8                  -- luck, either way
Air.FIRST_MS, Air.NEXT_MS = 2200, 3800 -- how soon the first answers, and the next
Air.WITH_MS, Air.CALL_MS = 90000, 300000 -- whoever answered last is who you are talking to, so long; one who called for somebody, longer
Air.GO = 7                    -- to come when called: over this
Air.HELP, Air.KIND, Air.NERVE, Air.GO_KIN = 9, 0.25, 0.15, 22 -- for it: it is a call for help; each point of kindness, of nerve over 50; one of theirs
Air.WHERE = 6                 -- trust from which they say where they are
Air.HONEST = 42               -- honesty under which a wary one names another place
Air.TAKES = 10                -- trust under which one who means harm sees somebody to rob
Air.RAID = 900                -- tiles: this far they go for that
Air.PLENTY = 3                -- so many meals to spare: they can offer some
Air.EVERY = { check = 480, open = 540, trouble = 150, offer = 2 * 1440, siege = 20, miss = 240 } -- game minutes between two of a kind
Air.TROUBLES = 5              -- so often they call out of need; then no more
Air.QUIET = 6                 -- game minutes between two that nobody asked for, on one channel
Air.GONE = 2.2 * 1440         -- they give up on somebody after so long
Air.POSED = 1.5 * 1440        -- "it's me, I'm fine" holds this long
Air.NEAR = 40                 -- nearer than this they don't need a radio to talk
Air.SIEGE = 5                 -- so many of the dead, and running or down: a call for help
Air.TOWN = 330                -- tiles from the middle of a town: in it
Air.COLOUR = { 0.93, 0.90, 0.82 }
Air.TOWNS = { { "Muldraugh", 10754, 9926 }, { "West Point", 11654, 6864 }, { "Riverside", 6450, 5430 }, { "Rosewood", 8159, 11661 }, { "March Ridge", 10130, 12801 },
    { "Louisville", 13077, 2238 }, { "Valley Station", 13447, 5278 }, { "Brandenburg", 2056, 6070 }, { "Ekron", 634, 9746 }, { "Irvington", 2427, 14185 }, { "Echo Creek", 3589, 10952 }, { "Fallas Lake", 7253, 8279 } } -- (the game's own map labels)
Air.KINDS = { church = "church", police = "police", fire = "fire", school = "school", class = "school", hospital = "clinic", clinic = "clinic", medical = "clinic", gas = "gas", warehouse = "warehouse", barn = "barn", motel = "motel", restaurant = "diner", diner = "diner" }

Air.wordHook, Air.willHook = nil, nil
Air.log, Air.queue, Air.sent, Air.marked = {}, {}, {}, {}
Air.BESIDE = 10               -- tiles: near enough to talk without a radio
Air.CALLS = { trouble = true, siege = true, missing = true, check = true, offer = true, call = true }
Air.MATTERS = { truth = 60, pose = 60, coming = 40, fine = 30, back = 40 } -- what they were waiting to hear: they answer, whatever they make of you
Air.with = nil                -- { id, at, kind }: whose words you heard last, meant for you or for anybody
Air.last = nil                -- the last thing sent, for tests
Air.count = { sent = 0, answered = 0, silent = 0, came = 0 }
local num, lastOpen, logN = 0, {}, 0

local function name(rec) return Store.fullName(rec) end
local function pe(rec, k) return Traits.personality(rec, k) end
local function clamp(v, a, b) return math.max(a, math.min(b, v)) end
local function luck() return (ZombRand(2001) / 1000 - 1) * Air.GREY end
local function state(rec) return HN.RT.walkState(rec.id) end
local function you() return getSpecificPlayer(0) end

---------------------------------------------------------------------------
-- Where: in words
---------------------------------------------------------------------------

-- What stands there, by the map: "a church", "a house"; else "a place".
local function building(x, y)
    local world = getWorld ~= nil and getWorld() or nil
    local grid = world ~= nil and world:getMetaGrid() or nil
    local def = grid ~= nil and grid:getBuildingAt(math.floor(x), math.floor(y), 0) or nil
    if def == nil then return "place" end
    local rooms = def:getRooms()
    for i = 0, rooms:size() - 1 do
        local n = string.lower(tostring(rooms:get(i):getName()))
        for word, kind in pairs(Air.KINDS) do if string.find(n, word, 1, true) ~= nil then return kind end end
    end
    return "house"
end
function Air.town(x, y)
    local best, bd = nil, nil
    for i = 1, #Air.TOWNS do
        local d = HN.dist2(x, y, Air.TOWNS[i][2], Air.TOWNS[i][3])
        if bd == nil or d < bd then best, bd = Air.TOWNS[i], d end
    end
    return best, math.sqrt(bd)
end
function Air.spot(x, y)
    local what = getText("IGUI_HNT_airplace_" .. (HN.tryOnce("air.building", building, x, y) or "place"))
    local t, d = Air.town(x, y)
    if d <= Air.TOWN then return getText("IGUI_HNT_airspot_in", what, t[1]) end
    return getText("IGUI_HNT_airspot_by", what, getText(Thread.way(x - t[2], y - t[3])), t[1])
end
function Air.soon(mins) return getText("IGUI_HNT_airtime_" .. (mins < 20 and 1 or mins < 45 and 2 or mins < 90 and 3 or mins < 300 and 4 or 5)) end

---------------------------------------------------------------------------
-- Your set
---------------------------------------------------------------------------

local function usable(d) return d ~= nil and d:getIsTwoWay() and not d:getIsTelevision() end
-- The set you would talk into: in your hand, in the car, or standing within reach; the one that is
-- on first. Returns its device data, or nil; and what is the matter with it: "off", "muted".
function Air.yourDevice(player)
    player = player or you()
    if player == nil then return nil, "none" end
    local off = nil
    local function try(d)
        if not usable(d) then return nil end
        if not d:getIsTurnedOn() then off = off or d return nil end
        return d
    end
    local r = player:getEquipedRadio()
    local d = r ~= nil and try(r:getDeviceData()) or nil
    if d == nil then
        local v = player:getVehicle()
        local part = v ~= nil and v:getPartById("Radio") or nil
        d = part ~= nil and try(part:getDeviceData()) or nil
    end
    if d == nil then
        local list = getZomboidRadio():getDevices()
        for i = 0, list:size() - 1 do
            local o = list:get(i)
            if o ~= nil and math.abs(o:getX() - player:getX()) <= 2.5 and math.abs(o:getY() - player:getY()) <= 2.5 and math.floor(o:getZ()) == math.floor(player:getZ()) then
                d = try(o:getDeviceData())
                if d ~= nil then break end
            end
        end
    end
    if d == nil then return off, off ~= nil and "off" or "none" end
    if d:getMicIsMuted() then return d, "muted" end
    return d, nil
end
Air.yourSet = function() -- (a test has its own)
    local p = you()
    local d, why = Air.yourDevice(p)
    if d == nil or why == "off" then return nil, why end
    return { ch = d:getChannel(), r = d:getTransmitRange(), x = p:getX(), y = p:getY(), z = math.floor(p:getZ()), muted = why == "muted" }
end

---------------------------------------------------------------------------
-- What you have heard
---------------------------------------------------------------------------

function Air.label(rec)
    if rec == nil then return getText("IGUI_HNT_airvoice") end
    local p = you()
    if p ~= nil and Talk.knowsName(rec, p) then return name(rec) end
    return getText(rec.female and "IGUI_HNT_airvoice_f" or "IGUI_HNT_airvoice_m")
end
local function note(l)
    logN = logN + 1
    l.at, l.n = Places.now(), logN
    Air.log[#Air.log + 1] = l
    if #Air.log > Air.KEEP then table.remove(Air.log, 1) end
    return l
end
Air.note = note
function Air.version() return logN end
-- On your map: what you were told of. The same thing at the same spot once.
function Air.mark(kind, x, y)
    if Word.markHook == nil or x == nil then return false end
    for i = 1, #Air.marked do local m = Air.marked[i] if m[1] == kind and HN.dist2(m[2], m[3], x, y) <= 100 then return false end end
    Air.marked[#Air.marked + 1] = { kind, x, y }
    if #Air.marked > 60 then table.remove(Air.marked, 1) end
    Word.markHook(kind, x, y)
    return true
end
-- They have heard this voice. That is not having met: a voice is no face, and no company.
function Air.voice(rec, who)
    rec.voices = rec.voices or {}
    if rec.voices[who] == nil then
        local n, old, oldK = 0, nil, nil
        for k, t in pairs(rec.voices) do n = n + 1 if old == nil or t < old then old, oldK = t, k end end
        if n >= 20 then rec.voices[oldK] = nil end
    end
    rec.voices[who] = Places.now()
end

-- The voices you have heard, by channel, with your character: book[channel] = { [id] = game minute }.
function Air.book()
    local p = you()
    if p == nil then return {} end
    local md = p:getModData()
    md.HumanNatureRadio = md.HumanNatureRadio or {}
    return md.HumanNatureRadio
end
function Air.write(ch, id)
    local b, k = Air.book(), "c" .. ch
    b[k] = b[k] or { ch = ch, who = {} }
    b[k].at, b[k].who[id] = Places.now(), Places.now()
end
-- The channels where you have heard somebody, latest first: { ch, at, names }.
function Air.known()
    local out, open = {}, false
    for _, e in pairs(Air.book()) do
        local names = {}
        for id in pairs(e.who or {}) do
            local r = Store.get(id)
            local n = r ~= nil and Air.label(r) or nil
            local has = n == nil
            for i = 1, #names do if names[i] == n then has = true end end
            if not has then names[#names + 1] = n end
        end
        table.sort(names)
        out[#out + 1] = { ch = e.ch, at = e.at or 0, names = names, open = e.ch == Radio.OPEN or nil }
        if e.ch == Radio.OPEN then open = true end
    end
    if not open then out[#out + 1] = { ch = Radio.OPEN, at = -1, names = {}, open = true } end -- (everybody knows that one)
    table.sort(out, function(a, b) if a.at ~= b.at then return a.at > b.at end return a.ch < b.ch end)
    return out
end

-- Your set gave this out (OnDeviceText): what you heard is what the game let through.
function Air.heard(id, text)
    local m = Air.sent[id]
    if m == nil or m.heard then return end
    m.heard = true
    local rec = Store.get(m.by)
    if m.pre ~= nil and text ~= nil and string.sub(text, 1, #m.pre) == m.pre then text = string.sub(text, #m.pre + 1) end -- (the name stands before it in the window anyway)
    note({ who = m.by, name = Air.label(rec), text = text or m.text, ch = m.ch, kind = m.kind })
    Air.write(m.ch, m.by)
    Air.with = { id = m.by, ch = m.ch, at = HN.now(), kind = m.kind, it = m.it }
    if m.tells ~= nil then HN.tryOnce("air.tells", m.tells) end
    if m.names and rec ~= nil then Talk.knowName(rec, you()) end
end
-- (In bad weather the game garbles the words and throws the codes away. It carries a line while the
-- call that sends it still runs, so what comes out meanwhile is ours: Air.sending. Every set that is
-- on gives it out, the one left at home too: only what comes out of a set beside you is heard.)
Air.EAR = 5
local function onDeviceText(guid, codes, x, y, z, line)
    local id = type(codes) == "string" and tonumber(string.match(codes, "^HNR=(%d+)$") or "") or nil
    if id == nil and (codes == nil or codes == "") and Air.sending ~= nil then id = Air.sending.id end
    if id == nil then return end
    if type(x) == "number" and not (x == -1 and y == -1 and z == -1) then
        local p = you()
        if p == nil or math.floor(p:getZ()) ~= math.floor(z or 0) or HN.dist2(p:getX(), p:getY(), x, y) > Air.EAR * Air.EAR then return end
    end
    Air.heard(id, line)
end
function Air.onDeviceText(...) return HN.tryOnce("air.text", onDeviceText, ...) end

---------------------------------------------------------------------------
-- Said into a set
---------------------------------------------------------------------------

-- To your set, by the game. (A test has its own ear.)
Air.toYou = function(m)
    -- (a set in a room or a car gives out static however far it came: nothing for us to hear in that)
    local p = you()
    if p == nil or HN.dist2(p:getX(), p:getY(), m.x, m.y) > m.r * m.r then return end
    local rec = Store.get(m.by)
    local text = m.text
    if rec ~= nil and Talk.knowsName(rec, you()) then
        m.pre = tostring(rec.first) .. ": "
        text = m.pre .. text
    end
    Air.sending = m
    HN.tryOnce("air.transmit", Air.transmit, m, text)
    Air.sending = nil
end
function Air.transmit(m, text)
    local c = Air.COLOUR
    getZomboidRadio():SendTransmission(math.floor(m.x), math.floor(m.y), m.ch, text, "", "HNR=" .. math.floor(m.id), c[1], c[2], c[3], m.r, false)
end

-- Can this one hear that? Their set, or nil.
function Air.hears(o, m)
    if o.id == m.by or o.x == nil or Needs.asleep(o) then return nil end
    local rd = Radio.set(o)
    if rd == nil then return nil end
    Radio.tune(o, rd)
    if rd.ch ~= m.ch or HN.dist2(o.x, o.y, m.x, m.y) > m.r * m.r or Traits.has(o, "base:deaf") then return nil end
    return rd
end
function Air.hearers(m)
    local out = {}
    for _, o in pairs(Store.records()) do
        local rd = Air.hears(o, m)
        if rd ~= nil then out[#out + 1] = { rec = o, rd = rd, d = math.sqrt(HN.dist2(o.x, o.y, m.x, m.y)) } end
    end
    table.sort(out, function(a, b) return a.rec.id < b.rec.id end)
    return out
end

local function send(m)
    num = num + 1
    m.id = num
    Air.sent[num] = m
    Air.sent[num - Air.KEEP] = nil
    Air.last = m
    Air.count.sent = Air.count.sent + 1
    return m
end

-- What they say, in their own way: key, args and the text. nil: a thing it names is missing.
local function words(rec, thought, things)
    if Air.wordHook ~= nil then
        local t = HN.tryOnce("air.wordHook", Air.wordHook, rec, thought, things)
        if t ~= nil then return nil, nil, t end
    end
    local key = Talk.wording(thought, Talk.manner(rec, state(rec)))
    local names, args = Thread.data.slots[key], nil
    if names ~= nil then
        args = {}
        for i = 1, #names do
            args[i] = things ~= nil and things[names[i]] or nil
            if args[i] == nil then return nil end
        end
    end
    return key, args, Talk.text(key, args)
end

-- They say this. more: { kind, it, tells = fn() when you hear it, names = they say who they are,
-- ch = another channel than theirs }. Returns what was sent, or nil: no set, or nothing to say.
function Air.speak(rec, thought, things, more)
    if not Air.ON or rec.x == nil or Needs.asleep(rec) then return nil end
    local rd = Radio.set(rec)
    if rd == nil then return nil end
    more = more or {}
    local ch = more.ch or Radio.tune(rec, rd)
    if not Radio.takes(rd, ch) then return nil end
    local key, args, text = words(rec, thought, things)
    if text == nil then return nil end
    local body = HN.RT.bodies[rec.id]
    local m = send({ by = rec.id, x = rec.x, y = rec.y, z = rec.z, ch = ch, r = rd.r, thought = thought, text = text, kind = more.kind, it = more.it, tells = more.tells, names = more.names })
    if body ~= nil then
        m.x, m.y = body:getX(), body:getY()
        if key ~= nil then Talk.say(rec.id, body, key, args) end -- (you may be standing beside them)
        if HN.Sound ~= nil then HN.tryOnce("air.noise", HN.Sound.make, body, rec, state(rec), "whisper", HN.now(), m.x, m.y, math.floor(body:getZ()), false) end
    end
    HN.log(name(rec) .. " on " .. Radio.mhz(ch) .. ": " .. text)
    HN.tryOnce("air.send", Air.toYou, m)
    if HN.Mood ~= nil then HN.Mood.spoke(rec) end
    return m
end

-- In a moment: fn runs then. (A list, looked at once a second.)
local function soon(ms, fn) Air.queue[#Air.queue + 1] = { at = HN.now() + ms, fn = fn } end
Air.soon_ = soon

---------------------------------------------------------------------------
-- What they make of it
---------------------------------------------------------------------------

function Air.danger(rec)
    local st, body = HN.RT.walk[rec.id], HN.RT.bodies[rec.id]
    return body ~= nil and st ~= nil and (Goals.urgent(st) or Goals.zombieNear(st, HN.now(), body:getX(), body:getY(), 10))
end
-- Somebody to rob, to them?
function Air.harms(rec, who)
    return Defend.hostile(rec) and not Party.kin(rec, who) and Bond.trust(rec, who) < Air.TAKES
end
-- Over 0: they say something back.
function Air.will(rec, who, kind)
    if Air.danger(rec) then return -100 end
    local v = Air.BASE + Bond.trust(rec, who) * Air.TRUST + (pe(rec, "trust") - 50) * Air.OPEN - (pe(rec, "loner") - 50) * Air.LONER - (pe(rec, "caution") - 50) * Air.CARE
    v = v + math.max(Needs.level(rec, "hunger"), Needs.level(rec, "thirst")) * Air.NEED
    if HN.Mood ~= nil then v = v + HN.Mood.lonely(rec) * Air.LONELY end
    if Party.kin(rec, who) then v = v + Air.KIN end
    if Air.harms(rec, who) then v = v + 10 end
    if Air.willHook ~= nil then v = v + (HN.tryOnce("air.will", Air.willHook, rec, who, kind) or 0) end
    return v
end
-- Would they come? Over 0: yes. And what weighs most against it: "far", "scared", "hurt", "trust".
function Air.comes(rec, who, x, y, help)
    if rec.party ~= nil and rec.party.lost == nil and rec.party.w ~= who then return -100, "trust" end -- (they go with somebody else, and stay with them)
    local kin = Party.kin(rec, who)
    local v = Bond.trust(rec, who) + (pe(rec, "kindness") - 50) * Air.KIND + (kin and Air.GO_KIN or 0) + (help and Air.HELP or 0) - Air.GO
    local fright = math.max(0, 50 - pe(rec, "nerve")) * Air.NERVE * 2
    local far = Come.far(rec, x, y) * Come.TILE
    local cost = Come.cost(rec, x, y) + fright
    local why = Health.overall(rec) < 55 and "hurt" or fright > far and fright > 3 and "scared" or far > 4 and "far" or "trust"
    return v - cost, why
end

---------------------------------------------------------------------------
-- What they know
---------------------------------------------------------------------------

Air.topics = {}
local T = Air.topics
local function place(kind, weight)
    return { name = kind, mark = kind, find = function(rec, who)
        if rec.places == nil or Bond.trust(rec, who) < HN.Chat.TRUTH and not Party.kin(rec, who) then return nil end
        for i = 1, #rec.places do
            local e = rec.places[i]
            if e.k == kind and e.no == nil and e.q == nil and (rec.home == nil or e.b ~= rec.home.b or Party.kin(rec, who)) then return weight, e end
        end
        return nil
    end, slots = function(rec, e) return { spot = Air.spot(e.x, e.y) } end,
    tell = function(o, ost, rec, e)
        for _, q in ipairs(o.places or {}) do if q.k == kind and HN.dist2(q.x, q.y, e.x, e.y) < 100 then return false end end
        Places.remember(o, e.k, e.x, e.y, e.z, e.sx, e.sy, e.b, Places.now()).told = rec.id
        Goals.news(o.id)
        return true
    end }
end
T[#T + 1] = { name = "dead", mark = "dead", find = function(rec)
    local d = state(rec).dz
    if d == nil then return nil end
    local w, best, it = Flee.worldMinutes(), nil, nil
    for s = 1, Flee.DANGER_SPOTS do
        local t = d.t[s]
        if t ~= nil and w - t < Flee.dangerMinutes(rec, d.n[s]) then
            local v = 24 + math.min(20, (d.n[s] or 1) * 2)
            if best == nil or v > best then best, it = v, { x = d.x[s], y = d.y[s], z = d.z[s], n = d.n[s] or 1, t = t } end
        end
    end
    return best, it
end, slots = function(rec, it) return { spot = Air.spot(it.x, it.y), many = getText("IGUI_HNT_many_" .. (it.n <= 1 and 1 or it.n <= 3 and 2 or it.n <= 7 and 3 or 4)) } end,
    tell = function(o, ost, rec, it) Flee.danger(o, ost, it.t, it.x, it.y, it.z, it.n) return true end }
T[#T + 1] = place("water", 22)
T[#T + 1] = place("food", 20)
T[#T + 1] = { name = "gone", find = function(rec)
    local g = Folk.gone(rec)
    if g == nil or Places.now() - g.at > 4 * 1440 then return nil end
    return g.close and 30 or 16, g
end, slots = function(_, g) return { gone = g.name } end }

-- (HN_News, when it is there: what people have seen and been told of the world. A piece is bent a
-- little by whoever tells it, as face to face, and whoever hears it knows it from then on.)
Air.NEWS = { dead = "gone", thick = "thick", food = "plenty", bare = "bare", seen = "seen", lives = "lives", left = "left", hurt = "hurt", fight = "fight" }
T[#T + 1] = { name = "news", key = function(p) return "air." .. Air.NEWS[p.k] end, find = function(rec, who)
    local News = HN.News
    if News == nil or News.top == nil then return nil end
    -- (who is hurt, or lives where, is not for a voice they don't trust)
    local open = Party.kin(rec, who) or Bond.trust(rec, who) >= HN.Chat.TRUTH
    local best = News.top(rec, 1, nil, function(p) return Air.NEWS[p.k] == nil or p.who == who or p.who == rec.id or p.k == "dead" and p.wn == nil or p.k ~= "dead" and p.who ~= nil and p.wn == nil or (p.k == "lives" or p.k == "hurt" or p.k == "food") and not open or rec.airTold ~= nil and rec.airTold[who .. ">news>" .. tostring(p.o)] ~= nil end)[1]
    if best == nil then return nil end
    local p = {}
    for k, v in pairs(best) do p[k] = v end
    p.name = p.o -- (told once to each)
    if News.bend ~= nil then News.bend(p, rec) end
    return 12 + math.min(24, News.worth(rec, best) * 2), p
end, slots = function(_, p) return { gone = p.wn, other = p.wn, name = p.on or getText("IGUI_HNT_airsomebody"), spot = Air.spot(p.x, p.y) } end,
    tell = function(o, _, rec, p) return HN.News.hear(o, p, "radio") ~= nil end }

-- The one thing they would tell this one. Nothing is told to the same one twice.
function Air.topic(rec, who)
    local best, bestV, bestIt, bestKey = nil, 0, nil, nil
    rec.airTold = rec.airTold or {}
    for i = 1, #T do
        local v, it = HN.tryOnce("air.find." .. T[i].name, T[i].find, rec, who)
        if v ~= nil then
            local k = who .. ">" .. T[i].name .. ">" .. tostring(it.o ~= nil and it.o or it.x ~= nil and math.floor(it.x / 20) .. "," .. math.floor(it.y / 20) or it.name)
            if rec.airTold[k] == nil and v > bestV then best, bestV, bestIt, bestKey = T[i], v, it, k end
        end
    end
    return best, bestIt, bestKey
end
local function remember(rec, k)
    local t, n = rec.airTold, 0
    for _ in pairs(t) do n = n + 1 end
    if n > 40 then rec.airTold = {} t = rec.airTold end
    t[k] = Places.now()
end
-- They say it: whoever hears it knows it from then on. to: your key or an id. Returns what was sent.
function Air.tellNews(rec, who, topic, it, k, ch)
    local m = Air.speak(rec, topic.key ~= nil and topic.key(it) or "air." .. topic.name, topic.slots(rec, it), { kind = "news", it = it, ch = ch, tells = topic.mark ~= nil and function()
        Air.mark(topic.mark, it.x, it.y)
    end or nil })
    if m == nil then return nil end
    remember(rec, k)
    if topic.tell ~= nil then
        for _, h in ipairs(Air.hearers(m)) do
            if Bond.trust(h.rec, rec.id) >= Word.DOUBT then HN.tryOnce("air.tell." .. topic.name, topic.tell, h.rec, state(h.rec), rec, it) end
        end
    end
    return m
end

---------------------------------------------------------------------------
-- You talk
---------------------------------------------------------------------------

local function key() return Grudge.key(you()) end
function Air.talkingTo()
    local w = Air.with
    if w ~= nil and w.ch ~= nil then -- (turned to another channel: they are not there)
        local s = Air.yourSet()
        if s == nil or s.ch ~= w.ch then return nil end
    end
    if w == nil or HN.now() - w.at > (Air.CALLS[w.kind] and Air.CALL_MS or Air.WITH_MS) then return nil end
    return Store.get(w.id), w
end
-- Meals you could part with.
function Air.yourFood()
    local p, n = you(), 0
    local l = p:getInventory():getItems()
    for i = 0, l:size() - 1 do if instanceof(l:get(i), "Food") then n = n + 1 end end
    return n
end
-- Another place than yours, to name: a town that is not the one you are at.
local function elsewhere(x, y)
    local t = Air.town(x, y)
    local best, bd = nil, nil
    for i = 1, #Air.TOWNS do
        local o = Air.TOWNS[i]
        local d = HN.dist2(x, y, o[2], o[3])
        if o ~= t and (bd == nil or d < bd) then best, bd = o, d end
    end
    return best[2], best[3]
end

-- All you could say now, what fits best first: { kind, key, args, lie, x, y, to }.
function Air.offers()
    local out = {}
    local s, why = Air.yourSet()
    if s == nil or s.muted then return out, s ~= nil and "muted" or why end
    local rec, w = Air.talkingTo()
    local function add(kind, args, more)
        local o = more or {}
        o.kind, o.key, o.args = kind, "IGUI_HNT_airyou_" .. (o.lie and kind .. "_lie" or kind), args
        out[#out + 1] = o
    end
    if rec ~= nil then
        local kind = w.kind
        if rec.missing ~= nil and kind == "missing" then
            add("truth", { rec.missing.name }, { to = rec.id })
            add("pose", nil, { to = rec.id, lie = true })
        end
        if kind == "trouble" or kind == "siege" then add("coming", nil, { to = rec.id }) end
        if kind == "check" then add("fine", nil, { to = rec.id }) end
        if not Talk.knowsName(rec, you()) then add("who", nil, { to = rec.id }) end
        add("how", nil, { to = rec.id })
        add("news", nil, { to = rec.id })
        add("where", nil, { to = rec.id })
        if rec.come ~= nil and rec.come.who == key() then add("back", nil, { to = rec.id }) else add("come", { Air.spot(s.x, s.y) }, { to = rec.id, x = s.x, y = s.y, here = true }) end
    end
    if rec == nil then add("anyone") end
    add("help", { Air.spot(s.x, s.y) }, { x = s.x, y = s.y, here = true })
    for _, k in ipairs({ "dead", "water" }) do
        local p = Word.spot(k)
        if p ~= nil then add(k, { Air.spot(p.x, p.y) }, { x = p.x, y = p.y, at = p }) end
    end
    add("food", { Air.spot(s.x, s.y) }, { x = s.x, y = s.y, here = true, lie = Air.yourFood() < 2 })
    add("mine", { Air.spot(s.x, s.y) }, { x = s.x, y = s.y, here = true })
    local ex, ey = elsewhere(s.x, s.y)
    add("mine", { Air.spot(ex, ey) }, { x = ex, y = ey, lie = true })
    if rec ~= nil then add("anyone") end
    return out
end

-- One of them answers in a moment, on the channel they were spoken to on. n: how many have already.
local function answer(rec, n, thought, things, more, ch)
    more = more or {}
    more.ch = more.ch or ch
    Air.count.answered = Air.count.answered + 1
    soon(Air.FIRST_MS + n * Air.NEXT_MS + ZombRand(1200), function()
        if Store.get(rec.id) == nil or Air.danger(rec) then return end
        Air.speak(rec, thought, things, more)
    end)
end

-- Where they are: true, another place, or not said. Returns thought, things, x, y, whether it is so.
function Air.whereIs(rec, who)
    if Air.harms(rec, who) then return "air.lure", { spot = Air.spot(rec.x, rec.y) }, rec.x, rec.y, true end
    if Party.kin(rec, who) or Bond.trust(rec, who) + (50 - pe(rec, "caution")) * 0.12 >= Air.WHERE then return "air.where", { spot = Air.spot(rec.x, rec.y) }, rec.x, rec.y, true end
    if pe(rec, "honesty") < Air.HONEST then
        local x, y = elsewhere(rec.x, rec.y)
        return "air.where", { spot = Air.spot(x, y) }, x, y, false
    end
    return "air.notsaying", nil
end

local HOW = { hurt = "air.howhurt", thirsty = "air.howthirsty", hungry = "air.howhungry", tired = "air.howtired", ok = "air.howok" }
local one = {} -- what a word to one of them does: fn(rec, st, who, o) -> thought, things, more
one.who = function(rec, st, who)
    if Bond.trust(rec, who) + (50 - pe(rec, "caution")) * 0.1 < -1 and not Party.kin(rec, who) then return "air.noname" end
    return "air.name", { name = name(rec) }, { names = true }
end
one.how = function(rec, st, who) Bond.deed(rec, who, "word", "you") return HOW[Talk.state(rec)] end
one.where = function(rec, st, who)
    local thought, things, x, y, so = Air.whereIs(rec, who)
    if x == nil then return thought end
    rec.airSaid = { x = x, y = y, so = so, at = Places.now() }
    return thought, things, { kind = "where", tells = function() Air.mark("other", x, y) end }
end
one.fine = function(rec, st, who) Bond.deed(rec, who, "word", "you") if rec.air ~= nil then rec.air.missed = nil end return "air.good" end
one.coming = function(rec, st, who)
    local need = rec.air ~= nil and rec.air.need or nil
    if need ~= nil then Word.promise(rec, who, need) end
    return "air.hurry"
end
one.back = function(rec) if rec.come ~= nil then Come.stop(rec, "you said not to") end return "air.good" end
one.come = function(rec, st, who, o)
    if Air.harms(rec, who) then Come.start(rec, o.x, o.y, o.z, who, "rob") return "air.coming", { soon = Air.soon(Come.minutes(rec, o.x, o.y)) } end
    local v, why = Air.comes(rec, who, o.x, o.y, false)
    if v + luck() * 0.4 <= 0 then return "air.cant" .. why end
    local mins = Come.minutes(rec, o.x, o.y)
    Come.start(rec, o.x, o.y, o.z, who, "call")
    return "air.coming", { soon = Air.soon(mins) }
end
one.truth = function(rec, st, who)
    local m = rec.missing
    if m == nil then return "air.again" end
    Air.found(rec)
    Bond.deed(rec, who, "news", "you")
    return m.close and "air.grief" or "air.sorry", { gone = m.name }
end
one.pose = function(rec, st, who)
    local m = rec.missing
    if m == nil then return "air.again" end
    m.posed, m.by = Places.now(), who
    return "air.relief"
end

-- They hear where you are, and say nothing.
function Air.lurk(rec, who, x, y, z)
    if rec.come ~= nil or not Air.harms(rec, who) or HN.dist2(rec.x, rec.y, x, y) > Air.RAID * Air.RAID then return false end
    local v = (pe(rec, "nerve") - 50) * 0.3 + (pe(rec, "ambition") - 50) * 0.15 + Needs.level(rec, "hunger") * 8 + 6 - Come.cost(rec, x, y)
    if v + luck() * 0.5 <= 0 then return false end
    return Come.start(rec, x, y, z, who, "rob")
end

-- You say it. o: one of Air.offers. Returns true, or nil and why not.
function Air.say(o)
    local s, why = Air.yourSet()
    if s == nil or s.muted then return nil, s ~= nil and "muted" or why end
    local who, player = key(), you()
    if o.here then o.x, o.y, o.args = s.x, s.y, { Air.spot(s.x, s.y) } end -- (where you are as you say it)
    local text = Talk.text(o.key, o.args)
    HN.tryOnce("air.yousay", function() player:Say(text) end)
    note({ you = true, name = getText("IGUI_HNT_airyou"), text = text, ch = s.ch, lie = o.lie })
    local m = send({ by = who, x = s.x, y = s.y, z = s.z, ch = s.ch, r = s.r, text = text, kind = o.kind })
    HN.log("You on " .. Radio.mhz(s.ch) .. ": " .. text .. (o.lie and " (not so)" or ""))
    local all, reach = Air.hearers(m), {}
    o.z = s.z
    for _, h in ipairs(all) do
        Air.voice(h.rec, who)
        -- (whoever stands beside you needs no radio to answer)
        local b = HN.RT.bodies[h.rec.id]
        local here = b ~= nil and math.floor(b:getZ()) == s.z and HN.dist2(b:getX(), b:getY(), s.x, s.y) <= Air.BESIDE * Air.BESIDE
        if h.d <= h.rd.r and not here then reach[#reach + 1] = h end
    end
    m.heardBy = #all
    local n = 0
    -- to one of them
    if o.to ~= nil and one[o.kind] ~= nil then
        for _, h in ipairs(reach) do
            if h.rec.id == o.to and not Air.danger(h.rec) then
                local rec, st = h.rec, state(h.rec)
                if Air.will(rec, who, o.kind) + (Air.MATTERS[o.kind] or 12) + luck() > 0 then -- (you are talking already)
                    if o.kind == "news" then
                        local t, it, k = Air.topic(rec, who)
                        n = 1
                        Air.count.answered = Air.count.answered + 1
                        soon(Air.FIRST_MS + ZombRand(1200), function() if t == nil then Air.speak(rec, "air.nothing", nil, { ch = s.ch }) else Air.tellNews(rec, who, t, it, k, s.ch) end end)
                    else
                        local thought, things, more = one[o.kind](rec, st, who, o)
                        if thought ~= nil then n = 1 answer(rec, 0, thought, things, more, s.ch) end
                    end
                end
            end
        end
        if o.kind == "come" then for _, h in ipairs(all) do if h.rec.id ~= o.to then Air.lurk(h.rec, who, o.x, o.y, o.z) end end end
        if n == 0 then Air.count.silent = Air.count.silent + 1 end
        m.answers = n
        return true, n
    end
    -- to anybody
    local list = {}
    for _, h in ipairs(reach) do list[#list + 1] = { rec = h.rec, v = Air.will(h.rec, who, o.kind) + luck() } end
    table.sort(list, function(a, b) if a.v ~= b.v then return a.v > b.v end return a.rec.id < b.rec.id end)
    for _, e in ipairs(list) do
        local rec, st, thought, things, more = e.rec, state(e.rec), nil, nil, nil
        local kin = Party.kin(rec, who)
        local v = e.v - (kin and 0 or n * Air.AFTER)
        if o.kind == "help" then
            if Air.harms(rec, who) then
                if not o.lie and Air.lurk(rec, who, o.x, o.y, o.z) and v > 0 then thought, things = "air.coming", { soon = Air.soon(Come.minutes(rec, o.x, o.y)) } end
            elseif not Air.danger(rec) then
                local go, no = Air.comes(rec, who, o.x, o.y, true)
                if go + luck() * 0.4 > 0 and n < 3 then
                    things = { soon = Air.soon(Come.minutes(rec, o.x, o.y)) }
                    Come.start(rec, o.x, o.y, o.z, who, "help")
                    thought = "air.coming"
                elseif v > 0 then thought = "air.cant" .. no end
            end
        elseif o.kind == "food" then
            if Air.harms(rec, who) then Air.lurk(rec, who, o.x, o.y, o.z)
            elseif Air.offered(rec, who, o.x, o.y, o.z) then
                Word.promise(rec, who, "food")
                thought, things = "air.coming", { soon = Air.soon(Come.minutes(rec, o.x, o.y)) }
            elseif v > 0 then thought = "air.nothanks" end
        elseif o.kind == "mine" then
            rec.heardYou = { x = math.floor(o.x), y = math.floor(o.y), at = Places.now(), lie = o.lie }
            Air.lurk(rec, who, o.x, o.y, o.z)
            if v > 0 then thought = "air.good" end
        elseif o.kind == "dead" or o.kind == "water" then
            local how = Word.tell(rec, st, who, o.kind, false, o.at)
            if v > 0 then thought = how == "told" and "air.thanks" or how == "knew" and "air.knew" or how == "doubts" and "air.doubt" or nil end
        elseif v > 0 then thought = rec.missing ~= nil and "air.here" or kin and "air.herekin" or "air.here" end
        if thought ~= nil then
            answer(rec, n, thought, things, more or { kind = "here" }, s.ch)
            n = n + 1
        end
    end
    if n == 0 then Air.count.silent = Air.count.silent + 1 end
    m.answers = n
    return true, n
end
one.news = function() end

-- Somebody says there is food at (x, y). Do they go? (you, or another survivor)
function Air.offered(rec, who, x, y, z)
    if rec.come ~= nil or Air.danger(rec) or Party.of(rec.id) ~= nil or rec.party ~= nil then return false end
    local v = Needs.level(rec, "hunger") * 14 + Bond.trust(rec, who) + (pe(rec, "trust") - 50) * 0.3 - (pe(rec, "caution") - 50) * 0.2 - (pe(rec, "loner") - 50) * 0.1
        + (HN.Mood ~= nil and HN.Mood.lonely(rec) * 0.08 or 0) - Come.cost(rec, x, y) - 8
    if v + luck() * 0.5 <= 0 then return false end
    return Come.start(rec, x, y, z or 0, who, "food")
end

---------------------------------------------------------------------------
-- They talk among themselves
---------------------------------------------------------------------------

local function book(rec) rec.air = rec.air or {} return rec.air end
local function due(rec, kind)
    local a = book(rec)
    a.next = a.next or {}
    local t = a.next[kind]
    return t == nil or Places.now() >= t
end
local function rest(rec, kind) book(rec).next[kind] = Places.now() + Air.EVERY[kind] * (0.7 + 0.6 * ZombRand(1000) / 1000) end
-- Has it been quiet on this channel?
local function quiet(ch)
    local t = lastOpen[ch]
    return t == nil or Places.now() - t >= Air.QUIET
end

-- What are they out of? "water", "food", "care" or nil.
function Air.need(rec)
    if Needs.level(rec, "thirst") >= 3 and Give.spare(rec, "water") == nil then return "water" end
    if Needs.level(rec, "hunger") >= 3 and Give.spare(rec, "food") == nil then return "food" end
    if Health.wantsBandage(rec) ~= nil and HN.Treat.pick(rec, false) == nil then return "care" end
    return nil
end

-- Those who hear one of them: who says something back, who goes there.
function Air.among(rec, m, kind, need)
    local n = 0
    for _, h in ipairs(Air.hearers(m)) do
        local o = h.rec
        local there = h.d <= h.rd.r
        Air.voice(o, rec.id)
        if kind == "trouble" or kind == "siege" then
            if Air.harms(o, rec.id) then Air.lurk(o, rec.id, rec.x, rec.y, rec.z)
            elseif o.come == nil and not Air.danger(o) and n < 2 and (kind == "siege" or Give.spare(o, need) ~= nil) and not Radio.yours(o) then
                local go = Air.comes(o, rec.id, rec.x, rec.y, true)
                if go + luck() * 0.4 > 0 then
                    local mins = Come.minutes(o, rec.x, rec.y)
                    Come.start(o, rec.x, rec.y, rec.z, rec.id, "aid")
                    Grudge.deed(rec, o.id, "word")
                    if there then n = n + 1 answer(o, n - 1, "air.coming", { soon = Air.soon(mins) }, { ch = m.ch }) end
                end
            end
        elseif kind == "offer" then
            if n < 2 and not Radio.yours(o) and Air.offered(o, rec.id, rec.x, rec.y, rec.z) then
                n = n + 1
                if there then answer(o, n - 1, "air.coming", { soon = Air.soon(Come.minutes(o, rec.x, rec.y)) }, { ch = m.ch }) end
            end
        elseif n == 0 and there and Air.will(o, rec.id, kind) + luck() > 0 then
            n = 1
            Air.count.answered = Air.count.answered + 1
            local a, b = rec.id, o.id
            Air.voice(rec, b)
            Grudge.deed(rec, b, "word") Grudge.deed(o, a, "word")
            soon(Air.FIRST_MS + ZombRand(1500), function()
                local x, y = Store.get(a), Store.get(b)
                if x == nil or y == nil or Air.danger(y) then return end
                local t, it, k = Air.topic(y, a)
                if t ~= nil then Air.tellNews(y, a, t, it, k, m.ch) else Air.speak(y, Party.kin(y, a) and "air.herekin" or "air.here", nil, { kind = "here", ch = m.ch }) end
                soon(Air.NEXT_MS + ZombRand(1500), function()
                    x = Store.get(a)
                    if x == nil or Air.danger(x) or Store.get(b) == nil then return end
                    local t2, it2, k2 = Air.topic(x, b)
                    if t2 ~= nil then Air.tellNews(x, b, t2, it2, k2, m.ch) elseif t ~= nil then Air.speak(x, "air.thanks", nil, { kind = "here", ch = m.ch }) else Air.speak(x, HOW[Talk.state(x)], nil, { kind = "here", ch = m.ch }) end
                end)
            end)
        end
    end
    return n
end

-- They say this now, if it still holds. Returns what was sent.
function Air.do_(rec, what)
    if Store.get(rec.id) == nil or Needs.asleep(rec) then return nil end
    local rd = Radio.set(rec)
    if rd == nil then return nil end
    if what == "trouble" then
        local need = Air.need(rec)
        if need == nil then return nil end
        local a = book(rec)
        a.calls, a.need = (a.calls or 0) + 1, need
        -- (those they live with first; nobody has come: anybody)
        local ch = HN.mod(a.calls, 2) == 1 and Radio.tune(rec, rd) or Radio.OPEN
        if not Radio.takes(rd, ch) then ch = rd.ch end
        local m = Air.speak(rec, "air.need" .. need, { spot = Air.spot(rec.x, rec.y) }, { kind = "trouble", ch = ch, tells = function() Air.mark("other", rec.x, rec.y) end })
        if m ~= nil then Air.among(rec, m, "trouble", need) end
        return m
    end
    if Air.danger(rec) then return nil end
    if what == "check" then
        local a = book(rec)
        local s = Radio.yours(rec) and Air.yourSet() or nil
        local how = Talk.state(rec)
        local m = Air.speak(rec, a.missed ~= nil and a.missed >= 2 and "air.worried" or how == "ok" and "air.check" or HOW[how], nil, { kind = "check" })
        if m == nil then return nil end
        a.missed = (a.missed or 0) + 1
        for _, h in ipairs(Air.hearers(m)) do if Party.kin(rec, h.rec.id) then a.missed = nil end end
        if s ~= nil and s.ch == m.ch and a.missed ~= nil then m.toYou = true end
        Air.among(rec, m, "check")
        return m
    elseif what == "open" then
        if not quiet(Radio.OPEN) or not Radio.takes(rd, Radio.OPEN) then return nil end
        lastOpen[Radio.OPEN] = Places.now()
        local m = Air.speak(rec, Goals.isNight() and "air.callnight" or "air.call", nil, { kind = "call", ch = Radio.OPEN })
        if m ~= nil then Air.among(rec, m, "call") end
        return m
    elseif what == "offer" then
        if not quiet(Radio.OPEN) or not Radio.takes(rd, Radio.OPEN) then return nil end
        lastOpen[Radio.OPEN] = Places.now()
        local x, y = rec.x, rec.y
        local m = Air.speak(rec, "air.offer", { spot = Air.spot(x, y) }, { kind = "offer", ch = Radio.OPEN, tells = function() Air.mark("other", x, y) end })
        if m ~= nil then Air.among(rec, m, "offer") end
        return m
    end
    return nil
end

-- Somebody they live or travel with who is not here.
local function apart(rec)
    if Radio.yours(rec) then
        local p = you()
        return p ~= nil and HN.dist2(rec.x, rec.y, p:getX(), p:getY()) > Air.NEAR * Air.NEAR
    end
    local l = rec.hh ~= nil and HN.House.members(rec.hh) or Party.of(rec.id) or {}
    for i = 1, #l do
        local o = Store.get(l[i])
        if o ~= nil and o.id ~= rec.id and o.x ~= nil and HN.dist2(rec.x, rec.y, o.x, o.y) > Air.NEAR * Air.NEAR then return true end
    end
    return false
end
local function meals(rec)
    local n = 0
    local function look(l) for i = 1, #(l or {}) do if l[i].ok or l[i].cn ~= nil then n = n + 1 end if l[i].worn then look(l[i].n) end end end
    look(rec.inv)
    look(rec.home ~= nil and rec.home.store or nil)
    return n
end
Air.meals = meals

-- What have they to say this hour? "trouble", "check", "offer", "open" or nil.
function Air.reason(rec, hour)
    local a = book(rec)
    if Air.need(rec) ~= nil then
        if (a.calls or 0) < Air.TROUBLES and due(rec, "trouble") then return "trouble" end
    elseif a.calls ~= nil then a.calls, a.need = nil, nil end
    if rec.come ~= nil then return nil end
    if due(rec, "check") and apart(rec) then return "check" end
    if rec.party ~= nil or Party.of(rec.id) ~= nil then return nil end
    local night = hour >= 20 or hour < 2
    if due(rec, "offer") then
        local bad = Defend.hostile(rec) and pe(rec, "honesty") < 60
        local good = pe(rec, "kindness") >= 60 and meals(rec) >= Air.PLENTY + 1 and pe(rec, "caution") < 60
        if (bad or good) and ZombRand(5) == 0 then return "offer" end
    end
    if due(rec, "open") then
        local v = (HN.Mood ~= nil and HN.Mood.lonely(rec) or 0) * 0.5 - (pe(rec, "loner") - 50) * 0.5 - (pe(rec, "caution") - 50) * 0.3 + (night and 18 or 4)
        if v > ZombRand(100) then return "open" end
    end
    return nil
end

-- Once a game hour for each (queued by HN_Sched).
function Air.hour(id)
    if not Air.ON then return end
    local rec = Store.get(id)
    if rec == nil or rec.x == nil then return end
    if rec.missing ~= nil then HN.tryOnce("air.miss", Air.miss, rec) end
    if Needs.asleep(rec) then return end
    local rd = Radio.set(rec)
    if rd == nil then return end
    Radio.tune(rec, rd)
    local what = Air.reason(rec, HN.hourOfDay())
    if what == nil then return end
    rest(rec, what)
    soon(ZombRand(55) * Goals.minuteMs(), function() local r = Store.get(id) if r ~= nil then Air.do_(r, what) end end)
end

---------------------------------------------------------------------------
-- In a fight they lose
---------------------------------------------------------------------------

Air.WATCH_MS = 5000
local watchAt = 0
-- The dead they know of within 14 tiles.
local function known(st, now, x, y)
    local k, n = st.zk, 0
    if k == nil then return 0 end
    for s = 1, Flee.SPOTS do
        local t = k.t[s]
        if t ~= nil and now - t <= Flee.MEMORY_MS and HN.dist2(x, y, k.x[s], k.y[s]) <= 196 then n = n + 1 end
    end
    return n
end
function Air.watch(now)
    for id, body in pairs(HN.RT.bodies) do
        local st, rec = HN.RT.walk[id], Store.get(id)
        if rec ~= nil and st ~= nil and (st.fleeing or st.down ~= nil or st.stand) and st.zk ~= nil and not st.asleep and Radio.set(rec) ~= nil and due(rec, "siege") then
            local n = known(st, now, body:getX(), body:getY())
            if n >= Air.SIEGE or n >= 2 and (st.down ~= nil or Health.overall(rec) < 50) then
                rest(rec, "siege")
                Store.setPos(rec, body:getX(), body:getY(), body:getZ())
                local ch = nil
                if not Radio.yours(rec) and Radio.channelOf(rec) == Radio.OPEN then ch = Radio.OPEN end
                local m = Air.speak(rec, "air.siege", { spot = Air.spot(rec.x, rec.y), many = getText("IGUI_HNT_many_" .. (n <= 3 and 2 or n <= 7 and 3 or 4)) }, { kind = "siege", ch = ch,
                    tells = function() Air.mark("dead", rec.x, rec.y) end })
                if m ~= nil then
                    book(rec).cry = Places.now()
                    Air.among(rec, m, "siege")
                    return
                end
            end
        end
    end
end
-- They die a moment after calling: it breaks off.
function Air.cut(rec)
    local a = rec.air
    if a == nil or a.cry == nil or Places.now() - a.cry > 6 then return end
    local rd = Radio.set(rec)
    if rd == nil then return end
    local _, _, text = words(rec, "air.cut")
    if text == nil then return end
    local m = send({ by = rec.id, x = rec.x, y = rec.y, z = rec.z, ch = Radio.tune(rec, rd), r = rd.r, thought = "air.cut", text = text, kind = "cut" })
    HN.log(name(rec) .. " on " .. Radio.mhz(m.ch) .. ": " .. text)
    HN.tryOnce("air.send", Air.toYou, m)
end
local onDeath = Carry.onDeath
Carry.onDeath = function(body, rec)
    HN.tryOnce("air.cut", Air.cut, rec)
    return onDeath(body, rec)
end

---------------------------------------------------------------------------
-- The dead man's walkie
---------------------------------------------------------------------------

-- Somebody died where r could not see it: does r not know, and go on calling? True: they have not
-- lost them yet, as far as they know.
function Air.wonders(r, rec)
    if not Air.ON then return false end
    local theirs = Radio.mine(rec)
    if theirs == nil or not theirs.rd.on or Radio.power(theirs.rd) <= 0 or Radio.set(r) == nil or not Party.kin(r, rec.id) then return false end
    -- (right beside each other: nobody has to be told)
    if r.x ~= nil and rec.x ~= nil and HN.dist2(r.x, r.y, rec.x, rec.y) <= Air.NEAR * Air.NEAR then return false end
    if r.missing ~= nil then Air.found(r) end -- (waiting for somebody else already: they give up on that one)
    r.missing = { id = rec.id, name = name(rec), first = rec.first, close = true, at = Places.now(), n = 0, ch = Radio.channelOf(r) }
    HN.log(name(r) .. " does not know that " .. name(rec) .. " is dead")
    return true
end
-- (Round the outside of HN_Folk's own: it tells everybody who knew them. Those who wonder are put
-- back to not knowing: the name off the list of their dead, and no grief.)
local died = Folk.died
Folk.died = function(rec, body)
    local wait = {}
    for id, r in pairs(Store.records()) do
        if id ~= rec.id then
            local st = HN.RT.walk[id]
            local sees = body ~= nil and st ~= nil and Meet.sees(st, rec.id)
            if not sees and HN.tryOnce("air.wonders", Air.wonders, r, rec) == true then wait[#wait + 1] = { r = r, grief = r.grief, n = r.gone ~= nil and #r.gone or 0 } end
        end
    end
    died(rec, body)
    local who = name(rec)
    for i = 1, #wait do
        local w = wait[i]
        w.r.grief = w.grief
        local l = w.r.gone
        if l ~= nil and #l > 0 and l[#l].name == who then table.remove(l) end
        if l ~= nil and #l == 0 then w.r.gone = nil end
    end
end
-- Have they heard of it some other way?
local function knowsOf(rec, m)
    for i = 1, rec.gone ~= nil and #rec.gone or 0 do if rec.gone[i].name == m.name and rec.gone[i].at >= m.at then return true end end
    return false
end
-- Now they know.
function Air.found(rec)
    local m = rec.missing
    if m == nil then return end
    rec.missing = nil
    if knowsOf(rec, m) then return end
    rec.gone = rec.gone or {}
    rec.gone[#rec.gone + 1] = { id = m.id, name = m.name, at = Places.now(), close = m.close }
    if #rec.gone > Folk.GONE_MOST then table.remove(rec.gone, 1) end
    if m.close and HN.Mood ~= nil then HN.tryOnce("mood.grief", HN.Mood.grief, rec, m.name) end
end
function Air.miss(rec)
    local m = rec.missing
    local now = Places.now()
    if knowsOf(rec, m) then rec.missing = nil return end
    if m.posed ~= nil then
        if now - m.posed < Air.POSED then return end
        -- (they never came home: whoever that was, it was not them)
        local by = m.by
        m.posed, m.by, m.n = nil, nil, math.max(m.n, 2)
        Word.caught(rec, by, "dead")
        if not Needs.asleep(rec) and Radio.set(rec) ~= nil then Air.speak(rec, "air.notthem", { gone = m.first }, { kind = "missing", ch = m.ch }) end
        return
    end
    if now - m.at > Air.GONE then
        if not Needs.asleep(rec) then Air.speak(rec, "air.goodbye", { gone = m.first }, { kind = "missing", ch = m.ch }) Air.found(rec) end
        return
    end
    if Needs.asleep(rec) or Radio.set(rec) == nil or not due(rec, "miss") then return end
    rest(rec, "miss")
    m.n = m.n + 1
    local thought = m.n <= 2 and "air.miss" or m.n <= 5 and "air.missworry" or "air.missbeg"
    soon(ZombRand(50) * Goals.minuteMs(), function()
        local r = Store.get(rec.id)
        if r ~= nil and r.missing ~= nil and r.missing.posed == nil then Air.speak(r, thought, { gone = r.missing.first }, { kind = "missing", ch = r.missing.ch }) end
    end)
end

---------------------------------------------------------------------------
-- Time
---------------------------------------------------------------------------

-- Those of yours who are near you use the channel your set is on.
function Air.share()
    local any = false
    for id in pairs(HN.RT.bodies) do local r = Store.get(id) if r ~= nil and Radio.yours(r) then any = true break end end
    if not any then return end -- (nobody of yours about: your set is not asked for)
    local s = Air.yourSet()
    if s == nil then return end
    for id in pairs(HN.RT.bodies) do
        local r = Store.get(id)
        if r ~= nil and Radio.yours(r) and HN.dist2(r.x, r.y, s.x, s.y) <= Air.NEAR * Air.NEAR then Radio.meetYours(r, s.ch) end
    end
end

function Air.step(now)
    for i = #Air.queue, 1, -1 do
        local q = Air.queue[i]
        if q ~= nil and now >= q.at then
            table.remove(Air.queue, i)
            HN.tryOnce("air.say", q.fn)
        end
    end
    if now < watchAt and watchAt - now <= Air.WATCH_MS then return end
    watchAt = now + Air.WATCH_MS
    local any = false
    for _ in pairs(HN.RT.bodies) do any = true break end
    if not any or not Air.ON then return end
    HN.tryOnce("air.watch", Air.watch, now)
    HN.tryOnce("air.share", Air.share)
end

-- What a line on the air may name.
Thread.slots["spot"] = function() return nil end
Thread.slots["soon"] = function() return nil end

function Air.reset()
    Air.log, Air.queue, Air.sent, Air.with, Air.last, Air.marked, Air.sending = {}, {}, {}, nil, nil, {}, nil
    num, logN, lastOpen, watchAt = 0, 0, {}, 0
    for k in pairs(Air.count) do Air.count[k] = 0 end
end
function Air.describe(rec)
    local out = { Radio.describe(rec) }
    if rec.come ~= nil then out[#out + 1] = "On their way to " .. rec.come.x .. "," .. rec.come.y .. " (" .. rec.come.why .. ")" end
    if rec.missing ~= nil then out[#out + 1] = "Goes on calling " .. rec.missing.name end
    if #out == 0 then return nil end
    return table.concat(out, "; ")
end

Events.OnGameStart.Add(Air.reset)
Events.OnDeviceText.Add(Air.onDeviceText)
HN.Sched:add({ name = "air.step", every = 1000, clock = "game", perNpc = false, fn = Air.step, minRealMs = 100, why = "answers on the radio that are due; calls for help" })
HN.Sched:onClock("hour", "air.hour", Air.hour, true)

return Air
