require "HumanNature/HN_Core"
local HN = HumanNature

local Options = {}
HN.Options = Options

Options.TALK_KEY, Options.TEST_KEY = Keyboard.KEY_T, Keyboard.KEY_K
Options.BASE_KEY = Keyboard.KEY_SEMICOLON or 39
Options.WHEEL_KEY, Options.WHEEL_MOUSE = Keyboard.KEY_CAPITAL or 58, 10002
Options.LOOKS = { "sleek", "vanilla", "cleanui" }
Options.placeHook = nil

local opt = {}
HN.tryOnce("options.page", function()
    local page = PZAPI.ModOptions:create("HumanNature", "Human Nature")
    opt.talk = page:addKeyBind("talk", "IGUI_HN_opt_talk", Options.TALK_KEY, "IGUI_HN_opt_talk_tip")
    opt.wheel = page:addKeyBind("wheel", "IGUI_HN_opt_wheel", Options.WHEEL_KEY, "IGUI_HN_opt_wheel_tip")
    opt.wheelMouse = page:addKeyBind("wheelMouse", "IGUI_HN_opt_wheelMouse", Options.WHEEL_MOUSE, "IGUI_HN_opt_wheel_tip")
    opt.base = page:addKeyBind("base", "IGUI_HN_opt_base", Options.BASE_KEY, "IGUI_HN_opt_base_tip")
    opt.look = page:addComboBox("look", "IGUI_HN_opt_look", "IGUI_HN_opt_look_tip")
    for i = 1, #Options.LOOKS do opt.look:addItem("IGUI_HN_look_" .. Options.LOOKS[i], i == 1) end
    opt.pause = page:addTickBox("pause", "IGUI_HN_opt_pause", false, "IGUI_HN_opt_pause_tip")
    page:addButton("place", "IGUI_HN_opt_place", "IGUI_HN_opt_place_tip", function()
        if Options.placeHook ~= nil then HN.tryOnce("options.place", Options.placeHook) end
    end)
    if isDebugEnabled == nil or not isDebugEnabled() then return end
    opt.testWindow = page:addKeyBind("testWindow", "Open or close the test window (debug tools)", Options.TEST_KEY,
        "Shows Human Nature's test buttons. Works only with the mod's Debug tools setting on.")
end)
Options.list = opt

local function read(name, default)
    local o = opt[name]
    if o == nil then return default end
    local v = o:getValue()
    if v == nil then return default end
    return v
end

function Options.talkKey() return read("talk", Options.TALK_KEY) end
function Options.wheelKey() return read("wheel", Options.WHEEL_KEY) end
function Options.wheelMouse() return read("wheelMouse", Options.WHEEL_MOUSE) end
function Options.baseKey() return read("base", Options.BASE_KEY) end
function Options.keyName(key) return HN.tryOnce("options.keyName", function() return getKeyName(key) end) or "?" end
function Options.testKey() return read("testWindow", Options.TEST_KEY) end
function Options.look() return Options.LOOKS[read("look", 1)] or Options.LOOKS[1] end
function Options.pause() return read("pause", false) == true end

function Options.load()
    if opt.talk ~= nil then HN.tryOnce("options.load", function() PZAPI.ModOptions:load() end) end
end
Events.OnGameStart.Add(Options.load)

return Options
