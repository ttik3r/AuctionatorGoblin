-- Buying at a merchant to sell on the AH: the merchant window's coins (AGB-698), Plan's Merchant actions (AGB-689, 687) and
-- Goblinomics > Vendor > Vendor to AH (AGB-702). One made-up merchant sells items the playground's market knows.
local BOLT, BAR, SCRAPS, STONE, TOKEN, REP = 4339, 12359, 2934, 12365, 13466, 8838
local NPC, MERCHANT, ZONE = 77002, "Mira", "Elwynn"

-- price: copper of one purchase; count: units it gives; stock: purchases left (-1 unlimited)
local STOCK = {
  { id = BOLT, price = 5000, count = 5, stock = -1 },             -- 10s a unit, resells near 20s
  { id = BAR, price = 5000, count = 5, stock = 2 },               -- 10s a unit, two packs left
  { id = SCRAPS, price = 4, count = 1, stock = -1 },               -- 4c, resells for a few copper more
  { id = STONE, price = 2000, count = 1, stock = -1 },             -- the AH nets less than 20s
  { id = TOKEN, price = 100, count = 1, stock = -1, token = true }, -- costs a token
  { id = REP, price = 100, count = 1, stock = -1, locked = true },  -- needs a standing the character lacks
}

local function plain(P, s) return P.Ids.plain(s or "") end
local function money(P, c) return plain(P, P.A.Util.CoinsShort(P.A.Util.Round(c))) end
-- the full gold, silver, copper a total shows
local function coins(c) return ("%d %02d %02d"):format(math.floor(c / 10000), math.floor(c / 100) % 100, c % 100) end

