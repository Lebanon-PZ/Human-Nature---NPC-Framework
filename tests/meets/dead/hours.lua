-- you give somebody hours: "Free: no work and no watch. Sleep: no work either"
do
    local r, b, st = someone({ hh = "hh1" })
    for _, k in ipairs({ "f", "s" }) do
        r.hours = string.rep(k, 24)
        for _, n in ipairs({ "clear", "farm", "chop", "cull", "pile", "burn" }) do
            show(goal[n] == nil or G.mayHook(r, st, goal[n]) == false, (k == "f" and "free" or "sleep") .. " hour, may they '" .. n .. "'? " .. tostring(G.mayHook(r, st, goal[n]) ~= false))
        end
    end
    zed(110, 110) zed(112, 110)
    C.step(now)
    r.hours = string.rep("s", 24)
    G.pending[r.id] = true
    local best = nil
    G.think(b, r, st, now)
    show(st.goal == nil or st.goal.name ~= "cull", "in their hours of sleep, not tired, two zombies on the land: they go for " .. tostring(st.goal ~= nil and st.goal.name))
    errors()
end
