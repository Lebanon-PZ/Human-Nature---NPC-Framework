-- HN_Style.lua (v0.2.105, ui-plan.md section 2b): the three looks.
--
-- A window of ours holds no colour and no border of its own. It is put together from the few
-- parts here (a frame, a title bar, a row, a key chip, a portrait's frame), and each part
-- asks the look it is given. A look is one table. So a new window has all three looks for
-- nothing, switching takes effect at once, and an add-on brings a look of its own with
-- Style.add.
--
--   sleek    the mod's own (mockups/sleek-merge-d.png): a see-through dusk olive panel, one
--            pale line across the top, full-width rows, bone type, and ember on the reply you
--            are about to pick and the Talk key and nowhere else
--   vanilla  the game's panel: black, a grey border, its title bar
--   cleanui  sits beside the CleanUI mod's windows: charcoal, rounded, a dark strip, a red
--            close button. Matched by eye with our own drawing; nothing of that mod is used
--
-- Joe, 2026-12-23: "its like 70% primary color, 25% 2nd color, and only the most important
-- actions be a third color".
--
-- Colours are { r, g, b, a }. Sizes are not here: every size is worked out from the player's
-- font by the window (HN_TalkUI).
--
-- Call rate: the parts are drawn each frame, as every window's are, while a window of ours
-- shows. They make no tables and no strings.

require "HumanNature/HN_Core"
local HN = HumanNature

local Style = {}
HN.Style = Style

Style.looks = {}
function Style.add(id, look) look.id = id; Style.looks[id] = look end
function Style.get(id) return Style.looks[id] or Style.looks.sleek end

Style.add("sleek", {
    fill = { 0.094, 0.106, 0.082, 0.66 }, topLine = { 0.925, 0.898, 0.824, 1 }, shadow = true,
    text = { 0.925, 0.898, 0.824, 1 }, line = { 0.925, 0.898, 0.824, 1 }, dim = { 0.706, 0.690, 0.616, 1 }, note = { 0.706, 0.690, 0.616, 1 },
    rowRule = { 0.925, 0.898, 0.824, 0.2 }, rowHot = { 0.886, 0.439, 0.173, 1 }, textHot = { 0.110, 0.075, 0.035, 1 },
    face = { 0.925, 0.898, 0.824, 0.08 },
    chip = { 0.094, 0.106, 0.082, 0.66 }, key = { 0.886, 0.439, 0.173, 1 }, keyText = { 0.110, 0.075, 0.035, 1 },
    round = 0, inset = 0, gap = 0,
})
Style.add("vanilla", {
    fill = { 0, 0, 0, 0.8 }, border = { 0.4, 0.4, 0.4, 1 },
    bar = { 0.12, 0.12, 0.12, 1 }, barTex = "media/ui/Panel_TitleBar.png", barText = { 1, 1, 1, 1 }, barCentre = true,
    text = { 1, 1, 1, 1 }, line = { 1, 1, 1, 1 }, dim = { 0.6, 0.6, 0.6, 1 }, note = { 0.6, 0.6, 0.6, 1 },
    row = { 0, 0, 0, 0.8 }, rowBorder = { 0.4, 0.4, 0.4, 1 }, rowHot = { 0.3, 0.3, 0.3, 1 }, textHot = { 1, 1, 1, 1 },
    face = { 0.12, 0.12, 0.12, 0.9 }, faceBorder = { 0.4, 0.4, 0.4, 1 },
    chip = { 0, 0, 0, 0.8 }, chipBorder = { 0.4, 0.4, 0.4, 1 }, keyBorder = { 0.6, 0.6, 0.6, 1 }, keyText = { 1, 1, 1, 1 },
    round = 0, inset = 1, gap = 1,
})
Style.add("cleanui", {
    fill = { 0.118, 0.122, 0.129, 0.92 }, border = { 0.306, 0.314, 0.325, 1 },
    bar = { 0.082, 0.086, 0.090, 1 }, barText = { 0.90, 0.90, 0.90, 1 }, close = { 0.698, 0.227, 0.204, 1 },
    text = { 0.84, 0.84, 0.84, 1 }, line = { 0.94, 0.94, 0.94, 1 }, dim = { 0.561, 0.573, 0.588, 1 }, note = { 0.804, 0.698, 0.298, 1 },
    row = { 0.149, 0.157, 0.165, 1 }, rowBorder = { 0.235, 0.243, 0.255, 1 }, rowHot = { 0.227, 0.239, 0.251, 1 }, textHot = { 1, 1, 1, 1 },
    face = { 0.071, 0.075, 0.078, 1 }, faceBorder = { 0.235, 0.243, 0.255, 1 },
    chip = { 0.118, 0.122, 0.129, 0.92 }, chipBorder = { 0.306, 0.314, 0.325, 1 }, key = { 0.082, 0.086, 0.090, 1 }, keyText = { 0.804, 0.698, 0.298, 1 },
    round = 3, inset = 1, gap = 1,
})

---------------------------------------------------------------------------
-- Drawing. ui: any element of the game's. fade: 1, or less for what can't be used now.
---------------------------------------------------------------------------

-- A filled box, its corners cut by r pixels (0: square).
function Style.fill(ui, c, x, y, w, h, r, fade)
    if c == nil then return end
    local a = c[4] * (fade or 1)
    if r == nil or r <= 0 then
        ui:drawRect(x, y, w, h, a, c[1], c[2], c[3])
        return
    end
    for i = 0, r - 1 do
        local cut = r - i
        ui:drawRect(x + cut, y + i, w - cut * 2, 1, a, c[1], c[2], c[3])
        ui:drawRect(x + cut, y + h - 1 - i, w - cut * 2, 1, a, c[1], c[2], c[3])
    end
    ui:drawRect(x, y + r, w, h - r * 2, a, c[1], c[2], c[3])
end

function Style.border(ui, c, x, y, w, h, r, fade)
    if c == nil then return end
    local a = c[4] * (fade or 1)
    if r == nil or r <= 0 then
        ui:drawRectBorder(x, y, w, h, a, c[1], c[2], c[3])
        return
    end
    ui:drawRect(x + r, y, w - r * 2, 1, a, c[1], c[2], c[3])
    ui:drawRect(x + r, y + h - 1, w - r * 2, 1, a, c[1], c[2], c[3])
    ui:drawRect(x, y + r, 1, h - r * 2, a, c[1], c[2], c[3])
    ui:drawRect(x + w - 1, y + r, 1, h - r * 2, a, c[1], c[2], c[3])
    for i = 1, r - 1 do -- the cut corners
        ui:drawRect(x + r - i, y + i, 1, 1, a, c[1], c[2], c[3])
        ui:drawRect(x + w - 1 - r + i, y + i, 1, 1, a, c[1], c[2], c[3])
        ui:drawRect(x + r - i, y + h - 1 - i, 1, 1, a, c[1], c[2], c[3])
        ui:drawRect(x + w - 1 - r + i, y + h - 1 - i, 1, 1, a, c[1], c[2], c[3])
    end
end

function Style.text(ui, S, c, text, x, y, font, fade)
    local a = c[4] * (fade or 1)
    if S.shadow and c ~= S.textHot and c ~= S.keyText then ui:drawText(text, x, y + 1, 0, 0, 0, a * 0.55, font) end
    ui:drawText(text, x, y, c[1], c[2], c[3], a, font)
end

function Style.frame(ui, S, x, y, w, h)
    Style.fill(ui, S.fill, x, y, w, h, S.round)
    Style.border(ui, S.border, x, y, w, h, S.round)
    if S.topLine ~= nil then ui:drawRect(x, y, w, 2, S.topLine[4], S.topLine[1], S.topLine[2], S.topLine[3]) end
end

-- The title bar, for the looks that have one. textW: the width of the title.
function Style.bar(ui, S, x, y, w, h, title, textW, font, fontH)
    if S.bar == nil then return end
    local tex = nil
    if S.barTex ~= nil then tex = getTexture(S.barTex) end
    if tex ~= nil then ui:drawTextureScaled(tex, x + 1, y + 1, w - 2, h - 1, 1, 1, 1, 1)
    else Style.fill(ui, S.bar, x + 1, y + 1, w - 2, h - 1, S.round) end
    local ty = y + math.floor((h - fontH) / 2)
    if S.barCentre then Style.text(ui, S, S.barText, title, x + math.floor((w - textW) / 2), ty, font)
    else Style.text(ui, S, S.barText, title, x + fontH, ty, font) end
    -- the close button: where the look's own windows have it (Style.closeAt)
    local cx, cw = Style.closeAt(S, x, w, h)
    if S.close ~= nil then Style.fill(ui, S.close, cx, y + 4, cw, h - 8, 2) end
    ui:drawTextCentre("x", cx + math.floor(cw / 2), ty - 1, S.barText[1], S.barText[2], S.barText[3], 1, font)
end

-- Where the close button is: its left edge and width.
function Style.closeAt(S, x, w, h)
    if S.barCentre then return x + 2, h end
    return x + w - h + 2, h - 8
end

-- One reply. on: the one about to be picked. num: its number, as text.
function Style.row(ui, S, x, y, w, h, num, text, on, font, fontH)
    local tc, nc = S.text, S.dim
    if on then
        Style.fill(ui, S.rowHot, x, y, w, h, S.round)
        tc, nc = S.textHot, S.textHot
    else
        Style.fill(ui, S.row, x, y, w, h, S.round)
    end
    Style.border(ui, S.rowBorder, x, y, w, h, S.round)
    if S.rowRule ~= nil and not on then ui:drawRect(x, y, w, 1, S.rowRule[4], S.rowRule[1], S.rowRule[2], S.rowRule[3]) end
    local ty = y + math.floor((h - fontH) / 2)
    Style.text(ui, S, nc, num, x + fontH, ty, font)
    Style.text(ui, S, tc, text, x + fontH * 2 + math.floor(fontH / 3), ty, font)
end

-- A button of the prompt: its key in a box when it has one, its name, and why it can't be
-- used now. over: the mouse is on it.
function Style.chip(ui, S, x, y, w, h, key, label, labelW, why, over, font, fontH)
    local fade = 1
    if why ~= nil then fade = 0.55 end
    Style.fill(ui, S.chip, x, y, w, h, S.round)
    Style.border(ui, S.chipBorder, x, y, w, h, S.round, fade)
    if over and why == nil then ui:drawRect(x, y, w, h, 0.12, 1, 1, 1) end
    local ty = y + math.floor((h - fontH) / 2)
    local tx = x + math.floor(fontH / 2)
    if key ~= nil then
        local box = h - 8
        Style.fill(ui, S.key, x + 4, y + 4, box, box, 0, fade)
        Style.border(ui, S.keyBorder, x + 4, y + 4, box, box, 0, fade)
        local k = S.keyText
        ui:drawTextCentre(key, x + 4 + math.floor(box / 2), ty, k[1], k[2], k[3], fade, font)
        tx = x + 4 + box + math.floor(fontH / 2)
    end
    Style.text(ui, S, S.text, label, tx, ty, font, fade)
    if why ~= nil then Style.text(ui, S, S.dim, why, tx + labelW + math.floor(fontH / 2), ty, font, 0.8) end
end

return Style
