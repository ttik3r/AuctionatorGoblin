-- AGB-688: Plan frees gold from what the character holds: sell to a vendor what a vendor pays more for (or what Results
-- says to stop posting), list or relist what sat past its selling window, with a Stock chip, the freed gold added to the
-- amount, Open in Bags on a row, and nothing the player keeps.
local HALBERD, THORIUM, GOLDBAR = 15760, 12359, 3577

local function planView(P) return P.view().pages.goldmaking.planView end
-- itemID -> the Free up gold action of the plan on screen
local function stock(P)
  local out = {}
  for _, a in ipairs(planView(P).result.actions) do
    if a.kind == "stock" then out[a.itemID] = a end
  end
  return out
end

local function rowOf(P, list, a)
  local function find()
    for _, c in ipairs(P.all({ kind = "Button", within = list.frame })) do
      local d = c.f.data
      if d and (d == a or d.action == a) then return c.f end
    end
  end
  for _ = 1, 200 do P.wheel(list.frame, 1) end
  local r = find()
  for _ = 1, 200 do
    if r then break end
    P.wheel(list.frame, -1)
    r = find()
  end
  return r
end

local function bagRow(P, id)
  local function find()
    for _, col in ipairs(P.view().pages.bags.columns.cols) do
      for _, r in ipairs(col.rows) do
        if r:IsVisible() and r.e and r.e.it and r.e.it.itemID == id then return r end
      end
    end
  end
  local r = find()
  if r then return r end
  for _, c in ipairs(P.view().pages.bags.columns.cols) do
    for _ = 1, 60 do
      P.wheel(c.frame, -1)
      r = find()
      if r then return r end
    end
    for _ = 1, 60 do P.wheel(c.frame, 1) end
  end
end

-- The way the Bags page sells an item: the action of the group that lists it.
local function wayOf(P, id)
  local SA = P.A.SellAdvisor
  for _, g in ipairs(SA.state.result and SA.state.result.groups or {}) do
    if g.action ~= SA.KEEP then
      for _, it in ipairs(g.items) do if it.itemID == id then return g.action end end
    end
  end
end

