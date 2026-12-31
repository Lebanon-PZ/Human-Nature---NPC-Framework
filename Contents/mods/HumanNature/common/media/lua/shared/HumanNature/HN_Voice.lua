local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Walk = require "HumanNature/HN_Walk"
local Sense = require "HumanNature/HN_Sense"
local Sound = require "HumanNature/HN_Sound"

local Voice = {}
HN.Voice = Voice

Voice.HEY_MS = 20000
Voice.PITCH_MIN, Voice.PITCH_SPAN = 92, 17
Voice.CLIMB = { ClimbThroughWindowState = "ClimbWindow", ClimbOverFenceState = "JumpLow" }
Voice.CLIPS = { "ClimbWindow", "JumpLow", "WhisperHey", "ShoutHey" }
Sound.RADIUS.whisper = 6

function Voice.pitch(rec)
    if rec.vp == nil then rec.vp = (Voice.PITCH_MIN + ZombRand(Voice.PITCH_SPAN)) / 100 end
    return rec.vp
end

function Voice.clipName(rec, clip)
    if rec.female then return "VoiceFemale" .. clip end
    return "VoiceMale" .. clip
end

function Voice.say(body, rec, clip)
    local name = Voice.clipName(rec, clip)
    local em = body:getEmitter()
    local id = em:playSound(name)
    if id ~= nil and id ~= 0 then em:setPitch(id, Voice.pitch(rec)) end
    return name
end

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

function Voice.climb(body, rec, st, state)
    local clip = Voice.CLIMB[state]
    if clip == nil then return end
    Voice.say(body, rec, clip)
end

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
