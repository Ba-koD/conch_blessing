-- What stands where EID describes a collectible. The description's Entity is not
-- always a pedestal: EID describes the spikes of Sanguine Bond as item 692 and
-- keeps the spikes, a GridEntity without Type or ToPickup, as the Entity; a crane
-- game's prize keeps the machine, and a held item has none. A description modifier
-- asks here instead of calling methods on descObj.Entity.
local M = {}

--- The pickup being described, or nil when it is anything else.
function M.pickup(descObj)
    local entity = descObj.Entity
    return entity and entity.ToPickup and entity:ToPickup() or nil
end

--- Whether a grid entity is described as an item (EID:IsGridEntity's own rule).
function M.isGrid(descObj)
    local entity = descObj.Entity
    return entity ~= nil and entity.Type == nil
end

return M
