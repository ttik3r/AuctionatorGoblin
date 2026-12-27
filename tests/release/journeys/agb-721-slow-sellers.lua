-- A sale takes the cheapest listing, an expiry any (AGB-721): two items lose the same units between Auctionator's scans,
-- but only one's lowest price goes up. The Speed line reads that one as selling and the other as mostly running out.
local SELLS, EXPIRES = 2449, 2997 -- Earthroot and Bolt of Woolen Cloth, never posted in the playground

local post
local function install(P)
  if post then return end
  local processor, enums = TooltipDataProcessor, Enum
  TooltipDataProcessor = { AddTooltipPostCall = function(_, fn) post = fn end, AddLinePreCall = function() end }
  Enum = { TooltipDataType = { Item = 0 } }
  P.A.Tooltip.Install()
  TooltipDataProcessor, Enum = processor, enums
end

-- The game fills the item tooltip and runs the add-on's post call, then the tooltip's next frame.
local function hoverItem(P, id)
  P.game("the game shows the item tooltip", function()
    install(P)
    local tip = GameTooltip
    tip.IsForbidden = function() return false end
    P.PG.fire(tip, "OnTooltipCleared")
    tip:Hide()
    tip:SetOwner(UIParent, "ANCHOR_RIGHT")
    local data = { id = id, hyperlink = select(2, C_Item.GetItemInfo(id)) }
    tip:SetHyperlink(data.hyperlink)
    tip.GetItem = function() return C_Item.GetItemNameByID(id), data.hyperlink end
    post(tip, data)
    P.PG.fire(tip, "OnTooltipCleared")
    P.A.Tooltip.Process(tip, data)
  end)
end

-- The right side of the tooltip line whose left side starts with label, as the player reads it.
local function right(P, label)
  for _, ln in ipairs(GameTooltip._lines or {}) do
    if P.Ids.plain(ln.text or ""):find(label, 1, true) == 1 then return P.Ids.plain(ln.right or ""), P.Ids.plain(ln.text) end
  end
end

local function perDay(s) return tonumber(((s or ""):gsub(",", ""):match("~([%d%.]+) a day"))) end

return {
  name = "agb-721-slow-sellers",
  title = "Two items lose the same units between scans: the one whose lowest price never moves reads as the slower seller",
  covers = { "agb-721-slow-sellers" },
  features = { "Selling" },
  boot = { pro = true },
  run = function(P)
    local A = P.A
    P.step("open the Auction House; Auctionator scans it hourly for ten hours")
    P.ah(true)
    for i = 0, 10 do
      local units, low = i % 2 == 0 and 20 or 14, i % 2 == 0 and 5000 or 5600
      P.game("an Auctionator scan completes", function()
        local data = {
          { itemKey = { itemID = SELLS }, totalQuantity = units, minPrice = low },
          { itemKey = { itemID = EXPIRES }, totalQuantity = units, minPrice = 5000 },
        }
        A.ScanDiff.Run({ family = "incremental", data = data, n = #data })
      end)
      P.wait(3600)
    end

    P.step("Settings > Tooltips > Tooltip Editor: show the sell chance and speed lines")
    P.tipLine("rate", "always")
    P.tipLine("rateSpeed", "always")
    P.escape()

    P.step("hover both: the same units went, but only Earthroot's lowest price went up as they did")
    hoverItem(P, SELLS)
    local sells = perDay((right(P, "Speed")))
    P.expect(sells, "Earthroot's Speed line says how many sell a day", P.tooltip())
    hoverItem(P, EXPIRES)
    local expires = perDay((right(P, "Speed")))
    P.expect(expires, "the bolt's Speed line does too", P.tooltip())
    P.expect(sells and expires and expires < sells / 3, "the bolt reads under a third of Earthroot", { sells, expires })
  end,
}
