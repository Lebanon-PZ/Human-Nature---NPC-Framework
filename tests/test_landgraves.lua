-- Human Nature: clearing the land and burying the dead (land-and-graves-plan.md). Desk checks for HN_Cull
-- and HN_Bury, on the small world of tests/test_weatherfood.lua.
-- Run from the HumanNature folder: lua5.1 tests/test_landgraves.lua (about a second)
local function read(p) local f = assert(io.open(p, "rb")) local s = f:read("*a") f:close() return (string.gsub(s, "\r\n", "\n")) end
local w = read("tests/test_weatherfood.lua")
local cut = string.find(w, "\n%-+\n%-%- W1: the sums")
assert(cut ~= nil, "the small world's end was not found")
local chunk, err = loadstring(string.sub(w, 1, cut) .. "\n" .. read("tests/landgraves_body.lua"), "=land")
assert(chunk, err)
chunk()
