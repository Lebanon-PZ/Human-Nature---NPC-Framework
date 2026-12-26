local YOU = "player"
getText = getText or function(k) return k end
local function say(...) local t = {} for i = 1, select("#", ...) do t[i] = tostring((select(i, ...))) end io.write("  .. " .. table.concat(t, " ") .. "\n") end
local function open()
    session()
    for _, k in ipairs({ "water", "arms", "food" }) do HN.Commons.SHORT[k] = function() return 0 end end
end
local function folk(n, x, pe)
    local A = {}
    for i = 1, n do A[i] = person(pe, i == 1, x, 100) end
    if n > 1 then household(A[1], unpack(A, 2)) end
    HN.Group.sync()
    for _, a in ipairs(A) do HN.Meet.face(a, YOU, HN.Places.now()) end
    return A, A[1].grp
end
local function yourHouse(n, x, pes)
    local hh = HN.House.found({ b = "yours", x = x, y = 100, z = 0, q = 20 }, nil)
    HN.Store.houses("hh")[hh].you = { player = true }
    local M = {}
    for i = 1, n do
        M[i] = person(pes ~= nil and pes[i] or nil, false, x, 100)
        HN.House.moveIn(M[i], hh, "love", YOU)
    end
    HN.Group.sync()
    return M, HN.Group.side(YOU), hh
end
local function know(A, B)
    local now = HN.Places.now()
    for _, a in ipairs(A) do for _, b in ipairs(B) do
        HN.Meet.face(a, b.id, now).h = B[1].home ~= nil and B[1].home.b or nil
        HN.Meet.face(b, a.id, now).h = A[1].home ~= nil and A[1].home.b or nil
    end end
end
local function fond(A, B, times) for _, a in ipairs(A) do for _, b in ipairs(B) do for _ = 1, times or 4 do HN.Grudge.deed(a, b.id, "saved") end end end end
