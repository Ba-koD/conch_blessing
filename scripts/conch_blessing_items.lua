local require = ConchBlessingRequire or require -- reloadable loader, see main.lua
-- ItemData table
-- available attributes:
--   type: "passive" | "active" | "familiar" | "null" - item type
--   id: Isaac.GetItemIdByName("item name") - item ID (generated from XML)
--   name, description, eid: player-facing text is not written here. It lives in
--     scripts/locale/<lang>.lua under items.<KEY>, and Locale.applyItemData fills
--     these fields as { en = ..., kr = ... } right after this table is built
--   synergies: { [{ id = CollectibleType.COLLECTIBLE_X, type = "collectible" }] = "line", ... }
--     - each value names its line under items.<KEY>.synergies in the locale files
--   pool: { RoomType.ROOM_XXX, ... } - item pools it appears in (can specify multiple pools as an array)
--     room types with a real game pool: ROOM_TREASURE, ROOM_SHOP, ROOM_BOSS, ROOM_SECRET,
--     ROOM_SUPERSECRET (also the secret pool), ROOM_LIBRARY, ROOM_CURSE, ROOM_DEVIL, ROOM_ANGEL,
--     ROOM_PLANETARIUM, ROOM_ULTRASECRET (the Ultra Secret Room's red-item pool)
--     pool can be specified as:
--       - RoomType.ROOM_XXX (uses default values: weight=1.0, decrease_by=1, remove_on=0.1)
--       - {RoomType.ROOM_XXX, weight=1.0, decrease_by=1, remove_on=0.1} (custom values)
--   weight: number - item weight in pool (higher number means more frequent appearance)
--   DecreaseBy: number - weight decrease when item is selected from pool
--   RemoveOn: number - probability of item being removed from pool (0.0-1.0)
--   quality: number - item quality (0-4, 4 is highest quality)
--   tags: "tag1 tag2" - item tags (multiple tags must be separated with a space)
--     possible tags (from IsaacDocs items.xml):
--       dead - Dead things (for the Parasite unlock)
--       syringe - Syringes (for Little Baggy and the Spun! transformation)
--       mom - Mom's things (for Mom's Contact and the Yes Mother? transformation)
--       tech - Technology items (for the Technology Zero unlock)
--       battery - Battery items (for the Jumper Cables unlock)
--       guppy - Guppy items (Guppy transformation)
--       fly - Fly items (Beelzebub transformation)
--       bob - Bob items (Bob transformation)
--       mushroom - Mushroom items (Fun Guy transformation)
--       baby - Baby items (Conjoined transformation)
--       angel - Angel items (Seraphim transformation)
--       devil - Devil items (Leviathan transformation)
--       poop - Poop items (Oh Shit transformation)
--       book - Book items (Book Worm transformation)
--       spider - Spider items (Spider Baby transformation)
--       quest - Quest item (cannot be rerolled or randomly obtained)
--       monstermanual - Can be spawned by Monster Manual
--       nogreed - Cannot appear in Greed Mode
--       food - Food item (for Binge Eater)
--       tearsup - Tears up item (for Lachryphagy unlock detection)
--       offensive - Whitelisted item for Tainted Lost
--       nokeeper - Blacklisted item for Keeper/Tainted Keeper
--       nolostbr - Blacklisted item for Lost's Birthright
--       stars - Star themed items (for the Planetarium unlock)
--       summonable - Summonable items (for Lemegeton)
--       nocantrip - Can't be obtained in Cantripped challenge
--       wisp - Active items that have wisps attached to them (automatically set)
--       uniquefamiliar - Unique familiars that cannot be duplicated
--       nochallenge - Items that shouldn't be obtainable in challenges
--       nodaily - Items that shouldn't be obtainable in daily runs
--       lazarusshared - Items that should be shared between Tainted Lazarus' forms
--       lazarussharedglobal - Items that should be shared between Tainted Lazarus' forms but only through global checks
--       noeden - Items that can't be randomly rolled
--   cache: "cache flag" - cache flag (all, damage, firedelay, shotspeed, range, tearflag, etc.)
--   hidden: true/false - hidden item
--   stackable: true when more copies change the item's effect. Conch Pearl may roll
--     such an item again while someone holds it; a non-stackable passive or any
--     active is left out while anyone holds it. A trinket stacks when more copies
--     strengthen it; what a golden copy or Mom's Box does is a separate fact, read
--     from its `specials`. The codex site (tboi.rnen.kr) shows both on every
--     trinket and stacking on every collectible. Mark a new item whose copies stack.
--   stackCap: with stackable, the copies after which more change nothing (a chance
--     reaching 100%, a slot limit). From there Conch Pearl treats the item as one
--     that does not stack. Copies count per player, the most any one living player
--     holds, unless `stackShared = true` says the effect counts every living
--     player's copies together. Leave it out when every copy keeps adding.
--   devilprice: number - price in devil room (heart count)
--   shopprice: number - price in shop (coin count)
--   maxcharges: number - max charges for active item
--   chargetype: "type" - charge type (normal, special)
--   hearts: number - heart change amount (can be negative)
--   maxhearts: number - max heart change amount (can be negative)
--   blackhearts: number - black heart count
--   soulhearts: number - soul heart count
--   script: "script path" - item effect script file path (default path is used if omitted)
--   callbacks: { callback functions } - callback functions to automatically register
--     pickup: legacy MC_POST_PICKUP_INIT alias; not a collectible-acquisition event
--     use: "function name" - called when item is used
--     evaluateCache: "function name" - called when cache is calculated
--     tearHit: "function name" - called when tear hits
--     tearCollision: "function name" - called when tear collides
--     gameStarted: "function name" - called when game starts
--   WorkingNow: true means unfinished; hidden=true additionally registers a console-only preview.
--   console: true marks a finished console-only item (hidden, no pool); generated IDs put
--     these after the ordinary items and before the WIP previews.

-- Trinkets
-- EID golden/mombox replacement config
-- specials supports multiple modes depending on value type:
--   1) Numeric base (multiply mode):
--      - Put a number in normal only (e.g., 0.006). EID auto applies x2 (golden), x3 (golden+Mom's Box)
--      Example:
--          specials = { normal = 0.006 }
--   2) String per-state (replace mode):
--      - Use strings for normal / moms_box / both to replace directly per state
--      Example:
--          specials = { normal = "0.006", moms_box = "0.012", both = "0.018" }
--   3) Array per-state (order replace):
--      - Use arrays to replace numbers IN ORDER of appearance in the text
--      - Moms Box / Both are highlighted gold automatically
--      Example (Korean only, in scripts/locale/kr.lua under items.<KEY>):
--          specials = { normal = { "0.006", "60" }, moms_box = { "0.012", "30" }, both = { "0.018", "20" } }
--   4) Append mode (extra line, base text untouched):
--      - Use `append` with 1-3 strings in { golden, moms_box, both } order
--      - EID prefixes the chosen line with "#{{ColorGold}}" itself, so do not add one
--      - Use this when the golden effect is a NEW behaviour rather than a bigger number
--      Example (per language, in scripts/locale/<lang>.lua under items.<KEY>):
--          specials = { append = { "25% chance ...", "25% chance ...", "33% chance ..." } }
--      `append` wins over normal/moms_box/both when both are present on the same entry.
-- Language scoping:
--   - specials in ItemData apply to all languages as default
--   - items.<KEY>.specials in scripts/locale/<lang>.lua overrides ONLY that language
--     (Locale.applyItemData stores it as specials.<lang>)

-- Conch's Blessing - Items System
-- Item information and callback management system

-- Load template system for upgrade animations
ConchBlessing.template = require("scripts.template")

ConchBlessing.printDebug("Item system loaded!")

-- check if ModCallbacks is defined
if not ModCallbacks then
    ConchBlessing.printError("Error: ModCallbacks is not defined!")
    return
end

