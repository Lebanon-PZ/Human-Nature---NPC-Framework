require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"

local HN = HumanNature
local RT, Store, Vault = HN.RT, HN.Store, HN.Vault

local VT = {}
HN.VaultTest = VT
VT.LOOK = 45
VT.SHOTS = { 0.6, 1.2, 1.6, 2.0, 2.4, 3.4 }
local busy = RT.testBusy
RT.testBusy = function() return VT.on or busy() end
local WAYS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

function VT.run(player)
    player = player or getSpecificPlayer(0)
    if VT.on then return RT.say(player, "VAULT TEST NOT RUN: one is still going") end
    local px, py, cell, best, bd, count = math.floor(player:getX()), math.floor(player:getY()), getCell(), nil, nil, 0
    for dx = -VT.LOOK, VT.LOOK do
        for dy = -VT.LOOK, VT.LOOK do
            local a = cell:getGridSquare(px + dx, py + dy, 0)
            if a ~= nil and a:isFree(false) and a:isOutside() then
                for _, w in ipairs(WAYS) do
                    if Vault.fence(cell, px + dx, py + dy, 0, w[1], w[2]) then
                        count = count + 1
                        local d = dx * dx + dy * dy
                        if (bd == nil or d < bd) and Vault.fence(cell, px + dx + w[1], py + dy + w[2], 0, -w[1], -w[2]) then best, bd = { a, w[1], w[2] }, d end
                    end
                end
            end
        end
    end
    local kinds = {}
    for dx = -VT.LOOK, VT.LOOK do
        for dy = -VT.LOOK, VT.LOOK do
            local a = cell:getGridSquare(px + dx, py + dy, 0)
            for i = 0, a ~= nil and a:getObjects():size() - 1 or -1 do
                local o = a:getObjects():get(i)
                local p, name = o:getProperties(), o:getSprite() ~= nil and tostring(o:getSprite():getName()) or ""
                if p ~= nil and (p:has(IsoFlagType.TallHoppableN) or p:has(IsoFlagType.TallHoppableW) or string.find(name, "fenc", 1, true)) then
                    local k = (string.gsub(name, "_%d+$", "")) .. ((p:has(IsoFlagType.TallHoppableN) or p:has(IsoFlagType.TallHoppableW)) and " TALL" or "") .. ((p:has(IsoFlagType.HoppableN) or p:has(IsoFlagType.HoppableW)) and " low" or "")
                    kinds[k] = (kinds[k] or 0) + 1
                end
            end
        end
    end
    for k, v in pairs(kinds) do HN.log("vault test: " .. v .. " x " .. k) end
    if best == nil then return RT.say(player, "VAULT TEST NOT RUN: no tall fence within " .. VT.LOOK .. " tiles") end
    local x0, y0, z0 = player:getX(), player:getY(), player:getZ()
    local sq, dx, dy = best[1], best[2], best[3]
    local rec, body = RT.newPerson(sq)
    if body == nil then return RT.say(player, "VAULT TEST NOT RUN: nobody could be made there") end
    local seat = nil
    for _ = 1, 60 do
        local s = HN.Body.findFreeSquare(sq:getX(), sq:getY(), 0, 2, 4)
        if s ~= nil and s:isOutside() and s:getRoom() == nil and tostring(LosUtil.lineClear(cell, s:getX(), s:getY(), 0, sq:getX(), sq:getY(), 0, false)) == "Clear" then seat = s break end
    end
    seat = seat or sq
    player:teleportTo(seat:getX() + 0.5, seat:getY() + 0.5, 0)
    RT.after(1, function() player:faceLocationF(sq:getX() + 0.5, sq:getY() + 0.5) end)
    VT.on = true
    local st, slip = RT.walkState(rec.id), Vault.failChance
    Vault.failChance = function() return 0 end
    st.gThinkAt = HN.now() + 9e9
    HN.log("vault test: " .. count .. " places with a tall fence; this one at " .. sq:getX() .. "," .. sq:getY() .. " to " .. (sq:getX() + dx) .. "," .. (sq:getY() + dy))
    local function shot(n) if HN.Auto ~= nil and HN.Auto.run ~= nil then getCore():TakeFullScreenshot("HN_vault" .. n .. ".png") end end
    local function finish(text)
        VT.on, Vault.failChance = nil, slip
        RT.dropPeople({ rec.id })
        player:teleportTo(x0, y0, z0)
        RT.say(player, "VAULT TEST " .. text)
    end
    local function climb(k, ddx, ddy, done)
        HN.Walk.halt(body, rec)
        body:setVariable(Vault.PLAYED, "")
        local fx, fy = math.floor(body:getX()) + ddx, math.floor(body:getY()) + ddy
        st.vaultAt = nil
        if not Vault.begin(body, rec, st, ddx, ddy, "the test") then return finish("FAIL: they would not climb it (" .. k .. ")") end
        local played = {}
        if VT.SHOTS[k] ~= nil then RT.after(VT.SHOTS[k], function() HN.log("vault test " .. k .. ": picture at " .. HN.round(body:getX() * 100) / 100 .. "," .. HN.round(body:getY() * 100) / 100) shot(k) end) end
        local from = HN.now()
        local function look()
            if RT.bodies[rec.id] ~= body then return finish("NOT RUN: their body is gone") end
            local p = body:getVariableString(Vault.PLAYED)
            if p ~= nil and p ~= "" then played[p] = true if p == "down" then played.over = true end end
            if st.vault == nil then
                local x, y = math.floor(body:getX()), math.floor(body:getY())
                local ok = x == fx and y == fy and body:getCurrentSquare() ~= nil and body:getCurrentSquare():getX() == fx and body:getCurrentSquare():getY() == fy
                HN.log("vault test " .. k .. ": at " .. x .. "," .. y .. ", wanted " .. fx .. "," .. fy .. ", played" .. (played.start and " start" or "") .. (played.over and " over" or "") .. ", " .. HN.round((HN.now() - from) / 100) .. " tenths of a second")
                if not ok then return finish("FAIL: climb " .. k .. " ended at " .. x .. "," .. y .. ", not " .. fx .. "," .. fy) end
                if not played.over or not played.start then return finish("FAIL: climb " .. k .. ": over, but the move did not show") end
                return RT.after(1.5, function()
                    if math.floor(body:getX()) ~= fx or math.floor(body:getY()) ~= fy then return finish("FAIL: they did not stay on the other side") end
                    done()
                end)
            end
            if HN.now() - from > 6000 then return finish("FAIL: still at it after 6 s (" .. tostring(st.vault.phase) .. ")") end
            RT.after(0.1, look)
        end
        look()
    end
    local function again(k)
        if k > #VT.SHOTS then return finish("PASS: over a tall fence and back, three times") end
        local s = HN.mod(k, 2) == 1 and 1 or -1
        climb(k, dx * s, dy * s, function() again(k + 1) end)
    end
    RT.after(3, function() again(1) end)
end

return VT
