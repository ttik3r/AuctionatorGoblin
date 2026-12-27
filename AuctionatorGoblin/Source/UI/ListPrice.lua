-- The list price on Auctionator's Selling tab (AGB-706, module `listprice`): over its duration buttons, right of the
-- item's name (the one free row: its price table starts 6 px under Post), the price to post at
-- and about how long it takes to sell there (Ledger/ListPrice.lua), and the same for the price in the box when that is
-- another. A click puts the list price in Auctionator's Price box, by its own function. Posting stays your press on Post.
-- The form is read through History.SaleForm 5 times a second while the AH is open; the lines are a UIParent frame of our
-- own, anchored to them.
local A = AGB
local L = A.L
local UI = A.UI
local S = UI.Skin
local U = A.Util

local PERIOD = 0.2
local driver, line, hookedAH
local memo -- the last read: { sig, r }

local function ahOpen() return type(AuctionHouseFrame) == "table" and AuctionHouseFrame:IsShown() end

local function span(hours)
  if hours < 1 then return L["under an hour"] end
  if hours < 48 then return L["about %dh"]:format(math.floor(hours + 0.5)) end
  return L["about %dd"]:format(math.floor(hours / 24 + 0.5))
end

local function count(n)
  n = U.Round(n)
  return BreakUpLargeNumbers and BreakUpLargeNumbers(n) or tostring(n)
end

local function read(f)
  if not (type(f.itemID) == "number" and U.Readable(f.itemID)) then return nil end
  local now, ah = time(), U.AH()
  local price = type(f.price) == "number" and f.price > 0 and f.price or nil
  local key = type(f.link) == "string" and U.Readable(f.link) and A.History.DBKeyForItem(f.link) or tostring(f.itemID)
  local book = A.PriceLevels.Get(f.itemID, ah, now)
  local vendor = A.History.VendorPrice(f.itemID, f.link)
  local sig = table.concat({ tostring(A.DB.Get()), A.Data.version, A.History.Stamp(), key, price or 0, f.qty or 0, tostring(ah), vendor or 0,
    book and tostring(book) or "", math.floor(now / 60) }, ":")
  if not (memo and memo.sig == sig) then
    memo = { sig = sig, r = A.ListPrice.Read({ itemID = f.itemID, key = key, price = price, qty = f.qty, vendor = vendor, ah = ah, now = now }) }
  end
  return memo.r
end

local function texts(r)
  if r.vendor then return L["A vendor pays more: %s each"]:format(U.Coins(r.vendor, true)) end
  local first = L["List at %s"]:format(U.Coins(r.list, true))
  if r.hours then first = first .. " · " .. L["sells in %s"]:format(span(r.hours)) end
  local second
  if r.price and r.price ~= r.list then
    if r.over then second = L["At your price: over the usual %s"]:format(U.Coins(r.usual, true))
    elseif r.yours then second = L["At your price: %s"]:format(span(r.yours)) end
  end
  return first, second
end

local function showTip(self)
  local r = self.r
  local tip = r and S.Tip(self, "ANCHOR_TOP")
  if not tip then return end
  tip:Title(L["The price to list at"])
  tip:Gap()
  tip:Money(r.vendor and L["Sells on the AH at"] or L["List at"], r.list)
  if r.vendor then tip:Money(L["A vendor pays each"], r.vendor) end
  if r.source == "yours" then tip:Data(L["Source"], L["the median of your last %d sales"]:format(r.n))
  elseif r.usual then tip:Money(L["Usual price"], r.usual) end
  if r.perDay then tip:Data(L["Sold a day"], r.perDay > 0 and count(math.max(1, r.perDay)) or L["none seen"]) end
  if r.ahead then tip:Data(L["Listed under your price"], count(r.ahead)) end
  tip:Gap()
  if r.wall then tip:Foot(L["%s are listed at %s: more than half a day of sales, so list under them."]:format(count(r.wall.qty), U.Coins(r.wall.unit, true))) end
  if r.perDay then tip:Foot(L["The time is an average, from what sold between Auctionator's scans."])
  else tip:Foot(L["No time yet: Auctionator needs a few more scans of this item."]) end
  if r.price ~= r.list and not r.vendor then tip:Hint("click", L["put this price in the box"]) end
  tip:Show()
