-- Tests for the Sniper's scan results in sections (AGB-713): what each item's search found, the sections built from it,
-- and the scan's pace and time left. Loaded by tests/run.lua: dofile(...)(A, eq, fresh, NOW).
return function(A, eq, fresh, NOW)
  local SN, X = A.Sniper, A.SniperSections
  local names = { "C_AuctionHouse", "Enum", "time", "GetTime" }
  local saved = {}
  for _, k in ipairs(names) do saved[k] = rawget(_G, k) end
  local clock = 1000
  time = function() return NOW end
  GetTime = function() return clock end
  local rows = {}
  C_AuctionHouse = {
    MakeItemKey = function(id) return { itemID = id } end,
    SendSearchQuery = function(key) if key.itemID == 7 then error("no") end end,
    IsThrottledMessageSystemReady = function() return true end,
    GetNumCommoditySearchResults = function(id) return #(rows[id] or {}) end,
    GetCommoditySearchResultInfo = function(id, i) return rows[id][i] end,
    GetNumItemSearchResults = function(key) return #(rows[key.itemID] or {}) end,
    GetItemSearchResultInfo = function(key, i) return rows[key.itemID][i] end,
  }
  Enum = { AuctionHouseSortOrder = { Price = 4 } }
  local function listing(unit, qty, id, own) return { unitPrice = unit, quantity = qty, auctionID = id, numOwnerItems = own } end

  A.Events.Dispatch("AUCTION_HOUSE_CLOSED")
  fresh()
  A.Events.Dispatch("AUCTION_HOUSE_SHOW")
  eq(SN.Entries(), nil, "no scan: no entries")
  eq(X.Build(SN.Entries()), nil, "no scan: no sections")
  -- 1: a deal; 2: near (over 700); 3: far over; 4: only your own; 5: no market value; 6: no profit at Buy at; 7: no answer;
  -- 8: the only listing is a bid; 9: not reached
  local values = { 1000, 1000, 1000, 1000, nil, 1000, 1000, 1000, 1000 }
  SN.SetValueProvider(function(id) return values[id] end)
  for id = 1, 9 do SN.Add(id, { pct = id == 6 and 0.99 or 0.7 }) end
  rows[1] = { listing(600, 5, 11), listing(800, 5, 12) }
  rows[2] = { listing(900, 5, 21), listing(800, 7, 22, 2), listing(750, 3, 23, 3) }
  rows[2][2].containsOwnerItem = true -- as the client marks a level that holds units of yours
  rows[3] = { listing(2000, 5, 31) }
  rows[4] = { listing(750, 5, 41, 5) }
  rows[6] = { listing(995, 5, 61) }
  rows[7] = {}
  rows[8] = { { itemKey = { itemID = 8 }, buyoutAmount = 0, bidAmount = 5, quantity = 1, auctionID = 81 } }
  SN.Start({ 1, 2, 3, 4, 5, 6, 7, 8, 9 })
  local function step(id, commodity) -- one press; an item with no search (5, 7) is passed over by the same press
    SN.Step()
    if commodity == false then A.Events.Dispatch("ITEM_SEARCH_RESULTS_UPDATED", { itemID = id })
    else A.Events.Dispatch("COMMODITY_SEARCH_RESULTS_UPDATED", id) end
  end
  local function sections()
    local entries, live = SN.Entries()
    return X.Build(entries, live, SN.Hits())
  end
  local function ids(list) local t = {}; for i, x in ipairs(list) do t[i] = (x.entry or x).itemID .. (x.why and ":" .. x.why or "") end; return table.concat(t, " ") end

  eq(ids(sections().todo), "1 2 3 4 5 6 7 8 9", "before a search all wait, in the scan's order")
  eq(SN.Status().pace, nil, "no pace before three answers"); eq(SN.Status().left, nil, "no time left before three answers")
  step(1); clock = clock + 2; step(2); clock = clock + 2
  eq(SN.Status().pace, nil, "two answers give no pace")
  step(3)
  eq(SN.Status().pace, 30, "three answers 2 s apart: 30 a minute")
  eq(SN.Status().left, 12, "the six left take 12 s")
  local s = sections()
  eq(ids(s.near), "2", "near: a listing within 30% of Buy at"); eq(ids(s.no), "3:dear", "over 30%: not now")
  eq(ids(s.todo), "4 5 6 7 8 9", "the rest waits"); eq(#SN.Hits(), 1, "and the deal is a hit")
  local b = s.near[1].entry.best
  eq(b.unitPrice .. ":" .. b.qty .. ":" .. b.auctionID, "800:5:22", "near: the nearest listing others sell, less your own units")
  eq(b.book and #b.book, 2, "near: with the listings its search showed")
  clock = clock + SN.PACE_GAP + 1
  step(4)
  eq(SN.Status().pace, nil, "a pause starts the pace afresh")
  clock = clock + 1; step(6)
  clock = clock + 1; step(8, false)
  s = sections()
  eq(ids(s.todo), "9", "one item left")
  eq(ids(s.no), "3:dear 6:noProfit 4:none 8:none 5:noPrice 7:failed", "not now: by reason")
  local r = {}
  for i, x in ipairs(s.reasons) do r[i] = X.ReasonText(x.why, x.n) end
  eq(table.concat(r, ", "), "1 too expensive, 1 no profit, 2 not listed, 1 without a market value, 1 no answer from the AH", "with a count for each reason")
  -- a hit the page hides, then skips; an ignored item
  local entries, live = SN.Entries()
  eq(ids(X.Build(entries, live, {}).no):find("1:hidden", 1, true) ~= nil, true, "a hit the page holds back is counted as hidden")
  eq(#SN.Hits(), 1, "one hit"); SN.Skip(SN.Hits()[1])
  s = sections()
  eq(ids(s.no):find("1:gone", 1, true) ~= nil, true, "a skipped hit's item moves to Not now")
  local isID = A.IgnoredItems.IsID
  A.IgnoredItems.IsID = function(id) return id == 3 end
  eq(ids(sections().no):find("3:", 1, true), nil, "an ignored item is in no section")
  A.IgnoredItems.IsID = isID
  -- only a listing under the Buy at price can be bought: Buy next takes nothing from Near
  local ok = SN.BuyPress()
  eq(ok, false, "Buy next buys nothing when Buy now is empty")
  A.Events.Dispatch("AUCTION_HOUSE_CLOSED")
  eq(SN.Entries(), nil, "closing the AH drops the scan and its sections")

  -- the footer's right side while a scan runs
  local st = { shown = 1, progress = { done = "12 of 57 scanned", all = "12 of 57 scanned, about 3 min left" } }
  for tier = 1, 5 do
    if A.UI and A.UI.ToolFooterText then
      local _, right = A.UI.ToolFooterText(st, tier, NOW)
      eq(right, tier < 3 and st.progress.all or st.progress.done, "footer tier " .. tier .. " with a scan running")
    end
  end
  fresh()
  for _, k in ipairs(names) do rawset(_G, k, saved[k]) end
end
