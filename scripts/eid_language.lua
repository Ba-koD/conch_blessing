local require = ConchBlessingRequire or require -- reloadable loader, see main.lua
-- EID Language Support for Conch's Blessing
-- Handles multilingual item descriptions and names for EID mod

local isc = require("scripts.lib.isaacscript-common")
local Locale = require("scripts.locale.init")

-- Effective mod language: explicit selection or the configured automatic/date policy.
local function getCurrentLang()
    local ConchBlessing_Config = require("scripts.conch_blessing_config")
    return ConchBlessing_Config.GetCurrentLanguage()
end

ConchBlessing.EID = ConchBlessing.EID or {}

-- EID keeps one display name per mod (ModIndicator[key].Name) and reads it on
-- every draw, so ours follows the language our descriptions are shown in:
-- 소라고둥의 축복 in Korean (user request 2026-11-20). The key EID tags our
-- items with stays "Conch's Blessing".
local MOD_KEY = "Conch's Blessing"
local MOD_NAME_PATH = "ui.eid.mod_name"
ConchBlessing.EID.applyModIndicatorName = function()
    if not EID then return nil end
    EID.ModIndicator = EID.ModIndicator or {}
    local entry = EID.ModIndicator[MOD_KEY]
    if type(entry) ~= "table" then
        entry = { Name = MOD_KEY, Icon = nil }
        EID.ModIndicator[MOD_KEY] = entry
    end
    local name = Locale.textIn(getCurrentLang(), MOD_NAME_PATH)
    entry.Name = (type(name) == "string" and name ~= "" and name ~= MOD_NAME_PATH) and name or MOD_KEY
    return entry.Name
end
ConchBlessing._eidRegistered = ConchBlessing._eidRegistered or { } -- [type:id][native language] = text signature

local function resolveItemText(itemData)
    if type(itemData) ~= "table" then
        return nil, nil
    end

    local currentLang = getCurrentLang()
    local itemName = type(itemData.name) == "table"
        and (itemData.name[currentLang] or itemData.name.en)
        or itemData.name
    local itemDescription = type(itemData.description) == "table"
        and (itemData.description[currentLang] or itemData.description.en)
        or itemData.description
    return itemName, itemDescription
end

-- Use one localized path for real acquisitions and successful pedestal morphs.
-- Repentance+ routes this two-string overload through the same stacked streak
-- pool as pills/cards; keeping the existing overload also preserves older
-- runtimes where the optional stacking argument is unavailable.
ConchBlessing.EID.showItemText = function(itemData)
    local ok, shownOrError = pcall(function()
        local itemName, itemDescription = resolveItemText(itemData)
        if not itemName or not itemDescription then
            return false
        end

        local hud = Game():GetHUD()
        if not hud or type(hud.ShowItemText) ~= "function" then
            ConchBlessing.printDebug("HUD not available for ShowItemText")
            return false
        end

        hud:ShowItemText(itemName, itemDescription)
        return true
    end)
    if not ok then
        ConchBlessing.printError("[HUD] ShowItemText failed: " .. tostring(shownOrError))
        return false
    end
    return shownOrError == true
end

-- Internal variants such as urimal are not EID-native language codes. Keep a
-- deterministic native-language baseline and overlay only our own item entries
-- in EID's current native language. Never change EID's global language setting.
local NATIVE_LANGUAGES = {
    { source = "en", target = "en_us" },
    { source = "kr", target = "ko_kr" },
    { source = "ja", target = "ja_jp" },
    { source = "zh", target = "zh_cn" },
}

local function getEIDLanguage()
    local config = require("scripts.conch_blessing_config")
    if type(config.GetEIDLanguage) == "function" then return config.GetEIDLanguage() end
    -- Compatibility during a partial reload. Do not call EID:getLanguage():
    -- the provider can rewrite an invalid Config.Language while resolving it.
    local language = EID and EID.Config and EID.Config.Language
    if language and language ~= "auto" then
        for _, entry in ipairs(NATIVE_LANGUAGES) do
            if language == entry.target then return language end
        end
        if EID.descriptions and type(EID.descriptions[language]) == "table" then return language end
    end
    local gameLanguage = Options and Options.Language
    local gameMap = { kr = "ko_kr", jp = "ja_jp", ja = "ja_jp", zh = "zh_cn" }
    return gameMap[gameLanguage] or "en_us"
end

