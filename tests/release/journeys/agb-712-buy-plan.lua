-- The Sniper page's detail pane as a buy plan (AGB-712): a click on a scan result shows a verdict, three steps (buy, list,
-- profit) that say on hover how they were made, the deposit, and one button that checks, buys and confirms, one step a
-- press.
local HERB = 13463 -- on My list

local function plain(P, fs) return P.Ids.plain(fs:GetText() or "") end

-- A steady seller (about 70s usual) that is cheap today.
local function auctionatorPrices(P, id)
  local D = P.PG.data
  local key, today, h = tostring(id), D.today(), {}
  local lows = { 7000, 7100, 6900, 7000, 7200, 7000, 6900, 7100, 7000, 7000, 6900, 7100, 7000, 4000 }
  for i, low in ipairs(lows) do h[i] = { rawDay = today - (#lows - i), minSeen = low, maxSeen = math.floor(low * 1.1), available = 900 - 60 * i } end
  D.hist[key], D.cur[key] = h, 4000
  Auctionator.Database.db[key] = { m = 4000 }
end

return {
  name = "agb-712-buy-plan",
  title = "A Sniper player clicks a scan result, reads what to buy, list at and earn, and buys it from the pane",
  covers = { "agb-712-buy-plan" },
  features = { "Goblinomics tools" },
  boot = { pro = true },
  run = function(P)
    local A, F, C = P.A, P.A.Flip, C_AuctionHouse
    auctionatorPrices(P, HERB)
    P.db().candles[tostring(HERB)] = nil -- only those prices
    P.game("Auctionator finishes a scan", function() for _, cb in ipairs(P.PG.data.dbCallbacks) do cb() end end)
    P.wait(65) -- the prices are read again
    local saved = {}
    for _, n in ipairs({ "SendSearchQuery", "GetNumCommoditySearchResults", "GetCommoditySearchResultInfo", "StartCommoditiesPurchase", "ConfirmCommoditiesPurchase" }) do saved[n] = C[n] end
    local book = { { itemID = HERB, quantity = 4, unitPrice = 4000, owners = {}, auctionID = 91001 }, { itemID = HERB, quantity = 9, unitPrice = 30000, owners = {}, auctionID = 91002 } }
    local searches, quotes, confirms = 0, {}, 0
    C.SendSearchQuery = function(...) searches = searches + 1; return saved.SendSearchQuery(...) end
    C.GetNumCommoditySearchResults = function(i) return i == HERB and #book or saved.GetNumCommoditySearchResults(i) end
    C.GetCommoditySearchResultInfo = function(i, n) if i == HERB then return book[n] end return saved.GetCommoditySearchResultInfo(i, n) end
    C.StartCommoditiesPurchase = function(i, n) quotes[#quotes + 1] = { i, n } end
    C.ConfirmCommoditiesPurchase = function() confirms = confirms + 1 end

    P.step("scan at the AH and click the result")
    P.ah(true)
    local panel = A.UI.AHPanelFrame()
    for _, tab in ipairs(panel.tabs) do if tab.key == "plan" then P.click(tab); break end end
    P.click(panel.scanBtn)
    P.wait(1)
    P.click(panel.open)
    P.open("snipe")
    local dp = P.view().pages.goldmaking
    local pane, row = dp.detail, nil
    for _, c in ipairs(P.all({ kind = "Button", within = dp.rlist.frame })) do if c.f.data and c.f.data.auctionID == 91001 then row = c.f end end
    if not P.expect(row, "the scan found the cheap listing") then return end
    P.click(row)
    local v = pane.model and pane.model.view
    if not P.expect(pane.frame:IsVisible() and pane.model.plan and v and v.kind == "buy", "the pane opens with a plan", v and tostring(v.kind) .. " " .. tostring(v.why)) then return end

    P.step("the pane says what to do: verdict, three steps, deposit")
    P.expect(plain(P, pane.verdict):find("Buy now", 1, true) and plain(P, pane.verdict):find("confidence", 1, true), "the verdict comes first, with its confidence", plain(P, pane.verdict))
    P.expect(plain(P, pane.when):find("^Scanned"), "it says the numbers are from the scan", plain(P, pane.when))
    P.expect(plain(P, pane.steps[1].label):find("^Buy 4 at"), "step 1: how many", plain(P, pane.steps[1].label))
    P.expect(plain(P, pane.steps[1].sub):find("^Pay at most"), "step 1: the most to pay", plain(P, pane.steps[1].sub))
    P.eq(plain(P, pane.steps[1].amount), P.Ids.plain(A.Util.CoinsShort(16000)), "step 1: the total")
    P.expect(plain(P, pane.steps[2].label):find("^List at .+ for 24h$"), "step 2: what to list at", plain(P, pane.steps[2].label))
    P.expect(plain(P, pane.steps[3].amount):find("^%+") and plain(P, pane.steps[3].sub):find("%%"), "step 3: the profit and its percent", plain(P, pane.steps[3].sub))
    P.expect(plain(P, pane.steps[3].extra):find("each", 1, true), "step 3: the profit on each", plain(P, pane.steps[3].extra))
    P.expect(plain(P, pane.deposit):find("^Deposit for 24h, all 4"), "the deposit for all of them", plain(P, pane.deposit))
    for i, title in ipairs({ "How many to buy, and for how much", "What to list it at", "What is left for you" }) do
      local tip = P.hover(pane.steps[i]) or ""
      P.expect(tip:find(title, 1, true), "step " .. i .. " says on hover how it was made", tip)
    end
    P.look("Sniper detail pane with a plan", { P.window() })

    P.step("My list keeps its editor's width and gives up rows, so the plan stays readable")
    P.click(dp.listChip)
    P.expect(pane.frame:IsVisible() and pane.frame:GetTop() <= dp.elist.frame:GetBottom() + 1, "the pane sits under the editor")
    P.expect(pane.steps[3]:GetBottom() >= pane.scroll:GetBottom() - 1, "all three steps show without scrolling",
      math.floor(pane.steps[3]:GetBottom()) .. " against " .. math.floor(pane.scroll:GetBottom()))
    P.look("Sniper detail pane on My list", { P.window() })
    P.click(dp.picksChip)
    P.expect(pane.frame:IsVisible(), "and stays open on Deals")

    P.step("one button: check, buy, confirm")
    local before = searches
    P.wait(5)
    P.eq(searches, before, "nothing is searched before a press")
    P.eq(plain(P, pane.press.fs), "Check price", "the button checks the price first")
    P.click(pane.press)
    P.wait(2)
    P.eq(searches, before + 1, "a press sends one search")
    P.expect(plain(P, pane.press.fs):find("^Buy 4 for "), "the button names the count and the total", plain(P, pane.press.fs))
    P.expect(plain(P, pane.when):find("^Checked"), "the plan is from the check now", plain(P, pane.when))
    P.wait(5)
    P.eq(#quotes, 0, "nothing is bought before a press")
    P.click(pane.press)
    P.expect(#quotes == 1 and quotes[1][1] == HERB and quotes[1][2] == 4, "Buy asks the server for a price on four")
    P.event("COMMODITY_PRICE_UPDATED", 4000, 16000)
    P.wait(2)
    P.eq(confirms, 0, "the quote waits for a press")
    P.expect(plain(P, pane.press.fs):find("^Confirm 4 for "), "the button names what it will spend", plain(P, pane.press.fs))
    P.click(pane.press)
    P.eq(confirms, 1, "Confirm buys once")
    P.event("COMMODITY_PURCHASE_SUCCEEDED")
    P.wait(2)
    if P.expect(pane.frame:IsVisible(), "the pane stays after the purchase") then
      P.see("Bought 4")
      P.expect(plain(P, pane.steps[2].label):find("^List at"), "and still says what to list them at", plain(P, pane.steps[2].label))
      P.expect(not plain(P, pane.press.fs):find("^Buy"), "the bought listing is not offered again", plain(P, pane.press.fs))
      P.look("Sniper detail pane, bought", { P.window() })
    end
    P.click(pane.close)
    P.expect(not pane.frame:IsVisible(), "the x closes it")
    P.eq(F.View(HERB).done and F.View(HERB).done.qty, 4, "the Flip tab knows the purchase")
    for n, fn in pairs(saved) do C[n] = fn end
  end,
}
