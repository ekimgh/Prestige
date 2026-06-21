--[[
    Prestige Configuration

    Plain Lua config table - all the tunables for the Prestige feature
    live here, nothing hardcoded in prestige.lua itself.

    @module prestige_config
]]

PRESTIGE_CONFIG = {
    -- creature_template entry for the gossip NPC (our own custom entry,
    -- reuses the real Chromie's CreatureDisplayID for the model only -
    -- never modifies the real Chromie rows)
    NPC_ID = 900100,

    -- Character level required before prestiging is allowed
    REQUIRED_LEVEL = 60,

    -- WotLK Death Knights can't go below level 55 (their real starting
    -- level) - every other class resets to 1
    DEATH_KNIGHT_START_LEVEL = 55,

    -- Free backpack/bag slots required to prestige (equipped gear gets
    -- mailed back, not stuffed into bags, so this is just a sanity margin)
    REQUIRED_FREE_BAG_SLOTS = 10,

    -- Delay before the forced logout that completes the prestige process
    LOGOUT_DELAY_MS = 10000,

    MAIL_SUBJECT = "Your Returned Gear (Prestige)",
    MAIL_BODY = "Your equipped gear has been mailed back to you after prestiging - it's above what a fresh prestige character can wear immediately, but it's yours again once you've leveled back up to it.",
}
