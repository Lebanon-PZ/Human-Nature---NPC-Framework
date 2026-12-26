do
    open()
    local G, S, R = HN.Group, HN.Store, HN.Recruit
    local A, ga = folk(2, 5000)
    say("house", A[1].hh, "is of", R.groupOf(A[1].hh))
    G.all()[ga].hh = nil   -- (another save is loaded in the same game hour: nothing in it knows this house)
    HN.Group.reset()
    for _, f in ipairs({ "Deal", "Zone", "Setup", "Work", "Settle", "House", "Price", "Lead", "Recruit" }) do if HN[f] ~= nil and HN[f].reset ~= nil then HN[f].reset() end end
    say("after every reset there is:", R.groupOf(A[1].hh))
    H.expect(R.groupOf(A[1].hh) == nil and R.reset ~= nil, "F9: Recruit forgets the last world")
end
