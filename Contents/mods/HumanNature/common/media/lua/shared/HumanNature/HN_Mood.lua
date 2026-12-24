-- HN_Mood.lua (v0.2.120: what the talk needs; the moods themselves come with interaction-plan.md P11).
local HN = require "HumanNature/HN_Core"
local Places = require "HumanNature/HN_Places"
local Thread = require "HumanNature/HN_Thread"

local Mood = {}
HN.Mood = Mood

-- 0 to 2: how shaken, beyond a fright of the moment (HN_Panic has that).
function Mood.shaken(rec)
    if rec.sawDeath ~= nil and Places.now() - rec.sawDeath < 180 then return 2 end
    return 0
end
function Mood.low(rec) return false end
function Mood.bored(rec) return false end
function Mood.good(rec) return false end
Thread.facts["feels.low"] = function(c) return Mood.low(c.rec) end
Thread.facts["feels.good"] = function(c) return Mood.good(c.rec) end
Thread.facts["feels.bored"] = function(c) return Mood.bored(c.rec) end

return Mood
