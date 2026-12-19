-- Decisions: docs/items/mjolnir.md
-- Every C Section projectile owns its own throw, marks and recall. The
-- holder supplies the weapon, inventory, damage and kill credit.
local F = { active = {} }

function F.of(entity)
    if not entity or not TearVariant or entity.Type ~= EntityType.ENTITY_TEAR or entity.Variant ~= TearVariant.FETUS then return end
    local st = F.active[GetPtrHash(entity)]
    local ref = st and st.home.Ref
    if ref and ref:Exists() and GetPtrHash(ref) == GetPtrHash(entity) then return st end
end

function F.register(player, tear)
    local st = F.of(tear)
    if st then return st end
    st = { owner = EntityPtr(player), home = EntityPtr(tear), phase = "hand", marks = {}, held = {} }
    if not tear:HasTearFlags(TearFlags.TEAR_FETUS_BONE) then
        tear:AddTearFlags(TearFlags.TEAR_FETUS_BONE)
        st.addedBone = true
    end
    tear:GetData().cbMjolnirFetus = true
    F.active[GetPtrHash(tear)] = st
    return st
end

-- Leave native charge, spread, movement and lifetime to C Section.
function F.enabled(player)
    local item = CollectibleType and CollectibleType.COLLECTIBLE_C_SECTION
    return item and player and WeaponType and type(WeaponType.WEAPON_FETUS) == "number"
        and TearVariant and TearVariant.FETUS and TearFlags and TearFlags.TEAR_FETUS_BONE
        and player:HasCollectible(item)
end

local function nearest(home, enemies, valid)
    local target, best
    for _,npc in ipairs(enemies) do
        if valid(npc) then
            local gap = home.Position:Distance(npc.Position) - npc.Size
            if not best or gap < best then target, best = npc, gap end
        end
    end
    return target, best
end

function F.aim(st, home, reach, enemies, valid)
    local npc, gap = nearest(home, enemies, valid)
    st.near = npc ~= nil and gap <= reach
    local delta = npc and npc.Position - home.Position
    if delta and delta:Length() > 0.01 then st.aim = delta:Resized(1) end
    return npc, gap
end

function F.restore(st, drop, undress)
    drop(st)
    local home = st.home.Ref
    if home and home:Exists() then
        home:GetData().cbMjolnirFetus = nil
        local tear = home:ToTear()
        if st.addedBone and tear and tear.ClearTearFlags then tear:ClearTearFlags(TearFlags.TEAR_FETUS_BONE) end
    end
    local club = st.club and st.club.Ref
    if club and club:Exists() then
        club.Visible = true
        undress(club:ToKnife())
    end
end

function F.clear(drop, undress)
    for _,st in pairs(F.active) do F.restore(st,drop,undress) end
    F.active = {}
end

return F
