-- Price levels and walls (AGB-719). Listen only: when any search of a commodity you made comes back (Auctionator's,
-- the default AH's, the Sniper's), its listings are kept as price levels; the addon never searches for them.
-- Auctionator's scan holds only an item's lowest price and total units, so a search is the one place to see how many
-- units sit at each price.
-- A level is every unit of other sellers from a price up to BAND above it, so a row of sellers undercutting each
-- other by a copper is one level. The client sends the cheapest listings first; the first MAX_ROWS are read. Kept per
-- AH until you log out, and ignored once FRESH seconds old: listings move too fast for longer.
-- Wall (PL.Wall): the cheapest level that holds at least WALL_UNITS units and WALL_HOURS hours of the market's sales
-- (DealMath.SalesPerDay). Prices are unlikely to pass it soon: units listed above it wait for the wall to sell.
local A = AGB
local PL = {}
A.PriceLevels = PL

PL.MAX_ROWS = 100
PL.BAND = 0.01
PL.FRESH = 3600
PL.WALL_HOURS = 12 -- a wall outlasts the shortest posting
PL.WALL_UNITS = 10

local books = {} -- [ScanDiff.House()][itemID] = { t, levels }

-- The levels { { unit, qty } ... }, cheapest first, of listings { { unit, qty } ... } in any order.
function PL.Group(rows)
  table.sort(rows, function(a, b) return a.unit < b.unit end)
  local levels = {}
  for _, r in ipairs(rows) do
    local l = levels[#levels]
    if l and r.unit <= l.unit * (1 + PL.BAND) then l.qty = l.qty + r.qty
    else levels[#levels + 1] = { unit = r.unit, qty = r.qty } end
  end
  return levels
end

-- The wall among levels at perDay sales a day: { unit, qty, ahead (cheaper units), days (of sales it holds) }, nil
-- when there is none or the sales are unknown.
function PL.Find(levels, perDay)
  if not (perDay and perDay > 0) then return nil end
  local ahead = 0
  for _, l in ipairs(levels) do
    if l.qty >= PL.WALL_UNITS and l.qty >= perDay * PL.WALL_HOURS / 24 then
      return { unit = l.unit, qty = l.qty, ahead = ahead, days = l.qty / perDay }
    end
    ahead = ahead + l.qty
  end
end

-- The levels last seen of an item at an AH (ah: see ScanDiff.House): { t, levels, last (the dearest price read, when the
-- AH holds more listings than were read) }, nil when none are fresh.
function PL.Get(itemID, ah, now)
  local book = books[A.ScanDiff.House(ah)]
  local e = book and book[itemID]
  return e and (now or time()) - e.t <= PL.FRESH and e or nil
end

-- The item's wall now (PL.Find, with t: when its levels were seen), nil without fresh levels or a wall.
function PL.Wall(itemID, ah, now)
  local e = PL.Get(itemID, ah, now)
  local w = e and PL.Find(e.levels, A.DealMath.SalesPerDay(itemID, now, ah))
  if w then w.t = e.t end
  return w
end

local function num(v)
  if issecretvalue and issecretvalue(v) then return nil end
  return tonumber(v)
end

-- Keeps the listings of a commodity search that came back.
A.Events.Register("COMMODITY_SEARCH_RESULTS_UPDATED", function(_, itemID)
  itemID = num(itemID)
  local ah = A.Util.AH()
  if not (itemID and ah and A.Modules.On("scanspeed")) then return end
  local AS, rows = A.AHSearch, {}
  local ok, n = AS.Call("GetNumCommoditySearchResults", itemID)
  local okf, full = AS.Call("HasFullCommoditySearchResults", itemID)
  local cut = okf and full == false or (ok and num(n) or 0) > PL.MAX_ROWS
  for i = 1, math.min(ok and num(n) or 0, PL.MAX_ROWS) do
    local okr, r = AS.Call("GetCommoditySearchResultInfo", itemID, i)
    local unit = okr and type(r) == "table" and num(r.unitPrice)
    local qty = unit and unit > 0 and (num(r.quantity) or 0) - (num(r.numOwnerItems) or 0)
    if qty and qty > 0 then rows[#rows + 1] = { unit = unit, qty = qty } end
  end
  local house = A.ScanDiff.House(ah)
  books[house] = books[house] or {}
  local levels = PL.Group(rows) -- sorts rows
  books[house][itemID] = { t = time(), levels = levels, last = cut and rows[#rows] and rows[#rows].unit or nil }
end)