end

local function build()
  local o = CreateFrame("Button", nil, UIParent)
  o:Hide()
  o:RegisterForClicks("LeftButtonUp")
  o.first = o:CreateFontString(nil, "OVERLAY", S.FONT_NORMAL)
  o.first:SetPoint("TOPLEFT", o, "TOPLEFT")
  o.second = o:CreateFontString(nil, "OVERLAY", S.FONT_NORMAL)
  o.second:SetPoint("TOPLEFT", o.first, "BOTTOMLEFT", 0, -1)
  for _, t in ipairs({ o.first, o.second }) do t:SetWordWrap(false); t:SetJustifyH("LEFT") end
  o.first:SetTextColor(1, 0.82, 0)
  o.second:SetTextColor(0.75, 0.75, 0.75)
  o:SetScript("OnClick", function(self)
    if self.r and self.r.price ~= self.r.list and not self.r.vendor and A.History.SetSalePrice(self.r.list) then UI.ListPriceRefresh() end
  end)
  o:SetScript("OnEnter", showTip)
  o:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  return o
end

local function refresh()
  local f = A.Modules.On("listprice") and ahOpen() and A.History.SaleForm() or nil
  local r = f and read(f)
  if not r then
    if line then line:Hide() end
    return
  end
  line = line or build()
  line.r = r
  local first, second = texts(r)
  local b, over = f.button, f.durations or f.button
  local scale, strata, level = b:GetEffectiveScale() / UIParent:GetEffectiveScale(), b:GetFrameStrata(), b:GetFrameLevel() + 1
  local sig = table.concat({ tostring(over), scale, strata, level, first, second or "", line.first:GetStringHeight() }, ":")
  if line.sig ~= sig then
    line:SetScale(scale)
    line:SetFrameStrata(strata)
    line:SetFrameLevel(level)
    line:ClearAllPoints()
    line:SetPoint("BOTTOMLEFT", over, "TOPLEFT", 0, 1)
    line.first:SetText(first)
    line.second:SetText(second or "")
    line:SetSize(math.max(line.first:GetStringWidth(), line.second:GetStringWidth()),
      line.first:GetStringHeight() + (second and line.second:GetStringHeight() + 1 or 0))
    line.sig = sig
    if GameTooltip and GameTooltip:IsShown() and GameTooltip:GetOwner() == line then showTip(line) end
  end
  line:Show()
end

function UI.ListPriceRefresh()
  local ok, err = pcall(refresh)
  if not ok then
    if line then line:Hide() end
    UI.LogOnce("listprice", "the list price line failed: " .. tostring(err))
  end
end

function UI.ListPriceLine() return line end

local function run()
  local ah = type(AuctionHouseFrame) == "table" and AuctionHouseFrame or nil
  if ah and not hookedAH and type(ah.HookScript) == "function" then
    hookedAH = true
    ah:HookScript("OnShow", run)
    ah:HookScript("OnHide", run)
  end
  driver:SetShown(A.Modules.On("listprice") and ahOpen())
  UI.ListPriceRefresh()
end

A.OnReady(function()
  driver = CreateFrame("Frame", nil, UIParent)
  driver:Hide()
  local wait = 0
  driver:SetScript("OnUpdate", function(_, elapsed)
    wait = wait - (elapsed or 0)
    if wait > 0 then return end
    wait = PERIOD
    if ahOpen() then UI.ListPriceRefresh() else run() end
  end)
  A.Events.Register("AUCTION_HOUSE_SHOW", run)
  A.Events.Register("AUCTION_HOUSE_CLOSED", run)
  A.Modules.Subscribe(run)
  run()
end)
