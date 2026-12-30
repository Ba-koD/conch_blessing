local require = ConchBlessingRequire or require -- reloadable loader, see main.lua
-- cb test [all|synergies|conditions|damage|list|status|stop|ITEM_KEY [CASE]]
-- One public console command; item and scenario names are parameters.
local TestBench = require("scripts.dev.test_bench")
local H = require("scripts.dev.item_test_support")
local Dynamic = require("scripts.dev.item_test_dynamic")
local Isolation = require("scripts.dev.test_isolation")
local Scenarios = require("scripts.dev.item_scenarios")
for _, module in ipairs({"synergies","conditions","damage","kronos_synergies","kronos_batches","kronos_sources","kronos_forms","kronos_characters","kronos_bloodshot","kronos_prism","kronos_bleed","pools","real_eyes","eye_upgrades","penny","appraisal_return","live_eye_compare"}) do
    require("scripts.dev.item_test_" .. module)
end
local CycleCompare = require("scripts.dev.item_test_cycle_compare")
local BirthrightParity = require("scripts.dev.item_test_birthright_parity")
local PlunderPlay = require("scripts.dev.plunder_play") -- cb test plunder play: Plunder's fights by hand
local contracts = {}
for _, module in ipairs({ "stats", "combat", "special", "rat", "conch_pearl", "tiger", "ox", "kids_menu", "hermit_crab", "wrong_answer_note", "rabbit", "jangseung", "conch_certificate", "seonnyeo", "jeon_woochi", "conch_debris", "landmine", "underdog", "jobs_blessing", "aging_curve", "cereal", "rainmakers_rose", "giveaway", "patch_notes", "plunder", "wave", "mjolnir", "thor" }) do
    for key, contract in pairs(require("scripts.dev.item_test_" .. module)) do
        assert(not contracts[key], "duplicate item contract: " .. key)
        contracts[key] = contract
    end
end

