-- HN_Build.lua (v0.3.10, bases-plan.md B3): what can be built, what it takes, and putting it up.
--
-- What can be built is the game's own list (SpriteConfigManager), read when it is first asked for:
-- so whatever another mod adds is in it as well. For each thing its name, its look for each way it
-- can face, what it takes, the skill, the time, and what has to stand there before it (a wall frame).
--
-- Somebody of ours can't do the game's own building action: that is for players. They walk there, do
-- the work for as long as a player would, with the tools and the materials in their hands, and then
-- Build.put sets up the finished piece, the way the game's build cursor does after a player's work
-- (ISBuildIsoEntity.setInfo): the same object, the same strength for the same skill, its name (the
-- next stage looks for that), what comes back when it is taken down, zombies' ways and rooms brought
-- up to date by the game itself.
--
-- Left out: things that are furniture to the game (isProp), lamps, and those whose finishing code we
-- do not know to work without a player (Build.AFTER). All numbers are the game's.
--
-- Boards over a window or a door are not in that list (the game's BarricadePlanks is one plank, and its
-- finishing code wants a player): two things of ours, two planks and the next two, at the game's price
-- (a plank, two nails and 200 units of time each) and set up as the game does (IsoBarricade.addPlank).
--
-- Call rate: the list once a session (194 things in 42.23, a few ms). The rest on a piece put up or
-- planned.
--
-- Game calls (javap and vanilla 42.23): SpriteConfigManager.GetObjectInfoList, GetObjectInfo;
-- ObjectInfo.getScript, getRecipe, getFace; CraftRecipe.getInputs, getRequiredSkill, getTime,
-- getTranslationName; InputScript.getPossibleInputItems, getIntAmount, isKeep, isItemCount,
-- isRecordInput; IsoThumpable.new and its setters (buildUtil.setInfo); GameEntityFactory.
-- CreateIsoObjectEntity; IsoGridSquare.AddSpecialObject, RecalcAllWithNeighbours.

local HN = require "HumanNature/HN_Core"

local Build = {}
HN.Build = Build

-- Finishing code of the game's (its last name) that runs without a player.
Build.AFTER = { floor = true, fenceOrWall = true, door = true, doorFrame = true, windowFrame = true, stairs = true, wall = true,
    fenceOrWallCanBePlastered = true, doorFrameCanBePlastered = true, windowFrameCanBePlastered = true, canBePlastered = true, composter = true }
Build.FACES = { "n", "w", "e", "s", "single" }
Build.things = nil           -- { [id] = thing }, Build.list = in order

local function lower(s) return string.lower(tostring(s)) end

