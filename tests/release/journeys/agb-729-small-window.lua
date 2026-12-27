-- The smallest window with the largest text: the settings link of a switched off tool stays inside its Bags column, and
-- every figure on top of Stats > Flips fits its box (AGB-729).
local function fits(P, fs, what)
  P.expect(fs:GetUnboundedStringWidth() <= fs:GetWidth() + 0.5, what .. " fits its box: " .. P.Ids.plain(fs:GetText() or ""),
    string.format("needs %.1f, box %.1f", fs:GetUnboundedStringWidth(), fs:GetWidth()))
end

return {
  name = "agb-729-small-window",
  title = "A player at the smallest window reads Bags with Disenchant off, and Stats > Flips",
  covers = { "agb-729-small-window" },
  features = { "Selling", "Stats" },
  boot = { pro = true },
  run = function(P)
    local A = P.A
    P.step("Disenchant is off: its Bags column links to the setting")
    A.Modules.Set("disenchant", false)
    P.open("bags")
    P.wait(4)
    local bc = P.view().pages.bags.columns
    P.click(bc.viewButtons.sell)
    local col
    for _, c in ipairs(bc.cols) do if c.action == "de" then col = c end end
    if not P.expect(col and col.settings and col.settings:IsVisible(), "the Disenchant column shows its settings link") then return end

    P.step("the smallest window with the largest text")
    P.size(840, 498)
    P.textSize("largest")
    P.wait(1)
    local link = col.settings
    P.expect(link:GetRight() <= col.body:GetRight(), "the link ends inside its column", tostring(link:GetRight() - col.body:GetRight()))
    P.look("bags with Disenchant off, smallest")
    P.click(link)
    P.eq(P.view().page, "settings", "a click opens the setting")

    P.step("Stats > Flips")
    P.open("stats")
    P.view().pages.stats:Select("flips")
    P.wait(1)
    local n = 0
    for _, c in ipairs(P.all({ kind = "Button", within = P.view().pages.stats.frame })) do
      local b = c.f
      if b.fullLabel and b.value and b.label then
        n = n + 1
        fits(P, b.label, "the label")
        fits(P, b.value, "the figure")
      end
    end
    P.expect(n == 5, "five figures", tostring(n))
    P.look("stats flips, smallest")
  end,
}
