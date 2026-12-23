-- Human Nature: reload the world for testing (v0.2.29, debug only).
--
-- Joe: "are you able to write something that reloads the world in a way i don't need to
-- relaunch the game and sift through the main menu".
--
-- "Reload the world" in the test window saves and leaves for the main menu, has the game
-- read every mod's files again from disk (Lua, animation rules, item scripts), and goes
-- straight back into the same save. Nothing here is a trick: it is the game's own path
-- for continuing a save whose mods have changed (MainScreen.continueLatestSaveAux ->
-- Core.ResetLua("currentGame", "continueSave") -> MainScreen.onResetLua). We only start
-- it ourselves, because the game skips it when the LIST of mods is the same, however
-- much the files have changed.
--
-- What has to survive leaving the world and the Lua reset is one word in a small file,
-- Zomboid/mod_storage/humannature/HumanNature_reload.txt (42.23 gives each mod a folder of
-- its own there; v0.2.29's shortcut left it in Zomboid/Lua, where nobody looked):
--    reload   left by the button: read the files again, then continue the last save
--    start    left by test-game.bat: the game has only just read them; just continue
--    exit     left by the self-running tests' "quit" step (v0.2.77, HN_Auto.lua): the
--             world is saved and left; from the menu, close the game
-- The word is wiped before anything is done about it, so whatever goes wrong next, it
-- can happen once and never in a circle.
--
-- Not for multiplayer or challenges. Java mods (ZombieBuddy) are not read again: those
-- still need the game restarted.
--
-- Call rate: one small file read each time the main menu opens. Only when there is a word
-- in it: a few compares a frame, in the menu, until the menu is ready (half a second; it
-- gives up after Reload.GIVE_UP frames). Nothing while playing.

local HN = HumanNature

local Reload = {}
HN.Reload = Reload

Reload.FILE = "HumanNature_reload.txt"
Reload.GIVE_UP = 1800

function Reload.leave(word)
    local w = getModStorage():writer(Reload.FILE)
    w:write(word)
    w:close()
end

-- The word that was left, wiped as it is read; or nil.
function Reload.take()
    local r = getModStorage():reader(Reload.FILE)
    if r == nil then return nil end
    local word = r:readLine()
    r:close()
    if word == nil or word == "" then return nil end
    Reload.leave("")
    return string.match(word, "%a+")
end

-- The button. Saves and leaves as the pause menu's Quit does. Returns the line to show.
function Reload.now()
    if not isDebugEnabled() then return "Reload: only with the game's debug mode on" end
    if isClient() then return "Reload: not in multiplayer" end
    if isQuitCooldown() then return "Reload: the game can't be left just now. Try again in a moment" end
    Reload.leave("reload")
    HN.log("reload: saving, then back into this world with the mod files read again")
    setGameSpeed(1)
    pauseSoundAndMusic()
    setShowPausedMessage(true)
    getCore():quit()
    return "Reloading the world"
end

-- In the main menu, ready to go. The last save, as the menu's own Continue finds it.
function Reload.go(word)
    if word == "exit" then
        HN.log("reload: closing the game (the self-running tests asked)")
        getCore():quitToDesktop()
        return
    end
    local last = getLatestSave()
    local world, mode = last[1], last[2]
    if world == nil or mode == nil or mode == "Multiplayer" then
        HN.log("reload: no single player save to go back to")
        return
    end
    for _, c in ipairs(ChallengeList or {}) do
        if c.gameMode == mode then
            HN.log("reload: the last save is a challenge; use Continue")
            return
        end
    end
    HN.log("reload: back into " .. mode .. ", " .. world .. (word == "reload" and " (reading the mod files again)" or ""))
    if word ~= "reload" then
        MainScreen.continueLatestSave(mode, world)
        return
    end
    -- what continueLatestSave and continueLatestSaveAux set before their own Lua reset
    getWorld():setGameMode(mode == "Sandbox" and GameMode.SANDBOX or mode)
    getWorld():setWorld(world)
    local info = getSaveInfo(world)
    local mods = ActiveMods.getById("currentGame")
    mods:copyFrom(info.activeMods or ActiveMods.getById("default"))
    -- (delayed: done by the menu itself between frames, not from inside our own Lua)
    getCore():DelayResetLua("currentGame", "continueSave")
end

local waited = 0
local function step()
    waited = waited + 1
    local m = MainScreen ~= nil and MainScreen.instance or nil
    local ready = m ~= nil and not m.inGame and (m.delay or 0) <= 0 and m.checkSavefileModal == nil
    if not ready and waited < Reload.GIVE_UP then return end
    Events.OnFETick.Remove(step)
    local word = Reload.word
    Reload.word = nil
    if ready then
        HN.tryOnce("reload.go", Reload.go, word)
    else
        HN.log("reload: the main menu was not ready; use Continue")
    end
end

function Reload.onMenu()
    local word = Reload.take()
    if word == nil or not isDebugEnabled() then return end
    if Reload.word == nil then Events.OnFETick.Add(step) end
    Reload.word, waited = word, 0
end

Events.OnMainMenuEnter.Add(function() HN.tryOnce("reload.menu", Reload.onMenu) end)

HN.reload = function() return Reload.now() end
