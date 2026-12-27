# Flip helper (AGB-727)

A **Flip** tab on the AH panel, in place of its Sniper tab: what to buy, how many, what to list it at, the profit and when it sells, for one deal at a time, and the buying itself. ttik3r picked layout B of the mockup: the deal list on top, the plan of the selected deal under it, a panel 340 wide, docked or floating. The window's Sniper page stays.

## Rules

- One press, one step: a search, a purchase quote or a confirm. Nothing runs from a timer or an event.
- Buying is Mass buy's run (`Ledger/MassBuy.lua`), which buys through the Sniper with its guards and confirmation window. No second purchase path.
- A scan knows an item's lowest price and total units only. Until a deal is checked, the plan shows the profit on one, never a total or "Buy now".
- No advice names an hour of the day (AGB-708: cheap hours do not repeat).

## Engine: `Ledger/Flip.lua` (`A.Flip`)

- **List at** = `DealMath.SellPrice(q, true)`, lowered to 1c under the first price level where the units standing before you reach `PriceLevels.WALL_HOURS` of sales. Sales unknown: 1c under the cheapest listing left. A search cut short: never above the last price it showed.
- **Max price** = the lower of the usual price times the buy share (`Sniper.DefaultPct`) and the list price after the cut less a `MIN_MARGIN` of 10%. A wall that lowers the list price lowers the max with it.
- **Quantity**: of the cheapest listings at or under the max, the number with the most profit, at most one day of sales less what you hold, bought here or with Mass buy in the last day (bought units wait in the mail, unseen) or may still get from a purchase without an answer, and what the Sniper's budget and per-purchase cap pay for. Sales unknown: one.
- **Deals** ("Worth checking"): `SniperPicks.Shown` and `SniperPicks.Small` (the same walk's deals under the Sniper's profit per unit), judged by the profit of the whole deal. Low-trust deals follow the Sniper's setting.
- **No deal**: the list says why (`SniperPicks.Blind`): no scan today, none the day before (a low price may be the new price), or nothing cheap enough.
- **Near max price**: watched and flipped items, then items of the whole scan (`SniperPicks.Near`) that would be a deal at the max price, with a deal's checks; at most 15 of each, the closest to the max first.
- **Not now**: watched and flipped items, and what you checked this session.
- **A press** (`Flip.Press`): Check price starts a run of Mass buy owned by `"flip"`; its answer makes the plan and revises the run to it, or stops it. Then Buy, Confirm, and "Check next".

## Mass buy additions

`Start` takes `owner`; `Status` returns `owner`, `book` (every listing of other sellers the search showed) and `full`; `Revise(qty, max)` changes the order while no purchase is out; `plain` leaves out gear with a price key of its own (random suffixes), which the item's price does not judge. A run with an owner takes only its owner's presses. The Mass buy tab shows no run that has an owner, and Flip does not start over an active Mass buy run.

## Last 24 hours: `Recorder/PriceHours.lua`

The lowest price of each hour of the last 24, from every scan, for the tracked items and the deals: `AGB_DB.priceHours[house][itemID] = "newest hour;low,low,..."`, at most `MAX_ITEMS` a house (tracked items and deals before small deals), dropped after a day. Hours with no scan are striped.

## Panel

- `UI/FlipPane.lua` draws list, plan, strip and the one button.
- `UI/AHPanel.lua`: `PANEL_W` 340, the Flip tab, and floating: drag the title bar or press Float, Dock puts it back. The place is kept (`settings.ahPanelPos`). A floating panel stays open when the AH closes, with the last prices and their age, and cannot buy.
