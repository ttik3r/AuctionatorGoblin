-- AGB-719: every scanned item's tally (Recorder/ScanDiff), the demand read from it (Ledger/DealMath) and the price
-- wall of a search you made (Recorder/PriceLevels). Loaded by tests/run.lua: dofile(...)(A, eq, fresh, NOW).
return function(A, eq, fresh, NOW)
  local SD, PL, DM, U, H = A.ScanDiff, A.PriceLevels, A.DealMath, A.Util, A.History
  local HOUR = 3600
  local saved = { time, U.AH, SD.after, SD.BATCH, C_AuctionHouse, H.History }
  local clock, ah = NOW, "faction"
  time = function() return clock end
  U.AH = function() return ah end
  SD.after = function(fn) fn() end
  local function near(got, want, label, tol)
    eq(got ~= nil and math.abs(got - want) <= (tol or 1e-6), true, label .. " (got " .. tostring(got) .. ", want " .. tostring(want) .. ")")
  end
  local db
  local function reset()
    fresh(); db = A.DB.Get()
    db.settings.watchGroups = { { id = "ungrouped", name = "Ungrouped", items = { "100" } } }
    clock, ah = NOW, "faction"
    SD.state.running, SD.state.pending, SD.state.lastAt = false, nil, {}
  end
  -- an incremental scan of { [itemID] = units }, padded to 10 rows so the scans look whole to each other; prices:
  -- { [itemID] = lowest price }, 50 for the rest
  local function scan(units, prices)
    local data = {}
    for id, q in pairs(units) do
      data[#data + 1] = { itemKey = { itemID = id }, totalQuantity = q, minPrice = prices and prices[id] or 50 }
    end
    for i = #data + 1, 10 do data[i] = { itemKey = { itemID = 5000 + i }, totalQuantity = 1, minPrice = 1 } end
    SD.Run({ family = "incremental", data = data, n = #data })
  end
  local function tally(id) return db.scanAll[SD.House("faction")][id] end

  -- ## the curve
  near(SD.PerDay(100, 24, 24, 1e6, 12), 0.35 * 100 ^ 1.3 * (12.4 / 25) ^ 0.8, "hourly scans: the curve on the drops a day")
  eq(SD.PerDay(100, 24, 2, 1e6, 1) > SD.PerDay(100, 24, 24, 1e6, 12), true, "the same drops seen in fewer scans mean more sales")
  eq(SD.PerDay(0, 24, 24, 1e6, 12), 0, "no drops: no sales")
  eq(SD.PerDay(1e6, 24, 24, 10, 12), 10 * SD.MAX_TURNS, "never more than MAX_TURNS times the units listed")
  eq(SD.PerDay(10, 24, 24, 50, 0) < SD.PerDay(10, 24, 24, 50, 12) / 5, true, "drops while the lowest price never rises are expiries (AGB-721)")

  -- ## an item nobody tracks gets a speed from its tally, the same one its ring would give
  reset()
  local sold = { 1000, 900, 850, 950, 700, 650, 600, 640 }
  local lows = { 50, 55, 55, 40, 60, 61, 58, 70 }
  for i, q in ipairs(sold) do clock = NOW + i * 2 * HOUR; scan({ [100] = q, [777] = q, [779] = q }, { [100] = lows[i], [777] = lows[i] }) end
  eq(db.scanDiff[SD.House("faction")][777], nil, "the untracked item has no ring")
  local a, b = SD.Get(100, { db = db, ah = "faction" }), SD.Get(777, { db = db, ah = "faction" })
  eq(b and b.pairs, 7, "but every pair of its scans counts")
  near(b.sales, a.sales, "and it sells as fast as the tracked one", a.sales * 1e-3)
  eq(b.sales > 0, true, "that is some a day")
  eq(b.rises, 4, "its lowest price rose four times")
  local still = SD.Get(779, { db = db, ah = "faction" })
  eq(still.rises, 0, "an item whose lowest price never moved")
  eq(still.dropped == b.dropped and still.sales < b.sales / 3, true, "with the same drops: they mostly ran out (AGB-721)")
  eq(b.listed, 640, "the newest scan's units")
  eq(SD.Get(778, { db = db, ah = "faction" }), nil, "an item no scan had: no speed")

  -- ## own units, whole scans, bounds
  db.purchases[#db.purchases + 1] = { t = clock + 60, itemID = 777, qty = 40, price = 1 }
  local before = SD.TallySpeed(tally(777)).dropped
  clock = clock + HOUR
  scan({ [100] = 600, [777] = 590 }, { [777] = 90 })
  near(SD.TallySpeed(tally(777)).dropped - before, 10, "the 40 you bought are no sale of the market")
  eq(SD.TallySpeed(tally(777)).rises, 4, "and the price you raised is none either")
  clock = clock + HOUR
  scan({ [100] = 600 })
  eq(SD.TallySpeed(tally(777)).listed, 0, "missing from a whole scan: sold out")
  eq(SD.TallySpeed(tally(777)).rises, 5, "which a sale does")
  local gone = tally(777)
  clock = clock + HOUR
  scan({ [100] = 600 })
  eq(tally(777), gone, "still missing: the tally stays as it was")
  local str
  for i = 0, 200 do str = SD.AddTally(str, NOW + i * HOUR, i % 2 == 0 and 100 or 90, i % 2 == 0 and 123456 or 234567) end
  local s = SD.TallySpeed(str)
  eq(s.pairs, SD.RING, "a tally counts at most RING pairs")
  near(s.hours, SD.RING, "and their hours", 0.1)
  near(s.dropped / s.hours, 5, "the pace survives the fading", 0.5)
  near(s.rises / s.pairs, 0.5, "and so do the price rises", 0.05)
  eq(#str < 60, true, "one short string an item: " .. str)
  eq(SD.AddTally("junk", NOW, 5, 50), SD.AddTally(nil, NOW, 5, 50), "a damaged tally starts over")
  -- a tally of 0.2.0 has no lowest price and no rises: it keeps its pairs and reads as a usual item
  local old = SD.TallySpeed(NOW .. ",90,20,40,2000,100")
  eq(old.pairs == 20 and old.dropped == 100 and old.listed == 90, true, "a tally of 0.2.0 still reads")
  near(old.rises, 20 * SD.RISES, "with the usual share of rises")
  local grown = SD.TallySpeed(SD.AddTally(NOW .. ",90,20,40,2000,100", NOW + HOUR, 80, 60))
  eq(grown.pairs == 21 and grown.dropped == 110, true, "and goes on")
  near(grown.rises, old.rises, "its first new scan has no price to compare with", 1e-3)
  str = SD.AddTally(SD.AddTally(nil, NOW, 100, 50), NOW + 24 * HOUR, 60, 50)
  eq(SD.TallySpeed(str).pairs, 1, "a scan a day pairs up")
  str = SD.AddTally(SD.AddTally(nil, NOW, 100, 50), NOW + 30 * HOUR, 60, 50)
  eq(SD.TallySpeed(str).pairs, 0, "30 h apart is no pair")
  SD.Prune(db, clock + (SD.KEEP_DAYS + 1) * 86400)
  eq(next(db.scanAll), nil, "prune drops tallies with no scan in KEEP_DAYS")

  -- ## big scans store their tallies over several frames
  reset()
  local queue = {}
  SD.after, SD.BATCH = function(fn) queue[#queue + 1] = fn end, 4
  scan({ [100] = 10, [777] = 20 })
  while #queue > 0 do table.remove(queue, 1)() end
  eq(tally(777) ~= nil and tally(100) ~= nil and tally(5010) ~= nil, true, "every item is stored")
  eq(SD.state.running, false, "and the pass ends")
  SD.after, SD.BATCH = function(fn) fn() end, saved[4]

  -- ## DealMath's demand
  reset()
  for i, q in ipairs(sold) do clock = NOW + i * 2 * HOUR; scan({ [777] = q }) end
  H.History = function(key)
    local out, today = {}, A.Market.DayOf(clock, A.Market.Day0())
    if key ~= "777" and key ~= "888" then return out end
    for k = 6, 0, -1 do
      out[#out + 1] = { day = today - k, t = A.Market.DayStart(today - k), low = 100, high = 100, available = 50 + 10 * (k % 2) }
    end
    return out
  end
  local q = DM.Quality("777", clock)
  near(DM.Demand(q), SD.Get(777, { db = db, ah = "faction" }).sales, "with enough scans: the scans' sales a day")
  near(DM.Demand(q, 1e6), 1e6, "your own faster pace still wins")
  local old = DM.Quality("888", clock)
  eq(old.sales, nil, "an item the scans never had")
  near(DM.Demand(old), old.demand * DM.MARKET_SHARE, "falls back to the drops between days")
  eq(DM.Quality("gr:777:4", clock).sales, nil, "a version doesn't take the whole item's sales")
  A.Modules.Set("scanspeed", false)
  clock = clock + 120
  eq(DM.Quality("777", clock).sales, nil, "module off: the drops between days")
  A.Modules.Set("scanspeed", true)

  -- ## levels and walls
  local levels = PL.Group({ { unit = 300, qty = 5 }, { unit = 100, qty = 3 }, { unit = 101, qty = 4 }, { unit = 200, qty = 500 } })
  eq(#levels, 3, "prices within a percent are one level")
  eq(levels[1].unit .. "x" .. levels[1].qty, "100x7", "at its cheapest price")
  local w = PL.Find(levels, 200)
  eq(w and w.unit, 200, "the first level with half a day of sales is the wall")
  eq(w and w.ahead, 7, "the units cheaper than it"); near(w and w.days, 2.5, "the days of sales it holds")
  eq(PL.Find(levels, 5000), nil, "a fast seller eats through it: no wall")
  eq(PL.Find(levels, nil), nil, "unknown sales: no wall"); eq(PL.Find(levels, 0), nil, "no sales: no wall")
  eq(PL.Find({ { unit = 100, qty = 3 } }, 0.1), nil, "three units are no wall")

  -- ## a search you made fills them
  local rows = { { unitPrice = 90, quantity = 2, numOwnerItems = 0 }, { unitPrice = 95, quantity = 5000, numOwnerItems = 5000 },
    { unitPrice = 100, quantity = 5000, numOwnerItems = 1000 } }
  C_AuctionHouse = { GetNumCommoditySearchResults = function() return #rows end,
    GetCommoditySearchResultInfo = function(_, i) return rows[i] end }
  eq(PL.Wall(777), nil, "no search yet: no wall")
  A.Events.Dispatch("COMMODITY_SEARCH_RESULTS_UPDATED", 777)
  w = PL.Wall(777)
  eq(w and w.unit, 100, "the wall of the search"); eq(w and w.qty, 4000, "without your own units")
  eq(w and w.t, clock, "with the time it was seen")
  eq(PL.Wall(777, "blackwater"), nil, "not at the other AH")
  clock = clock + PL.FRESH + 1
  eq(PL.Wall(777), nil, "an hour later it is too old")
  ah = nil
  A.Events.Dispatch("COMMODITY_SEARCH_RESULTS_UPDATED", 777)
  ah = "faction"
  eq(PL.Wall(777), nil, "no AH open: nothing is read")
  C_AuctionHouse = { GetNumCommoditySearchResults = function() error("boom") end }
  eq(pcall(A.Events.Dispatch, "COMMODITY_SEARCH_RESULTS_UPDATED", 777), true, "a client error is no error of ours")

  time, U.AH, SD.after, SD.BATCH, C_AuctionHouse, H.History = saved[1], saved[2], saved[3], saved[4], saved[5], saved[6]
  fresh()
end
