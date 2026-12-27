-- Flip pane (AGB-727): the AH panel's Flip tab (Goblinomics, Sniper module on). The deals of the last scan on top, in
-- groups that fold; under them the plan of the selected one: 1 buy, 2 list, 3 profit, the deposit, how fast it sells and
-- the lowest price of each of the last 24 hours. One button does the next step (Ledger/Flip.lua): check the price, buy,
-- confirm, then on to the next deal. The button and the Mass buy key are the only presses; the wheel scrolls the list.
-- A deal shows a quantity and totals only once checked: a scan does not know how many units sit at each price.
local A = AGB
local UI = A.UI
local L = A.L
local S = UI.Skin
local U = A.Util
local F = A.Flip

local PAD, ICON, NUM_W = 8, 28, 16
local MAX_ROWS = 40
local CELL_H = 18
-- fixed colours, as the rest of the panel (Blizzard's look whatever the addon's skin)
local GREEN, RED, GREY, WHITE, GOLD, ORANGE = "|cff40ff40", "|cffff6060", "|cff9d9d9d", "|cffffffff", "|cffffd100", "|cffff8040"

local GROUPS = { { "check", L["Worth checking"] }, { "wait", L["Near the max price"] }, { "skip", L["Not now"] } }
-- why a deal is passed over: { on its row, in the plan }
local WHY = {
  held = { L["held"], L["You hold a day of sales already."] },
  idle = { L["no sales"], L["None sold between your scans."] },
  version = { L["other versions"], L["Only other versions are listed."] },
  none = { L["none listed"], L["Nobody else sells it now."] },
  dear = { L["too dear"], L["It costs too much to resell."] },
  gold = { L["no gold"], L["One costs more than you may spend."] },
  margin = { L["no profit"], L["Listings in the way leave no profit."] },
  falling = { L["falling"], L["The low price looks like the new price."] },
  gap = { L["unsure"], L["No scan yesterday: too unsure to buy."] },
  old = { L["not seen"], L["Not in today's scan."] },
  stale = { L["not seen"], L["Not in today's scan."] },
  volatile = { L["unsteady"], L["Its price jumps too much to plan on."] },
  other = { L["no price"], L["Too few days of prices."] },
}
local TRUST = { high = GREEN .. L["high confidence"] .. "|r", medium = GOLD .. L["medium confidence"] .. "|r", low = RED .. L["low confidence"] .. "|r" }

local function coins(v) return U.CoinsShort(math.floor((v or 0) + 0.5)) end
local function plus(v)
  v = math.floor((v or 0) + 0.5)
  if v > 0 then return GREEN .. "+" .. U.CoinsShort(v) .. "|r" end
  return (v < 0 and RED or GREY) .. U.CoinsShort(v) .. "|r"
end
local function why(v) return WHY[v.why] or WHY.other end

local function fs(parent, font, justify)
  local t = parent:CreateFontString(nil, "OVERLAY", font)
  t:SetJustifyH(justify or "LEFT")
  t:SetWordWrap(false)
  return t
end

local function pace(perDay)
  if perDay >= 100 then return L["Busy"] end
  if perDay >= 10 then return L["Steady"] end
  if perDay >= 1 then return L["Patchy"] end
  return L["Rare"]
end

local function span(hours)
  if hours < 1 then return L["under an hour"] end
  if hours < 48 then return L["about %dh"]:format(math.floor(hours + 0.5)) end
  return L["about %dd"]:format(math.floor(hours / 24 + 0.5))
end

