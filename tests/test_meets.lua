-- Desk check of the places where parts meet that were written apart (2026-12-25): each file under
-- tests/meets is one short story that once went wrong, told on its own in a fresh world. This file
-- runs them one after the other and reads what they say. NOT the game.
-- Run from the HumanNature folder:  lua5.1 tests/test_meets.lua
-- groups: other groups, your base, trade. dead: the dead, the dying, the missing. ride: friends in your car.
local lua = arg ~= nil and arg[-1] or "lua5.1"
local good, bad = 0, 0
local function expect(ok, text) if ok then good = good + 1 else bad = bad + 1 end print((ok and "  PASS  " or "  FAIL  ") .. text) end
local function run(line)
    local p = assert(io.popen('"' .. lua .. '" ' .. line .. " 2>&1"))
    local s = p:read("*a")
    p:close()
    return (string.gsub(s, "\r\n", "\n"))
end
local function count(s, what) local n = 0 for _ in string.gmatch(s, what) do n = n + 1 end return n end

for _, k in ipairs({ "p1_their_base", "p2_death_base", "p3_truce_raid", "p4_words", "p5_debts", "p6_gift", "p7_paygift", "p8_guard", "p9_reset", "p10_joined_fine", "q1_door" }) do
    local s = run("tests/meets/groups/" .. (k == "q1_door" and "runp" or "run") .. ".lua " .. k .. ".lua")
    expect(string.find(s, "%d+ passed, 0 failed") ~= nil, "groups: " .. k)
end
-- (their FAULT lines are what went wrong. A few ask what is no fault any more: so many are left)
local LEFT = { dump = 1, fresh = 1, trace = 1, fire = 1 }
for _, k in ipairs({ "dump", "dump2", "fire", "fresh", "hours", "order", "setup", "site", "trace", "turned", "twins", "words", "heard", "once", "quiet" }) do
    local own = k == "heard" or k == "once" or k == "quiet"
    local s = run("tests/meets/dead/" .. (own and "people" or "world") .. ".lua " .. k .. ".lua")
    expect(string.find(s, "\nok ") ~= nil or string.sub(s, 1, 3) == "ok ", "the dead: " .. k .. " ran")
    expect(count(s, "FAULT") <= (LEFT[k] or 0) and string.find(s, "traceback", 1, true) == nil, "the dead: " .. k .. " (" .. count(s, "FAULT") .. ")")
end
-- what each ride has to say, and what it must not
local RIDE = {
    t1_load_drive = { "left behind 0", "left behind [1-9]" }, t2_rain = { "in the car:[^\n]* 0 in 100 wet" },
    t4_lastwords = { "still waiting for them: false" }, t6_night = { "you get out: goal nil" },
    t7_left_on_paper = { "day 5 in the car :", "DEAD" }, t8_raid_car = { "they go for: you" }, t10_crash_left = { "clothes after two minutes: 0;" },
}
for k, w in pairs(RIDE) do
    local s = run("tests/meets/ride/" .. k .. ".lua")
    expect(string.find(s, w[1]) ~= nil and (w[2] == nil or string.find(s, w[2]) == nil) and string.find(s, "traceback", 1, true) == nil, "riding: " .. k)
end
print(good .. " passed, " .. bad .. " failed")
os.exit(bad == 0 and 0 or 1)
