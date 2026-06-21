--[[
    Prestige

    Lets a max-level character reset back to level 1 (55 for Death Knights,
    matching WotLK's own starting level for the class), via a dedicated
    gossip NPC.

    Equipped gear is mailed back rather than lost. Spells, action bars,
    quest progress, and any tamed pet are wiped as part of the reset (a
    half-reset character with max-level spells still castable at level 1
    would be a broken state, not a real "start over"). Starting gear is
    pulled live from charstartoutfit_dbc and starting location from
    playercreateinfo - the same data actual character creation uses -
    rather than a hand-maintained duplicate of that data.

    Knows nothing about what (if anything) a prestige is actually
    rewarded with - prestige_api.lua exposes RegisterOnPrestigeHandler
    for any other module to react to a prestige however it wants, without
    this module needing to know who's listening or what they do.

    @module prestige
]]

dofile("lua_scripts/prestige/prestige_config.lua")

local PrestigeAPI = require("prestige_api")

local NPC_ID = PRESTIGE_CONFIG.NPC_ID
local REQUIRED_LEVEL = PRESTIGE_CONFIG.REQUIRED_LEVEL
local DK_START_LEVEL = PRESTIGE_CONFIG.DEATH_KNIGHT_START_LEVEL
local REQUIRED_FREE_BAG_SLOTS = PRESTIGE_CONFIG.REQUIRED_FREE_BAG_SLOTS
local LOGOUT_DELAY_MS = PRESTIGE_CONFIG.LOGOUT_DELAY_MS

local DEATH_KNIGHT_CLASS = 6
local EQUIPMENT_SLOT_START = 0
local EQUIPMENT_SLOT_END = 18

local RED = "|cffff0000"
local GREEN = "|cff00ff00"

-- ============================================================================
-- HELPERS
-- ============================================================================

local function GetPrestigeLevel(guid)
    local result = CharDBQuery("SELECT prestige_level FROM prestige_stats WHERE player_id = " .. guid)
    return result and result:GetUInt32(0) or 0
end

-- SendMail's own cap on items per call (Mail.h MAX_MAIL_ITEMS) - items
-- split across multiple mails if exceeded
local MAX_MAIL_ITEMS = 12

local function RemoveAndMailEquippedItems(player)
    local guid = player:GetGUIDLow()
    local items = {} -- flat list: entry1, amount1, entry2, amount2, ...

    for slot = EQUIPMENT_SLOT_START, EQUIPMENT_SLOT_END do
        local item = player:GetEquippedItemBySlot(slot)
        if item then
            local entry = item:GetEntry()
            local count = item:GetCount()

            player:RemoveItem(item, count)
            table.insert(items, entry)
            table.insert(items, count)
        end
    end

    if #items == 0 then
        return
    end

    local unpackFn = table.unpack or unpack
    for i = 1, #items, MAX_MAIL_ITEMS * 2 do
        local chunkEnd = math.min(i + MAX_MAIL_ITEMS * 2 - 1, #items)
        -- stationery 41 = MAIL_STATIONERY_DEFAULT (Mail.h) - a normal
        -- mail showing the attached item's own icon
        SendMail(
            PRESTIGE_CONFIG.MAIL_SUBJECT, PRESTIGE_CONFIG.MAIL_BODY, guid, guid,
            41, 0, 0, 0,
            unpackFn(items, i, chunkEnd)
        )
    end

    player:SendBroadcastMessage("Your equipped items have been mailed to you.")
end

-- Gives the real starting-gear kit for this race/class/gender, read from
-- charstartoutfit_dbc (the SQL mirror of the real client CharStartOutfit.dbc
-- data).
local function GiveRealStartingGear(player)
    local race = player:GetRace()
    local class = player:GetClass()
    local gender = player:GetGender()

    local columns = {}
    for i = 1, 24 do
        table.insert(columns, "ItemID_" .. i)
    end

    local result = WorldDBQuery(string.format(
        "SELECT %s FROM charstartoutfit_dbc WHERE RaceID = %d AND ClassID = %d AND SexID = %d",
        table.concat(columns, ", "), race, class, gender
    ))

    if not result then
        return
    end

    -- 0 or negative means no item in that slot
    for i = 0, 23 do
        local itemId = result:GetInt32(i)
        if itemId > 0 then
            player:AddItem(itemId, 1)
        end
    end
end

-- Teleports to the real racial/class starting location, read live from
-- playercreateinfo (same table actual character creation uses)
local function TeleportToRealStartingLocation(player)
    local race = player:GetRace()
    local class = player:GetClass()

    local result = WorldDBQuery(string.format(
        "SELECT map, position_x, position_y, position_z, orientation FROM playercreateinfo WHERE race = %d AND class = %d",
        race, class
    ))

    if not result then
        return
    end

    player:Teleport(result:GetUInt32(0), result:GetFloat(1), result:GetFloat(2), result:GetFloat(3), result:GetFloat(4))
end

-- ResetTalents clears talent points/tree state and refunds spent points.
-- RemoveSpell removes a learned spell. Both update live state and the
-- DB immediately, not just the DB.
local function ResetSpellsAndTalents(player)
    player:ResetTalents(true)

    for _, spellId in ipairs(player:GetSpells()) do
        player:RemoveSpell(spellId)
    end
end

local function WipeCharacterProgress(guid)
    CharDBExecute("DELETE FROM character_action WHERE guid = " .. guid)
    CharDBExecute("DELETE FROM character_queststatus WHERE guid = " .. guid)
    CharDBExecute("DELETE FROM character_queststatus_rewarded WHERE guid = " .. guid)
    CharDBExecute("DELETE FROM character_queststatus_daily WHERE guid = " .. guid)
    CharDBExecute("DELETE FROM character_queststatus_weekly WHERE guid = " .. guid)
    CharDBExecute("DELETE FROM character_queststatus_seasonal WHERE guid = " .. guid)
    CharDBExecute("DELETE FROM character_queststatus_monthly WHERE guid = " .. guid)

    local petResult = CharDBQuery("SELECT id FROM character_pet WHERE owner = " .. guid)
    if petResult then
        repeat
            local petGuid = petResult:GetUInt32(0)
            CharDBExecute("DELETE FROM pet_spell WHERE guid = " .. petGuid)
            CharDBExecute("DELETE FROM pet_spell_cooldown WHERE guid = " .. petGuid)
            CharDBExecute("DELETE FROM pet_aura WHERE guid = " .. petGuid)
            CharDBExecute("DELETE FROM character_pet WHERE id = " .. petGuid)
        until not petResult:NextRow()
    end
end

local function IsEligibleToPrestige(player)
    return player:GetLevel() >= REQUIRED_LEVEL
        and player:GetInventoryFreeSlots() >= REQUIRED_FREE_BAG_SLOTS
        and not player:GetPet()
end

-- Messages every unmet requirement, not just the first one found
local function ShowIneligibleReasons(player)
    if player:GetLevel() < REQUIRED_LEVEL then
        player:SendBroadcastMessage("You must reach level " .. REQUIRED_LEVEL .. " before you can prestige.")
    end
    if player:GetInventoryFreeSlots() < REQUIRED_FREE_BAG_SLOTS then
        player:SendBroadcastMessage("You need at least " .. REQUIRED_FREE_BAG_SLOTS .. " free bag slots to prestige.")
    end
    if player:GetPet() then
        player:SendBroadcastMessage("You must dismiss your pet before prestiging.")
    end
end

-- ============================================================================
-- CORE PRESTIGE ACTION
-- ============================================================================

local function DoPrestige(player)
    local guid = player:GetGUIDLow()

    RemoveAndMailEquippedItems(player)

    local newLevel = (player:GetClass() == DEATH_KNIGHT_CLASS) and DK_START_LEVEL or 1
    player:SetLevel(newLevel)

    ResetSpellsAndTalents(player)
    WipeCharacterProgress(guid)
    GiveRealStartingGear(player)

    local newPrestigeLevel = GetPrestigeLevel(guid) + 1
    CharDBExecute(string.format(
        "INSERT INTO prestige_stats (player_id, prestige_level) VALUES (%d, %d) " ..
        "ON DUPLICATE KEY UPDATE prestige_level = %d",
        guid, newPrestigeLevel, newPrestigeLevel
    ))

    PrestigeAPI.FireOnPrestige(player, { newPrestigeLevel = newPrestigeLevel })

    local logoutSeconds = LOGOUT_DELAY_MS / 1000
    player:SendBroadcastMessage(RED .. "You have prestiged!|r Your level has been reset to " .. newLevel .. ".")
    player:SendBroadcastMessage("You will be automatically logged out in " .. logoutSeconds .. " second(s) to complete the process.")
    player:SendNotification("Logging out in " .. logoutSeconds .. " second(s)...")
    player:GossipComplete()

    -- Ticks the on-screen notification down once per second - purely
    -- cosmetic, the actual logout below is scheduled independently and
    -- doesn't depend on this still being able to find the player
    local remainingSeconds = logoutSeconds - 1
    CreateLuaEvent(function()
        local p = GetPlayerByGUID(guid)
        if p and remainingSeconds > 0 then
            p:SendNotification("Logging out in " .. remainingSeconds .. " second(s)...")
        end
        remainingSeconds = remainingSeconds - 1
    end, 1000, logoutSeconds - 1)

    -- Small delay before teleporting/logging out, letting the level/item
    -- changes above settle before the client gets moved
    CreateLuaEvent(function()
        local p = GetPlayerByGUID(guid)
        if not p then return end

        TeleportToRealStartingLocation(p)

        CreateLuaEvent(function()
            local p2 = GetPlayerByGUID(guid)
            if p2 then p2:LogoutPlayer(true) end
        end, LOGOUT_DELAY_MS, 1)
    end, 500, 1)
end

-- ============================================================================
-- GOSSIP MENU
-- ============================================================================

-- Greeting text comes from sql/03_gossip_text.sql (E.g., npc_text 900100).
-- Prestige option is green + confirmation popup once eligible, red (no
-- popup) otherwise. "Never mind" is always added too - a gossip menu
-- with only one no-popup/no-code option gets auto-selected by the
-- client instead of showing at all, so this keeps both branches at two
-- options.
local function OnGossipHello(event, player, creature)
    player:GossipClearMenu()

    if IsEligibleToPrestige(player) then
        player:GossipMenuAddItem(9, GREEN .. "I am sure I want to Prestige!|r", 1, 100, false,
            "Are you sure you want to prestige? Your level, spells, talents, and quest progress will be reset.")
    else
        player:GossipMenuAddItem(9, RED .. "I would like to Prestige!|r", 1, 200)
    end

    -- this option is needed in order for the Gossip Menu to not auto select one of the options.
    player:GossipMenuAddItem(7, "Never mind", 1, 201)
    -- npc_text row ID matches NPC_ID by convention (sql/03_gossip_text.sql)
    player:GossipSendMenu(NPC_ID, creature)
end

local function OnGossipSelect(event, player, creature, sender, intid)
    if intid == 100 then
        DoPrestige(player)
    elseif intid == 200 then
        ShowIneligibleReasons(player)
        player:GossipComplete()
    elseif intid == 201 then
        player:GossipComplete()
    end
end

RegisterCreatureGossipEvent(NPC_ID, 1, OnGossipHello)
RegisterCreatureGossipEvent(NPC_ID, 2, OnGossipSelect)
