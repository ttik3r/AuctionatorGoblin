-- The lowest price of each hour of the last 24 (AGB-727), for the Flip tab's strip. Written after each scan that
-- Recorder/ScanDiff.lua reads, for its tracked items and the deals of the Sniper's last walk: Auctionator keeps one
-- price a day, so this is the only place that knows the hours.
--
-- AGB_DB.priceHours[house][itemID] = "hour;low,low,...": hour is the newest one (time / 3600), its low last, one field
-- per hour before it back to the first one seen (at most HOURS); an hour with no scan is empty. house: ScanDiff.House().
--
-- API
--   AddScan(db, house, agg, tracked, now)   the lows of a scan. agg: { [itemID] = { p = lowest price } }. In a full house the
--                          tracked items and the deals take the place of the rest; the small deals get what is left
--   Add(db, house, agg, ids, now)           the same for the items of ids ({ [itemID] = true }) alone
--   Read(entry, now)       HOURS cells, now last: copper, or false for an hour with no scan
--   Get(itemID, ah, now)   Read of the item at an AH, nil when none of its hours has a price
--   Prune(db, now)         drops the items with no price in the last HOURS hours
local A = AGB
local PH = {}
A.PriceHours = PH

PH.HOURS = 24
PH.MAX_ITEMS = 1500 -- a house; about 150 bytes each

local function hourOf(t) return math.floor(t / 3600) end

function PH.Read(entry, now)
  local out = {}
  for i = 1, PH.HOURS do out[i] = false end
  local newest, list = tostring(entry):match("^(%d+);([%d,]*)$")
  if not newest then return out end
  local vals = {}
  for v in (list .. ","):gmatch("(%d*),") do vals[#vals + 1] = tonumber(v) or false end
  local shift = hourOf(now) - tonumber(newest) -- hours since the newest one
  for i = 1, #vals do
    local cell = PH.HOURS - shift - (#vals - i)
    if cell >= 1 and cell <= PH.HOURS then out[cell] = vals[i] end
  end
  return out
end

local function write(cells, now)
  local first
  for i = 1, PH.HOURS do if cells[i] then first = i; break end end
  if not first then return nil end
  local vals = {}
  for i = first, PH.HOURS do vals[#vals + 1] = cells[i] and string.format("%d", cells[i]) or "" end
  return hourOf(now) .. ";" .. table.concat(vals, ",")
end

local function pruneHouse(items, now)
  local n = 0
  for id, entry in pairs(items) do
    local newest = tonumber(tostring(entry):match("^(%d+);"))
    if not newest or hourOf(now) - newest >= PH.HOURS then items[id] = nil else n = n + 1 end
  end
  return n
end

function PH.Prune(db, now)
  for house, items in pairs(type(db.priceHours) == "table" and db.priceHours or {}) do
    if type(items) ~= "table" or pruneHouse(items, now) == 0 then db.priceHours[house] = nil end
  end
end

function PH.Add(db, house, agg, ids, now)
  if type(db.priceHours) ~= "table" then db.priceHours = {} end
  local items = db.priceHours[house]
  if type(items) ~= "table" then items = {}; db.priceHours[house] = items end
  local n = pruneHouse(items, now)
  for id in pairs(ids) do
    local p = agg[id] and agg[id].p
    if p and p > 0 and (items[id] or n < PH.MAX_ITEMS) then
      if not items[id] then n = n + 1 end
      local cells = PH.Read(items[id], now)
      cells[PH.HOURS] = math.min(cells[PH.HOURS] or p, p)
      items[id] = write(cells, now)
    end
  end
end

function PH.AddScan(db, house, agg, tracked, now)
  if not A.Modules.On("sniper") then return end
  local first, small = A.SniperPicks.WalkIDs()
  for id in pairs(tracked) do first[id] = true end
  local items = type(db.priceHours) == "table" and db.priceHours[house]
  if type(items) == "table" then
    local n = pruneHouse(items, now)
    for id in pairs(first) do if agg[id] and not items[id] then n = n + 1 end end
    for id in pairs(items) do
      if n <= PH.MAX_ITEMS then break end
      if not first[id] then items[id] = nil; n = n - 1 end
    end
  end
  PH.Add(db, house, agg, first, now)
  PH.Add(db, house, agg, small, now)
end

function PH.Get(itemID, ah, now)
  local db = A.DB.ready and A.DB.Get()
  local items = db and type(db.priceHours) == "table" and db.priceHours[A.ScanDiff.House(ah)]
  if not (items and items[itemID]) then return nil end
  local cells = PH.Read(items[itemID], now or time())
  for i = 1, PH.HOURS do if cells[i] then return cells end end
  return nil
end
