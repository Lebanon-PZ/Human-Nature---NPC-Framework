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

function Reload.take()
    local r = getModStorage():reader(Reload.FILE)
    if r == nil then return nil end
    local word = r:readLine()
    r:close()
    if word == nil or word == "" then return nil end
    Reload.leave("")
    return string.match(word, "%a+")
end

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

function Reload.go(word)
    if word == "setup" then return HN.SetupMenuTest.go() end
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
    getWorld():setGameMode(mode == "Sandbox" and GameMode.SANDBOX or mode)
    getWorld():setWorld(world)
    local info = getSaveInfo(world)
    local mods = ActiveMods.getById("currentGame")
    mods:copyFrom(info.activeMods or ActiveMods.getById("default"))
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
