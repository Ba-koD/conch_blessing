-- RNG probe: measures the expected value of every random mechanic in the mod by
-- sampling the shipped functions, not copies of them.
--
-- Console:  cb test rng            run every probe with 100000 samples
--           cb test rng 500000     custom sample count
--           cb test rng luck 20    run the luck-dependent probes at Luck 20
--
-- Deterministic probes (proc chances) are evaluated, not sampled, because they are
-- pure functions of Luck and MaxFireDelay. Distribution probes are sampled.
--
-- Dev tooling, dispatched only through cb test by item_probe.lua.

local probe = {}

local DEFAULT_SAMPLES = 100000

local function out(line)
    Isaac.ConsoleOutput(tostring(line) .. "\n")
    Isaac.DebugString("[RNG] " .. tostring(line))
end

local function header(title)
    out("")
    out("== " .. title .. " ==")
end

---Run fn with per-call debug logging suppressed and restore the setting afterwards.
---The shipped roll functions log a line every call; at sampling volume that is
---hundreds of thousands of log lines per run, so sampling must not leave it on.
local function quietly(fn)
    local cfg = ConchBlessing.Config
    local previous = cfg and cfg.debugMode
    if cfg then cfg.debugMode = false end
    local ok, a, b, c = pcall(fn)
    if cfg then cfg.debugMode = previous end
    if not ok then error(a, 0) end
    return a, b, c
end

---Sample a nullary function returning a number.
local function sampleNumbers(fn, samples)
    return quietly(function()
        local sum, min, max = 0, math.huge, -math.huge
        for _ = 1, samples do
            local v = fn()
            sum = sum + v
            if v < min then min = v end
            if v > max then max = v end
        end
        return sum / samples, min, max
    end)
end

---Sample a nullary function returning a key, and tally how often each key comes up.
local function sampleBuckets(fn, samples)
    return quietly(function()
        local counts = {}
        for _ = 1, samples do
            local k = fn()
            counts[k] = (counts[k] or 0) + 1
        end
        return counts
    end)
end

-- ---------------------------------------------------------------- stat rollers
-- Uniform over [min, max) truncated to 2 decimals, so the exact mean is
-- (min + max - 0.01) / 2 rather than the midpoint.
local ROLLERS = {
    { label = "Oral Steroids",       module = "oralsteroids",       cfg = "STATS",
      lo = "MIN_MULTIPLIER", hi = "MAX_MULTIPLIER", factor = "MIN_TOTAL_MULTIPLIER_FACTOR" },
    { label = "Power Training",      module = "powertraining",      cfg = "data",
      lo = "minMultiplier",  hi = "maxMultiplier",  factor = "minTotalMultiplierFactor" },
    { label = "Injectable Steroids", module = "injectablsteroids",  cfg = "data",
      lo = "minMultiplier",  hi = "maxMultiplier",  factor = "minTotalMultiplierFactor" },
}

function probe.statRolls(samples)
    header("Per-roll stat multiplier")
    for _, r in ipairs(ROLLERS) do
        local mod = ConchBlessing[r.module]
        if not (mod and mod.rollStat) then
            out(string.format("%-20s SKIPPED (module not loaded)", r.label))
        else
            local cfg = mod[r.cfg]
            local lo, hi = cfg[r.lo], cfg[r.hi]
            local expected = (lo + hi - 0.01) / 2
            local mean, min, max = sampleNumbers(mod.rollStat, samples)
            out(string.format("%-20s [%.2f, %.2f)  E=%.4f  measured=%.4f  min=%.2f max=%.2f",
                r.label, lo, hi, expected, mean, min, max))
        end
    end
end

