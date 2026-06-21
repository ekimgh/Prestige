--[[
    Prestige API

    Public entry point for other modules to react whenever a player
    prestiges, without Prestige needing to know who's listening or what
    they do in response - completely decoupled from any particular
    reward or effect.

    @module prestige_api
]]

local PrestigeAPI = {}

local handlers = {}

---
--- Registers a function to be called every time a player prestiges.
---
--- @param handler function(player, context) - context: { newPrestigeLevel: number }
---
function PrestigeAPI.RegisterOnPrestigeHandler(handler)
    table.insert(handlers, handler)
end

---
--- Calls every registered handler for this prestige event. For
--- prestige.lua's own internal use - other modules should never need to
--- call this themselves, only RegisterOnPrestigeHandler.
---
--- @param player Player The player who just prestiged
--- @param context table { newPrestigeLevel: number }
---
function PrestigeAPI.FireOnPrestige(player, context)
    for _, handler in ipairs(handlers) do
        handler(player, context)
    end
end

return PrestigeAPI
