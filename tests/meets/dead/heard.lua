-- somebody tells you where food is; you go there; can you say how it was? With HN_Store's own count, never recounted by hand.
fresh(31)
local He, Ne = HN.Heard, HN.News
Ne.rollHook = function() return 0.99 end
local p = W.person{ x = 1001.5, y = 1000.5, with = W.you, old = true }
local ann, bob = p.rec, far(FX, FY)
Ne.hear(ann, { o = "z:3", k = "food", x = 1200, y = 1000, at = HN.Places.now(), sure = 1 }, bob.id)
local before = arg == nil or true
-- any earlier talk asks the fact "heard.been", and makes the empty table; the job looks five seconds later
He.which(ann, W.key)
He.been()
He.told(ann, W.key, He.pieces(ann, W.key)[1])
show(#S.houses("youheard")[W.key] == 1, "where they sent you is kept")
W.you.x = 1190
for _ = 1, 50 do He.been() end
W.you.x = 1000.5
show(He.which(ann, W.key) ~= nil, "you stood there, and came back: is there something to say about it? " .. tostring(He.which(ann, W.key) ~= nil) .. " (count " .. S.houseCount("youheard") .. ", in the table 1)")
S.recount("youheard") W.you.x = 1190 He.been()
show(He.which(ann, W.key) ~= nil, "(with the count made afresh: " .. tostring(He.which(ann, W.key) ~= nil) .. ")")
