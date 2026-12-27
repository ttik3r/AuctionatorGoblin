-- AGB-682: an item tooltip sorts the add-on's lines under a header per topic, each topic's lines indented under it, with
-- the verdict, Disenchant and Convert under the first header. Category headers off in the Tooltip Editor puts every line
-- back under the one header. (Mob and node headers: agb-494-mob-tooltip and agb-545-gather-tooltips.)
local CLOTH, DE, CRATE = 14047, 15877, 248682 -- runecloth, a green, a Waylaid Crate

-- The playground's tooltip has no data processor: install the hooks as the game's tooltip code does.
local post
local function itemTooltip(P, id, shift)
  P.press(shift and "hold Shift" or "release Shift", P.PG.setMods, shift and true or false, false, false)
  P.game("the game shows the item's tooltip", function()
    local tip = GameTooltip
    if not post then
      local processor, enums = TooltipDataProcessor, Enum
      TooltipDataProcessor = { AddTooltipPostCall = function(_, fn) post = fn end, AddLinePreCall = function() end }
      Enum = { TooltipDataType = { Item = 0 } }
      P.A.Tooltip.Install()
      TooltipDataProcessor, Enum = processor, enums
      tip.IsForbidden = function() return false end
    end
    local link = select(2, C_Item.GetItemInfo(id)) or ("|cffffffff|Hitem:%d::::::::|h[Waylaid Crate]|h|r"):format(id)
    P.PG.fire(tip, "OnTooltipCleared")
    tip:Hide()
    tip:SetOwner(UIParent, "ANCHOR_RIGHT")
    tip:SetHyperlink(link)
    tip.GetItem = function() return C_Item.GetItemNameByID(id), link end
    post(tip, { id = id, hyperlink = link })
    P.PG.fire(tip, "OnTooltipCleared") -- then the block at once, not a frame later
    P.A.Tooltip.Process(tip, { id = id, hyperlink = link })
    tip:Show()
  end)
  P.wait(0.5)
end

-- The add-on's part of the tooltip: { text, right } rows from the first header on, the codes stripped.
local function block(P)
  local out = {}
  for _, ln in ipairs(GameTooltip._lines or {}) do
    local text = (ln.text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") -- keeps the indent
    if #out > 0 or text:find("^AGB") then out[#out + 1] = { text = text, right = P.Ids.plain(ln.right or "") } end
  end
  return out
end

-- The headers in order, and per header the labels under it (the key hint, at the end and not indented, is no topic's).
local function sections(P)
  local heads, under, flat = {}, {}, {}
  for _, l in ipairs(block(P)) do
    if l.text:find("^AGB") then
      heads[#heads + 1] = l.text
      under[l.text] = {}
    elseif #heads > 0 and l.text ~= "" and not l.text:find("Hold ", 1, true) then
      local rows = under[heads[#heads]]
      rows[#rows + 1] = l.text
      flat[#flat + 1] = l.text
    end
  end
  return table.concat(heads, ", "), under, flat
end

local function indented(P, under, why)
  for head, rows in pairs(under) do
    for _, text in ipairs(rows) do
      P.expect(text:find("^  "), why .. ": \"" .. text .. "\" is indented under " .. head)
    end
  end
end

local function has(rows, label)
  for _, t in ipairs(rows or {}) do if t:find(label, 1, true) then return true end end
  return false
end

return {
  name = "agb-682-tooltip-headers",
  title = "A player reads an item's tooltip with the lines sorted under a header per topic, then turns the headers off and on",
  covers = { "agb-682-tooltip-headers" },
  features = { "Selling" },
  boot = { pro = true },
  run = function(P)
    local A = P.A
    P.wait(3)

    P.step("a gear item worth disenchanting: the verdict is on the first header, Disenchant under it")
    itemTooltip(P, DE, true)
    local heads, under = sections(P)
    P.eq(heads, "AGB", "its advice rows sit under the one first header, AGB")
    local first = block(P)[1]
    P.expect(first and first.text == "AGB" and first.right ~= "", "the verdict sits on the AGB header", first and first.right)
    P.expect(has(under.AGB, "Disenchant"), "Disenchant is under the first header", P.tooltip())
    indented(P, under, "gear")

    P.step("Tooltip Editor: turn on a line of Your trades and one of Values")
    local TE = P.tipEditor()
    if not TE then return end
    P.tipLine("sold", "always")
    P.tipLine("owned", "always")
    P.press("close the Tooltip Editor", TE.Close)

    P.step("cloth the player traded and holds: a header per topic with its lines indented")
    itemTooltip(P, CLOTH, true)
    heads, under = sections(P)
    P.eq(heads, "AGB, AGB Market, AGB Trades, AGB Values", "one header per topic, in order")
    indented(P, under, "cloth")
    P.expect(has(under["AGB Market"], "Market value"), "the market value is a Market line", P.tooltip())
    P.expect(has(under["AGB Trades"], "Sold"), "the sales are a Trades line", P.tooltip())
    P.expect(#(under["AGB Values"] or {}) > 0, "what is owned is a Values line", P.tooltip())
    local _, _, before = sections(P)

    P.step("Tooltip Editor > Around the block > Category headers Off: one header over every line")
    TE = P.tipEditor()
    if not TE then return end
    P.tipLine("groupHeads", "off")
    P.eq(A.Tooltip.Config().groupHeads, false, "the choice is saved")
    P.press("close the Tooltip Editor", TE.Close)
    itemTooltip(P, CLOTH, true)
    heads, under = sections(P)
    P.eq(heads, "AGB", "one header")
    local now = {}
    for _, text in ipairs(under.AGB or {}) do now[text] = true end
    for _, text in ipairs(before) do
      P.expect(now[text:sub(3)], "\"" .. text .. "\" is still there, two spaces further left", P.tooltip())
    end

    P.step("and back On")
    TE = P.tipEditor()
    if not TE then return end
    P.tipLine("groupHeads", "always")
    P.press("close the Tooltip Editor", TE.Close)
    itemTooltip(P, CLOTH, true)
    P.eq((sections(P)), "AGB, AGB Market, AGB Trades, AGB Values", "the topic headers are back")
    P.look("item tooltip with topic headers")

    P.step("a crate's fill has the Recipes header")
    TE = P.tipEditor()
    if not TE then return end
    P.tipLine("crate", "always")
    P.press("close the Tooltip Editor", TE.Close)
    itemTooltip(P, CRATE, false)
    heads, under = sections(P)
    P.expect(heads:find("AGB Recipes", 1, true), "an AGB Recipes header", P.tooltip())
    indented(P, under, "crate")
    P.expect(has(under["AGB Recipes"], "Crate"), "the crate line is under it", P.tooltip())
  end,
}
