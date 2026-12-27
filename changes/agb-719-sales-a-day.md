---
section: changed
---
- **Sell speed says about how many sell a day, for every item on the AH
  (AGB-719).** It is read from Auctionator's scans, in the item tooltip and
  on Market: "Fast, ~120 a day".
  - **Every item:** each scan now counts for all the items in it, not only
    the 500 you trade, watch, craft or hold.
  - **Closer:** half the items read within 1.7 times what hourly AH data
    says. Busy items used to read about a third of it.
  - **Used by:** the Sniper, the Plan, Crafts, Farming and the days of sales
    warnings, so what they suggest changes, most on busy items.
  - **Once a day is enough:** scans up to 26 hours apart now count, but more
    scans read better.
  - **Limit:** items that sell less than one a day still read too high.