-- One face: { w, h, z, tiles = { { x, y, z, s = sprite } } }.
local function readFace(info, name)
    local f = info:getFace(name)
    if f == nil then return nil end
    local out = { w = f:getWidth(), h = f:getHeight(), tiles = {} }
    for z = 0, f:getzLayers() - 1 do
        for x = 0, out.w - 1 do
            for y = 0, out.h - 1 do
                local t = f:getTileInfo(x, y, z)
                local s = t ~= nil and t:getSpriteName() or nil
                if s ~= nil then out.tiles[#out.tiles + 1] = { x = x, y = y, z = z, s = s } end
            end
        end
    end
    return #out.tiles > 0 and out or nil
end

-- What kind of thing it is, by its first sprite: "wall" and "door" stand on an edge.
local function kindOf(thing)
    local f = thing.faces.n or thing.faces.w or thing.faces.s or thing.faces.e or thing.faces.single
    local sp = f ~= nil and getSprite(f.tiles[1].s) or nil
    local p = sp ~= nil and sp:getProperties() or nil
    if p == nil then return "other" end
    local n = lower(thing.id)
    if p:has(IsoFlagType.solidfloor) then return "floor" end
    if string.find(n, "stairs", 1, true) then return "stairs" end
    if string.find(n, "gate", 1, true) or string.find(n, "door", 1, true) then return "door" end
    if string.find(n, "window", 1, true) then return "wall" end
    if string.find(n, "fence", 1, true) then return "fence" end
    if p:has(IsoFlagType.WallN) or p:has(IsoFlagType.WallW) or p:has(IsoFlagType.WallNTrans) or p:has(IsoFlagType.WallWTrans) or string.find(n, "wall", 1, true) then return "wall" end
    if string.find(n, "crate", 1, true) or string.find(n, "box", 1, true) or string.find(n, "shelf", 1, true) or string.find(n, "shelves", 1, true) then return "box" end
    return "other"
end
Build.EDGE = { wall = true, fence = true, door = true, board = true }

local function read(info)
    local script, rc = info:getScript(), info:getRecipe()
    if script == nil or rc == nil or info:isProp() then return nil end
    local r = rc:getCraftRecipe()
    if r == nil or (script:getLightRadius() or 0) > 0 then return nil end
    local after = script:getOnCreate()
    if after ~= nil and after ~= "" then
        local name = nil
        for part in string.gmatch(after, "[^%.]+") do if part ~= "OnCreate" then name = part end end
        if not Build.AFTER[name] then return nil end
    end
    local thing = { id = info:getName(), after = after, faces = {}, open = {}, needs = {}, time = r:getTime(), skills = {}, xp = {}, learn = r:needToBeLearn() == true, prev = {} }
    for _, f in ipairs(Build.FACES) do
        thing.faces[f] = readFace(info, f)
        if f == "n" or f == "w" then thing.open[f] = readFace(info, f .. "_open") end
    end
    local any = false
    for _ in pairs(thing.faces) do any = true end
    if not any then return nil end
    thing.label = r:getTranslationName()
    for i = 0, r:getRequiredSkillCount() - 1 do
        local q = r:getRequiredSkill(i)
        thing.skills[#thing.skills + 1] = { perk = q:getPerk(), id = tostring(q:getPerk():getId()), level = q:getLevel() }
    end
    for i = 0, r:getXPAwardCount() - 1 do
        local q = r:getXPAward(i)
        thing.xp[#thing.xp + 1] = { id = tostring(q:getPerk():getId()), n = q:getAmount() }
    end
    local ins = r:getInputs()
    for i = 0, ins:size() - 1 do
        local q = ins:get(i)
        local items, types = q:getPossibleInputItems(), {}
        for k = 0, items:size() - 1 do types[k + 1] = items:get(k):getFullName() end
        if #types == 0 then return nil end -- (water, gas and such: not for us)
        thing.needs[#thing.needs + 1] = { types = types, n = q:getIntAmount(), keep = q:isKeep() == true, uses = q:isItemCount() ~= true and q:isKeep() ~= true, back = q:isRecordInput() == true }
    end
    local prev = script:getPreviousStages()
    for i = 0, prev ~= nil and prev:size() - 1 or -1 do thing.prev[#thing.prev + 1] = prev:get(i) end
    thing.kind = kindOf(thing)
    -- (a door goes into a door frame; a gate and a pair of doors stand by themselves)
    local n = lower(thing.id)
    thing.frame = thing.kind == "door" and string.find(n, "frame", 1, true) ~= nil or nil
    thing.leaf = thing.kind == "door" and not thing.frame and not string.find(n, "gate", 1, true) and not string.find(n, "double", 1, true) or nil
    return thing
end

-- The window, door or window hole on the north or west side of a square, that boards can go over.
function Build.opening(sq, face)
    local o = nil
    if face == "n" then o = sq:getN() elseif face == "w" then o = sq:getW() end
    if o == nil then return nil end
    local e = sq:getWindowTo(o) or sq:getWindowThumpableTo(o) or sq:getDoorTo(o) or sq:getWindowFrameTo(o)
    if e == nil or not e:isBarricadeAllowed() then return nil end
    return e
end
-- Is there a door frame on this side of the square, and no door in it yet?
function Build.doorway(sq, face)
    local o = nil
    if face == "n" then o = sq:getN() elseif face == "w" then o = sq:getW() end
    if o == nil or sq:getDoorTo(o) ~= nil then return false end
    -- (v0.3.49, seen in game: nobody ever hung a door in a wooden frame. By its type alone it is none. The game looks
    -- three ways, ISBuildIsoEntity: is it called a frame, is it of the type, does its picture say so)
    local l, ty, says = sq:getObjects(), face == "n" and IsoObjectType.doorFrN or IsoObjectType.doorFrW, face == "n" and IsoPropertyType.DOOR_WALL_N or IsoPropertyType.DOOR_WALL_W
    for i = 0, l:size() - 1 do
        local e = l:get(i)
        if e:getType() == ty or instanceof(e, "IsoThumpable") and e:isDoorFrame() and e:isNorth() == (face == "n") then return true end
        local sp = e:getSprite()
        if sp ~= nil and sp:getProperties():has(says) then return true end
    end
    return false
end
-- How many planks are over it (sheet metal and bars: as good as all four), and which of the two sides.
function Build.boards(e)
    local a, b = e:getBarricadeOnSameSquare(), e:getBarricadeOnOppositeSquare()
    local function n(q) if q == nil then return 0 end if q:isMetal() or q:isMetalBar() then return 4 end return q:getNumPlanks() end
    if n(b) > n(a) then return n(b), true end
    return n(a), a == nil and e:getSquare():getRoom() == nil -- (none yet: on the inside)
end
local function board(id, planks, nw, prev, hammer)
    return { id = id, label = getText("IGUI_HNB_" .. id), kind = "board", board = planks, open = {}, prev = prev, learn = false, skills = {}, time = 400, xp = { { id = "Woodwork", n = 20 } },
        faces = { n = { w = 1, h = 1, tiles = { { x = 0, y = 0, z = 0, s = "carpentry_01_" .. (nw + 1) } } }, w = { w = 1, h = 1, tiles = { { x = 0, y = 0, z = 0, s = "carpentry_01_" .. nw } } } },
        needs = { { types = hammer, n = 1, keep = true }, { types = { "Base.Plank" }, n = 2 }, { types = { "Base.Nails" }, n = 4 } } }
end

function Build.all()
    if Build.things ~= nil then return Build.things, Build.list end
    local things, list, bad = {}, {}, 0
    local infos = SpriteConfigManager.GetObjectInfoList()
    for i = 0, infos:size() - 1 do
        local ok, t = pcall(read, infos:get(i))
        if ok and t ~= nil then things[t.id] = t list[#list + 1] = t elseif not ok then bad = bad + 1 Build.bad = t end
    end
    local hammer = nil
    for i = 1, #list do
        for k = 1, #list[i].needs do
            local q = list[i].needs[k]
            for j = 1, q.keep and hammer == nil and #q.types or 0 do if q.types[j] == "Base.Hammer" then hammer = q.types break end end
        end
    end
    if hammer ~= nil then
        for _, t in ipairs({ board("HN_Boards2", 2, 10, {}, hammer), board("HN_Boards4", 4, 14, { "HN_Boards2" }, hammer) }) do things[t.id] = t list[#list + 1] = t end
    end
    table.sort(list, function(a, b) if a.label ~= b.label then return a.label < b.label end return a.id < b.id end)
    Build.things, Build.list = things, list
    HN.log("building: " .. #list .. " things of the game's list" .. (bad > 0 and ", " .. bad .. " could not be read (" .. tostring(Build.bad) .. ")" or ""))
    return things, list
end
function Build.get(id) return (Build.all())[id] end

-- The faces it has, in the order R turns through them.
function Build.turns(thing)
    local out = {}
    for _, f in ipairs(Build.FACES) do if thing.faces[f] ~= nil then out[#out + 1] = f end end
    return out
end

-- Does this piece stand here already? (its name is on it: the game's own way to find a stage)
function Build.stands(id, face, x, y, z)
    local sq = getCell():getGridSquare(x, y, z)
    if sq == nil then return nil end
    local thing, north = Build.get(id), face == "n" or face == "s"
    if thing ~= nil and thing.board ~= nil then
        local e = Build.opening(sq, face)
        return e ~= nil and Build.boards(e) >= thing.board and e or nil
    end
    local l = sq:getSpecialObjects()
    for i = 0, l:size() - 1 do
        local o = l:get(i)
        if instanceof(o, "IsoThumpable") and o:getName() == id and (thing == nil or not Build.EDGE[thing.kind] or o:isNorth() == north) then return o end
    end
    if thing ~= nil and thing.kind == "floor" then
        local f = sq:getFloor()
        if f ~= nil and f:getSpriteName() == thing.faces[face].tiles[1].s then return f end
    end
    return nil
end

local STRONG = { 0.5, 0.7, 1, 1.3, 1.5 }
-- One tile of it, as the game sets it up.
local function tile(thing, info, face, sq, sprite, open, level, body)
    local script, north = info:getScript(), face == "n" or face == "s"
    local t
    if open ~= nil then t = IsoThumpable.new(getCell(), sq, sprite, open, north, {}) else t = IsoThumpable.new(getCell(), sq, sprite, north, {}) end
    local p, ty = t:getProperties(), t:getType()
    local function has(f) return p ~= nil and p:has(f) end
    local door = ty ~= nil and (ty == IsoObjectType.doorN or ty == IsoObjectType.doorW)
    local mod = {}
    for i = 1, #thing.needs do local q = thing.needs[i] if not q.keep and q.back then mod["need:" .. q.types[1]] = q.n end end
    buildUtil.setInfo(t, {
        name = thing.id, modData = mod, dismantable = true, crossSpeed = 1, isContainer = false, canBePlastered = false,
        isThumpable = script:getIsThumpable() or false, thumpDmg = door and 5 or 8, isDoor = door,
        isDoorFrame = ty ~= nil and (ty == IsoObjectType.doorFrN or ty == IsoObjectType.doorFrW),
        blockAllTheSquare = has(IsoPropertyType.BLOCKS_PLACEMENT),
        canPassThrough = not (has(IsoFlagType.solid) or has(IsoFlagType.solidtrans) or has(IsoFlagType.doorN) or has(IsoFlagType.doorW) or has(IsoFlagType.WallN) or has(IsoFlagType.WallNTrans) or has(IsoFlagType.WallW) or has(IsoFlagType.WallWTrans) or has(IsoFlagType.WallNW)),
        hoppable = has(IsoFlagType.HoppableN) or has(IsoFlagType.HoppableW) or has(IsoFlagType.TallHoppableN) or has(IsoFlagType.TallHoppableW),
        isStairs = ty ~= nil and (ty == IsoObjectType.stairsTW or ty == IsoObjectType.stairsTN or ty == IsoObjectType.stairsMW or ty == IsoObjectType.stairsMN or ty == IsoObjectType.stairsBW or ty == IsoObjectType.stairsBN),
        isFloor = has(IsoFlagType.solidfloor),
        canBarricade = (door or has(IsoFlagType.WindowN) or has(IsoFlagType.WindowW) or has(IsoFlagType.windowN) or has(IsoFlagType.windowW)) and not has(IsoPropertyType.DOUBLE_DOOR) and not has(IsoPropertyType.GARAGE_DOOR),
        canBeLockedByPadlock = script:getCanBePadlocked(), corner = script:getCornerSprite(),
    })
    local bonus = script:getBonusHealth() * (STRONG[getSandboxOptions():getOptionByName("ConstructionBonusPoints"):getValue()] or 1)
    t:setMaxHealth(math.max(1, math.floor(math.max(script:getHealth(), 0) + bonus + math.max(level, thing.skills[1] ~= nil and thing.skills[1].level or 0) * script:getSkillBaseHealth())))
    t:setHealth(t:getMaxHealth())
    t:setBreakSound(script:getBreakSound())
    if script:getParent() ~= nil then GameEntityFactory.CreateIsoObjectEntity(t, script:getParent(), true) end
    local at = -1
    for i = 1, #thing.prev do
        local old = Build.stands(thing.prev[i], face, sq:getX(), sq:getY(), sq:getZ())
        if old ~= nil and at == -1 then at = sq:transmitRemoveItemFromSquare(old) end
    end
    sq:AddSpecialObject(t, at)
    buildUtil.checkCorner(sq:getX(), sq:getY(), sq:getZ(), north, t, { corner = script:getCornerSprite() })
    t:setExplored(true)
    local result = nil
    if thing.after ~= nil and thing.after ~= "" then result = BaseCraftingLogic.callLuaObject(thing.after, { thumpable = t, craftRecipeData = nil, character = body, facing = face }) end
    sq:RecalcAllWithNeighbours(true)
    if result == nil then t:transmitCompleteItemToClients() elseif not result.objectAlreadyTransmitted and result.object ~= nil then result.object:transmitCompleteItemToClients() end
    return t
end

-- Put it up at (x, y, z). level: the builder's skill. body: the builder's (or the player). Returns the
-- first object, or nil. (The caller has checked that it may stand there, and used up what it takes.)
function Build.put(id, face, x, y, z, level, body)
    local thing = Build.get(id)
    if thing ~= nil and thing.board ~= nil then
        local sq = getCell():getGridSquare(x, y, z)
        local e = sq ~= nil and Build.opening(sq, face) or nil
        if e == nil then return nil end
        if instanceof(e, "IsoDoor") and e:IsOpen() then e:ToggleDoorSilent() end
        local n, far = Build.boards(e)
        local q = IsoBarricade.AddBarricadeToObject(e, far)
        if q == nil then return nil end
        while n < thing.board and q:canAddPlank() do n = n + 1 q:addPlank(nil) end
        q:transmitCompleteItemToClients()
        buildUtil.setHaveConstruction(sq, true)
        return e
    end
    local info = SpriteConfigManager.GetObjectInfo(id)
    local f = thing ~= nil and thing.faces[face] or nil
    if f == nil or info == nil then return nil end
    local cell, first = getCell(), nil
    for i = 1, #f.tiles do
        local q = f.tiles[i]
        local sq = cell:getGridSquare(x + q.x, y + q.y, z + q.z)
        if sq == nil then
            sq = cell:createNewGridSquare(x + q.x, y + q.y, z + q.z, true)
            if sq ~= nil then sq:EnsureSurroundNotNull() end
        end
        if sq == nil then return first end
        local open = thing.open[face]
        local os = nil
        for k = 1, open ~= nil and #open.tiles or 0 do if open.tiles[k].x == q.x and open.tiles[k].y == q.y and open.tiles[k].z == q.z then os = open.tiles[k].s end end
        local t = tile(thing, info, face, sq, q.s, os, level or 0, body)
        first = first or t
        buildUtil.setHaveConstruction(sq, true)
    end
    return first
end

return Build
