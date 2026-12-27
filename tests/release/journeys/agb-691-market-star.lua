-- Market's watched star (AGB-691): none on the rows of All watched or a watch group, where every row is watched; it marks
-- the watched items among search results and among a piece of gear's opened versions.
local LINEN = 2589

local function mkt(P) return P.view().pages.market end

-- The item rows on screen, top to bottom.
local function drawn(P, mv)
  local out = {}
  for _, c in ipairs(P.all({ kind = "Button", within = mv.results.panel or mv.results.frame or P.window() })) do
    local d = c.f.data
    if d and d.kind == "item" and c.f.star then out[#out + 1] = c.f end
  end
  return out
end

local function noStar(P, mv, what)
  local rows = drawn(P, mv)
  if not P.expect(#rows > 0, what .. " lists rows") then return end
  for _, r in ipairs(rows) do
    P.expect(not r.star:IsShown(), what .. ": no star on " .. tostring(r.data.displayName))
  end
end

return {
  title = "A player reads Market's watched rows without stars, then finds the watched ones by their star in a search",
  covers = { "agb-691-market-star" },
  features = { "How it works" },
  boot = { pro = false },
  run = function(P)
    local A, M, W = P.A, P.A.Market, P.A.Watch
    local s = A.UI.Settings()

    -- A piece of gear with at least two versions Auctionator prices on their own.
    local base, version
    for key, list in pairs(M.VariantMap()) do
      for _, v in ipairs(list) do
        if v.key ~= tostring(key) and M.NameOf(M.ParseKey(v.key).itemID) then
          if not version or v.key < version then base, version = M.ParseKey(v.key).itemID, v.key end
        end
      end
    end
    if not P.expect(version, "setup: the price database holds a piece of gear with versions") then return end
    local group
    P.game("the player watches Linen Cloth and, in a group of their own, one version of a piece of gear", function()
      W.Add(s, LINEN)
      group = W.Create(s, "My gear")
      W.Add(s, version, group)
    end)

    P.step("All watched and a group's rows carry no star")
    P.open("market")
    local mv = mkt(P)
    noStar(P, mv, "All watched")
    P.click({ text = "My gear", within = mv.groupList })
    P.eq(mv:Group(), group, "the group opens")
    noStar(P, mv, "a watch group")
    P.click({ text = "All watched", within = mv.groupList })

    P.step("search results mark the watched item with a star, the others not")
    P.type(mv.searchBox.edit, "linen", { enter = true })
    P.wait(1)
    local starred, plain
    for _, r in ipairs(drawn(P, mv)) do
      if r.data.itemID == LINEN then starred = r.star:IsShown()
      elseif not r.data.pinned and r.star:IsShown() then plain = r.data.displayName end
    end
    P.eq(starred, true, "Linen Cloth, watched, has its star in the results")
    P.expect(not plain, "no star on an item not watched", plain)

    P.step("an opened piece of gear marks its watched version")
    P.type(mv.searchBox.edit, M.NameOf(base), { enter = true })
    P.wait(1)
    local function rowOf(key)
      for _, r in ipairs(drawn(P, mv)) do if r.data.key == key then return r end end
    end
    if not rowOf(version) then
      local opener
      for _, r in ipairs(drawn(P, mv)) do
        if r.data.itemID == base and r.expand:IsShown() then opener = opener or r end
      end
      if not P.expect(opener, "the gear's row has a [+] for its other versions") then return end
      P.click(opener.expand)
    end
    local row = rowOf(version)
    if P.expect(row, "the watched version is listed") then
      P.expect(row.star:IsShown(), "and has its star")
      for _, r in ipairs(drawn(P, mv)) do
        if r.data.itemID == base and not r.data.pinned then P.expect(not r.star:IsShown(), "an unwatched version has none") end
      end
    end
  end,
}
