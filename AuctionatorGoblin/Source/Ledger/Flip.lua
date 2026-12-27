-- The Flip helper (AGB-727), the AH panel's Flip tab (UI/FlipPane.lua): which deals to buy, how many, what to list them
-- at, the profit and when they sell, and the buying. Ours alone (docs/superpowers/specs/2026-12-27-flip-helper-design.md).
-- A scan knows an item's lowest price and total units, never how many units sit at each price, so a deal has a quantity
-- and a list price only after a check: one search of the item, which is a run of Mass buy (Ledger/MassBuy.lua) owned by
-- "flip". The purchases are that run's, with the Sniper's guards and its confirmation window. A press does one step;
-- nothing here searches or buys from an event. Session only; what it bought is saved (Inventory.Due).
--
-- API
--   MaxPrice(m, list)      the most to pay for one: the usual price times the buy share, and at most the list price after
--                          the cut less MIN_MARGIN. m: { usual, list, cut, pct, perDay }
--   ListAt(m, rest, last)  the price to list at above the listings rest ({ unit, qty }, cheapest first): m.list, or 1c
--                          under the level where the units standing before you reach PriceLevels.WALL_HOURS of sales
--                          (sales unknown: under the cheapest). last: the dearest price a cut-short search showed.
--                          Returns list, wall ({ unit, qty } or nil), ahead (cheaper units left)
--   Choose(m, rows, o)     the plan. rows: { unit, qty, buyout }, cheapest first; o: { cap, budget, commodity, truncated }.
--                          { qty, cost, top, low, list, wall, ahead, hours, back (after the cut), profit, max, verdict, why }
--                          verdict: "buy", "wait" (the cheapest is up to NEAR over the max) or "skip" with why: "held",
--                          "idle" (never sells), "none", "version" (gear: only versions with a price of their own), "dear", "gold", "margin" or DealMath's reason for no safe price
--   Groups(now)            { check = rows, wait = rows, skip = rows } of { itemID, view }
--   View(itemID, now)      one deal: { itemID, kind ("check" | "buy" | "wait" | "skip"), why, usual, current, age (days), max,
--                          list, each, volume, perDay, held, cap, trust, plan, t (time of the check), bought, spent, done
--                          ({ qty, spent }), note, bad }. plan is set once checked, for FRESH seconds (longer with the AH
--                          closed, or during its run); usual is nil without price data
--                          The buy share changed: the check is over, and a run on it buys no more
--   Step(itemID)           what a press does: "check" | "busy" | "buy" (next) | "confirm" (quote) | "sent" | "held" |
--                          "next" (the next deal's itemID), or nil
--   Press(itemID)          does it. ok, why[, info] as MassBuy.Press; "next" only returns true, "next", itemID
--   OnUpdate(fn)           fn(kind) on every change of a deal or its run
--   Clear()                forget the checks
local A = AGB
local L = A.L
local F = {}
A.Flip = F

F.OWNER = "flip"
F.MIN_MARGIN = 0.10   -- of what you pay, after the cut
F.NEAR = 1.3          -- Near max price: up to this times the max
F.DAYS = 1            -- days of sales one flip may hold
F.CHEAP_SHARE = 0.25  -- of the listed units taken to be cheap before a check, to rank the deals
F.MIN_DEAL = 5000     -- copper a whole deal must make when each unit makes less than the Sniper's Min profit
F.LIST_MAX = 40
F.OTHER_MAX = 15
F.OWN_MAX = 200       -- watched and flipped items looked at
F.FRESH = 600         -- seconds a check stands
F.FRESH_AWAY = 43200  -- with the AH closed

local results = {} -- [itemID] = { t (time()), m, plan, cap (at the start), done = { qty, spent } }
local memo
local callbacks = {}

function F.OnUpdate(fn) callbacks[#callbacks + 1] = fn end
local function fire(kind) for _, fn in ipairs(callbacks) do pcall(fn, kind) end end

function F.Clear() results, memo = {}, nil end

-- ## The plan -------------------------------------------------------------------------------------------

function F.MaxPrice(m, list)
  if not list then return 0 end
  return math.floor(math.min(m.usual * m.pct, A.Market.AfterCut(list, nil, m.cut) / (1 + F.MIN_MARGIN)))
end

function F.ListAt(m, rest, last)
  local list, wall, ahead = m.list, nil, 0
  if not list then return nil, nil, 0 end
  if m.perDay and m.perDay > 0 then
    local room = m.perDay * A.PriceLevels.WALL_HOURS / 24
    for _, l in ipairs(A.PriceLevels.Group(rest)) do
      if l.unit > list then break end
      if ahead + l.qty >= room then list, wall = l.unit - 1, l; break end
      ahead = ahead + l.qty
    end
  elseif rest[1] and rest[1].unit <= list then
    list = rest[1].unit - 1
  end
  if last and last < list then list, wall = last, nil end
  return math.max(1, list), wall, ahead
end

function F.Choose(m, rows, o)
  local last = o.truncated and rows[#rows] and rows[#rows].unit or nil
  local taken, qty, cost = {}, 0, 0
  local function offer()
    local rest = {}
    for i, r in ipairs(rows) do
      if r.qty > (taken[i] or 0) then rest[#rest + 1] = { unit = r.unit, qty = r.qty - (taken[i] or 0) } end
    end
    return F.ListAt(m, rest, last)
  end
  local best = { qty = 0, cost = 0, profit = 0, low = rows[1] and rows[1].unit }
  best.list, best.wall, best.ahead = offer()
  local max, affordable = F.MaxPrice(m, m.list), true
  for i, r in ipairs(rows) do
    if r.unit > max or qty >= o.cap or m.perDay == 0 then break end
    local n = math.min(r.qty, o.cap - qty)
    if o.commodity then
      if o.budget then
        local can = math.floor((o.budget - cost) / r.unit)
        if can < n then n, affordable = can, false end
      end
    elseif n < r.qty then n = 0
    elseif o.budget and cost + r.buyout > o.budget then n, affordable = 0, false end
    if n > 0 then
      taken[i], qty, cost = n, qty + n, cost + (o.commodity and n * r.unit or r.buyout)
      local list, wall, ahead = offer()
      local back = A.Market.AfterCut(list, nil, m.cut) * qty
      if back - cost > best.profit and r.unit <= F.MaxPrice(m, list) then
        best.qty, best.cost, best.top, best.list, best.wall, best.ahead = qty, cost, r.unit, list, wall, ahead
        best.back, best.profit = back, back - cost
      end
    end
  end
  if m.perDay and m.perDay > 0 then best.hours = (best.ahead + math.max(1, best.qty)) / m.perDay * 24 end
  best.max = F.MaxPrice(m, best.list) -- a wall lowers the list price, and with it what a unit may cost
  if best.qty > 0 then best.verdict = "buy"; return best end
  best.verdict = "skip"
  if not m.list then best.why = m.reason or "noPrice"
  elseif m.perDay == 0 then best.why = "idle"
  elseif o.cap <= 0 then best.why = "held"
  elseif not best.low then best.why = "none"
  elseif best.low > max * F.NEAR then best.why = "dear"
  elseif best.low > max then best.verdict = "wait"
  else best.why = affordable and "margin" or "gold" end
  return best
end

-- ## One item ---------------------------------------------------------------------------------------------

local function market(itemID, now)
  local DM, Sn = A.DealMath, A.Sniper
  local ah = Sn.ResaleAH()
  local q = DM.Quality(tostring(itemID), now, ah)
  if not (q and q.price and q.price > 0) then return nil end
  local perDay = DM.SalesPerDay(itemID, now, ah) or q.sales == 0 and 0 or nil -- 0: scanned often enough, and none ever sold
  return { itemID = itemID, ah = ah, q = q, usual = q.price, list = DM.SellPrice(q, true), reason = q.reason, cut = Sn.Cut(ah),
    pct = Sn.DefaultPct(), perDay = perDay }
end

-- What you have of an item. Bought units count at once: they wait in the mail, which Held reads only once it is opened.
local function heldOf(itemID, now)
  return (A.SniperPicks.Held(itemID, nil, now) or 0) + A.Inventory.Due(A.DB.Get(), itemID, now)
end

local function count(itemID, qty, now)
  A.Inventory.AddDue(A.DB.Get(), A.Util.Char(), itemID, qty, now)
  memo = nil -- its views say what is held
end

-- Units a flip may still hold: F.DAYS of sales (one when unknown) less what you have, with what a purchase
-- still without an answer may bring. Returns it and what you have.
local function capOf(m, now)
  local held = heldOf(m.itemID, now) + A.MassBuy.Late(m.itemID)
  local day = m.perDay and m.perDay > 0 and math.max(1, math.floor(m.perDay * F.DAYS + 0.5)) or 1
  return math.min(A.MassBuy.MAX_QTY, math.max(0, day - held)), held
end

local function budget()
  local b, c = A.Sniper.Budget(), A.Sniper.SpendCap()
  if b and c then return math.min(b, c) end
  return b or c
end

local function runOf(itemID)
  local st = A.MassBuy.Status()
  if st.owner == F.OWNER and st.itemID == itemID then return st end
end

-- The buy share is not what it was when m was read.
local function moved(m) return A.Sniper.DefaultPct() ~= m.pct end

-- The check of an item while it stands. A changed buy share ends it, but not a purchase already sent or made.
local function resultOf(itemID, now)
  local r = results[itemID]
  if not r then return nil end
  local st = runOf(itemID)
  local active = st and st.active
  if moved(r.m) and (active and st.step ~= "sent" or not active and not r.done) then return nil end
  if active or now - r.t <= (A.Sniper.Ready() and F.FRESH or F.FRESH_AWAY) then return r end
end

-- What an unchecked item looks like from the last scan: kind and why.
local function judge(v, q)
  if not v.list then return "skip", q.reason or "noPrice" end
  if not (v.current and v.age == 0) then return "skip", "old" end
  if v.perDay == 0 then return "skip", "idle" end
  if v.cap <= 0 then return "skip", "held" end
  if v.current > v.max * F.NEAR then return "skip", "dear" end
  if v.current > v.max then return "wait" end
  if q.flooded or q.held then return "skip", "falling" end
  if (q.gap or 0) > 0 then return "skip", "gap" end
  return "check"
end

function F.View(itemID, now)
  now = now or time()
  local r, st = resultOf(itemID, now), runOf(itemID)
  local m = r and r.m or market(itemID, now)
  local v = { itemID = itemID, kind = "skip", why = "noPrice" }
  if st then v.note, v.bad = st.note, st.bad end
  if not m then return v end
  local q = m.q
  v.market, v.usual, v.perDay, v.volume, v.age, v.list = m, m.usual, m.perDay, q.volume, q.age, m.list
  v.current = q.current
  v.max = F.MaxPrice(m, m.list)
  v.cap, v.held = capOf(m, now)
  if r then
    v.plan, v.t, v.kind, v.why, v.done = r.plan, r.t, r.plan.verdict, r.plan.why, r.done
    v.current = r.plan.low or v.current
    if r.plan.list then v.list = r.plan.list end
    v.max = r.plan.max
    if st and st.active and st.bought > 0 then v.bought, v.spent, v.done = st.bought, st.spent, nil end
  else
    v.kind, v.why = judge(v, q)
  end
  v.each = v.list and v.current and A.Market.AfterCut(v.list, nil, m.cut) - v.current or nil
  return v
end

-- What one post of qty units puts down as a deposit (24 h), nil when unknown.
function F.Deposit(itemID, qty)
  local V, m = A.Verdict, market(itemID, time())
  if not m then return nil end
  local each = V.Deposit(V.LearnedDeposits(A.DB.Get().postings)[itemID], A.History.VendorPrice(itemID),
    A.SellChance.HORIZON_DURATION, m.ah, qty)
  return each and math.floor(each * qty + 0.5) or nil
end

-- ## The list ------------------------------------------------------------------------------------------------

local function isID(id) return type(id) == "number" and id > 0 end

-- Deals of the last scan, the most profit first.
local function deals(now)
  local P, s = A.SniperPicks, A.DB.Get().settings or {}
  local floor = A.Market.MinDealProfit(s)
  local out = {}
  local function add(rows, least)
    for _, r in ipairs(rows) do
      local v = F.View(r.itemID, now)
      if v.plan or v.kind == "check" then
        local units = math.max(1, math.min(v.cap, math.floor((r.volume or 0) * F.CHEAP_SHARE)))
        local worth = (v.each or 0) * units
        if v.plan or worth >= math.max(1, least) then out[#out + 1] = { itemID = r.itemID, view = v, worth = worth, row = r } end
      end
    end
  end
  add((P.Shown()), floor)
  local n = #out
  add(P.Small(), math.max(floor, F.MIN_DEAL))
  table.sort(out, function(a, b)
    if a.worth ~= b.worth then return a.worth > b.worth end
    return a.itemID < b.itemID
  end)
  local kept, risky = {}, A.Trust.ShowRisky(s)
  for _, d in ipairs(out) do
    if #kept >= F.LIST_MAX then break end
    local t = d.row.trust or P.Trust(d.row, now)
    if risky or not (t and t.level == "low") then
      d.view.trust = t
      kept[#kept + 1] = d
    end
  end
  return kept, n
end

-- The scan's items near the max price that would be a deal at it, the closest first, at most OTHER_MAX, none in seen.
local function nearDeals(now, seen)
  local P, s = A.SniperPicks, A.DB.Get().settings or {}
  local least, risky = math.max(1, A.Market.MinDealProfit(s), F.MIN_DEAL), A.Trust.ShowRisky(s)
  local out = {}
  for _, r in ipairs(P.Near()) do
    if #out >= F.OTHER_MAX then break end
    local v = not seen[r.itemID] and F.View(r.itemID, now)
    if v and v.kind == "wait" and not v.plan then
      local units = math.max(1, math.min(v.cap, math.floor((r.volume or 0) * F.CHEAP_SHARE)))
      if (A.Market.AfterCut(v.list, nil, v.market.cut) - v.max) * units >= least then
        local t = P.Trust(r, now)
        if risky or not (t and t.level == "low") then
          v.trust = t
          out[#out + 1] = { itemID = r.itemID, view = v, worth = v.current / v.max }
        end
      end
    end
  end
  return out
end

-- Item ids you watch, then the ones you flipped, the most flipped first.
local function ownItems(db)
  local out, seen = {}, {}
  local function add(id)
    if isID(id) and not seen[id] and #out < F.OWN_MAX and not A.IgnoredItems.Is(db, id) then
      seen[id] = true
      out[#out + 1] = id
    end
  end
  for _, k in ipairs(A.Market.WatchItems(db.settings)) do add(tonumber(k)) end
  local flipped = {}
  for _, it in pairs(A.Flips.Matched(db).byItem or {}) do
    if isID(it.itemID) then flipped[#flipped + 1] = it end
  end
  table.sort(flipped, function(a, b)
    if (a.flips or 0) ~= (b.flips or 0) then return (a.flips or 0) > (b.flips or 0) end
    return a.itemID < b.itemID
  end)
  for _, it in ipairs(flipped) do add(it.itemID) end
  return out
end

local function base(now)
  local db, P = A.DB.Get(), A.SniperPicks
  local list = deals(now)
  local seen, near, no = {}, {}, {}
  for _, d in ipairs(list) do seen[d.itemID] = true end
  for _, id in ipairs(ownItems(db)) do
    if not seen[id] then
      local v = F.View(id, now)
      if v.usual then
        seen[id] = true
        local d = { itemID = id, view = v, worth = v.max > 0 and v.current and v.current / v.max or math.huge }
        if v.kind == "check" or v.kind == "buy" then list[#list + 1] = d
        elseif v.kind == "wait" then near[#near + 1] = d
        else no[#no + 1] = d end
      end
    end
  end
  local function byPrice(a, b)
    if a.worth ~= b.worth then return a.worth < b.worth end
    return a.itemID < b.itemID
  end
  table.sort(near, byPrice)
  -- the scan's have rows of their own: neither they nor what you follow crowd out the other
  for i = #near, F.OTHER_MAX + 1, -1 do seen[near[i].itemID] = nil; near[i] = nil end
  for _, d in ipairs(nearDeals(now, seen)) do seen[d.itemID] = true; near[#near + 1] = d end
  table.sort(near, byPrice)
  table.sort(no, byPrice)
  return { list = list, near = near, no = no, seen = seen, small = P.Small() }
end

function F.Groups(now)
  now = now or time()
  local g = { check = {}, wait = {}, skip = {} }
  if not (A.DB.ready and A.Modules.On("sniper")) then return g end
  local shown, small = A.SniperPicks.Shown(), A.SniperPicks.Small()
  -- shown[1], not shown: P.Shown filters into a new table on every call
  local sig = table.concat({ tostring(A.DB.Get()), A.Data.version, tostring((A.History.Stamp())), math.floor(now / 60),
    tostring(shown[1]), #shown, tostring(small), #small, tostring(A.Sniper.Ready()) }, ":")
  if not (memo and memo.sig == sig) then memo = base(now); memo.sig = sig end
  local skips = 0
  local function put(d, checked)
    local v = checked and F.View(d.itemID, now) or d.view
    v.trust = v.trust or d.view and d.view.trust
    local k = v.kind == "buy" and "check" or v.kind
    if v.done then k = "check" end
    if k == "skip" and not v.plan then
      if skips >= F.OTHER_MAX then return end
      skips = skips + 1
    end
    table.insert(g[k], { itemID = d.itemID, view = v })
  end
  for _, d in ipairs(memo.list) do put(d, results[d.itemID] ~= nil) end
  -- what was checked this session and is on no list (an item picked elsewhere)
  local extra = {}
  for id in pairs(results) do if not memo.seen[id] and resultOf(id, now) then extra[#extra + 1] = id end end
  table.sort(extra)
  for _, id in ipairs(extra) do put({ itemID = id }, true) end
  for _, d in ipairs(memo.near) do put(d, results[d.itemID] ~= nil) end
  for _, d in ipairs(memo.no) do put(d, results[d.itemID] ~= nil) end
  return g
end

-- ## The run --------------------------------------------------------------------------------------------------

-- The next deal with no check: one worth checking, else one near the max price; from the one after itemID on, then from
-- the top.
local function nextDeal(itemID, now)
  local groups = F.Groups(now)
  for _, rows in ipairs({ groups.check, groups.wait }) do
    local at = 0
    for i, d in ipairs(rows) do if d.itemID == itemID then at = i end end
    for i = 1, #rows do
      local d = rows[(at + i - 1) % #rows + 1]
      if d.itemID ~= itemID and not resultOf(d.itemID, now) then return d.itemID end
    end
  end
end

-- Is the run at a step that needs no plan, or does its plan still stand? If not, a press checks again.
local function follows(st, now)
  local s = st.step
  return s ~= "search" and s ~= "buy" and s ~= "confirm" or resultOf(st.itemID, now) ~= nil
end

function F.Step(itemID)
  local now = time()
  local st = runOf(itemID)
  if st and st.active and follows(st, now) then
    local s = st.step
    if s == "search" then return "check" end
    if s == "waiting" then return "busy" end
    if s == "buy" then return s, st.next end
    if s == "confirm" then return s, st.quote end
    return s
  end
  if not resultOf(itemID, now) then
    local m = market(itemID, now)
    if m and F.MaxPrice(m, m.list) >= 1 then return "check" end
  end
  local id = nextDeal(itemID, now)
  if id then return "next", id end
  return results[itemID] and "check" or nil
end

-- The most the run may pay for a unit now; 0 when its plan takes units over that.
local function limit(itemID)
  local m, r = market(itemID, time()), results[itemID]
  local plan = r and r.plan
  local max = m and F.MaxPrice(m, plan and plan.list or m.list) or 0
  return plan and (plan.top or 0) > max and 0 or max
end

local function check(itemID)
  local now = time()
  local m = market(itemID, now)
  local max = m and F.MaxPrice(m, m.list) or 0
  if max < 1 then return false, L["No usual price for this item yet."] end
  local cap = capOf(m, now)
  return A.MassBuy.Start({ itemID = itemID, qty = math.max(1, cap), max = max, owner = F.OWNER, plain = true,
    limit = function() return limit(itemID) end })
end

function F.Press(itemID)
  local MB = A.MassBuy
  local step, info = F.Step(itemID)
  if not step then return false, L["No deal to check."] end
  if step == "next" then return true, "next", info end
  if not A.Sniper.Ready() then return false, A.Modules.On("sniper") and L["AH is closed"] or L["Sniper is off"] end
  local st = MB.Status()
  if (st.active or st.ended == "none") and st.owner ~= F.OWNER then return false, L["Stop the Mass buy run first."] end
  if runOf(itemID) and st.active and follows(st, time()) then return MB.Press(F.OWNER) end
  return check(itemID)
end

-- The answer of a check: the plan, and the run follows it (or ends).
local function settle(st)
  local now = time()
  local id = st.itemID
  local m = market(id, now)
  if not m then return end
  local r = results[id]
  if not (r and st.bought > 0) then r = { cap = (capOf(m, now)) } end
  local cap = math.max(0, r.cap - st.bought)
  r.t, r.m = now, m
  local plan = F.Choose(m, st.book or {}, { cap = cap, budget = budget(), commodity = st.commodity, truncated = st.full == false })
  if plan.why == "none" and (st.versions or 0) > 0 then plan.why = "version" end
  r.plan = plan
  results[id] = r
  if plan.qty > 0 then A.MassBuy.Revise(plan.qty, plan.top) else A.MassBuy.Stop() end
end

-- Bought through the Sniper itself (a row's Buy, Buy next): held from now on, and a plan made before it is over. Mass
-- buy's purchases go through the Sniper too, untagged, and are counted below.
A.Sniper.OnUpdate(function(kind, _, p)
  if kind ~= "bought" or not p or p.hit and p.hit.untagged then return end
  count(p.itemID, p.qty or 1, time())
  results[p.itemID] = nil
  fire("held")
end)

A.MassBuy.OnUpdate(function(kind, purchase)
  local st = A.MassBuy.Status()
  if kind == "bought" or kind == "late" then count(purchase.itemID, purchase.qty or 0, time()) end
  if kind == "late" and purchase.run.owner == F.OWNER then
    local id, r = purchase.itemID, results[purchase.itemID]
    if r and not runOf(id) then
      local done = r.done or { qty = 0, spent = 0 }
      r.t, r.done = time(), { qty = done.qty + (purchase.qty or 0), spent = done.spent + (purchase.totalPrice or 0) }
    end
  end
  if st.owner ~= F.OWNER then return end
  local r = results[st.itemID]
  if kind == "results" then settle(st)
  elseif kind == "bought" and r then
    r.t, r.done = time(), { qty = st.bought, spent = st.spent }
  end
  fire(kind)
end)
