-- EID's notes of what an item pool draw gave. From the first
-- MC_POST_GET_COLLECTIBLE of a draw EID keeps a crane game's prize (without
-- REPENTOGON, which reads it from the machine) and the item behind a pedestal
-- under Flip. The engine runs that callback for every nested draw too and not for
-- a draw answered in MC_PRE_GET_COLLECTIBLE, so when an item of ours draws several
-- times or replaces the result, EID would name an item that never appears.
-- Call before() when the draw starts and settle() once its item is known.
local M = {}

local function notes()
    if type(EID) ~= "table" or type(EID.postGetCollectible) ~= "function"
        or type(EID.CraneItemType) ~= "table" or type(EID.flipItemPositions) ~= "table" then return nil end
    return EID.CraneItemType, EID.flipItemPositions[Game():GetLevel():GetCurrentRoomIndex()] or {}
end

--- What EID has noted so far, or nil without EID.
function M.before()
    local cranes, flips = notes()
    if not cranes then return nil end
    local known = {}
    for key in pairs(cranes) do known[key] = true end
    for _, entry in pairs(flips) do known[entry] = true end
    return known
end

--- Puts `item` in place of what EID noted since `known`. A nil item means that
--- the engine draws after all: a crane is noted from that draw, and a pedestal
--- shows no Flip item instead of a wrong one.
function M.settle(known, poolType, item)
    local cranes, flips = notes()
    if not known or not cranes then return end
    for key in pairs(cranes) do
        if not known[key] then cranes[key] = nil end
    end
    for seed, entry in pairs(flips) do
        if not known[entry] and type(entry) == "table" then
            if item then entry[1] = item else flips[seed] = nil end
        end
    end
    if item then EID:postGetCollectible(item, poolType) end
end

return M
