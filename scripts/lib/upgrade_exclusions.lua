-- Decisions: docs/systems/magic_conch_upgrades.md
-- Runtime exclusions are per provider. Keep the validated map intact: some
-- older providers replace ItemMaps themselves, including on preset changes.
local M = {}
local sources = {}
local base, visible

local function normalize(kind, id)
    return kind == "trinkets" and id % 32768 or id
end

function M.isExcluded(kind, id)
    id = normalize(kind, id)
    for _, ids in pairs(sources) do
        if ids[kind] and ids[kind][id] then return true end
    end
    return false
end

local function containsAll(snapshot, other)
    for kind, ids in pairs(other) do
        if not snapshot[kind] then return false end
        for id in pairs(ids) do
            if not snapshot[kind][id] then return false end
        end
    end
    return true
end

-- Validate and copy the complete replacement before changing the live view.
function M.replace(owner, ids)
    if type(owner) ~= "table" and type(owner) ~= "userdata"
        and (type(owner) ~= "string" or owner == "") then
        return false, "expected a mod or a non-empty provider name"
    end
    local snapshot
    if ids ~= nil then
        if type(ids) ~= "table" then return false, "expected an exclusion table" end
        for kind, values in pairs(ids) do
            if (kind ~= "collectibles" and kind ~= "trinkets") or type(values) ~= "table" then
                return false, "expected collectibles or trinkets ID sets"
            end
            for id, excluded in pairs(values) do
                if type(id) ~= "number" or id <= 0 or id % 1 ~= 0 or normalize(kind, id) == 0
                    or type(excluded) ~= "boolean" then
                    return false, "expected positive integer IDs and boolean values"
                end
                if excluded then
                    snapshot = snapshot or {}
                    snapshot[kind] = snapshot[kind] or {}
                    snapshot[kind][normalize(kind, id)] = true
                end
            end
        end
    end
    local previous = sources[owner]
    if snapshot == previous or (snapshot and previous and containsAll(snapshot, previous)
        and containsAll(previous, snapshot)) then return true, false end
    sources[owner] = snapshot
    base, visible = nil, nil
    return true, true
end

function M.reset()
    sources, base, visible = {}, nil, nil
end

function M.maps()
    local maps = ConchBlessing.ItemMaps
    if not maps or not next(sources) then return maps end
    if maps == base then return visible end
    local filtered = {}
    for origin, branches in pairs(maps) do
        for flag, branch in pairs(branches) do
            local kind = branch.itemData and branch.itemData.type == "trinket" and "trinkets" or "collectibles"
            if not M.isExcluded(kind, branch.upgradeId) then
                filtered[origin] = filtered[origin] or {}
                filtered[origin][flag] = branch
            end
        end
    end
    base, visible = maps, filtered
    return visible
end

-- Recheck the exact branch that was selected, never a new result for the
-- same answer, or the choice that happens to be showing on re-entry.
function M.matches(variant, subtype, key, target)
    local maps = M.maps()
    local item = ConchBlessing.ItemData and ConchBlessing.ItemData[key]
    if not maps or not item or type(subtype) ~= "number" then return false end
    local trinket = variant == PickupVariant.PICKUP_TRINKET
    local origin = trinket and ("T:" .. (subtype % 32768)) or ("C:" .. subtype)
    local branch = maps[origin] and maps[origin][item.flag]
    return branch ~= nil and branch.itemKey == key and branch.upgradeId == target
end

return M
