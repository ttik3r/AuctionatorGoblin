-- AGB-706: Auctionator's Selling tab gets a line over its duration buttons: what to list the item at and about how long
-- it takes to sell, and the time for the price in the box. A click fills the Price box; only the player's press posts.
-- The playground's Auctionator has no Selling tab: the journey stands one up with the fields Auctionator's own has.
return {
  name = "agb-706-list-price",
  title = "A player picks an item on Auctionator's Selling tab, takes the list price with a click, then turns the line off",
  covers = { "agb-706-list-price" },
  features = { "Selling" },
  boot = { pro = false },
  run = function(P)
    local A, U, L = P.A, P.A.Util, P.A.L
    local function plain(fs) return P.Ids.plain(fs:GetText() or "") end
    local function coins(c) return P.Ids.plain(U.Coins(c, true)) end

    P.step("Open the AH and pick a stack on Auctionator's Selling tab")
    P.ah(true)
    local id
    for b = 0, 4 do
      for s = 1, C_Container.GetContainerNumSlots(b) do
        local c = C_Container.GetContainerItemInfo(b, s)
        local q = c and not c.isBound and select(12, C_Item.GetItemInfo(c.itemID)) == 7 and A.DealMath.Quality(c.itemID)
        local price = q and A.DealMath.SellPrice(q, true)
        if not id and price and price > 3 * (A.History.VendorPrice(c.itemID, c.hyperlink) or 0) then id = c.itemID end
      end
    end
    if not P.expect(id, "the bags hold a trade good with a price") then return end
    local safe = A.DealMath.SellPrice(A.DealMath.Quality(id), true)
    local ah, price = AuctionHouseFrame, safe * 2
    local form, post, durations
    P.game("Auctionator's Selling tab shows the item at twice what it sells for", function()
      form = CreateFrame("Frame", nil, ah)
      form:SetAllPoints(ah)
      post = CreateFrame("Button", nil, form, "UIPanelButtonTemplate")
      post:SetSize(194, 22); post:SetPoint("TOPLEFT", form, "TOPLEFT", 440, -110); post:SetText("Post")
      durations = CreateFrame("Frame", nil, form)
      durations:SetSize(150, 48); durations:SetPoint("TOPLEFT", form, "TOPLEFT", 420, -62)
      form.PostButton, form.Duration = post, durations
      form.itemInfo = { itemID = id, itemLink = select(2, C_Item.GetItemInfo(id)), isCommodity = true }
      form.Price = { GetAmount = function() return price end }
      form.Quantity = { GetNumber = function() return 5 end }
      function form:GetDuration() return 3 end
      function form:UpdateSalesPrice(p) price = p end
      AuctionatorSellingFrame = { SaleItemFrame = form }
    end)
    P.wait(0.5)
    local line = A.UI.ListPriceLine()
    if not P.expect(line and line:IsVisible(), "a line names a list price") then return end
    local list = line.r.list
    P.expect(plain(line.first):find(coins(list), 1, true), "with the price", plain(line.first))
    P.expect(list <= safe, "no more than the item resells for")
    P.expect(plain(line.second):find((L["At your price: over the usual %s"]:gsub("%%s", "")), 1, true), "and says the price in the box is over the usual one", plain(line.second))
    P.expect(line:GetBottom() >= durations:GetTop(), "it covers no control")
    local tip = P.hover(line)
    P.expect(tip and tip:find(L["The price to list at"], 1, true) and tip:find(coins(list), 1, true), "the tooltip explains it", tip)
    P.look("List price on the Selling tab", { line })
    P.unhover()

    P.step("Click the line: the price goes in the box, nothing is posted")
    local mark = P.mark()
    P.click(line)
    P.wait(0.5)
    P.eq(price, list, "the Price box holds the list price")
    P.eq(plain(line.second), "", "no second line at the list price")
    P.eq(P.calls("PostItem", mark + 1) + P.calls("PostCommodity", mark + 1), 0, "nothing is posted")

    P.step("Turn the line off in Settings, then on again")
    local function switch(on)
      P.ah(false)
      P.open("settings")
      local c = P.settingsCard("selling", "listprice")
      if not P.expect(c and c.switch, "Settings has a List price card with a switch") then return end
      P.click(c.switch)
      P.eq(A.Modules.On("listprice"), on, on and "a click turns it on" or "a click turns it off")
      P.look(on and "List price card, on" or "List price card, off")
      P.slash("/agb")
      P.ah(true)
      P.wait(0.5)
    end
    switch(false)
    P.expect(not line:IsVisible(), "the line is gone")
    switch(true)
    P.expect(line:IsVisible(), "the line is back")
    P.game("the Selling tab closes", function() form:Hide(); AuctionatorSellingFrame = nil end)
    P.wait(0.5)
    P.expect(not line:IsVisible(), "the line goes with the tab")
    P.ah(false)
  end,
}
