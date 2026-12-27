-- Tests for AGB-706: the price to list at and the time it takes to sell there (Ledger/ListPrice.lua).
-- Loaded by tests/run.lua: dofile(...)(A, eq, fresh, NOW).
return function(A, eq, fresh, NOW)
  local LP, DM, PL, SC, IS = A.ListPrice, A.DealMath, A.PriceLevels, A.SellChance, A.ItemStats
  local saved = { DM.Quality, PL.Get, SC.Chance, IS.Hint }
  local q, book, hint
  fresh()
  DM.Quality = function() return q end
  PL.Get = function() return book end
  SC.Chance = function() return nil end
  IS.Hint = function() return hint end
  -- usual 1000, sells at 950, 240 a day (10 an hour), 400 listed, 990 the lowest today
  local function market(o)
    q = { ok = true, age = 0, price = 1000, safe = 950, current = 990, sales = 240, listed = 400 }
    for k, v in pairs(o or {}) do q[k] = v end
    if q.safe == 0 then q.safe = nil end
    if q.sales == -1 then q.sales = nil end
    book, hint = nil, nil
  end
  local function levels(...)
    local l = {}
    for i, r in ipairs({ ... }) do l[i] = { unit = r[1], qty = r[2] } end
    book = { t = NOW, levels = l }
  end
  local function read(price, qty, o)
    local a = { itemID = 777, key = "777", price = price, qty = qty or 20, ah = "faction", now = NOW }
    for k, v in pairs(o or {}) do a[k] = v end
    return LP.Read(a)
  end
  local function near(got, want, label)
    eq(got ~= nil and math.abs(got - want) < 1e-6, true, label .. " (got " .. tostring(got) .. ", want " .. tostring(want) .. ")")
  end

  -- ## hours: the units before you, yours, and a share of the rest
  near(LP.Hours(20, 0, 400, 240), 4, "20 of yours and 20 of the 400 others at 10 an hour")
  near(LP.Hours(20, 100, 300, 240), 13.5, "100 cheaper ones sell first")
  near(LP.Hours(0, 0, 0, 24), 1, "no quantity counts as one unit")
  eq(LP.Hours(20, 0, 400, nil), nil, "sales unknown: no time"); eq(LP.Hours(20, 0, 400, 0), nil, "no sales: no time")

  -- ## never sold by you, market data only
  market()
  local r = read()
  eq(r.list, 950, "no listings seen: the price it resells for"); eq(r.source, "market", "from the market")
  near(r.hours, 4, "and its time"); eq(r.yours, nil, "no price typed: no time for it")
  market({ current = 900 })
  eq(read().list, 899, "no listings seen, today's lowest under that price: 1c under it")

  -- ## the listings
  market(); levels({ 800, 5 }, { 990, 395 })
  r = read()
  eq(r.list, 950, "five cheap units do not pull the price down"); eq(r.wall, nil, "they are no wall")
  near(r.hours, (5 + 20 + 0.05 * 395) / 10, "but they sell before you")
  levels({ 800, 5 }, { 900, 200 }, { 990, 195 })
  r = read()
  eq(r.list, 899, "a wall: 1c under it"); eq(r.wall and r.wall.qty, 200, "the wall's units")
  levels({ 990, 9000 })
  eq(read().list, 950, "a wall over the price changes nothing")
  levels({ 800, 5 }, { 900, 10 }); book.last = 900
  eq(read().list, 900, "listings cut short: never over the dearest one read")
  levels()
  r = read(); eq(r.list, 950, "nothing listed: the price it resells for")

  -- ## the price you are about to post
  market(); levels({ 800, 5 }, { 960, 100 }, { 990, 295 })
  r = read(950); eq(r.price, 950, "your price"); near(r.yours, r.hours, "at the list price: the same time")
  r = read(700); eq(r.ahead, 0, "under all of them: nothing before you"); near(r.yours, 4, "so it sells first")
  r = read(990); eq(r.ahead, 105, "the cheaper units"); near(r.yours, (105 + 20 + 0.05 * 295) / 10, "sell before you")
  eq(r.over, false, "990 is under the usual price")
  r = read(1001); eq(r.over, true, "over the usual price"); eq(r.yours, nil, "no time: nobody pays it as a rule")
  market()
  near(read(900).yours, 4, "no listings seen, under the list price: before the others")
  eq(read(970).yours, nil, "no listings seen, over the list price: unknown")
  eq(read(0).yours, nil, "an empty price box: no time")

  -- ## the sales figure
  market({ sales = -1 }); levels({ 940, 30 }, { 990, 300 })
  r = read(960)
  eq(r.list, 939, "sales unknown: 1c under the cheapest"); eq(r.hours, nil, "and no time"); eq(r.yours, nil, "nor for yours")
  eq(r.perDay, nil, "unknown stays unknown")
  market({ sales = 0 }); r = read()
  eq(r.perDay, 0, "none sold between scans"); eq(r.hours, nil, "no time then")

  -- ## no market price to trust: your own sales
  market({ safe = 0 }); hint = { n = 2, price = 700 }
  eq(read(), nil, "two sales are no price")
  hint = { n = 3, price = 700 }
  r = read(); eq(r.list, 700, "three are"); eq(r.source, "yours", "from your sales"); eq(r.n, 3, "how many")
  q, hint = nil, nil
  eq(read(500), nil, "neither: no price")

  -- ## the vendor
  market()
  eq(read(nil, 20, { vendor = 902 }).vendor, nil, "950 less the cut is 903: over a vendor's 902")
  eq(read(nil, 20, { vendor = 904 }).vendor, 904, "a vendor pays more")

  -- ## gear's own version has no listings by item id
  market(); levels({ 100, 9000 })
  eq(read(nil, 1, { key = "gr:777:5" }).list, 950, "a version does not take the item id's listings")

  DM.Quality, PL.Get, SC.Chance, IS.Hint = saved[1], saved[2], saved[3], saved[4]
  fresh()
end
