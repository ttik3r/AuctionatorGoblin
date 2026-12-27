-- The Auction House panel's Flip tab (AGB-727): a list of deals and one plan. One button walks a deal, one step a press:
-- check the price, buy, confirm, then the next deal. The plan says how many to buy, what to list them at and the profit,
-- and warns with a wait or a skip. The panel floats free of the Auction House and docks back.
local function plain(P, fs) return P.Ids.plain(fs:GetText() or "") end

return {
  name = "agb-727-flip-tab",
  title = "A Goblinomics player checks, buys and moves on from a deal in the Auction House panel's Flip tab, then floats the panel",
  covers = { "agb-727-flip-tab", "agb-727-float-panel" },
  features = { "Goblinomics tools" },
  boot = { pro = true },
  run = function(P)
    local A, F, C = P.A, P.A.Flip, C_AuctionHouse
    P.step("open the Flip tab at the AH")
    P.ah(true)
    local panel = A.UI.AHPanelFrame()
    local tab
    for _, t in ipairs(panel.tabs) do
      if t.key == "flip" then tab = t end
      P.expect(t.key ~= "snipe", "the panel has no Sniper tab any more")
    end
    if not P.expect(tab and tab:IsVisible(), "the panel has a Flip tab in Goblinomics") then return end
    P.click(tab)
    local pane = A.UI.AHPanelFlipPane()
    P.eq(panel.section.name:GetText(), "Flip", "the tab opens Flip")
    local id = pane:Selected()
    if not P.expect(id ~= nil, "a deal is selected on opening, so the button has something to do") then return end
    P.look("Flip, not checked", { panel })

    P.step("fold and unfold a group, pick another deal")
    local head, deal
    for _, r in ipairs(pane.rows) do
      if r:IsVisible() and r.d and r.d.group and not head then head = r end
      if r:IsVisible() and r.d and r.d.itemID and r.d.itemID ~= id and not deal then deal = r end
    end
    if P.expect(deal ~= nil, "a second deal is listed") then
      local other = deal.d.itemID
      P.click(deal)
      P.eq(pane:Selected(), other, "a click shows that deal's plan")
      id = other
    end
    if P.expect(head ~= nil, "the deals are grouped") then
      local n = 0
      local function rows() local c = 0; for _, r in ipairs(pane.rows) do if r:IsVisible() and r.d and r.d.itemID and r.d.view.kind == head.d.group then c = c + 1 end end return c end
      n = rows()
      P.click(head)
      P.expect(rows() ~= n, "a click on a group folds it")
      P.click(head)
      P.eq(rows(), n, "and a second click opens it again")
    end

    P.step("one button: check, buy, confirm")
    local v = F.View(id, time())
    if not P.expect(v and v.max and v.usual, "the deal has a max price and a usual price") then return end
    local low, high = math.max(1, math.floor(v.max / 2)), v.usual * 2
    local saved = {}
    for _, n in ipairs({ "SendSearchQuery", "GetNumCommoditySearchResults", "GetCommoditySearchResultInfo", "StartCommoditiesPurchase", "ConfirmCommoditiesPurchase" }) do saved[n] = C[n] end
    local book = { { itemID = id, quantity = 4, unitPrice = low, owners = {}, auctionID = 1 }, { itemID = id, quantity = 500, unitPrice = high, owners = {}, auctionID = 2 } }
    local searches, quotes, confirms = 0, {}, 0
    C.SendSearchQuery = function(...) searches = searches + 1; return saved.SendSearchQuery(...) end
    C.GetNumCommoditySearchResults = function(i) return i == id and #book or saved.GetNumCommoditySearchResults(i) end
    C.GetCommoditySearchResultInfo = function(i, n) if i == id then return book[n] end return saved.GetCommoditySearchResultInfo(i, n) end
    C.StartCommoditiesPurchase = function(i, n) quotes[#quotes + 1] = { i, n } end
    C.ConfirmCommoditiesPurchase = function() confirms = confirms + 1 end
    P.wait(5)
    P.eq(searches, 0, "nothing is searched before a press")
    P.eq(plain(P, pane.btn), "Check price", "the button checks first")
    P.click(pane.btn)
    P.wait(2)
    P.eq(searches, 1, "a press sends one search")
    P.expect(plain(P, pane.btn):find("^Buy 4 for "), "the plan buys the four cheap units and leaves the dear ones", plain(P, pane.btn))
    P.see("Buy now")
    P.see("Profit")
    P.look("Flip, checked", { panel })
    P.wait(5)
    P.eq(#quotes, 0, "nothing is bought before a press")
    P.click(pane.btn)
    P.expect(#quotes == 1 and quotes[1][1] == id and quotes[1][2] == 4, "Buy asks the server for a price on four")
    P.event("COMMODITY_PRICE_UPDATED", low, low * 4)
    P.wait(1)
    P.eq(confirms, 0, "the quote waits for a press")
    P.expect(plain(P, pane.btn):find("^Confirm 4 for "), "the button names what it will spend", plain(P, pane.btn))
    P.click(pane.btn)
    P.eq(confirms, 1, "Confirm buys once")
    P.event("COMMODITY_PURCHASE_SUCCEEDED")
    P.wait(1)
    P.see("Bought 4")
    P.expect(not plain(P, pane.btn):find("^Buy"), "the bought deal is not offered again", plain(P, pane.btn))
    P.look("Flip, bought", { panel })
    if P.expect(pane.btn:IsEnabled(), "there is a next deal to check") then
      P.click(pane.btn)
      P.wait(2)
      P.expect(pane:Selected() ~= id, "the button moves on to the next deal")
      P.eq(searches, 2, "with one search")
      P.eq(#quotes, 1, "and buys nothing")
    end

    P.step("a deal over the max price says wait")
    F.Clear()
    book = { { itemID = id, quantity = 50, unitPrice = math.ceil(v.max * 1.1), owners = {}, auctionID = 3 } }
    P.wait(1)
    for _, r in ipairs(pane.rows) do if r:IsVisible() and r.d and r.d.itemID == id then P.click(r) break end end
    if P.expect(pane:Selected() == id and plain(P, pane.btn) == "Check price", "the deal can be checked again", plain(P, pane.btn)) then
      P.click(pane.btn)
      P.wait(2)
      P.expect(F.View(id, time()).kind ~= "buy" and not plain(P, pane.btn):find("^Buy"), "no Buy is offered over the max price", plain(P, pane.btn))
    end
    for n, fn in pairs(saved) do C[n] = fn end

    P.step("float the panel, move it, close the AH, dock it")
    local x0 = panel:GetRect()
    P.click(panel.floatBtn)
    P.eq(plain(P, panel.floatBtn), "Dock", "the button now docks the panel")
    P.drag(panel.drag, -100, 0)
    local x1 = panel:GetRect()
    P.expect(x1 < x0 - 60, "the title bar moves the panel", x0 .. " to " .. x1)
    P.ah(false)
    P.expect(panel:IsVisible(), "the floating panel stays when the AH closes")
    P.eq(plain(P, pane.btn), "Open the AH to buy", "its button says the AH is needed")
    P.expect(not pane.btn:IsEnabled(), "and does nothing")
    P.look("Flip, floating", { panel })
    P.ah(true)
    P.click(panel.floatBtn)
    P.expect(math.abs(panel:GetRect() - x0) <= 1, "Dock puts it back beside the Auction House")
    P.ah(false)
    P.expect(not panel:IsVisible(), "docked, it closes with the AH")
  end,
}
