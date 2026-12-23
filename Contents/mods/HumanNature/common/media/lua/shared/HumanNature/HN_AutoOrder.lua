-- Human Nature: the self-running tests' order, read as early as a mod can (v0.2.77).
--
-- HN_Auto.lua (client) runs the order; this small shared file only reads it, because
-- of one thing that cannot wait. In debug mode the game stops in its Lua debugger at
-- every error, from any mod, until someone presses Resume ("break on error"). With
-- nobody at the keyboard that is the end of the run. So while an order waits
-- unfinished, the switch behind the debug bar's "Break On Error" box is turned off
-- here, the moment our first file loads: shared files load before every mod's client
-- files and before the game's boot events, where most such errors are thrown. Errors
-- are still logged, and HN_Auto counts them per step; it switches the box back on when
-- the order is done.
--
-- What it cannot reach: an error thrown before any mod's file has loaded (a loose Lua
-- file in the game's own folder). Nothing in a mod runs that early.
--
-- With no order file, or a finished order, the box is never touched: a player never
-- has an order file, and a tester who opens the game by hand gets it as it always was.
--
-- Call rate: once each time the mod's files are loaded (game start, and after a
-- reload): two small file reads at most. Nothing while playing.
--
-- Game calls (javap, 42.23): ModStorage.exists / reader, BufferedReader.readLine,
-- UIManager.setShowLuaDebuggerOnError(boolean) (static; vanilla's DebugToolstrip.lua
-- calls it the same way), UIManager.debugBreakpoint returns at once when it is false.

require "HumanNature/HN_Core"

local HN = HumanNature

local Order = {}
HN.AutoOrder = Order

Order.CMD, Order.STATE = "HumanNature_auto.txt", "HumanNature_auto_state.txt"

-- The order: "31 combat gun quit" gives "31", { "combat", "gun", "quit" }; or nil.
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

-- The order that is not finished: its number, its steps, and the step it goes on at; or nil.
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

return Order
