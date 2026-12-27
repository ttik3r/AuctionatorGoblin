-- The Sold / day column of Sniper > Deals and Flips (AGB-707): units sold a day with a word for the pace, "-" when
-- nothing tells, sortable, explained by the header's tooltip and spelled out with its confidence on the row's.
local A_ID, B_ID = 2771, 2772
local USUAL, DIP = 280000, 150000

local function plain(P, s) return P.Ids.plain(s or "") end

local function rowOf(P, list, id)
  for _, c in ipairs(P.all({ kind = "Button", within = list.frame })) do
    if c.f.data and c.f.data.itemID == id then return c.f end
  end
end

local function header(list, key)
  for i, c in ipairs(list.columns) do if c.key == key and not list.off[i] then return list.headers[i], i end end
end

local function pace(P, list, id)
  local row, _, i = rowOf(P, list, id), header(list, "perDay")
  return row and i and plain(P, row.cells[i].fs:GetText())
end

-- An hourly scan ring of n + 1 scans (ScanDiff), `share` of the units gone by each next one.
local function ring(units, share, n)
  local r, now = {}, time()
  for i = 0, n do
    r[#r + 1] = { now - (n - i) * 3600, math.floor(units + 0.5), 100 + i }
    units = units * (1 - share)
  end
  return r
end

-- The number and the word of a cell, checked against each other.
local function checkCell(P, text)
  local n, word = (text or ""):match("^([%d%.]+) (%a+)$")
  n = tonumber(n)
  if not P.expect(n, "the cell gives units a day and a word", text) then return end
  P.eq(word, n >= 100 and "Busy" or n >= 10 and "Steady" or n >= 1 and "Patchy" or "Rare", "the word fits the number")
  P.expect(n > 0, "and some sell")
end

local function checkList(P, list, what)
  P.step(what .. ": the scanned item shows its sales a day, the other one is unknown")
  local known = pace(P, list, A_ID)
  checkCell(P, known)
  P.eq(pace(P, list, B_ID), "-", "nothing tells how fast the other sells: unknown, not 0")
  P.look(what .. " with Sold / day")

  P.step(what .. ": the row's tooltip spells it out")
  local tip = plain(P, P.hover(rowOf(P, list, A_ID)))
  P.expect(tip:find("Sold / day", 1, true) and tip:find(known:gsub(" ", ", "), 1, true), "the units and the word", tip)
  P.expect(tip:find("high", 1, true), "and how sure it is", tip)
  P.expect(tip:find("Sell chance in 24h", 1, true), "and the sell chance", tip)
  P.unhover()
  tip = plain(P, P.hover(rowOf(P, list, B_ID)))
  P.expect(tip:find("unknown", 1, true) and not tip:find("Sell chance", 1, true), "the other says unknown and gives no chance", tip)
  P.unhover()

  P.step(what .. ": the header explains the words and sorts")
  local h = header(list, "perDay")
  tip = plain(P, P.hover(h))
  P.expect(tip:find("Busy from 100, Steady from 10, Patchy from 1", 1, true), "the header's tooltip has the thresholds", tip)
  P.unhover()
  for _ = 1, 2 do
    P.click(h)
    P.eq(list.sortKey, "perDay", "sorted by sales a day")
    P.expect((select(2, rowOf(P, list, A_ID):GetCenter())) > (select(2, rowOf(P, list, B_ID):GetCenter())), "the unknown one stays last")
  end
end

return {
  name = "agb-707-sales-day",
  title = "A Sniper player reads how many of a deal or a flip sell a day, and sorts by it",
  covers = { "agb-707-sales-day" },
  features = { "Goblinomics tools" },
  boot = { pro = true },
  run = function(P)
    local A, D, db = P.A, P.PG.data, P.db()
    local day = A.Market.DayOf(time())
    P.game("the player keeps to buying", function()
      for _, m in ipairs({ "disenchant", "vendor", "crafts" }) do A.Modules.Set(m, false) end
    end)
    P.emptyMarket()
    P.game("two items are cheap today and dear on Blackwater; one of them has a day of scans", function()
      local today = D.today()
      db.candlesBW = {}
      db.settings.sniperShowRisky = true
      for _, id in ipairs({ A_ID, B_ID }) do
        local key, h = tostring(id), {}
        for ago = 14, 0, -1 do
          local low = ago == 0 and DIP or USUAL
          h[#h + 1] = { rawDay = today - ago, minSeen = low, maxSeen = low, available = 40 }
        end
        D.hist[key], D.cur[key] = h, DIP
        Auctionator.Database.db[key] = { m = DIP }
        db.candles[key], db.candlesBW[key] = {}, {}
        for d = 0, 3 do
          local home = d == 0 and DIP or USUAL
          db.candles[key][day - d] = { o = home, h = home, l = home, c = home, n = 3, a = 40 }
          db.candlesBW[key][day - d] = { o = 90000, h = 90000, l = 90000, c = 90000, n = 3, a = 12 }
        end
      end
      db.scanDiff = db.scanDiff or {}
      db.scanDiff[A.ScanDiff.House()] = { [A_ID] = ring(200, 0.03, 16) }
      A.ScanDiff.version = A.ScanDiff.version + 1
      A.History.Bump()
      for _, cb in ipairs(D.dbCallbacks) do cb() end
      A.Data.Changed()
    end)
    P.wait(65)
    P.open("snipe")
    local dp = P.view().pages.goldmaking
    P.click(dp.picksChip)
    if P.expect(rowOf(P, dp.plist, A_ID) and rowOf(P, dp.plist, B_ID), "both are deals") then checkList(P, dp.plist, "Deals") end

    P.step("the Flips view")
    P.click(dp.flipsChip)
    if P.expect(rowOf(P, dp.flist, A_ID) and rowOf(P, dp.flist, B_ID), "both are flips") then checkList(P, dp.flist, "Flips") end
  end,
}
