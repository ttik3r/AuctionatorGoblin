-- The price to post an item at, and how long it takes to sell there (AGB-706). Reads only; the screen is UI/ListPrice.lua.
-- List at: the shared rule, Flip.ListAt. What the item resells for (DealMath.SellPrice), or 1c under the first price
--   level where the units standing before you are PriceLevels.WALL_HOURS of sales, so one cheap listing does not pull
--   your price down and a wall does. The listings are those of the last search of it (PriceLevels: Auctionator's
--   Selling tab searches the item you pick). None seen: 1c under today's lowest price, at most what it resells for.
--   No price to trust: the median of your own sales, from MIN_SALES on. Else none.
-- Sells in: the days the market needs to reach the last of your units: those listed cheaper, yours, and QUEUE_SHARE of
--   the others (they undercut you later), over the units it takes a day. Only with a sales figure from Auctionator's
--   scans: the figure read from daily price data says far too little (docs/deal-math.md, "Sells in").
local A = AGB
local U = A.Util
local LP = {}
A.ListPrice = LP

LP.MIN_SALES = 3 -- sales of yours before their median is a price

-- Hours until qty units sell with `ahead` units listed cheaper and `behind` others, at perDay sales a day; nil when
-- the sales are unknown or none.
function LP.Hours(qty, ahead, behind, perDay)
  if not (perDay and perDay > 0) then return nil end
  return (ahead + math.max(1, qty or 1) + A.DealMath.QUEUE_SHARE * math.max(0, behind)) / perDay * 24
end

-- o: { itemID, key (Auctionator's key: the item id, or gear's own version), price (yours per unit, or nil), qty,
-- vendor (what a vendor pays each, or nil), ah, now }.
-- Returns nil without a price to name, else { list, source ("market" | "yours"), n (sales of yours, source "yours"),
-- usual, wall ({ unit, qty } or nil), perDay (nil: unknown, 0: none sold), hours (at list), price, yours (hours at your
-- price), over (your price is above the usual one), ahead (units listed cheaper than yours, nil without listings),
-- vendor (what a vendor pays each, only when the list price brings less after the AH cut) }.
function LP.Read(o)
  local DM, now = A.DealMath, o.now or time()
  local db, plain = A.DB.Get(), o.key == tostring(o.itemID)
  local vk = not plain and o.key or nil
  local q = DM.Quality(o.key, now, o.ah)
  local book = plain and A.PriceLevels.Get(o.itemID, o.ah, now) or nil
  local r = { source = "market", price = o.price, usual = q and q.price }
  if q and q.sales then
    local own = A.SellChance.Chance(o.itemID, { db = db, now = now, ah = o.ah, vk = vk })
    r.perDay = DM.Market(q, own).demand or 0
  end
  local target = DM.SellPrice(q, book ~= nil)
  if not target then
    local hint = A.ItemStats.Hint(db, { itemID = o.itemID, vk = vk, name = A.Market.NameOf(o.itemID) }, now)
    if not (hint and hint.n >= LP.MIN_SALES) then return nil end
    target, r.source, r.n = hint.price, "yours", hint.n
    r.usual = r.usual or hint.price
  end
  r.list, r.wall = A.Flip.ListAt({ list = target, perDay = r.perDay }, book and book.levels or {}, book and book.last)
  local below = A.SellGuard.Check({ vendor = o.vendor, price = r.list, cut = U.Cut(o.ah) })
  if below and below.below then r.vendor = o.vendor end

  local total = 0
  for _, l in ipairs(book and book.levels or {}) do total = total + l.qty end
  total = math.max(total, q and q.listed or 0)
  local function cheaper(price)
    if not book then return nil end
    local n = 0
    for _, l in ipairs(book.levels) do if l.unit < price then n = n + l.qty end end
    return n
  end
  local ahead = cheaper(r.list) or 0 -- no listings seen: the list price undercuts today's lowest
  r.hours = LP.Hours(o.qty, ahead, total - ahead, r.perDay)
  if o.price and o.price > 0 then
    r.ahead, r.over = cheaper(o.price), o.price > math.max(r.usual or 0, r.list)
    ahead = r.ahead or o.price <= r.list and 0 or nil
    if ahead and not r.over then r.yours = LP.Hours(o.qty, ahead, total - ahead, r.perDay) end
  end
  return r
end
