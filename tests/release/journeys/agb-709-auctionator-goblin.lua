-- The rename (AGB-709): a player's first login as Auctionator Goblin, with the saves Forever Auctionator Ledger wrote
-- (AHLEDGER_*, which the stub folder loads) and its key bound. Records, settings, safety copy and key move by
-- themselves and are still there after a logout and login.
local NAME, KEY = "agb-709-auctionator-goblin", "CTRL-F10"
local OLD_SALE, COPY_SALE = "Relic of the Old Ledger", "Relic of the Safety Copy"

local function copy(t)
  if type(t) ~= "table" then return t end
  local out = {}
  for k, v in pairs(t) do out[k] = copy(v) end
  return out
end

local function sale(db, name)
  local s = copy(db.sales[#db.sales])
  s.id, s.t, s.itemName, s.itemID, s.link = db.nextId, time(), name, 2589, nil
  db.nextId = db.nextId + 1
  db.sales[#db.sales + 1] = s
end

local oldSales -- the sales in the old save

-- This journey's first process only: before the add-on loads, the client holds the old names and no new ones. The mock
-- client is loaded by engine/child.lua after this file, so the data setup is wrapped as load.lua returns.
if arg and arg[1] == "journey" and arg[2] == NAME and not table.concat(arg, " "):find("phase=2", 1, true) then
  local realDofile = dofile
  dofile = function(path)
    local result = realDofile(path)
    if path == "playground/wow/load.lua" then
      dofile = realDofile
      local generate = PG.data.generate
      PG.data.generate = function(seed)
        generate(seed)
        local db = AGB_DB
        db.version, db.settings.setupDone, db.settings.verdictMargin = 5, true, 10
        -- an old save in use has had its one-time record fixes, so this login takes no copy of its own
        db.restrictedFixed, db.restrictedGoldFixed, db.twinsFixed = true, true, true
        db.applied = {}
        for _, step in ipairs({ "repairKeys", "ruleset", "surnameRealmKeys", "charKeyMerge", "ah", "seenMail", "repairKind", "sendPostage2", "cancelFeeBuyRuns", "journalatorPairs", "relink", "saleClamp", "versions", "restrictedGold", "saleLinks" }) do db.applied[step] = true end
        sale(db, OLD_SALE)
        oldSales = #db.sales
        local kept = copy(db)
        sale(kept, COPY_SALE)
        AHLEDGER_DB = db
        AHLEDGER_META = { t = time() - 60, counts = { total = oldSales }, version = 5 }
        AHLEDGER_BAK = { safety = { t = time() - 3600, reason = "before reset", counts = { total = oldSales + 1 }, data = kept } }
        AGB_DB, AGB_META, AGB_BAK = nil, nil, nil
        PG.bindings[KEY] = "FAL_TOGGLE"
      end
    end
    return result
  end
end

local function records(P)
  P.open("activity")
  P.see(OLD_SALE, "Activity lists the sale recorded before the rename")
end

local function margin(P)
  P.open("settings")
  if not P.settingsCard("selling", "verdict") then return end
  local rec = P.view().pages.settings.keys.verdictMargin
  P.settingsReach(rec.control.edit)
  P.eq(rec.control.edit:GetText(), "10%", "the margin the player had set is still set")
end

return {
  name = NAME,
  title = "A Forever Auctionator Ledger player logs in to Auctionator Goblin and finds records, settings, safety copy and keys",
  covers = { "agb-709-auctionator-goblin" },
  features = { "Setup, profiles and settings" },
  boot = { pro = false },
  phases = {
    function(P)
      P.step("the first login moves the old saves to the new names")
      P.expect(AHLEDGER_DB == nil and AHLEDGER_META == nil and AHLEDGER_BAK == nil, "the old names are emptied")
      P.expect(AGB_DB and oldSales and #AGB_DB.sales >= oldSales, "AGB_DB holds the old records")
      P.expect(AGB_BAK and AGB_BAK.safety and AGB_BAK.safety.reason == "before reset", "AGB_BAK holds the old safety copy")

      P.step("/agb opens the window with the old records and settings")
      P.slash("/agb")
      records(P)
      margin(P)

      P.step("the key opens the window through its AGB command")
      P.settingsCard("everyday", "keys")
      local row = P.view().pages.settings.keyRows.AGB_TOGGLE
      P.eq(P.Ids.text(row.button), GetBindingText(KEY), "Settings > Key bindings shows the old key on Open the window")
      P.eq(GetBindingAction(KEY), "AGB_TOGGLE", "the key is bound to the new command")

      P.step("the safety copy taken before the rename restores")
      P.settingsData("backups")
      local page = P.view().pages.settings
      local asked, show = nil, StaticPopup_Show
      StaticPopup_Show = function(which, text, a, data) asked = { which = which, data = data }; return show(which, text, a, data) end
      P.settingsReach(page.restoreButtons.safety)
      P.click(page.restoreButtons.safety)
      StaticPopup_Show = show
      if P.expect(asked and asked.which == "AGB_RESTORE_BACKUP", "Restore safety copy asks first") then
        P.press("confirm the restore", StaticPopupDialogs[asked.which].OnAccept, nil, asked.data)
        P.open("activity")
        P.see(COPY_SALE, "the sale only the safety copy held is back")
      end
    end,
    function(P)
      P.step("after a logout and login the records and settings are still there")
      P.expect(AHLEDGER_DB == nil, "nothing is left under the old name")
      P.slash("/agb")
      records(P)
      P.see(COPY_SALE, "with what the safety copy restored")
      margin(P)
    end,
  },
}
