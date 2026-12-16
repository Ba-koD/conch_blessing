local require = ConchBlessingRequire or require -- reloadable loader, see main.lua
-- cb test astro_star: a measurement (run by name), not a check of this mod.
-- A player reported lag when holding a Star of Bethlehem with Astrobirth on.
-- Astrobirth's Astro Star of Bethlehem (astro-star-of-bethlehem.lua) registers
-- an MC_FAMILIAR_UPDATE handler with no variant filter that calls
-- EvaluateItems for every player on every update of every familiar while
-- anyone holds the Astro star. This bench measures, in one fresh run:
--   * how many damage cache evaluations happen per update and which Lua
--     handler asked for them (every mod's callbacks are timed and attributed);
--   * what one EvaluateItems(CACHE_DAMAGE) costs, and each mod's share of it;
--   * the frame headroom (as cb test landmine headroom does) with familiars
--     only, with the vanilla star, with the Astro star, with the Astro handler
--     muted, with Smart Meat & Bandage muted, and with twice the familiars;
--   * the same with this mod's Kronos absorbing the star.
-- Muting swaps a callback entry's Function for a no-op for one window and puts
-- the original back; other mods' files are never touched.
local TestBench = require("scripts.dev.test_bench")

local WINDOW = 150      -- updates per profiled window (five seconds)
local TOP = 10          -- handlers listed per window
local EVAL_SAMPLES = 400
local HEADROOM = { settle = 10, window = 90, late = 34.0, top = 32, steps = 8 }
local FAMILIARS = {
    CollectibleType.COLLECTIBLE_BROTHER_BOBBY, CollectibleType.COLLECTIBLE_SISTER_MAGGY,
    CollectibleType.COLLECTIBLE_LITTLE_STEVEN, CollectibleType.COLLECTIBLE_HARLEQUIN_BABY,
    CollectibleType.COLLECTIBLE_ROTTEN_BABY, CollectibleType.COLLECTIBLE_LIL_BRIMSTONE,
    CollectibleType.COLLECTIBLE_ROBO_BABY, CollectibleType.COLLECTIBLE_DEMON_BABY,
}
local ASTRO_NAME, SMB_NAME = "AstroItems", "Smart Meat & Bandage +"

local function astroStar()
    local id = Isaac.GetItemIdByName("Astro Star of Bethlehem")
    return id and id > 0 and id or nil
end

local function clock()
    if type(os) == "table" and type(os.clock) == "function" then return os.clock() end
    return Isaac.GetTime() / 1000
end

local function modName(mod)
    if mod == ConchBlessing or mod == ConchBlessing.originalMod then return "Conch's Blessing" end
    return tostring(type(mod) == "table" and mod.Name or mod)
end

local function where(fn)
    if type(debug) ~= "table" or type(debug.getinfo) ~= "function" then return nil end
    local ok, info = pcall(debug.getinfo, fn, "S")
    if not ok or not info or not info.short_src then return nil end
    local src = tostring(info.short_src):gsub("\\", "/")
    return (src:match("([^/]+/[^/]+)$") or src) .. ":" .. tostring(info.linedefined)
end

local function callbackIds()
    local list = {}
    for name, id in pairs(ModCallbacks) do
        if type(id) == "number" then list[#list + 1] = { name = name:gsub("^MC_", ""), id = id } end
    end
    return list
end

local function familiarCount()
    local n = 0
    for _, e in ipairs(Isaac.GetRoomEntities()) do
        if e.Type == EntityType.ENTITY_FAMILIAR then n = n + 1 end
    end
    return n
end

-- Our own hooks, never wrapped or muted.
local spinLoops, spinSink = 0, 0
local function spin(loops)
    local x = spinSink
    for i = 1, loops do x = x + i % 7 end
    spinSink = x
end
local function spinRender()
    if spinLoops > 0 then spin(spinLoops) end
end

-- Every-mod wrapper: inclusive and exclusive time per handler, and who asked
-- for each damage cache evaluation (the innermost Lua handler running).
local W = { active = false }
local function evalCounter(_, _, flag)
    if not W.active or flag ~= CacheFlag.CACHE_DAMAGE then return end
    local frame = W.frames[#W.frames]
    local by = frame and frame.label or "engine (no Lua handler running)"
    W.evalBy[by] = (W.evalBy[by] or 0) + 1
    W.evals = W.evals + 1
end
local OURS = { [spinRender] = true, [evalCounter] = true }

function W.stop()
    for _, row in ipairs(W.list or {}) do row.entry.Function = row.original end
    W.list, W.active = nil, false
end

function W.start()
    W.stop()
    W.list, W.totals, W.frames, W.evalBy, W.evals, W.entries = {}, {}, {}, {}, 0, {}
    for _, cb in ipairs(callbackIds()) do
        for index, entry in ipairs(Isaac.GetCallbacks(cb.id, false) or {}) do
            local original = entry.Function
            if type(original) == "function" and not OURS[original] then
                local label = modName(entry.Mod) .. " | " .. cb.name .. " | " .. (where(original) or ("#" .. index))
                local row = W.totals[label]
                if not row then
                    row = { incl = 0, excl = 0, calls = 0, mod = modName(entry.Mod), callback = cb.name }
                    W.totals[label] = row
                end
                W.entries[label] = entry
                local frames = W.frames
                entry.Function = function(...)
                    local frame = { label = label, child = 0 }
                    frames[#frames + 1] = frame
                    local t0 = clock()
                    local results = table.pack(pcall(original, ...))
                    local dt = clock() - t0
                    frames[#frames] = nil
                    local parent = frames[#frames]
                    if parent then parent.child = parent.child + dt end
                    row.incl, row.excl, row.calls = row.incl + dt, row.excl + dt - frame.child, row.calls + 1
                    if not results[1] then error(results[2], 0) end
                    return table.unpack(results, 2, results.n)
                end
                W.list[#W.list + 1] = { entry = entry, original = original }
            end
        end
    end
    W.active = true
    return #W.list
end

-- Mutes the callback entries a predicate picks until unmute().
local muted = {}
local function noop() end
local function mute(pick)
    local n = 0
    for _, cb in ipairs(callbackIds()) do
        for _, entry in ipairs(Isaac.GetCallbacks(cb.id, false) or {}) do
            if type(entry.Function) == "function" and not OURS[entry.Function] and pick(entry, cb.name) then
                muted[#muted + 1] = { entry = entry, original = entry.Function }
                entry.Function = noop
                n = n + 1
            end
        end
    end
    return n
end
local function unmute()
    for i = #muted, 1, -1 do muted[i].entry.Function = muted[i].original end
    muted = {}
end

local function stopAll()
    W.stop()
    unmute()
    spinLoops = 0
end

-- Registered on the raw mod so the engine's entry holds these very functions.
ConchBlessing.originalMod:AddCallback(ModCallbacks.MC_POST_RENDER, spinRender)
ConchBlessing.originalMod:AddPriorityCallback(ModCallbacks.MC_EVALUATE_CACHE,
    CallbackPriority and CallbackPriority.IMPORTANT or -200, evalCounter)

local function evalCost(player, n)
    local t0 = Isaac.GetTime()
    for _ = 1, n do
        player:AddCacheFlags(CacheFlag.CACHE_DAMAGE)
        player:EvaluateItems()
    end
    return (Isaac.GetTime() - t0) / n
end

-- One profiled window: every mod's handlers wrapped for WINDOW updates.
local function window(plan, label)
    plan.act(function(_, ctx)
        ctx.wrapped = W.start()
        ctx.updates = 0
    end)
    plan.waitUntil(function(_, ctx)
        ctx.updates = ctx.updates + 1
        return ctx.updates >= WINDOW, ctx.updates .. " updates"
    end, WINDOW + 5, label .. " (profiled)")
    plan.act(function(_, ctx)
        W.active = false
        local rows, mods = {}, {}
        for name, row in pairs(W.totals) do
            if row.calls > 0 then
                rows[#rows + 1] = { label = name, incl = row.incl, excl = row.excl, calls = row.calls }
                mods[row.mod] = (mods[row.mod] or 0) + row.excl
            end
        end
        table.sort(rows, function(a, b) return a.incl > b.incl end)
        local modRows = {}
        for name, ms in pairs(mods) do modRows[#modRows + 1] = { name = name, s = ms } end
        table.sort(modRows, function(a, b) return a.s > b.s end)
        local evalRows = {}
        for by, n in pairs(W.evalBy) do evalRows[#evalRows + 1] = { by = by, n = n } end
        table.sort(evalRows, function(a, b) return a.n > b.n end)
        ctx.report = { rows = rows, mods = modRows, evals = W.evals, evalBy = evalRows, entries = W.entries }
        W.stop()
    end)
    plan.note(label .. " / summary", function(_, ctx)
        local r = ctx.report
        local total = 0
        for _, m in ipairs(r.mods) do total = total + m.s end
        return string.format("%d familiars in the room; %.2f damage cache evaluations per update; Lua handlers of every"
            .. " mod %.3f ms per update (%d handlers wrapped)", familiarCount(), r.evals / ctx.updates,
            total * 1000 / ctx.updates, ctx.wrapped or 0)
    end)
    plan.note(label .. " / per mod (exclusive)", function(_, ctx)
        local parts = {}
        for i = 1, math.min(8, #ctx.report.mods) do
            local m = ctx.report.mods[i]
            parts[#parts + 1] = string.format("%s %.3f", m.name, m.s * 1000 / ctx.updates)
        end
        return "ms per update: " .. table.concat(parts, "; ")
    end)
    plan.note(label .. " / evaluations asked by", function(_, ctx)
        local parts = {}
        for i = 1, math.min(5, #ctx.report.evalBy) do
            local e = ctx.report.evalBy[i]
            parts[#parts + 1] = string.format("%.2f/update by %s", e.n / ctx.updates, e.by)
        end
        return #parts > 0 and table.concat(parts, "; ") or "none"
    end)
    for i = 1, TOP do
        plan.note(label .. " / #" .. i, function(_, ctx)
            local row = ctx.report.rows[i]
            if not row then return "-" end
            return string.format("incl %.3f ms/update, excl %.3f, %d calls (%.1f us/call incl): %s",
                row.incl * 1000 / ctx.updates, row.excl * 1000 / ctx.updates, row.calls,
                row.incl * 1e6 / row.calls, row.label)
        end)
    end
end

-- Frame headroom (cb test landmine headroom's method): the largest busy load a
-- render frame can take while updates stay on time.
local function headroomWindow(state, now)
    local w = state.window
    if not w then
        state.window = { from = nil, count = -HEADROOM.settle }
        return false
    end
    w.count = w.count + 1
    if w.count == 0 then w.from = now end
    if w.count < HEADROOM.window then return false end
    state.window = nil
    return true, (now - w.from) / HEADROOM.window
end

local function headroom(plan, label)
    plan.act(function(_, ctx)
        ctx.search = { lo = 0, hi = HEADROOM.top, step = 0, load = 0, base = true, log = {} }
        spinLoops = 0
    end)
    plan.waitUntil(function(_, ctx)
        local s = ctx.search
        local done, interval = headroomWindow(s, Isaac.GetTime())
        if not done then return false, string.format("load %.2f ms, step %d", s.load, s.step) end
        s.log[#s.log + 1] = string.format("%.2f->%.1f", s.load, interval)
        local onTime = interval <= HEADROOM.late
        if s.base then
            s.base, s.baseInterval, s.baseOnTime = false, interval, onTime
            if not onTime then spinLoops = 0; return true end
        else
            if onTime then s.lo = s.load else s.hi = s.load end
            s.step = s.step + 1
            if s.step >= HEADROOM.steps then spinLoops = 0; return true end
        end
        s.load = (s.lo + s.hi) / 2
        spinLoops = math.floor(s.load * ctx.loopsPerMs + 0.5)
        return false, string.format("load %.2f ms", s.load)
    end, (HEADROOM.window + HEADROOM.settle + 5) * (HEADROOM.steps + 2), label .. " (headroom)")
    plan.act(function(_, ctx)
        spinLoops = 0
        local s = ctx.search
        ctx.headroom = ctx.headroom or {}
        ctx.headroom[label] = s.baseOnTime and s.lo or 0
        ctx.last = { headroom = ctx.headroom[label], base = s.baseInterval, onTime = s.baseOnTime,
            log = table.concat(s.log, " ") }
    end)
    plan.note(label .. " / headroom", function(_, ctx)
        local l, zero = ctx.last, ctx.headroom["A familiars only"]
        local cost = zero and l.onTime and string.format("; %.2f ms more of each frame than A", zero - l.headroom) or ""
        return string.format("%s, %.1f ms/update with no load; headroom %.2f ms of work per frame%s [load->interval: %s]",
            l.onTime and "on time" or "LATE", l.base, l.headroom, cost, l.log)
    end)
end

local function arm(plan, label, prepare, finish)
    plan.section("astro_star / " .. label)
    if prepare then plan.act(prepare) end
    plan.wait(30)
    window(plan, label)
    headroom(plan, label)
    if finish then plan.act(finish) end
end

local function build(plan)
    plan.require("Astrobirth's Astro Star of Bethlehem loaded", function()
        local id = astroStar()
        return id ~= nil, id and ("item " .. id) or "Isaac.GetItemIdByName(\"Astro Star of Bethlehem\") found nothing"
    end)
    plan.require("Isaac.GetCallbacks and wall clock available", function()
        return type(Isaac.GetCallbacks) == "function" and type(Isaac.GetTime) == "function", "missing"
    end)
    plan.act(function(player, ctx)
        for _, id in ipairs(FAMILIARS) do player:AddCollectible(id, 0, false) end
        local loops, t0 = 200000, Isaac.GetTime()
        while true do
            local start = Isaac.GetTime()
            spin(loops)
            local took = Isaac.GetTime() - start
            if took >= 300 then ctx.loopsPerMs = loops / took; break end
            loops = loops * 2
            if Isaac.GetTime() - t0 > 5000 then error("calibration took too long") end
        end
    end)
    plan.note("setup", function(_, ctx)
        local mods = {}
        for _, entry in ipairs(Isaac.GetCallbacks(ModCallbacks.MC_FAMILIAR_UPDATE, false) or {}) do
            local name = modName(entry.Mod)
            mods[name] = (mods[name] or 0) + 1
        end
        local parts = {}
        for name, n in pairs(mods) do parts[#parts + 1] = name .. "=" .. n end
        table.sort(parts)
        return string.format("%.0f busy loops per ms; debug.getinfo %s; FAMILIAR_UPDATE handlers: %s", ctx.loopsPerMs,
            type(debug) == "table" and "available" or "unavailable", table.concat(parts, ", "))
    end)

    arm(plan, "A familiars only")
    arm(plan, "B vanilla Star of Bethlehem", function(player)
        player:AddCollectible(CollectibleType.COLLECTIBLE_STAR_OF_BETHLEHEM, 0, false)
    end)
    arm(plan, "C Astro Star of Bethlehem", function(player)
        player:RemoveCollectible(CollectibleType.COLLECTIBLE_STAR_OF_BETHLEHEM)
        player:AddCollectible(astroStar(), 0, false)
    end)

    -- Which Astro handler asked for the evaluations in C, and what one costs.
    plan.act(function(_, ctx)
        for _, e in ipairs(ctx.report.evalBy) do
            local entry = ctx.report.entries[e.by]
            if entry and modName(entry.Mod) == ASTRO_NAME and e.by:find("| FAMILIAR_UPDATE |", 1, true) then
                ctx.culprit = { label = e.by, entry = entry, perUpdate = e.n / ctx.updates }
                break
            end
        end
        local mods = {}
        for _, entry in ipairs(Isaac.GetCallbacks(ModCallbacks.MC_EVALUATE_CACHE, false) or {}) do
            if not OURS[entry.Function] then mods[modName(entry.Mod)] = true end
        end
        ctx.evalMods = {}
        for name in pairs(mods) do ctx.evalMods[#ctx.evalMods + 1] = name end
        table.sort(ctx.evalMods)
        ctx.evalShare, ctx.evalIndex = {}, 0
    end)
    plan.note("C / evaluations come from", function(_, ctx)
        local c = ctx.culprit
        return c and string.format("%.2f per update from %s (param %s)", c.perUpdate, c.label, tostring(c.entry.Param))
            or "no Astro FAMILIAR_UPDATE handler asked for one"
    end)
    plan.waitUntil(function(player, ctx)
        if not ctx.evalAll then
            ctx.evalAll = evalCost(player, EVAL_SAMPLES)
            return false
        end
        ctx.evalIndex = ctx.evalIndex + 1
        local name = ctx.evalMods[ctx.evalIndex]
        if not name then
            player:AddCacheFlags(CacheFlag.CACHE_ALL)
            player:EvaluateItems()
            return true
        end
        mute(function(entry, cb) return cb == "EVALUATE_CACHE" and modName(entry.Mod) == name end)
        local without = evalCost(player, EVAL_SAMPLES)
        unmute()
        ctx.evalShare[#ctx.evalShare + 1] = { name = name, ms = ctx.evalAll - without }
        return false
    end, 200, "EvaluateItems(CACHE_DAMAGE) cost by mod")
    plan.note("C / one EvaluateItems(CACHE_DAMAGE)", function(_, ctx)
        table.sort(ctx.evalShare, function(a, b) return a.ms > b.ms end)
        local parts = {}
        for _, s in ipairs(ctx.evalShare) do parts[#parts + 1] = string.format("%s %.4f", s.name, s.ms) end
        return string.format("%.4f ms with every mod (mean of %d); each mod's EVALUATE_CACHE handlers add (ms): %s",
            ctx.evalAll, EVAL_SAMPLES, table.concat(parts, "; "))
    end)

    arm(plan, "D Astro star, its FAMILIAR_UPDATE handler muted", function(_, ctx)
        ctx.mutedCulprit = ctx.culprit and mute(function(entry) return entry == ctx.culprit.entry end) or 0
    end, unmute)
    plan.note("D / muted", function(_, ctx) return (ctx.mutedCulprit or 0) .. " Astro handler(s) muted, then restored" end)
    arm(plan, "E Astro star, Smart Meat & Bandage muted", function(_, ctx)
        ctx.mutedSmb = mute(function(entry) return modName(entry.Mod) == SMB_NAME end)
    end, unmute)
    plan.note("E / muted", function(_, ctx) return (ctx.mutedSmb or 0) .. " SMB handler(s) muted, then restored" end)
    arm(plan, "F Astro star, 16 familiars", function(player)
        for _, id in ipairs(FAMILIARS) do player:AddCollectible(id, 0, false) end
    end)

    -- This mod's Kronos absorbing the familiars (and the star) with the Astro star held.
    plan.section("astro_star / G Kronos absorbs them")
    plan.act(function(player)
        player:AddCollectible(CollectibleType.COLLECTIBLE_STAR_OF_BETHLEHEM, 0, false)
        local kronos = ConchBlessing.ItemData and ConchBlessing.ItemData.KRONOS and ConchBlessing.ItemData.KRONOS.id
        if kronos and kronos > 0 then player:AddCollectible(kronos, 0, false) end
    end)
    plan.wait(150)
    window(plan, "G Astro star + Kronos")
end

TestBench.register({ command = "cb test astro_star", tag = "AstroStarProbe",
    duration = "about four minutes (a measurement)", restartCommand = "restart 0", build = build,
    cleanup = function() stopAll() end })

return {}
