-- The Sniper's scan results in sections (AGB-713): Buy now open with what the budget pays, Near and Not now folded with
-- their counts, the rest still to scan with the time it takes, and Buy next on the top Buy now row only.
local DEAL, NEAR, DEAR = 13463, 13464, 13465 -- on My list, in this order
local REST = { 13466, 13467, 2589, 2592 }    -- after them, never searched here

local function plain(P, fs) return P.Ids.plain(fs:GetText() or "") end

-- A steady seller (about 70s usual) that is cheap today.
local function auctionatorPrices(P, id)
  local D = P.PG.data
  local key, today, h = tostring(id), D.today(), {}
  local lows = { 7000, 7100, 6900, 7000, 7200, 7000, 6900, 7100, 7000, 7000, 6900, 7100, 7000, 7000 }
  for i, low in ipairs(lows) do h[i] = { rawDay = today - (#lows - i), minSeen = low, maxSeen = math.floor(low * 1.1), available = 900 - 60 * i } end
  D.hist[key], D.cur[key] = h, 7000
  Auctionator.Database.db[key] = { m = 7000 }
end

return {
  name = "agb-713-sniper-sections",
  title = "A Sniper player scans and reads the results by section: what to buy, what is near, what to leave and what is left to scan",
  covers = { "agb-713-sniper-sections" },
  features = { "Goblinomics tools" },
  boot = { pro = true },
  run = function(P)
    local A, Sn, C = P.A, P.A.Sniper, C_AuctionHouse
    for _, id in ipairs({ DEAL, NEAR, DEAR }) do
      auctionatorPrices(P, id)
      P.db().candles[tostring(id)] = nil -- only those prices
    end
    P.game("Auctionator finishes a scan", function() for _, cb in ipairs(P.PG.data.dbCallbacks) do cb() end end)
    P.wait(65) -- the prices are read again
    P.game("three herbs and four other items are on My list", function()
      for _, e in ipairs(Sn.List()) do Sn.Remove(e.itemID) end
      for _, id in ipairs({ DEAL, NEAR, DEAR }) do Sn.Add(id, { pct = 0.7 }) end
      for _, id in ipairs(REST) do Sn.Add(id, { max = 1 }) end
    end)
    local saved = {}
    for _, n in ipairs({ "GetNumCommoditySearchResults", "GetCommoditySearchResultInfo", "StartCommoditiesPurchase" }) do saved[n] = C[n] end
    local unit, quotes = { [DEAL] = 4000, [NEAR] = 5600, [DEAR] = 30000 }, {} -- Buy at is about 4900
    C.GetNumCommoditySearchResults = function(i) return unit[i] and 1 or saved.GetNumCommoditySearchResults(i) end
    C.GetCommoditySearchResultInfo = function(i, n)
      if unit[i] then return { itemID = i, quantity = 4, unitPrice = unit[i], owners = {}, auctionID = i * 10 } end
      return saved.GetCommoditySearchResultInfo(i, n)
    end
    C.StartCommoditiesPurchase = function(i, n) quotes[#quotes + 1] = i end

    P.step("scan the three herbs, and stop there")
    P.ah(true)
    local panel = A.UI.AHPanelFrame()
    for _, tab in ipairs(panel.tabs) do if tab.key == "plan" then P.click(tab); break end end
    for _ = 1, 3 do P.click(panel.scanBtn); P.wait(2) end
    P.click(panel.open)
    P.open("snipe")
    local dp = P.view().pages.goldmaking
    local function rowOf(want)
      for _, c in ipairs(P.all({ kind = "Button", within = dp.rlist.frame })) do if c.f.data and want(c.f.data) then return c.f end end
    end
    local function head(key) -- a player scrolls to a header that is below the last row on screen
      P.game("scroll to the " .. key .. " header", function() dp.rlist:ScrollTo(function(d) return d.section == key end) end)
      return rowOf(function(d) return d.section == key end)
    end
    local function item(id) return rowOf(function(d) return d.itemID == id end) end
    if not P.expect(head("buy") and head("near") and head("no"), "Buy now, Near and Not now each have a header") then return end
    P.expect(plain(P, head("buy").head):find("^Buy now  1 .*1 within your budget.*cost .*profit "), "Buy now says how many the budget pays, the cost and the profit", plain(P, head("buy").head))
    P.expect(plain(P, head("near").head):find("^Near your Buy at price  1 .*30%%"), "Near counts its item", plain(P, head("near").head))
    P.expect(plain(P, head("no").head):find("^Not now  1 .*1 too expensive"), "Not now says why", plain(P, head("no").head))
    head("buy")
    P.expect(item(DEAL) and not item(NEAR) and not item(DEAR), "only Buy now is open")
    local tip = P.hover(head("no")) or ""
    P.expect(tip:find("1 too expensive", 1, true), "the header's tooltip has every reason", tip)

    P.step("the scan says how far it is, the time left and the pace")
    local st = Sn.Status()
    local right = plain(P, dp.footer.right)
    P.expect(st.running and st.total > 3, "there is more to scan", tostring(st.total))
    P.expect(right:find("^3 of " .. st.total .. " scanned"), "the footer says how far", right)
    P.expect(right:find("left", 1, true) and right:find("a minute", 1, true), "with the time left and the pace", right)
    P.look("Sniper results in sections", { P.window() })

    P.step("a click opens a section, and again folds it")
    P.click(head("near"))
    P.expect(item(NEAR), "Near shows its herb")
    P.expect(not P.has({ text = "Buy", within = item(NEAR) }), "with no Buy button")
    P.click(item(NEAR))
    local v = dp.detail.model and dp.detail.model.view
    P.expect(dp.detail.frame:IsVisible() and v and v.kind ~= "buy", "a click on it opens the plan, which says to wait", v and tostring(v.kind))
    P.click(dp.detail.close)
    P.click(head("near"))
    P.expect(not item(NEAR), "folded again")
    P.click(head("no"))
    P.expect(item(DEAR), "Not now shows the dear one")
    P.hover(dp.riskyButton)
    tip = P.hover(item(DEAR)) or ""
    P.expect(tip:find("far over your Buy at price", 1, true), "and says why on hover", tip)
    P.click(head("no"))
    P.expect(plain(P, head("todo").head):find("^Not scanned yet  " .. st.total - 3 .. " "), "the rest is counted", plain(P, head("todo").head))
    P.click(head("todo"))
    P.look("Sniper results, the rest to scan", { P.window() })
    P.click(head("todo"))

    P.step("with Buy now folded, the first Buy next only opens it")
    P.click(head("buy"))
    P.expect(not item(DEAL), "Buy now is folded")
    P.press("the Buy next key", AGB_SnipeBuy)
    P.expect(item(DEAL), "Buy now is open again")
    P.expect(#quotes == 0 and not Sn.Pending(), "and nothing is bought", tostring(quotes[1]))

    P.step("a quote waiting behind the fold is not confirmed either")
    P.press("the Buy next key", AGB_SnipeBuy)
    P.eq(#quotes, 1, "the next press asks for the price")
    P.click(head("buy"))
    local was = Sn.Pending()
    P.press("the Buy next key", AGB_SnipeBuy)
    P.expect(item(DEAL) and was and Sn.Pending() and Sn.Pending().status == was.status, "the press opens Buy now and confirms nothing", was and was.status)
    P.game("the player cancels", function() Sn.CancelPurchase() end)
    quotes[1] = nil
    P.wait(1)

    P.step("Buy next takes the top Buy now row, and nothing once Buy now is empty")
    P.press("the Buy next key", AGB_SnipeBuy)
    P.expect(#quotes == 1 and quotes[1] == DEAL, "Buy next asks for a price on the deal", tostring(quotes[1]))
    P.game("the player cancels, then skips the deal", function() Sn.CancelPurchase(); Sn.Skip(Sn.Hits()[1]) end)
    P.wait(1)
    P.expect(plain(P, head("buy").head):find("^Buy now  0"), "Buy now is empty", plain(P, head("buy").head))
    P.expect(plain(P, head("no").head):find("1 bought or skipped", 1, true), "the skipped herb is counted under Not now", plain(P, head("no").head))
    P.press("the Buy next key", AGB_SnipeBuy)
    P.eq(#quotes, 1, "nothing near or dear is bought")
    for n, fn in pairs(saved) do C[n] = fn end
  end,
}
