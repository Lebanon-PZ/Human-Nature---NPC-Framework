require "HumanNature/HN_Core"

local HN = HumanNature

local Order = {}
HN.AutoOrder = Order

Order.CMD, Order.STATE = "HumanNature_auto.txt", "HumanNature_auto_state.txt"

function Order.parse(line)
    if line == nil then return nil end
    local id, rest = string.match(line, "^%s*(%d+)%s+(.+)$")
    if id == nil then return nil end
    local steps = {}
    for w in string.gmatch(rest, "%S+") do steps[#steps + 1] = w end
    if #steps == 0 then return nil end
    return id, steps
end

function Order.firstLine(name)
    local store = getModStorage()
    if not store:exists(name) then return nil end
    local r = store:reader(name)
    if r == nil then return nil end
    local line = r:readLine()
    r:close()
    return line
end

function Order.pending()
    local id, steps = Order.parse(Order.firstLine(Order.CMD))
    if id == nil then return nil end
    local at = 1
    local sid, si = string.match(Order.firstLine(Order.STATE) or "", "^(%d+) (%d+)")
    if sid == id then at = tonumber(si) end
    if at > #steps then return nil end
    return id, steps, at
end

function Order.quiet()
    if not isDebugEnabled() or Order.pending() == nil then return end
    UIManager.setShowLuaDebuggerOnError(false)
    HN.log("self-running tests: an order waits, so errors are logged but do not stop the game in the debugger")
end

HN.tryOnce("auto.quiet", Order.quiet)
Events.OnMainMenuEnter.Add(function() HN.tryOnce("auto.quiet", Order.quiet) end)

return Order