return {
  name = "agb-688-plan-free-gold",
  title = "A player frees gold in Plan from what they hold: sells to a vendor, lists or relists, and keeps what they marked",
  covers = { "agb-688-plan-free-gold" },
  features = { "Goblinomics tools" },
  boot = { pro = true },
  run = function(P)
    local A = P.A
    local U = A.Util
    local function money(c) return P.Ids.plain(U.CoinsShort(U.Round(c))) end
    local function screen() return (P.text():gsub("%s+", " ")) end
    local function says(s, why) P.expect(screen():find((s:gsub("%s+", " ")), 1, true), why, s) end

    P.step("open Plan: stock to free is there, with its chip and the freed gold in the summary")
    P.open("bags")
    P.wait(4)
    P.open("plan")
    P.wait(3)
    local pv = planView(P)
    local got = stock(P)
    local halberd, goldbar = got[HALBERD], got[GOLDBAR]
    if not P.expect(halberd and goldbar, "Plan has the halberd and the gold bars") then return end
    P.eq(halberd.way, "vendor", "a vendor pays more for the halberd than the AH")
    P.eq(goldbar.way, "relist", "gold bars came back from the AH")
    P.eq(goldbar.label, "Relist", "so the row says Relist")
    local listed, vendored, n, freed = 0, 0, 0, 0
    for id, a in pairs(got) do
      n = n + 1
      if a.way == "vendor" then vendored = vendored + 1; freed = freed + a.frees end
      if a.label == "List" then listed = listed + 1 end
      local way = wayOf(P, id)
      if way and not (a.way == "vendor" and a.stop) then
        P.eq(a.way == "vendor" and "vendor" or "ah", way, "item " .. id .. ": Plan says what the Bags page says")
      end
    end
    P.expect(listed > 0 and vendored > 0, "both List and Sell to a vendor rows", listed)
    P.expect(P.Ids.plain(pv.chips.stock:GetText()):find("^Stock %d+"), "a Stock chip with its count", pv.chips.stock:GetText())
    P.eq(pv.result.freed, freed, "the freed gold is what the vendor sales bring")
    P.eq(pv.result.amount, GetMoney(), "the box is empty: the plan starts from the gold on hand")
    says(money(freed) .. " freed", "the summary says how much is freed")

    P.step("the gold a vendor sale frees is added to the amount")
    P.type(pv.box.edit, "1g", { enter = true })
    P.wait(1)
    local sum = 0
    for _, v in pairs(stock(P)) do sum = sum + (v.frees or 0) end
    P.eq(pv.result.amount, 10000, "the typed 1g")
    P.expect(sum > 0 and pv.result.freed == sum, "plus what the vendor sales free", pv.result.freed)
    says("of " .. money(10000 + sum) .. " in", "the summary plans with both")
    P.type(pv.box.edit, "", { enter = true })
    P.wait(1)

    P.step("a row says what to do, and Open in Bags shows the item")
    goldbar = stock(P)[GOLDBAR]
    local row = rowOf(P, pv.list, goldbar)
    if P.expect(row, "the gold bar row") then
      P.click(row)
      says("Relist", "the detail names the action")
      says("10 in the mail", "and the units that wait in the mail")
      P.look("plan stock row selected")
    end
    halberd = stock(P)[HALBERD]
    row = rowOf(P, pv.list, halberd)
    if P.expect(row, "the halberd row") then
      P.click(row)
      says("Sell to a vendor", "the detail names the action")
      P.see("Open in Bags")
      P.click(pv.go)
      P.wait(2)
      P.expect(P.view().pages.bags.frame:IsVisible(), "the Bags page is on screen")
      P.expect(bagRow(P, HALBERD), "with the halberd in its list")
    end

    P.step("an item marked Keep on Bags never shows")
    P.rightClick(bagRow(P, HALBERD))
    P.pick("Keep this item")
    P.wait(2)
    P.open("plan")
    P.wait(3)
    P.eq(stock(P)[HALBERD], nil, "the kept halberd is not in the plan")

    P.step("an item on Results' Stop posting list goes to the vendor")
    pv = planView(P)
    P.expect(not stock(P)[THORIUM] or stock(P)[THORIUM].way == "relist", "thorium bars are not for the vendor yet")
    P.game("thorium postings lose more in deposits than they earn", function()
      local db, U2 = P.db(), A.Util
      for i = 1, 6 do
        db.failures[#db.failures + 1] = { id = 900000 + i, postingId = 900000 + i, itemID = THORIUM, itemName = "Thorium Bar",
          char = U2.Char(), ah = "faction", kind = "expired", qty = 1, t = time() - i * 3600, depositLost = 10000000 }
      end
      A.Data.Changed()
      A.ItemStats.Invalidate()
    end)
    P.open("ledger")
    P.open("plan")
    P.wait(3)
    local thorium = stock(P)[THORIUM]
    if P.expect(thorium, "thorium bars are in the plan") then
      P.eq(thorium.way, "vendor", "sold to a vendor, though the AH pays more per bar")
      pv = planView(P)
      row = rowOf(P, pv.list, thorium)
      if P.expect(row, "its row") then
        P.click(row)
        says("Stop posting:", "and the row says why")
      end
    end

    P.step("the Stock chip hides them all")
    pv = planView(P)
    P.click(pv.chips.stock)
    P.wait(1)
    P.eq(next(stock(P)), nil, "no stock action")
    P.eq(pv.result.freed, 0, "and nothing freed")
    P.expect(not screen():find(" freed", 1, true), "nor said in the summary")
    P.click(pv.chips.stock)
    P.wait(1)
    P.expect(stock(P)[GOLDBAR], "chip on: back")
  end,
}
