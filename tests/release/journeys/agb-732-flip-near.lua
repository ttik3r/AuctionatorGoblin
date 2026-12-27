-- The Flip tab's Near the max price group (AGB-732) also holds the closest items of the whole market scan, not only the
-- ones you watch or flipped before.
return {
  name = "agb-732-flip-near",
  title = "A Goblinomics player finds an item a little over its max price that they do not follow",
  covers = { "agb-732-flip-near" },
  features = { "Goblinomics tools" },
  boot = { pro = true },
  run = function(P)
    local A = P.A
    P.step("open the Flip tab at the AH")
    P.ah(true)
    for _, t in ipairs(A.UI.AHPanelFrame().tabs) do if t.key == "flip" then P.click(t) end end
    local pane = A.UI.AHPanelFlipPane()
    P.see("Near the max price")

    P.step("fold the deals above, pick an item near its max price")
    for _, r in ipairs(pane.rows) do if r:IsVisible() and r.d and r.d.group == "check" then P.click(r) break end end
    local follow = {}
    for _, k in ipairs(A.Market.WatchItems(A.DB.Get().settings)) do follow[tonumber(k) or k] = true end
    for _, it in pairs(A.Flips.Matched(A.DB.Get()).byItem) do follow[it.itemID] = true end
    local near, row = {}, nil
    for _, d in ipairs(A.Flip.Groups().wait) do if not follow[d.itemID] then near[d.itemID] = true end end
    for _, r in ipairs(pane.rows) do if r:IsVisible() and r.d and near[r.d.itemID] and not row then row = r end end
    if not P.expect(row, "an item you do not follow is listed near its max price") then return end
    local id = row.d.itemID
    P.click(row)
    P.eq(pane:Selected(), id, "a click shows its plan")
    local v = A.Flip.View(id, time())
    P.expect(v.current > v.max and v.current <= v.max * A.Flip.NEAR, "it costs a little more than the max price")
    P.eq(P.Ids.plain(pane.btn:GetText() or ""), "Check price", "the button checks it, it does not buy")
    P.look("Flip, near the max price", { A.UI.AHPanelFrame() })
  end,
}
