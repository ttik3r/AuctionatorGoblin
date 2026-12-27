-- Sales a day and the price wall (AGB-719): Auctionator scans the AH six times, two hours apart. Copper Ore, which the
-- player never traded, watched, crafted or held, then says how many sell a day in its tooltip; once the player searches
-- it at the AH, the same line shows the cheapest price with a wall of units at it.
local ORE = 2770 -- Copper Ore

local post
local function install(P)
  if post then return end
  local processor, enums = TooltipDataProcessor, Enum
  TooltipDataProcessor = { AddTooltipPostCall = function(_, fn) post = fn end, AddLinePreCall = function() end }
  Enum = { TooltipDataType = { Item = 0 } }
  P.A.Tooltip.Install()
  TooltipDataProcessor, Enum = processor, enums
end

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

-- The right side of the tooltip line whose left side starts with label.
local function right(P, label)
  for _, ln in ipairs(GameTooltip._lines or {}) do
    if P.Ids.plain(ln.text or ""):find(label, 1, true) == 1 then return P.Ids.plain(ln.right or "") end
  end
end

local function perDay(text)
  local n = (text or ""):match("~([%d,%.]+) a day")
  return n and tonumber((n:gsub(",", "")))
end

return {
  name = "agb-719-data-gaps",
  title = "A player hovers an item they never dealt in: it says how many sell a day, and after a search where its price wall is",
  covers = { "agb-719-sales-a-day", "agb-719-price-wall" },
  features = { "Selling" },
  boot = { pro = true },
  run = function(P)
    local A = P.A
    P.step("open the Auction House; Auctionator scans it every two hours while Copper Ore sells down and its lowest price climbs")
    P.ah(true)
    if not P.expect(not A.ScanDiff.Tracked(P.db(), time())[ORE], "Copper Ore is no item the player trades, watches, crafts or holds") then return end
    local function scan(units, low)
      P.game("Auctionator finishes a scan with " .. units .. " Copper Ore listed", function()
        local row = { replicateInfo = {} }
        row.replicateInfo[3], row.replicateInfo[10], row.replicateInfo[17] = units, units * low, ORE
        Auctionator.EventBus:Fire(nil, Auctionator.FullScan.Events.ScanComplete, { row })
      end)
      P.wait(1)
    end
    for i = 0, 5 do
      if i > 0 then P.wait(7200) end
      scan(1000 - 100 * i, 35 + i)
    end

    P.step("Settings > Tooltips > Tooltip Editor: show the sell speed line")
    P.tipLine("rateSpeed", "always")
    P.escape()

    P.step("hover Copper Ore: 1,200 units a day left the AH, about as many as sell")
    hoverItem(P, ORE)
    local n = perDay(right(P, "Speed"))
    P.expect(n and n > 600 and n < 2400, "the Speed line says about how many sell a day", P.tooltip())
    P.expect(not right(P, "Price wall"), "no price wall before a search", P.tooltip())

    P.step("search Copper Ore at the AH: a few units at 38 copper, then a wall at 41")
    local AH = C_AuctionHouse
    local savedN, savedInfo = AH.GetNumCommoditySearchResults, AH.GetCommoditySearchResultInfo
    local list = { { unitPrice = 38, quantity = 5, numOwnerItems = 0 }, { unitPrice = 41, quantity = 5000, numOwnerItems = 0 },
      { unitPrice = 60, quantity = 9000, numOwnerItems = 0 } }
    P.game("the AH answers the player's search", function()
      AH.GetNumCommoditySearchResults = function() return #list end
      AH.GetCommoditySearchResultInfo = function(_, i) return list[i] end
    end)
    P.event("COMMODITY_SEARCH_RESULTS_UPDATED", ORE)
    hoverItem(P, ORE)
    local wall = right(P, "Price wall") or ""
    P.expect(wall:gsub(",", ""):find("5000 at ", 1, true) and wall:find("41", 1, true), "the wall is the 5,000 units at 41 copper", P.tooltip())

    P.step("over an hour later the listings have moved on: the wall is gone")
    P.wait(3700)
    hoverItem(P, ORE)
    P.expect(not right(P, "Price wall"), "a wall over an hour old no longer shows", P.tooltip())
    P.game("the search results go", function()
      AH.GetNumCommoditySearchResults, AH.GetCommoditySearchResultInfo = savedN, savedInfo
    end)
  end,
}