local function registrationLanguages()
    local active, effective = getEIDLanguage(), getCurrentLang()
    local languages, known = {}, {}
    local adapter = ConchBlessing.EID
    -- Retain visited native targets through a luamod reload, but never carry
    -- that bookkeeping to a replacement EID provider. Languages such as Polish
    -- have no Conch translation yet; their canonical base is English.
    if adapter._nativeLanguageProvider ~= EID then
        adapter._nativeLanguageProvider, adapter._extraNativeLanguages = EID, {}
    end
    for _, entry in ipairs(NATIVE_LANGUAGES) do
        known[entry.target] = true
        languages[#languages + 1] = {
            source = entry.target == active and effective or entry.source,
            target = entry.target,
        }
    end
    if not known[active] then adapter._extraNativeLanguages[active] = true end
    local extra = {}
    for target in pairs(adapter._extraNativeLanguages) do extra[#extra + 1] = target end
    table.sort(extra)
    for _, target in ipairs(extra) do
        languages[#languages + 1] = {
            source = target == active and effective or "en",
            target = target,
        }
    end
    return languages
end

local function extractText(field, langCode)
    if type(field) == "table" then field = field[langCode] or field.en end
    if type(field) == "table" then return table.concat(field, "\n") end
    return field
end

-- Type-prefixed keys keep a trinket and collectible sharing an ID separate.
-- The cache holds the actual registered text, so manual/date changes replace an
-- existing entry and leaving an override restores its canonical translation.
ConchBlessing.EID.addOptLangDescription = function(itemId, itemData)
    if not EID or type(EID.addCollectible) ~= "function" or type(EID.addTrinket) ~= "function" then return end
    if not itemData or not itemData.name or not itemData.eid then return end
    local isTrinket = itemData.type == "trinket"
    local regKey = (isTrinket and "T:" or "C:") .. tostring(itemId)
    local cache = ConchBlessing._eidRegistered
    cache[regKey] = cache[regKey] or {}
    for _, language in ipairs(registrationLanguages()) do
        local name = extractText(itemData.name, language.source)
        local description = extractText(itemData.eid, language.source)
        if name and description then
            local signature = name .. "\0" .. description
            if cache[regKey][language.target] ~= signature then
                if isTrinket then EID:addTrinket(itemId, description, name, language.target)
                else EID:addCollectible(itemId, description, name, language.target) end
                cache[regKey][language.target] = signature
            end
        end
    end
    ConchBlessing.EID[regKey] = {
        name = extractText(itemData.name, getCurrentLang()),
        description = extractText(itemData.eid, getCurrentLang()),
    }
end

-- Cards and runes (ConchBlessing.PocketData) register as cards, under their own
-- "K:" key, so a card never overwrites a collectible sharing its number.
ConchBlessing.EID.addOptLangCard = function(cardId, cardData)
    if not EID or type(EID.addCard) ~= "function" then return end
    if not cardData or not cardData.name or not cardData.eid then return end
    local regKey = "K:" .. tostring(cardId)
    local cache = ConchBlessing._eidRegistered
    cache[regKey] = cache[regKey] or {}
    for _, language in ipairs(registrationLanguages()) do
        local name = extractText(cardData.name, language.source)
        local description = extractText(cardData.eid, language.source)
        if name and description then
            local signature = name .. "\0" .. description
            if cache[regKey][language.target] ~= signature then
                EID:addCard(cardId, description, name, language.target)
                cache[regKey][language.target] = signature
            end
        end
    end
    -- Clear Rune and Blank Card read a card's copy charge and rune flag here.
    if type(EID.addCardMetadata) == "function" and cardData.mimiccharge then
        EID:addCardMetadata(cardId, cardData.mimiccharge, cardData.type == "rune")
    end
    ConchBlessing.EID.addCardIcon(cardId, cardData)
end

-- EID has icons only for the vanilla cards; a modded card without a "Card<id>"
-- icon shows a blank card in EID's descriptions, Inventory Descriptions' lists
-- and Item Pool Manager. Ours draw their pocket-slot art at half size (the
-- floor pickup's HUDSmall animation), placed in the line where
-- generate_pocket_assets.py measured it (scripts/items/cards/eid_icons.lua).
local cardIconSprites = {}
-- Loaded at startup: a module first required later is searched for in another
-- mod's folder and is not found (see main.lua).
local okIcons, icons = pcall(require, "scripts.items.cards.eid_icons")
ConchBlessing.EID.addCardIcon = function(cardId, cardData)
    if not EID or type(EID.addIcon) ~= "function" or not cardData or not cardData.anm2 then return end
    if cardIconSprites[cardId] then return end
    local geometry = okIcons and type(icons) == "table" and icons[cardData.key] or nil
    if not geometry then
        ConchBlessing.printError("[EID] no icon placement for card " .. tostring(cardData.key))
        return
    end
    local sprite = Sprite()
    sprite:Load("gfx/" .. cardData.anm2, true)
    if ConchBlessing.AprilFools then ConchBlessing.AprilFools.Watch(sprite) end
    EID:addIcon("Card" .. cardId, "HUDSmall", 0, geometry.width, geometry.height, geometry.left, geometry.top, sprite)
    cardIconSprites[cardId] = sprite
end

ConchBlessing.EID.AddEIDCollectible = function(id, name, description, eidDescription)
    if EID then
        EID:addCollectible(id, eidDescription, name)
    end

    ConchBlessing.EID[id] = {
        name = name,
        description = description
    }
end

-- A trinket's golden / Mom's Box `specials` for one language, as registration
-- reads them: that language's own table (Locale.applyItemData keeps it as
-- specials.<lang>), else English's, and each key else ItemData's own.
local function specialsPicker(specials, langCode)
    local own = type(specials[langCode]) == "table" and specials[langCode]
        or type(specials.en) == "table" and specials.en or nil
    return function(key)
        if own and own[key] ~= nil then return own[key] end
        return specials[key]
    end
end

-- Our EID description modifier (conch_blessing_items.lua) scales a trinket's
-- `specials.normal` numbers for a golden copy (+1) and Mom's Box (+1). EID's own
-- golden trinket modifier runs before ours and has already rewritten the text of
-- every other form: per-state arrays or strings put their numbers in place,
-- `append` adds a line and a plain number (Time =, F-) is multiplied by EID
-- itself. Scaling those again counts them twice (a golden Wrong Answer Note read
-- 200%/100% instead of 100%/50%) or breaks EID's colour (Time = Power's 0.012 lost
-- its gold after the 0). Only a `normal` list with no per-state lists is scaled
-- here, as C-/B-/A- use it: its registration puts each number back unchanged.
ConchBlessing.EID.scaleSpecialsText = function(text, specials, langCode, scale)
    if type(text) ~= "string" or type(specials) ~= "table" or type(scale) ~= "number" or scale <= 1 then
        return text
    end
    local pick = specialsPicker(specials, langCode)
    local normal = pick("normal")
    if type(normal) ~= "table" or pick("append") ~= nil or pick("moms_box") ~= nil or pick("both") ~= nil then
        return text
    end
    local values = {}
    for _, v in ipairs(normal) do
        if type(v) == "number" then values[#values + 1] = v end
    end
    -- Replace exact tokens: a decimal form (4.0) when the text has one, else the
    -- whole number (4), never a digit inside a longer number.
    for _, v in ipairs(values) do
        local sDec = string.format("%.1f", v)
        local patDec = "%f[%d]" .. sDec:gsub('%.', '%%.') .. "%f[^%d]"
        if text:find(patDec) then
            local rep = "{{ColorYellow}}" .. string.format("%.1f", v * scale) .. "{{CR}}"
            text = text:gsub(patDec, rep)
        else
            local patInt = "%f[%d]" .. tostring(math.floor(v + 0.0)) .. "%f[^%d]"
            text = text:gsub(patInt, function()
                return "{{ColorYellow}}" .. tostring(math.floor(v * scale + 0.0)) .. "{{CR}}"
            end)
        end
    end
    return text
end

-- Register all items with EID
ConchBlessing.EID.registerAllItems = function()
    ConchBlessing.printDebug("Registering all items with EID...")

    local languages = registrationLanguages()

    -- 1.5) Ensure EID mod context for proper mod name tagging on registrations
    local prevCurrentMod = EID and EID._currentMod
    if EID then
        EID._currentMod = "Conch's Blessing"
        ConchBlessing.EID.applyModIndicatorName()
    end

    -- 1.75) Build separate origin mappings by type to support IDs that exist as both collectible and trinket (Separate mappings solve ID collision issues like 109 and 145)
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

    ConchBlessing.printDebug("Building origin mappings for EID descriptions...")
    for itemKey, itemData in pairs(ConchBlessing.ItemData) do
        if itemData.origin and itemData.flag then
            local originID, originIsTrinkExp = resolveOriginAny(itemData.origin)
            if type(originID) ~= "number" or originID <= 0 then
                ConchBlessing.printError("  Invalid origin ID for " .. itemKey .. ": " .. tostring(originID))
            else
                -- Determine origin type: explicit > auto-detect
                local originIsTrinket = originIsTrinkExp
                ConchBlessing.printDebug("[EID] Processing origin for " .. itemKey .. ": originID=" .. tostring(originID) .. ", explicitType=" .. tostring(originIsTrinkExp))
                
                if originIsTrinket == nil then
                    -- Auto-detect from game config only if type not explicitly specified
                    local cfg = Isaac.GetItemConfig()
                    local hasTrinket = (cfg and cfg:GetTrinket(originID) ~= nil) or false
                    local hasCollectible = (cfg and cfg:GetCollectible(originID) ~= nil) or false
                    ConchBlessing.printDebug("[EID] Auto-detecting origin ID " .. tostring(originID) .. ": hasTrinket=" .. tostring(hasTrinket) .. ", hasCollectible=" .. tostring(hasCollectible))
                    
                    if hasTrinket and not hasCollectible then
                        originIsTrinket = true
                    elseif hasCollectible and not hasTrinket then
                        originIsTrinket = false
                    else
                        -- Ambiguous: skip this origin
                        ConchBlessing.printDebug("[EID] Ambiguous origin ID " .. tostring(originID) .. " for " .. itemKey .. "; requires explicit type declaration")
                        originIsTrinket = nil
                    end
                end
                
                -- Map to appropriate category
                if originIsTrinket == true then
                    if not originItemFlags.trinket[originID] then
                        originItemFlags.trinket[originID] = {}
                    end
                    table.insert(originItemFlags.trinket[originID], itemKey)
                    ConchBlessing.printDebug("[EID] Mapped " .. itemKey .. " to TRINKET origin " .. tostring(originID) .. " (flag: " .. itemData.flag .. ")")
                elseif originIsTrinket == false then
                    if not originItemFlags.collectible[originID] then
                        originItemFlags.collectible[originID] = {}
                    end
                    table.insert(originItemFlags.collectible[originID], itemKey)
                    ConchBlessing.printDebug("[EID] Mapped " .. itemKey .. " to COLLECTIBLE origin " .. tostring(originID) .. " (flag: " .. itemData.flag .. ")")
                else
                    ConchBlessing.printDebug("[EID] FAILED to map " .. itemKey .. " - originIsTrinket is nil")
                end
            end
        end
    end

    -- Expose origin maps for EID modifier use
    ConchBlessing._originItemFlags = originItemFlags
    ConchBlessing.printDebug("Origin mappings built successfully!")

    -- 2) Register base names/descriptions in the resolved language
    for itemKey, itemData in pairs(ConchBlessing.ItemData) do
        local itemId = itemData.id
        if itemId and itemId ~= -1 then
            ConchBlessing.EID.addOptLangDescription(itemId, itemData)
            -- Prevent cross-type bleed: if trinket id collides with collectible id, ensure we only register by type
            -- addOptLangDescription now uses type-prefixed keys internally, so nothing else needed here
        else
            ConchBlessing.printDebug("Skipping " .. itemKey .. " - invalid item ID")
        end
    end
    for _, cardData in pairs(ConchBlessing.PocketData or {}) do
        if type(cardData.id) == "number" and cardData.id > 0 then
            ConchBlessing.EID.addOptLangCard(cardData.id, cardData)
        end
    end

    -- 3) Register specials (Golden/Mom's Box) for ALL available languages
    -- Supported languages for registration
    local canRegisterSpecials = type(EID.CreateDescriptionTableIfMissing) == "function"
        and type(EID.addGoldenTrinketTable) == "function" and type(EID.descriptions) == "table"
    
    local function getBaseEidTextForLang(itemData, langCode)
        local eidSrc = itemData.eid
        local langEid
        if type(eidSrc) == "table" then
            langEid = eidSrc[langCode] or eidSrc["en"]
        else
            langEid = eidSrc
        end
        local baseText = ""
        if type(langEid) == "table" then
            baseText = table.concat(langEid, "\n")
        else
            baseText = tostring(langEid or "")
        end
        return baseText
    end

    local function replaceNumbersInOrder(text, values, colorGold)
        local i = 1
        local function repl(num)
            local v = values[i]
            if v ~= nil then
                i = i + 1
                local s = tostring(v)
                if colorGold then return "{{ColorGold}}" .. s .. "{{CR}}" end
                return s
            end
            i = i + 1
            return num
        end
        return text:gsub("%d*%.?%d+", repl)
    end

    for key, data in pairs(ConchBlessing.ItemData or {}) do
        if data and data.type == "trinket" and data.id and data.id ~= -1 and data.specials and canRegisterSpecials then
            local specTop = data.specials
            
            -- Register for each supported language
            for _, language in ipairs(languages) do
                local langCode, targetEidLang = language.source, language.target
                local pick = specialsPicker(specTop, langCode)
                local aVal = pick("append")
                local nVal = pick("normal")
                local mVal = pick("moms_box")
                local bVal = pick("both")

                if type(aVal) == "table" and #aVal > 0 then
                    -- Append mode: the golden/Mom's Box effect is an extra line rather
                    -- than a bigger number, so the base description stays as written.
                    -- EID reads this table as { golden, moms_box, both }.
                    local appended = {}
                    for i = 1, #aVal do appended[i] = tostring(aVal[i]) end
                    EID:CreateDescriptionTableIfMissing("goldenTrinketEffects", targetEidLang)
                    EID.descriptions[targetEidLang].goldenTrinketEffects[data.id] = appended
                    -- GoldenTrinketData is language-independent; register it once.
                    if targetEidLang == "en_us" then
                        EID:addGoldenTrinketTable(data.id, { append = true })
                    end
                    ConchBlessing.printDebug("[EID] Golden trinket append registered for " .. key .. " (" .. targetEidLang .. ")")
                elseif nVal ~= nil or mVal ~= nil or bVal ~= nil then
                    if type(nVal) == "table" then
                        -- Array full replace for this language
                        local base = getBaseEidTextForLang(data, langCode)
                        local ln = nVal
                        local lm = (type(mVal) == "table") and mVal or ln
                        local lb = (type(bVal) == "table") and bVal or lm
                        local t1 = replaceNumbersInOrder(base, ln, false)
                        local t2 = replaceNumbersInOrder(base, lm, true)
                        local t3 = replaceNumbersInOrder(base, lb, true)
                        EID:CreateDescriptionTableIfMissing("goldenTrinketEffects", targetEidLang)
                        EID.descriptions[targetEidLang].goldenTrinketEffects[data.id] = { t1, t2, t3 }
                        -- Only call addGoldenTrinketTable once (for en_us as base)
                        if targetEidLang == "en_us" then
                            EID:addGoldenTrinketTable(data.id, { fullReplace = true })
                        end
                        ConchBlessing.printDebug("[EID] Golden trinket fullReplace registered for " .. key .. " (" .. targetEidLang .. ")")
                    else
                        local num = tonumber(nVal)
                        if num then
                            -- Numeric multiplier (language-independent, only register once)
                            if targetEidLang == "en_us" then
                                EID:CreateDescriptionTableIfMissing("goldenTrinketData", targetEidLang)
                                EID.descriptions[targetEidLang].goldenTrinketData[data.id] = { t = { num } }
                                ConchBlessing.printDebug("[EID] Golden trinket multiplier registered for " .. key .. ": " .. tostring(num))
                            end
                        else
                            -- String find/replace for this language
                            EID:CreateDescriptionTableIfMissing("goldenTrinketEffects", targetEidLang)
                            local repl = {
                                tostring(nVal or ""),
                                tostring(mVal or nVal or ""),
                                tostring(bVal or mVal or nVal or "")
                            }
                            EID.descriptions[targetEidLang].goldenTrinketEffects[data.id] = repl
                            -- Only call addGoldenTrinketTable once (for en_us as base)
                            if targetEidLang == "en_us" then
                                EID:addGoldenTrinketTable(data.id, { findReplace = true })
                            end
                            ConchBlessing.printDebug("[EID] Golden trinket findReplace registered for " .. key .. " (" .. targetEidLang .. ")")
                        end
                    end
                end
            end
        end
    end

    -- Restore previous EID mod context
    if EID then EID._currentMod = prevCurrentMod end

    ConchBlessing.printDebug("EID registration complete!")
end

-- Register a simple EID Mod Indicator for Conch's Blessing
if EID then
    -- Ensure proper mod context and ModIndicator entry (mirrors EID's own RegisterMod override pattern)
    local prevCurrentMod = EID._currentMod
    EID._currentMod = "Conch's Blessing"

    -- Set indicator name (in our language) and icon
    ConchBlessing.EID.applyModIndicatorName()
    if EID.setModIndicatorIcon then
        -- Prefer dedicated mod icon; fallback to ConchMode if needed
        local ok = pcall(function() EID:setModIndicatorIcon("ConchBlessing ModIcon") end)
        if not ok then pcall(function() EID:setModIndicatorIcon("ConchMode") end) end
    end
    -- restore previous mod context to not affect other mods
    EID._currentMod = prevCurrentMod
end

-- Registration is scoped to the provider object, registry and resolved language.
-- A reload can keep the ConchBlessing table alive, while a late EID load can replace
-- the provider object entirely. Neither can reuse another provider's text cache.
local registeredProvider, registeredItems, registeredSignature, registrationError
local registeredLang, registeredEidLang, registeredSpecials
local registerItems = ConchBlessing.EID.registerAllItems
ConchBlessing.EID.registerAllItems = function()
    if not EID or type(EID.addCollectible) ~= "function" or type(EID.addTrinket) ~= "function" then return false end
    local provider, previousMod = EID, EID._currentMod
    local ok, err = pcall(registerItems)
    provider._currentMod = previousMod
    if not ok then
        if registrationError ~= tostring(err) then
            ConchBlessing.printError("[EID] Language registration failed: " .. tostring(err))
            registrationError = tostring(err)
        end
        return false
    end
    registrationError = nil
    return true
end

-- EID's own "Overridden by" / "Overrides" lines, the ones Brimstone and Epic Fetus
-- show for the weapons they replace. A row's `eidOverrides` names the collectibles
-- (CollectibleType without its prefix, or `own:KEY` for one of this mod's) whose
-- attacks the item replaces; holding the
-- item shows "<item>에 의해 무효화" on theirs, holding one of them shows "<it>을(를)
-- 무효화" on the item's, in EID's own words and language. The layer sits above every
-- vanilla weapon override (Spirit Sword's 1000), so those lines give way to ours.
-- The entries carry `conchBlessing` = the row key: they are added once per provider,
-- and a reload or unload takes ours out first, since EID only ever appends them.
-- An override a third item undoes (user: "단순 무효화였다가 다시 살아나는 시너지는
-- 그 조건에 따라서 표시해주고", "조건이면 무효화 숨김") is hidden, on both sides,
-- while any player holds one: an entry `{ "NAME", unless = { names } }` names its
-- own, and the row's `eidOverridesUnless` those of every entry (a weapon item
-- that wins over the row's own weapon).
local OVERRIDE_LAYER = 1100
local overridesProvider

local function removeOwnConditionals(provider)
    local conditions = type(provider) == "table" and provider.DescriptionConditions
    if type(conditions) ~= "table" then return end
    for _, list in pairs(conditions) do
        if type(list) == "table" then
            for k = #list, 1, -1 do
                if type(list[k]) == "table" and list[k].conchBlessing then table.remove(list, k) end
            end
        end
    end
end

-- A collectible named as `eidOverrides` does ("NAME", "own:KEY"), or nil, reported.
local function collectibleNamed(name)
    local ownKey = tostring(name):match("^own:(.+)$")
    local id
    if ownKey then
        local row = type(ConchBlessing.ItemData) == "table" and ConchBlessing.ItemData[ownKey]
        id = type(row) == "table" and row.type ~= "trinket" and row.id or nil
    else
        id = type(CollectibleType) == "table" and CollectibleType["COLLECTIBLE_" .. tostring(name)]
    end
    if type(id) == "number" and id > 0 then return id end
    ConchBlessing.printError("[EID] eidOverrides names no collectible: " .. tostring(name))
    return nil
end

-- A row's overrides: { id, unless = { ids } } each (nil for a row without them).
function ConchBlessing.EID.overrideEntries(itemData)
    local names = type(itemData) == "table" and itemData.eidOverrides
    if type(names) ~= "table" then return nil end
    local shared = type(itemData.eidOverridesUnless) == "table" and itemData.eidOverridesUnless or {}
    local entries = {}
    for _, entry in ipairs(names) do
        local name = type(entry) == "table" and entry[1] or entry
        local id = collectibleNamed(name)
        if id then
            local unless = {}
            local own = type(entry) == "table" and type(entry.unless) == "table" and entry.unless or {}
            for _, list in ipairs({ shared, own }) do
                for _, other in ipairs(list) do unless[#unless + 1] = collectibleNamed(other) end
            end
            entries[#entries + 1] = { id = id, unless = unless }
        end
    end
    return entries
end

-- The collectible IDs a row's `eidOverrides` names (nil for a row without them).
function ConchBlessing.EID.overriddenIds(itemData)
    local entries = ConchBlessing.EID.overrideEntries(itemData)
    if not entries then return nil end
    local ids = {}
    for _, entry in ipairs(entries) do ids[#ids + 1] = entry.id end
    return ids
end

-- One side of an override that `unless` undoes: EID's own item condition
-- (AddItemConditional's name and icon) that also asks that no one holds any of them.
local function addUnlessSide(provider, described, owned, text, unless, key)
    provider.collectiblesToCheck[owned] = true
    for _, id in ipairs(unless) do provider.collectiblesToCheck[id] = true end
    local tvs = "5.100." .. owned
    provider:AddConditional({ described }, function()
        if not provider:ConditionalItemCheck(owned, true) then return false end
        for _, id in ipairs(unless) do
            if provider:ConditionalItemCheck(id, true) then return false end
        end
        return true
    end, text, { layer = OVERRIDE_LAYER, checkLayers = true, conchBlessing = key,
        variableText = "{{NameOnly" .. tvs .. "}}", bulletpoint = "Item" .. tvs })
end

local function addOverrides(provider, key, itemId, entries)
    local canAsk = type(provider.AddConditional) == "function" and type(provider.ConditionalItemCheck) == "function"
        and type(provider.collectiblesToCheck) == "table"
    local plain, undone = {}, {}
    for _, entry in ipairs(entries) do
        -- an EID without those calls gets the plain line, as before
        if #entry.unless > 0 and canAsk then undone[#undone + 1] = entry else plain[#plain + 1] = entry.id end
    end
    if #plain > 0 then
        provider:AddSynergyConditional(plain, itemId, "Overridden", "Overrides",
            { layer = OVERRIDE_LAYER, checkLayers = true, conchBlessing = key })
    end
    for _, entry in ipairs(undone) do
        addUnlessSide(provider, entry.id, itemId, "Overridden", entry.unless, key)
        addUnlessSide(provider, itemId, entry.id, "Overrides", entry.unless, key)
    end
end

local function registerOverrides()
    if not EID or overridesProvider == EID then return end
    if type(EID.AddSynergyConditional) ~= "function" or type(EID.DescriptionConditions) ~= "table" then return end
    removeOwnConditionals(EID)
    for key, itemData in pairs(ConchBlessing.ItemData) do
        local entries = ConchBlessing.EID.overrideEntries(itemData)
        if entries and #entries > 0 and type(itemData.id) == "number" and itemData.id > 0 then
            local ok, err = pcall(addOverrides, EID, key, itemData.id, entries)
            if not ok then
                removeOwnConditionals(EID)
                overridesProvider = EID -- reported once, not again every update
                ConchBlessing.printError("[EID] Override lines failed for " .. key .. ": " .. tostring(err))
                return
            end
        end
    end
    overridesProvider = EID
end

if ModCallbacks.MC_PRE_MOD_UNLOAD then
    ConchBlessing:AddCallback(ModCallbacks.MC_PRE_MOD_UNLOAD, function(_, unloaded)
        if unloaded ~= ConchBlessing and unloaded ~= ConchBlessing.originalMod then return end
        removeOwnConditionals(overridesProvider)
        overridesProvider = nil
    end)
end

local function ensureDescriptionsRegistered(force)
    if not EID or type(EID.addCollectible) ~= "function" or type(EID.addTrinket) ~= "function" then return false end
    if overridesProvider ~= EID then registerOverrides() end
    local specialsReady = type(EID.CreateDescriptionTableIfMissing) == "function"
        and type(EID.addGoldenTrinketTable) == "function" and type(EID.descriptions) == "table"
    -- Asked every update and render: compare the parts before building a string.
    local lang, eidLang = getCurrentLang(), getEIDLanguage()
    if not force and registeredProvider == EID and registeredItems == ConchBlessing.ItemData
        and registeredLang == lang and registeredEidLang == eidLang and registeredSpecials == specialsReady then
        return true
    end
    local signature = lang .. ":" .. eidLang .. ":" .. tostring(specialsReady)
    if registeredProvider ~= EID then ConchBlessing._eidRegistered = {} end
    if not ConchBlessing.EID.registerAllItems() then return false end
    registeredProvider, registeredItems, registeredSignature = EID, ConchBlessing.ItemData, signature
    registeredLang, registeredEidLang, registeredSpecials = lang, eidLang, specialsReady
    ConchBlessing._eidDescriptionsRegistered = true
    return true
end

-- Also used by MCM and locale probes while the simulation is paused.
ConchBlessing.EID.refreshLanguage = function() return ensureDescriptionsRegistered(true) end
ensureDescriptionsRegistered()

-- EID fixes its highest collectible ID the first time GetMaxCollectibleID runs. Mods load,
-- and register their items, in metadata-name order and ours sorts near the end, so a mod
-- that ran an EID item scan while loading leaves our items out of EID's item lists
-- (Inventory Descriptions, Bag of Crafting, D4) for the whole session. That cache cannot be
-- reset from here, so report it once. By game start every item is registered, so calling
-- it here never fixes the range too low itself.
local itemRangeReported
local function reportShortEIDItemRange()
    if itemRangeReported or not EID or type(EID.GetMaxCollectibleID) ~= "function" then return end
    local highest
    for _, itemData in pairs(ConchBlessing.ItemData) do
        local id = itemData.id
        if itemData.type ~= "trinket" and type(id) == "number" and id > 0 and (not highest or id > highest) then
            highest = id
        end
    end
    if not highest then return end
    local ok, eidHighest = pcall(EID.GetMaxCollectibleID, EID)
    if not ok or type(eidHighest) ~= "number" or eidHighest >= highest then return end
    itemRangeReported = true
    ConchBlessing.printError(string.format(
        "[EID] EID's item list ends at collectible %d but ours reach %d: a mod that loaded earlier"
            .. " ran an EID item scan while loading, so EID's item lists miss our items until restart",
        eidHighest, highest))
end

ConchBlessing:AddCallback(ModCallbacks.MC_POST_GAME_STARTED, function()
    ensureDescriptionsRegistered(true)
    reportShortEIDItemRange()
end)
ConchBlessing:AddCallback(ModCallbacks.MC_POST_UPDATE, function()
    ensureDescriptionsRegistered()
end)
if ModCallbacks.MC_POST_RENDER then
    ConchBlessing:AddCallback(ModCallbacks.MC_POST_RENDER, function()
        ensureDescriptionsRegistered()
    end)
end

ConchBlessing:AddCallbackCustom(
    isc.ModCallbackCustom.PRE_ITEM_PICKUP,
    function(_, player, pickingUpItem)
        ConchBlessing.printDebug("PRE_ITEM_PICKUP called with player: " .. tostring(player) .. ", pickingUpItem: " .. tostring(pickingUpItem))

        if not pickingUpItem then
            return
        end

        -- Support both lowercase and engine field casing
        local itemType = pickingUpItem.itemType or pickingUpItem.ItemType
        local subType = pickingUpItem.subType or pickingUpItem.SubType
        local targetIsTrinket = (itemType == ItemType.ITEM_TRINKET)
        if itemType == nil then
            -- Fallback to variant-based inference
            local variant = pickingUpItem.variant or pickingUpItem.Variant
            targetIsTrinket = (variant == PickupVariant.PICKUP_TRINKET)
        end
        if type(subType) ~= "number" then return end
        -- Strip golden trinket flag for comparison
        if targetIsTrinket and subType >= 32768 then
            subType = subType - 32768
        end

        local found = nil
        for _, itemData in pairs(ConchBlessing.ItemData) do
            if itemData and itemData.id == subType then
                local isDataTrinket = (itemData.type == "trinket")
                if (targetIsTrinket and isDataTrinket) or ((not targetIsTrinket) and (not isDataTrinket)) then
                    found = itemData
                    break
                end
            end
        end
        if not found then
            ConchBlessing.printDebug("PRE_ITEM_PICKUP: no matching itemData for itemType=" .. tostring(itemType) .. ", subType=" .. tostring(subType))
            return
        end

        ConchBlessing.EID.showItemText(found)
    end
)