function probe.stacking(samples)
    header("Stacking (applied path: total = 1 + sum(roll - 1))")
    -- StatsAPI's SetItemAdditiveMultiplier accumulates `value - 1` and applies
    -- `1 + cumulative`, so stacking is additive. The `total = total * roll` product
    -- inside each item file only reaches a debug log and is not modelled here.
    local perDepth = math.max(1000, math.floor(samples / 10))
    for _, r in ipairs(ROLLERS) do
        local mod = ConchBlessing[r.module]
        if mod and mod.rollStat then
            local cfg = mod[r.cfg]
            local perRoll = (cfg[r.lo] + cfg[r.hi] - 0.01) / 2
            local floorValue = (cfg[r.lo] or 0) * (cfg[r.factor] or 0)
            out(string.format("%-20s applied floor = %.2f x %.2f = %.3f",
                r.label, cfg[r.lo], cfg[r.factor] or 0, floorValue))
            for _, n in ipairs({ 1, 2, 3, 5 }) do
                local sum, losses, floored = quietly(function()
                    local s, l, f = 0, 0, 0
                    for _ = 1, perDepth do
                        local total = 1.0
                        for _ = 1, n do total = total + (mod.rollStat() - 1.0) end
                        if total < floorValue then total = floorValue f = f + 1 end
                        s = s + total
                        if total < 1.0 then l = l + 1 end
                    end
                    return s, l, f
                end)
                out(string.format("%-20s x%d  E=%.3f  measured=%.3f  P(<1)=%.1f%%  P(at floor)=%.1f%%",
                    r.label, n, 1 + n * (perRoll - 1), sum / perDepth,
                    losses / perDepth * 100, floored / perDepth * 100))
            end
        end
    end
end

-- --------------------------------------------------------------- proc chances
function probe.voidDagger()
    header("Void Dagger proc chance (deterministic in MaxFireDelay and Luck)")
    local t = ConchBlessing.voiddagger and ConchBlessing.voiddagger._test
    if not t then out("SKIPPED (module not loaded)") return end
    local player = Isaac.GetPlayer(0)
    out(string.format("live player: MaxFireDelay=%.2f Luck=%.2f", player.MaxFireDelay, player.Luck))
    for _, delay in ipairs({ 0, 1, 2, 5, 10, 15 }) do
        local s = t.getShotsPerSecond({ MaxFireDelay = delay })
        local base = t.computeProcChanceFromS(s)
        local line = string.format("  MaxFireDelay %-3d S=%5.2f base=%5.1f%%", delay, s, base * 100)
        for _, luck in ipairs({ 0, 5, 10, 20 }) do
            local final = t.applyLuckBonus(base, luck)
            line = line .. string.format("  L%d=%.1f%%", luck, final * 100)
        end
        out(line)
    end
end

function probe.flatChances(luck)
    header("Flat luck-scaled chances at Luck " .. tostring(luck))
    local fake = { Luck = luck }
    local function hook(moduleName, fnName)
        local mod = ConchBlessing[moduleName]
        local t = mod and mod._test
        return t and t[fnName] or nil
    end
    local rows = {
        { "SOFLAM target",     hook("soflam", "getProcChance") },
        { "Ice Breath freeze", hook("icebreath", "getFreezeChance") },
        { "Fire Breath burn",  hook("firebreath", "getBurnChance") },
        { "Live Eye miss kept", hook("liveeye", "getMissForgiveChance") },
    }
    for _, row in ipairs(rows) do
        if row[2] then
            out(string.format("  %-18s %.1f%%", row[1], row[2](fake) * 100))
        else
            out(string.format("  %-18s SKIPPED (module not loaded)", row[1]))
        end
    end
end

-- ------------------------------------------------------------------ time money
local COIN_NAMES = { [1] = "penny", [2] = "nickel", [3] = "dime", [5] = "lucky", [7] = "golden" }
local COIN_VALUE = { [1] = 1, [2] = 5, [3] = 10, [5] = 1, [7] = 1 }

function probe.timeMoney(samples, luck)
    header("Time = Money coin replacement at Luck " .. tostring(luck))
    local t = ConchBlessing.timemoney and ConchBlessing.timemoney._test
    if not t then out("SKIPPED (module not loaded)") return end
    -- The rolls are a sequential if/elseif, so each tier is conditional on the
    -- earlier ones failing; the flat EID percentages are the inputs, not the results.
    local rng = RNG()
    local seed = Random()
    if seed == 0 then seed = 1 end
    rng:SetSeed(seed, 35)
    local fake = { Luck = luck }
    local counts = sampleBuckets(function() return t.chooseCoinSubtype(fake, rng) end, samples)
    local ev = 0
    for sub, n in pairs(counts) do
        local share = n / samples
        ev = ev + share * (COIN_VALUE[sub] or 1)
        out(string.format("  %-8s %6.3f%%", COIN_NAMES[sub] or ("sub" .. sub), share * 100))
    end
    out(string.format("  E[coin value] = %.4f", ev))
end