-- parent: the AH panel; bar: its bottom button bar; desc: the section line under the panel's heading.
function UI.CreateFlipPane(parent, bar, btnH, desc)
  local pane = { folded = {}, top = 0 } -- folded[group]: what the player last chose for it
  local f = CreateFrame("Frame", nil, parent)
  f:Hide()
  pane.frame = f
  local sel, selTrust, msg -- the selected item and its trust; the last press's refusal
  local rows, lines = {}, {} -- the row frames; what the list holds: { group, n } or { itemID, view }

  -- ## The list
  local list = CreateFrame("Frame", nil, f)
  list:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
  pane.list = list
  local thumb = list:CreateTexture(nil, "OVERLAY")
  thumb:SetColorTexture(1, 0.82, 0, 0.45)
  thumb:SetWidth(3)
  thumb:Hide()
  local empty = fs(list, "GameFontDisableSmall") -- why no deal is worth checking, above the rows
  empty:SetPoint("TOPLEFT", list, "TOPLEFT", PAD, -4)
  empty:SetPoint("TOPRIGHT", list, "TOPRIGHT", -PAD, -4)
  empty:SetWordWrap(true)
  pane.empty = empty

  local function addToList(d)
    local H, name = A.History, A.Market.NameOf(d.itemID)
    if not H.CanCreateShoppingList() then return A.Print(L["Auctionator Lists are not available"]) end
    if not name then return A.Print(L["item name not loaded"]) end
    local v = d.view
    local ok, err = H.AddToShoppingList(A.ListNames.SNIPER, { searchString = name, isExact = true,
      maxPrice = v.max and v.max > 0 and v.max or nil, quantity = v.plan and v.plan.qty > 0 and v.plan.qty or nil })
    if not ok then return A.Print(L["Auctionator List not saved: %s"]:format(tostring(err))) end
    A.Print(L["Added %s to \"%s\""]:format(name, A.ListNames.SNIPER))
  end

  local function rowClick(self, button)
    local d = self.d
    if d.group then
      pane.folded[d.group] = not d.folded
      return pane:Render()
    end
    if button == "RightButton" then
      if GameTooltip then GameTooltip:Hide() end
      return UI.OpenItemMenu(self, d.itemID)
    end
    if UI.TakeItemClick(d.itemID) then return end
    if IsControlKeyDown and IsControlKeyDown() then return UI.OpenItem(d.itemID) end
    if IsShiftKeyDown and IsShiftKeyDown() then return addToList(d) end
    if IsAltKeyDown and IsAltKeyDown() then
      local name = A.Market.NameOf(d.itemID)
      if not name then return A.Print(L["item name not loaded"]) end
      local ok, err = A.History.SearchExact({ name })
      if not ok then A.Print(L["can't search the AH: %s"]:format(tostring(err))) end
      return
    end
    pane:Select(d.itemID)
  end

  local function rowEnter(self)
    local d = self.d
    if not d or d.group then return end
    local tip = S.Tip(self, "ANCHOR_LEFT")
    if not tip then return end
    if not A.Tooltip.OwnRow(GameTooltip.SetHyperlink, GameTooltip, "item:" .. d.itemID) then tip:Title(A.Market.NameOf(d.itemID) or "?") end
    tip:Gap()
    if d.view.kind == "skip" then tip:Line(why(d.view)[2], nil, true) end
    tip:Hint("click", L["show its plan"])
    tip:Hint("alt", L["search the AH"])
    tip:Hint("shift", L["add %s to the Auctionator List \"%s\""]:format(L["it"], A.ListNames.SNIPER))
    tip:Hint("ctrl", L["open it in Auctionator Goblin"])
    tip:Hint("right", L["open the item menu"])
    tip:Show()
  end
  local function hideTip() if GameTooltip then GameTooltip:Hide() end end

  for i = 1, MAX_ROWS do
    local r = CreateFrame("Button", nil, list)
    r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    r.sel = r:CreateTexture(nil, "BACKGROUND")
    r.sel:SetAllPoints(r)
    r.sel:SetColorTexture(1, 0.82, 0, 0.16)
    r.icon = S.Icon(r, 16)
    r.icon:SetPoint("LEFT", r, "LEFT", PAD, 0)
    r.sign = r:CreateTexture(nil, "ARTWORK")
    r.sign:SetSize(12, 12)
    r.sign:SetPoint("LEFT", r, "LEFT", PAD - 2, 0)
    r.right = fs(r, "GameFontHighlightSmall", "RIGHT")
    r.right:SetPoint("RIGHT", r, "RIGHT", -PAD, 0)
    r.name = fs(r, "GameFontHighlightSmall")
    r.name:SetPoint("LEFT", r, "LEFT", PAD + 21, 0)
    r.name:SetPoint("RIGHT", r.right, "LEFT", -6, 0)
    r.head = fs(r, "GameFontNormalSmall")
    r.head:SetPoint("LEFT", r.sign, "RIGHT", 5, 0)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r:SetScript("OnClick", rowClick)
    r:SetScript("OnEnter", rowEnter)
    r:SetScript("OnLeave", hideTip)
    r:Hide()
    rows[i] = r
  end
  pane.rows = rows
  list:EnableMouseWheel(true)
  list:SetScript("OnMouseWheel", function(_, delta)
    pane.top = pane.top - delta * 3 -- Render keeps it in range
    pane:Render()
  end)

  -- ## The plan
  local plan = CreateFrame("Frame", nil, f)
  plan:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
  plan:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
  list:SetPoint("BOTTOMRIGHT", plan, "TOPRIGHT", 0, 2)
  pane.plan = plan
  local rule = plan:CreateTexture(nil, "ARTWORK")
  rule:SetHeight(1)
  rule:SetColorTexture(1, 0.82, 0, 0.35)
  rule:SetPoint("TOPLEFT", plan, "TOPLEFT", 4, 0)
  rule:SetPoint("TOPRIGHT", plan, "TOPRIGHT", -4, 0)
  local icon = S.Icon(plan, ICON)
  local name = fs(plan, "GameFontNormal")
  local verdict = fs(plan, "GameFontHighlightSmall")
  local age = fs(plan, "GameFontDisableSmall", "RIGHT")
  pane.name, pane.verdict = name, verdict
  local steps = {}
  for i = 1, 3 do
    local s = { box = plan:CreateTexture(nil, "BACKGROUND") }
    if i == 3 then s.box:SetColorTexture(0.1, 0.5, 0.15, 0.3) else s.box:SetColorTexture(0, 0, 0, 0.3) end
    s.num = fs(plan, "GameFontNormal", "CENTER")
    s.num:SetText(tostring(i))
    s.amount = fs(plan, i == 3 and "GameFontHighlight" or "GameFontHighlightSmall", "RIGHT")
    s.title = fs(plan, "GameFontHighlightSmall")
    s.sub = fs(plan, "GameFontDisableSmall")
    steps[i] = s
  end
  pane.steps = steps
  local deposit, sells = {}, {}
  for _, l in ipairs({ deposit, sells }) do
    l.value = fs(plan, "GameFontHighlightSmall", "RIGHT")
    l.label = fs(plan, "GameFontDisableSmall")
  end
  deposit.label:SetText(L["Deposit for 24h"])
  pane.deposit, pane.sells = deposit, sells
  local note = fs(plan, "GameFontHighlightSmall")
  note:SetWordWrap(true)
  pane.note = note

  -- ## The last 24 hours: one bar an hour, a dash for an hour with no scan
  local stripName = fs(plan, "GameFontDisableSmall")
  stripName:SetText(L["Last 24 hours"])
  local stripNow = fs(plan, "GameFontHighlightSmall", "RIGHT")
  local cells = {}
  for i = 1, A.PriceHours.HOURS do
    local c = CreateFrame("Frame", nil, plan)
    c.bg = c:CreateTexture(nil, "BACKGROUND")
    c.bg:SetAllPoints(c)
    c.bg:SetColorTexture(0, 0, 0, 0.3)
    c.bar = c:CreateTexture(nil, "ARTWORK")
    c.bar:SetPoint("BOTTOMLEFT", c, "BOTTOMLEFT", 1, 0)
    c.bar:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", -1, 0)
    c.dash = c:CreateTexture(nil, "ARTWORK")
    c.dash:SetHeight(1)
    c.dash:SetPoint("LEFT", c, "LEFT", 2, 0)
    c.dash:SetPoint("RIGHT", c, "RIGHT", -2, 0)
    c.dash:SetColorTexture(1, 1, 1, 0.25)
    c:EnableMouse(true)
    c:SetScript("OnEnter", function(self)
      local tip = S.Tip(self, "ANCHOR_TOP")
      if not tip then return end
      tip:Title(U.Ago((A.PriceHours.HOURS - i) * 3600))
      if self.price then tip:Data(L["Lowest"], coins(self.price)) else tip:Line(L["No scan in this hour"], nil, true) end
      tip:Show()
    end)
    c:SetScript("OnLeave", hideTip)
    cells[i] = c
  end
  pane.cells = cells
  local axisL, axisR = fs(plan, "GameFontDisableSmall"), fs(plan, "GameFontDisableSmall", "RIGHT")
  axisL:SetText(L["%sh ago"]:format(A.PriceHours.HOURS - 1))
  axisR:SetText(L["now"])
  local stripParts = { stripName, stripNow, axisL, axisR }

  -- ## The button on the panel's bar
  local btn = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
  btn:SetHeight(btnH)
  btn:SetPoint("LEFT", bar, "LEFT", 0, 0)
  btn:SetPoint("RIGHT", bar, "RIGHT", 0, 0)
  btn:SetText(L["Check price"])
  btn:Hide()
  pane.btn = btn
  btn:SetMotionScriptsWhileDisabled(true)
  btn:SetScript("OnEnter", function(self) -- only the key, when one is bound
    local key = GetBindingKey and GetBindingKey("AGB_MASS_BUY")
    if not key then return end
    local tip = S.Tip(self, "ANCHOR_TOP")
    if not tip then return end
    tip:Title(self:GetText() or ""):Line(L["Key: %s"]:format(key)):Show()
  end)
  btn:SetScript("OnLeave", hideTip)

  -- One step: the button or the key. "Check next" selects the next deal and searches it with the same press.
  function pane:Press()
    if not sel then return false end
    local ok, w, info = F.Press(sel)
    if w == "next" then
      sel = info
      self:Reveal(sel)
      ok, w, info = F.Press(sel)
    end
    msg = nil
    if w == "ask" then
      if UI.SniperAsk then UI.SniperAsk(info) end
    elseif not ok and type(w) == "string" and w ~= F.View(sel).note then msg = w end
    self:Render()
    return ok, w
  end
  btn:SetScript("OnClick", function() pane:Press() end)

  function pane:Select(itemID)
    sel, msg = itemID, nil
    self:Render()
  end
  function pane:Selected() return sel end

  -- ## Layout: the plan's blocks from the top by the height of the one above; the list takes what is left.
  local function lineH(t) local _, size = t:GetFont(); return math.ceil((size or 10) * 1.25) end
  local function at(el, y, x1, x2)
    el:ClearAllPoints()
    if x1 then el:SetPoint("TOPLEFT", plan, "TOPLEFT", x1, -y) end
    if x2 then el:SetPoint("TOPRIGHT", plan, "TOPRIGHT", -x2, -y) end
  end
  -- label from the left, ending where value (right) begins
  local function pair(label, value, y, x)
    at(value, y, nil, PAD)
    at(label, y, x or PAD)
    label:SetPoint("RIGHT", value, "LEFT", -6, 0)
  end
  local function layout(strip)
    local lh, nh, bh = lineH(verdict), lineH(name), lineH(steps[3].amount)
    local y = 6
    at(icon, y, PAD)
    at(name, y, PAD + ICON + 7, PAD)
    pair(verdict, age, y + nh + 1, PAD + ICON + 7)
    y = y + math.max(ICON, nh + 1 + lh) + 5
    local h = math.max(2 * lh, bh) + 6
    for _, s in ipairs(steps) do
      at(s.box, y, 4, 4)
      s.box:SetHeight(h)
      at(s.num, y + (h - lineH(s.num)) / 2, PAD)
      s.num:SetWidth(NUM_W)
      s.amount:ClearAllPoints()
      s.amount:SetPoint("RIGHT", s.box, "RIGHT", -4, 0)
      for k, t in ipairs({ s.title, s.sub }) do
        at(t, y + 3 + (k - 1) * lh, PAD + NUM_W + 7)
        t:SetPoint("RIGHT", s.amount, "LEFT", -6, 0)
      end
      y = y + h + 2
    end
    y = y + 2
    pair(deposit.label, deposit.value, y)
    y = y + lh + 1
    pair(sells.label, sells.value, y)
    y = y + lh + 1
    if note:IsShown() then
      at(note, y + 1, PAD, PAD)
      y = y + math.max(lh, math.ceil(note:GetStringHeight() or 0)) + 3
    end
    local room = (f:GetHeight() or 0) - y - (CELL_H + 2 * lh + 10) - 4 * (pane.rowH or 20)
    strip = strip and (room >= 0 or (f:GetHeight() or 0) <= 0)
    for _, t in ipairs(stripParts) do t:SetShown(strip) end
    for _, c in ipairs(cells) do c:SetShown(strip) end
    if strip then
      y = y + 3
      pair(stripName, stripNow, y)
      y = y + lh + 2
      local w = f:GetWidth() or 0
      if w < 60 then w = 322 end
      local cw = (w - 2 * PAD) / #cells
      for i, c in ipairs(cells) do
        at(c, y, PAD + (i - 1) * cw)
        c:SetSize(cw - 1, CELL_H)
      end
      y = y + CELL_H + 1
      at(axisL, y, PAD)
      at(axisR, y, nil, PAD)
      y = y + lh
    end
    plan:SetHeight(y + 3)
  end

  local function drawStrip(v)
    local hours = A.PriceHours.Get(sel, v.market and v.market.ah)
    if not hours then return false end
    local lo, hi
    for _, p in ipairs(hours) do
      if p then lo, hi = math.min(lo or p, p), math.max(hi or p, p) end
    end
    hi = math.max(hi, v.usual or 0)
    for i, c in ipairs(cells) do
      local p = hours[i]
      c.price = p or nil
      c.bar:SetShown(p ~= false)
      c.dash:SetShown(p == false)
      if p then
        c.bar:SetHeight(math.max(2, CELL_H * p / hi))
        if p == lo then c.bar:SetColorTexture(0.25, 0.85, 0.3, 0.9) else c.bar:SetColorTexture(0.75, 0.65, 0.35, 0.75) end
      end
    end
    local text = ""
    if v.usual and v.current then
      local pct = math.floor((1 - v.current / v.usual) * 100 + 0.5)
      text = pct > 0 and GREEN .. L["now %d%% under usual"]:format(pct) .. "|r" or pct < 0 and ORANGE .. L["now %d%% over usual"]:format(-pct) .. "|r"
        or L["now at the usual price"]
    end
    stripNow:SetText(text)
    return true
  end

  -- The three steps: { title, sub, amount } each.
  local function stepTexts(v)
    local p = v.plan
    if v.done then
      return { L["Bought %d"]:format(v.done.qty), L["%s each"]:format(coins(v.done.spent / v.done.qty)), WHITE .. coins(v.done.spent) .. "|r" },
        { L["List at %s for 24h"]:format(coins(v.list)), L["When it is in your bags"], "" },
        { L["Profit"], L["After the AH cut"], plus(A.Market.AfterCut(v.list, nil, v.market.cut) * v.done.qty - v.done.spent) }
    end
    local listSub = p and p.wall and L["1c under a wall of %d"]:format(p.wall.qty) or p and L["No wall in the way"]
      or L["The check looks for walls"]
    if v.kind == "buy" then
      local price = p.top > p.low and L["Buy %d at %s to %s"]:format(p.qty, coins(p.low), coins(p.top)) or L["Buy %d at %s each"]:format(p.qty, coins(p.top))
      return { price, L["Pay at most %s each"]:format(coins(v.max)), WHITE .. coins(p.cost) .. "|r" },
        { L["List at %s for 24h"]:format(coins(p.list)), listSub, WHITE .. coins(p.back) .. "|r" },
        { L["Profit"], L["%d%% on what you pay, after the AH cut"]:format(math.floor(p.profit / p.cost * 100 + 0.5)), plus(p.profit) }
    end
    if not v.list or v.max < 1 then
      return { L["Not now"], why(v)[2], "" }, { L["List: no safe price"], "", "" }, { L["Profit"], "", GREY .. "?|r" }
    end
    local at1 = v.kind == "check" and v.current or v.max
    return { L["Buy at %s or less"]:format(coins(v.max)), v.current and L["Cheapest now %s"]:format(coins(v.current)) or L["Nobody else sells it now."], "" },
      { L["List at %s for 24h"]:format(coins(v.list)), listSub, "" },
      { v.kind == "check" and L["Profit on one"] or L["Profit on one at %s"]:format(coins(v.max)), L["After the AH cut"],
        plus(A.Market.AfterCut(v.list, nil, v.market.cut) - at1) }
  end

  local function drawPlan(now)
    local v = F.View(sel, now)
    local nm = A.Market.NameOf(sel)
    if not nm and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, sel) end
    icon:Set(sel, nm)
    name:SetText(S.ItemName(nm or L["Item %s"]:format(sel), sel))
    local head
    if v.done then head = GREEN .. L["Bought"] .. "|r"
    elseif v.kind == "buy" then head = GREEN .. L["Buy now"] .. "|r"
    elseif v.kind == "check" then
      local t = selTrust and TRUST[selTrust.level]
      head = GOLD .. L["Worth checking"] .. "|r" .. (t and " · " .. t or "")
    elseif v.kind == "wait" then head = ORANGE .. L["Wait: over the max price"] .. "|r"
    else head = GREY .. L["Skip"] .. ": " .. why(v)[2] .. "|r" end
    verdict:SetText(head)
    age:SetText(v.t and L["checked %s"]:format(U.Ago(now - v.t)) or "")
    for i, t in ipairs({ stepTexts(v) }) do
      steps[i].title:SetText(t[1])
      steps[i].sub:SetText(t[2])
      steps[i].amount:SetText(t[3])
    end
    local qty = v.done and v.done.qty or v.plan and v.plan.qty > 0 and v.plan.qty or 1
    local dep = F.Deposit(sel, qty)
    deposit.label:SetText(qty > 1 and L["Deposit for 24h, all %d"]:format(qty) or L["Deposit for 24h"])
    deposit.value:SetText(dep and coins(dep) or "?")
    if v.perDay then
      local a = v.perDay >= 10 and string.format("%d", math.floor(v.perDay + 0.5)) or string.format("%.1f", v.perDay)
      sells.label:SetText(L["%s: about %s sold a day"]:format(pace(v.perDay), a))
      sells.value:SetText(v.plan and v.plan.hours and L["sells in %s"]:format(span(v.plan.hours)) or "")
    else
      sells.label:SetText(L["Sales unknown: buy one to try"])
      sells.value:SetText("")
    end
    -- the run's word on the last step, a refusal, or the days-of-sales warning beside the step it is about
    local step, info = F.Step(sel)
    local text, bad = msg or v.note, msg ~= nil or v.bad
    local days = (step == "buy" or step == "confirm") and info and UI.BuyDaysText(info.days)
    if days then text, bad = days, true end
    if v.done then text = nil end
    note:SetText(text and ((bad and RED or WHITE) .. text .. "|r") or "")
    note:SetShown(text ~= nil)
    return v, drawStrip(v), step, info
  end

  local function drawButton(step, info)
    local ready = A.Sniper.Ready()
    local text, on = nil, ready
    if not ready then text = L["Open the AH to buy"]
    elseif step == "check" then text = L["Check price"]
    elseif step == "busy" or step == "held" then text, on = L["Waiting..."], step == "held" -- a hold ends on time, with no event
    elseif step == "buy" then text = L["Buy %d for %s"]:format(info.qty, coins(info.cost))
    elseif step == "confirm" then text = L["Confirm %d for %s"]:format(info.qty, coins(info.totalPrice))
    elseif step == "sent" then text, on = L["Sent..."], false
    elseif step == "next" then text = L["Check next: %s"]:format(A.Market.NameOf(info) or L["Item %s"]:format(info))
    else text, on = L["No deal to check"], false end
    btn:SetText(text)
    local t = btn:GetFontString()
    if step == "next" and ready and t and (t.GetUnboundedStringWidth and t:GetUnboundedStringWidth() or 0) > (btn:GetWidth() or 0) - 16 then
      btn:SetText(L["Check the next deal"])
    end
    btn:SetEnabled(on)
  end

  local function rowRight(v)
    if v.done then return GREEN .. L["bought %d"]:format(v.done.qty) .. "|r" end
    if v.kind == "buy" then return plus(v.plan.profit) end
    if v.kind == "check" then return coins(v.current) .. "  " .. plus(v.each) .. GREY .. L[" each"] .. "|r" end
    if v.kind == "wait" then return coins(v.current) .. GREY .. "  " .. L["max %s"]:format(coins(v.max)) .. "|r" end
    return GREY .. why(v)[1] .. "|r"
  end

  local function noDeals()
    local _, st = A.SniperPicks.Compute()
    if st.pending then return L["Looking through Auctionator's prices for deals..."] end
    local blind = A.SniperPicks.Blind()
    if blind == "stale" then return L["Today's prices are missing. Scan the AH with Auctionator to find deals."] end
    if blind == "gap" then return L["No scan yesterday, so a low price now may be the new price. Deals show again with a scan each day."] end
    return L["Nothing is cheap enough now. Look again after the next scan."]
  end

  local function shownRows(y0)
    local h = list:GetHeight() or 0
    return h > 0 and math.max(1, math.min(MAX_ROWS, math.floor((h - y0 + 0.5) / pane.rowH))) or 8
  end

  -- Scrolls the list so the item's row shows, its group open.
  function pane:Reveal(itemID)
    self.reveal = itemID
  end

  function pane:Render()
    if not f:IsShown() then return end
    local now = time()
    local groups = F.Groups(now)
    lines = {}
    local found, first
    for _, g in ipairs(GROUPS) do
      local l = groups[g[1]]
      for _, d in ipairs(l) do
        first = first or d
        if d.itemID == sel then found = d end
        if d.itemID == self.reveal then self.folded[g[1]] = false end
      end
      if #l > 0 then
        local fold = self.folded[g[1]]
        if fold == nil then fold = g[1] == "skip" end
        lines[#lines + 1] = { group = g[1], text = g[2], n = #l, folded = fold }
        if not fold then for _, d in ipairs(l) do lines[#lines + 1] = d end end
      end
    end
    if not sel or not found and not F.View(sel, now).plan then sel, found = first and first.itemID, first end
    selTrust = found and found.view.trust
    if desc then desc:SetText(#groups.check > 0 and L["%d worth checking"]:format(#groups.check) or parent.flipDesc or "") end
    self.rowH = math.max(18, lineH(rows[1].name) + 6)

    plan:SetShown(sel ~= nil)
    local step, info
    if sel then
      local v, strip
      v, strip, step, info = drawPlan(now)
      layout(strip)
    else plan:SetHeight(1) end
    drawButton(step, info)
    self.step = step

    local y0 = 0
    empty:SetShown(#groups.check == 0)
    if #groups.check == 0 then
      empty:SetText(noDeals())
      y0 = math.ceil(empty:GetStringHeight() or 0) + 12
    end
    local n = shownRows(y0)
    if self.reveal then
      for i, d in ipairs(lines) do
        if d.itemID == self.reveal and (i <= self.top or i > self.top + n) then self.top = i - math.ceil(n / 2) end
      end
      self.reveal = nil
    end
    self.top = math.max(0, math.min(self.top, #lines - n))
    for i, r in ipairs(rows) do
      local d = i <= n and lines[self.top + i] or nil
      r.d = d
      r:SetShown(d ~= nil)
      if d then
        r:SetHeight(self.rowH)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -y0 - (i - 1) * self.rowH)
        r:SetPoint("TOPRIGHT", list, "TOPRIGHT", -4, -y0 - (i - 1) * self.rowH)
        local head = d.group ~= nil
        r.icon:SetShown(not head)
        r.name:SetShown(not head)
        r.right:SetShown(not head)
        r.head:SetShown(head)
        r.sign:SetShown(head)
        r.sel:SetShown(not head and d.itemID == sel)
        if head then
          r.head:SetText(d.text .. GREY .. "  " .. d.n .. "|r")
          r.sign:SetTexture(d.folded and "Interface\\Buttons\\UI-PlusButton-Up" or "Interface\\Buttons\\UI-MinusButton-Up")
        else
          local nm = A.Market.NameOf(d.itemID)
          if not nm and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, d.itemID) end
          r.icon:Set(d.itemID, nm)
          r.right:SetText(rowRight(d.view))
          r.name:SetText(S.ItemName(nm or L["Item %s"]:format(d.itemID), d.itemID))
        end
      end
    end
    local over = #lines > n
    thumb:SetShown(over)
    if over then
      local h = n * self.rowH
      thumb:SetHeight(math.max(10, h * n / #lines))
      thumb:ClearAllPoints()
      thumb:SetPoint("TOPRIGHT", list, "TOPRIGHT", 0, -y0 - (h - math.max(10, h * n / #lines)) * self.top / (#lines - n))
    end
  end

  -- Is the item on screen (its name just loaded)?
  function pane:Shows(itemID)
    if itemID == sel then return true end
    for _, d in ipairs(lines) do if d.itemID == itemID then return true end end
    return false
  end

  function pane:SetShown(on)
    f:SetShown(on)
    btn:SetShown(on)
  end
  f:SetScript("OnSizeChanged", function() pane:Render() end)
  -- listings and quotes age with no event: the button follows within a second, the ages within half a minute
  local quick, slow = 0, 0
  f:SetScript("OnUpdate", function(_, dt)
    quick, slow = quick + dt, slow + dt
    if quick < 1 then return end
    quick = 0
    if slow >= 30 or sel and A.MassBuy.Status().owner and F.Step(sel) ~= pane.step then slow = 0; pane:Render() end
  end)

  F.OnUpdate(function(kind)
    if kind == "start" or kind == "bought" then msg = nil end
    pane:Render()
  end)
  return pane
end