-- The merchant as the game gives it, and the merchant window's item buttons and tooltip the playground leaves out.
local function merchant(P)
  local m = { buttons = {} }
  P.game("the client knows the merchant, its items and its window", function()
    local unitName, unitGUID = UnitName, UnitGUID
    UnitName = function(u) if u == "npc" then return MERCHANT end return unitName(u) end
    UnitGUID = function(u)
      if u == "npc" then return "Creature-0-1-0-1-" .. NPC .. "-0000ABCDEF" end
      return unitGUID and unitGUID(u)
    end
    GetRealZoneText = function() return ZONE end
    C_MerchantFrame = { GetItemInfo = function(i)
      local e = STOCK[i]
      return e and { price = e.token and 0 or e.price, stackCount = e.count, numAvailable = e.stock,
        isPurchasable = not e.locked, hasExtendedCost = e.token or false }
    end }
    GetMerchantItemCostInfo = function(i) return STOCK[i].token and 1 or 0 end
    GetMerchantItemCostItem = function() return nil, 3, nil, "Made-up Token" end
    MERCHANT_ITEMS_PER_PAGE = 10
    MerchantFrame_UpdateMerchantInfo = function()
      for i = 1, 10 do
        local b = _G["MerchantItem" .. i .. "ItemButton"]
        if b then b:SetShown(i <= #STOCK) end
      end
    end
    GameTooltip.SetMerchantItem = function(tip, slot) tip:SetText(C_Item.GetItemNameByID(STOCK[slot].id)) end
  end)
  function m.open()
    P.vendor.open { stock = STOCK }
    P.game("the game draws the merchant's page", function()
      for i = 1, 10 do
        local name = "MerchantItem" .. i .. "ItemButton"
        if not _G[name] then
          local b = CreateFrame("Button", name, MerchantFrame)
          b:SetID(i); b:SetSize(37, 37)
          b:SetPoint("TOPLEFT", MerchantFrame, "TOPLEFT", 20, -30 - (i - 1) * 40)
          b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetMerchantItem(self:GetID()); GameTooltip:Show()
          end)
          b:SetScript("OnLeave", function() GameTooltip:Hide() end)
          m.buttons[i] = b
        end
      end
      MerchantFrame_UpdateMerchantInfo()
    end)
  end
  -- the item ids whose button carries a shown coin
  function m.coins()
    local out = {}
    for i, b in ipairs(m.buttons) do
      local t = b.agbMerchantMark
      if t and t:IsShown() then out[#out + 1] = STOCK[i].id end
    end
    return table.concat(out, ",")
  end
  function m.tip(slot)
    P.unhover()
    return P.hover(m.buttons[slot]) or ""
  end
  return m
end

local function planView(P) return P.view().pages.goldmaking.planView end
local function merchantActions(P)
  local out = {}
  for _, a in ipairs(planView(P).result.actions) do
    if a.kind == "merchant" then out[a.itemID] = a end
  end
  return out
end
local function rowOf(P, list, pred)
  local function find()
    for _, c in ipairs(P.all({ kind = "Button", within = list.frame })) do
      local d = c.f.data
      if d and pred(d) then return c.f end
    end
  end
  local r = find()
  for _ = 1, 60 do
    if r then break end
    P.wheel(list.frame, -1)
    r = find()
  end
  return r
end

return {
  {
    name = "agb-698-merchant-marks",
    title = "A player opens a merchant and reads from the coins what is worth buying to resell on the AH",
    covers = { "agb-698-merchant-marks" },
    features = { "Goblinomics tools" },
    boot = { pro = true },
    run = function(P)
      local A = P.A
      local m = merchant(P)
      P.step("open the merchant: a coin on each item that resells at a profit, whatever its size")
      m.open()
      P.eq(m.coins(), table.concat({ BOLT, BAR, SCRAPS }, ","),
        "coins on bolt, bars and the 4c scraps; none on a losing, a token or a reputation item")

      P.step("hover bolt: the tooltip says why")
      local tip = m.tip(1)
      P.expect(tip:find("Worth buying to resell on the AH", 1, true), "the coin's heading", tip)
      local inp = A.Plan.MarketInputs(P.db(), time(), { horizon = A.Plan.Horizon(P.db().settings) })
      local mk = inp.marketOf(BOLT)
      local net = A.Market.AfterCut(mk.sell, nil, inp.cut) - inp.depositOf(BOLT)
      local qty = math.ceil(mk.demand * (mk.hours or inp.hours) / 24) - inp.haveOf(BOLT)
      for _, want in ipairs({ "Merchant price", money(P, 1000), "AH net after the cut and deposit", money(P, net),
        "Profit per unit", string.format("(%+.0f%%)", (net - 1000) / 1000 * 100), "Worth buying",
        ("%d (%d purchases)"):format(qty, math.ceil(qty / 5)), "Total profit", coins(math.floor((net - 1000) * qty + 0.5)), "AH sales", "a day" }) do
        P.expect(tip:find(want, 1, true), "the bolt tooltip shows " .. want, tip)
      end
      tip = m.tip(2)
      P.expect(tip:find("In stock", 1, true) and tip:find("10 (2 purchases)", 1, true),
        "a limited stock: worth buying stops at the two packs of 5 the merchant has", tip)
      tip = m.tip(3)
      P.expect(tip:find("Worth buying to resell on the AH", 1, true) and tip:find(money(P, 4), 1, true), "the 4c item is explained too", tip)
      tip = m.tip(4)
      P.expect(not tip:find("Worth buying", 1, true), "no lines on an item that loses", tip)
      P.unhover()

      P.step("what the player holds comes off what is worth buying")
      P.bagAdd(BOLT, 20)
      P.event("BAG_UPDATE_DELAYED")
      P.wait(3)
      P.event("MERCHANT_UPDATE")
      tip = m.tip(1)
      P.expect(tip:find(("%d (%d purchases)"):format(qty - 20, math.ceil((qty - 20) / 5)), 1, true), "20 more bolt held: 20 fewer to buy", tip)
      P.unhover()
      P.eq(P.calls("BuyMerchantItem"), 0, "nothing is bought for the player")
      P.vendor.close()

      P.step("a Min profit nothing reaches empties Plan's Merchant actions, not the coins")
      P.open("plan")
      P.wait(3)
      P.type(planView(P).minBox.edit, "9999g", { enter = true })
      P.eq(next(merchantActions(P)), nil, "Plan keeps the player's Min profit")
      P.type(planView(P).minBox.edit, "", { enter = true })
      P.escape()
      m.open()
      P.eq(m.coins(), table.concat({ BOLT, BAR, SCRAPS }, ","), "the coins mark any profit")
      P.vendor.close()

      P.step("the coins come with the Vendor tool")
      P.game("the Vendor tool is turned off", function() A.Modules.Set("vendor", false) end)
      m.open()
      P.eq(m.coins(), "", "no coin with Vendor off")
      tip = m.tip(1)
      P.expect(not tip:find("Worth buying", 1, true), "and no tooltip lines", tip)
      P.unhover()
      P.vendor.close()
    end,
  },
  {
    name = "agb-689-plan-vendor-resale",
    title = "A player opens a merchant once, and Plan offers buying there to sell on the AH",
    covers = { "agb-689-plan-vendor-resale" },
    features = { "Goblinomics tools" },
    boot = { pro = true },
    run = function(P)
      local A = P.A
      local m = merchant(P)
      P.step("before any visit Plan has no Merchant action")
      P.open("plan")
      P.wait(3)
      P.eq(next(merchantActions(P)), nil, "nothing is known of the merchant")
      P.escape()

      P.step("open the merchant once, then plan with 5g")
      m.open()
      P.vendor.close()
      P.open("plan")
      P.wait(3)
      local pv = planView(P)
      P.type(pv.box.edit, "5g", { enter = true })
      P.wait(1)
      local got = merchantActions(P)
      local bolt, bars = got[BOLT], got[BAR]
      if not P.expect(bolt and bars, "Plan offers the bolt and the bars") then return end
      P.eq(got[STONE], nil, "not an item the AH pays less for")
      P.eq(got[TOKEN], nil, "not an item bought with a token")
      P.eq(got[REP], nil, "not an item needing a reputation the character lacks")
      P.eq(bolt.qty % 5, 0, "bolt comes in whole packs of 5")
      P.eq(bolt.cost, bolt.qty * 1000, "a unit costs a fifth of the pack's 50s")
      P.expect(bars.qty <= 10 and bars.qty % 5 == 0, "never more than the merchant's two packs", bars.qty)
      -- under 100g a merchant buy pays the trade cost scaled to the amount (AGB-720): at 5g the 4c scraps pay too
      local scraps = got[SCRAPS]
      if P.expect(scraps, "Plan offers the 4c scraps at 5g") then
        P.eq(scraps.qty, 100, "a hundred scraps, the most of one merchant item")
        P.eq(scraps.cost, 400, "4c each")
        P.eq(scraps.trade, A.Plan.Limits(50000).trade, "the trade cost is scaled to the 5g")
        P.expect(scraps.net >= A.Plan.Limits(50000).minProfit, "their net clears the scaled Min profit", scraps.net)
      end
      P.eq(plain(P, pv.chips.merchant:GetText()), "Merchant 3", "the Merchant chip counts them")

      P.step("its row names the merchant and the zone")
      local row = rowOf(P, pv.list, function(d) return d == bolt or d.action == bolt end)
      if P.expect(row, "the bolt action is a row of the list") then
        P.click(row)
        P.see("Buy from a merchant")
        local screen = P.text():gsub("%s+", " ")
        P.expect(screen:find(MERCHANT .. " (" .. ZONE .. ") sells it at " .. money(P, 1000) .. " each", 1, true),
          "the row's detail says who sells it, where and for how much")
        P.look("plan with a merchant action selected")
      end

      P.step("the Merchant chip hides and shows them")
      P.click(pv.chips.merchant)
      P.eq(next(merchantActions(P)), nil, "chip off: no Merchant action")
      P.click(pv.chips.merchant)
      P.expect(merchantActions(P)[BOLT], "chip on: back")
      P.eq(P.calls("BuyMerchantItem"), 0, "nothing is bought")

      P.step("the chip comes with the Vendor tool")
      P.game("the Vendor tool is turned off", function() A.Modules.Set("vendor", false) end)
      P.open("plan")
      P.wait(2)
      pv = planView(P)
      P.expect(not pv.chips.merchant:IsShown(), "no Merchant chip with Vendor off")
      P.eq(next(merchantActions(P)), nil, "and no Merchant action")
    end,
  },
  {
    name = "agb-702-vendor-to-ah",
    title = "A player lists every merchant item that resells on the AH, filters it and puts it on a shopping list",
    covers = { "agb-702-vendor-to-ah" },
    features = { "Goblinomics tools" },
    boot = { pro = true },
    run = function(P)
      local A = P.A
      local lists = {}
      P.game("Auctionator keeps shopping lists", function()
        local api = Auctionator.API.v1
        api.GetShoppingListItems = function(_, n) assert(lists[n], "List does not exist: " .. n); return { unpack(lists[n]) } end
        api.CreateShoppingList = function(_, n, items) lists[n] = { unpack(items) } end
        api.AlterShoppingListItem = function(_, n, old, new)
          for i, e in ipairs(lists[n]) do if e == old then lists[n][i] = new end end
        end
      end)
      local m = merchant(P)
      m.open()
      P.vendor.close()

      P.step("Goblinomics > Vendor > Vendor to AH")
      P.open("vendor")
      P.wait(3)
      local vd = P.view().pages.goldmaking.vd
      P.click(vd.chips.merchant)
      P.wait(1)
      local res = vd.merchantList
      local function ids()
        local out = {}
        for _, r in ipairs(res.rows) do out[#out + 1] = r.itemID end
        table.sort(out)
        return table.concat(out, ",")
      end
      P.expect(res.frame:IsVisible(), "the section shows")
      P.eq(ids(), table.concat({ SCRAPS, BOLT, BAR }, ","),
        "every recorded item that resells at a profit, and no losing, token or reputation item")
      local bolt
      for _, r in ipairs(res.rows) do if r.itemID == BOLT then bolt = r end end
      if not P.expect(bolt, "bolt has a row") then return end
      local inp = A.Plan.MarketInputs(P.db(), time(), { horizon = A.Plan.Horizon(P.db().settings) })
      local net = A.Market.AfterCut(inp.marketOf(BOLT).sell, nil, inp.cut) - inp.depositOf(BOLT)
      local row = rowOf(P, res.list, function(d) return d.itemID == BOLT end)
      if P.expect(row, "the bolt row is on screen") then
        P.see(C_Item.GetItemNameByID(BOLT))
        local tip = P.hover(row) or ""
        for _, want in ipairs({ MERCHANT .. " (" .. ZONE .. ")", money(P, 1000), money(P, net), "Profit per unit",
          string.format("(%+.0f%%)", (net - 1000) / 1000 * 100), "Worth buying", "Total profit", "a day" }) do
          P.expect(tip:find(want, 1, true), "the bolt row's tooltip shows " .. want, tip)
        end
        P.unhover()
      end
      P.eq(bolt.total, bolt.profit * bolt.qty, "total profit is the profit a unit times what is worth buying")
      P.expect(bolt.age ~= nil, "the price's age is filled in")
      P.look("vendor to AH")

      P.step("Min profit and Max price filter it")
      P.type(vd.minProfitBox.edit, "50c", { enter = true })
      P.wait(1)
      P.eq(ids(), table.concat({ BOLT, BAR }, ","), "Min profit 50c hides the scraps")
      P.type(vd.minProfitBox.edit, "", { enter = true })
      P.type(vd.maxPriceBox.edit, "50c", { enter = true })
      P.wait(1)
      P.eq(ids(), tostring(SCRAPS), "Max price 50c keeps only the 4c item")
      P.type(vd.maxPriceBox.edit, "", { enter = true })
      P.wait(1)

      P.step("Shift-click a row, then the list button")
      local LIST = "(AGB) Vendor to AH"
      row = rowOf(P, res.list, function(d) return d.itemID == BOLT end)
      P.shiftClick(row)
      P.eq(lists[LIST] and #lists[LIST], 1, "shift-click puts bolt on the list")
      P.ah(true)
      P.open("vendor")
      P.wait(2)
      P.click("To Auctionator List")
      local all = table.concat(lists[LIST] or {}, "\n")
      for _, id in ipairs({ BOLT, BAR, SCRAPS }) do
        P.expect(all:find(C_Item.GetItemNameByID(id), 1, true), "the list has " .. C_Item.GetItemNameByID(id), all)
      end
      P.eq(lists[LIST] and #lists[LIST], 3, "one entry each")
      P.ah(false)
    end,
  },
  {
    name = "agb-687-plan-bankroll",
    title = "A player with a few silver sees Plan's limits shrink to the amount and copper deals make the plan",
    covers = { "agb-687-plan-bankroll" },
    features = { "Goblinomics tools" },
    boot = { pro = true },
    run = function(P)
      local A = P.A
      local m = merchant(P)
      m.open()
      P.vendor.close()
      P.open("plan")
      P.wait(3)
      local pv = planView(P)
      P.click(pv.chips.stock) -- held stock would free gold on top of the amount
      local function limits(trade, minCost, minProfit, why)
        local lim = pv.result.limits
        P.eq(lim.trade, trade, why .. ": trade cost")
        P.eq(lim.minCost, minCost, why .. ": minimum cost")
        P.eq(lim.minProfit, minProfit, why .. ": default Min profit")
      end
      local function invest(text)
        P.type(pv.box.edit, text, { enter = true })
        P.wait(1)
      end
      local function says(amount, trade, minCost, minProfit, shown)
        local want = ("Scaled to %s: trade cost %s, min cost %s, default Min profit %s"):format(money(P, amount), money(P, trade),
          money(P, minCost), money(P, minProfit))
        P.expect(P.Ids.plain(pv.noteFull or ""):find(want, 1, true), "the summary names the limits in use", pv.noteFull)
        local tip = plain(P, P.hover(pv.help))
        for _, c in ipairs({ trade, minCost }) do
          P.expect(tip:find(money(P, c), 1, true), "the (?) names " .. money(P, c), tip)
        end
        P.unhover()
        P.eq(plain(P, pv.minBox.edit.placeholder:GetText()), shown, "the empty Min profit box shows the default")
      end

      P.step("5s: a 3c trade cost, 3c minimum cost and 5c Min profit, and the 4c scraps make the plan")
      invest("5s")
      limits(3, 3, 5, "5s")
      says(500, 3, 3, 5, "5c")
      local scraps = merchantActions(P)[SCRAPS]
      P.expect(scraps and scraps.cost <= 500, "a copper deal is in the plan", scraps and scraps.cost)
      P.look("plan for 5s")

      P.step("50s: 25c, 25c and 50c")
      invest("50s")
      limits(25, 25, 50, "50s")
      says(5000, 25, 25, 50, "50c")

      P.step("100g and up: as before, and the copper deal is left out")
      invest("100g")
      limits(5000, 5000, 10000, "100g")
      P.expect(not P.Ids.plain(pv.noteFull or ""):find("Scaled to", 1, true), "nothing about scaling", pv.noteFull)
      P.eq(merchantActions(P)[SCRAPS], nil, "4c scraps are noise at 100g")

      P.step("a typed Min profit stays as typed")
      P.type(pv.minBox.edit, "2s", { enter = true })
      invest("5s")
      P.eq(pv.result.inputs.minProfit, 200, "2s, not the 5c default")
      P.eq(plain(P, pv.minBox.edit:GetText()), "2s", "and the box keeps it")
      for _, a in pairs(pv.result.actions) do P.expect(a.net >= 200, "nothing under 2s is planned", a.net) end
    end,
  },
}
