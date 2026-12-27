-- The sell verdict follows a price crash every scan of the day shows (AGB-701): an gathered ore crashes overnight and its tooltip
-- and My Bags row say vendor; one cheap listing under a day that priced higher does not sink it.
local HERB = 2771 -- Tin Ore (the mock gives herbs no vendor price)

local post
-- The game fills an item tooltip, then runs the add-on's post call (the toolkit mock does not dispatch it).
local function hoverItem(P, id)
  P.game("the game shows the item tooltip", function()
    GameTooltip.IsForbidden = function() return false end
    if not post then
      local processor, enums = TooltipDataProcessor, Enum
      TooltipDataProcessor = { AddTooltipPostCall = function(_, fn) post = fn end, AddLinePreCall = function() end }
      Enum = { TooltipDataType = { Item = 0 } }
      P.A.Tooltip.Install()
      TooltipDataProcessor, Enum = processor, enums
    end
    local tip = GameTooltip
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

-- The verdict word in the tooltip's AGB header.
local function verdict(P)
  for _, ln in ipairs(GameTooltip._lines or {}) do
    local v = P.Ids.plain((ln.text or "") .. " " .. (ln.right or "")):match("AGB%s+(%u+)")
    if v then return v end
  end
end

-- The bag row of an item on the Bags page, wheeled to as the player does.
local function bagRow(P, id)
  for _, col in ipairs(P.view().pages.bags.columns.cols) do
    for _ = 0, 30 do
      for _, r in ipairs(col.rows) do
        if r:IsVisible() and r.e and r.e.it and r.e.it.itemID == id then return r end
      end
      local before = col.offset
      P.wheel(col.frame, -1)
      if col.offset == before then break end
    end
    for _ = 0, 30 do
      if col.offset == 0 then break end
      P.wheel(col.frame, 1)
    end
  end
end

return {
  title = "A player's gathered ore crashes overnight and its tooltip and My Bags row say vendor; one dumped listing does not",
  covers = { "agb-701-crash-floor" },
  features = { "Selling" },
  boot = { pro = false },
  run = function(P)
    local A = P.A
    local vendor = select(11, C_Item.GetItemInfo(HERB))
    if not P.expect(vendor and vendor > 0, "setup: the vendor buys the herb") then return end
    local usual, crash = vendor * 4, vendor
    -- Thirty days around `usual` (it swings 5%), today's lowest and highest scan as given.
    local function scanned(low, high)
      local D, key = P.PG.data, tostring(HERB)
      local today, h = D.today(), {}
      for ago = 29, 1, -1 do
        local p = math.floor(usual * (ago % 2 == 0 and 1.05 or 0.95))
        h[#h + 1] = { rawDay = today - ago, minSeen = p, maxSeen = p, available = 50 }
      end
      h[#h + 1] = { rawDay = today, minSeen = low, maxSeen = high, available = 50 }
      D.hist[key], D.cur[key] = h, low
      Auctionator.Database.db[key] = { m = low }
      P.db().candles[key] = nil
      A.History.Bump(); A.ItemStats.Invalidate(); A.Data.Changed()
    end
    P.bagAdd(HERB, 5)

    P.step("one cheap listing under a day that priced higher does not sink the herb")
    P.game("today's scans read the usual price, with one dumped listing", function() scanned(crash, usual) end)
    hoverItem(P, HERB)
    P.eq(verdict(P), "AH", "the tooltip still says AH")

    P.step("every scan of today is far under the usual price")
    P.game("the price crashed overnight", function() scanned(crash, crash) end)
    hoverItem(P, HERB)
    P.eq(verdict(P), "VENDOR", "the tooltip reads today's price and says vendor")

    P.step("My Bags says the same")
    P.open("bags")
    local row = bagRow(P, HERB)
    if P.expect(row, "the herb is on the Bags page") then
      P.eq(row.e.it.verdict and row.e.it.verdict.best, "vendor", "its row is sorted to the vendor")
      local tip = P.hover(row)
      P.expect(tip and tip:lower():find("vendor", 1, true), "hovering it reads vendor", tip)
      P.unhover()
    end
  end,
}
