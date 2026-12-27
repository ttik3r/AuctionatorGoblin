-- Tests for AGB-727: the Flip helper (Ledger/Flip.lua), Mass buy's owner, book and Revise, the Sniper's small-profit
-- deals and the hourly lows (Recorder/PriceHours.lua). Loaded by tests/run.lua: dofile(...)(A, eq, fresh, NOW).
return function(A, eq, fresh, NOW)
  local F, MB, PH = A.Flip, A.MassBuy, A.PriceHours

  -- ## The plan (pure) ----------------------------------------------------------------------------------
  -- usual 4400, safe 4300, 5% cut, 70% share: max = min(3080, 4085 / 1.1 = 3713) = 3080
  local function market(o)
    local m = { itemID = 1, usual = 4400, list = 4300, cut = 0.05, pct = 0.7, perDay = 900 }
    for k, v in pairs(o or {}) do m[k] = v end
    return m
  end
  local function rows(...)
    local out = {}
    for i, r in ipairs({ ... }) do out[i] = { unit = r[1], qty = r[2], buyout = r[1] * r[2] } end
    return out
  end
  local NONE = {}
  local function choose(m, l, o)
    o = o or {}
    if o.commodity == nil then o.commodity = true end
    o.cap = o.cap or 900
    return F.Choose(m, l, o)
  end
  eq(F.MaxPrice(market(), 4300), 3080, "max: the buy share of the usual price")
  eq(F.MaxPrice(market(), 3000), 2590, "max: a low list price leaves a tenth after the cut")
  local p = choose(market(), rows({ 2600, 40 }, { 2700, 55 }, { 2900, 30 }, { 3300, 48 }))
  eq(p.qty, 125, "plan: every unit under the max"); eq(p.cost, 40 * 2600 + 55 * 2700 + 30 * 2900, "plan: what they cost")
  eq(p.top, 2900, "plan: the dearest unit taken"); eq(p.list, 4300, "plan: no wall, the safe price")
  eq(p.profit, 125 * 4085 - p.cost, "plan: the profit after the cut"); eq(p.ahead, 48, "plan: what stands before you")
  eq(p.verdict, "buy", "plan: buy")
  p = choose(market(), rows({ 2600, 40 }, { 4200, 1400 }))
  eq(p.list, 4199, "wall: 1c under it"); eq(p.wall and p.wall.qty, 1400, "wall: its units"); eq(p.qty, 40, "wall: still buys under the max")
  p = choose(market(), rows({ 2600, 40 }, { 2700, 1400 }), { cap = 500 })
  eq(p.qty, 0, "wall under the max you cannot buy out: no profit, no buy")
  eq(p.why, "margin", "that wall: says why"); eq(p.max, F.MaxPrice(market(), p.list), "that wall: the max price follows the list price it leaves")
  p = choose(market({ perDay = 60 }), rows({ 2600, 10 }, { 2700, 40 }), { cap = 60 })
  eq(p.qty, 50, "a level you can buy out whole is no wall"); eq(p.list, 4300, "bought out: the full list price")
  p = choose(market(), rows({ 2600, 400 }), { cap = 30 })
  eq(p.qty, 30, "cap: a day of sales at most")
  p = choose(market(), rows({ 2600, 400 }), { cap = 30, budget = 26000 })
  eq(p.qty, 10, "budget: what the gold pays for")
  p = choose(market({ perDay = false }), rows({ 2600, 1 }, { 4000, 1 }), { cap = 1 })
  eq(p.list, 3999, "sales unknown: under the cheapest one left"); eq(p.hours, nil, "sales unknown: no time to sell")
  p = choose(market(), rows({ 2600, 10 }, { 2650, 10 }), { truncated = true })
  eq(p.qty, 0, "a search cut short: never above the last price it showed")
  p = choose(market(), rows({ 3300, 40 }, { 4200, 5 }))
  eq(p.qty, 0, "over the max: nothing"); eq(p.verdict, "wait", "over the max by under a third: wait")
  p = choose(market(), rows({ 4200, 40 })); eq(p.verdict, "skip", "far over the max: skip"); eq(p.why, "dear", "skip: says why")
  p = choose(market(), rows()); eq(p.why, "none", "nothing listed: skip")
  p = choose(market({ list = NONE.x }), rows({ 2600, 5 })); eq(p.verdict, "buy", "a missing override keeps the list price")
  local noList = market(); noList.list = nil
  p = choose(noList, rows({ 2600, 5 })); eq(p.verdict, "skip", "no safe price: skip")
  p = choose(market(), rows({ 2600, 5 }), { cap = 0 }); eq(p.why, "held", "you hold a day of sales already: skip")
  p = choose(market({ perDay = 0 }), rows({ 2600, 5 })); eq(p.qty, 0, "never sells: no buy"); eq(p.why, "idle", "never sells: says why")
  p = choose(market(), rows({ 2600, 5 }), { budget = 100 }); eq(p.why, "gold", "no gold for one: skip")
  -- gear: whole listings only
  p = choose(market({ perDay = 60 }), rows({ 2600, 20 }, { 2700, 3 }), { commodity = false, cap = 15 })
  eq(p.qty, 3, "gear: a listing over the cap is passed over"); eq(p.cost, 8100, "gear: its buyout")

  -- ## Hourly lows ------------------------------------------------------------------------------------
  fresh()
  local db, P0 = A.DB.Get(), A.SniperPicks
  local H = 3600
  local t0 = math.floor(NOW / H) * H
  PH.Add(db, "h", { [7] = { q = 5, p = 100 } }, { [7] = true }, t0 - 3 * H)
  PH.Add(db, "h", { [7] = { q = 5, p = 90 } }, { [7] = true }, t0 - 3 * H + 60)
  PH.Add(db, "h", { [7] = { q = 5, p = 95 } }, { [7] = true }, t0 - 3 * H + 120)
  PH.Add(db, "h", { [7] = { q = 5, p = 120 }, [8] = { q = 1, p = 5 } }, { [7] = true }, t0)
  local s = PH.Read(db.priceHours.h[7], t0)
  eq(#s, 24, "hours: one cell each of the last 24"); eq(s[24], 120, "hours: now last"); eq(s[21], 90, "hours: an hour keeps its lowest")
  eq(s[22], false, "hours: no scan, no price"); eq(db.priceHours.h[8], nil, "hours: only the items asked for")
  PH.Add(db, "h", { [7] = { q = 5, p = 50 } }, { [7] = true }, t0 + 30 * H)
  s = PH.Read(db.priceHours.h[7], t0 + 30 * H)
  eq(s[24], 50, "hours: a day later only the new one"); eq(s[1], false, "hours: the old ones are gone")
  PH.Prune(db, t0 + 60 * H); eq(next(db.priceHours), nil, "hours: dropped a day after the last scan")
  local agg, ids = {}, {}
  for i = 1, PH.MAX_ITEMS + 5 do agg[i] = { q = 1, p = i }; ids[i] = true end
  PH.Add(db, "h", agg, ids, t0)
  local n = 0
  for _ in pairs(db.priceHours.h) do n = n + 1 end
  eq(n <= PH.MAX_ITEMS, true, "hours: capped")
  -- a full house: tracked items and deals take the place of the small deals
  local WI = P0.WalkIDs
  P0.WalkIDs = function() return { [9001] = true }, { [1] = true } end
  PH.AddScan(db, "h", { [9001] = { q = 1, p = 77 }, [9002] = { q = 1, p = 88 } }, { [9002] = true }, t0)
  P0.WalkIDs = WI
  eq(db.priceHours.h[9001] ~= nil, true, "hours: a deal gets in when full"); eq(db.priceHours.h[9002] ~= nil, true, "hours: a tracked item too")
  n = 0; for _ in pairs(db.priceHours.h) do n = n + 1 end
  eq(n, PH.MAX_ITEMS, "hours: still capped")
  eq(PH.Read("garbage", t0)[24], false, "hours: a damaged entry reads as no data")

  -- ## The run: check, buy, confirm, with the AH mocked ------------------------------------------------------
  local names = { "C_AuctionHouse", "Enum", "C_Container", "C_Item", "GetMoney", "time", "GetTime", "NUM_BAG_SLOTS" }
  local saved = {}
  for _, k in ipairs(names) do saved[k] = rawget(_G, k) end
  local clock = NOW
  time = function() return clock end
  GetTime = function() return clock end
  GetMoney = function() return 10000000 end
  local calls, book = {}, {}
  local function count(prefix) local c = 0; for _, x in ipairs(calls) do if x:find(prefix, 1, true) == 1 then c = c + 1 end end; return c end
  C_AuctionHouse = {
    MakeItemKey = function(id) return { itemID = id } end,
    SendSearchQuery = function(key) calls[#calls + 1] = "search:" .. key.itemID end,
    IsThrottledMessageSystemReady = function() return true end,
    GetNumCommoditySearchResults = function(id) return #(book[id] or {}) end,
    GetCommoditySearchResultInfo = function(id, i) return book[id][i] end,
    HasFullCommoditySearchResults = function() return true end,
    StartCommoditiesPurchase = function(id, q) calls[#calls + 1] = "startc:" .. id .. ":" .. q end,
    ConfirmCommoditiesPurchase = function(id, q) calls[#calls + 1] = "confirmc:" .. id .. ":" .. q end,
    CancelCommoditiesPurchase = function() calls[#calls + 1] = "cancelc" end,
  }
  Enum = { AuctionHouseSortOrder = { Price = 4 } }
  NUM_BAG_SLOTS = 1
  C_Container = { GetContainerNumFreeSlots = function() return 16, 0 end, GetContainerNumSlots = function() return 16 end,
    GetContainerItemInfo = function() return nil end }
  C_Item = { GetItemMaxStackSizeByID = function() return 200 end }
  local DM, P = A.DealMath, A.SniperPicks
  local real = { q = DM.Quality, d = DM.SalesPerDay, held = P.Held, shown = P.Shown, small = P.Small, trust = P.Trust }
  local quality = {}
  DM.Quality = function(key) return quality[tonumber(key)] or { ok = false, reason = "noPrice" } end
  DM.SalesPerDay = function(id) return quality[id] and quality[id].perDay end
  P.Held = function() return 0 end
  P.Trust = function() return nil end
  local shown, small = {}, {}
  P.Shown = function() return shown, {}, 0 end
  P.Small = function() return small end
  local function item(id, o)
    local q = { ok = true, price = 4400, safe = 4300, current = 2600, age = 0, gap = 0, volume = 200, perDay = 900 }
    for k, v in pairs(o or {}) do q[k] = v end
    quality[id] = q
    return { itemID = id, key = tostring(id), current = q.current, value = q.price, safe = q.safe, volume = q.volume,
      profit = A.Market.AfterCut(q.safe, nil, 0.05) - q.current }
  end
  local function open()
    A.Events.Dispatch("AUCTION_HOUSE_CLOSED")
    A.Events.Dispatch("COMMODITY_PURCHASE_FAILED")
    fresh(); MB.Clear(); F.Clear(); calls, book = {}, {}
    A.Events.Dispatch("AUCTION_HOUSE_SHOW")
  end
  local function answer(id) A.Events.Dispatch("COMMODITY_SEARCH_RESULTS_UPDATED", id) end
  local function list(...)
    local out = {}
    for i, r in ipairs({ ... }) do out[i] = { unitPrice = r[1], quantity = r[2], numOwnerItems = 0, auctionID = i } end
    return out
  end

  open()
  shown = { item(100) }
  small = { item(200, { price = 440, safe = 430, current = 260 }), item(201, { price = 20, safe = 19, current = 13, volume = 4 }) }
  local g = F.Groups()
  eq(#g.check, 2, "deals: a cheap item sold by the hundred is one, a few coppers is not")
  eq(g.check[1].itemID, 100, "deals: the most profit first")
  item(203, { sales = 0 }); quality[203].perDay = nil
  eq(F.View(203).why, "idle", "an item none of which ever sold is no deal")
  local v = F.View(100)
  eq(v.kind, "check", "before a check: worth checking"); eq(v.plan, nil, "before a check: no totals")
  eq(v.each, 4085 - 2600, "before a check: the profit on one"); eq(F.Step(100), "check", "the button checks the price")
  book[100] = list({ 2600, 40 }, { 2700, 55 }, { 5000, 10 })
  eq(F.Press(100), true, "check: starts"); eq(count("search:"), 1, "check: one press, one search")
  eq(F.Step(100), "busy", "check: waiting"); eq(MB.Status().owner, "flip", "the run says whose it is")
  answer(100)
  v = F.View(100)
  eq(v.kind, "buy", "checked: buy"); eq(v.plan.qty, 95, "checked: how many"); eq(MB.Status().target, 95, "the run takes the plan's quantity")
  eq(#MB.Status().book, 3, "the run keeps the whole book"); eq(count("startc:"), 0, "checking bought nothing")
  local step, info = F.Step(100)
  eq(step, "buy", "the button buys"); eq(info and info.qty, 95, "the plan's quantity")
  clock = clock + 5; eq(count("startc:"), 0, "time buys nothing")
  F.Press(100); eq(calls[#calls], "startc:100:95", "buy: one press asks for the quote"); eq(count("confirmc:"), 0, "the quote pays nothing")
  A.Events.Dispatch("COMMODITY_PRICE_UPDATED", 2658, 252500)
  eq(F.Step(100), "confirm", "the button confirms")
  F.Press(100); eq(calls[#calls], "confirmc:100:95", "confirm: one press pays")
  A.Events.Dispatch("COMMODITY_PURCHASE_SUCCEEDED")
  v = F.View(100)
  eq(v.done and v.done.qty, 95, "bought: how many"); eq(v.done and v.done.spent, 252500, "bought: for how much")
  local nextID
  step, nextID = F.Step(100)
  eq(step, "next", "bought: on to the next deal"); eq(nextID, 200, "the next deal not checked yet")

  -- nothing to buy: the run ends, the verdict stays
  open()
  shown, small = { item(100), item(101, { current = 2700 }) }, {}
  book[100] = list({ 3300, 40 })
  F.Press(100); answer(100)
  eq(F.View(100).kind, "wait", "over the max: wait"); eq(MB.Status().active, false, "nothing to buy ends the run")
  eq(#F.Groups().wait, 1, "a checked deal moves to its group"); eq(#F.Groups().check, 1, "and leaves the deals")
  eq(select(2, F.Step(100)), 101, "wait: the button checks the next deal")
  local searches = count("search:")
  F.Press(100); eq(count("search:"), searches, "a press on a checked deal searches nothing by itself")
  clock = clock + F.FRESH + 1
  eq(F.Step(100), "check", "an old check is made again")

  -- a stale book is searched again, what was bought counts against the day
  open()
  shown = { item(100, { perDay = 100 }) }
  book[100] = list({ 2600, 60 }, { 5000, 9 })
  F.Press(100); answer(100)
  eq(F.View(100).plan.qty, 60, "first check: 60")
  F.Press(100); A.Events.Dispatch("COMMODITY_PRICE_UPDATED", 2600, 156000); F.Press(100)
  A.Events.Dispatch("COMMODITY_PURCHASE_SUCCEEDED")
  P.Held = function() return 60 end
  eq(F.View(100).done.qty, 60, "bought 60")
  P.Held = function() return 0 end

  -- bought units wait in the mail, where Held does not see them: a new check does not buy the day again
  local function buyAll(id, unit, qty)
    F.Press(id); A.Events.Dispatch("COMMODITY_PRICE_UPDATED", unit, unit * qty); F.Press(id)
    A.Events.Dispatch("COMMODITY_PURCHASE_SUCCEEDED")
  end
  open()
  shown = { item(100, { perDay = 20 }) }
  book[100] = list({ 2600, 20 }, { 5000, 9 })
  F.Press(100); answer(100); buyAll(100, 2600, 20)
  eq(F.View(100).done.qty, 20, "bought the day's 20")
  clock = clock + F.FRESH + 1
  F.Press(100); answer(100)
  eq(F.View(100).plan.qty, 0, "checked again: the day is bought already"); eq(F.View(100).plan.why, "held", "it says so")
  clock = clock + 86400; eq(F.View(100).held, 20, "a day later, the mail not opened: still held")
  P.Held = function() return 20 end; A.Inventory.MailRead(AGB_DB, A.Util.Char()); clock = clock + 60
  eq(F.View(100).held, 20, "the mail opened: the units count once"); P.Held = function() return 0 end; clock = clock + 60
  eq(F.View(100).cap, 20, "sold: another day of sales")

  -- a purchase the AH answers only after the run was replaced by the check of another deal
  open()
  shown = { item(100, { perDay = 20 }), item(101) }
  book[100] = list({ 2600, 20 }, { 5000, 9 }); book[101] = list({ 2600, 5 })
  F.Press(100); answer(100)
  F.Press(100); A.Events.Dispatch("COMMODITY_PRICE_UPDATED", 2600, 52000); F.Press(100)
  clock = clock + A.Sniper.SENT_TIMEOUT + 1; F.Press(100)
  eq(F.Press(101), true, "no answer: on to the next deal"); answer(101)
  eq(F.View(100).cap, 0, "while the purchase may still go through, its units count")
  A.Events.Dispatch("COMMODITY_PURCHASE_SUCCEEDED")
  eq(F.View(100).cap, 0, "it went through late: they still count"); eq((F.View(100).done or {}).qty, 20, "and the deal says bought")
  eq(MB.Status().bought, 0, "the new run bought nothing")
  clock = clock + F.FRESH + 1
  F.Press(100); answer(100); eq(F.View(100).plan.why, "held", "checked again: the day is bought already")

  -- the same, but the AH refused it: nothing is held
  open()
  book[100] = list({ 2600, 20 }, { 5000, 9 }); book[101] = list({ 2600, 5 })
  F.Press(100); answer(100)
  F.Press(100); A.Events.Dispatch("COMMODITY_PRICE_UPDATED", 2600, 52000); F.Press(100)
  clock = clock + A.Sniper.SENT_TIMEOUT + 1; F.Press(100); F.Press(101); answer(101)
  eq(F.View(100).cap, 0, "sent, no answer yet: held")
  A.Events.Dispatch("COMMODITY_PURCHASE_FAILED")
  clock = clock + F.FRESH + 1
  eq(F.View(100).cap, 20, "failed late: the whole day again")

  -- what the Mass buy tab bought waits in the same mail
  open()
  book[100] = list({ 2600, 20 }, { 5000, 9 })
  MB.Start({ itemID = 100, qty = 5, max = 3000 }); answer(100)
  MB.Press(); A.Events.Dispatch("COMMODITY_PRICE_UPDATED", 2600, 13000); MB.Press()
  A.Events.Dispatch("COMMODITY_PURCHASE_SUCCEEDED")
  eq(MB.Status().bought, 5, "Mass buy bought 5"); eq(F.View(100).cap, 15, "Flip counts them")

  -- the price went up but is still under the max: the plan it shows can be bought
  open()
  shown = { item(100), item(101) }
  book[100] = list({ 2600, 40 })
  F.Press(100); answer(100); eq(F.View(100).plan.top, 2600, "first check: 2600")
  clock = clock + MB.STALE + 1; book[100] = list({ 2900, 40 })
  F.Press(100); answer(100)
  eq(F.View(100).kind, "buy", "searched again: still a buy"); eq(F.Step(100), "buy", "and the button buys it")
  F.Press(100); eq(calls[#calls], "startc:100:40", "at the new price")

  -- gear: a version with a price of its own is not judged by the item's
  open()
  local DK = A.History.DBKeyForItem
  A.History.DBKeyForItem = function(l) return l == "whale" and "gr:400:7" or "400" end
  C_AuctionHouse.GetNumItemSearchResults = function(k) return #(book[k.itemID] or {}) end
  C_AuctionHouse.GetItemSearchResultInfo = function(k, i) return book[k.itemID][i] end
  C_AuctionHouse.HasFullItemSearchResults = function() return true end
  local function gear(auctionID, buyout, link) return { auctionID = auctionID, buyoutAmount = buyout, quantity = 1, itemLink = link } end
  shown = { item(400, { price = 10000, safe = 9800, current = 5000, perDay = 3 }) }
  book[400] = { gear(1, 5000, "whale"), gear(2, 6000, "plain") }
  F.Press(400); A.Events.Dispatch("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 400 })
  eq(F.View(400).plan.qty, 1, "gear: only the plain one"); eq(F.View(400).plan.cost, 6000, "gear: at its own price")
  eq(#MB.Status().listings, 1, "gear: the run cannot buy the version either")
  open(); book[400] = { gear(1, 5000, "whale") }
  F.Press(400); A.Events.Dispatch("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 400 })
  eq(F.View(400).plan.why, "version", "gear: only versions listed, it says so"); eq(MB.Status().active, false, "gear: nothing to buy ends the run")
  A.History.DBKeyForItem = DK

  -- the list is built once while nothing changed, also with risky deals hidden (a new table of the same rows)
  open()
  local rows2 = { item(100), item(101) }
  P.Shown = function() return { rows2[1], rows2[2] }, {}, 0 end
  local first = F.Groups().check[1]
  eq(first and first.view == F.Groups().check[1].view, true, "list: kept between two reads")
  P.Shown = function() return shown, {}, 0 end

  -- the owner keeps Flip and the Mass buy tab apart
  open()
  shown = { item(100) }; book[100] = list({ 2600, 40 })
  F.Press(100); answer(100)
  eq((MB.Press()), false, "the Mass buy key buys no Flip plan"); eq((MB.WheelPress(1)), false, "nor does its wheel")
  eq(count("startc:"), 0, "no purchase asked for")
  MB.Clear(); book[300] = list({ 900, 5 })
  MB.Start({ itemID = 300, qty = 5, max = 100 }); answer(300)
  eq(MB.Status().ended, "none", "a Mass buy order with nothing in range waits")
  eq((F.Press(100)), false, "a check does not replace it"); eq(MB.Status().itemID, 300, "the order stays")
  open()
  book[300] = list({ 90, 5 })
  MB.Start({ itemID = 300, qty = 5, max = 100 }); answer(300)
  local ok, why = F.Press(100)
  eq(ok, false, "an active Mass buy run is not replaced"); eq(type(why), "string", "it says so"); eq(MB.Status().itemID, 300, "the run goes on")
  eq(MB.Revise(3, 95), true, "revise: before a purchase"); eq(MB.Status().target, 3, "revise: the quantity"); eq(MB.Status().max, 95, "revise: the max")
  MB.Press(); eq(MB.Revise(1, 95), false, "revise: not with a purchase out")
  A.Events.Dispatch("AUCTION_HOUSE_CLOSED")
  eq(F.Press(100), false, "AH closed: no check")

  -- ## The plan in the Sniper's detail pane (AGB-712): the search a hit came from stands in for a check
  open()
  local T = A.FlipText
  item(100)
  local bk = { { unit = 2600, qty = 40, buyout = 104000 }, { unit = 2700, qty = 55, buyout = 148500 }, { unit = 5000, qty = 10, buyout = 50000 }, full = true }
  local hit = { itemID = 100, unitPrice = 2600, qty = 40, commodity = true, seenAt = clock - 60, book = bk }
  v = F.View(100, clock, hit)
  eq(v.scanned, true, "hit: planned from its scan"); eq(v.kind, "buy", "hit: buy"); eq(v.plan.qty, 95, "hit: how many"); eq(v.t, clock - 60, "hit: the scan's time")
  eq(F.View(100, clock, hit).plan == v.plan, true, "hit: the plan is kept between two reads")
  eq(F.View(100).plan, nil, "the Flip tab still waits for its check")
  local st = T.Steps(v)
  eq(st[1].title:find("95", 1, true) ~= nil and st[1].sub:find(A.Util.CoinsShort(3080), 1, true) ~= nil, true, "step 1: how many, and the most to pay")
  eq(st[1].amount, v.plan.cost, "step 1: the total"); eq(st[2].amount, v.plan.back, "step 2: what comes back"); eq(st[3].amount, v.plan.profit, "step 3: the profit")
  eq(st[3].extra:find(A.Util.CoinsShort(math.floor(v.plan.profit / 95 + 0.5)), 1, true) ~= nil and st[3].extra:find("sells in", 1, true) ~= nil, true, "step 3: per unit, and how long (" .. st[3].extra .. ")")
  eq(T.Verdict(v), "Buy now", "the verdict"); eq((T.Deposit(v)):find("95", 1, true) ~= nil, true, "the deposit is for all of them")
  for i = 1, 3 do local h = T.Explain(v, i); eq(type(h.title) == "string" and #h.sections[1].rows > 0, true, "step " .. i .. ": says how it was made") end
  eq(T.Explain(v, 3).sections[1].rows[1].formula:find("95 x", 1, true) ~= nil, true, "the profit is worked out")
  eq(F.View(100, clock + F.FRESH + 1, hit).plan, nil, "hit: an old scan plans nothing")
  quality[100].flooded = true
  eq(F.View(100, clock, hit).why, "falling", "hit: far more listed than usual is no Buy now, as on the Flip tab"); quality[100].flooded = nil
  -- a price level that holds your own units too is still the others' wall
  open(); item(100, { perDay = 60, volume = 60 }); A.Sniper.SetValueProvider(function() return 4400 end); A.Sniper.Add(100, { pct = 0.7 })
  book[100] = list({ 2600, 10 }, { 4000, 200 }); book[100][2].numOwnerItems, book[100][2].containsOwnerItem = 5, true
  A.Sniper.Start({ 100 }); A.Sniper.Step(); answer(100)
  local found = A.Sniper.Hits(); A.Sniper.SetValueProvider(nil)
  eq(#found, 1, "own units among others': the cheap listing is the hit")
  p = F.View(100, clock, found[1]).plan
  eq(p.list, 3999, "own units among others': list under the level"); eq(p.wall and p.wall.qty, 195, "own units among others': theirs alone are the wall")
  open(); item(100)
  hit.book = nil; eq(F.View(100, clock, hit).kind, "check", "a deal with no search yet: worth checking")
  -- the pane's button stays with its item
  shown = { item(100), item(101) }; book[100] = list({ 3300, 40 })
  eq(F.Step(100, true), "check", "pane: check first"); F.Press(100, true); answer(100)
  eq(F.View(100, clock, hit).scanned, nil, "a check takes over from the scan")
  eq(F.Step(100), "next", "the Flip tab goes on to the next deal"); eq(F.Step(100, true), "check", "the pane checks the same item again")
  searches = count("search:"); eq(F.Press(100, true), true, "pane: a press checks it again"); eq(count("search:"), searches + 1, "with one search")
  -- buying fewer leaves cheap ones over: the list price that leaves
  p = choose(market({ perDay = 60 }), rows({ 2600, 10 }, { 2700, 40 }), { cap = 60 })
  eq(p.fewer, 2699, "fewer: under the wall you leave"); eq(choose(market(), rows({ 2600, 40 })).fewer, nil, "fewer: the same price, not said")
  -- the player's own Buy at on My list is the max
  open(); item(100)
  A.Sniper.Add(100, { mode = "max", max = 2000 }); eq(F.View(100).max, 2000, "My list: a price of your own is the max")
  A.Sniper.Remove(100); A.Sniper.Add(100, { pct = 0.5 }); eq(F.View(100).max, 2200, "My list: your own share of the usual price")
  -- Buy at lowered after a check: the run buys nothing more at the old max
  local Sn = A.Sniper
  for _, at in ipairs({ "buy", "confirm" }) do
    open(); shown = { item(100) }; Sn.Add(100, { mode = "max", max = 3000 })
    book[100] = list({ 2600, 40 }, { 2700, 55 }, { 5000, 10 })
    F.Press(100, true); answer(100); eq(F.View(100).plan.qty, 95, at .. ": the plan under the old max")
    if at == "confirm" then F.Press(100, true); A.Events.Dispatch("COMMODITY_PRICE_UPDATED", 2658, 252500) end
    eq(F.Step(100, true), at, at .. ": the button before the change")
    Sn.Set(100, { max = 2000 })
    eq(F.Step(100, true), "check", at .. ": a lower Buy at: check again"); eq(F.View(100).plan, nil, at .. ": the old plan is gone")
    local starts = count("startc:")
    clock = clock + 2; eq(F.Press(100, true), true, at .. ": the press searches"); answer(100)
    eq(count("startc:"), starts, at .. ": and starts no purchase"); eq(count("confirmc:"), 0, at .. ": and pays nothing")
    eq(Sn.Pending(), nil, at .. ": no quote is left to confirm")
    eq(F.View(100).max, 2000, at .. ": the new max"); eq(F.View(100).plan.qty, 0, at .. ": nothing under it")
    eq(F.Step(100, true), "check", at .. ": nothing to buy")
  end
  -- a purchase already sent is counted, whatever Buy at says since
  open(); shown = { item(100) }; Sn.Add(100, { mode = "max", max = 3000 }); book[100] = list({ 2600, 40 })
  F.Press(100, true); answer(100); F.Press(100, true); A.Events.Dispatch("COMMODITY_PRICE_UPDATED", 2600, 104000); F.Press(100, true)
  Sn.Set(100, { max = 2000 }); eq(F.Step(100, true), "sent", "sent: the button waits for the answer")
  A.Events.Dispatch("COMMODITY_PURCHASE_SUCCEEDED")
  eq((F.View(100).done or {}).qty, 40, "sent: the deal says bought"); eq(F.View(100).held, 40, "sent: counted once")
  -- over Buy at, but a resale would pay: says so, and the Flip tab's list follows My list
  open(); shown = { item(100) }; eq(#F.Groups().check, 1, "Buy at: worth checking without one")
  Sn.Add(100, { mode = "max", max = 1000 })
  eq(#F.Groups().check, 0, "Buy at: the list follows it at once"); eq(F.View(100).why, "limit", "Buy at: far over it, not too dear to resell")
  F.Press(100, true); book[100] = list({ 2600, 40 }); answer(100); eq(F.View(100).why, "limit", "Buy at: the same after a check")
  Sn.Remove(100); eq(#F.Groups().check, 1, "Buy at: removed, back at once")
  -- a gear version with a price of its own: that listing alone, at the version's price
  local q100 = DM.Quality
  DM.Quality = function(key) return key == "gr:100:7" and { ok = true, price = 20000, safe = 19000, sales = 0.2, volume = 5 } or q100(key) end
  local ver = { itemID = 100, dbKey = "gr:100:7", vk = "gr:100:7", unitPrice = 9000, buyout = 9000, qty = 1, seenAt = clock }
  v = F.View(100, clock, ver); eq(v.usual, 20000, "version: its own usual price")
  eq(T.ListingButton(v, ver), "Buy 1 for " .. A.Util.CoinsShort(9000), "version: its button buys that listing")
  for _, age in ipairs({ 0, F.FRESH + 1 }) do -- near Buy at: over it, however old the scan
    local near = { itemID = 100, dbKey = "gr:100:7", vk = "gr:100:7", unitPrice = 15000, buyout = 15000, qty = 1, seenAt = clock - age }
    eq(T.ListingButton(F.View(100, clock, near), near), "", "version: no Buy over the max, scanned " .. age .. " s ago")
  end
  -- one of two bought: the other is a second one of an item that sells one in five days
  open(); item(100, { perDay = 0.2 })
  C_AuctionHouse.PlaceBid = function(id) calls[#calls + 1] = "bid:" .. id end
  C_AuctionHouse.GetNumItemSearchResults = function() return 2 end
  C_AuctionHouse.HasFullItemSearchResults = function() return true end
  C_AuctionHouse.GetItemSearchResultInfo = function(_, i) return { auctionID = 70 + i, buyoutAmount = 8900 + i * 100, quantity = 1, itemLink = "item:100" } end
  eq(F.View(100, clock, ver).cap, 1, "version: room for one")
  ver.auctionID, ver.threshold, ver.value, ver.link = 71, 14000, 20000, "item:100"
  eq(Sn.Buy(ver), true, "version: its button starts"); A.Events.Dispatch("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 100 })
  eq(Sn.Confirm(), true, "version: and bids")
  A.Events.Dispatch("ITEM_PURCHASED", 100); A.Events.Dispatch("BID_PLACED", 71)
  v = F.View(100, clock, { itemID = 100, dbKey = "gr:100:7", vk = "gr:100:7", unitPrice = 9100, buyout = 9100, qty = 1, seenAt = clock })
  eq(v.held, 1, "version: both answers count it once"); eq(v.cap, 0, "version: no room for a second"); eq(v.kind, "skip", "version: no Buy now"); eq(v.why, "held", "version: says why")
  DM.Quality = q100

  do
    -- bought with a Sniper row's own button (AGB-737): held at once, as it waits in the mail, and no plan made before it
    -- buys on
    local Sn = A.Sniper
    open(); shown = { item(100, { perDay = 20 }) }; book[100] = list({ 2600, 20 })
    F.Press(100); answer(100); eq(F.View(100).plan.qty, 20, "row's Buy: a day of sales to buy")
    eq(Sn.Buy({ itemID = 100, commodity = true, unitPrice = 2600, qty = 20, units = 20, threshold = 3080, value = 4400, link = "item:100" }, 20), true, "row's Buy: starts")
    A.Events.Dispatch("COMMODITY_PRICE_UPDATED", 2600, 52000); Sn.Confirm()
    eq(F.View(100).held, 0, "row's Buy: sent is not bought yet")
    A.Events.Dispatch("COMMODITY_PURCHASE_SUCCEEDED")
    eq(F.View(100).held, 20, "row's Buy: counted once"); eq(F.Step(100), "check", "row's Buy: the plan from before it is over")
    clock = clock + 2; F.Press(100); answer(100)
    eq(F.View(100).plan.qty, 0, "row's Buy: no second day"); eq(F.View(100).plan.why, "held", "row's Buy: says why")
    -- a reload: AGB_DB is all that is left, and what was bought is in it until the inbox is read (AGB-737)
    F.Clear(); MB.Clear(); eq(F.View(100).held, 20, "reload: still held"); eq(F.View(100).cap, 0, "reload: the day is not offered again")
    local inv, me = A.Inventory, A.Util.Char()
    P.Held = real.held
    local function mailbox(items) -- the inbox opens: empty until the client loads it; items.total: with the mails not shown
      local n = 0
      local GI, GII = GetInboxNumItems, GetInboxItem
      GetInboxNumItems = function() return n, n > 0 and items.total or n end
      GetInboxItem = function(i, j) if j == 1 and items[i] then return "x", items[i][1], nil, items[i][2] end end
      clock = clock + 60; A.Events.Dispatch("MAIL_SHOW")
      eq(F.View(100).held, items.before, "mailbox: not loaded yet")
      n = #items; A.Events.Dispatch("MAIL_INBOX_UPDATE"); A.Events.Dispatch("MAIL_INBOX_UPDATE"); A.Events.Dispatch("MAIL_CLOSED")
      GetInboxNumItems, GetInboxItem = GI, GII
    end
    mailbox({ { 7, 1 }, { 8, 1 }, total = 3, before = 20 }); eq(F.View(100).held, 20, "mailbox: a mail not shown yet may hold them")
    F.Clear(); eq(F.View(100).held, 20, "mailbox: the same after a reload")
    mailbox({ { 100, 20 }, { 8, 1 }, total = 3, before = 20 }); eq(F.View(100).held, 20, "mailbox: shown, with more behind it: counted once")
    inv.AddDue(AGB_DB, me, 100, 20, clock); inv.Set(AGB_DB, me, "mail", {}, clock)
    mailbox({ { 100, 20 }, before = 20 }); eq(F.View(100).held, 20, "mailbox: read, counted once")
    clock = clock + 60; inv.Set(AGB_DB, me, "mail", {}, clock); inv.Set(AGB_DB, me, "bags", { [100] = 20 }, clock)
    eq(F.View(100).held, 20, "taken: counted once")
    clock = clock + 60; inv.Set(AGB_DB, me, "bags", { [100] = 5 }, clock); eq(F.View(100).held, 5, "used the same day: no longer held")
    -- buy, take, find more, buy again: all of them
    local function row(qty)
      Sn.Buy({ itemID = 100, commodity = true, unitPrice = 2600, qty = qty, units = qty, threshold = 3080, value = 4400, link = "item:100" }, qty)
      A.Events.Dispatch("COMMODITY_PRICE_UPDATED", 2600, 2600 * qty); Sn.Confirm(); A.Events.Dispatch("COMMODITY_PURCHASE_SUCCEEDED")
    end
    inv.Set(AGB_DB, me, "bags", { [100] = 30 }, clock); row(10); eq(F.View(100).held, 40, "bought on top of what you found: both")
    -- another character's mailbox does not hold them; an inbox never read forgets them once its mail is gone
    inv.AddDue(AGB_DB, "Other-Realm", 100, 7, clock); eq(F.View(100).held, 47, "another character's purchase counts")
    AGB_DB.settings.ignoredChars = { ["Other-Realm"] = true }; eq(F.View(100).held, 40, "an ignored character's does not")
    AGB_DB.settings.ignoredChars = nil
    inv.MailRead(AGB_DB, "Other-Realm"); eq(F.View(100).held, 40, "another character's inbox: still waiting")
    eq(inv.Due(AGB_DB, 100, clock + 29 * 86400), 10, "29 days: waiting"); eq(inv.Due(AGB_DB, 100, clock + 30 * 86400), 0, "30 days: the mail is gone")
    P.Held = function() return 0 end
    -- a gear version with a price of its own: one listing of an item that sells one in five days
    open(); item(100, { perDay = 0.2 })
    C_AuctionHouse.PlaceBid = function(id) calls[#calls + 1] = "bid:" .. id end
    C_AuctionHouse.GetNumItemSearchResults = function() return 2 end
    C_AuctionHouse.HasFullItemSearchResults = function() return true end
    C_AuctionHouse.GetItemSearchResultInfo = function(_, i) return { auctionID = 70 + i, buyoutAmount = 8900 + i * 100, quantity = 1, itemLink = "item:100" } end
    local ver = { itemID = 100, dbKey = "gr:100:7", vk = "gr:100:7", unitPrice = 9000, buyout = 9000, qty = 1, seenAt = clock,
      auctionID = 71, threshold = 14000, value = 20000, link = "item:100" }
    local function bid()
      eq(Sn.Buy(ver), true, "version: its Buy starts"); A.Events.Dispatch("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 100 })
      eq(Sn.Confirm(), true, "version: and bids")
    end
    eq(F.View(100).cap, 1, "version: room for one"); bid()
    A.Events.Dispatch("ITEM_PURCHASED", 100); A.Events.Dispatch("BID_PLACED", 71)
    eq(F.View(100).held, 1, "version: both answers count it once"); eq(F.View(100).cap, 0, "version: no room for a second")
    -- a refused bid is not held
    open(); item(100, { perDay = 0.2 }); bid()
    A.Events.Dispatch("AUCTION_HOUSE_SHOW_ERROR", 1); A.Events.Dispatch("BID_PLACED", 99); eq(F.View(100).held, 0, "refused: nothing held")
    A.Events.Dispatch("ITEM_PURCHASED", 100); eq(F.View(100).held, 0, "refused: one bought by hand is not the bid's")
    -- an error about something else, then the bid goes through
    open(); item(100, { perDay = 0.2 }); bid()
    A.Events.Dispatch("AUCTION_HOUSE_SHOW_ERROR", 1); A.Events.Dispatch("ITEM_PURCHASED", 100); A.Events.Dispatch("BID_PLACED", 71)
    eq(F.View(100).held, 1, "error, then bought: counted once"); eq(F.View(100).cap, 0, "error, then bought: no room for a second")

    -- the default buy share lowered after a check: the run buys nothing more at the old max
    for _, at in ipairs({ "buy", "confirm" }) do
      open(); shown = { item(100) }; book[100] = list({ 2600, 40 })
      F.Press(100); answer(100)
      if at == "confirm" then F.Press(100); A.Events.Dispatch("COMMODITY_PRICE_UPDATED", 2600, 104000) end
      eq(F.Step(100), at, at .. ": the button before the change")
      AGB_DB.settings.sniperDefaultPct = 0.5
      local starts = count("startc:")
      eq(F.Step(100), "check", at .. ": a lower share: check again")
      clock = clock + 2; F.Press(100); answer(100)
      eq(count("startc:"), starts, at .. ": a press starts no purchase"); eq(count("confirmc:"), 0, at .. ": and pays nothing")
      eq(F.View(100).max, 2200, at .. ": the new max"); eq(F.View(100).plan.qty, 0, at .. ": nothing under it")
    end
    -- the Sniper's own key, wheel and window confirm the run's quote too: not over the new max either, be it the default
    -- share or My list's Buy at (AGB-712)
    local function share(v) return function() AGB_DB.settings.sniperDefaultPct = v end end
    local function mine(e) return function() Sn.Set(100, e) end end
    for way, press in pairs({
      key = function() return Sn.BuyPress() end,
      wheel = function() return Sn.WheelPress(1) end,
      window = function() return Sn.Confirm(Sn.AskInfo()) end,
    }) do
      for what, case in pairs({ -- the first is under the quote of 2600, the second is not
        share = { share(0.5), share(0.6) },
        ["My list price"] = { mine({ max = 2000 }), mine({ max = 2700 }), { mode = "max", max = 3000 } },
        ["My list share"] = { mine({ pct = 0.5 }), mine({ pct = 0.6 }), { pct = 0.7 } },
      }) do
        for i = 1, 2 do
          local at, pays = what .. ", " .. way .. ": ", i == 2
          open(); shown = { item(100) }; book[100] = list({ 2600, 40 })
          if case[3] then Sn.Add(100, case[3]) end
          if way == "window" then AGB_DB.settings.sniperAsk = "always" end
          F.Press(100); answer(100); F.Press(100); A.Events.Dispatch("COMMODITY_PRICE_UPDATED", 2600, 104000); clock = clock + 5
          case[i]()
          eq((press()), pays, at .. "a quote " .. (pays and "under" or "over") .. " the new max")
          eq(count("confirmc:"), pays and 1 or 0, at .. "paid only under it")
          if not pays then eq(Sn.Pending(), nil, at .. "the quote is dropped"); eq(F.Step(100), "check", at .. "the button checks again") end
        end
      end
    end
    -- the average is under the new max, the dearest unit is over it: dropped as well
    open(); shown = { item(100) }; book[100] = list({ 2000, 40 }, { 2900, 10 })
    F.Press(100); answer(100); F.Press(100); A.Events.Dispatch("COMMODITY_PRICE_UPDATED", 2180, 109000); clock = clock + 5
    AGB_DB.settings.sniperDefaultPct = 0.5; eq((Sn.BuyPress()), false, "a unit over the new max: not bought"); eq(count("confirmc:"), 0, "nothing paid")
    -- a purchase already sent is counted, whatever the share says since
    open(); shown = { item(100) }; book[100] = list({ 2600, 40 })
    F.Press(100); answer(100); F.Press(100); A.Events.Dispatch("COMMODITY_PRICE_UPDATED", 2600, 104000); F.Press(100)
    AGB_DB.settings.sniperDefaultPct = 0.5; eq(F.Step(100), "sent", "sent: the button waits for the answer")
    A.Events.Dispatch("COMMODITY_PURCHASE_SUCCEEDED")
    eq((F.View(100).done or {}).qty, 40, "sent: the deal says bought"); eq(F.View(100).held, 40, "sent: counted once")
  end

  -- the Sniper module off: no deals
  open(); shown = { item(100) }
  A.Modules.Set("sniper", false); eq(#F.Groups().check, 0, "Sniper off: no deals"); A.Modules.Set("sniper", true)

  -- ## SniperPicks.Small: under the profit per unit, same walk ------------------------------------------------
  P.Shown, P.Small, P.Held, P.Trust = real.shown, real.small, real.held, real.trust
  fresh(); P.ResetCache()
  local HK, HC, HA, HS = A.History.Keys, A.Market.CurrentPrice, A.History.AuctionAge, A.History.Stamp
  A.History.Keys = function() local k; return function() k = next({ ["5"] = 1, ["6"] = 1 }, k); return k end end
  A.History.AuctionAge = function() return 0 end
  A.Market.CurrentPrice = function(k) return k == "5" and 100 or 200000 end
  DM.Quality = function(k)
    local u = k == "5" and 200 or 400000
    return { ok = true, price = u, safe = u, sigma = 0, days = 14, volume = 100, gap = 0 }
  end
  local big = P.Compute()
  local lil = P.Small()
  eq(#big, 1, "Compute: over 1g each"); eq(big[1] and big[1].itemID, 6, "Compute: the dear one")
  eq(#lil, 1, "Small: under it, with a profit"); eq(lil[1] and lil[1].itemID, 5, "Small: the cheap one")
  eq(P.Blind(), nil, "Blind: both days scanned")
  local Q = DM.Quality
  DM.Quality = function(k) local q = Q(k); q.gap = 2; return q end
  P.ResetCache(); eq(#P.Compute(), 0, "a gap before today: no deal"); eq(P.Blind(), "gap", "Blind: the day before was not scanned")
  A.History.AuctionAge = function() return 1 end
  P.ResetCache(); eq(#P.Compute(), 0, "no price today: no deal"); eq(P.Blind(), "stale", "Blind: no scan today")
  A.History.Keys, A.Market.CurrentPrice, A.History.AuctionAge, A.History.Stamp = HK, HC, HA, HS
  P.ResetCache()

  DM.Quality, DM.SalesPerDay = real.q, real.d
  A.Events.Dispatch("AUCTION_HOUSE_CLOSED"); MB.Clear(); F.Clear()
  for _, k in ipairs(names) do rawset(_G, k, saved[k]) end
end
