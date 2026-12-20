local require = ConchBlessingRequire or require -- reloadable loader, see main.lua
-- Dev tooling entry point. The Workshop package leaves scripts/dev out, and
-- core loads this file last through ConchBlessingOptionalRequire, so nothing in
-- the released mod registers a bench, a probe or a dev callback. Production
-- code never requires scripts.dev.* itself.
local function load(name)
    local ok, err = pcall(require, "scripts.dev." .. name)
    if not ok then ConchBlessing.printError("[Dev] " .. name .. " load failed: " .. tostring(err)) end
end

load("runtime_queue")      -- __CBQ__ command queue (watch.sh, queued benches)
load("morph_viewer")       -- conch_morph: previews an upgrade presentation
load("rng_probe")          -- cb test rng
load("stat_rounding_probe") -- cb test rounding
load("kronos_probe")       -- cb test kronos detail
load("liveeye_probe")      -- cb test live_eye detail
for _, probe in ipairs({ "thurisaz_probe", "conch_ticket_probe", "uruz_probe", "gebo_probe" }) do load(probe) end
load("locale_probe")       -- cb test locale
load("eid_icon_probe")     -- cb test locale icons (a measurement)
load("morph_probe")        -- cb test morph
load("evolution_probe")    -- cb test evolution
load("perf_probe")        -- cb test perf: resolve before include switches to the next mod
load("april_fools_probe")  -- cb test april_fools
load("appraisal_probe")    -- cb test appraisal detail
load("player_reset_probe") -- cb test player_reset (a measurement)
load("shop_price_probe")   -- cb test shop_price (a measurement)
load("deal_price_probe")   -- cb test deal_price (a measurement)
load("bone_club_probe")    -- cb test bone_club (a measurement for Mjolnir)
load("bone_hit_probe")     -- cb test bone_club hit|forgotten (a measurement for Mjolnir)
load("astro_star_probe")   -- cb test astro_star (a measurement with Astrobirth)
-- Last, so cb test can include the detailed benches above in its suite.
load("item_probe")

return {}
