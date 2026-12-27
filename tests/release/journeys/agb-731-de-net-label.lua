-- The Disenchant deal tooltip says its DE value is net (AGB-731): the material prices under it are before the AH cut.
return {
  title = "A player hovers a Disenchant deal and reads that the DE value is net, above the material prices",
  covers = { "agb-731-de-net-label" },
  features = { "Goblinomics tools" },
  boot = { pro = true },
  run = function(P)
    local A, plain = P.A, P.Ids.plain
    P.step("hover a deal in Disenchant")
    P.open("de")
    P.wait(3)
    local row
    for _, c in ipairs(P.all({ kind = "Button", within = P.view().pages.goldmaking.de.list.frame })) do
      local d = c.f.data
      if d and d.de and d.itemID and d.mats and not row then row = c.f end
    end
    if not P.expect(row, "Disenchant lists a deal") then return end
    local tip = plain(P.hover(row) or "")
    local ah = row.data.ah == "blackwater" and A.L["Blackwater"] or A.L["faction AH"]
    local label = A.L["DE value at the %s, net"]:format(ah)
    local at = tip:find(label, 1, true)
    P.expect(at, "the value is labelled " .. label, tip)
    P.expect(at and tip:find(plain(A.Util.Coins(row.data.de, true)), at, true), "with the net value beside it", tip)
    P.look("disenchant deal tooltip, net value")
    P.unhover()
  end,
}