-- ---------------------------------------------------------------------- A minus
function probe.aMinus(samples)
    header("A- stat split (sum is fixed at totalMultSum, share is random)")
    local t = ConchBlessing.aminus and ConchBlessing.aminus._test
    if not t then out("SKIPPED (module not loaded)") return end
    local cfg = ConchBlessing.aminus.data.config
    local stats = cfg.stats or {}
    local expected = cfg.minPerStat + (cfg.totalMultSum - cfg.minPerStat * #stats) / #stats
    -- computeRandomSplit reseeds from the run seed and the player, so repeated calls
    -- return the same split by design. Report that split and the closed-form mean.
    local split = quietly(function() return t.computeRandomSplit(Isaac.GetPlayer(0)) end)
    local sum = 0
    for _, name in ipairs(stats) do
        sum = sum + (split[name] or 0)
        out(string.format("  %-8s this run = %.4f", name, split[name] or 0))
    end
    out(string.format("  sum = %.4f (config totalMultSum = %.2f)", sum, cfg.totalMultSum))
    out(string.format("  E per stat = %.4f = %.2f + (%.2f - %d*%.2f)/%d",
        expected, cfg.minPerStat, cfg.totalMultSum, #stats, cfg.minPerStat, #stats))
end

-- ------------------------------------------------------------- angel's crown
function probe.angelsCrown(samples)
    header("Angel's Crown blessed Treasure Room (one roll per converted room)")
    local t = ConchBlessing.angelscrown and ConchBlessing.angelscrown._test
    if not t then out("SKIPPED (module not loaded)") return end

    local rng = RNG()
    local seed = Random()
    if seed == 0 then seed = 1 end
    rng:SetSeed(seed, 35)

    -- goldenCount / hasMomsBox come from TrinketUtils.getTrinketCounts in the live
    -- path; here they are the two inputs the chance is a pure function of.
    local cases = {
        { "plain",            0, false },
        { "Mom's Box",        0, true },
        { "golden",           1, false },
        { "golden + Mom's",   1, true },
    }
    for _, case in ipairs(cases) do
        local label, golden, box = case[1], case[2], case[3]
        local chance = t.getBlessedChance(golden, box)
        local hits = quietly(function()
            local n = 0
            for _ = 1, samples do
                if t.rollBlessed(rng, golden, box) then n = n + 1 end
            end
            return n
        end)
        out(string.format("  %-16s configured=%5.1f%%  measured=%6.3f%%",
            label, chance * 100, hits / samples * 100))
    end
end

-- -------------------------------------------------------------------- kronos
function probe.kronos(samples)
    header("Kronos projectile block and blue fly / spider spawns")
    local t = ConchBlessing.kronos and ConchBlessing.kronos._test
    if not t then out("SKIPPED (module not loaded)") return end

    local rng = RNG()
    local seed = Random()
    if seed == 0 then seed = 1 end
    rng:SetSeed(seed, 35)

    local function measure(chance)
        return quietly(function()
            local hits = 0
            for _ = 1, samples do
                if rng:RandomFloat() < chance then hits = hits + 1 end
            end
            return hits / samples
        end)
    end

    local everyOnce, sum = {}, 0
    for familiarId, perCopy in pairs(t.PROJECTILE_BLOCK_PERCENT) do
        everyOnce[familiarId] = 1
        sum = sum + perCopy
    end
    local cases = {
        { "one 1% familiar", { [CollectibleType.COLLECTIBLE_HALO_OF_FLIES] = 1 } },
        { "Sworn Protector + Psy Fly", { [CollectibleType.COLLECTIBLE_SWORN_PROTECTOR] = 1, [CollectibleType.COLLECTIBLE_PSY_FLY] = 1 } },
        { "every listed familiar once", everyOnce },
    }
    out(string.format("  block table sums to %g%% with one copy of each", sum))
    for _, case in ipairs(cases) do
        local chance = t.getProjectileBlockChance(case[2])
        out(string.format("  block %-28s configured=%6.2f%%  measured=%7.3f%%",
            case[1], chance * 100, measure(chance) * 100))
    end
    for stacks = 1, 3 do
        local chance = t.getSpawnChance(stacks)
        out(string.format("  spawn %d stack(s)  configured=%6.2f%%  measured=%7.3f%%",
            stacks, chance * 100, measure(chance) * 100))
    end

    if not t.getStackedChance then return end
    for familiarId, perCopy in pairs(t.PROC_CHANCE_PERCENT) do
        local chance = t.getStackedChance(perCopy, 1)
        out(string.format("  proc  familiar %-4d 1 copy  configured=%6.2f%%  measured=%7.3f%%",
            familiarId, chance * 100, measure(chance) * 100))
    end
    for familiarId, interval in pairs(t.CLEAR_REWARD_INTERVAL) do
        out(string.format("  clear familiar %-4d one drop every %d rooms per copy", familiarId, interval))
    end

    local randomInt = function(n) return rng:RandomInt(n) end
    local copies, pick = 6, 3
    local counts = quietly(function()
        local c = {}
        for i = 1, copies do c[i] = 0 end
        local list = {}
        for i = 1, copies do list[i] = i end
        for _ = 1, samples // 4 do
            for _, idx in ipairs(t.pickRandomCopies(list, pick, randomInt)) do
                c[idx] = c[idx] + 1
            end
        end
        return c
    end)
    local lo, hi = math.huge, -math.huge
    for i = 1, copies do
        local rate = counts[i] / (samples // 4)
        lo, hi = math.min(lo, rate), math.max(hi, rate)
    end
    out(string.format("  GB Bug %d of %d copies  expected=%6.2f%% each  measured=%7.3f%%..%7.3f%%",
        pick, copies, pick / copies * 100, lo * 100, hi * 100))

    local pool = t.getFloorPickPool()
    local hits = quietly(function()
        local h = {}
        for _, pickId in ipairs(t.pickFromPool(pool, samples, randomInt)) do
            h[pickId] = (h[pickId] or 0) + 1
        end
        return h
    end)
    lo, hi = math.huge, -math.huge
    for _, id in ipairs(pool) do
        local rate = (hits[id] or 0) / samples
        lo, hi = math.min(lo, rate), math.max(hi, rate)
    end
    out(string.format("  floor pick pool=%d  expected=%6.3f%% each  measured=%7.3f%%..%7.3f%%",
        #pool, 100 / #pool, lo * 100, hi * 100))
end

-- ------------------------------------------------------------------- live eye
function probe.liveEye(samples, luck)
    header("Live Eye miss forgiveness")
    local t = ConchBlessing.liveeye and ConchBlessing.liveeye._test
    if not t then out("SKIPPED (module not loaded)") return end
    local rng = RNG()
    local seed = Random()
    if seed == 0 then seed = 1 end
    rng:SetSeed(seed, 35)
    local cases = { -10, 0, 5, 10, 20 }
    if luck ~= nil then cases[#cases + 1] = luck end
    for _, l in ipairs(cases) do
        local chance = t.getMissForgiveChance({ Luck = l })
        local kept = quietly(function()
            local n = 0
            for _ = 1, samples do
                if rng:RandomFloat() < chance then n = n + 1 end
            end
            return n
        end)
        out(string.format("  Luck %-4s configured=%6.2f%%  measured=%7.3f%%", tostring(l), chance * 100, kept / samples * 100))
    end
end

-- --------------------------------------------------------------- dragon twister
function probe.dragonTwister(samples)
    header("Dragon twister (a strike rises as a twister instead of a bolt)")
    local module = ConchBlessing.dragon
    local t, d = module and module._test, module and module.data
    if not t or not t.rollStrikeKind then out("SKIPPED (module not loaded)") return end
    local rng = RNG()
    local seed = Random()
    if seed == 0 then seed = 1 end
    rng:SetSeed(seed, 35)
    for _, case in ipairs({ { 1, 0 }, { 2, 0 }, { 3, 0 }, { 2, d.twisterLimit - 1 }, { 2, d.twisterLimit } }) do
        local copies, standing = case[1], case[2]
        local rose = quietly(function()
            local n = 0
            for _ = 1, samples do
                if t.rollStrikeKind(rng:RandomFloat(), copies, standing) == "twister" then n = n + 1 end
            end
            return n
        end)
        local configured = (copies >= d.twisterMinCopies and standing < d.twisterLimit) and d.twisterChance or 0
        out(string.format("  copies=%d standing=%d configured=%6.2f%%  measured=%7.3f%%",
            copies, standing, configured * 100, rose / samples * 100))
    end
end

-- --------------------------------------------------------------- dragon accuracy
function probe.dragonAccuracy(samples)
    header("Dragon strike accuracy (a strike catches its enemy, by the holder's luck)")
    local module = ConchBlessing.dragon
    local t = module and module._test
    if not t or not t.rollHit or not t.boltHitChance then out("SKIPPED (module not loaded)") return end
    local rng = RNG()
    local seed = Random()
    if seed == 0 then seed = 1 end
    rng:SetSeed(seed, 35)
    for _, luck in ipairs({ -10, -5, 0, 1, 3, 5, 7, 9, 10, 15 }) do
        local hits = quietly(function()
            local n = 0
            for _ = 1, samples do
                if t.rollHit(rng:RandomFloat(), luck) then n = n + 1 end
            end
            return n
        end)
        out(string.format("  Luck %-4s configured=%6.2f%%  measured=%7.3f%%", tostring(luck),
            t.boltHitChance(luck) * 100, hits / samples * 100))
    end
end

-- --------------------------------------------------------------- conch pearl
function probe.conchPearl(samples)
    header("Conch Pearl (a quality 2 draw becomes one of this mod's items)")
    local module = ConchBlessing.conchpearl
    local t, d = module and module._test, module and module.data
    if not t or not t.converts or not t.chanceFor or not t.classify then out("SKIPPED (module not loaded)") return end
    local rng = RNG()
    local seed = Random()
    if seed == 0 then seed = 1 end
    rng:SetSeed(seed, 35)
    for _, copies in ipairs({ 1, 2, 3, 5, 10, 12 }) do
        local chance = t.chanceFor(copies)
        local converted = quietly(function()
            local n = 0
            for _ = 1, samples do
                if t.converts(rng:RandomFloat(), chance) then n = n + 1 end
            end
            return n
        end)
        out(string.format("  quality 2, %2d copies: configured=%6.2f%%  measured=%7.3f%%", copies,
            math.min(1, d.convertChance * copies) * 100, converted / samples * 100))
    end
    for quality = 0, 4 do
        out(string.format("  quality %d -> %s", quality, t.classify(quality, false, false)))
    end
end

-- --------------------------------------------------------------- tiger
function probe.tiger(samples)
    header("Tiger (a kill by the holder raises a 창귀)")
    local module = ConchBlessing.tiger
    local t, d = module and module._test, module and module.data
    if not t or not t.spawns or not t.chanceFor then out("SKIPPED (module not loaded)") return end
    local rng = RNG()
    local seed = Random()
    if seed == 0 then seed = 1 end
    rng:SetSeed(seed, 35)
    for _, copies in ipairs({ 1, 2, 3, 4 }) do
        local chance = t.chanceFor(copies)
        local raised = quietly(function()
            local n = 0
            for _ = 1, samples do
                if t.spawns(rng:RandomFloat(), chance) then n = n + 1 end
            end
            return n
        end)
        out(string.format("  %d cop%s: configured=%6.2f%%  measured=%7.3f%%", copies, copies == 1 and "y " or "ies",
            math.min(1, d.chancePerCopy * copies) * 100, raised / samples * 100))
    end
end

-- --------------------------------------------------------------- landmine
-- The shipped roll over the mine's own RNG draws: a dud, then the bomb flags.
function probe.landmine(samples)
    header("Landmine (a mine is a dud that goes off as a real bomb; which bomb synergy a mine may carry)")
    local module = ConchBlessing.landmine
    local t, d = module and module._test, module and module.data
    if not t or not t.rolls or not t.slotOf or not d then out("SKIPPED (module not loaded)") return end
    local rng = RNG()
    local seed = Random()
    if seed == 0 then seed = 1 end
    rng:SetSeed(seed, 35)
    local duds, slots = 0, {}
    for i = 1, 10 do slots[i] = 0 end
    for _ = 1, samples do
        if t.rolls(rng:RandomFloat(), d.dudChance) then duds = duds + 1 end
        local slot = t.slotOf(rng:RandomFloat())
        if slot then slots[slot] = slots[slot] + 1 end
    end
    out(string.format("  dud:          configured=%6.2f%%  measured=%7.3f%%", d.dudChance * 100, duds / samples * 100))
    local parts = {}
    for i = 1, 10 do parts[i] = string.format("%.1f", slots[i] / samples * 100) end
    out(string.format("  synergy tenths: configured=%6.2f%% each  measured=%s%%", d.synergyChance * 100,
        table.concat(parts, "/")))
end

-- --------------------------------------------------------------- mjolnir
-- The shipped swing roll over an RNG: lightning per enemy hit (rng_report.py section 22).
function probe.mjolnir(samples, luck)
    header("Mjolnir (each enemy a swing hits: lightning 20% + 4% per luck)")
    local t = ConchBlessing.mjolnir and ConchBlessing.mjolnir._test
    if not t or not t.rolls or not t.boltChance then out("SKIPPED (module not loaded)") return end
    local rng = RNG()
    local seed = Random()
    if seed == 0 then seed = 1 end
    rng:SetSeed(seed, 35)
    local cases = { -5, 0, 5, 10, 20 }
    if luck ~= nil then cases[#cases + 1] = luck end
    for _, l in ipairs(cases) do
        local hits = 0
        for _ = 1, samples do
            if t.rolls(rng:RandomFloat(), l) then hits = hits + 1 end
        end
        out(string.format("  Luck %-4s configured=%6.2f%%  measured=%7.3f%%", tostring(l),
            math.max(0, math.min(1, t.boltChance(l))) * 100, hits / samples * 100))
    end
end

-- --------------------------------------------------------------- giveaway
-- The shipped per-pickup roll over engine seeds: the share of pickups given
-- away with 1-6 copies held (rng_report.py section 17).
function probe.giveaway(samples)
    header("Giveaway (each pickup for sale is given away by its own seed, 20% per copy)")
    local module = ConchBlessing.giveaway
    local t = module and module._test
    if not t or not t.roll or not t.chanceFor then out("SKIPPED (module not loaded)") return end
    local rng = RNG()
    local seed = Random()
    if seed == 0 then seed = 1 end
    rng:SetSeed(seed, 35)
    for copies = 1, 6 do
        local chance, free = t.chanceFor(copies), 0
        for _ = 1, samples do
            if t.roll(rng:Next()) < chance then free = free + 1 end
        end
        out(string.format("  %d cop%s: configured=%6.2f%%  measured=%7.3f%%", copies, copies == 1 and "y  " or "ies",
            chance * 100, free / samples * 100))
    end
end

-- --------------------------------------------------------------- plunder
-- The shipped Satan roll over engine seeds (rng_report.py section 19).
function probe.plunder(samples)
    header("Plunder (Satan instead of the Fallen; a deal taken for free instead of a fight)")
    local module = ConchBlessing.plunder
    if not module or not module.satanRoll then out("SKIPPED (module not loaded)") return end
    local rng = RNG()
    local seed = Random()
    if seed == 0 then seed = 1 end
    rng:SetSeed(seed, 35)
    local hits, free = 0, 0
    for _ = 1, samples do
        local seed = rng:Next()
        if module.satanRoll(seed) < module.data.satanChance then hits = hits + 1 end
        if module.freeRoll and module.freeRoll(seed) < module.data.freeChance then free = free + 1 end
    end
    out(string.format("  Satan: configured=%6.2f%%  measured=%7.3f%%", module.data.satanChance * 100, hits / samples * 100))
    if module.freeRoll then
        out(string.format("  taken for free: configured=%6.2f%%  measured=%7.3f%%", module.data.freeChance * 100,
            free / samples * 100))
    end
end

-- --------------------------------------------------------------- patch notes
-- The shipped floor roll over engine seeds: each kind's share, a stat's chance
-- to go up and each stat's chance to be picked (rng_report.py section 18).
function probe.patchNotes(samples)
    header("Patch Notes (each floor: a special patch by its chance, else two stats each up or down)")
    local module = ConchBlessing.patchNotes
    local t = module and module._test
    if not t or not t.roll or not t.kindOf or not t.pickStats then out("SKIPPED (module not loaded)") return end
    local rng = RNG()
    local seed = Random()
    if seed == 0 then seed = 1 end
    rng:SetSeed(seed, 35)
    local counts, ups, picks, hits = {}, 0, 0, {}
    for _ = 1, samples do
        local s = rng:Next()
        local kind = t.kindOf(t.roll(s, 0))
        counts[kind] = (counts[kind] or 0) + 1
        for _, pick in ipairs(t.pickStats(s, module.data.picks, 1)) do
            picks = picks + 1
            if pick.dir > 0 then ups = ups + 1 end
            hits[pick.stat] = (hits[pick.stat] or 0) + 1
        end
    end
    local ordinary = 1
    for _, special in ipairs(module.data.specials) do
        ordinary = ordinary - special.chance
        out(string.format("  %-13s configured=%6.2f%%  measured=%7.3f%%", special.key, special.chance * 100,
            (counts[special.key] or 0) / samples * 100))
    end
    out(string.format("  %-13s configured=%6.2f%%  measured=%7.3f%%", "patch", ordinary * 100,
        (counts.patch or 0) / samples * 100))
    out(string.format("  stat up: configured= 50.00%%  measured=%7.3f%%", ups / math.max(1, picks) * 100))
    local parts = {}
    for _, stat in ipairs(module.STATS) do
        parts[#parts + 1] = string.format("%s %.2f%%", stat, (hits[stat] or 0) / samples * 100)
    end
    out("  each stat picked (configured 33.33%): " .. table.concat(parts, ", "))
end

-- --------------------------------------------------------------- job's blessing
-- The shipped sword roll over engine rolls (rng_report.py section 20).
function probe.jobsBlessing(samples)
    header("Job's Blessing (every 4 updates once hit: 0.01%, then the R Key)")
    local module = ConchBlessing.jobsblessing
    local falls = module and module._test and module._test.swordFalls
    if not falls then out("SKIPPED (module not loaded)") return end
    local rng = RNG()
    local seed = Random()
    if seed == 0 then seed = 1 end
    rng:SetSeed(seed, 35)
    local fell = 0
    for _ = 1, samples do
        if falls(rng:RandomFloat()) then fell = fell + 1 end
    end
    out(string.format("  each roll: configured=%6.3f%%  measured=%7.3f%%", module.data.swordChance * 100, fell / samples * 100))
end

-- --------------------------------------------------------------- underdog
-- The shipped weighted draw over a stand-in pool whose quality 0-1 share is p:
-- item 1 is quality 0, item 2 quality 3.
function probe.underdog(samples)
    header("Underdog (an item pool draw weighs quality 0-4 by 5-1, to the power of the copies)")
    local module = ConchBlessing.underdog
    local t, pool = module and module._test, module and module.pool
    if not t or not t.choose or not t.keepChance or not pool then out("SKIPPED (module not loaded)") return end
    local rng = RNG()
    local seed = Random()
    if seed == 0 then seed = 1 end
    rng:SetSeed(seed, 35)
    -- the vanilla pools' quality shares, as in rng_report.py section 15
    local profiles = {
        { "treasure", { 0.147, 0.359, 0.276, 0.186, 0.034 } },
        { "angel", { 0.0, 0.272, 0.203, 0.423, 0.102 } },
        { "planetarium", { 0.091, 0.0, 0.455, 0.455, 0.0 } },
    }
    local function quality(id) return id end
    local function roll() return rng:RandomFloat() end
    local function shares(values)
        local parts = {}
        for i = 1, 5 do parts[i] = string.format("%.1f", values[i] * 100) end
        return table.concat(parts, "/")
    end
    for _, profile in ipairs(profiles) do
        local name, c = profile[1], profile[2]
        local function draw()
            local x, total = rng:RandomFloat(), 0
            for q = 1, 5 do
                total = total + c[q]
                if x < total then return q - 1 end
            end
            return 4
        end
        for copies = 1, 4 do
            local limit = pool.peeksPerCopy * copies
            local keep, a = {}, 0
            for q = 1, 5 do keep[q] = t.keepChance(q - 1, copies); a = a + c[q] * keep[q] end
            local expected = {}
            for q = 1, 5 do
                expected[q] = (c[q] * keep[q] / a) * (1 - (1 - a) ^ limit) + (1 - a) ^ (limit - 1) * c[q] * (1 - keep[q])
            end
            local counts = quietly(function()
                local found = { 0, 0, 0, 0, 0 }
                for _ = 1, samples do
                    local id = t.choose(draw, quality, roll, copies, limit)
                    found[id + 1] = found[id + 1] + 1
                end
                return found
            end)
            for q = 1, 5 do counts[q] = counts[q] / samples end
            out(string.format("  %-11s x%d: configured=%s%%  measured=%s%%", name, copies, shares(expected), shares(counts)))
        end
    end
end

-- --------------------------------------------------------------- death spiral
function probe.injectableDeath()
    header("Injectable Steroids instant death (cumulative over one floor)")
    local module = ConchBlessing.injectablsteroids
    local d = module and module.data
    local roll = module and module._test and module._test.rollInstantDeath
    if not d or not roll then out("SKIPPED (module/real death-roll helper not loaded)") return end
    out(string.format("  base=%.2f%% increment=%.2f%%/use current=%.2f%%",
        d.baseInstantDeathPercent, d.instantDeathPercentIncrement, d.currentInstantDeathPercent))
    -- Deterministic quantiles exercise the shipped predicate without spending
    -- the player's RNG stream, changing risk, or triggering the death callback.
    for _, pct in ipairs({0, 1, 1.25, 3.75, 4, 99.75, 100}) do
        local index, count, samples = 0, 0, 10000
        local rng = { RandomFloat = function() return (index + 0.5) / samples end }
        for i = 0, samples - 1 do
            index = i
            if roll(pct, rng) then count = count + 1 end
        end
        local expected = math.floor(pct * samples / 100 + 0.5)
        out(string.format("  %s death predicate %.2f%%: actual=%d/%d expected=%d/%d",
            count == expected and "PASS" or "FAIL", pct, count, samples, expected, samples))
    end
    local edge = 3.75 / 100
    local atBoundary = roll(3.75, {RandomFloat=function() return edge end})
    local belowBoundary = roll(3.75, {RandomFloat=function() return edge - 0.000001 end})
    out(string.format("  %s death predicate exact boundary: below=%s at=%s (expected true/false)",
        belowBoundary and not atBoundary and "PASS" or "FAIL", tostring(belowBoundary), tostring(atBoundary)))
    local survive, expectedUses = 1.0, 0.0
    for use = 1, 200 do
        local pct = math.min(100, d.baseInstantDeathPercent + d.instantDeathPercentIncrement * (use - 1))
        local effective = pct / 100
        expectedUses = expectedUses + survive
        if use <= 10 then
            out(string.format("  use %-3d raw %5.2f%% -> %5.2f%%  cumulative dead = %.2f%%",
                use, pct, pct, (1 - survive * (1 - effective)) * 100))
        end
        survive = survive * (1 - effective)
        if survive <= 0 then
            out(string.format("  death is certain on use %d", use))
            break
        end
    end
    out(string.format("  E[uses per floor before dying] = %.2f (ignoring room-clear decay)", expectedUses))
end

-- ------------------------------------------------------------------- command
function probe.run(params)
    local args = {}
    for word in string.gmatch(tostring(params or ""), "%S+") do
        args[#args + 1] = word
    end

    local samples = DEFAULT_SAMPLES
    local luck = Isaac.GetPlayer(0).Luck
    local samplesSeen, luckSeen = false, false
    local function invalid()
        out("Usage: cb test rng [positive integer samples] [luck finite-number]")
    end
    local i = 1
    while i <= #args do
        if string.lower(args[i]) == "luck" then
            local value=tonumber(args[i+1])
            if luckSeen or not value or not (value>-math.huge and value<math.huge) then invalid(); return end
            luck, luckSeen = value, true
            i = i + 2
        else
            local value=tonumber(args[i])
            if samplesSeen or not value or not (value>0 and value<math.huge and value==math.floor(value)) then invalid(); return end
            samples, samplesSeen = value, true
            i = i + 1
        end
    end

    out(string.format("cb test rng: %d samples, Luck %s", samples, tostring(luck)))
    probe.statRolls(samples)
    probe.stacking(samples)
    probe.voidDagger()
    probe.flatChances(luck)
    probe.timeMoney(samples, luck)
    probe.aMinus(samples)
    probe.angelsCrown(samples)
    probe.kronos(samples)
    probe.liveEye(samples, luck)
    probe.dragonTwister(samples)
    probe.dragonAccuracy(samples)
    probe.conchPearl(samples)
    probe.tiger(samples)
    probe.underdog(samples)
    probe.landmine(samples)
    probe.giveaway(samples)
    probe.patchNotes(samples)
    probe.plunder(samples)
    probe.jobsBlessing(samples)
    probe.mjolnir(samples, luck)
    probe.injectableDeath()
    out("")
    out("cb test rng: done")
end

ConchBlessing.rngProbe = probe
return probe
