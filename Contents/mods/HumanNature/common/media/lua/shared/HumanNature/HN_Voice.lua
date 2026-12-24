-- Human Nature: voices (v0.1.74, sound-plan.md stage 6; Joe's pick 2026-12-19).
-- Survivors use the game's own player voice clips, the male or female set:
--   * a grunt when a climb starts: "ClimbWindow" through a window, "JumpLow" over a
--     low fence. Voice only, like a player's: the game makes no noise for it.
--   * "hey" when they notice you: the game's quiet callout ("WhisperHey"), with the
--     noise a sneaking player's callout makes, 6 tiles (IsoGameCharacter.Callout:
--     6 sneaking, 30 standing). At most once per Voice.HEY_MS per survivor, and not
--     while fleeing. A full shout (30 tiles) waits for Joe's call.
--   * Each survivor speaks at their own pitch (rec.vp, 0.92 to 1.08, saved), so a
--     group doesn't sound like one person.
-- (v0.1.130, Joe: "i cant hear npc breath") Breathing, as a player's: the game plays
-- one looping voice sound per player (IsoPlayer.updateVocalProperties: "VoiceMale" or
-- "VoiceFemale", restarted whenever it has stopped), and feeds it the player's moodles
-- (ParameterMoodles: "MoodleEndurance", "MoodlePanic" ..., each the level / 4), so the
-- breathing gets heavier when out of breath, scared or tired. Survivors now do the same
-- from their own breath, panic, tiredness, hunger and thirst, at their own pitch, while
-- a player is within Voice.BREATH_R tiles. Too far: stopped. A removed body stops it too.
-- Not built: a scream when a zombie is on them. The game's player voices have no
-- scream short of pain and death, and survivors can't be hurt yet: it waits for
-- fighting.
--
-- Call rate: only when something happens. A climb: once per climb, from the walk
-- check that already sees the climb start (Walk.onClimb). A greeting: once per
-- noticing, from the sight check that already logs "notices you" (Sense.onNotice),
-- and at most once per 20 s per survivor. Each is 2 game calls (play, pitch), and a
-- greeting adds one noise call.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Walk = require "HumanNature/HN_Walk"
local Sense = require "HumanNature/HN_Sense"
local Sound = require "HumanNature/HN_Sound"

local Voice = {}
HN.Voice = Voice

Voice.HEY_MS = 20000
Voice.PITCH_MIN, Voice.PITCH_SPAN = 92, 17   -- 0.92 to 1.08
Voice.CLIMB = { ClimbThroughWindowState = "ClimbWindow", ClimbOverFenceState = "JumpLow" }
Voice.CLIPS = { "ClimbWindow", "JumpLow", "WhisperHey" }
Sound.RADIUS.whisper = 6                      -- a sneaking player's callout

-- Their own pitch, rolled once and saved.
function Voice.pitch(rec)
    if rec.vp == nil then rec.vp = (Voice.PITCH_MIN + ZombRand(Voice.PITCH_SPAN)) / 100 end
    return rec.vp
end

function Voice.clipName(rec, clip)
    if rec.female then return "VoiceFemale" .. clip end
    return "VoiceMale" .. clip
end

-- Play one of the game's player voice clips from the survivor. Returns the name.
function Voice.say(body, rec, clip)
    local name = Voice.clipName(rec, clip)
    local em = body:getEmitter()
    local id = em:playSound(name)
    if id ~= nil and id ~= 0 then em:setPitch(id, Voice.pitch(rec)) end
    return name
end

-- (v0.1.130) Breathing (see the header). near = a player is within Voice.BREATH_R;
-- levels = { Endurance = 0 to 4, Panic = ..., Tired = ..., Hungry = ..., Thirst = ... }.
-- Once a game second per survivor (the "voice.breath" job): one "still playing?" call,
-- and a parameter call only for a level that changed. Returns true while breathing.
Voice.BREATH_R = 20
Voice.MOODLES = { "Endurance", "Panic", "Tired", "Hungry", "Thirst" }
function Voice.breathName(rec)
    if rec.female then return "VoiceFemale" end
    return "VoiceMale"
