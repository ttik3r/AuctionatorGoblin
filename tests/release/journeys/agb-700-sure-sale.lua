-- AGB-700: an item that almost surely sells (95% or more, high confidence) reads AH on the tooltip, Bags and Plan whenever
-- the AH nets more than a vendor, without the "AH must beat vendor by" margin; an item that may not sell still needs it.
-- Silk Cloth and Runecloth are priced a little over their vendor price, inside the default 25% margin.
local SILK, RUNE = 4306, 14047
local VENDOR_PRICE = { [SILK] = 100, [RUNE] = 250 } -- copper, the playground's
local PRICE = { [SILK] = 125, [RUNE] = 460 }

local post
local function itemTooltip(P, id)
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
    local link = select(2, C_Item.GetItemInfo(id))
    P.PG.fire(tip, "OnTooltipCleared")
    tip:Hide()
    tip:SetOwner(UIParent, "ANCHOR_RIGHT")
    tip:SetHyperlink(link)
    tip.GetItem = function() return C_Item.GetItemNameByID(id), link end
    post(tip, { id = id, hyperlink = link })
    P.PG.fire(tip, "OnTooltipCleared")
    P.A.Tooltip.Process(tip, { id = id, hyperlink = link })
    tip:Show()
  end)
  -- the verdict word on the AGB header
  for _, ln in ipairs(GameTooltip._lines or {}) do
    if P.Ids.plain(ln.text or "") == "AGB" then return P.Ids.plain(ln.right or "") end
  end
end

local function bagWay(P, id)
  local SA = P.A.SellAdvisor
  P.open("ledger")
  P.open("bags")
  P.wait(4)
  for _, g in ipairs(SA.state.result and SA.state.result.groups or {}) do
    if g.action ~= SA.KEEP then
      for _, it in ipairs(g.items) do if it.itemID == id then return g.action end end
    end
  end
end

local function planAction(P, id)
  P.open("ledger")
  P.open("plan")
  P.wait(3)
  for _, a in ipairs(P.view().pages.goldmaking.planView.result.actions) do
    if a.kind == "stock" and a.itemID == id then return a end
  end
end

return {
  name = "agb-700-sure-sale",
  title = "A player's sure seller priced just over its vendor price reads AH on the tooltip, Bags and Plan; an unsure one says vendor",
  covers = { "agb-700-sure-sale" },
  features = { "Selling" },
  boot = { pro = true },
  run = function(P)
    local A = P.A
    P.wait(3)
    P.step("silk and runecloth sell for a little over the vendor price")
    P.game("Auctionator has seen both at that price for the past month, and neither failed or sold on the player yet", function()
      local db = P.db()
      for _, list in ipairs({ db.postings, db.sales, db.failures }) do
        for i = #list, 1, -1 do
          if list[i].itemID == SILK or list[i].itemID == RUNE then table.remove(list, i) end
        end
      end
      for _, id in ipairs({ SILK, RUNE }) do
        local data, key = P.PG.data, tostring(id)
        for _, e in ipairs(data.hist[key]) do e.minSeen, e.maxSeen = PRICE[id], PRICE[id] end
        data.cur[key] = PRICE[id]
        Auctionator.Database.db[key].m = PRICE[id]
      end
      A.Data.Changed()
      A.ItemStats.Invalidate()
      A.History.Bump()
    end)
    local rune = A.SellAdvisor.ForItem({ itemID = RUNE, name = "Runecloth" }, time())
    local over = rune.options.ah.net / VENDOR_PRICE[RUNE]
    P.expect(over > 1 and over < 1.25 and rune.chance < 0.95, "runecloth: the AH nets a little more than the vendor, and may not sell",
      tostring(rune.options.ah.net) .. " at " .. tostring(rune.chance))
    P.eq(itemTooltip(P, RUNE), "VENDOR", "so the margin applies: vendor")

    P.step("the player sells silk every few hours, all of it: it is now a sure sale")
    P.game("forty silk auctions posted and sold within the half hour", function()
      local db = P.db()
      local char = A.Util.Char()
      for i = 1, 40 do
        local t = time() - i * 6 * 3600
        db.postings[#db.postings + 1] = { id = 800000 + i, char = char, ah = "faction", house = "Normal-Alliance",
          itemID = SILK, itemName = "Silk Cloth", qty = 20, remaining = 0, state = "sold", duration = 2, t = t,
          unit = PRICE[SILK], deposit = 20 }
        db.sales[#db.sales + 1] = { id = 800000 + i, postingId = 800000 + i, char = char, ah = "faction",
          house = "Normal-Alliance", itemID = SILK, itemName = "Silk Cloth", qty = 20, t = t + 1800,
          gross = 20 * PRICE[SILK], cut = PRICE[SILK], depositBack = 20 }
      end
      A.Data.Changed()
      A.ItemStats.Invalidate()
    end)
    local verdict = A.SellAdvisor.ForItem({ itemID = SILK, name = "Silk Cloth" }, time())
    if not P.expect(verdict and verdict.chance and verdict.chance >= 0.95, "silk is a 95% seller or better", verdict and verdict.chance) then return end
    local net = verdict.options.ah.net
    P.expect(net > VENDOR_PRICE[SILK] and net < VENDOR_PRICE[SILK] * 1.25, "the AH nets more than the vendor, inside the margin", tostring(net))

    P.step("tooltip: AH for the sure seller, vendor for the one that may not sell")
    P.eq(itemTooltip(P, SILK), "AH", "silk")
    P.eq(itemTooltip(P, RUNE), "VENDOR", "runecloth still needs the margin")

    P.step("Bags says the same")
    P.eq(bagWay(P, SILK), "ah", "silk is listed for the AH")
    P.look("Bags with a sure seller under the margin")
    P.eq(bagWay(P, RUNE), "vendor", "runecloth for the vendor")

    P.step("Plan says the same")
    local a = planAction(P, SILK)
    P.expect(not a or a.way ~= "vendor", "Plan does not send the sure seller to a vendor", a and a.why)
    a = planAction(P, RUNE)
    P.expect(a and a.way == "vendor", "Plan sends the unsure one to a vendor", a and a.way)
  end,
}
