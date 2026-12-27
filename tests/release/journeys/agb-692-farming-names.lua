-- Farming's Gathering lists name their items as soon as they load (AGB-692): after a login the client has not loaded
-- the gathered herbs yet; Where, Items got and What to gather read "?" until the load, then the name, with no click.
local SPELL_HERB = 2366 -- Herb Gathering
local FELWOOD_HERB, WINTER_HERB = 13463, 13467

return {
  title = "A player opens Farming > Gathering right after logging in and the herbs get their names as they load",
  covers = { "agb-692-farming-names" },
  features = { "What gets counted" },
  boot = { pro = false, data = "empty", size = "1300x700" },
  phases = {
    function(P)
      local win = {}
      P.game("the client reports the zone and the loot window", function()
        GetRealZoneText = function() return win.zone end
        GetSubZoneText = function() return "" end
        IsInInstance = function() return false end
        GetNumLootItems = function() return 1 end
        GetLootSlotType = function() return 1 end
        GetLootSourceInfo = function() return win.guid, 1 end
        GetLootSlotLink = function() return ("|cffffffff|Hitem:%d::::::::::::::|h[%s]|h|r"):format(win.id, C_Item.GetItemNameByID(win.id)) end
        GetLootSlotInfo = function() return nil, C_Item.GetItemNameByID(win.id), 2 end
      end)
      P.step("the player picks a herb in Felwood and one in Winterspring")
      for i, g in ipairs({ { "Felwood", FELWOOD_HERB }, { "Winterspring", WINTER_HERB } }) do
        win.zone, win.id, win.guid = g[1], g[2], "GameObject-0-0-0-0-18000" .. i .. "-" .. i
        P.event("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", SPELL_HERB)
        P.event("LOOT_READY")
        P.event("LOOT_SLOT_CLEARED", 1)
        P.event("LOOT_CLOSED")
        P.wait(30)
      end
    end,
    function(P)
      local names, unloaded = {}, {}
      P.game("the client has not loaded the two herbs yet", function()
        local nameByID, info = C_Item.GetItemNameByID, C_Item.GetItemInfo
        for _, id in ipairs({ FELWOOD_HERB, WINTER_HERB }) do names[id], unloaded[id] = nameByID(id), true end
        C_Item.GetItemNameByID = function(id) if not unloaded[id] then return nameByID(id) end end
        C_Item.GetItemInfo = function(id, ...) if not unloaded[id] then return info(id, ...) end end
      end)
      -- a new install opens the setup page a moment after login: the player skips it
      P.wait(3)
      if P.has("Skip setup") then P.click("Skip setup") end
      local function load(id)
        P.game("the client loads " .. names[id], function()
          unloaded[id] = nil
          P.PG.fireEvent("GET_ITEM_INFO_RECEIVED", id, true)
        end)
        P.wait(1)
      end
      local fp
      -- The text of column `key` of a list's row for item id; nil while the list has no such row.
      local function cell(list, key, id)
        local col
        for i, c in ipairs(list.columns) do if c.key == key then col = i end end
        local text
        list.scrollBox:ForEachFrame(function(row)
          if row.data and row:IsVisible() and row.data.itemID == id then text = P.Ids.plain(row.cells[col].fs:GetText() or "") end
        end)
        return text
      end
      local function placeRow(zone)
        local hit
        fp.places.scrollBox:ForEachFrame(function(row)
          if row.data and row:IsVisible() and row.data.place and row.data.place.zone == zone then hit = row end
        end)
        return hit
      end
      local function reads(list, key, id, what)
        P.eq(cell(list, key, id), "?", what .. " reads ? before the item loads")
      end
      local function named(list, key, id, what)
        local text = cell(list, key, id)
        P.expect(text and text:find(names[id], 1, true), what .. " names the item once it loads", tostring(text))
      end

      P.step("Where and Items got")
      P.open("farming")
      fp = P.view().pages.farming
      if not P.expect(placeRow("Felwood"), "Felwood is listed") then return end
      P.click(placeRow("Felwood"))
      P.click(fp.detailTabs.items)
      reads(fp.places, "what", FELWOOD_HERB, "Where")
      reads(fp.detailLists.items, "item", FELWOOD_HERB, "Items got")
      load(FELWOOD_HERB)
      named(fp.places, "what", FELWOOD_HERB, "Where")
      named(fp.detailLists.items, "item", FELWOOD_HERB, "Items got")

      P.step("What to gather")
      P.click(placeRow("Winterspring"))
      P.click(fp.detailTabs.what)
      reads(fp.detailLists.what, "item", WINTER_HERB, "What to gather")
      load(WINTER_HERB)
      named(fp.detailLists.what, "item", WINTER_HERB, "What to gather")
      named(fp.places, "what", WINTER_HERB, "Where")
    end,
  },
}