-- define ItemData table
ConchBlessing.ItemData = {
    -- Collectibles
    LIVE_EYE = {
        type = "passive",
        id = Isaac.GetItemIdByName("Live Eye"),
        pool = {
            -- Use default values (weight=1.0, decrease_by=1, remove_on=0.1)
            RoomType.ROOM_ANGEL,
            RoomType.ROOM_SECRET,
            RoomType.ROOM_SUPERSECRET,
            -- Use custom values
            -- { RoomType.ROOM_ARCADE, weight=1, decrease_by=1, remove_on=0.1 },
        },
        quality = 4,
        tags = "offensive",
        cache = "damage",
        hidden = false,
        stackable = true, -- each copy widens the multiplier range: Conch Pearl may roll it again
        shopprice = 20, -- shop price (coin)
        devilprice = 2, -- devil price (heart)
        maxcharges = 0,
        chargetype = "normal",
        hearts = 0,
        maxhearts = 0,
        blackhearts = 0,
        soulhearts = 0,
        origin = { id = CollectibleType.COLLECTIBLE_DEAD_EYE, type = "collectible" }, -- original item information
        flag = "positive", -- match Magic Conch result type
        script = "scripts/items/collectibles/live_eye",
        callbacks = {
            evaluateCache = "liveeye.onEvaluateCache",
            postPlayerUpdate = "liveeye.onPlayerUpdate",
            fireTear = "liveeye.onFireTear",
            tearCollision = "liveeye.onTearCollision",
            tearRemoved = "liveeye.onTearRemoved",
            gameStarted = "liveeye.onGameStarted",
        },
        synergies = {
            [{ id = CollectibleType.COLLECTIBLE_ROCK_BOTTOM, type = "collectible" }] = "rock_bottom",
        }
    },
    VOID_DAGGER = {
        type = "passive",
        id = Isaac.GetItemIdByName("Void Dagger"),
        pool = {
            RoomType.ROOM_DEVIL,
            RoomType.ROOM_TREASURE
        },
        quality = 4,
        tags = "offensive devil",
        cache = "damage firedelay",
        hidden = false,
        shopprice = 20,
        devilprice = 2,
        origin = { id = CollectibleType.COLLECTIBLE_ATHAME, type = "collectible" },
        flag = "neutral",
        script = "scripts/items/collectibles/void_dagger",
        callbacks = {
            tearCollision = "voiddagger.onTearCollision",
            postEntityTakeDmg = "voiddagger.onPostEntityTakeDamage",
            postPlayerUpdate = "voiddagger.onPlayerUpdate"
        },
    },
    ETERNAL_FLAME = {
        type = "passive",
        id = Isaac.GetItemIdByName("Eternal Flame"),
        stackable = true, -- copies stack: Conch Pearl may roll it again
        pool = {
            RoomType.ROOM_ANGEL
        },
        quality = 4,
        tags = "offensive angel",
        cache = "damage firedelay",
        hidden = false,
        shopprice = 20,
        devilprice = 2,
        origin = { id = CollectibleType.COLLECTIBLE_BLACK_CANDLE, type = "collectible" },
        flag = "positive",
        script = "scripts/items/collectibles/eternal_flame",
        callbacks = {
            evaluateCache = "eternalflame.onEvaluateCache",
            postNewLevel = "eternalflame.onNewLevel",
            postNewRoom = "eternalflame.onNewRoom",
            update = "eternalflame.onUpdate",
            gameStarted = "eternalflame.onGameStarted"
        },
    },
    POWER_TRAINING = {
        type = "active",
        id = Isaac.GetItemIdByName("Power Training"),
        pool = {
            RoomType.ROOM_TREASURE,
            RoomType.ROOM_SHOP,
            RoomType.ROOM_ANGEL
        },
        quality = 4,
        tags = "offensive",
        cache = "damage firedelay range luck",
        hidden = false,
        shopprice = 20,
        devilprice = 2,
        maxcharges = 12,
        chargetype = "normal",
        initcharge = 6,
        origin = { id = CollectibleType.COLLECTIBLE_EXPERIMENTAL_TREATMENT, type = "collectible" },
        flag = "positive",
        script = "scripts/items/collectibles/power_training",
        callbacks = {
            use = "powertraining.onUseItem",
            evaluateCache = "powertraining.onEvaluateCache",
            gameStarted = "powertraining.onGameStarted",
        },
    },
    ORAL_STEROIDS = {
        type = "passive",
        id = Isaac.GetItemIdByName("Oral Steroids"),
        stackable = true, -- copies stack: Conch Pearl may roll it again
        pool = {
            RoomType.ROOM_DEVIL,
            RoomType.ROOM_CURSE,
            RoomType.ROOM_SECRET,
            RoomType.ROOM_SUPERSECRET
        },
        quality = 2,
        tags = "offensive",
        cache = "damage firedelay range luck",
        hidden = false,
        shopprice = 20,
        devilprice = 1,
        origin = { id = CollectibleType.COLLECTIBLE_EXPERIMENTAL_TREATMENT, type = "collectible" },
        flag = "neutral",
        script = "scripts/items/collectibles/oral_steroids",
        callbacks = {
            evaluateCache = "oralsteroids.onEvaluateCache",
            postPlayerUpdate = "oralsteroids.onPlayerUpdate",
            gameStarted = "oralsteroids.onGameStarted",
            preGameExit = "oralsteroids.onPreGameExit",
        },
    },
    INJECTABLE_STEROIDS = {
        type = "active",
        id = Isaac.GetItemIdByName("Injectable Steroids"),
        pool = {
            RoomType.ROOM_DEVIL,
            RoomType.ROOM_CURSE
        },
        quality = 3,
        tags = "offensive",
        cache = "damage firedelay range luck",
        hidden = false,
        shopprice = 15,
        devilprice = 2,
        maxcharges = 12,
        chargetype = "normal",
        initcharge = 6,
        origin = { id = CollectibleType.COLLECTIBLE_EXPERIMENTAL_TREATMENT, type = "collectible" },
        flag = "negative",
        script = "scripts/items/collectibles/injectable_steroids",
        callbacks = {
            use = "injectablsteroids.onUseItem",
            evaluateCache = "injectablsteroids.onEvaluateCache",
            gameStarted = "injectablsteroids.onGameStarted",
            preGameExit = "injectablsteroids.onPreGameExit",
            newLevel = "injectablsteroids.onNewLevel",
            update = "injectablsteroids.onUpdate",
            postRoomClear = "injectablsteroids.onRoomClear"
        },
    },

    KRONOS = {
		type = "passive",
		id = Isaac.GetItemIdByName("Kronos"),
		gfx = "kronos.png",
		pool = {
			RoomType.ROOM_DEVIL,
			RoomType.ROOM_TREASURE,
			RoomType.ROOM_SHOP
		},
		quality = 4,
		shopprice = 30,
		devilprice = 2,
		tags = "offensive",
		cache = "damage firedelay",
		flag = "negative",
        origin = { id = CollectibleType.COLLECTIBLE_BFFS, type = "collectible" },
		script = "scripts/items/collectibles/kronos",
		callbacks = {
			postPlayerUpdate = "kronos.onPlayerUpdate",
			evaluateCache = "kronos.onEvaluateCache",
			gameStarted = "kronos.onGameStarted",
            familiarUpdate = "kronos.onFamiliarUpdate",
            fireTear = "kronos.onFireTear",
            entityTakeDmg = "kronos.onEntityTakeDamage",
            postEntityTakeDmg = "kronos.onPostEntityTakeDamage",
            postNewRoom = "kronos.onNewRoom",
            postNewLevel = "kronos.onNewLevel",
            postRoomClear = "kronos.onRoomClear",
            prePlayerCollision = "kronos.onPrePlayerCollision",
            postUpdate = "kronos.onPostUpdate",
            postRender = "kronos.onPostRender"
		},
		synergies = {
            [{ id = CollectibleType.COLLECTIBLE_TWISTED_PAIR, type = "collectible" }] = "twisted_pair",
            [{ id = CollectibleType.COLLECTIBLE_SUCCUBUS, type = "collectible" }] = "succubus",
            [{ id = CollectibleType.COLLECTIBLE_INCUBUS, type = "collectible" }] = "incubus",
            [{ id = CollectibleType.COLLECTIBLE_SERAPHIM, type = "collectible" }] = "seraphim",
            [{ id = CollectibleType.COLLECTIBLE_ROBO_BABY, type = "collectible" }] = "robo_baby",
            [{ id = CollectibleType.COLLECTIBLE_ROBO_BABY_2, type = "collectible" }] = "robo_baby_2",
            [{ id = CollectibleType.COLLECTIBLE_BLUE_BABYS_ONLY_FRIEND, type = "collectible" }] = "blue_babys_only_friend",
            [{ id = CollectibleType.COLLECTIBLE_LIL_BRIMSTONE, type = "collectible" }] = "lil_brimstone",
            [{ id = CollectibleType.COLLECTIBLE_BOBS_BRAIN, type = "collectible" }] = "bobs_brain",
            [{ id = CollectibleType.COLLECTIBLE_LIL_MONSTRO, type = "collectible" }] = "lil_monstro",
            [{ id = CollectibleType.COLLECTIBLE_LIL_HAUNT, type = "collectible" }] = "lil_haunt",
            [{ id = CollectibleType.COLLECTIBLE_BLOOD_PUPPY, type = "collectible" }] = "blood_puppy",
            [{ id = CollectibleType.COLLECTIBLE_ANGELIC_PRISM, type = "collectible" }] = "angelic_prism",
            [{ id = CollectibleType.COLLECTIBLE_BOT_FLY, type = "collectible" }] = "bot_fly",
            [{ id = CollectibleType.COLLECTIBLE_FREEZER_BABY, type = "collectible" }] = "freezer_baby",
            [{ id = CollectibleType.COLLECTIBLE_LIL_ABADDON, type = "collectible" }] = "lil_abaddon",
            [{ id = CollectibleType.COLLECTIBLE_MULTIDIMENSIONAL_BABY, type = "collectible" }] = "multidimensional_baby",
            [{ id = CollectibleType.COLLECTIBLE_HARLEQUIN_BABY, type = "collectible" }] = "harlequin_baby",
            [{ id = CollectibleType.COLLECTIBLE_BROTHER_BOBBY, type = "collectible" }] = "brother_bobby",
            [{ id = CollectibleType.COLLECTIBLE_DEMON_BABY, type = "collectible" }] = "demon_baby",
            [{ id = CollectibleType.COLLECTIBLE_LITTLE_GISH, type = "collectible" }] = "little_gish",
            [{ id = CollectibleType.COLLECTIBLE_LIL_LOKI, type = "collectible" }] = "lil_loki",
            [{ id = CollectibleType.COLLECTIBLE_GHOST_BABY, type = "collectible" }] = "ghost_baby",
            [{ id = CollectibleType.COLLECTIBLE_ROTTEN_BABY, type = "collectible" }] = "rotten_baby",
            [{ id = CollectibleType.COLLECTIBLE_LITTLE_STEVEN, type = "collectible" }] = "little_steven",
            [{ id = CollectibleType.COLLECTIBLE_RAINBOW_BABY, type = "collectible" }] = "rainbow_baby",
            [{ id = CollectibleType.COLLECTIBLE_GUARDIAN_ANGEL, type = "collectible" }] = "guardian_angel",
            [{ id = CollectibleType.COLLECTIBLE_CENSER, type = "collectible" }] = "censer",
            [{ id = CollectibleType.COLLECTIBLE_LEECH, type = "collectible" }] = "leech",
            [{ id = CollectibleType.COLLECTIBLE_BOMB_BAG, type = "collectible" }] = "bomb_bag",
            [{ id = CollectibleType.COLLECTIBLE_DARK_BUM, type = "collectible" }] = "dark_bum",
            [{ id = CollectibleType.COLLECTIBLE_KEY_BUM, type = "collectible" }] = "key_bum",
            [{ id = CollectibleType.COLLECTIBLE_ABEL, type = "collectible" }] = "abel",
            [{ id = CollectibleType.COLLECTIBLE_STAR_OF_BETHLEHEM, type = "collectible" }] = "star_of_bethlehem",
            [{ id = CollectibleType.COLLECTIBLE_FARTING_BABY, type = "collectible" }] = "farting_baby",
            [{ id = CollectibleType.COLLECTIBLE_SAMSONS_CHAINS, type = "collectible" }] = "samsons_chains",
            [{ id = CollectibleType.COLLECTIBLE_FINGER, type = "collectible" }] = "finger",
            [{ id = CollectibleType.COLLECTIBLE_LITTLE_CHAD, type = "collectible" }] = "little_chad",
            [{ id = CollectibleType.COLLECTIBLE_SACK_OF_PENNIES, type = "collectible" }] = "sack_of_pennies",
            [{ id = CollectibleType.COLLECTIBLE_SACK_OF_SACKS, type = "collectible" }] = "sack_of_sacks",
            [{ id = CollectibleType.COLLECTIBLE_CHARGED_BABY, type = "collectible" }] = "charged_baby",
            [{ id = CollectibleType.COLLECTIBLE_YO_LISTEN, type = "collectible" }] = "yo_listen",
            [{ id = CollectibleType.COLLECTIBLE_DADDY_LONGLEGS, type = "collectible" }] = "daddy_longlegs",
            [{ id = CollectibleType.COLLECTIBLE_SISTER_MAGGY, type = "collectible" }] = "sister_maggy",
            [{ id = CollectibleType.COLLECTIBLE_LITTLE_CHUBBY, type = "collectible" }] = "little_chubby",
            [{ id = CollectibleType.COLLECTIBLE_BIG_CHUBBY, type = "collectible" }] = "big_chubby",
            [{ id = CollectibleType.COLLECTIBLE_PEEPER, type = "collectible" }] = "peeper",
            [{ id = CollectibleType.COLLECTIBLE_BBF, type = "collectible" }] = "bbf",
            [{ id = CollectibleType.COLLECTIBLE_FATES_REWARD, type = "collectible" }] = "fates_reward",
            [{ id = CollectibleType.COLLECTIBLE_LIL_GURDY, type = "collectible" }] = "lil_gurdy",
            [{ id = CollectibleType.COLLECTIBLE_BUMBO, type = "collectible" }] = "bumbo",
            [{ id = CollectibleType.COLLECTIBLE_SPIDER_MOD, type = "collectible" }] = "spider_mod",
            [{ id = CollectibleType.COLLECTIBLE_DEPRESSION, type = "collectible" }] = "depression",
            [{ id = CollectibleType.COLLECTIBLE_KING_BABY, type = "collectible" }] = "king_baby",
            [{ id = CollectibleType.COLLECTIBLE_ACID_BABY, type = "collectible" }] = "acid_baby",
            [{ id = CollectibleType.COLLECTIBLE_JAW_BONE, type = "collectible" }] = "jaw_bone",
            [{ id = CollectibleType.COLLECTIBLE_BOILED_BABY, type = "collectible" }] = "boiled_baby",
            [{ id = CollectibleType.COLLECTIBLE_LIL_DUMPY, type = "collectible" }] = "lil_dumpy",
            [{ id = CollectibleType.COLLECTIBLE_FRUITY_PLUM, type = "collectible" }] = "fruity_plum",
            [{ id = CollectibleType.COLLECTIBLE_7_SEALS, type = "collectible" }] = "7_seals",
            [{ id = CollectibleType.COLLECTIBLE_JUICY_SACK, type = "collectible" }] = "juicy_sack",
            [{ id = CollectibleType.COLLECTIBLE_SISSY_LONGLEGS, type = "collectible" }] = "sissy_longlegs",
            [{ id = CollectibleType.COLLECTIBLE_INTRUDER, type = "collectible" }] = "intruder",
            [{ id = CollectibleType.COLLECTIBLE_WORM_FRIEND, type = "collectible" }] = "worm_friend",
            [{ id = CollectibleType.COLLECTIBLE_HALO_OF_FLIES, type = "collectible" }] = "halo_of_flies",
            [{ id = CollectibleType.COLLECTIBLE_DISTANT_ADMIRATION, type = "collectible" }] = "distant_admiration",
            [{ id = CollectibleType.COLLECTIBLE_CUBE_OF_MEAT, type = "collectible" }] = "cube_of_meat",
            [{ id = CollectibleType.COLLECTIBLE_FOREVER_ALONE, type = "collectible" }] = "forever_alone",
            [{ id = CollectibleType.COLLECTIBLE_SACRIFICIAL_DAGGER, type = "collectible" }] = "sacrificial_dagger",
            [{ id = CollectibleType.COLLECTIBLE_GUPPYS_HAIRBALL, type = "collectible" }] = "guppys_hairball",
            [{ id = CollectibleType.COLLECTIBLE_GUILLOTINE, type = "collectible" }] = "guillotine",
            [{ id = CollectibleType.COLLECTIBLE_BALL_OF_BANDAGES, type = "collectible" }] = "ball_of_bandages",
            [{ id = CollectibleType.COLLECTIBLE_SMART_FLY, type = "collectible" }] = "smart_fly",
            [{ id = CollectibleType.COLLECTIBLE_BEST_BUD, type = "collectible" }] = "best_bud",
            [{ id = CollectibleType.COLLECTIBLE_BIG_FAN, type = "collectible" }] = "big_fan",
            [{ id = CollectibleType.COLLECTIBLE_PUNCHING_BAG, type = "collectible" }] = "punching_bag",
            [{ id = CollectibleType.COLLECTIBLE_SWORN_PROTECTOR, type = "collectible" }] = "sworn_protector",
            [{ id = CollectibleType.COLLECTIBLE_FRIEND_ZONE, type = "collectible" }] = "friend_zone",
            [{ id = CollectibleType.COLLECTIBLE_LOST_FLY, type = "collectible" }] = "lost_fly",
            [{ id = CollectibleType.COLLECTIBLE_HUSHY, type = "collectible" }] = "hushy",
            [{ id = CollectibleType.COLLECTIBLE_MOMS_RAZOR, type = "collectible" }] = "moms_razor",
            [{ id = CollectibleType.COLLECTIBLE_ANGRY_FLY, type = "collectible" }] = "angry_fly",
            [{ id = CollectibleType.COLLECTIBLE_LEPROSY, type = "collectible" }] = "leprosy",
            [{ id = CollectibleType.COLLECTIBLE_SLIPPED_RIB, type = "collectible" }] = "slipped_rib",
            [{ id = CollectibleType.COLLECTIBLE_POINTY_RIB, type = "collectible" }] = "pointy_rib",
            [{ id = CollectibleType.COLLECTIBLE_PSY_FLY, type = "collectible" }] = "psy_fly",
            [{ id = CollectibleType.COLLECTIBLE_TINYTOMA, type = "collectible" }] = "tinytoma",
            [{ id = CollectibleType.COLLECTIBLE_HEADLESS_BABY, type = "collectible" }] = "headless_baby",
            [{ id = CollectibleType.COLLECTIBLE_CAINS_OTHER_EYE, type = "collectible" }] = "cains_other_eye",
            [{ id = CollectibleType.COLLECTIBLE_PAPA_FLY, type = "collectible" }] = "papa_fly",
            [{ id = CollectibleType.COLLECTIBLE_SHADE, type = "collectible" }] = "shade",
            [{ id = CollectibleType.COLLECTIBLE_OBSESSED_FAN, type = "collectible" }] = "obsessed_fan",
            [{ id = CollectibleType.COLLECTIBLE_GEMINI, type = "collectible" }] = "gemini",
            [{ id = CollectibleType.COLLECTIBLE_CUBE_BABY, type = "collectible" }] = "cube_baby",
            [{ id = CollectibleType.COLLECTIBLE_LIL_SPEWER, type = "collectible" }] = "lil_spewer",
            [{ id = CollectibleType.COLLECTIBLE_GB_BUG, type = "collectible" }] = "gb_bug",
            [{ id = CollectibleType.COLLECTIBLE_BUM_FRIEND, type = "collectible" }] = "bum_friend",
            [{ id = CollectibleType.COLLECTIBLE_LIL_CHEST, type = "collectible" }] = "lil_chest",
            [{ id = CollectibleType.COLLECTIBLE_RELIC, type = "collectible" }] = "relic",
            [{ id = CollectibleType.COLLECTIBLE_MYSTERY_SACK, type = "collectible" }] = "mystery_sack",
            [{ id = CollectibleType.COLLECTIBLE_RUNE_BAG, type = "collectible" }] = "rune_bag",
            [{ id = CollectibleType.COLLECTIBLE_PASCHAL_CANDLE, type = "collectible" }] = "paschal_candle",
            [{ id = CollectibleType.COLLECTIBLE_HOLY_WATER, type = "collectible" }] = "holy_water",
            [{ id = CollectibleType.COLLECTIBLE_DRY_BABY, type = "collectible" }] = "dry_baby",
            [{ id = CollectibleType.COLLECTIBLE_MILK, type = "collectible" }] = "milk",
            [{ id = CollectibleType.COLLECTIBLE_BIRD_CAGE, type = "collectible" }] = "bird_cage",
            [{ id = CollectibleType.COLLECTIBLE_MYSTERY_EGG, type = "collectible" }] = "mystery_egg",
            [{ id = CollectibleType.COLLECTIBLE_MY_SHADOW, type = "collectible" }] = "my_shadow",
            [{ id = CollectibleType.COLLECTIBLE_HALLOWED_GROUND, type = "collectible" }] = "hallowed_ground",
            [{ id = CollectibleType.COLLECTIBLE_LOST_SOUL, type = "collectible" }] = "lost_soul",
            [{ id = CollectibleType.COLLECTIBLE_BLOODSHOT_EYE, type = "collectible" }] = "bloodshot_eye",
            [{ id = CollectibleType.COLLECTIBLE_MONGO_BABY, type = "collectible" }] = "mongo_baby",
            [{ id = CollectibleType.COLLECTIBLE_BUDDY_IN_A_BOX, type = "collectible" }] = "buddy_in_a_box",
            [{ id = CollectibleType.COLLECTIBLE_LIL_DELIRIUM, type = "collectible" }] = "lil_delirium",
            [{ id = CollectibleType.COLLECTIBLE_BOX_OF_FRIENDS, type = "collectible" }] = "box_of_friends",
            [{ id = CollectibleType.COLLECTIBLE_MONSTER_MANUAL, type = "collectible" }] = "monster_manual",
            [{ id = CollectibleType.COLLECTIBLE_SACRIFICIAL_ALTAR, type = "collectible" }] = "sacrificial_altar",
            [{ id = TrinketType.TRINKET_THE_TWINS, type = "trinket" }] = "trinket_the_twins",
            -- Blacklisted items
            [{ id = CollectibleType.COLLECTIBLE_1UP, type = "collectible" }] = "1up",
            [{ id = CollectibleType.COLLECTIBLE_ISAACS_HEART, type = "collectible" }] = "isaacs_heart",
            [{ id = CollectibleType.COLLECTIBLE_DEAD_CAT, type = "collectible" }] = "dead_cat",
            [{ id = CollectibleType.COLLECTIBLE_KEY_PIECE_1, type = "collectible" }] = "key_piece_1",
            [{ id = CollectibleType.COLLECTIBLE_KEY_PIECE_2, type = "collectible" }] = "key_piece_2",
            [{ id = CollectibleType.COLLECTIBLE_KNIFE_PIECE_1, type = "collectible" }] = "knife_piece_1",
            [{ id = CollectibleType.COLLECTIBLE_KNIFE_PIECE_2, type = "collectible" }] = "knife_piece_2",
            [{ id = CollectibleType.COLLECTIBLE_DAMOCLES_PASSIVE, type = "collectible" }] = "damocles_passive",
            [{ id = CollectibleType.COLLECTIBLE_STRAW_MAN, type = "collectible" }] = "straw_man",
            [{ id = CollectibleType.COLLECTIBLE_BLOOD_OATH, type = "collectible" }] = "blood_oath",
        }
	},
    APPRAISAL_CERTIFICATE = {
        type = "active",
        id = Isaac.GetItemIdByName("Appraisal Certificate"),
        pool = {
            RoomType.ROOM_SHOP,
            RoomType.ROOM_SECRET,
        },
        quality = 3,
        tags = "offensive",
        cache = "",
        hidden = false,
        shopprice = 20,
        devilprice = 2,
        maxcharges = 0,
        gfx = "appraisal_certificate.png",
        origin = { id = CollectibleType.COLLECTIBLE_DEATH_CERTIFICATE, type = "collectible" },
        flag = "neutral",
        script = "scripts/items/collectibles/appraisal_certificate",
        callbacks = {
            use = "appraisal.onUseItem",
            preUseItem = "appraisal.onPreUseItem",
            inputAction = "appraisal.onInputAction",
        },
        synergies = {
            [{ type = "trinket", name = "Atropos" }] = "atropos"
        },
    },
    MONEY_TEAR = {
        type = "passive",
        id = Isaac.GetItemIdByName("Money = Tear"),
        stackable = true, -- copies stack: Conch Pearl may roll it again
        pool = {
            RoomType.ROOM_TREASURE,
            RoomType.ROOM_SHOP,
            RoomType.ROOM_ANGEL,
        },
        gfx = "money_tear.png",
        tags = "offensive",
        cache = "firedelay",
        quality = 4,
		origin = { id = CollectibleType.COLLECTIBLE_MONEY_EQUALS_POWER, type = "collectible" },
        flag = "positive",
        shopprice = 20,
        script = "scripts/items/collectibles/money_tear",
        callbacks = {
            gameStarted = "moneytear.onGameStarted",
            update = "moneytear.onUpdate"
        }
    },
    UTILITY_BELT = {
        type = "passive",
        id = Isaac.GetItemIdByName("Utility Belt"),
        pool = {
            RoomType.ROOM_TREASURE,
            RoomType.ROOM_SHOP
        },
        gfx = "utility_belt.png",
        tags = "utility",
        quality = 3,
        origin = { id = CollectibleType.COLLECTIBLE_BELT, type = "collectible" },
        flag = "positive",
        shopprice = 15,
        devilprice = 1,
        script = "scripts/items/collectibles/utility_belt",
        callbacks = {
            postPlayerUpdate = "utilitybelt.onPlayerUpdate",
            gameStarted = "utilitybelt.onGameStarted",
            newLevel = "utilitybelt.onNewLevel",
        },
        synergies = {
            [{ id = CollectibleType.COLLECTIBLE_BOOK_OF_VIRTUES, type = "collectible" }] = "book_of_virtues",
            [{ id = CollectibleType.COLLECTIBLE_D_INFINITY, type = "collectible" }] = "d_infinity",
            [{ id = CollectibleType.COLLECTIBLE_BLANK_CARD, type = "collectible" }] = "blank_card",
            [{ id = CollectibleType.COLLECTIBLE_PLACEBO, type = "collectible" }] = "placebo",
            [{ id = CollectibleType.COLLECTIBLE_CLEAR_RUNE, type = "collectible" }] = "clear_rune",
            [{ id = CollectibleType.COLLECTIBLE_GLOWING_HOUR_GLASS, type = "collectible" }] = "glowing_hour_glass",
            [{ id = CollectibleType.COLLECTIBLE_JAR_OF_WISPS, type = "collectible" }] = "jar_of_wisps",
        }
    },
    SEALED_DEMON_SWORD = {
        type = "passive",
        id = Isaac.GetItemIdByName("Sealed Demon Sword"),
        stackable = true, -- copies stack: Conch Pearl may roll it again
        pool = {
            RoomType.ROOM_DEVIL,
            RoomType.ROOM_CURSE
        },
        gfx = "sealed_demon_sword.png",
        tags = "offensive",
        cache = "speed",
        quality = 0,
        origin = { id = CollectibleType.COLLECTIBLE_RED_STEW, type = "collectible" },
        flag = "positive",
        shopprice = 10,
        devilprice = 1,
        script = "scripts/items/collectibles/sealed_demon_sword",
        callbacks = {
            evaluateCache = "sealeddemonsword.onEvaluateCache",
            postNPCDeath = "sealeddemonsword.onNPCDeath",
            update = "sealeddemonsword.onUpdate",
            postNewRoom = "sealeddemonsword.onNewRoom",
            gameStarted = "sealeddemonsword.onGameStarted",
        },
        synergies = {}
    },
    TYRFING = {
        type = "passive",
        id = Isaac.GetItemIdByName("Tyrfing"),
        stackable = true, -- copies stack (hidden, so Conch Pearl never rolls it)
        pool = {},
        gfx = "tyrfing.png",
        tags = "offensive",
        cache = "damage",
        quality = 4,
        hidden = true,
        origin = { type = "collectible", name = "Sealed Demon Sword" },
        flag = "negative",
        shopprice = 30,
        devilprice = 2,
        script = "scripts/items/collectibles/tyrfing",
        callbacks = {
            evaluateCache = "tyrfing.onEvaluateCache",
            postNPCDeath = "tyrfing.onNPCDeath",
            gameStarted = "tyrfing.onGameStarted",
        },
        synergies = {}
    },
    ICE_BREATH = {
        type = "passive",
        id = Isaac.GetItemIdByName("Ice Breath"),
        stackable = true, -- copies stack: Conch Pearl may roll it again
        pool = {
            RoomType.ROOM_SHOP,
            RoomType.ROOM_TREASURE
        },
        quality = 4,
        tags = "offensive",
        hidden = false,
        shopprice = 30,
        devilprice = 2,
        origin = { id = CollectibleType.COLLECTIBLE_CANDLE, type = "collectible" },
        flag = "positive",
        script = "scripts/items/collectibles/ice_breath",
        callbacks = {
            postPlayerUpdate = "icebreath.onPlayerUpdate",
            postEffectUpdate = "icebreath.onEffectUpdate",
            entityTakeDmg = "icebreath.onEntityTakeDamage",
            postEntityTakeDmg = "icebreath.onPostEntityTakeDamage",
            weaponFired = "icebreath.onWeaponFired"
            -- No spawn mode makes a tear (every flame is an effect), so the
            -- tear update/collision handlers are not registered: they would
            -- read every tear's data each update for nothing.
        }
    },
    FIRE_BREATH = {
        type = "passive",
        id = Isaac.GetItemIdByName("Fire Breath"),
        stackable = true, -- copies stack: Conch Pearl may roll it again
        pool = {
            RoomType.ROOM_SHOP,
            RoomType.ROOM_TREASURE
        },
        quality = 4,
        tags = "offensive",
        hidden = false,
        shopprice = 30,
        devilprice = 2,
        origin = { id = CollectibleType.COLLECTIBLE_RED_CANDLE, type = "collectible" },
        flag = "positive",
        script = "scripts/items/collectibles/fire_breath",
        callbacks = {
            postPlayerUpdate = "firebreath.onPlayerUpdate",
            weaponFired = "firebreath.onWeaponFired",
            postEffectUpdate = "firebreath.onEffectUpdate",
            postEntityTakeDmg = "firebreath.onPostEntityTakeDamage"
            -- No spawn mode makes a tear (every flame is an effect), so the
            -- tear update/collision handlers are not registered: they would
            -- read every tear's data each update for nothing.
        }
    },
    SOFLAM = {
        type = "passive",
        id = Isaac.GetItemIdByName("SOFLAM"),
        pool = {
            RoomType.ROOM_TREASURE,
            RoomType.ROOM_SHOP
        },
        quality = 4,
        tags = "offensive",
        cache = "weapon",
        hidden = false,
        shopprice = 25,
        devilprice = 2,
        origin = { id = CollectibleType.COLLECTIBLE_EPIC_FETUS, type = "collectible" },
        flag = "positive",
        script = "scripts/items/collectibles/soflam",
        callbacks = {
            evaluateCache = "soflam.onEvaluateCache",
            tearCollision = "soflam.onTearCollision",
            postEntityTakeDmg = "soflam.onPostEntityTakeDamage",
            update = "soflam.onUpdate",
            preSfxPlay = "soflam.onPreSfxPlay",
            postNewRoom = "soflam.onNewRoom",
            gameStarted = "soflam.onGameStarted"
        },
        synergies = {
            [{ id = CollectibleType.COLLECTIBLE_MR_MEGA, type = "collectible" }] = "mr_mega"
        }
    },
    TWO_FACED_PENNY = {
        type = "passive",
        id = Isaac.GetItemIdByName("Two Faced Penny"),
        stackable = true, -- copies stack: Conch Pearl may roll it again
        pool = {
            RoomType.ROOM_DEVIL,
            RoomType.ROOM_CURSE
        },
        gfx = "two_faced_penny.png",
        tags = "utility",
        quality = 4,
        origin = { id = CollectibleType.COLLECTIBLE_CROOKED_PENNY, type = "collectible" },
        flag = "positive",
        shopprice = 30,
        devilprice = 2,
        script = "scripts/items/collectibles/two_faced_penny",
        callbacks = {
            -- MC_POST_ADD_COLLECTIBLE is registered by the module at EARLY priority,
            -- and hits come through scripts/lib/player_hits.lua.
            postPlayerUpdate = "twofacedpenny.onPlayerUpdate",
            postNewLevel = "twofacedpenny.onNewFloor",
            gameStarted = "twofacedpenny.onGameStarted",
            preGameExit = "twofacedpenny.onPreGameExit"
        }
    },
    INF_D6 = {
        -- Console only: hidden, in no pool, numbered after the finished items.
        type = "active",
        id = Isaac.GetItemIdByName("Inf D6"),
        gfx = "inf_d6.png",
        tags = "utility",
        hidden = true,
        console = true,
        shopprice = 999,
        maxcharges = 0,
        quality = 0,
        chargetype = "normal",
        script = "scripts/items/collectibles/inf_d6",
        callbacks = {
            use = "infd6.onUse",
        }
    },

    SEVERED_OATH = {
        type = "active",
        id = Isaac.GetItemIdByName("Severed Oath"),
        pool = {
            RoomType.ROOM_TREASURE,
            RoomType.ROOM_SECRET,
            RoomType.ROOM_SHOP
        },
        quality = 3,
        tags = "utility",
        hidden = false,
        shopprice = 30,
        devilprice = 2,
        maxcharges = 8,
        chargetype = "normal",
        initcharge = 4,
        gfx = "severed_oath.png",
        origin = { id = CollectibleType.COLLECTIBLE_MEAT_CLEAVER, type = "collectible" },
        flag = "positive",
        script = "scripts/items/collectibles/severed_oath",
        callbacks = {
            use = "severedoath.onUseItem",
            update = "severedoath.onUpdate",
            gameStarted = "severedoath.onGameStarted",
            postNewRoom = "severedoath.onPostNewRoom",
            postPickupInit = "severedoath.onPostPickupInit",
            postPickupUpdate = "severedoath.onPostPickupUpdate",
            executeCmd = "severedoath.onExecuteCmd"
        },
    },
    -- Ceil / Round / Floor share scripts/items/collectibles/stat_rounding,
    -- which registers one late MC_EVALUATE_CACHE priority callback for all three.
    CEIL = {
        type = "passive",
        id = Isaac.GetItemIdByName("Ceil"),
        pool = {
            RoomType.ROOM_TREASURE,
            RoomType.ROOM_PLANETARIUM
        },
        quality = 4,
        tags = "offensive stars",
        cache = "speed firedelay damage range shotspeed luck",
        hidden = false,
        shopprice = 20,
        devilprice = 2,
        origin = { id = CollectibleType.COLLECTIBLE_LIBRA, type = "collectible" },
        flag = "positive",
        script = "scripts/items/collectibles/stat_rounding",
    },
    ROUND = {
        type = "passive",
        id = Isaac.GetItemIdByName("Round"),
        pool = {
            RoomType.ROOM_TREASURE,
            RoomType.ROOM_PLANETARIUM
        },
        quality = 3,
        tags = "offensive stars",
        cache = "speed firedelay damage range shotspeed luck",
        hidden = false,
        shopprice = 15,
        devilprice = 2,
        origin = { id = CollectibleType.COLLECTIBLE_LIBRA, type = "collectible" },
        flag = "neutral",
        script = "scripts/items/collectibles/stat_rounding",
        synergies = {
            [{ type = "collectible", name = "Ceil" }] = "ceil",
        },
    },
    FLOOR = {
        type = "passive",
        id = Isaac.GetItemIdByName("Floor"),
        pool = {
            RoomType.ROOM_TREASURE,
            RoomType.ROOM_PLANETARIUM
        },
        quality = 2,
        tags = "offensive stars",
        cache = "speed firedelay damage range shotspeed luck",
        hidden = false,
        shopprice = 15,
        devilprice = 1,
        origin = { id = CollectibleType.COLLECTIBLE_LIBRA, type = "collectible" },
        flag = "negative",
        script = "scripts/items/collectibles/stat_rounding",
        synergies = {
            [{ type = "collectible", name = "Ceil" }] = "ceil",
            [{ type = "collectible", name = "Round" }] = "round",
        },
    },

    REAL_EYES = {
        type = "passive",
        id = Isaac.GetItemIdByName("Real Eyes"),
        pool = { RoomType.ROOM_ANGEL },
        quality = 3,
        hidden = false,
        shopprice = 20,
        devilprice = 2,
        origin = { id = CollectibleType.COLLECTIBLE_GUPPYS_EYE, type = "collectible" },
        flag = "positive",
        script = "scripts/items/collectibles/real_eyes",
        callbacks = { postRender = "realeyes.onRender" },
    },

    AR_GLASSES = {
        type = "active",
        id = Isaac.GetItemIdByName("AR Glasses"),
        pool = { RoomType.ROOM_SHOP, RoomType.ROOM_SECRET },
        quality = 4, hidden = false, shopprice = 30, devilprice = 2,
        maxcharges = 12,
        chargetype = "normal",
        initcharge = 6,
        origin = { id = CollectibleType.COLLECTIBLE_GUPPYS_EYE, type = "collectible" },
        flag = "neutral",
        script = "scripts/items/collectibles/ar_glasses",
        callbacks = { use = "arglasses.onUseItem" },
    },

    HEMISPATIAL_NEGLECT = {
        type = "passive",
        id = Isaac.GetItemIdByName("Hemispatial Neglect"),
        stackable = true, -- copies stack: Conch Pearl may roll it again
        costume = "characters/conch_neglect_toggle.anm2",
        costume_priority = -1,
        pool = { RoomType.ROOM_DEVIL, RoomType.ROOM_CURSE },
        quality = 2, hidden = false, shopprice = 15, devilprice = 1,
        cache = "damage",
        origin = { id = CollectibleType.COLLECTIBLE_GUPPYS_EYE, type = "collectible" },
        flag = "negative",
        script = "scripts/items/collectibles/hemispatial_neglect",
        callbacks = {
            postPEffectUpdate = "hemispatialneglect.onPlayerUpdate",
            prePlayerRender = "hemispatialneglect.onPrePlayerRender",
            postNewRoom = "hemispatialneglect.resetVisual",
            postGameStarted = "hemispatialneglect.resetVisual",
            preGameExit = "hemispatialneglect.resetVisual",
            preModUnload = "hemispatialneglect.onUnload",
            evaluateTearHitParams = "hemispatialneglect.onTearParams",
            postTearInit = "hemispatialneglect.onTearInit",
            fireTear = "hemispatialneglect.onFireTear",
            preTearUpdate = "hemispatialneglect.onPreTearUpdate",
            postTearUpdate = "hemispatialneglect.onFireTear",
            preTearCollision = "hemispatialneglect.onTearCollision",
            postFireSplitTear = "hemispatialneglect.onSplitTear",
        },
    },

    CONCH_PEARL = {
        -- The Magic Conch's Sacred Orb: quality 0-1 never appear and quality 2
        -- becomes one of this mod's items 10% of the time.
        type = "passive",
        id = Isaac.GetItemIdByName("Conch Pearl"),
        stackable = true, -- each copy adds 10% to the conversion chance...
        stackCap = 10,    -- ...which every living player's copies reach together at ten
        stackShared = true,
        pool = { RoomType.ROOM_ANGEL, RoomType.ROOM_SECRET },
        quality = 4,
        tags = "summonable offensive nocantrip angel",
        hidden = false,
        shopprice = 30,
        devilprice = 2,
        origin = { id = CollectibleType.COLLECTIBLE_SACRED_ORB, type = "collectible" },
        flag = "positive",
        script = "scripts/items/collectibles/conch_pearl",
        callbacks = {
            preGetCollectible = "conchpearl.onPreGetCollectible",
            postGetCollectible = "conchpearl.onPostGetCollectible",
            postPickupInit = "conchpearl.onPickupInit",
            postUpdate = "conchpearl.onUpdate",
            postRender = "conchpearl.onRender",
            postNewRoom = "conchpearl.onNewRoom",
            postGameStarted = "conchpearl.reset",
            preGameExit = "conchpearl.reset",
            preModUnload = "conchpearl.reset",
        },
    },

    KIDS_MENU = {
        -- The Magic Conch's Binge Eater: a pedestal made while it is held cycles
        -- through a familiar item instead of food (user design 2026-11-07), a
        -- high ceiling beside Kronos rather than a synergy with it.
        type = "passive",
        id = Isaac.GetItemIdByName("Family Combo"),
        gfx = "kids_menu.png",
        pool = { RoomType.ROOM_SECRET },
        quality = 4,
        hidden = false,
        shopprice = 20,
        devilprice = 2,
        origin = { id = CollectibleType.COLLECTIBLE_BINGE_EATER, type = "collectible" },
        flag = "positive",
        script = "scripts/items/collectibles/kids_menu",
        callbacks = {
            gameStarted = "kidsmenu.onGameStarted",
            postNewRoom = "kidsmenu.onNewRoom",
            postPickupInit = "kidsmenu.onPickupInit",
            postPickupUpdate = "kidsmenu.onPickupUpdate",
            preGameExit = "kidsmenu.onGameExit",
        },
    },

    JANGSEUNG = {
        -- 장승: a pair of village guardians at every door into a special room, a
        -- hidden secret room's wall and the Red Key's way to the ultra secret room;
        -- in front of them no common enemy or enemy shot comes in, and a player
        -- standing there takes no damage.
        type = "passive",
        id = Isaac.GetItemIdByName("Jangseung"),
        gfx = "jangseung.png",
        pool = {
            RoomType.ROOM_ANGEL,
            RoomType.ROOM_TREASURE
        },
        quality = 3,
        hidden = false,
        shopprice = 15,
        devilprice = 2,
        origin = { id = CollectibleType.COLLECTIBLE_GUARDIAN_ANGEL, type = "collectible" },
        flag = "positive",
        synergies = {
            -- With Door Stop: the door the player came in by gets a pair in every room.
            [{ id = TrinketType.TRINKET_DOOR_STOP, type = "trinket" }] = "trinket_door_stop",
        },
        script = "scripts/items/collectibles/jangseung",
        callbacks = {
            postUpdate = "jangseung.onUpdate",
            postNewRoom = "jangseung.onNewRoom",
            gameStarted = "jangseung.onGameStarted",
            preGameExit = "jangseung.onGameExit",
            preModUnload = "jangseung.onModUnload"
        },
    },
    CONCH_CERTIFICATE = {
        -- 소라 증명서: console only, like Inf D6 (hidden, in no pool, numbered
        -- with the console items). The real Death Certificate opens its rooms,
        -- whose pedestals then hold only this mod's collectibles and trinkets,
        -- in ID order from the first slot (user design 2026-11-11).
        type = "active",
        id = Isaac.GetItemIdByName("Conch Certificate"),
        gfx = "conch_certificate.png",
        tags = "utility",
        hidden = true,
        console = true,
        shopprice = 999,
        maxcharges = 0,
        quality = 0,
        script = "scripts/items/collectibles/conch_certificate",
        callbacks = {
            preUseItem = "conchCertificate.onPreUseItem",
            use = "conchCertificate.onUseItem",
            gameStarted = "conchCertificate.onGameStarted",
            preGameExit = "conchCertificate.onPreGameExit",
            postNewLevel = "conchCertificate.onPostNewLevel",
        },
    },
    JEON_WOOCHI = {
        -- 전우치, the righteous thief of 『전우치전』 (user design 2026-11-13):
        -- each copy, the moment it is picked up, steals the missing items of the
        -- transformation its holder is closest to and leaves them as pedestals.
        type = "passive",
        id = Isaac.GetItemIdByName("Jeon Woo-chi"),
        stackable = true, -- every copy picked up steals again
        gfx = "jeon_woochi.png",
        pool = {
            RoomType.ROOM_TREASURE,
            RoomType.ROOM_SECRET
        },
        quality = 3,
        hidden = false,
        shopprice = 15,
        devilprice = 2,
        origin = { id = CollectibleType.COLLECTIBLE_THE_WIZ, type = "collectible" },
        flag = "positive",
        script = "scripts/items/collectibles/jeon_woochi",
        callbacks = {
            postAddCollectible = "jeonwoochi.onAddCollectible",
            postNewRoom = "jeonwoochi.onNewRoom",
            gameStarted = "jeonwoochi.onGameStarted",
            preGameExit = "jeonwoochi.onGameExit",
            preModUnload = "jeonwoochi.onModUnload",
        },
    },
    LANDMINE = {
        -- 지뢰 (user design 2026-11-15, reworked 2026-11-25 and 2026-11-27): +40
        -- range, x0.33 damage, -0.2 tears, attacks locked to tears, and every
        -- tear of the holder's scatters mines 3 times (+1 per 5 luck, no cap),
        -- one mine at a time per copy held, refilling after it runs out;
        -- whatever steps on a mine sets it off, it never hurts a player, and its
        -- fake explosion carries the holder's bomb flags (the synergies below).
        type = "passive",
        stackable = true,
        id = Isaac.GetItemIdByName("Landmine"),
        gfx = "landmine.png",
        tags = "offensive",
        cache = "damage firedelay shotspeed range weapon",
        -- The items whose weapon its tears replace (EID's "Overridden by" lines;
        -- `cb test landmine weapon_items` checks each in game). Monstro's Lung,
        -- Ludovico and C Section shoot tears, so they keep their weapons.
        eidOverrides = { "TECHNOLOGY", "DR_FETUS", "MOMS_KNIFE", "BRIMSTONE", "EPIC_FETUS",
            "TECH_X", "SPIRIT_SWORD" },
        -- Mjolnir's weapon wins over the mine tears (it overrides Landmine), so
        -- none of these lines hold while it is held; Mjolnir's own say what goes.
        eidOverridesUnless = { "own:MJOLNIR" },
        pool = {
            RoomType.ROOM_TREASURE
        },
        quality = 3,
        hidden = false,
        shopprice = 15,
        devilprice = 2,
        origin = { id = CollectibleType.COLLECTIBLE_IPECAC, type = "collectible" },
        flag = "neutral",
        script = "scripts/items/collectibles/landmine",
        -- Bomb items whose flags its mines carry (`cb test landmine bomb_synergies`).
        synergies = {
            [{ id = CollectibleType.COLLECTIBLE_BOMBER_BOY, type = "collectible" }] = "bomber_boy",
            [{ id = CollectibleType.COLLECTIBLE_HOT_BOMBS, type = "collectible" }] = "hot_bombs",
            [{ id = CollectibleType.COLLECTIBLE_BOBS_CURSE, type = "collectible" }] = "bobs_curse",
            [{ id = CollectibleType.COLLECTIBLE_SAD_BOMBS, type = "collectible" }] = "sad_bombs",
            [{ id = CollectibleType.COLLECTIBLE_SCATTER_BOMBS, type = "collectible" }] = "scatter_bombs",
            [{ id = CollectibleType.COLLECTIBLE_BRIMSTONE_BOMBS, type = "collectible" }] = "brimstone_bombs",
            [{ id = CollectibleType.COLLECTIBLE_GHOST_BOMBS, type = "collectible" }] = "ghost_bombs",
            [{ id = CollectibleType.COLLECTIBLE_STICKY_BOMBS, type = "collectible" }] = "sticky_bombs",
            [{ id = CollectibleType.COLLECTIBLE_BUTT_BOMBS, type = "collectible" }] = "butt_bombs",
            [{ id = CollectibleType.COLLECTIBLE_NANCY_BOMBS, type = "collectible" }] = "nancy_bombs",
            [{ id = CollectibleType.COLLECTIBLE_BOBBY_BOMB, type = "collectible" }] = "bobby_bomb",
        },
        callbacks = {
            postUpdate = "landmine.onUpdate",
            evaluateCache = "landmine.onEvaluateCache",
            postNewRoom = "landmine.onNewRoom",
            gameStarted = "landmine.onGameStarted",
            preGameExit = "landmine.onGameExit",
            preModUnload = "landmine.onModUnload",
        },
    },
    UNDERDOG = {
        -- 언더독 (user design 2026-11-15): every collectible held gives one
        -- stat by its quality: 0 damage up, 1 tears up, 2 range up, 3 luck
        -- down, 4 speed down. Sacred Orb's neutral answer: the orb throws
        -- low-quality items away, this one feeds on them. Copies stack: n
        -- copies give n times the stats and raise its pool weights to the
        -- power n (user decision 2026-11-21).
        type = "passive",
        id = Isaac.GetItemIdByName("Underdog"),
        stackable = true,
        gfx = "underdog.png",
        tags = "offensive",
        cache = "damage firedelay range luck speed",
        pool = {
            RoomType.ROOM_TREASURE
        },
        quality = 2,
        hidden = false,
        shopprice = 15,
        devilprice = 2,
        origin = { id = CollectibleType.COLLECTIBLE_SACRED_ORB, type = "collectible" },
        flag = "neutral",
        script = "scripts/items/collectibles/underdog",
        callbacks = {
            postPEffectUpdate = "underdog.onPlayerUpdate",
            evaluateCache = "underdog.onEvaluateCache",
            gameStarted = "underdog.onGameStarted",
            preGameExit = "underdog.onGameExit",
        },
    },
    JOBS_BLESSING = {
        -- 욥의 축복 (user design 2026-11-18): Damocles' riches for what is
        -- acquired; its sword uses the R Key instead of killing (2026-12-08).
        -- Everything its holder acquires comes as many times as the copies of
        -- it held, never fewer than twice (stacking: user decision 2026-12-14):
        -- new passives and familiars, every trinket absorption, the numbers
        -- every pickup absorbed on touch adds, and every heal; nothing is
        -- spawned. Only actives, cards, runes and pills stay single.
        type = "passive",
        id = Isaac.GetItemIdByName("Job's Blessing"),
        gfx = "jobs_blessing.png",
        tags = "utility",
        pool = {
            RoomType.ROOM_ANGEL
        },
        quality = 4,
        hidden = false,
        shopprice = 30,
        devilprice = 2,
        origin = { id = CollectibleType.COLLECTIBLE_DAMOCLES, type = "collectible" },
        flag = "positive",
        stackable = true,
        script = "scripts/items/collectibles/jobs_blessing",
        callbacks = {
            postPEffectUpdate = "jobsblessing.onPlayerUpdate",
            evaluateCache = "jobsblessing.onEvaluateCache",
            postUpdate = "jobsblessing.onUpdate",
            postNewRoom = "jobsblessing.onNewRoom",
            gameStarted = "jobsblessing.onGameStarted",
            preGameExit = "jobsblessing.onGameExit",
        },
    },
    AGING_CURVE = {
        -- 에이징 커브 (user decision 2026-11-24): Growth Hormones' neutral
        -- answer. A prime at pickup spent one room cleared at a time (user
        -- change 2026-12-01: damage +10, tears +5, range +5, speed and shot
        -- speed +1.0): every stat but luck falls by the same step a
        -- room, nothing after 50 rooms and below it after (the engine's own
        -- floors stop it); luck rises 0.1 a room from 20 rooms. Each copy
        -- counts its own rooms; with Infant Regression the clock runs back.
        type = "passive",
        id = Isaac.GetItemIdByName("Aging Curve"),
        stackable = true,
        gfx = "aging_curve.png",
        tags = "offensive",
        cache = "damage firedelay speed range shotspeed luck",
        pool = {
            RoomType.ROOM_TREASURE,
            RoomType.ROOM_BOSS
        },
        quality = 3,
        hidden = false,
        shopprice = 15,
        devilprice = 2,
        origin = { id = CollectibleType.COLLECTIBLE_GROWTH_HORMONES, type = "collectible" },
        flag = "neutral",
        script = "scripts/items/collectibles/aging_curve",
        callbacks = {
            evaluateCache = "agingCurve.onEvaluateCache",
            postRoomClear = "agingCurve.onRoomClear",
        },
    },
    CEREAL = {
        -- 시리얼 (user design 2026-11-24): Breakfast's positive answer. A use
        -- near a pedestal it may grind (or while an item is held up) breaks
        -- that item into the number cereal of its ID; a use otherwise opens a
        -- bowl in which the cereal put in make the item of that number for
        -- one milk. Every draw becomes Breakfast (milk), 50% with no milk and
        -- halved with each milk held.
        type = "active",
        id = Isaac.GetItemIdByName("Cereal"),
        gfx = "cereal.png",
        pool = { RoomType.ROOM_TREASURE, RoomType.ROOM_SHOP }, -- user decision 2026-11-24
        quality = 4,
        hidden = false,
        shopprice = 20,
        devilprice = 2,
        maxcharges = 0,
        origin = { id = CollectibleType.COLLECTIBLE_BREAKFAST, type = "collectible" },
        flag = "positive",
        script = "scripts/items/collectibles/cereal",
        callbacks = {
            use = "cereal.onUseItem",
            postUpdate = "cereal.onUpdate",
            postRender = "cereal.onRender",
            inputAction = "cereal.onInputAction",
            postNewRoom = "cereal.onNewRoom",
            postGameStarted = "cereal.reset",
            preGameExit = "cereal.reset",
        },
        synergies = {
            -- a Breakfast broken while held up drops three random digits
            [{ id = CollectibleType.COLLECTIBLE_BREAKFAST, type = "collectible" }] = "breakfast",
        },
    },
    RAINMAKERS_ROSE = {
        -- 레인메이커의 장미 (user design 2026-11-27): Depression's positive
        -- answer, an homage to the rose of the Rainmaker character mod. Homing
        -- tears fall from the sky every 5 / tears seconds for each copy, the
        -- copies' drops spread out like 진's storms; they take the form of the
        -- holder's attack; a hit brings down 25 at once; shot speed +0.2.
        type = "passive",
        id = Isaac.GetItemIdByName("Rose of the Rainmaker"),
        stackable = true,
        gfx = "rainmakers_rose.png",
        tags = "offensive",
        cache = "shotspeed",
        pool = { RoomType.ROOM_TREASURE }, -- Depression's pool
        quality = 3,
        hidden = false,
        shopprice = 15,
        devilprice = 2,
        origin = { id = CollectibleType.COLLECTIBLE_DEPRESSION, type = "collectible" },
        flag = "positive",
        script = "scripts/items/collectibles/rainmakers_rose",
        synergies = {
            -- 진's storm: while a living player holds it, the rain falls twice over.
            [{ type = "collectible", name = "Dragon" }] = "dragon",
            -- The rain takes the form of the holder's attack.
            [{ id = CollectibleType.COLLECTIBLE_BRIMSTONE, type = "collectible" }] = "brimstone",
            [{ id = CollectibleType.COLLECTIBLE_TECHNOLOGY, type = "collectible" }] = "technology",
            [{ id = CollectibleType.COLLECTIBLE_TECH_X, type = "collectible" }] = "tech_x",
            [{ id = CollectibleType.COLLECTIBLE_DR_FETUS, type = "collectible" }] = "dr_fetus",
            [{ id = CollectibleType.COLLECTIBLE_EPIC_FETUS, type = "collectible" }] = "epic_fetus",
            [{ id = CollectibleType.COLLECTIBLE_MOMS_KNIFE, type = "collectible" }] = "moms_knife",
            [{ id = CollectibleType.COLLECTIBLE_SPIRIT_SWORD, type = "collectible" }] = "spirit_sword",
            [{ id = CollectibleType.COLLECTIBLE_C_SECTION, type = "collectible" }] = "c_section",
        },
        callbacks = {
            postUpdate = "rainmakersRose.onUpdate",
            postRender = "rainmakersRose.onRender",
            postRoomRenderEntities = "rainmakersRose.onRoomRender",
            evaluateCache = "rainmakersRose.onEvaluateCache",
            postNewRoom = "rainmakersRose.reset",
            postGameStarted = "rainmakersRose.reset",
            preGameExit = "rainmakersRose.reset",
        },
    },

    GIVEAWAY = {
        -- 무료 배포 (user design 2026-11-30): Steam Sale's positive answer, after
        -- a store's weekly free games. Each pickup for sale (shop items and
        -- devil deals) is given away free with chance 25% per copy, judged once
        -- by its own seed; a reroll keeps the giveaway, and it ends when the
        -- room is left.
        type = "passive",
        id = Isaac.GetItemIdByName("Giveaway"),
        stackable = true, -- every copy adds 25% to the chance...
        stackCap = 4,     -- ...which reaches 100% at four
        stackShared = true, -- every living player's copies count together
        gfx = "giveaway.png",
        tags = "summonable",
        pool = { RoomType.ROOM_SHOP }, -- Steam Sale's pool
        quality = 3,
        hidden = false,
        shopprice = 15,
        devilprice = 2,
        origin = { id = CollectibleType.COLLECTIBLE_STEAM_SALE, type = "collectible" },
        flag = "positive",
        script = "scripts/items/collectibles/giveaway",
        callbacks = {
            postPickupUpdate = "giveaway.onPickupUpdate",
            postPickupRender = "giveaway.onPickupRender",
            postEntityRemove = "giveaway.onEntityRemove",
            postNewRoom = "giveaway.reset",
            postGameStarted = "giveaway.reset",
            preGameExit = "giveaway.reset",
        },
    },
    INFANT_REGRESSION = {
        -- 유아 퇴행 (2026-12-01, the user's pair for Aging Curve): Binky's
        -- positive answer. Isaac regresses through child, toddler and newborn
        -- stages as he clears rooms (from the 25th and 50th room): tears
        -- x1.25/x1.6/x2, damage x0.9/x0.75/x0.6, smaller each stage. Copies
        -- change nothing. While Aging Curve is held too, its clock runs back a
        -- room for every room cleared.
        type = "passive",
        id = Isaac.GetItemIdByName("Infant Regression"),
        gfx = "infant_regression.png",
        tags = "summonable",
        cache = "firedelay damage size",
        pool = { RoomType.ROOM_BOSS }, -- Binky's pool
        quality = 3,
        hidden = false,
        shopprice = 15,
        devilprice = 2,
        origin = { id = CollectibleType.COLLECTIBLE_BINKY, type = "collectible" },
        flag = "positive",
        script = "scripts/items/collectibles/infant_regression",
        callbacks = {
            evaluateCache = "infantRegression.onEvaluateCache",
            postRoomClear = "infantRegression.onRoomClear",
            postUpdate = "infantRegression.onUpdate",
            postGameStarted = "infantRegression.onGameStarted",
        },
        synergies = {
            [{ type = "collectible", name = "Aging Curve" }] = "aging_curve",
        },
    },
    PATCH_NOTES = {
        -- 패치노트 (user design 2026-12-02): Dataminer's neutral answer. Every
        -- new floor brings a balance patch that adds up: two stats, each up
        -- (x1.2) or down (x0.8), luck included, or now and then a special
        -- patch (hotfix, big update, rollback, maintenance, intended, balance,
        -- season reset, bug fix). Copies change nothing.
        type = "passive",
        id = Isaac.GetItemIdByName("Patch Notes"),
        gfx = "patch_notes.png",
        tags = "summonable",
        pool = { RoomType.ROOM_TREASURE }, -- Dataminer's pool
        quality = 2,
        hidden = false,
        shopprice = 15,
        devilprice = 2,
        origin = { id = CollectibleType.COLLECTIBLE_DATAMINER, type = "collectible" },
        flag = "neutral",
        script = "scripts/items/collectibles/patch_notes",
        callbacks = {
            postNewLevel = "patchNotes.onNewLevel",
            postUpdate = "patchNotes.onUpdate",
            postGameStarted = "patchNotes.onGameStarted",
            preGameExit = "patchNotes.onGameExit",
        },
    },
    PLUNDER = {
        -- 약탈 (user design 2026-12-02): Steam Sale's negative answer. Shops
        -- stay as they are. A coin price the holder cannot pay takes every coin
        -- and brings Greed (health: coins short x their DPS x the item's quality); a heart
        -- deal that would leave them less health than its price is not paid and
        -- brings the Fallen (one for at most one heart, two above, each fifty
        -- times their damage) or, half the time, Satan alone. Winning hands the
        -- pickup over at once, with no other reward. Copies change nothing.
        type = "passive",
        id = Isaac.GetItemIdByName("Plunder"),
        gfx = "plunder.png",
        tags = "summonable",
        pool = { RoomType.ROOM_SHOP }, -- Steam Sale's pool
        quality = 2,
        hidden = false,
        shopprice = 15,
        devilprice = 2,
        origin = { id = CollectibleType.COLLECTIBLE_STEAM_SALE, type = "collectible" },
        flag = "negative",
        script = "scripts/items/collectibles/plunder",
        callbacks = {
            prePickupCollision = "plunder.onPickupCollision",
            preEntitySpawn = "plunder.onEntitySpawn",
            postPickupInit = "plunder.onPickupInit",
            postNPCInit = "plunder.onNpcInit",
            postRender = "plunder.onRender",
            postUpdate = "plunder.onUpdate",
            postNewRoom = "plunder.reset",
            postGameStarted = "plunder.reset",
            preGameExit = "plunder.reset",
        },
    },
    WAVE = {
        -- 파동 (user design 2026-12-12): Larynx's positive answer. Every tear
        -- becomes a sound wave (a fan up to 70 degrees) sweeping out to the
        -- holder's range at their shot speed, striking everything it reaches
        -- once, the tear's full damage at the source fading to nothing at the
        -- end; damage x0.4, tears x2, range x2 (2026-12-13). The tear itself
        -- rides along unseen and supplies the hit's damage source. REPENTOGON
        -- adds native tear collision effects and the primary weapon lock.
        type = "passive",
        id = Isaac.GetItemIdByName("Wave"),
        gfx = "wave.png",
        tags = "offensive",
        cache = "damage firedelay range weapon",
        -- The weapons the wave replaces (EID's "Overridden by" lines). Brimstone,
        -- Technology, Tech X, Monstro's Lung and Ludovico shape the wave instead
        -- (user decision 2026-12-13), so they are not listed.
        eidOverrides = { "DR_FETUS", "MOMS_KNIFE", "EPIC_FETUS", "SPIRIT_SWORD", "C_SECTION" },
        -- With Mjolnir the hammer is the weapon and the wave rides on it (Mjolnir
        -- sets its weapon after the wave's), so Epic Fetus and Mom's Knife work
        -- again; Mjolnir's own lines say what goes.
        eidOverridesUnless = { "own:MJOLNIR" },
        pool = { RoomType.ROOM_TREASURE }, -- Larynx's pool
        quality = 3,
        hidden = false,
        shopprice = 15,
        devilprice = 2,
        origin = { id = CollectibleType.COLLECTIBLE_LARYNX, type = "collectible" },
        flag = "positive",
        -- The items that shape the wave (user wording 2026-12-13, kept short);
        -- each is checked in game by a `cb test wave` case (item_test_wave.lua).
        synergies = {
            [{ id = CollectibleType.COLLECTIBLE_BRIMSTONE, type = "collectible" }] = "brimstone",
            [{ id = CollectibleType.COLLECTIBLE_TECHNOLOGY, type = "collectible" }] = "technology",
            [{ id = CollectibleType.COLLECTIBLE_TECH_X, type = "collectible" }] = "tech_x",
            [{ id = CollectibleType.COLLECTIBLE_TECHNOLOGY_ZERO, type = "collectible" }] = "technology_zero",
            [{ id = CollectibleType.COLLECTIBLE_LUDOVICO_TECHNIQUE, type = "collectible" }] = "ludovico_technique",
            [{ id = CollectibleType.COLLECTIBLE_MONSTROS_LUNG, type = "collectible" }] = "monstros_lung",
            [{ id = CollectibleType.COLLECTIBLE_SPOON_BENDER, type = "collectible" }] = "spoon_bender",
            [{ id = CollectibleType.COLLECTIBLE_TINY_PLANET, type = "collectible" }] = "tiny_planet",
            [{ id = CollectibleType.COLLECTIBLE_TRACTOR_BEAM, type = "collectible" }] = "tractor_beam",
            [{ id = CollectibleType.COLLECTIBLE_RUBBER_CEMENT, type = "collectible" }] = "rubber_cement",
            [{ id = CollectibleType.COLLECTIBLE_CONTINUUM, type = "collectible" }] = "continuum",
            [{ id = CollectibleType.COLLECTIBLE_MY_REFLECTION, type = "collectible" }] = "my_reflection",
            [{ id = CollectibleType.COLLECTIBLE_LOST_CONTACT, type = "collectible" }] = "lost_contact",
        },
        script = "scripts/items/collectibles/wave",
        callbacks = {
            postUpdate = "wave.onUpdate",
            evaluateCache = "wave.onEvaluateCache",
            postNewRoom = "wave.onNewRoom",
            gameStarted = "wave.onGameStarted",
            preGameExit = "wave.onGameExit",
            preModUnload = "wave.onModUnload",
        },
    },
    MJOLNIR = {
        -- 묠니르 (user design 2026-12-15): Holy Light's neutral answer, a
        -- Thor's hammer. The attack becomes the Forgotten's bone club drawn as
        -- a hammer; swings call lightning by chance, a throw plants the hammer
        -- in a paralysis field until an attack press calls it back, and the
        -- catch sends out a thunder ring. Copies grow the hammer and its damage.
        -- Its weapon change and multishot rule are registered in the module
        -- itself, at a late priority, so it wins over the other weapon items.
        type = "passive",
        id = Isaac.GetItemIdByName("Mjolnir"),
        stackable = true, -- every copy after the first: +25% hammer size and damage, no cap
        gfx = "mjolnir.png",
        tags = "offensive",
        -- The club makes the engine lengthen the attack delay (MaxFireDelay 10 -> 21
        -- on Isaac), so a gain or loss re-evaluates the fire delay with the weapon.
        cache = "firedelay weapon",
        -- What every item does with the hammer is a synergy line (user: "시너지
        -- 적는거 싹다적어줘"): the charged attacks it turns into the throw
        -- (`cb test mjolnir matrix`, `chargethrow`: Brimstone, Lung, Cursed Eye,
        -- Chocolate Milk, C Section), what rides on the swing and throw
        -- (`synergies`), multishot and the familiars' hammers. Only the weapons
        -- that go with nothing in their place stay overrides: Spirit Sword,
        -- 지뢰, which turns the bone off but is set before the club, so its
        -- mines never come, Dr. Fetus, whose bomb is taken away (user:
        -- "Dr. Fetus는 일단 무효화해줄수있나?"). C Section hands the hammer to its fetuses.
        -- Brimstone, Cursed Eye and Chocolate Milk: their charged attack goes,
        -- the charge is Mjolnir's own throw (user: "~에 의해 무효화라고 적어야할것들이
        -- 시너지로들어가있는게"; `cb test mjolnir matrix`). With 파동 Brimstone
        -- comes back as the waves' (the `wave` line). Technology also carries
        -- it in the tether and Tech X in the planted ring, hiding that override.
        eidOverrides = { "SPIRIT_SWORD", "own:LANDMINE", "DR_FETUS",
            { "BRIMSTONE", unless = { "own:WAVE", "TECHNOLOGY", "TECH_X" } }, "CURSED_EYE", "CHOCOLATE_MILK" },
        synergies = {
            [{ id = CollectibleType.COLLECTIBLE_C_SECTION, type = "collectible" }] = "c_section",
            [{ id = Isaac.GetItemIdByName("Wave"), type = "collectible" }] = "wave",
            [{ id = CollectibleType.COLLECTIBLE_EPIC_FETUS, type = "collectible" }] = "epic_fetus",
            [{ id = CollectibleType.COLLECTIBLE_FLAT_STONE, type = "collectible" }] = "flat_stone",
            [{ id = CollectibleType.COLLECTIBLE_LUDOVICO_TECHNIQUE, type = "collectible" }] = "ludovico_technique",
            [{ id = CollectibleType.COLLECTIBLE_INCUBUS, type = "collectible" }] = "incubus",
            [{ id = CollectibleType.COLLECTIBLE_TWISTED_PAIR, type = "collectible" }] = "twisted_pair",
            [{ id = CollectibleType.COLLECTIBLE_INNER_EYE, type = "collectible" }] = "inner_eye",
            [{ id = CollectibleType.COLLECTIBLE_MUTANT_SPIDER, type = "collectible" }] = "mutant_spider",
            [{ id = CollectibleType.COLLECTIBLE_20_20, type = "collectible" }] = "20_20",
            [{ id = CollectibleType.COLLECTIBLE_THE_WIZ, type = "collectible" }] = "the_wiz",
            [{ id = CollectibleType.COLLECTIBLE_MONSTROS_LUNG, type = "collectible" }] = "monstros_lung",
            [{ id = CollectibleType.COLLECTIBLE_TECHNOLOGY, type = "collectible" }] = "technology",
            [{ id = CollectibleType.COLLECTIBLE_TECH_X, type = "collectible" }] = "tech_x",
            [{ id = CollectibleType.COLLECTIBLE_TECHNOLOGY_2, type = "collectible" }] = "technology_2",
            [{ id = CollectibleType.COLLECTIBLE_IPECAC, type = "collectible" }] = "ipecac",
            [{ id = CollectibleType.COLLECTIBLE_TERRA, type = "collectible" }] = "terra",
            [{ id = CollectibleType.COLLECTIBLE_SULFURIC_ACID, type = "collectible" }] = "sulfuric_acid",
            [{ id = CollectibleType.COLLECTIBLE_JACOBS_LADDER, type = "collectible" }] = "jacobs_ladder",
            [{ id = CollectibleType.COLLECTIBLE_CONTINUUM, type = "collectible" }] = "continuum",
            [{ id = CollectibleType.COLLECTIBLE_LOST_CONTACT, type = "collectible" }] = "lost_contact",
            [{ id = CollectibleType.COLLECTIBLE_STRANGE_ATTRACTOR, type = "collectible" }] = "strange_attractor",
            [{ id = CollectibleType.COLLECTIBLE_LUMP_OF_COAL, type = "collectible" }] = "lump_of_coal",
            [{ id = CollectibleType.COLLECTIBLE_HAEMOLACRIA, type = "collectible" }] = "haemolacria",
            [{ id = CollectibleType.COLLECTIBLE_MOMS_KNIFE, type = "collectible" }] = "moms_knife",
        },
        pool = { RoomType.ROOM_ANGEL }, -- user decision: angel rooms only
        quality = 4,
        hidden = false,
        shopprice = 40,
        devilprice = 2,
        origin = { id = CollectibleType.COLLECTIBLE_HOLY_LIGHT, type = "collectible" },
        flag = "neutral",
        script = "scripts/items/collectibles/mjolnir",
        callbacks = {
            postUpdate = "mjolnir.onUpdate",
            postKnifeInit = "mjolnir.onKnifeInit",
            postLaserInit = "mjolnir.onLaserInit",
            postLaserUpdate = "mjolnir.onLaserUpdate",
            postEffectInit = "mjolnir.onEffectInit",
            postEffectUpdate = "mjolnir.onEffectUpdate",
            postTearUpdate = "mjolnir.onTearUpdate",
            postBombInit = "mjolnir.onBombInit",
            postBombUpdate = "mjolnir.onBombUpdate",
            preSfxPlay = "mjolnir.onPreSfxPlay",
            weaponFiredOptional = "mjolnir.onWeaponFired",
            entityTakeDmg = "mjolnir.onEntityTakeDamage",
            postEntityTakeDmg = "mjolnir.onPostEntityTakeDamage",
            postRoomRenderEntities = "mjolnir.onRoomRender",
            postNewRoom = "mjolnir.onNewRoom",
            gameStarted = "mjolnir.onGameStarted",
            preGameExit = "mjolnir.onGameExit",
            preModUnload = "mjolnir.onModUnload",
        },
    },

    -- Thor's belt of strength (docs/systems/thor_set.md): The Belt's neutral
    -- answer. Damage x1.5, and a chest that costs a key or a bomb is broken open
    -- without spending it (REPENTOGON's TryOpenChest). With Mjolnir and
    -- Jarngreipr, the Thor set (scripts/items/sets/thor.lua, through ISP).
    MEGINGJORD = {
        type = "passive",
        id = Isaac.GetItemIdByName("Megingjord"),
        gfx = "megingjord.png",
        tags = "offensive",
        cache = "damage",
        -- Each pair's line is declared once, on one of its two rows: EID shows
        -- it on both descriptions.
        synergies = {
            [{ id = Isaac.GetItemIdByName("Mjolnir"), type = "collectible" }] = "mjolnir",
        },
        pool = { RoomType.ROOM_BOSS }, -- user decision: The Belt's pool
        quality = 4,
        hidden = false,
        shopprice = 30, -- user decision: a little under Mjolnir's
        devilprice = 2,
        origin = { id = CollectibleType.COLLECTIBLE_BELT, type = "collectible" },
        flag = "neutral",
        script = "scripts/items/collectibles/megingjord",
        callbacks = {
            postPEffectUpdate = "megingjord.onPlayerUpdate",
            prePickupCollision = "megingjord.onPrePickupCollision",
            postUpdate = "megingjord.onUpdate",
        },
    },

    -- Thor's iron gloves (docs/systems/thor_set.md): Mom's Bracelet's neutral
    -- answer. Fire rate +0.7, and any attack of the holder's that touches an
    -- enemy projectile sends it back at its shooter for damage x2.
    JARNGREIPR = {
        type = "passive",
        id = Isaac.GetItemIdByName("Jarngreipr"),
        gfx = "jarngreipr.png",
        tags = "offensive",
        cache = "firedelay",
        synergies = {
            [{ id = Isaac.GetItemIdByName("Mjolnir"), type = "collectible" }] = "mjolnir",
            [{ id = Isaac.GetItemIdByName("Megingjord"), type = "collectible" }] = "megingjord",
        },
        pool = { RoomType.ROOM_SHOP }, -- user decision: Mom's Bracelet's pool
        quality = 4,
        hidden = false,
        shopprice = 30, -- user decision: a little under Mjolnir's
        devilprice = 2,
        origin = { id = CollectibleType.COLLECTIBLE_MOMS_BRACELET, type = "collectible" },
        flag = "neutral",
        script = "scripts/items/collectibles/jarngreipr",
        callbacks = {
            postPEffectUpdate = "jarngreipr.onPlayerUpdate",
            postUpdate = "jarngreipr.onUpdate",
            preKnifeCollision = "jarngreipr.onPreKnifeCollision",
            preProjectileCollision = "jarngreipr.onPreProjectileCollision",
            postEffectInit = "jarngreipr.onEffectInit",
            postNewRoom = "jarngreipr.onNewRoom",
            gameStarted = "jarngreipr.onGameStarted",
            preModUnload = "jarngreipr.onModUnload",
        },
    },

    -- The twelve zodiac items (십이지) close the collectible group in their own
    -- order, 자 … 해, followed by the familiars and trinkets.
    RAT = {
        -- 자, the rat that ate a fingernail: one fake of the holder per copy.
        type = "passive",
        id = Isaac.GetItemIdByName("Rat"),
        stackable = true, -- one fake per copy...
        stackCap = 7,     -- ...while the eight player slots last: one player and seven fakes
        stackShared = true, -- every holder's fakes share those slots
        gfx = "rat.png",
        pool = {
            RoomType.ROOM_TREASURE,
            RoomType.ROOM_PLANETARIUM
        },
        quality = 4,
        hidden = false,
        shopprice = 20,
        devilprice = 2,
        origin = { id = CollectibleType.COLLECTIBLE_CAPRICORN, type = "collectible" },
        flag = "positive",
        script = "scripts/items/collectibles/rat",
        callbacks = {
            postUpdate = "rat.onUpdate",
            postNewRoom = "rat.onNewRoom",
            postNewLevel = "rat.onNewLevel",
            gameStarted = "rat.onGameStarted",
            preGameExit = "rat.onPreGameExit",
            postEntityRemove = "rat.onEntityRemove",
            postRoomRenderEntities = "rat.onRoomRender",
            preModUnload = "rat.onUnload"
        },
    },

    -- The rest of the twelve: unfinished previews, hidden from natural pools,
    -- available by name. 인 and 진 sit among them in order.
    OX = {
        -- 축: 누렁소 and 검은소 plough the way to the boss and the secret room.
        type = "passive",
        id = Isaac.GetItemIdByName("Ox"),
        gfx = "ox.png",
        pool = {
            RoomType.ROOM_TREASURE,
            RoomType.ROOM_PLANETARIUM
        },
        quality = 4,
        tags = "offensive",
        cache = "damage firedelay",
        hidden = false,
        shopprice = 20,
        devilprice = 2,
        origin = { id = CollectibleType.COLLECTIBLE_AQUARIUS, type = "collectible" },
        flag = "positive",
        synergies = {
            -- With 자: one of its fakes rides the walking yellow ox and shoots by itself.
            [{ type = "collectible", name = "Rat" }] = "rat",
        },
        script = "scripts/items/collectibles/ox",
        callbacks = {
            postUpdate = "ox.onUpdate",
            postCurseEval = "ox.onCurseEval",
            inputAction = "ox.onInputAction",
            entityTakeDmg = "ox.onRiderDamage",
            postNewRoom = "ox.onNewRoom",
            gameStarted = "ox.onGameStarted",
            preGameExit = "ox.onPreGameExit",
            preModUnload = "ox.onModUnload"
        },
    },
    TIGER = {
        -- 인, the mountain lord: a kill may raise a 창귀 that explodes on an enemy.
        type = "passive",
        id = Isaac.GetItemIdByName("Tiger"),
        stackable = true, -- each copy adds 1/3 to the kill chance...
        stackCap = 3,     -- ...so a fourth copy changes nothing
        gfx = "tiger.png",
        pool = {
            RoomType.ROOM_TREASURE,
            RoomType.ROOM_PLANETARIUM
        },
        quality = 4,
        tags = "offensive",
        hidden = false,
        shopprice = 20,
        devilprice = 2,
        origin = { id = CollectibleType.COLLECTIBLE_PISCES, type = "collectible" },
        flag = "positive",
        script = "scripts/items/collectibles/tiger",
        callbacks = {
            postEntityKill = "tiger.onEntityKill",
            postUpdate = "tiger.onUpdate",
            postNewRoom = "tiger.reset",
            gameStarted = "tiger.reset",
            preGameExit = "tiger.reset",
            preModUnload = "tiger.reset"
        },
    },
    RABBIT = {
        -- 묘, the rabbit who hid its liver: a hidden rock on every floor opens
        -- the way to the black market, which always sells a Raw Liver; each Raw
        -- Liver taken is a liver (up to four) that revives its holder.
        type = "passive",
        id = Isaac.GetItemIdByName("Rabbit"),
        gfx = "rabbit.png",
        pool = {
            RoomType.ROOM_TREASURE,
            RoomType.ROOM_PLANETARIUM
        },
        quality = 4,
        -- REPENTOGON: each available liver is this item's TemporaryEffect,
        -- counted as an extra life (keeps the run save through the death).
        customtags = "reviveeffect",
        persistent = true,
        hidden = false,
        shopprice = 20,
        devilprice = 2,
        origin = { id = CollectibleType.COLLECTIBLE_ARIES, type = "collectible" },
        flag = "positive",
        synergies = {
            -- Raw Liver: each one taken while holding Rabbit is a liver.
            [{ id = CollectibleType.COLLECTIBLE_RAW_LIVER, type = "collectible" }] = "raw_liver",
            -- 진: a Raw Liver past four livers is offered to the Dragon King, damage x1.4 for the floor.
            [{ type = "collectible", name = "Dragon" }] = "dragon",
        },
        script = "scripts/items/collectibles/rabbit",
        callbacks = {
            postUpdate = "rabbit.onUpdate",
            postNewRoom = "rabbit.onNewRoom",
            postNewLevel = "rabbit.onNewLevel",
            gameStarted = "rabbit.onGameStarted",
            preGameExit = "rabbit.onGameExit"
        },
    },
    DRAGON = {
        -- 진, God of Weather: fifth of the zodiac block (user order, 2026-10-24).
        type = "passive",
        id = Isaac.GetItemIdByName("Dragon"),
        stackable = true, -- copies stack: Conch Pearl may roll it again
        gfx = "dragon.png",
        pool = {
            RoomType.ROOM_TREASURE,
            RoomType.ROOM_PLANETARIUM
        },
        quality = 4,
        tags = "offensive",
        hidden = false,
        shopprice = 20,
        devilprice = 2,
        origin = { id = CollectibleType.COLLECTIBLE_TAURUS, type = "collectible" },
        flag = "positive",
        synergies = {
            -- Two or more Dragons: a bolt may rise as a dragon twister instead.
            [{type = "collectible", name = "Dragon" }] = "dragon",
        },
        script = "scripts/items/collectibles/dragon",
        callbacks = {
            update = "dragon.onUpdate",
            postRender = "dragon.onRender",
            postRoomRenderEntities = "dragon.onRoomRender",
            postNewRoom = "dragon.onNewRoom",
            gameStarted = "dragon.onGameStarted",
            preGameExit = "dragon.onPreGameExit",
            preModUnload = "dragon.onModUnload"
        },
    },
    SNAKE = {
        WorkingNow = true,
        hidden = true,
        type = "passive",
        gfx = "snake.png",
        id = Isaac.GetItemIdByName("Snake (WIP)"),
    },
    HORSE = {
        WorkingNow = true,
        hidden = true,
        type = "passive",
        gfx = "horse.png",
        id = Isaac.GetItemIdByName("Horse (WIP)"),
    },
    GOAT = {
        WorkingNow = true,
        hidden = true,
        type = "passive",
        gfx = "goat.png",
        id = Isaac.GetItemIdByName("Goat (WIP)"),
    },
    MONKEY = {
        WorkingNow = true,
        hidden = true,
        type = "passive",
        gfx = "monkey.png",
        id = Isaac.GetItemIdByName("Monkey (WIP)"),
    },
    CHICKEN = {
        WorkingNow = true,
        hidden = true,
        type = "passive",
        gfx = "chicken.png",
        id = Isaac.GetItemIdByName("Chicken (WIP)"),
    },
    DOG = {
        WorkingNow = true,
        hidden = true,
        type = "passive",
        gfx = "dog.png",
        id = Isaac.GetItemIdByName("Dog (WIP)"),
    },
    PIG = {
        WorkingNow = true,
        hidden = true,
        type = "passive",
        gfx = "pig.png",
        id = Isaac.GetItemIdByName("Pig (WIP)"),
    },

    -- Familiars
    TIME_MONEY = {
        type = "familiar",
        id = Isaac.GetItemIdByName("Time = Money"),
        stackable = true, -- copies stack: Conch Pearl may roll it again
        script = "scripts/items/familiars/time_money",
        uniquefamiliar = true,
        -- Entities2.xml generation config
        -- anm2: optional override for ANM2 path under gfx/ (default: "time_money.anm2")
        anm2 = "time_money.anm2",
        entity = { variant = 777, collisiondamage = 0, collisionmass = 3, collisionradius = 5, friction = 1, numgridcollisionpoints = 6, shadowsize = 13, tags = "cansacrifice", customtags = "" },
        gibs = { amount = 0, blood = 0, bone = 0, eye = 0, gut = 0, large = 0 },
        pool = {
            RoomType.ROOM_DEVIL,
            RoomType.ROOM_SHOP,
            RoomType.ROOM_SECRET
        },
        quality = 4,
        tags="baby summonable offensive",
        shopprice = 30,
        devilprice = 2,
        origin = { id = CollectibleType.COLLECTIBLE_SACK_OF_PENNIES, type = "collectible" },
        flag = "positive",
        synergies = {
            [{ id = CollectibleType.COLLECTIBLE_BFFS, type = "collectible" }] = "bffs"
        },
        callbacks = {
            familiarInit = "timemoney.onFamiliarInit",
            familiarUpdate = "timemoney.onFamiliarUpdate",
            postFamiliarRender = "timemoney.onFamiliarRender",
            evaluateCache = "timemoney.onEvaluateCache",
            gameStarted = "timemoney.onGameStarted",
            postPlayerUpdate = "timemoney.onPlayerUpdate"
        }
    },
    AZURE_DRAGON = {
        -- The long dragon familiar that 진 used to summon. Console only, like
        -- Inf D6: hidden, in no pool, numbered after the finished items.
        type = "familiar",
        id = Isaac.GetItemIdByName("Azure Dragon"),
        stackable = true, -- copies stack (hidden, so Conch Pearl never rolls it)
        gfx = "azure_dragon.png",
        anm2 = "dragon.anm2",
        entity = { variant = 778, collisiondamage = 0, collisionmass = 3, collisionradius = 8, friction = 1, numgridcollisionpoints = 1, shadowsize = 0 },
        gibs = { amount = 0, blood = 0, bone = 0, eye = 0, gut = 0, large = 0 },
        quality = 0,
        tags = "offensive summonable",
        cache = "familiars",
        hidden = true,
        console = true,
        shopprice = 999,
        script = "scripts/items/collectibles/azure_dragon",
        callbacks = {
            evaluateCache = "azureDragon.onEvaluateCache",
            familiarInit = "azureDragon.onFamiliarInit",
            familiarUpdate = "azureDragon.onFamiliarUpdate",
            postFamiliarRender = "azureDragon.onFamiliarRender",
            update = "azureDragon.onUpdate",
            postRender = "azureDragon.onRender",
            postNewRoom = "azureDragon.onNewRoom",
            gameStarted = "azureDragon.onGameStarted"
        },
    },
    HERMIT_CRAB = {
        -- 소라게: the Magic Conch's Mom's Purse. A crab in a Magic Conch-coloured
        -- conch holds the trinkets its owner puts down (user design 2026-11-09).
        type = "familiar",
        id = Isaac.GetItemIdByName("Hermit Crab"),
        stackable = true, -- every crab holds one more trinket
        gfx = "hermit_crab.png",
        anm2 = "hermit_crab.anm2",
        entity = { variant = 779, collisiondamage = 0, collisionmass = 3, collisionradius = 7, friction = 1, numgridcollisionpoints = 6, shadowsize = 14, tags = "cansacrifice", customtags = "" },
        gibs = { amount = 0, blood = 0, bone = 0, eye = 0, gut = 0, large = 0 },
        pool = { RoomType.ROOM_SHOP }, -- Mom's Purse's shop pool
        quality = 3,
        tags = "summonable",
        cache = "familiars",
        shopprice = 20,
        devilprice = 2,
        kronosAbsorb = true, -- Kronos and Thurisaz may absorb it like a vanilla familiar
        origin = { id = CollectibleType.COLLECTIBLE_MOMS_PURSE, type = "collectible" },
        flag = "positive",
        script = "scripts/items/familiars/hermit_crab",
        synergies = {
            [{ id = CollectibleType.COLLECTIBLE_BFFS, type = "collectible" }] = "bffs",
            [{ id = Isaac.GetItemIdByName("Kronos"), type = "collectible" }] = "kronos",
        },
        callbacks = {
            familiarInit = "hermitcrab.onFamiliarInit",
            familiarUpdate = "hermitcrab.onFamiliarUpdate",
            postFamiliarRender = "hermitcrab.onFamiliarRender",
            evaluateCache = "hermitcrab.onEvaluateCache",
            postUpdate = "hermitcrab.onUpdate",
            postNewRoom = "hermitcrab.onNewRoom",
            gameStarted = "hermitcrab.onGameStarted",
            preGameExit = "hermitcrab.onGameExit",
        },
    },
    SEONNYEO = {
        -- 선녀: the Magic Conch's Succubus. A heavenly maiden roams the room
        -- like Succubus; inside her golden aura her owner's tears are x1.3,
        -- and auras stacked on each other multiply (user design 2026-11-13).
        type = "familiar",
        id = Isaac.GetItemIdByName("Seonnyeo"),
        stackable = true, -- every copy adds an aura
        gfx = "seonnyeo.png",
        anm2 = "seonnyeo.anm2",
        entity = { variant = 780, collisiondamage = 0, collisionmass = 3, collisionradius = 7, friction = 1, numgridcollisionpoints = 6, shadowsize = 0, tags = "cansacrifice", customtags = "" },
        gibs = { amount = 0, blood = 0, bone = 0, eye = 0, gut = 0, large = 0 },
        pool = { RoomType.ROOM_ANGEL },
        quality = 3,
        tags = "summonable",
        cache = "familiars",
        shopprice = 20,
        devilprice = 2,
        kronosAbsorb = true, -- Kronos and Thurisaz keep her light on the player, as with Succubus
        origin = { id = CollectibleType.COLLECTIBLE_SUCCUBUS, type = "collectible" },
        flag = "positive",
        script = "scripts/items/familiars/seonnyeo",
        synergies = {
            [{ id = CollectibleType.COLLECTIBLE_BFFS, type = "collectible" }] = "bffs",
            [{ id = Isaac.GetItemIdByName("Kronos"), type = "collectible" }] = "kronos",
        },
        callbacks = {
            familiarInit = "seonnyeo.onFamiliarInit",
            familiarUpdate = "seonnyeo.onFamiliarUpdate",
            evaluateCache = "seonnyeo.onEvaluateCache",
            postUpdate = "seonnyeo.onUpdate",
            postNewRoom = "seonnyeo.onNewRoom",
            gameStarted = "seonnyeo.onGameStarted",
        },
    },

    -- Trinkets
    TIME_POWER = {
        type = "trinket",
        id = Isaac.GetTrinketIdByName("Time = Power"),
        stackable = true, -- the trinket multiplier (golden, Mom's Box, more copies) scales it
        gfx = "time_power.png",
        tags = "offensive",
        cache = "damage",
        hidden = false,
        origin = { id = TrinketType.TRINKET_CURVED_HORN, type = "trinket" },
        flag = "positive",
        shopprice=15,
        script = "scripts/items/trinkets/time_power",
        specials = { normal = 0.006 },
        callbacks = {
            evaluateCache = "timepowertrinket.onEvaluateCache",
            gameStarted = "timepowertrinket.onGameStarted"
        },
        synergies = {}
    },
    TIME_TEAR = {
        type = "trinket",
        id = Isaac.GetTrinketIdByName("Time = Tear"),
        stackable = true, -- the trinket multiplier (golden, Mom's Box, more copies) scales it
        gfx = "time_tear.png",
        tags = "offensive",
        cache = "firedelay",
        hidden = false,
        origin = { id = TrinketType.TRINKET_CANCER, type = "trinket" },
        flag = "positive",
        shopprice=15,
        script = "scripts/items/trinkets/time_tear",
        specials = { normal = 0.0066 },
        callbacks = {
            evaluateCache = "timeteartrinket.onEvaluateCache",
            gameStarted = "timeteartrinket.onGameStarted"
        },
        synergies = {}
    },
    TIME_LUCK = {
        type = "trinket",
        id = Isaac.GetTrinketIdByName("Time = Luck"),
        stackable = true, -- the trinket multiplier (golden, Mom's Box, more copies) scales it
        gfx = "time_luck.png",
        tags = "utility",
        cache = "luck",
        hidden = false,
        origin = { id = TrinketType.TRINKET_PERFECTION, type = "trinket" },
        flag = "positive",
        shopprice=15,
        script = "scripts/items/trinkets/time_luck",
        specials = { normal = 0.01 },
        callbacks = {
            evaluateCache = "timelucktrinket.onEvaluateCache",
            gameStarted = "timelucktrinket.onGameStarted"
        },
        synergies = {}
    },
    F_MINUS = {
        WorkingNow=false,
        type = "trinket",
        id = Isaac.GetTrinketIdByName("F -"),
        stackable = true, -- the trinket multiplier (golden, Mom's Box, more copies) scales it
        gfx = "f_minus.png",
        tags = "offensive",
        cache = "luck",
        hidden = false,
        origin = { id = TrinketType.TRINKET_PERFECTION, type = "trinket" },
        flag = "negative",
        shopprice=15,
        script = "scripts/items/trinkets/f_minus",
        specials = { normal = 5 },
        synergies = {}
    },
    C_MINUS = {
        WorkingNow=false,
        type = "trinket",
        id = Isaac.GetTrinketIdByName("C -"),
        stackable = true, -- the trinket multiplier (golden, Mom's Box, more copies) scales it
        gfx = "c_minus.png",
        tags = "offensive",
        cache = "firedelay",
        origin = { type = "trinket", name = "F -" },
        flag = "positive",
        hidden = true,
        shopprice=15,
        script = "scripts/items/trinkets/c_minus",
        specials = { normal = {4, 2.0} },
        synergies = {}
    },
    B_MINUS = {
        WorkingNow=false,
        type = "trinket",
        id = Isaac.GetTrinketIdByName("B -"),
        stackable = true, -- the trinket multiplier (golden, Mom's Box, more copies) scales it
        gfx = "b_minus.png",
        tags = "offensive",
        cache = "luck damage",
        origin = { type = "trinket", name = "C -" },
        flag = "positive",
        hidden = true,
        shopprice=15,
        script = "scripts/items/trinkets/b_minus",
        specials = { normal = {3, 3.0} },
        synergies = {}
    },
    A_MINUS = {
        WorkingNow=false,
        type = "trinket",
        id = Isaac.GetTrinketIdByName("A -"),
        stackable = true, -- the trinket multiplier (golden, Mom's Box, more copies) scales it
        gfx = "a_minus.png",
        tags = "offensive",
        cache = "luck damage firedelay",
        origin = { type = "trinket", name = "B -" },
        flag = "positive",
        hidden = true,
        shopprice=15,
        script = "scripts/items/trinkets/a_minus",
        specials = { normal = {2, 4.0} },
        callbacks = {
            postPEffectUpdate = "aminus.onPostPEffectUpdate",
            evaluateCache = "aminus.onEvaluateCache",
            gameStarted = "aminus.onGameStarted",
        },
        synergies = {}
    },
    ATROPOS = {
        type = "trinket",
        id = Isaac.GetTrinketIdByName("Atropos"),
        gfx = "atropos.png",
        tags = "utility",
        hidden = false,
        flag = "positive",
        origin = { id = TrinketType.TRINKET_SAFETY_SCISSORS, type = "trinket" },
        shopprice = 15,
        script = "scripts/items/trinkets/atropos",
        callbacks = {
            postUpdate = "atropos.onPostUpdate",
            postNewRoom = "atropos.onPostNewRoom",
            gameStarted = "atropos.onGameStarted",
            prePickupCollision = "atropos.onPrePickupCollision"
        },
        synergies = {
            [{ id = CollectibleType.COLLECTIBLE_DEATH_CERTIFICATE, type = "collectible" }] = "death_certificate"
        }
    },
    ANGELS_CROWN = {
        type = "trinket",
        id = Isaac.GetTrinketIdByName("Angel's Crown"),
        gfx = "angels_crown.png",
        tags = "utility",
        hidden = false,
        origin = { id = TrinketType.TRINKET_DEVILS_CROWN, type = "trinket" },
        flag = "positive",
        shopprice = 15,
        script = "scripts/items/trinkets/angels_crown",
        callbacks = {
            gameStarted = "angelscrown.onGameStarted",
            preGameExit = "angelscrown.onPreGameExit",
            postNewRoom = "angelscrown.onPostNewRoom",
            postUpdate = "angelscrown.onPostUpdate",
            preGetCollectible = "angelscrown.onPreGetCollectible"
        },
        synergies = {
        }
    },
    WRONG_ANSWER_NOTE = {
        -- 오답노트: the Magic Conch's neutral Perfection. Every hit writes down the
        -- kind of enemy that dealt it, and the holder hits that kind harder; a
        -- no-hit floor raises the damage against all enemies (user design 2026-11-09).
        type = "trinket",
        id = Isaac.GetTrinketIdByName("Wrong Answer Note"),
        stackable = true, -- the trinket multiplier (golden, Mom's Box, more copies) scales both steps
        gfx = "wrong_answer_note.png",
        tags = "offensive",
        hidden = false,
        origin = { id = TrinketType.TRINKET_PERFECTION, type = "trinket" },
        flag = "neutral",
        shopprice = 15,
        script = "scripts/items/trinkets/wrong_answer_note",
        -- golden or Mom's Box doubles both steps, both together triples them
        specials = { normal = { 100, 50 }, moms_box = { 100, 50 }, both = { 150, 75 } },
        callbacks = {
            gameStarted = "wronganswernote.onGameStarted",
            preGameExit = "wronganswernote.onGameExit",
            postNewRoom = "wronganswernote.onNewRoom",
            postNewLevel = "wronganswernote.onNewLevel",
            postNPCInit = "wronganswernote.onNpcInit",
            postRender = "wronganswernote.onRender",
        },
        synergies = {
        }
    },
    CONCH_DEBRIS = {
        -- 소라 잔해: what is left when a Magic Conch evolution fails in the
        -- Magic Conch's Delete Mode (user design 2026-11-15). Smelted the moment
        -- it is picked up; three smelted copies turn into one Conch Ticket. It
        -- comes only from failed evolutions, never from a pool, so it is hidden
        -- like C-/B-/A-. Not stackable: copies only count toward the ticket.
        type = "trinket",
        id = Isaac.GetTrinketIdByName("Conch Debris"),
        gfx = "conch_debris.png",
        tags = "utility",
        hidden = true,
        script = "scripts/items/trinkets/conch_debris",
        callbacks = {
            gameStarted = "conchdebris.onGameStarted",
            preGameExit = "conchdebris.onGameExit",
            prePickupCollision = "conchdebris.onPrePickupCollision",
            postPEffectUpdate = "conchdebris.onPEffectUpdate",
        },
        synergies = {
        }
    },

}

-- Player-facing text (names, descriptions, EID and synergy lines) lives in
-- scripts/locale/<lang>.lua; fill it into ItemData before anything reads it.
ConchBlessing.Locale = require("scripts.locale.init")
ConchBlessing.Locale.applyItemData(ConchBlessing.ItemData)

-- Cards and runes have their own registry, apart from ItemData, so a card ID is
-- never read as a collectible (scripts/conch_blessing_pockets.lua).
do
    local ok, err = pcall(require, "scripts.conch_blessing_pockets")
    if not ok then ConchBlessing.printError("[Pockets] load failed: " .. tostring(err)) end
end

-- Runes that share an item's EID synergy lines (Thurisaz shares Kronos's).
local PocketSynergies = require("scripts.lib.pocket_synergies")

-- automatically load scripts and callbacks based on ItemData
local function loadAllItems()
    ConchBlessing.printDebug("Loading scripts and callbacks based on ItemData...")
    
    -- Load external systems
    local systems = {
        { name = "EID language support", path = "scripts.eid_language" },
        { name = "Callback manager", path = "scripts.callback_manager" }
    }
    
    if not ConchBlessing._didLoadExternalSystems then
        for _, system in ipairs(systems) do
            local success, err = pcall(function()
                require(system.path)
            end)
            if success then
                ConchBlessing.printDebug(system.name .. " loaded successfully")
            else
                ConchBlessing.printError(system.name .. " load failed: " .. tostring(err))
            end
        end
        ConchBlessing._didLoadExternalSystems = true
    else
        ConchBlessing.printDebug("External systems already loaded; skipping.")
    end
    
	-- Separate origin mappings by type to support IDs that exist as both collectible and trinket (Separate mappings solve ID collision issues like 109 and 145)
	local originItemFlags = {
		collectible = {}, -- [originID] = { itemKey1, itemKey2, ... }
		trinket = {}      -- [originID] = { itemKey1, itemKey2, ... }
	}

	-- Normalize origin declaration to an ID and optional explicit type
	local function resolveOriginAny(origin)
		-- Supports:
		-- 1) number (collectible/trinket id)
		-- 2) { id = number, type = "collectible"|"trinket" }
		-- 3) { name = string, type = "collectible"|"trinket" }
		-- 4) { collectible = string } or { trinket = string }
		if type(origin) == "number" then
			return origin, nil
		end
		if type(origin) == "table" then
			local explicitType = origin.type
			local id = origin.id
			if not id then
				if origin.name and explicitType == "trinket" then
					id = Isaac.GetTrinketIdByName(origin.name)
				elseif origin.name and explicitType == "collectible" then
					id = Isaac.GetItemIdByName(origin.name)
				elseif origin.trinket then
					id = Isaac.GetTrinketIdByName(origin.trinket)
					explicitType = explicitType or "trinket"
				elseif origin.collectible then
					id = Isaac.GetItemIdByName(origin.collectible)
					explicitType = explicitType or "collectible"
				end
			end
			local isTrink = nil
			if explicitType == "trinket" then
				isTrink = true
			elseif explicitType == "collectible" then
				isTrink = false
			end
			return id or -1, isTrink
		end
		return nil, nil
	end
    
    -- Load item scripts and build origin mapping
    if not ConchBlessing._didLoadItemScripts then
        for itemKey, itemData in pairs(ConchBlessing.ItemData) do
            ConchBlessing.printDebug("Processing: " .. itemKey)
            
		if itemData.origin and itemData.flag then
			local originID, originIsTrinkExp = resolveOriginAny(itemData.origin)
			if type(originID) ~= "number" or originID <= 0 then
				ConchBlessing.printError("  Invalid origin ID for " .. itemKey .. ": " .. tostring(originID) .. " (origin: " .. tostring(itemData.origin) .. ")")
			else
				local originIsTrinket = originIsTrinkExp
				ConchBlessing.printDebug("[EID] Processing origin for " .. itemKey .. ": originID=" .. tostring(originID) .. ", explicitType=" .. tostring(originIsTrinkExp))
				
				if originIsTrinket == nil then
					local cfg = Isaac.GetItemConfig()
					local hasTrinket = (cfg and cfg:GetTrinket(originID) ~= nil) or false
					local hasCollectible = (cfg and cfg:GetCollectible(originID) ~= nil) or false
					ConchBlessing.printDebug("[EID] Auto-detecting origin ID " .. tostring(originID) .. ": hasTrinket=" .. tostring(hasTrinket) .. ", hasCollectible=" .. tostring(hasCollectible))
					
					if hasTrinket and not hasCollectible then
						originIsTrinket = true
					elseif hasCollectible and not hasTrinket then
						originIsTrinket = false
					else
						ConchBlessing.printDebug("[EID] Ambiguous origin ID " .. tostring(originID) .. " for " .. itemKey .. "; requires explicit type declaration")
						originIsTrinket = nil
					end
				end
				
				if originIsTrinket == true then
					if not originItemFlags.trinket[originID] then
						originItemFlags.trinket[originID] = {}
					end
					table.insert(originItemFlags.trinket[originID], itemKey)
					ConchBlessing.printDebug("[EID] ✓ Mapped " .. itemKey .. " to TRINKET origin " .. tostring(originID) .. " (flag: " .. itemData.flag .. ")")
				elseif originIsTrinket == false then
					if not originItemFlags.collectible[originID] then
						originItemFlags.collectible[originID] = {}
					end
					table.insert(originItemFlags.collectible[originID], itemKey)
					ConchBlessing.printDebug("[EID] ✓ Mapped " .. itemKey .. " to COLLECTIBLE origin " .. tostring(originID) .. " (flag: " .. itemData.flag .. ")")
				else
					ConchBlessing.printDebug("[EID] ✗ FAILED to map " .. itemKey .. " - originIsTrinket is nil")
				end
			end
        end
            
            -- Art-only WIP rows have no behavior module to load. An explicit
            -- script still loads while its implementation is being developed.
            if itemData.WorkingNow ~= true or itemData.script then
                local scriptPath = itemData.script
                if not scriptPath or scriptPath == "" then
                    -- Auto-resolve default script path when missing: infer by type and item key
                    local baseDir = "scripts/items/collectibles"
                    if itemData.type == "trinket" then
                        baseDir = "scripts/items/trinkets"
                    elseif itemData.type == "familiar" then
                        baseDir = "scripts/items/familiars"
                    end
                    local guessed = baseDir .. "/" .. string.lower(itemKey)
                    ConchBlessing.printDebug("  No script path; auto-resolving to: " .. guessed)
                    scriptPath = guessed
                end

                ConchBlessing.printDebug("  Loading script: " .. scriptPath)
                local scriptSuccess, scriptErr = pcall(function()
                    require(scriptPath)
                end)
                if scriptSuccess then
                    ConchBlessing.printDebug("  Script loaded successfully: " .. scriptPath)
                else
                    ConchBlessing.printError("  Script load failed: " .. scriptPath .. " - " .. tostring(scriptErr))
                end
            end
            ConchBlessing.printDebug("  " .. itemKey .. " processed")
        end
		
        ConchBlessing._didLoadItemScripts = true
    else
        ConchBlessing.printDebug("Item scripts already loaded; skipping.")
    end
    
    ConchBlessing._originItemFlags = originItemFlags

    if not ConchBlessing._didGenerateConchDescriptions then
        ConchBlessing.printDebug("Generating conch mode descriptions...")
        
        -- Color definitions for flag types
        local flagColors = {
            positive = "{{ColorGreen}}",
            neutral = "{{ColorYellow}}",
            negative = "{{ColorRed}}"
        }
        
        -- The flag words and the transform line come from ui.conch_mode in
        -- scripts/locale/<lang>.lua. Only languages with a locale file get a
        -- template, so any other language shows no conch-mode line.
        local function colorizeFlag(flagType, lang)
            local color = flagColors[flagType] or ""
            return color .. ConchBlessing.Locale.textIn(lang, "ui.conch_mode.flags." .. flagType) .. "{{CR}}"
        end

        local conchModeDescriptions = {}
        for _, lang in ipairs(ConchBlessing.Locale.languages()) do
            conchModeDescriptions[lang] = {}
            for _, flagType in ipairs({ "positive", "neutral", "negative" }) do
                conchModeDescriptions[lang][flagType] =
                    ConchBlessing.Locale.textIn(lang, "ui.conch_mode.transform", colorizeFlag(flagType, lang))
            end
        end

        if EID then
            -- unify: prepare data and register a single modifier handling both conch-mode and synergies
            local function resolveModLang()
                local ConchBlessing_Config = require("scripts.conch_blessing_config")
                return ConchBlessing_Config.GetCurrentLanguage()
            end

            -- origin maps already exported above
            ConchBlessing._conchModeTemplates = conchModeDescriptions
            ConchBlessing._conchDescCache = ConchBlessing._conchDescCache or {}

            -- Build synergy lookup maps once
            if not ConchBlessing._builtSynergyMaps then
                ConchBlessing._synergyByTarget = {}
                ConchBlessing._synergyByMod = {}
				-- Resolve helper: allow targets specified by { type = "trinket"|"active"|"passive", name = "..." }
				local function resolveTargetId(targetKey)
					-- Returns: id (number or nil), isTrinket (boolean or nil)
					if type(targetKey) == "number" then
						return targetKey, nil
					end
					if type(targetKey) == "table" then
						-- Support { id = number, type = "collectible"|"trinket" }
						if type(targetKey.id) == "number" then
							local t = targetKey.type or targetKey.kind
							local isTrink
							if type(t) == "string" then
								local tl = string.lower(t)
								isTrink = (tl == "trinket")
							end
							return targetKey.id, isTrink
						end
						-- Support { name = string, type = "collectible"|"active"|"passive"|"trinket" }
						local t = targetKey.type or targetKey.kind
						local n = targetKey.name
						if type(n) ~= "string" or type(t) ~= "string" then return nil, nil end
						t = string.lower(t)
						if t == "trinket" then
							return Isaac.GetTrinketIdByName(n), true
						else
							-- treat active/passive/collectible the same for ID resolution
							return Isaac.GetItemIdByName(n), false
						end
					end
					return nil, nil
				end

				for key, data in pairs(ConchBlessing.ItemData) do
                    if data and data.synergies and data.id and data.id ~= -1 then
						for targetKey, text in pairs(data.synergies) do
						local targetId, targetIsTrinket = resolveTargetId(targetKey)
						if type(targetId) == "number" and targetId > 0 then
								ConchBlessing._synergyByTarget[targetId] = ConchBlessing._synergyByTarget[targetId] or {}
							table.insert(ConchBlessing._synergyByTarget[targetId], { key = key, text = text, targetIsTrinket = targetIsTrinket })
								ConchBlessing._synergyByMod[data.id] = ConchBlessing._synergyByMod[data.id] or {}
							table.insert(ConchBlessing._synergyByMod[data.id], { target = targetId, targetIsTrinket = targetIsTrinket, text = text })
							end
                        end
                    end
                end
                ConchBlessing._builtSynergyMaps = true
            end

            -- Helper: check if any player has a collectible or trinket with given ID
			-- Synergy text may carry %TOKEN% placeholders that an item fills with a live
			-- value at render time (ConchBlessing.EIDDynamicTokens[TOKEN] returns a string).
			-- An unknown token or a failing resolver leaves the text as written.
			local function expandDynamicTokens(text)
				local function expand(line)
					if type(line) ~= "string" or not line:find("%", 1, true) then return line end
					return (line:gsub("%%([%u_]+)%%", function(name)
						local resolver = ConchBlessing.EIDDynamicTokens and ConchBlessing.EIDDynamicTokens[name]
						if type(resolver) ~= "function" then return nil end
						local ok, value = pcall(resolver)
						if ok and value ~= nil then return tostring(value) end
						return nil
					end))
				end
				if type(text) == "table" then
					local lines = {}
					for i = 1, #text do lines[i] = expand(text[i]) end
					return lines
				end
				return expand(text)
			end

			-- isTrinket: true checks only trinkets, false only collectibles, nil both.
			-- Trinket and collectible ids overlap (The Twins and Tooth Picks are both 183).
			local function anyPlayerHas(id, isTrinket)
				if type(id) ~= "number" then return false end
                local game = Game()
                local n = game:GetNumPlayers()
                for i = 0, n - 1 do
                    local p = game:GetPlayer(i)
                    if p then
                        if isTrinket ~= true and p:HasCollectible(id) then return true end
                        if isTrinket ~= false and p:HasTrinket(id) then return true end
                    end
                end
                return false
            end

            -- Helper: determine if an ID corresponds to a trinket in config
            local function isTrinketId(id)
                local cfg = Isaac.GetItemConfig()
                if not cfg then return false end
                return cfg:GetTrinket(id) ~= nil
            end

            -- A synergy line opens with the icon of the other item of the pair:
            -- the held one that makes the synergy, never the item being described.
            -- Bob's Brain read while holding Kronos shows Kronos's icon, and Kronos
            -- read while holding Bob's Brain shows Bob's Brain's (user, 2026-10-14).
            -- A line that already opens with that icon keeps a single one.
            local function appendSynergyLines(descObj, lang, iconToken, text)
                local t = expandDynamicTokens((type(text) == "table" and (text[lang] or text.en)) or text)
                local lines = type(t) == "table" and t or { t }
                local msg = ""
                for i = 1, #lines do
                    -- strip leading # to avoid double newlines
                    local line = (tostring(lines[i] or ""):gsub("^#+", ""))
                    if line:sub(1, #iconToken) ~= iconToken then line = iconToken .. " " .. line end
                    msg = msg .. "#" .. line
                end
                EID:appendToDescription(descObj, msg)
            end
            local function itemIcon(id, isTrinket)
                return (isTrinket and "{{Trinket" or "{{Collectible") .. tostring(id) .. "}}"
            end

            -- EID description modifiers run every render frame, so an unconditional
            -- printDebug here repeats the same line thousands of times a minute.
            -- Messages carry their own ids, so one line per distinct message is enough.
            local eidLoggedOnce = {}
            local function eidDebugOnce(message)
                if eidLoggedOnce[message] then return end
                eidLoggedOnce[message] = true
                ConchBlessing.printDebug(message)
            end

            if not ConchBlessing._didRegisterUnifiedModifier then
                EID:addDescriptionModifier(
                    "ConchBlessing_ByOriginType",
                    function(descObj)
                        -- Support both Collectibles (100) and Trinkets (350)
                        return descObj.ObjType == 5 and (descObj.ObjVariant == 100 or descObj.ObjVariant == 350)
                    end,
                    function(descObj)
                        local lang = resolveModLang()
                        -- Base item descriptions can show live values even when
                        -- the player has no synergy item yet.
                        descObj.Description = expandDynamicTokens(descObj.Description)
                        -- 0) Dynamic specials scaling for our items (EID text):
                        --    Golden +1x, Mom's Box +1x; both => x3. Only exact `specials.normal` values,
                        --    and only where EID's own golden modifier left the text alone
                        --    (ConchBlessing.EID.scaleSpecialsText, scripts/eid_language.lua).
                        do
                            local rawSub = descObj.ObjSubType or -1
                            local isTrinketPickup = (descObj.ObjVariant == 350)
                            local baseId = rawSub
                            local goldenPickup = false
                            if isTrinketPickup and rawSub >= 32768 then
                                baseId = rawSub - 32768
                                goldenPickup = true
                            end
                            -- Build reverse id->key map once
                            if not ConchBlessing._idToItemKey then
                                ConchBlessing._idToItemKey = {}
                                for key, data in pairs(ConchBlessing.ItemData or {}) do
                                    if type(data.id) == "number" and data.id > 0 then
                                        ConchBlessing._idToItemKey[data.id] = key
                                    end
                                end
                            end
                            local itemKey = ConchBlessing._idToItemKey[baseId]
                            local itemData = itemKey and ConchBlessing.ItemData[itemKey] or nil
                            if itemData and itemData.specials and descObj.Description then
                                -- Determine scale only for trinkets
                                local scale = 1
                                if isTrinketPickup then
                                    if goldenPickup then scale = scale + 1 end
                                    if anyPlayerHas(CollectibleType.COLLECTIBLE_MOMS_BOX) then scale = scale + 1 end
                                end
                                local scaleText = ConchBlessing.EID and ConchBlessing.EID.scaleSpecialsText
                                if scale > 1 and type(scaleText) == "function" then
                                    descObj.Description = scaleText(descObj.Description, itemData.specials, lang, scale)
                                end
                            end
                        end
                        -- Conch mode (origin) part (Select appropriate origin category based on pickup type)
                        local subId = descObj.ObjSubType
                        if descObj.ObjVariant == 350 and subId and subId >= 32768 then
                            -- Golden trinket: strip golden flag to match origin/synergy maps
                            subId = subId - 32768
                        end
						
						-- Select origin category based on pickup variant (Use collectible or trinket category based on actual pickup type)
						local originCategory = nil
						local pickupTypeName = "unknown"
						if descObj.ObjType == 5 then
							if descObj.ObjVariant == 100 then
								originCategory = "collectible"
								pickupTypeName = "collectible"
							elseif descObj.ObjVariant == 350 then
								originCategory = "trinket"
								pickupTypeName = "trinket"
							end
						end
						
						eidDebugOnce("[EID] Checking pickup: ObjType=" .. tostring(descObj.ObjType) .. ", Variant=" .. tostring(descObj.ObjVariant) .. ", SubType=" .. tostring(subId) .. ", category=" .. tostring(originCategory))
						
						if not originCategory then
							eidDebugOnce("[EID] Skipping: not a collectible or trinket pickup")
							return descObj
						end
						
						local originMaps = ConchBlessing._originItemFlags or {}
						local itemKeys = originMaps[originCategory] and originMaps[originCategory][subId] or nil
						local templates = ConchBlessing._conchModeTemplates or {}
						
						if itemKeys and templates[lang] then
                            local cacheKey = originCategory .. "|" .. tostring(subId) .. "|" .. lang
                            local cached = ConchBlessing._conchDescCache[cacheKey]
                            if not cached then
                                local lines = {}
                                local order = { "positive", "neutral", "negative" }
                                for _, f in ipairs(order) do
                                    for _, dynKey in ipairs(itemKeys) do
                                        local d = ConchBlessing.ItemData[dynKey]
                                        local upgrade = ConchBlessing.upgrade
                                        if d and d.flag == f and not (upgrade and upgrade.isExcluded
                                            and upgrade.isExcluded(d.type == "trinket" and "trinkets" or "collectibles", d.id)) then
                                            local name = (type(d.name) == "table" and (d.name[lang] or d.name.en)) or d.name or dynKey
                                            local tmpl = templates[lang] and templates[lang][f]
                                            if tmpl then
                                                local iconNameDyn = "icon_" .. string.lower(dynKey)
                                                local finalLine = string.gsub(tmpl, "{{item_name}}", "{{" .. iconNameDyn .. "}}(" .. name .. ")")
                                                table.insert(lines, "#{{ConchMode}} " .. finalLine)
                                            end
                                        end
                                    end
                                end
                                cached = table.concat(lines, "")
                                ConchBlessing._conchDescCache[cacheKey] = cached
                            end
                            if cached and #cached > 0 then
								eidDebugOnce("[EID] Conch attach OK: " .. pickupTypeName .. " id=" .. tostring(subId) .. ", keys=" .. tostring(table.concat(itemKeys, ",")))
                                EID:appendToDescription(descObj, cached)
                            end
						else
							eidDebugOnce("[EID] Conch attach SKIP: no " .. pickupTypeName .. " mapping for id=" .. tostring(subId))
						end

                        -- Synergy part
                        -- Prevent duplicate lines when self-synergy (e.g. Dragon -> Dragon)
                        -- is matched by both target and mod views in the same pass.
                        local appendedSynergyPairs = {}
                        local function shouldAppendSynergy(sourceId, targetId)
                            local key = tostring(sourceId) .. "->" .. tostring(targetId)
                            if appendedSynergyPairs[key] then
                                return false
                            end
                            appendedSynergyPairs[key] = true
                            return true
                        end

                        local function appendSynergy(iconToken, text)
                            appendSynergyLines(descObj, lang, iconToken, text)
                        end
                        local describedIsTrinket = descObj.ObjVariant == 350
                        -- A held rune that shares an item's lines (Thurisaz, Kronos's) shows the
                        -- line after its own icon, but only while nobody holds the item itself:
                        -- then the item's line alone shows (user, 2026-11-14). The item is the
                        -- mod item `itemKey`, or the collectible `itemId`.
                        local function appendRuneLines(itemKey, itemId, text)
                            for _, rune in ipairs(PocketSynergies.held()) do
                                local item = PocketSynergies.item(rune)
                                if item and (rune.synergyItem == itemKey
                                    or (itemId and item.id == itemId and item.type ~= "trinket")) then
                                    local runeText = PocketSynergies.text(rune, subId, describedIsTrinket, text)
                                    if runeText and shouldAppendSynergy("K" .. rune.id, subId) then
                                        appendSynergy(PocketSynergies.icon(rune), runeText)
                                    end
                                end
                            end
                        end

                        -- The described item is a synergy target: its lines name the held mod item.
                        local targets = ConchBlessing._synergyByTarget and ConchBlessing._synergyByTarget[subId]
                        if targets then
                            for _, entry in ipairs(targets) do
                                local d = ConchBlessing.ItemData[entry.key]
                                local typeMatches = entry.targetIsTrinket == nil
                                    or (entry.targetIsTrinket == true and descObj.ObjVariant == 350)
                                    or (entry.targetIsTrinket == false and descObj.ObjVariant == 100)
                                if typeMatches and d and d.id then
                                    if anyPlayerHas(d.id) then
                                        if shouldAppendSynergy(d.id, subId) then
                                            appendSynergy(itemIcon(d.id, d.type == "trinket"), entry.text)
                                        end
                                    else
                                        appendRuneLines(entry.key, nil, entry.text)
                                    end
                                end
                            end
                        end

                        -- The described item is the mod item: its lines name the held target.
                        local asMod = ConchBlessing._synergyByMod and ConchBlessing._synergyByMod[subId]
                        if asMod then
                            for _, entry in ipairs(asMod) do
                                if anyPlayerHas(entry.target, entry.targetIsTrinket) then
                                    if shouldAppendSynergy(subId, entry.target) then
                                        -- Use the synergy's declared type; detect it only when none was given.
                                        local isTrinket = entry.targetIsTrinket
                                        if isTrinket == nil then isTrinket = isTrinketId(entry.target) end
                                        eidDebugOnce("[EID Synergy] target " .. tostring(entry.target) .. " shown as "
                                            .. (isTrinket and "trinket" or "collectible"))
                                        appendSynergy(itemIcon(entry.target, isTrinket), entry.text)
                                    end
                                elseif entry.targetIsTrinket ~= true then
                                    -- A mod familiar's own line about Kronos (Seonnyeo, the Hermit Crab).
                                    appendRuneLines(nil, entry.target, entry.text)
                                end
                            end
                        end
                        return descObj
                    end
                )

                -- A rune that shares an item's lines (Thurisaz, Kronos's) lists on its own
                -- description every held item's line, as that item's description does
                -- (user, 2026-11-14). Each line opens with the held item's icon.
                EID:addDescriptionModifier(
                    "ConchBlessing_RuneSynergies",
                    function(descObj)
                        return descObj.ObjType == 5 and descObj.ObjVariant == 300
                            and PocketSynergies.byCard(descObj.ObjSubType) ~= nil
                    end,
                    function(descObj)
                        local rune = PocketSynergies.byCard(descObj.ObjSubType)
                        local item = rune and PocketSynergies.item(rune)
                        if not (item and type(item.id) == "number" and item.id > 0) then return descObj end
                        local lang = resolveModLang()
                        -- The item's own lines, one for each held target.
                        local own = ConchBlessing._synergyByMod and ConchBlessing._synergyByMod[item.id]
                        for _, entry in ipairs(own or {}) do
                            if anyPlayerHas(entry.target, entry.targetIsTrinket) then
                                local isTrinket = entry.targetIsTrinket
                                if isTrinket == nil then isTrinket = isTrinketId(entry.target) end
                                local text = PocketSynergies.text(rune, entry.target, isTrinket, entry.text)
                                if text then appendSynergyLines(descObj, lang, itemIcon(entry.target, isTrinket), text) end
                            end
                        end
                        -- Other mod items' lines about the item, one for each held item
                        -- (Seonnyeo's and the Hermit Crab's about Kronos).
                        local about = ConchBlessing._synergyByTarget and ConchBlessing._synergyByTarget[item.id]
                        for _, entry in ipairs(about or {}) do
                            local d = ConchBlessing.ItemData[entry.key]
                            local isTrinket = d and d.type == "trinket"
                            if entry.targetIsTrinket ~= true and d and d.id and anyPlayerHas(d.id, isTrinket) then
                                local text = PocketSynergies.text(rune, d.id, isTrinket, entry.text)
                                if text then appendSynergyLines(descObj, lang, itemIcon(d.id, isTrinket), text) end
                            end
                        end
                        return descObj
                    end
                )
            end
        end

        ConchBlessing._didGenerateConchDescriptions = true
        ConchBlessing.printDebug("Conch mode descriptions generated successfully!")

        local function registerEIDIcons()
            if ConchBlessing._eidIconsAdded then return end
            if EID then
                ConchBlessing.printDebug("Adding item icons to EID after game start...")
                
                local ICON_PATHS = {
                    collectibles = "gfx/items/collectibles/",
                    ui = "gfx/ui/"
                }
                
                -- Rep/Rep+ safe: use our minimal 1-layer ANM2 template and size via EID's width/height
                local conchIconSprite = Sprite()
                conchIconSprite:Load("gfx/ui/eid_icon_template_third.anm2", true)
                ConchBlessing.printDebug("[EID Icon] Template(1/3) loaded (conch)")
                conchIconSprite:ReplaceSpritesheet(0, ICON_PATHS.ui .. 'MagicConch.png', true)
                ConchBlessing.printDebug("[EID Icon] Spritesheet replaced (conch)")
                conchIconSprite:LoadGraphics()
                EID:addIcon("ConchMode", "Idle", 0, 16, 16, 9, 5, conchIconSprite)
                -- Also register a dedicated mod-indicator icon key
                EID:addIcon("ConchBlessing ModIcon", "Idle", 0, 16, 16, 9, 5, conchIconSprite)
                
                for itemKey, itemData in pairs(ConchBlessing.ItemData) do
                    local iconName = "icon_" .. string.lower(itemKey)
                    local iconPath = ""
                    
                    if itemData.type == "active" or itemData.type == "passive" then
                        iconPath = ICON_PATHS.collectibles .. string.lower(itemKey) .. ".png"
                    elseif itemData.type == "trinket" then
                        iconPath = "gfx/items/trinkets/" .. string.lower(itemKey) .. ".png"
                    elseif itemData.type == "familiar" then
                        iconPath = ICON_PATHS.collectibles .. string.lower(itemKey) .. ".png"
                    else
                        iconPath = ICON_PATHS.collectibles .. string.lower(itemKey) .. ".png"
                    end
                    
                    local success, itemIconSprite = pcall(function()
                        local sprite = Sprite()
                        sprite:Load("gfx/ui/eid_icon_template_half.anm2", true)
                        ConchBlessing.printDebug("[EID Icon] Template(1/2) loaded for " .. itemKey)
                        sprite:ReplaceSpritesheet(0, iconPath, true)
                        ConchBlessing.printDebug("[EID Icon] Spritesheet replaced for " .. itemKey .. ", path=" .. iconPath)
                        sprite:LoadGraphics()
                        return sprite
                    end)
                    
                    if success and itemIconSprite then
                        ConchBlessing.printDebug("Attempting to add EID icon: " .. iconName .. " with path: " .. iconPath)
                        EID:addIcon(iconName, "Idle", 0, 16, 16, 10, 5, itemIconSprite)
                        ConchBlessing.printDebug("Successfully added EID icon for " .. itemKey .. ": " .. iconName .. " -> " .. iconPath)
                    else
                        ConchBlessing.printDebug("Failed to create sprite for " .. itemKey .. " (path: " .. iconPath .. ")")
                    end
                end
                
                -- Ensure EID mod indicator shows our mod name and icon (like Epiphany)
                local prevCurrentMod = EID._currentMod
                EID._currentMod = "Conch's Blessing"
                EID.ModIndicator = EID.ModIndicator or {}
                EID.ModIndicator["Conch's Blessing"] = EID.ModIndicator["Conch's Blessing"] or { Name = "Conch's Blessing", Icon = nil }
                -- The shown name follows our language (eid_language.lua).
                if ConchBlessing.EID and ConchBlessing.EID.applyModIndicatorName then
                    ConchBlessing.EID.applyModIndicatorName()
                elseif EID.setModIndicatorName then
                    EID:setModIndicatorName("Conch's Blessing")
                end
                if EID.setModIndicatorIcon then
                    EID:setModIndicatorIcon("ConchBlessing ModIcon")
                end
                -- restore previous mod context to avoid affecting other mods
                EID._currentMod = prevCurrentMod

                ConchBlessing.printDebug("Item icons added to EID successfully!")
                ConchBlessing._eidIconsAdded = true
                
                if EID and EID.icons then
                    ConchBlessing.printDebug("EID icons loaded. Available icons:")
                    for iconName, _ in pairs(EID.icons) do
                        ConchBlessing.printDebug("  - " .. iconName)
                    end
                else
                    ConchBlessing.printDebug("Warning: EID.icons not available")
                end
            else
                ConchBlessing.printDebug("EID not available during POST_GAME_STARTED")
            end
        end

        ConchBlessing:AddCallback(ModCallbacks.MC_POST_GAME_STARTED, function()
            registerEIDIcons()
        end)

        ConchBlessing:AddCallback(ModCallbacks.MC_POST_UPDATE, function()
            if EID and not ConchBlessing._eidIconsAdded then
                ConchBlessing.printDebug("EID detected late; registering icons now...")
                registerEIDIcons()
            end
        end)
    else
        ConchBlessing.printDebug("Conch mode descriptions already generated; skipping.")
    end
    
    ConchBlessing.printDebug("Scripts loaded successfully!")
end

loadAllItems()

-- All behavior modules now exist, so register their callbacks before the first
-- MC_POST_GAME_STARTED dispatch. The manager keeps its game-start hook only as
-- a fallback for unusual load ordering.
if ConchBlessing.CallbackManager
    and type(ConchBlessing.CallbackManager.registerAllCallbacks) == "function"
then
    ConchBlessing.CallbackManager.registerAllCallbacks()
else
    ConchBlessing.printError("CallbackManager unavailable after item script loading")
end

-- Signal that ItemData is fully loaded and ready
ConchBlessing.ItemDataReady = true
ConchBlessing.printDebug("ItemData is now fully loaded and ready for use!")

-- item pools are handled in the XML file (content/itempools.xml)
ConchBlessing.printDebug("Item pools are handled in the XML file (content/itempools.xml)")

-- item management functions (add as needed)

-- Apply natural spawn setting: remove our items from pools unless enabled
local function applyNaturalSpawnSetting()
    local pool = Game():GetItemPool()
    if not pool then return end
    local cfg = ConchBlessing.Config or {}
    local allowGlobal = cfg.naturalSpawn
    local allowCollectibles = (cfg.spawnCollectibles == true)
    local allowTrinkets = (cfg.spawnTrinkets == true)
    for _, itemData in pairs(ConchBlessing.ItemData) do
        if itemData.id and itemData.id ~= -1 then
            local isTrinket = (itemData.type == "trinket")
            local allowType = isTrinket and allowTrinkets or allowCollectibles
            -- legacy global toggle still grants allow if ON
            if not (allowGlobal or allowType) then
                -- Remove from all pools (call once is enough; engine tracks per-pool)
                if isTrinket then
                    ConchBlessing.printDebug("[Pool] Removing trinket from pools: id=" .. tostring(itemData.id))
                    pool:RemoveTrinket(itemData.id)
                else
                    ConchBlessing.printDebug("[Pool] Removing collectible from pools: id=" .. tostring(itemData.id))
                    pool:RemoveCollectible(itemData.id)
                end
            end
        end
    end
end

ConchBlessing:AddCallback(ModCallbacks.MC_POST_GAME_STARTED, function()
    applyNaturalSpawnSetting()
end)

-- Also apply when entering a new level (fresh pools)
ConchBlessing:AddCallback(ModCallbacks.MC_POST_NEW_LEVEL, function()
    applyNaturalSpawnSetting()
end)

-- Ensure minus chain evolution logic is loaded
pcall(function() require("scripts.items.trinkets.minus_chain") end)

-- Dev tooling (the cb test benches and probes) loads from scripts/dev/init.lua,
-- which core loads last; the Workshop package leaves it out.