end
function Voice.breathe(body, rec, st, near, levels)
    local em = body:getEmitter()
    local v = st.vocal
    if not near then
        if v ~= nil and v.body == body then em:stopSound(v.id) end
        st.vocal = nil
        return false
    end
    if v == nil or v.body ~= body or not em:isPlaying(v.id) then
        local id = em:playSound(Voice.breathName(rec))
        if id == nil or id == 0 then
            st.vocal = nil
            return false
        end
        em:setPitch(id, Voice.pitch(rec))
        v = { body = body, id = id, last = {} }
        st.vocal = v
    end
    for i = 1, #Voice.MOODLES do
        local name = Voice.MOODLES[i]
        local value = ((levels and levels[name]) or 0) / 4
        if v.last[name] ~= value then
            em:setParameterValueByName(v.id, "Moodle" .. name, value)
            v.last[name] = value
        end
    end
    return true
end

-- A climb has started (Walk.onClimb).
function Voice.climb(body, rec, st, state)
    local clip = Voice.CLIMB[state]
    if clip == nil then return end
    Voice.say(body, rec, clip)
end

-- The whispered "hey" (v0.2.107: no longer said by itself).
function Voice.greet(body, rec, st, player, now)
    if st.fleeing then return false end
    if st.vHeyAt ~= nil and now - st.vHeyAt < Voice.HEY_MS then return false end
    st.vHeyAt = now
    Voice.say(body, rec, "WhisperHey")
    Sound.make(body, rec, st, "whisper", now, body:getX(), body:getY(), math.floor(body:getZ()), false)
    HN.dlog(Store.fullName(rec) .. " says hey")
    return true
end

Walk.onClimb = function(body, rec, st, state) Voice.climb(body, rec, st, state) end
-- (v0.2.107) Noticing you no longer makes everybody whisper "hey": a greeting is somebody's own
-- choice and words now (HN_Stance.greet). Voice.greet stays for whoever wants the sound.

---------------------------------------------------------------------------
-- One-click self-test (on command only). Plays nothing; changes nothing about the
-- survivor except giving them a pitch if they had none. Last line is the summary.
---------------------------------------------------------------------------
function Voice.selfTest(body, rec, st)
    local lines, ok, n = {}, 0, 0
    local function step(what, fn)
        n = n + 1
        local good, res, detail = pcall(fn)
        local tail = ""
        if detail ~= nil then tail = " (" .. tostring(detail) .. ")" end
        if good and res == true then
            ok = ok + 1
            lines[#lines + 1] = "voice test " .. n .. " ok: " .. what .. tail
        elseif good then
            lines[#lines + 1] = "voice test " .. n .. " FAIL: " .. what .. " (" .. tostring(res) .. ")"
        else
            lines[#lines + 1] = "voice test " .. n .. " ERROR: " .. what .. " (" .. tostring(res) .. ")"
        end
    end
    step("the game has the voice clips, men's and women's", function()
        local missing = {}
        for _, clip in ipairs(Voice.CLIPS) do
            for _, set in ipairs({ "VoiceMale", "VoiceFemale" }) do
                if GameSounds.getSound(set .. clip) == nil then missing[#missing + 1] = set .. clip end
            end
        end
        if #missing > 0 then return "missing " .. table.concat(missing, ", ") end
        return true, #Voice.CLIPS * 2 .. " clips"
    end)
    step("a greeting: the quiet callout, 6 tiles, at most once in 20 s, never while fleeing", function()
        local s, said, noise = {}, 0, 0
        local realSay, realMake = Voice.say, Sound.make
        Voice.say = function() said = said + 1 end
        Sound.make = function(_, _, _, kind) if kind == "whisper" then noise = noise + 1 end end
        local good, err = pcall(function()
            Voice.greet(body, rec, s, nil, 0)
            Voice.greet(body, rec, s, nil, 5000)
            Voice.greet(body, rec, s, nil, 21000)
            s.fleeing = true
            Voice.greet(body, rec, s, nil, 60000)
        end)
        Voice.say, Sound.make = realSay, realMake
        if not good then error(err, 0) end
        if said ~= 2 or noise ~= 2 or Sound.RADIUS.whisper ~= 6 then return "said " .. said .. ", noises " .. noise end
        return true
    end)
    step(Store.fullName(rec) .. " has their own pitch", function()
        local p = Voice.pitch(rec)
        if p < 0.92 or p > 1.08 then return p end
        return true, Voice.clipName(rec, "WhisperHey") .. " at pitch " .. p
    end)
    lines[#lines + 1] = "VOICE TEST: " .. ok .. " of " .. n .. " OK (" .. Store.fullName(rec) .. ")"
    return lines
end

return Voice
