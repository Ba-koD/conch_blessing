-- Use the engine's armor bypass while retaining invulnerable phases, damage
-- callbacks, attack ownership and kill credit. Callers own the proc scope.
local Lightning = {}

function Lightning.hit(target, amount, source, ref)
    local flags = DamageFlag and DamageFlag.DAMAGE_IGNORE_ARMOR or 0
    return target:TakeDamage(amount, flags, ref or EntityRef(source), 0)
end

function Lightning.isTarget(npc)
    return npc and npc:Exists() and not npc:IsDead() and npc:IsVulnerableEnemy()
        and npc:IsActiveEnemy(false) and not npc:HasEntityFlags(EntityFlag.FLAG_FRIENDLY)
end

-- One discharge per bolt, regardless of how many direct hits it made. The
-- caller supplies the actual scaled bolt power and keeps its damage scope.
-- Weak currents, visual flashes and the shock itself never call this.
function Lightning.discharge(amount, source, enemies)
    local room = Game():GetRoom()
    if type(room.HasWater) ~= "function" or not room:HasWater() then return end
    -- Keep the native damage boundary per target, including immunity,
    -- changes to the next target mid-strike, independent callbacks and credit.
    local shock, ref = amount * 0.1, nil
    for _, entity in ipairs(enemies or Isaac.GetRoomEntities()) do
        local npc = enemies and entity or entity:ToNPC()
        if Lightning.isTarget(npc) then
            ref = ref or EntityRef(source)
            Lightning.hit(npc, shock, source, ref)
        end
    end
end

function Lightning.strike(target, amount, source, enemies)
    if target then Lightning.hit(target, amount, source) end
    Lightning.discharge(amount, source, enemies)
end

return Lightning
