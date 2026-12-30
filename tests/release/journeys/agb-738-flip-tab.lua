-- The window's Sniper tab is called Flip (AGB-738). The first phase uses no name of the tab, so a save it makes on an
-- older version loads in the second phase too: the last tool and view, the limits and My list are still there.
local HERB = 13463

local function plain(P, f) return P.Ids.plain(f:GetText() or "") end
local function page(P) return P.view().pages.goldmaking end
local function bind()
  SetBinding("F7", "AGB_SNIPE_SCAN")
  SetBinding("F8", "AGB_SNIPE_BUY")
end

return {
  name = "agb-738-flip-tab",
  title = "A Goblinomics player finds the Sniper tab as Flip, with the same settings, My list and keys",
  covers = { "agb-738-flip-tab" },
  features = { "Goblinomics tools" },
  boot = { pro = true },
  phases = {
    function(P)
      local Sn, st = P.A.Sniper, P.db().settings
      P.step("set limits, one item on My list, and leave the window on the tab's third view")
      P.game("My list holds one herb", function()
        for _, e in ipairs(Sn.List()) do Sn.Remove(e.itemID) end
        Sn.Add(HERB, { max = 4321 })
      end)
      P.game("the budget and the lowest profit are set", function() st.sniperBudget, st.sniperMinProfit = 5000000, 23456 end)
      P.open("snipe")
      P.click(page(P).flipsChip)
      P.eq(st.goldTab, "sniper", "the tab is saved")
      P.eq(st.sniperView, "flips", "and its view")
    end,
    function(P)
      local A, st = P.A, P.db().settings
      P.step("the tools open where they were left, on a tab called Flip")
      P.press("open the tools", A.UI.OpenPage, "goldmaking")
      P.wait(1)
      P.expect(page(P).flipsChip:IsVisible(), "the tab of before is open")
      P.eq(plain(P, P.view().tradeTabs.snipe), "Flip", "the tab says Flip")
      P.expect(plain(P, page(P).flipsChip):find("Cross-AH", 1, true) == 1, "its third view says Cross-AH", plain(P, page(P).flipsChip))
      P.eq(st.sniperView, "flips", "and is the one open")
      P.notSee("Sniper")
      P.look("flip tab, cross-ah view")

      P.step("the limits and My list are the same")
      P.eq(st.sniperBudget, 5000000, "the budget")
      P.eq(st.sniperMinProfit, 23456, "the lowest profit")
      local list = A.Sniper.List()
      P.expect(#list == 1 and list[1].itemID == HERB and list[1].max == 4321, "My list holds the herb at its own price")

      P.step("the keys set before are on the Flip rows of Key bindings")
      P.game("the client loads the player's keys", bind)
      P.open("settings")
      P.settingsCard("everyday", "keys")
      local rows = P.view().pages.settings.keyRows
      P.eq(P.Ids.text(rows.AGB_SNIPE_SCAN.button), GetBindingText("F7"), "the scan key")
      P.eq(P.Ids.text(rows.AGB_SNIPE_BUY.button), GetBindingText("F8"), "the buy key")
      P.expect(BINDING_NAME_AGB_SNIPE_SCAN:find("Flip: scan", 1, true) and BINDING_NAME_AGB_SNIPE_BUY:find("Flip: buy", 1, true),
        "the client's own key list names them Flip", BINDING_NAME_AGB_SNIPE_SCAN .. " / " .. BINDING_NAME_AGB_SNIPE_BUY)
      P.notSee("Sniper")
    end,
  },
}