local GOLDEN = TrinketType.TRINKET_GOLDEN_FLAG
local keys, commands = {}, {}
local deep = { KRONOS = "cb test kronos detail", LIVE_EYE = "cb test live_eye detail", APPRAISAL_CERTIFICATE = "cb test appraisal detail" }
for key, item in pairs(ConchBlessing.ItemData) do
    if type(item) == "table" and item.type then keys[#keys + 1] = key end
end
table.sort(keys)

local function out(line)
    Isaac.ConsoleOutput(line .. "\n")
    Isaac.DebugString("[ConchTest] " .. line)
end

-- Every bench restarts the run. 자's fakes are helper players of this run and
-- must not join the restarted one as stray co-op players, so they go first;
-- after that the run must be single-player.
local function singleRun()
    if ConchBlessing.rat and type(ConchBlessing.rat.removeAll) == "function" then
        ConchBlessing.rat.removeAll("test start")
    end
    return Game():GetNumPlayers() == 1
end

local function count(player, item)
    if item.type ~= "trinket" then return player:GetCollectibleNum(item.id, true) end
    local total = 0
    for slot = 0, 1 do
        local id = player:GetTrinket(slot)
        if id == item.id or id == item.id + GOLDEN then total = total + 1 end
    end
    return total
end

local function change(player, item, previous, wanted)
    if wanted > previous then
        if item.type == "trinket" then
            player:AddTrinket(item.id + (wanted == 2 and GOLDEN or 0), false)
        else
            local slot = item.type == "active" and wanted == 2 and ActiveSlot.SLOT_SECONDARY or ActiveSlot.SLOT_PRIMARY
            player:AddCollectible(item.id, 0, true, slot)
        end
    else
        if item.type == "trinket" then
            assert(player:TryRemoveTrinket(item.id + (previous == 2 and GOLDEN or 0)), "held trinket removal failed")
        else
            local slot = item.type == "active" and previous == 2 and ActiveSlot.SLOT_SECONDARY or ActiveSlot.SLOT_PRIMARY
            player:RemoveCollectible(item.id, true, slot)
        end
    end
end

local function buildItem(plan, key, item)
    if item.WorkingNow == true then
        plan.section(key)
        plan.act(function(_,ctx) ctx.canReuse=true end) -- coverage-only; no gameplay mutation
        plan.check("implementation coverage", function() return nil, "unfinished ItemData row; no released gameplay contract" end)
        return
    end
    local contract = assert(contracts[key], "no behavior contract for released item " .. key)
    assert(type(item.id) == "number" and item.id > 0, "unresolved item ID: " .. key)
    if Isolation.supports(key) then Isolation.begin(plan,key=="KRONOS") end
    plan.section(key .. " setup")
    plan.wait(20)
    plan.act(function(player, ctx)
        assert(Game():GetNumPlayers() == 1, "single-player test run required")
        assert(player:GetPlayerType() == PlayerType.PLAYER_ISAAC, "bench restart must select Isaac")
        assert((contract.count or count)(player, item) == 0, "test item already present in starting inventory")
        local active = player:GetActiveItem(ActiveSlot.SLOT_PRIMARY)
        if active > 0 then player:RemoveCollectible(active, true, ActiveSlot.SLOT_PRIMARY) end
        for slot = 0, 1 do
            local trinket = player:GetTrinket(slot)
            if trinket > 0 then player:TryRemoveTrinket(trinket) end
        end
        if item.type == "active" then player:AddCollectible(CollectibleType.COLLECTIBLE_SCHOOLBAG, 0, false) end
        if item.type == "trinket" then player:AddCollectible(CollectibleType.COLLECTIBLE_MOMS_PURSE, 0, false) end
        player.Position = Game():GetRoom():GetCenterPos()
        ctx.uses = 0
    end)
    if contract.prepare then contract.prepare(plan, item.id) end
    plan.wait(20)
    Dynamic.prepare(plan, key)
    plan.act(function(player, ctx)
        H.refresh(player)
        ctx.base = H.stats(player)
        ctx.baseFly = player.CanFly
        ctx.baseSpectral = player.TearFlags & TearFlags.TEAR_SPECTRAL ~= 0
    end)
    local stages = { 1, 2, 1, 0, 1, 0 }
    local labels = { "first copy", "stacked copies", "partial removal", "final removal", "reacquisition", "second final removal" }
    for index, n in ipairs(stages) do
        local previous = stages[index - 1] or 0
        plan.section(key .. " / " .. labels[index])
        plan.act(function(player, ctx)
            if contract.beforeChange then contract.beforeChange(player, ctx, n) end
            -- An item that never stays in the hand (Conch Debris is smelted on
            -- pickup) supplies its own way to gain, lose and count copies.
            ;(contract.change or change)(player, item, previous, n)
        end)
        -- Let the production update/cache callbacks react before checking them.
        -- Do not repair stale effects with a test-side cache update here.
        plan.wait(4)
        plan.check("inventory has expected copies", function(player) return H.expect((contract.count or count)(player, item), n) end)
        contract.stage(plan, item.id, n, index)
        if index == 1 then Dynamic.build(plan, key, item.id, n, contract) end
        if n == 0 and not contract.permanent then
            plan.check("all temporary stat changes withdrawn", function(player, ctx) return H.sameStats(player, ctx.base) end)
        end
        if not contract.permanent then
            plan.act(function(player, ctx)
                ctx.beforeRefresh = H.stats(player)
                for _ = 1, 3 do H.refresh(player) end
            end)
            plan.wait(2)
            plan.check("repeated cache evaluation does not compound effects", function(player, ctx)
                return H.sameStats(player, ctx.beforeRefresh)
            end)
        end
    end
    if contract.finish then contract.finish(plan, item.id) end
    if Isolation.supports(key) then Isolation.finish(plan, key, item.id) end
end

for _, key in ipairs(keys) do
    local item = ConchBlessing.ItemData[key]
    local command = "cb test " .. string.lower(key) .. " lifecycle"
    commands[key] = command
    TestBench.register({ command = command, tag = "ItemTest:" .. key,
        reuseGroup = (Isolation.supports(key) or item.WorkingNow == true) and Isolation.group(key) or nil,
        duration = "automatic acquisition/stack/removal matrix", restartCommand = "restart 0",
        build = function(plan) buildItem(plan, key, item) end, cleanup = H.cleanup })
end

local function suiteCommands(selected)
    local list,seen = {},{}
    local function append(command)
        assert(TestBench.get(command),"missing detailed bench " .. command)
        if not seen[command] then list[#list+1]=command; seen[command]=true end
    end
    for _, key in ipairs(selected) do
        append(commands[key])
        if deep[key] then
            -- Detailed probes traverse native rooms, temporary source ledgers,
            -- pool rewards and animations. They cannot inherit a stat-only lease.
            local detail=assert(TestBench.get(deep[key]),"missing detailed bench "..deep[key])
            detail.resetReason="detailed probe changes native room/session, source and reward state"
            append(deep[key])
        end
        for _,command in ipairs(Scenarios.commands(key)) do append(command) end
    end
    -- Keep the audited reversible cases adjacent so their verified clean state
    -- can be reused. Other cases retain their original order and full isolation.
    local grouped,rest={},{}
    for _,command in ipairs(list) do
        local target=TestBench.get(command).reuseGroup and grouped or rest
        target[#target+1]=command
    end
    -- Group by the actual compatibility domain, not just reusable/non-reusable.
    -- Otherwise an intervening unrelated item would restart between Kronos groups.
    table.sort(grouped,function(a,b)
        local ga,gb=TestBench.get(a).reuseGroup,TestBench.get(b).reuseGroup
        if ga~=gb then return ga<gb end
        return a<b
    end)
    for _,command in ipairs(rest) do grouped[#grouped+1]=command end
    return grouped
end

local function listItem(key)
    local prefix = "cb test " .. string.lower(key)
    out(prefix .. (ConchBlessing.ItemData[key].WorkingNow == true and " [unfinished: SKIP]" or " [all item tests]"))
    out("  " .. commands[key])
    if deep[key] then out("  " .. prefix .. " detail") end
    if key == "RAT" then
        out("  " .. prefix .. " characters [every same_<character> case: a fresh run as each character]")
    end
    if key == "SEVERED_OATH" then
        out("  " .. prefix .. " compare [50 isolated native/Oath comparison benches]")
        out("  " .. prefix .. " birthright [Isaac's Birthright control vs Severed Oath, 7 cases x 2 arms, fresh run each]")
        out("  " .. prefix .. " cycles [ownership, dice/copy/split, stacking and golden cases in one run]")
    end
    for _, row in ipairs(Scenarios.rows) do
        if row.key == key then out("  " .. prefix .. " " .. row.name
            .. (row.bundledInto and " [included in " .. row.bundledInto .. "]" or "")
            .. (row.manual and " [measurement, run by name only]" or "")) end
    end
end

ConchBlessing:AddCallback(ModCallbacks.MC_EXECUTE_CMD, function(_, command, params)
    -- `cb test ...` (renamed from conch_test on 2026-11-14: Magic Conch already
    -- answers `conch`). The console splits off the first word, so the rest
    -- arrives as "test ..."; the old single word stays accepted for old lines.
    command = string.lower(tostring(command))
    local words = {}
    for word in tostring(params or ""):gmatch("%S+") do words[#words + 1] = string.lower(word) end
    if command == "cb" then
        if words[1] ~= "test" then out("Usage: cb test [all|latest [list]|ITEM [CASE]|list|status|stop]"); return end
        table.remove(words, 1)
    elseif command ~= "conch_test" then
        return
    end
    local action, case = words[1] or "all", words[2]
    if action == "rng" or action == "rounding" then
        if TestBench.isRunning() then out("A test is already running; use cb test stop first."); return end
        local player = Isaac.GetPlayer(0)
        if not player then out("Start a test run first."); return end
        local ok, err = pcall(function()
            local params=table.concat(words," ",2)
            if action=="rng" then require("scripts.dev.rng_probe").run(params)
            else require("scripts.dev.stat_rounding_probe").execute(params) end
        end)
        if not ok then out("FAIL "..action.." probe: "..tostring(err)) end
        return
    end
    if action == "locale" then
        -- icons: a measurement of how EID draws our icons now (eid_icon_probe.lua)
        if case == "icons" and TestBench.get("cb test locale icons") then
            TestBench.start("cb test locale icons", true); return
        end
        if case then out("Usage: cb test locale [icons]"); return end
        TestBench.start("cb test locale",true); return
    end
    -- Cards and runes: their own case suites and manual helpers.
    local pocketBenches = { thurisaz = "scripts.dev.thurisaz_probe", conch_ticket = "scripts.dev.conch_ticket_probe",
        uruz = "scripts.dev.uruz_probe", gebo = "scripts.dev.gebo_probe" }
    if action == "ticket" then action = "conch_ticket" end
    if pocketBenches[action] then
        local loaded, Pocket = pcall(require, pocketBenches[action])
        if not loaded then out("FAIL " .. action .. " bench unavailable: " .. tostring(Pocket)); return end
        local usage = "cb test " .. action
        if case == "list" or case == "help" then
            if #words > 2 then out("Usage: " .. usage .. " list"); return end
            for _, line in ipairs(Pocket.list()) do out(line) end
            return
        end
        if case and Pocket.isHelper(case) then
            if TestBench.isRunning() then out("A test is already running; use cb test stop first."); return end
            if #words > (case == "give" and 3 or 2) then out("Usage: " .. usage .. " list"); return end
            Pocket.helper(case, words, Isaac.GetPlayer(0)); return
        end
        if #words > 2 then out("Usage: " .. usage .. " [CASE]; use " .. usage .. " list."); return end
        local command = case and Pocket.commandFor(case)
        if case and not command then out("Unknown case: " .. case .. "; use " .. usage .. " list."); return end
        if not singleRun() then out("Start a single-player test run first."); return end
        local ok, err
        if command then ok, err = pcall(TestBench.start, command, true)
        else ok, err = pcall(TestBench.startSuite, usage, Pocket.commands()) end
        if not ok then out("FAIL " .. action .. " setup: " .. tostring(err)) end
        return
    end
    if action == "morph" then
        local loaded, Morph = pcall(require, "scripts.dev.morph_probe")
        if not loaded then out("FAIL morph bench unavailable: " .. tostring(Morph)); return end
        if case == "list" or case == "help" then
            for _, line in ipairs(Morph.list()) do out(line) end
            return
        end
        if #words > 2 then out("Usage: cb test morph [ITEM | default | cycle | return | blocked | suite | list]"); return end
        if case == "suite" then
            if not singleRun() then out("Start a single-player test run first."); return end
            local commands = { "cb test morph", "cb test evolution", "cb test locale" }
            for _, name in ipairs(commands) do
                if not TestBench.get(name) then out("Missing bench: " .. name); return end
            end
            TestBench.startSuite("cb test morph suite", commands)
            return
        end
        local command = Morph.commandFor(case)
        if not command then out("No applied presentation for " .. tostring(case) .. "; use cb test morph list."); return end
        if not singleRun() then out("Start a single-player test run first."); return end
        TestBench.start(command, true); return
    end
    if action == "player_reset" then
        -- A measurement of REPENTOGON's EntityPlayer:ResetPlayer (player_reset_probe.lua).
        local command = "cb test player_reset" .. (case == "hourglass" and " hourglass" or "")
        if (case and case ~= "hourglass") or not TestBench.get(command) then out("Usage: cb test player_reset [hourglass]"); return end
        TestBench.start(command, true); return
    end
    if action == "bone_club" then
        -- A measurement of the Forgotten's bone club on Isaac, for Mjolnir (bone_club_probe.lua).
        -- `hit` and `forgotten` measure a club hit on Isaac and on the Forgotten (bone_hit_probe.lua).
        local command = case and ("cb test bone_club " .. case) or "cb test bone_club"
        if not TestBench.get(command) then out("Usage: cb test bone_club [hit|forgotten]"); return end
        if not singleRun() then out("Start a single-player test run first."); return end
        TestBench.start(command, true); return
    end
    if action == "deal_price" then
        -- A measurement of unaffordable shop items and deals (deal_price_probe.lua).
        if case or not TestBench.get("cb test deal_price") then out("Usage: cb test deal_price"); return end
        if not singleRun() then out("Start a single-player test run first."); return end
        TestBench.start("cb test deal_price", true); return
    end
    if action == "shop_price" then
        -- A measurement of how the engine prices shop items and deals (shop_price_probe.lua).
        if case or not TestBench.get("cb test shop_price") then out("Usage: cb test shop_price"); return end
        if not singleRun() then out("Start a single-player test run first."); return end
        TestBench.start("cb test shop_price", true); return
    end
    if action == "astro_star" then
        -- A measurement of Astrobirth's Astro Star of Bethlehem (astro_star_probe.lua).
        if case or not TestBench.get("cb test astro_star") then out("Usage: cb test astro_star"); return end
        if not singleRun() then out("Start a single-player test run first."); return end
        TestBench.start("cb test astro_star", true); return
    end
    if action == "perf" then
        if case and case ~= "lightning" then out("Usage: cb test perf [lightning]"); return end
        local loaded, err = pcall(require, "scripts.dev.perf_probe")
        if not loaded then out("FAIL perf bench unavailable: " .. tostring(err)); return end
        if not singleRun() then out("Start a single-player test run first."); return end
        TestBench.start(case and "cb test perf lightning" or "cb test perf", true); return
    end
    if action == "april_fools" then
        if case then out("Usage: cb test april_fools"); return end
        local loaded, err = pcall(require, "scripts.dev.april_fools_probe")
        if not loaded then out("FAIL April Fools bench unavailable: " .. tostring(err)); return end
        if not singleRun() then out("Start a single-player test run first."); return end
        TestBench.start("cb test april_fools", true); return
    end
    if action == "evolution" then
        if case then out("Usage: cb test evolution"); return end
        local loaded, err = pcall(require, "scripts.dev.evolution_probe")
        if not loaded then out("FAIL evolution bench unavailable: " .. tostring(err)); return end
        if not singleRun() then out("Start a single-player test run first."); return end
        TestBench.start("cb test evolution", true); return
    end
    if action == "latest" then
        if #words>2 or (case and case~="list") then out("Usage: cb test latest [list]");return end
        if TestBench.isRunning() then out("A test is already running; use cb test stop first.");return end
        local ok,list,source=pcall(TestBench.latestCommands)
        if not ok then out("FAIL latest selection: "..tostring(list));return end
        out("Latest unresolved failures: "..#list.." scenarios ("..source..").")
        if #list==0 then out("No failed scenarios remain; no run restarted.");return end
        if case=="list" then for i,name in ipairs(list) do out(i..". "..name) end;return end
        if not singleRun() then out("Start a single-player test run first.");return end
        local started,err=pcall(TestBench.startSuite,"cb test latest",list)
        if not started then out("FAIL latest setup: "..tostring(err)) end
        return
    end
    if action == "plunder" and case == "play" then
        -- Plunder's fights set up for the user to play by hand (plunder_play.lua)
        if TestBench.isRunning() then out("A test is already running; use cb test stop first."); return end
        if #words > 3 then out("Usage: cb test plunder play [stop]"); return end
        PlunderPlay.command(words, Isaac.GetPlayer(0)); return
    end
    local aliases = { appraisal="appraisal_certificate", liveeye="live_eye", belt="utility_belt", realeyes="real_eyes", ar="ar_glasses", neglect="hemispatial_neglect" }
    action = aliases[action] or action
    if case == "detail" and #words > 2 then
        local def = deep[string.upper(action)] and TestBench.get(deep[string.upper(action)])
        if def and words[3]=="help" and #words==3 and def.help then def.help(); return end
        if not (def and def.handle) then out("Unknown detailed helper; use cb test ITEM list."); return end
        if TestBench.isRunning() then out("A test is already running; use cb test stop first."); return end
        local args = {}; for i=3,#words do args[#args+1]=words[i] end
        local player=Isaac.GetPlayer(0)
        if not player then out("Start a test run first."); return end
        if not def.handle(args[1],args,player) then out("Unknown detailed helper: "..args[1]) end
        return
    end
    if #words > 2 then out("Usage: cb test ITEM [CASE]; use cb test ITEM list."); return end
    if case and (action == "all" or action == "status" or action == "stop"
        or action == "synergies" or action == "conditions" or action == "damage") then
        out("Unexpected parameter: " .. case .. "; use cb test list."); return
    end
    if action == "status" then out(TestBench.status()); return end
    if action == "stop" then if not TestBench.stop() then out("No test is running.") end; return end
    if action == "list" or action == "help" then
        out("cb test [all|latest [list]|ITEM [CASE]|synergies|conditions|damage|list|status|stop]; verified compatible cases share a run. See docs/item_testing.md.")
        if case then
            local key = string.upper(case)
            if not commands[key] then out("Unknown item: " .. case); return end
            listItem(key); return
        end
        for _, key in ipairs(keys) do
            local pending = ConchBlessing.ItemData[key].WorkingNow == true
            out("cb test " .. string.lower(key) .. (pending and " [unfinished: SKIP]" or ""))
        end
        out("For individual cases: cb test ITEM list (example: cb test kronos list).")
        out("Short names: cb test appraisal, cb test belt. Shared checks: cb test locale [icons], cb test morph [ITEM | default | cycle | list], cb test evolution, cb test rng [samples] [luck N], cb test perf (what this mod costs per update; a measurement).")
        out("Pocket items: cb test thurisaz [CASE | list | give [N] | spawn | familiars | ledger] (the Kronos rune),")
        out("  cb test conch_ticket [CASE | list | give [N] | spawn | queue | clear] (the Conch Ticket; short name: ticket),")
        out("  cb test uruz [CASE | list | give [N] | spawn | earned] (the Tyrfing rune).")
        out("  cb test gebo [CASE | list | give [N] | spawn] (the Cereal rune).")
        out("Stat math: cb test rounding [multiplier | sweep [stacks]] [pN].")
        return
    end
    local key = string.upper(action)
    if commands[key] and (case == "list" or case == "help") then listItem(key); return end
    if not singleRun() then out("Start a single-player test run first."); return end
    if key == "SEVERED_OATH" and case == "compare" then
        TestBench.startSuite("cb test severed_oath compare", CycleCompare.commands); return
    end
    if key == "SEVERED_OATH" and case == "birthright" then
        TestBench.startSuite("cb test severed_oath birthright", BirthrightParity.commands); return
    end
    if key == "KIDS_MENU" and case == "parity" then
        TestBench.startSuite("cb test kids_menu parity", BirthrightParity.kidsCommands); return
    end
    if key == "KRONOS" and case == "characters" then
        -- A fresh run as every selectable character, each with Kronos.
        local ok, err = pcall(TestBench.startSuite, "cb test kronos characters", Scenarios.commands(key, "characters"))
        if not ok then out("FAIL suite setup: " .. tostring(err)) end
        return
    end
    if key == "WAVE" and case == "characters" then
        -- A measurement: a fresh run as every selectable character, without Wave and with it.
        local list = {}
        for _, row in ipairs(Scenarios.rows) do
            if row.key == "WAVE" and row.groups.waveCharacters then list[#list + 1] = row.command end
        end
        local ok, err = pcall(TestBench.startSuite, "cb test wave characters", list)
        if not ok then out("FAIL suite setup: " .. tostring(err)) end
        return
    end
    if key == "RAT" and case == "characters" then
        -- A fresh run as every selectable character, each fake against its original.
        local ok, err = pcall(TestBench.startSuite, "cb test rat characters", Scenarios.commands(key, "characters"))
        if not ok then out("FAIL suite setup: " .. tostring(err)) end
        return
    end
    if key == "SEVERED_OATH" and case == "cycles" then
        -- Every rotation case: native queues, dice rerolls, copies, Morphs,
        -- stacking cycle sources and the golden Oath, without the compare arms.
        local list = {}
        for _, name in ipairs({"cycle_ownership", "dice_copy_split", "cycle_stacking", "golden_cycle"}) do
            list[#list + 1] = assert(Scenarios.find(key, name), "missing Severed Oath case " .. name)
        end
        local ok, err = pcall(TestBench.startSuite, "cb test severed_oath cycles", list)
        if not ok then out("FAIL suite setup: " .. tostring(err)) end
        return
    end
    if action=="synergies" or action=="conditions" or action=="damage" then
        local list,seen={},{}
        local function append(command) if not seen[command] then list[#list+1]=command; seen[command]=true end end
        local damageKeys={"FIRE_BREATH","ICE_BREATH","DRAGON","AZURE_DRAGON","VOID_DAGGER","SOFLAM","KRONOS"}
        local conditionKeys={"MONEY_TEAR","ETERNAL_FLAME","SEALED_DEMON_SWORD","TYRFING","LIVE_EYE"}
        if action~="synergies" then
            for _,key in ipairs(action=="damage" and damageKeys or conditionKeys) do append(commands[key]) end
        end
        for _,command in ipairs(Scenarios.commands(nil,action)) do append(command) end
        local ok,err=pcall(TestBench.startSuite,"cb test " .. action,list)
        if not ok then out("FAIL suite setup: " .. tostring(err)) end
        return
    end
    local selected = action == "all" and keys or { key }
    if #selected == 1 and not commands[selected[1]] then out("Unknown item: " .. action .. "; use cb test list."); return end
    if case then
        local target = case == "lifecycle" and commands[key] or case == "detail" and deep[key] or Scenarios.find(key, case)
        if not target then out("Unknown case: " .. case .. "; use cb test " .. action .. " list."); return end
        local ok, err = pcall(TestBench.start, target, true)
        if not ok then out("FAIL case setup: " .. tostring(err)) end
        return
    end
    local label = action == "all" and "cb test" or "cb test " .. action
    local ok, err = pcall(function() TestBench.startSuite(label, suiteCommands(selected)) end)
    if not ok then out("FAIL suite setup: " .. tostring(err)) end
end)

-- Optional console discovery. The commands still work without REPENTOGON.
if Console and type(Console.RegisterCommand) == "function" then
    pcall(Console.RegisterCommand, "cb", "Conch's Blessing tools: cb test (item tests, restarts run)",
        "cb test ITEM [CASE]; cb test ITEM list for cases.", false)
end

return { keys = keys, commands = commands, contracts = contracts, scenarios = Scenarios, suiteCommands = suiteCommands }
