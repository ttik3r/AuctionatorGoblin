-- The Sniper's scan results in sections (AGB-713): what to buy now, and everything else the scan looked at or still has
-- to. Pure over Sniper.Entries() and the listings the page shows; the page folds and draws them (UI/SniperPage.lua).
--
--   Build(entries, live, shown) -> { near, no, todo, reasons } or nil without a scan. Buy now is the page's own list, the
--       listings at or under Buy at (shown); an item of it is in no other section.
--     near     the cheapest listing is up to Flip.NEAR times the Buy at price, and would profit at it; nearest first
--     no       the rest, by REASONS, then nearest first; each { entry = e, why = a reason }
--     todo     not searched yet, in the scan's order
--     reasons  { { why, n } } of `no`, in the order of REASONS
--   ReasonText(why, n) -> "12 too expensive"
local A = AGB
local L = A.L
local X = {}
A.SniperSections = X

X.REASONS = { "dear", "noProfit", "none", "hidden", "gone", "noPrice", "old", "failed" }
local TEXT = { dear = L["%d too expensive"], noProfit = L["%d no profit"], none = L["%d not listed"],
  hidden = L["%d hidden (trust or profit)"], gone = L["%d bought or skipped"], noPrice = L["%d without a market value"],
  old = L["%d with an old price"], failed = L["%d no answer from the AH"] }
local ORDER = {}
for i, k in ipairs(X.REASONS) do ORDER[k] = i end

function X.ReasonText(why, n) return TEXT[why]:format(n) end

local function over(e) return e.best and e.best.unitPrice / e.best.threshold or math.huge end

local function reason(e, live)
  if e.out ~= "seen" then return e.out end
  local b = e.best
  if not b then return live[e.itemID] and "hidden" or "gone" end
  if A.Market.AfterCut(b.value, nil, b.cut) <= b.threshold then return "noProfit" end
  return over(e) > A.Flip.NEAR and "dear" or nil
end

function X.Build(entries, live, shown)
  if not entries then return nil end
  local buy = {}
  for _, h in ipairs(shown) do buy[h.itemID] = true end
  local out = { near = {}, no = {}, todo = {}, reasons = {} }
  local count = {}
  for i, e in ipairs(entries) do
    if buy[e.itemID] or A.IgnoredItems.IsID(e.itemID) then -- Buy now has it, or the player wants no word of it
    elseif not e.out then out.todo[#out.todo + 1] = e
    else
      local why = reason(e, live)
      if why then
        count[why] = (count[why] or 0) + 1
        out.no[#out.no + 1] = { entry = e, why = why, i = i }
      else out.near[#out.near + 1] = { entry = e, i = i } end
    end
  end
  local function nearer(a, b)
    local x, y = over(a.entry), over(b.entry)
    if x ~= y then return x < y end
    return a.i < b.i
  end
  table.sort(out.near, nearer)
  table.sort(out.no, function(a, b)
    if a.why ~= b.why then return ORDER[a.why] < ORDER[b.why] end
    return nearer(a, b)
  end)
  for _, k in ipairs(X.REASONS) do if count[k] then out.reasons[#out.reasons + 1] = { why = k, n = count[k] } end end
  return out
end
