-- The tooltip names the way to sell when the auction house nets nothing (AGB-730): after a deep price crash the deposit
-- risk is more than the item brings, and the AGB header still says VENDOR.
local ORE = 2771 -- Tin Ore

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

return {
  title = "A player's ore crashes to half its vendor price and the tooltip header still says VENDOR",
  covers = { "agb-730-vendor-word" },
  features = { "Selling" },
  boot = { pro = false },
  run = function(P)
    local A = P.A
    local vendor = select(11, C_Item.GetItemInfo(ORE))
    if not P.expect(vendor and vendor > 0, "setup: the vendor buys the ore") then return end
    -- Thirty days around 4x the vendor price, and today's scans at `now`.
    local function scanned(now)
      local D, key = P.PG.data, tostring(ORE)
      local today, h = D.today(), {}
      for ago = 29, 1, -1 do
        local p = math.floor(vendor * 4 * (ago % 2 == 0 and 1.05 or 0.95))
        h[#h + 1] = { rawDay = today - ago, minSeen = p, maxSeen = p, available = 50 }
      end
      h[#h + 1] = { rawDay = today, minSeen = now, maxSeen = now, available = 50 }
      D.hist[key], D.cur[key] = h, now
      Auctionator.Database.db[key] = { m = now }
      P.db().candles[key] = nil
      A.History.Bump(); A.ItemStats.Invalidate(); A.Data.Changed()
    end
    P.bagAdd(ORE, 5)

    P.step("at its usual price the ore belongs on the AH")
    P.game("today's scans read the usual price", function() scanned(vendor * 4) end)
    hoverItem(P, ORE)
    P.eq(verdict(P), "AH", "the tooltip header says AH")

    P.step("every scan of today is at half the vendor price")
    P.game("the price crashed overnight", function() scanned(math.max(1, math.floor(vendor / 2))) end)
    hoverItem(P, ORE)
    local v = A.SellAdvisor.ForItem({ itemID = ORE, link = select(2, C_Item.GetItemInfo(ORE)) }, time())
    P.expect(v and v.options and v.options.ah and v.options.ah.net <= 0, "setup: the AH nets nothing", v and v.options and v.options.ah and v.options.ah.net)
    P.eq(verdict(P), "VENDOR", "the tooltip header says VENDOR")
    P.look("vendor word after a crash")
  end,
}
