-- somebody comes to your door with goods to trade (Visit.think, "trade"): what will they let go?
do
    local V, P = fresh(10)
    for _, m in ipairs({ "Visit", "Parley", "Recruit", "Lead", "Deal" }) do package.loaded["HumanNature/HN_" .. m] = nil require("HumanNature/HN_" .. m) end
    local T, C, E, G, N = HN.Trade, HN.Commons, HN.Envoy, HN.Group, HN.Needs
    local real = N.level
    HN.Home.ON = true -- (as in the game; the harness has it off)
    for _, case in ipairs({ { "TinnedBeans", "Bandage", 0 }, { "TinnedBeans", "Bandage", 1 }, { "TinnedBeans", "Bandage", 2 }, { "WaterBottle", "TinnedBeans", 0 }, { "WaterBottle", "TinnedBeans", 1 }, { "WaterBottle", "TinnedBeans", 2 } }) do
        N.level = function(rec, id, ...) if id == "hunger" or id == "thirst" then return WHO ~= nil and rec.id == WHO and case[3] or 0 end return real(rec, id, ...) end
        local list, gid = home(3, {}, { { case[1], 40 } })
        if type(list) == "string" then list, gid = gid, list end
        local r = HN.Store.get(HN.Group.members(gid)[1])
        r.inv = {} WHO = r.id -- (only whoever came is hungry)
        local kind = case[1] == "WaterBottle" and "water" or "food"
        local l = E.loadUp(gid, kind, 99, { r }, G.now())
        for _, e in ipairs(l) do e.cg = "v1" end
        local out, sold = {}, 0
        for n = 1, #l do
            local theirs, yours, best, v = {}, {}, nil, nil
            for i = 1, n do theirs[i] = l[i] end
            for m = 1, 20 do
                yours[m] = { e = entry("Base." .. case[2]) }
                v = T.weigh(r, ST, "player", yours, theirs)
                if best == nil and (v.verdict == "fair" or v.verdict == "rich") then best = m end
            end
            if best then sold = n end
            out[#out + 1] = n .. ":" .. (best or v.verdict)
        end
        OUT("their people short of it by " .. r2(C.short(gid, kind, G.now())) .. " (they set out to sell under 0.3)")
        OUT(case[1] .. " x" .. #l .. ", " .. C.count(gid, "Base." .. case[1]) .. " more at home, hungry/thirsty " .. case[3] .. ", for " .. case[2] .. "  " .. table.concat(out, "  "))
        H.expect(sold == #l, "Q1: what a caller was sent to sell is for sale (" .. sold .. " of " .. #l .. ")")
    end
end
