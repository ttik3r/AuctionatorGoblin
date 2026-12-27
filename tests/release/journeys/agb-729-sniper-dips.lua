-- Which dips Sniper > Deals recommends (AGB-670 scan gap, AGB-683 flood minimum, AGB-684 thin items held low, the Min
-- listed per day default of 3): the player opens Deals on known Auctionator prices and reads which items are on the list.
local A_ID, B_ID, C_ID = 2771, 2772, 4306
local USUAL, DIP = 280000, 150000

local function plain(P, s) return P.Ids.plain(s or "") end

-- Auctionator's prices of one item: two weeks at USUAL and DIP today, `usual` units listed a day. o: listed (today's
-- units), yesterday (yesterday's low), unscanned (no scan yesterday: the day before it was the last).
local function prices(P, id, usual, o)
  o = o or {}
  local D, key = P.PG.data, tostring(id)
  local today, h = D.today(), {}
  for ago = 14, 0, -1 do
    if not (o.unscanned and ago == 1) then
      local low = ago == 0 and DIP or ago == 1 and o.yesterday or USUAL
      h[#h + 1] = { rawDay = today - ago, minSeen = low, maxSeen = low, available = ago == 0 and o.listed or usual }
    end
  end
  D.hist[key], D.cur[key] = h, DIP
  Auctionator.Database.db[key] = { m = DIP }
  P.db().candles[key] = nil
end

-- Auctionator holds these items only; the player opens Sniper > Deals after its scan. Returns the page.
local function openDeals(P, items)
  P.game("the player keeps to buying", function()
    for _, m in ipairs({ "disenchant", "vendor", "crafts" }) do P.A.Modules.Set(m, false) end
  end)
  P.emptyMarket()
  P.game("Auctionator scans these prices", function()
    for _, it in ipairs(items) do prices(P, it[1], it[2], it[3]) end
    P.A.History.Bump()
    for _, cb in ipairs(P.PG.data.dbCallbacks) do cb() end
  end)
  P.wait(65)
  P.open("snipe")
  local dp = P.view().pages.goldmaking
  P.click(dp.picksChip)
  -- a thin item's trust can be Low, which Deals hides until asked
  if (dp.hiddenDeals or 0) > 0 then P.click(dp.riskyButton) end
  return dp
end

local function listed(P, dp, id)
  for _, c in ipairs(P.all({ kind = "Button", within = dp.plist.frame })) do
    if c.f.data and c.f.data.itemID == id then
      P.see(C_Item.GetItemNameByID(id), "the deal's row names its item")
      return true
    end
  end
  return false
end

return {
  {
    name = "agb-670-scan-gap",
    title = "A Sniper player back after a day without a scan sees only dips of items scanned the day before",
    covers = { "agb-670-scan-gap" },
    features = { "Goblinomics tools" },
    boot = { pro = true },
    run = function(P)
      P.step("two items are cheap today; one of them was not scanned yesterday")
      local dp = openDeals(P, { { A_ID, 40, { unscanned = true } }, { B_ID, 40 } })
      P.expect(listed(P, dp, B_ID), "the item scanned yesterday is a dip")
      P.expect(not listed(P, dp, A_ID), "the item with no scan yesterday is not listed as a fresh dip")

      P.step("with only the unscanned one, Deals says why it lists nothing")
      P.game("the other item leaves the market", function()
        local key = tostring(B_ID)
        P.PG.data.hist[key], P.PG.data.cur[key], Auctionator.Database.db[key] = nil, nil, nil
        P.A.History.Bump()
        P.A.SniperPicks.ResetCache()
        P.A.Data.Changed()
      end)
      P.wait(65)
      P.expect(not listed(P, dp, A_ID), "it is still not listed")
      P.see("1 cheap today, but the day before was not scanned", "the empty list counts it as cheap after a day without a scan")
    end,
  },
  {
    name = "agb-683-flood-minimum",
    title = "A Sniper player keeps the dip of a thin item with a few more listed, and not one with a wave of new listings",
    covers = { "sniper-flood-min" },
    features = { "Goblinomics tools" },
    boot = { pro = true },
    run = function(P)
      P.step("usually 4 a day and 7 today; usually 10 a day and 16 today")
      local dp = openDeals(P, { { A_ID, 4, { listed = 7 } }, { B_ID, 10, { listed = 16 } } })
      P.expect(listed(P, dp, A_ID), "3 more than usual is no flood: the thin item is recommended")
      P.expect(not listed(P, dp, B_ID), "6 more and over 1.5 times the usual is a flood: left out")
    end,
  },
  {
    name = "agb-684-held-thin",
    title = "A Sniper player keeps the dip of a thin item that was already cheap yesterday",
    covers = { "sniper-held-thin" },
    features = { "Goblinomics tools" },
    boot = { pro = true },
    run = function(P)
      P.step("both were as cheap yesterday; one lists 10 a day, one 30")
      local dp = openDeals(P, { { A_ID, 10, { yesterday = DIP } }, { B_ID, 30, { yesterday = DIP } } })
      P.expect(listed(P, dp, A_ID), "the thin item is still a deal")
      P.expect(not listed(P, dp, B_ID), "on an item listed 25 or more a day the held low is the new price")
    end,
  },
  {
    name = "agb-678-min-listed",
    title = "A Sniper player reads deals on items listed 3 a day, then raises Min listed per day to 5 in Settings",
    covers = { "sniper-min-listed" },
    features = { "Goblinomics tools" },
    boot = { pro = true },
    run = function(P)
      P.step("items listed 6, 3 and 2 a day are equally cheap")
      local dp = openDeals(P, { { A_ID, 6 }, { B_ID, 3 }, { C_ID, 2 } })
      P.expect(listed(P, dp, A_ID), "6 a day is recommended")
      P.expect(listed(P, dp, B_ID), "3 a day is recommended without touching a setting")
      P.expect(not listed(P, dp, C_ID), "2 a day is not")

      P.step("Settings > Prices and deals > Deals and the Sniper > Min listed per day: 5")
      P.open("settings")
      if not P.settingsCard("market", "sniper") then return end
      local rec = P.view().pages.settings.keys.sniperMinVolume
      if not P.expect(rec and rec.control, "the card has the Min listed per day choice") then return end
      P.settingsReach(rec.control)
      P.eq(plain(P, P.Ids.text(rec.control)), "3", "the choice reads 3")
      P.choose(rec.control, "5")
      P.wait(65)
      P.open("snipe")
      P.expect(listed(P, dp, A_ID), "6 a day stays")
      P.expect(not listed(P, dp, B_ID), "3 a day is left out again")
    end,
  },
}
