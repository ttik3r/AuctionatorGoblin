-- The AH panel's To Auctionator List button (AGB-733): greyed with its reason when a tab's rows hold nothing to buy, and
-- an old Plan list goes when the Plan has no buys left, so its stale buys are not searched and bought.
local function plain(P, s) return P.Ids.plain(s or "") end

return {
  name = "agb-733-list-button",
  title = "A Goblinomics player puts the Plan on an Auctionator List, then the Plan has nothing to buy: the button removes the old list, then greys and says why",
  covers = { "agb-733-list-button" },
  features = { "Goblinomics tools" },
  boot = { pro = true },
  run = function(P)
    local A = P.A
    local lists = P.PG.data.shoppingLists
    local PLAN = A.ListNames.PLAN
    local function planTab()
      P.ah(true)
      local panel = A.UI.AHPanelFrame()
      for _, t in ipairs(panel.tabs) do if t.key == "plan" and t:IsVisible() then P.click(t) end end
      P.wait(3)
      return panel
    end
    -- Turns the Plan's Disenchant chip, its only buys, off or on by a click in the window.
    local function buys()
      P.ah(false)
      P.open("plan")
      P.wait(3)
      P.click(P.view().pages.goldmaking.planView.chips.de)
      return planTab()
    end

    P.step("the Plan has buys: the button puts them on the list")
    lists[PLAN] = nil
    local panel = planTab()
    P.expect(panel.listBtn:IsEnabled(), "the button is on")
    P.click(panel.listBtn)
    P.expect(#(lists[PLAN] or {}) > 0, "the list holds the buys")

    P.step("only stock and craft steps are left: the button removes the old list and says so")
    panel = buys()
    P.expect(#panel.events > 0, "the Plan tab still has steps")
    P.expect(panel.listBtn:IsEnabled(), "the button is on while the old list is there")
    local tip = P.hover(panel.listBtn)
    P.expect(tip and tip:find("removes the old", 1, true), "its tooltip says a click removes the old list", tip)
    P.unhover()
    local mark = #P.PG.chat
    P.click(panel.listBtn)
    P.eq(lists[PLAN], nil, "the old list is gone")
    local said = {}
    for i = mark + 1, #P.PG.chat do said[#said + 1] = plain(P, tostring(P.PG.chat[i])) end
    P.expect(table.concat(said, "\n"):find('Old Auctionator List "(AGB) Plan" removed', 1, true), "the chat says so", table.concat(said, " / "))

    P.step("nothing left to do: the button is grey and its tooltip says why")
    P.expect(panel.listBtn:IsVisible() and not panel.listBtn:IsEnabled(), "the button is grey")
    tip = P.hover(panel.listBtn)
    P.expect(tip and tip:find("Nothing to add", 1, true), "its tooltip says there is nothing to add", tip)
    P.unhover()
    P.look("AH panel, Plan with nothing to buy")

    P.step("the buys are back: so is the button")
    panel = buys()
    P.expect(panel.listBtn:IsEnabled(), "the button is on")
    P.click(panel.listBtn)
    P.expect(#(lists[PLAN] or {}) > 0, "and puts them on the list again")
  end,
}
