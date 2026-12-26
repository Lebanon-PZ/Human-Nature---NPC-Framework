-- you promised Ben that he would not get up. Somebody of the base drags his body off (dump or grave); he is still to rise
fresh(43)
local Tu = HN.Turned
local ben, close = W.person{ x = 1005.5, y = 1000.5 }, W.person{ x = 1003.5, y = 1000.5 }
for _ = 1, 5 do Gr.deed(close.rec, ben.id, "saved") end
HN.Health.wound(ben.rec, 5, "bi", N.now()) ben.rec.inf = ben.rec.inf or { at = N.now(), dur = 4000 }
ben.rec.bite = { at = 0, sure = true, told = {}, hid = {}, want = {}, yes = W.key }
local skin, out = ben.rec.skin, ben.rec.outfitId
HN.Health.rises = function() return true end
dies(ben.rec)
RT.onCorpse(corpse(1005, 1000, skin, out).o)
show(#Tu.list() == 1 and corpses[1].later, "Ben lies there and will get up")
corpses[1].x = 1013 corpses[1].o.__methods.hasModData = function() return true end
if M.moved ~= nil then M.moved(corpses[1].o, 1013, 1000, 0) end -- (dragged eight tiles: HN.Zone.pull or HN.Bury.pull)
local good = Gr.goodLevel(close.rec, W.key)
clock(0.2)
for _ = 1, 5 do M.faces(HN.now()) end
show(Gr.goodLevel(close.rec, W.key) == good, "his friend thinks better of you for a promise kept? from " .. good .. " to " .. Gr.goodLevel(close.rec, W.key))
show(#M.fallen() == 1, "is he still known to lie anywhere? " .. #M.fallen() .. " (his body is at 1013,1000, and will rise)")
