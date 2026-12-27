-- The words of a deal's plan (Ledger/Flip.lua), read by the AH panel's Flip tab (UI/FlipPane.lua) and the Sniper's detail
-- pane (UI/SniperDetail.lua), so both say the same. No frames and no colours: a tone names what a figure is.
--   Why(v)          why a deal is passed over: a word or two, and a sentence
--   Verdict(v)      text, tone ("good" | "check" | "wait" | "skip")
--   Trust(level)    "high confidence" ..., nil when not rated
--   Steps(v)        the three steps, { title, sub, amount (copper), tone ("money" | "profit" | "unknown"), extra } each
--   Deposit(v)      its label, and copper (nil: unknown)
--   Sells(v)        how fast it sells, and the time for this plan ("": none)
--   Button(step, info, ready) the button's text and whether it takes a press, of Flip.Step's step; "" when there is none
--   Explain(v, i)   a help spec (Skin's Tip:Help): how the numbers of step i were made
-- v: Flip.View's deal.
local A = AGB
local L = A.L
local U = A.Util
local T = {}
A.FlipText = T

-- { on its row, in the plan }
local WHY = {
  held = { L["held"], L["You hold a day of sales already."] },
  idle = { L["no sales"], L["None sold between your scans."] },
  version = { L["other versions"], L["Only other versions are listed."] },
  none = { L["none listed"], L["Nobody else sells it now."] },
  dear = { L["too dear"], L["It costs too much to resell."] },
  limit = { L["over Buy at"], L["Its price is far over your Buy at price."] },
  gold = { L["no gold"], L["One costs more than you may spend."] },
  margin = { L["no profit"], L["Listings in the way leave no profit."] },
  falling = { L["falling"], L["The low price looks like the new price."] },
  gap = { L["unsure"], L["No scan yesterday: too unsure to buy."] },
  old = { L["not seen"], L["Not in today's scan."] },
  stale = { L["not seen"], L["Not in today's scan."] },
  volatile = { L["unsteady"], L["Its price jumps too much to plan on."] },
  other = { L["no price"], L["Too few days of prices."] },
}
local TRUST = { high = L["high confidence"], medium = L["medium confidence"], low = L["low confidence"] }

local function coins(v) return U.CoinsShort(math.floor((v or 0) + 0.5)) end
local function pct(share) return math.floor(share * 100 + 0.5) end
local function net(v) return A.Market.AfterCut(v.list, nil, v.market.cut) end

function T.Why(v)
  local w = WHY[v.why] or WHY.other
  return w[1], w[2]
end

function T.Trust(level) return TRUST[level] end

function T.Verdict(v)
  if v.done then return L["Bought"], "good" end
  if v.kind == "buy" then return L["Buy now"], "good" end
  if v.kind == "check" then return L["Worth checking"], "check" end
  if v.kind == "wait" then return L["Wait: over the max price"], "wait" end
  return L["Skip"] .. ": " .. select(2, T.Why(v)), "skip"
end

local function span(hours)
  if hours < 1 then return L["under an hour"] end
  if hours < 48 then return L["about %dh"]:format(math.floor(hours + 0.5)) end
  return L["about %dd"]:format(math.floor(hours / 24 + 0.5))
end

function T.Steps(v)
  local p = v.plan
  if v.done then
    local profit = net(v) * v.done.qty - v.done.spent
    return { { title = L["Bought %d"]:format(v.done.qty), sub = L["%s each"]:format(coins(v.done.spent / v.done.qty)), amount = v.done.spent, tone = "money" },
      { title = L["List at %s for 24h"]:format(coins(v.list)), sub = L["When it is in your bags"] },
      { title = L["Profit"], sub = L["After the AH cut"], amount = profit, tone = "profit", extra = v.done.qty > 1 and L["%s each"]:format(coins(profit / v.done.qty)) or nil } }
  end
  local listSub = p and p.wall and L["1c under a wall of %d"]:format(p.wall.qty) or p and L["No wall in the way"]
    or L["The check looks for walls"]
  if v.kind == "buy" then
    local buy = p.top > p.low and L["Buy %d at %s to %s"]:format(p.qty, coins(p.low), coins(p.top)) or L["Buy %d at %s each"]:format(p.qty, coins(p.top))
    local each = p.qty > 1 and L["%s each"]:format(coins(p.profit / p.qty)) or nil
    local sells = p.hours and L["sells in %s"]:format(span(p.hours)) or nil
    return { { title = buy, sub = L["Pay at most %s each"]:format(coins(v.max)), amount = p.cost, tone = "money" },
      { title = L["List at %s for 24h"]:format(coins(p.list)), sub = listSub, amount = p.back, tone = "money",
        extra = p.fewer and L["As low as %s if you buy fewer"]:format(coins(p.fewer)) or nil },
      { title = L["Profit"], sub = L["%d%% on what you pay, after the AH cut"]:format(pct(p.profit / p.cost)), amount = p.profit,
        tone = "profit", extra = each and sells and each .. ", " .. sells or each or sells } }
  end
  if not v.list or v.max < 1 then
    return { { title = L["Not now"], sub = select(2, T.Why(v)) }, { title = L["List: no safe price"], sub = "" },
      { title = L["Profit"], sub = "", tone = "unknown" } }
  end
  local at1 = v.kind == "check" and v.current or v.max
  return { { title = L["Buy at %s or less"]:format(coins(v.max)), sub = v.current and L["Cheapest now %s"]:format(coins(v.current)) or L["Nobody else sells it now."] },
    { title = L["List at %s for 24h"]:format(coins(v.list)), sub = listSub },
    { title = v.kind == "check" and L["Profit on one"] or L["Profit on one at %s"]:format(coins(v.max)), sub = L["After the AH cut"],
      amount = net(v) - at1, tone = "profit" } }
end

function T.Deposit(v)
  local qty = v.done and v.done.qty or v.plan and v.plan.qty > 0 and v.plan.qty or 1
  return qty > 1 and L["Deposit for 24h, all %d"]:format(qty) or L["Deposit for 24h"], A.Flip.Deposit(v.itemID, qty)
end

local function pace(perDay)
  if perDay >= 100 then return L["Busy"] end
  if perDay >= 10 then return L["Steady"] end
  if perDay >= 1 then return L["Patchy"] end
  return L["Rare"]
end

local function perDayText(n) return n >= 10 and string.format("%d", math.floor(n + 0.5)) or string.format("%.1f", n) end

function T.Sells(v)
  if not v.perDay then return L["Sales unknown: buy one to try"], "" end
  return L["%s: about %s sold a day"]:format(pace(v.perDay), perDayText(v.perDay)),
    v.plan and v.plan.hours and L["sells in %s"]:format(span(v.plan.hours)) or ""
end

function T.Button(step, info, ready)
  if not ready then return L["Open the AH to buy"], false end
  if step == "check" then return L["Check price"], true end
  if step == "busy" or step == "held" then return L["Waiting..."], step == "held" end -- a hold ends on time, with no event
  if step == "buy" then return L["Buy %d for %s"]:format(info.qty, coins(info.cost)), true end
  if step == "confirm" then return L["Confirm %d for %s"]:format(info.qty, coins(info.totalPrice)), true end
  if step == "sent" then return L["Sent..."], false end
  return "", false
end

-- A gear listing with a price of its own has no run: its button buys that listing, and is empty when it is no buy or costs
-- over the max.
function T.ListingButton(v, row)
  if v.kind ~= "buy" and v.kind ~= "check" or row.unitPrice > (v.max or 0) then return "" end
  return L["Buy %d for %s"]:format(row.qty, coins(row.buyout or row.unitPrice))
end

-- ## How each step was made --------------------------------------------------------------------------------

function T.Explain(v, i)
  local p, m = v.plan, v.market
  local rows = {}
  local function row(text) rows[#rows + 1] = text end
  local function term(name, text) rows[#rows + 1] = { term = name, text = text } end
  local title
  if i == 1 then
    title = L["How many to buy, and for how much"]
    if v.usual then term(L["Usual price"], coins(v.usual)) end
    if v.max and v.max > 0 then
      term(L["Max price"], m.most and L["%s, the lower of your own Buy at price and what leaves %d%% profit"]:format(coins(v.max), pct(A.Flip.MIN_MARGIN))
        or L["%s, the lower of %d%% of the usual price and what leaves %d%% profit"]:format(coins(v.max), pct(m.pct), pct(A.Flip.MIN_MARGIN)))
    end
    if p and not v.done then
      row(L["The quantity makes the most profit from the listings at or under the max price."])
      row(L["It is at most a day of sales, less what you hold, and within your gold."])
    elseif not v.done then
      row(L["A scan shows the lowest price, not how many sit at each price. Check price counts them."])
    end
  elseif i == 2 then
    title = L["What to list it at"]
    if m and m.list then term(L["Resells for"], L["%s, the usual price less its usual dips"]:format(coins(m.list))) end
    if p and p.wall then row(L["%d are listed at %s. Those sell first, so you list 1c under them."]:format(p.wall.qty, coins(p.wall.unit)))
    elseif p and not v.done then row(L["The listings left under your price sell within %d hours, so they do not pull it down."]:format(A.PriceLevels.WALL_HOURS)) end
    if p and p.fewer then row(L["Listings you leave stay cheaper than yours. Buy fewer and you may have to go under them."]) end
  else
    title = L["What is left for you"]
    local qty, paid = p and p.qty, p and p.cost
    if v.done then qty, paid = v.done.qty, v.done.spent end
    if v.list and qty and qty > 0 then
      rows[#rows + 1] = { formula = L["%d x %s - %d%% AH cut - %s paid = %s"]:format(qty, coins(v.list), pct(m.cut), coins(paid), coins(net(v) * qty - paid)) }
    elseif v.list and v.max > 0 then
      local at = v.kind == "check" and v.current or v.max
      rows[#rows + 1] = { formula = L["%d x %s - %d%% AH cut - %s paid = %s"]:format(1, coins(v.list), pct(m.cut), coins(at), coins(net(v) - at)) }
    end
    if p and p.hours and p.ahead == 0 then row(L["Nothing is listed cheaper. At about %s sold a day, yours take %s."]:format(perDayText(v.perDay), span(p.hours)))
    elseif p and p.hours then row(L["%d are listed cheaper. With yours, at about %s sold a day, that takes %s."]:format(p.ahead, perDayText(v.perDay), span(p.hours)))
    elseif not v.perDay then row(L["How many sell a day is not known yet. A few Auctionator scans on different days show it."]) end
    row(L["The deposit is not in it: you get it back when the item sells, and lose it when it does not."])
  end
  return { title = title, sections = { { rows = rows } } }
end
