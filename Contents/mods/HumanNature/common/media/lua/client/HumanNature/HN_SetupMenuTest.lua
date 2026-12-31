require "HumanNature/HN_Core"
require "HumanNature/HN_Settings"
require "HumanNature/HN_SetupMenu"

local HN = HumanNature
local Menu, Settings = HN.SetupMenu, HN.Settings
local MT = {}
HN.SetupMenuTest = MT

local function out(text)
    HN.log(text)
    local w = getModStorage():appender("HumanNature_auto_out.txt")
    w:write(text .. "\n")
    w:close()
end
local function shot(n) getCore():TakeFullScreenshot("HN_" .. n .. ".png") end
local function val(k) return getSandboxOptions():getOptionByName("HumanNature." .. k):getValue() end
local bad = {}
local function check(ok, what) if not ok then bad[#bad + 1] = what end end

MT.steps = {
    function() Menu.close() Menu.v = Settings.defaults() check(Menu.open(), "it does not open") end,
    function() shot("setup1") end,
    function() Menu.pick(4) check(Settings.which(Menu.v) == 4, "hard times is not picked") end,
    function() shot("setup2") end,
    function() for i = 1, #Settings.LIST do if Settings.LIST[i].k == "StartPeople" then while Menu.v.StartPeople ~= Settings.LIST[i].n do Menu.step(Settings.LIST[i], 1) end end end end,
    function() shot("setup3") check(Settings.which(Menu.v) == Settings.OWN, "changed by hand it is still a preset") Menu.pick(2) end,
    function() Menu.close() end,
    function()
        shot("setup4")
        local m = MainScreen.instance
        check(m.hnOption ~= nil and m.hnOption:isVisible() and m.bottomPanel:getIsVisible(), "no line on the menu")
        Menu.v = nil
        Menu.load()
        check(Settings.which(Menu.v) == 2 and Menu.seen, "what was picked is not kept")
        m:setSandboxPreset(m.sandOptions:getSandboxPreset("Apocalypse"))
        check(val("Raids") == 1 and val("StartPeople") == 3 and val("Captive") == false and val("Preset") == 2, "a new world does not get it: raids " .. tostring(val("Raids")) .. ", people " .. tostring(val("StartPeople")) .. ", captive " .. tostring(val("Captive")))
        check(SandboxVars.HumanNature.Raids == 1 and SandboxVars.HumanNature.Captive == false, "it is not in SandboxVars")
        local s = m.sandOptions
        m.bottomPanel:setVisible(false)
        s:setVisible(true)
        for i = 1, #s.listbox.items do
            local it = s.listbox.items[i]
            if it.text == getText("Sandbox_HumanNature") then s.listbox.selected = i s:onMouseDownListbox(it.item) MT.found = true end
        end
        check(MT.found, "no page in the sandbox")
        check(Settings.which(Menu.onPage(s)) == 2, "the sandbox page does not begin with it")
    end,
    function() shot("setup5") end,
    function()
        local s = MainScreen.instance.sandOptions
        local p, r = s.controls["HumanNature.Preset"], s.controls["HumanNature.Raids"]
        p.selected = 4
        s:onComboBoxSelected(p, "HumanNature.Preset")
        check(r.selected == 4 and s.controls["HumanNature.StartPeople"].selected == 5, "the preset on the page does not set the others")
        r.selected = 1
        s:onComboBoxSelected(r, "HumanNature.Raids")
        check(p.selected == Settings.OWN, "one changed on the page, and it does not say my own")
        local o = SandboxOptions.new()
        s:settingsFromUI(o)
        check(o:getOptionByName("HumanNature.Raids"):getValue() == 1 and o:getOptionByName("HumanNature.Strangers"):getValue() == 3, "what stands on the page does not go out of it")
    end,
    function() shot("setup6") end,
    function()
        MainScreen.instance.sandOptions:setVisible(false)
        Menu.v = Settings.defaults()
        Menu.save()
        out(#bad == 0 and "    SETUP MENU TEST PASS (opens, presets, one by hand, kept, in a new world, on the sandbox page both ways)" or "    SETUP MENU TEST FAIL: " .. table.concat(bad, "; "))
        out("STEP 1/1 | quit | LEAVING")
        getCore():quitToDesktop()
    end,
}
function MT.go()
    local n, at = 0, getTimestampMs()
    out("WORLD UP")
    local function tick()
        if getTimestampMs() - at < 1500 then return end
        at, n = getTimestampMs(), n + 1
        if MT.steps[n] == nil then Events.OnFETick.Remove(tick) return end
        local ok, err = pcall(MT.steps[n])
        if not ok then
            Events.OnFETick.Remove(tick)
            shot("setup_fail")
            out("    SETUP MENU TEST FAIL: step " .. n .. ": " .. tostring(err))
            out("STEP 1/1 | quit | LEAVING")
            getCore():quitToDesktop()
        end
    end
    Events.OnFETick.Add(tick)
end

return MT
