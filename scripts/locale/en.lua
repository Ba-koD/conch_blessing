-- English text for Conch's Blessing, and the fallback for every other language.
-- Pure data: strings, numbers and tables only (tools read this file without Lua).
--
-- items.<KEY> matches ConchBlessing.ItemData.<KEY> in scripts/conch_blessing_items.lua:
--   name, description   pickup title and subtitle
--   eid                 EID description lines; a line starting with # starts a new line
--   synergies.<line>    the line a synergy entry in ItemData points to by name
--   specials            language-specific golden/Mom's Box text (see the specials notes
--                       at the top of conch_blessing_items.lua)
-- Item text is shown as written. Icons: {c:SAD_ONION} vanilla collectible, {t:NAME}
-- vanilla trinket, {card:NAME} card, {own:KEY} this mod's item, {pocket:KEY} this
-- mod's card or rune; a token is the icon alone, so write the space after it. %TOKEN% in a synergy line is a live EID value.
--
-- ui.* strings are string.format templates for code: %s takes an argument and a
-- literal percent sign is written %%. ui.mcm is read in the current language when
-- MCM draws it; only ui.mcm.language* (the language setting and its help) stays
-- English and lives in this file alone (docs/rules/text.md).
--
-- Run `python check_locale.py` after editing any locale file.
return {
    items = {
        -- Collectibles
        LIVE_EYE = {
            name = "Live Eye",
            description = "Misses happen",
            eid = {
                "Hitting an enemy raises the {{Damage}}damage multiplier by 0.1; missing lowers it by 0.25.",
                "#{{Luck}} 5% chance per luck not to decrease.",
                "#{{Damage}} Multiplier range x0.5~x3 (each extra copy: min +0.5, max +1)",
                "#With a non-tear attack, the {{Damage}}damage multiplier is fixed at half the maximum.",
            },
            synergies = {
                rock_bottom = "The damage multiplier is fixed at the maximum. (also with a non-tear attack)",
            },
        },
        VOID_DAGGER = {
            name = "Void Dagger",
            description = "The void opens",
            eid = {
                "#When your attack damages an enemy, has a chance to spawn a void ring at the impact that deals your damage",
                "#Chance is (30 - {{Tears}}Tears)% guaranteed 5%",
                "#chance is increased by (1+0.1×{{Luck}}Luck) (up to 100%)",
                "#Duration increases by 10 frames per 10 {{Damage}}Damage by 5 steps",
                "#{{BlackHeart}}No black heart drops",
                "#{{Warning}} REPENTOGON recommended",
            },
        },
        ETERNAL_FLAME = {
            name = "Eternal Flame",
            description = "Baptize with fire",
            eid = {
                "Removes curses when they are applied.",
                "#Grants fixed damage +3.0 and fixed fire rate +1.0 permanently when removing curses.",
                "#Gains 1 {{EternalHeart}} eternal heart.",
            },
        },
        POWER_TRAINING = {
            name = "Power Training",
            description = "Lightweight Baby!",
            eid = {
                "Damage, tears, range, and luck are changed to 1.0~1.3x when used",
                "#Starts with half-charged gauge",
                "#When stacked, increases by addition",
                "#The final multiplier never drops below 0.5",
            },
        },
        ORAL_STEROIDS = {
            name = "Oral Steroids",
            description = "Shots are scary",
            eid = {
                "Damage, fire rate, range, and luck are changed to 0.8 ~ 1.5x when obtained",
                "#When stacked, increases by addition",
                "#The final multiplier never drops below 0.4",
            },
        },
        INJECTABLE_STEROIDS = {
            name = "Injectable Steroids",
            description = "I need more power...",
            eid = {
                "Damage, fire rate, range, and luck are changed to 0.5~2.0x when used",
                "#Starts with half-charged gauge",
                "#When stacked, increases by addition",
                "#The final multiplier never drops below 0.25",
                "#{{Warning}}Your body is gradually turning yellow...",
                "#{{Warning}}Base 1% chance of instant death when used",
                "#{{Warning}}Instant death ignores shields and invincibility; extra lives still activate",
                "#{{Warning}}Death chance increases by 3% each use, resets each floor.",
                "#Each room clear decreases death chance by 0.25%.",
            },
        },
        RAT = {
            name = "Rat",
            description = "The rat that ate a fingernail",
            eid = {
                "Summons a character exactly like you.",
                "#{{Warning}} Requires REPENTOGON!",
            },
        },
        OX = {
            name = "Ox",
            description = "The yellow ox works better",
            eid = {
                "The yellow ox walks to the boss room, the black ox to the secret room and the super secret room",
                "#The yellow ox's furrow doubles {{Damage}}damage, and the black ox's ditch doubles {{Tears}}tears",
                "#Rice grows where a furrow and a ditch overlap; standing on it doubles both, which lasts 2 seconds after you step off",
                "#If the Magic Conch answers positive in a room with only the yellow ox, the black ox grows jealous and heads for the Ultra Secret Room",
                "#{{Warning}} REPENTOGON recommended",
            },
            synergies = {
                rat = {
                    "Your double rides the yellow ox and attacks enemies by itself.",
                },
            },
        },
        TIGER = {
            name = "Tiger",
            description = "Lord of the Mountain",
            eid = {
                "Killing an enemy has a 1/3 chance to spawn a Changgwi ghost.",
                "#The Changgwi flies at an enemy and explodes for 3x your damage.",
                "#Enemies hit by the Changgwi are feared for 3 seconds.",
            },
        },
        RABBIT = {
            name = "Rabbit",
            description = "Left its liver on a rock",
            eid = {
                "Each floor, an obstacle with rabbit tracks appears in the 4th room from the starting room.",
                "#Breaking that obstacle reveals a ladder to the Black Market, and a {c:RAW_LIVER} Raw Liver appears in the Black Market.",
                "#Each {c:RAW_LIVER} Raw Liver you get gives you a revive (up to 4)",
                "#{{Warning}} Requires REPENTOGON!",
            },
            synergies = {
                raw_liver = "Gives a liver (up to 4)",
                dragon = "With 4 livers, getting another {c:RAW_LIVER} Raw Liver raises your damage multiplier by 0.4 for that floor.",
            },
        },
        DRAGON = {
            name = "Dragon",
            description = "God of Weather",
            eid = {
                "%DRAGON_WATER%",
                "#{{Tears}} Lightning strikes enemies every 5 / tears seconds.",
                "#{{Luck}} Lightning hits 50% of the time by default. (+5% per luck, 10% minimum)",
                "#Lightning deals your damage and ignores armor.",
                "#{{Room}} {{ColorYellow}}In flooded rooms, each bolt deals an extra 10% of its damage to all enemies.{{CR}}",
                "#Sound volume can be adjusted in MCM.",
            },
            synergies = {
                dragon = {
                    "Each bolt has a 5% chance to rise as a dragon twister instead (up to 5 at once)",
                    "#A twister stays where it rose for 5 seconds, pulling enemies in and hitting them for 5% of your damage every tick",
                },
            },
        },
        SNAKE = {
            name = "Snake (WIP)",
            description = "Work in progress",
            eid = {
                "No gameplay effect yet.",
            },
        },
        HORSE = {
            name = "Horse (WIP)",
            description = "Work in progress",
            eid = {
                "No gameplay effect yet.",
            },
        },
        GOAT = {
            name = "Goat (WIP)",
            description = "Work in progress",
            eid = {
                "No gameplay effect yet.",
            },
        },
        MONKEY = {
            name = "Monkey (WIP)",
            description = "Work in progress",
            eid = {
                "No gameplay effect yet.",
            },
        },
        CHICKEN = {
            name = "Chicken (WIP)",
            description = "Work in progress",
            eid = {
                "No gameplay effect yet.",
            },
        },
        DOG = {
            name = "Dog (WIP)",
            description = "Work in progress",
            eid = {
                "No gameplay effect yet.",
            },
        },
        PIG = {
            name = "Pig (WIP)",
            description = "Work in progress",
            eid = {
                "No gameplay effect yet.",
            },
        },
        KRONOS = {
            name = "Kronos",
            description = "Devours its family",
            eid = {
                "Absorbs familiars to gain their unique abilities and 2 damage.",
                "#Some familiars cannot be absorbed according to the exclusion list.",
                "#Current projectile ignore chance: %KRONOS_BLOCK%",
            },
            synergies = {
                twisted_pair = "Adds 2 additional 37.5% damage attacks.",
                succubus = "Attracts an aura around the player.",
                incubus = "Adds 1 additional 75% damage attack.",
                seraphim = {
                    "Gains flight, and spectral tear effects.",
                    "Gains a {c:SACRED_HEART} Sacred Heart (first time only).",
                },
                robo_baby = "Gains {c:TECHNOLOGY} Technology.",
                robo_baby_2 = "Gains {c:TECHNOLOGY_2} Technology 2.",
                blue_babys_only_friend = "Gains {c:LUDOVICO_TECHNIQUE} Ludovico Technique (first time only).",
                lil_brimstone = "Gains {c:BRIMSTONE} Brimstone.",
                bobs_brain = "Gains {c:IPECAC} Ipecac (first time only).",
                lil_monstro = "Gains {c:MONSTROS_LUNG} Monstro's Lung (first time only).",
                lil_haunt = "Grants fear effect to all attacks.",
                blood_puppy = "Gains {c:GIMPY} Gimpy (first time only).",
                angelic_prism = "Attacks split into 4 beams.",
                bot_fly = "Gains {c:LOST_CONTACT} Lost Contact (first time only).",
                freezer_baby = "Gains {c:URANUS} Uranus (first time only).",
                lil_abaddon = "Gains {c:MAW_OF_THE_VOID} Maw of the Void (first time only).",
                multidimensional_baby = "Gains {c:20_20} 20/20.",
                harlequin_baby = "Gains {c:THE_WIZ} The Wiz.",
                brother_bobby = "Gains +2 {{Tears}} fire rate.",
                demon_baby = "Gains {c:MARKED} Marked (first time only).",
                little_gish = "Grants slowing effect to all attacks.",
                lil_loki = "Gains {c:LOKIS_HORNS} Loki's Horns.",
                ghost_baby = "Gains {c:CONTINUUM} Continuum.",
                rotten_baby = {
                    "50% chance to spawn a friendly blue fly when an attack damages an enemy (adds up with {c:7_SEALS} 7 Seals, up to 100%).",
                    "Current blue fly chance: %KRONOS_FLY%",
                },
                little_steven = "Gains homing effect.",
                rainbow_baby = "Gains {c:FRUIT_CAKE} Fruit Cake (first time only).",
                guardian_angel = "Gains +0.3 {{Speed}} speed.",
                censer = "Censer's smoke effect is fixed to player position.",
                leech = "Gains {c:CHARM_VAMPIRE} Charm of the Vampire (first time only).",
                bomb_bag = "Gains {c:PYRO} Pyro (first time only).",
                dark_bum = "Gains {c:MITRE} Mitre (first time only).",
                key_bum = "Gains {c:SKELETON_KEY} Skeleton Key (first time only).",
                abel = "Gains {c:MY_REFLECTION} My Reflection (first time only).",
                star_of_bethlehem = {
                    "Star of Bethlehem's aura is fixed to player position.",
                    "Gains {c:COMPASS} Compass (first time only).",
                },
                farting_baby = "Gains {c:JELLY_BELLY} Jelly Belly (first time only).",
                samsons_chains = "Gains {c:THUNDER_THIGHS} Thunder Thighs (first time only).",
                finger = "Gains {c:TRACTOR_BEAM} Tractor Beam (first time only).",
                little_chad = "Gains {c:CANDY_HEART} Candy Heart (first time only).",
                sack_of_pennies = "Gains {c:DOLLAR} Dollar (first time only).",
                sack_of_sacks = "Gains {c:SACK_HEAD} Sack Head (first time only).",
                charged_baby = "Gains {c:9_VOLT} 9 Volt (first time only).",
                yo_listen = "Gains {c:XRAY_VISION} X-Ray Vision (first time only).",
                daddy_longlegs = {
                    "10% chance for a leg to stomp when an attack damages an enemy, dealing 2x damage around it (stacks with each absorbed copy).",
                    "Current stomp chance: %KRONOS_STOMP%",
                },
                sister_maggy = "Gains {c:CRICKETS_HEAD} Cricket's Head (first time only).",
                little_chubby = "Gains {c:MARS} Mars (first time only).",
                big_chubby = {
                    "Gains {c:MARS} Mars (first time only).",
                    "1% chance to ignore damage from enemy projectiles (stacks with each absorbed copy).",
                    "Current projectile ignore chance: %KRONOS_BLOCK%",
                },
                peeper = "Gains {c:MOMS_EYE} Mom's Eye (first time only).",
                bbf = "Gains {c:FIRE_MIND} Fire Mind (first time only).",
                fates_reward = "Gains {c:20_20} 20/20 (first time only).",
                lil_gurdy = "Gains {c:CHOCOLATE_MILK} Chocolate Milk (first time only).",
                bumbo = "Gains {c:PIGGY_BANK} Piggy Bank (first time only).",
                spider_mod = "Gains {c:SPIDER_BITE} Spider Bite (first time only).",
                depression = "Gains {c:HOLY_LIGHT} Holy Light (first time only).",
                king_baby = "Gains {c:MAGIC_MUSHROOM} Magic Mushroom (first time only).",
                acid_baby = "Gains {c:PHD} PHD (first time only).",
                jaw_bone = "Gains {c:COMPOUND_FRACTURE} Compound Fracture (first time only).",
                boiled_baby = "Gains {c:EYE_SORE} Eye Sore (first time only).",
                lil_dumpy = "Gains {c:JELLY_BELLY} Jelly Belly (first time only).",
                fruity_plum = "Gains {c:KIDNEY_STONE} Kidney Stone (first time only).",
                ["7_seals"] = {
                    "50% chance to spawn a friendly blue fly when an attack damages an enemy (adds up with {c:ROTTEN_BABY} Rotten Baby, up to 100%).",
                    "Current blue fly chance: %KRONOS_FLY%",
                },
                juicy_sack = {
                    "50% chance to spawn a friendly blue spider when an attack damages an enemy (adds up with {c:SISSY_LONGLEGS} Sissy Longlegs, up to 100%).",
                    "Current blue spider chance: %KRONOS_SPIDER%",
                },
                sissy_longlegs = {
                    "50% chance to spawn a friendly blue spider when an attack damages an enemy (adds up with {c:JUICY_SACK} Juicy Sack, up to 100%).",
                    "Current blue spider chance: %KRONOS_SPIDER%",
                },
                intruder = "Grants slowing effect to all attacks.",
                worm_friend = "Grants slowing effect to all attacks.",
                halo_of_flies = {
                    "1% chance to ignore damage from enemy projectiles (stacks with each absorbed copy).",
                    "Current projectile ignore chance: %KRONOS_BLOCK%",
                },
                distant_admiration = {
                    "1% chance to ignore damage from enemy projectiles (stacks with each absorbed copy).",
                    "Current projectile ignore chance: %KRONOS_BLOCK%",
                },
                cube_of_meat = {
                    "1% chance to ignore damage from enemy projectiles (stacks with each absorbed copy).",
                    "Current projectile ignore chance: %KRONOS_BLOCK%",
                },
                forever_alone = {
                    "1% chance to ignore damage from enemy projectiles (stacks with each absorbed copy).",
                    "Current projectile ignore chance: %KRONOS_BLOCK%",
                },
                sacrificial_dagger = {
                    "2% chance to ignore damage from enemy projectiles (stacks with each absorbed copy).",
                    "Current projectile ignore chance: %KRONOS_BLOCK%",
                },
                guppys_hairball = {
                    "1% chance to ignore damage from enemy projectiles (stacks with each absorbed copy).",
                    "Current projectile ignore chance: %KRONOS_BLOCK%",
                },
                guillotine = {
                    "+1 {{Damage}}damage and +0.5 {{Tears}}fire rate (stacks with each absorbed copy).",
                    "1% chance to ignore damage from enemy projectiles (stacks with each absorbed copy).",
                    "Current projectile ignore chance: %KRONOS_BLOCK%",
                },
                ball_of_bandages = {
                    "1% chance to ignore damage from enemy projectiles (stacks with each absorbed copy).",
                    "Current projectile ignore chance: %KRONOS_BLOCK%",
                },
                smart_fly = {
                    "1% chance to ignore damage from enemy projectiles (stacks with each absorbed copy).",
                    "Current projectile ignore chance: %KRONOS_BLOCK%",
                },
                best_bud = {
                    "1% chance to ignore damage from enemy projectiles (stacks with each absorbed copy).",
                    "Current projectile ignore chance: %KRONOS_BLOCK%",
                },
                big_fan = {
                    "2% chance to ignore damage from enemy projectiles (stacks with each absorbed copy).",
                    "Current projectile ignore chance: %KRONOS_BLOCK%",
                },
                punching_bag = {
                    "2% chance to ignore damage from enemy projectiles (stacks with each absorbed copy).",
                    "Current projectile ignore chance: %KRONOS_BLOCK%",
                },
                sworn_protector = {
                    "5% chance to ignore damage from enemy projectiles (stacks with each absorbed copy).",
                    "Current projectile ignore chance: %KRONOS_BLOCK%",
                },
                friend_zone = {
                    "1% chance to ignore damage from enemy projectiles (stacks with each absorbed copy).",
                    "Current projectile ignore chance: %KRONOS_BLOCK%",
                },
                lost_fly = {
                    "1% chance to ignore damage from enemy projectiles (stacks with each absorbed copy).",
                    "Current projectile ignore chance: %KRONOS_BLOCK%",
                },
                hushy = {
                    "1% chance to ignore damage from enemy projectiles (stacks with each absorbed copy).",
                    "Current projectile ignore chance: %KRONOS_BLOCK%",
                },
                moms_razor = {
                    "1% chance to ignore damage from enemy projectiles (stacks with each absorbed copy).",
                    "{{BleedingOut}} 10% chance to make an enemy bleed when an attack damages it (stacks with each absorbed copy).",
                    "Current projectile ignore chance: %KRONOS_BLOCK%",
                    "Current bleed chance: %KRONOS_BLEED%",
                },
                angry_fly = {
                    "1% chance to ignore damage from enemy projectiles (stacks with each absorbed copy).",
                    "Current projectile ignore chance: %KRONOS_BLOCK%",
                },
                leprosy = {
                    "1% chance to ignore damage from enemy projectiles (stacks with each absorbed copy).",
                    "Current projectile ignore chance: %KRONOS_BLOCK%",
                },
                slipped_rib = {
                    "1% chance to ignore damage from enemy projectiles (stacks with each absorbed copy).",
                    "Current projectile ignore chance: %KRONOS_BLOCK%",
                },
                pointy_rib = {
                    "1% chance to ignore damage from enemy projectiles (stacks with each absorbed copy).",
                    "Current projectile ignore chance: %KRONOS_BLOCK%",
                },
                psy_fly = {
                    "5% chance to ignore damage from enemy projectiles (stacks with each absorbed copy).",
                    "Current projectile ignore chance: %KRONOS_BLOCK%",
                },
                tinytoma = {
                    "1% chance to ignore damage from enemy projectiles (stacks with each absorbed copy).",
                    "Current projectile ignore chance: %KRONOS_BLOCK%",
                },
                headless_baby = "Gains {c:AQUARIUS} Aquarius (first time only).",
                cains_other_eye = "Gains {c:RUBBER_CEMENT} Rubber Cement (first time only).",
                papa_fly = "Gains {c:HIVE_MIND} Hive Mind (first time only).",
                shade = "Gains {c:LUSTY_BLOOD} Lusty Blood (first time only).",
                obsessed_fan = {
                    "1% chance to ignore damage from enemy projectiles (stacks with each absorbed copy).",
                    "Current projectile ignore chance: %KRONOS_BLOCK%",
                },
                gemini = "Deals 6 contact damage per second to touching enemies (stacks with each absorbed copy).",
                cube_baby = {
                    "{{Freezing}} 10% chance to freeze an enemy in place for 2 seconds when an attack damages it (stacks with each absorbed copy).",
                    "Current freeze chance: %KRONOS_FREEZE%",
                },
                lil_spewer = {
                    "25% chance to leave red creep under an enemy when an attack damages it (stacks with each absorbed copy).",
                    "Current creep chance: %KRONOS_CREEP%",
                },
                gb_bug = {
                    "When absorbed, returns a random half of the other absorbed familiars.",
                    "Returned familiars are not absorbed again.",
                },
                bum_friend = {
                    "10% chance to drop a random pickup on room clear (stacks with each absorbed copy).",
                    "Current pickup drop chance: %KRONOS_PICKUP_DROP%",
                },
                lil_chest = {
                    "{{Chest}} 10% chance to drop a chest on room clear (stacks with each absorbed copy).",
                    "Current chest drop chance: %KRONOS_CHEST_DROP%",
                },
                relic = "{{SoulHeart}} Drops a soul heart every 6 room clears (one more per absorbed copy).",
                mystery_sack = "Drops a random pickup every 6 room clears (one more per absorbed copy).",
                rune_bag = "{{Rune}} Drops a rune every 7 room clears (one more per absorbed copy).",
                paschal_candle = "{{Tears}} +0.03 fire rate per room clear (stacks with each absorbed copy).",
                holy_water = "Leaves holy water creep at the player's position when hit (one more per absorbed copy, up to 4).",
                dry_baby = {
                    "25% chance to trigger {c:NECRONOMICON} The Necronomicon when hit (stacks with each absorbed copy).",
                    "Current Necronomicon chance: %KRONOS_NECRONOMICON%",
                },
                milk = "{{Tears}} +1 fire rate for the rest of the floor after the first hit on it (stacks with each absorbed copy).",
                bird_cage = "Deals 45 damage to the nearest enemy when hit (stacks with each absorbed copy).",
                mystery_egg = "{{Friendly}} Spawns a charmed fly when hit (one more per absorbed copy, up to 5).",
                my_shadow = "{{Friendly}} Spawns a friendly black charger when hit (one more per absorbed copy, up to 3).",
                hallowed_ground = "Places a white poop nearby when hit.",
                lost_soul = "{{EternalHeart}} Drops an eternal heart after leaving a floor without getting hit (one more per absorbed copy).",
                bloodshot_eye = "Bloodshot Eye is fixed to the player's position.",
                mongo_baby = "Refills Minisaacs up to the number of absorbed copies on each room entry.",
                buddy_in_a_box = "Each floor, gains the absorbed effect of one random other familiar (one more per absorbed copy).",
                lil_delirium = "Each floor, gains the absorbed effect of one random other familiar (one more per absorbed copy).",
                box_of_friends = "On use, doubles absorbed damage and unique abilities for the room. Ends on leaving or continuing the run; converted items are not granted again.",
                monster_manual = "Absorbs familiars summoned before or after obtaining Kronos, granting +2 Damage and their effects or item conversions for the floor. Room entry does not grant the absorption again.",
                sacrificial_altar = "On use, sacrifices up to 2 absorbed familiars to spawn devil room items.",
                trinket_the_twins = "50% chance on room entry to double one absorbed familiar's effect for the room.",
                ["1up"] = "Cannot be absorbed by {own:KRONOS} Kronos.",
                isaacs_heart = "Cannot be absorbed by {own:KRONOS} Kronos.",
                dead_cat = "Cannot be absorbed by {own:KRONOS} Kronos.",
                key_piece_1 = "Cannot be absorbed by {own:KRONOS} Kronos.",
                key_piece_2 = "Cannot be absorbed by {own:KRONOS} Kronos.",
                knife_piece_1 = "Cannot be absorbed by {own:KRONOS} Kronos.",
                knife_piece_2 = "Cannot be absorbed by {own:KRONOS} Kronos.",
                damocles_passive = "Cannot be absorbed by {own:KRONOS} Kronos.",
                straw_man = "Cannot be absorbed by {own:KRONOS} Kronos.",
                blood_oath = "Cannot be absorbed by {own:KRONOS} Kronos.",
            },
        },
        APPRAISAL_CERTIFICATE = {
            name = "Appraisal Certificate",
            description = "Is this a loot?",
            eid = {
                "Consumes {{Coin}} 30 to absorb all currently held trinkets and enter the {c:DEATH_CERTIFICATE} Death Certificate dimension containing every trinket except {own:ATROPOS} Atropos.",
                "#An always-open door back to the original room is on the left side of the first room.",
                "#{c:GLOWING_HOUR_GLASS} Glowing Hourglass cannot be used inside the Appraisal rooms.",
            },
            synergies = {
                atropos = {
                    "After taking one trinket in a room, only the remaining trinkets in that room disappear.",
                    "#The acquired trinket is absorbed, and you can choose one from each of the other rooms.",
                },
            },
        },
        MONEY_TEAR = {
            name = "Money = Tear",
            description = "Money is tears",
            eid = {
                "While held, gains +0.066 {{Tears}}SPS per coin.",
            },
        },
        UTILITY_BELT = {
            name = "Utility Belt",
            description = "It Item",
            eid = {
                "On pickup, moves your current active item to the pocket slot.",
                "#If pocket is already occupied, does nothing.",
                "#If no active, the next acquired active will be moved to the pocket slot.",
                "#{{Warning}} Some items cannot be moved.",
            },
            synergies = {
                book_of_virtues = "{{Warning}} This active cannot be moved to pocket slot",
                d_infinity = "{{Warning}} This active cannot be moved to pocket slot",
                blank_card = "{{Warning}} This active cannot be moved to pocket slot",
                placebo = "{{Warning}} This active cannot be moved to pocket slot",
                clear_rune = "{{Warning}} This active cannot be moved to pocket slot",
                glowing_hour_glass = "{{Warning}} This active cannot be moved to pocket slot",
                jar_of_wisps = "{{Warning}} This active cannot be moved to pocket slot",
            },
        },
        SEALED_DEMON_SWORD = {
            name = "Sealed Demon Sword",
            description = "Need more blood...",
            eid = {
                "{{Speed}} Movement speed -0.2",
                "#Enemies arrive already cleaved by {c:MEAT_CLEAVER} Meat Cleaver (2 copies at 40% health)",
                "#Bosses are not split",
                "#{{Warning}} After killing 300 enemies, evolves into {own:TYRFING} Tyrfing.",
                "#{{Warning}} REPENTOGON recommended",
            },
        },
        TYRFING = {
            name = "Tyrfing",
            description = "Cursed Demon Sword",
            eid = {
                "Gain +0.05 {{Damage}}Damage per enemy killed.",
                "#{{Warning}} Lose 50% of accumulated damage when hit.",
            },
        },
        ICE_BREATH = {
            name = "Ice Breath",
            description = "Breath of frost",
            eid = {
                "After every (15-{{Luck}}Luck) attacks, fires ice flames",
                "#Fires up to {{Tears}} count per burst (minimum 1)",
                "#Ice flames deal 20% of your {{Damage}}Damage",
                "#On hit: {{Luck}}% chance to freeze (max 100%)",
                "#{{Warning}} Requires REPENTOGON!",
            },
        },
        FIRE_BREATH = {
            name = "Fire Breath",
            description = "Breath of flame",
            eid = {
                "After every (15-{{Luck}}Luck) attacks, fires flames",
                "#Fires up to {{Tears}} count per burst (minimum 1)",
                "#Flames deal 30% of your {{Damage}}Damage",
                "#On hit: ({{Luck}} x5)% chance to burn (max 100%)",
                "#{{Warning}} Requires REPENTOGON!",
            },
        },
        SOFLAM = {
            name = "SOFLAM",
            description = "Target acquired",
            eid = {
                "Replaces your tears with lasers",
                "#When your attack damages an enemy: 10% chance to designate the target (+{{Luck}}Luck x5%)",
                "#After 1.5 seconds, {c:EPIC_FETUS} Epic Fetus missiles strike one-by-one equal to your current multishot count",
                "#Missile deals 3 times your {{Damage}}Damage",
                "#{{Warning}} Requires REPENTOGON!",
            },
            synergies = {
                mr_mega = {
                    "Explosion radius gets a one-time x1.5 bonus",
                    "#Missile damage stacks as x2 per Mr. Mega copy",
                },
            },
        },
        TWO_FACED_PENNY = {
            name = "Two Faced Penny",
            description = "Probability is 100%!",
            eid = {
                "After pickup, your next non-active item is duplicated once.",
                "#Clear a floor without taking damage to gain that item again.",
            },
        },
        INF_D6 = {
            name = "Inf D6",
            description = "Enjoy rerolling the dice whenever you want!",
            eid = {
                "Convenience item.",
            },
        },
        SEVERED_OATH = {
            name = "Severed Oath",
            description = "Cut the thread of fate",
            eid = {
                "While held with a full charge, new item pedestals get 1 extra cycling choice. Items already seen are unaffected.",
                "#Stacks with existing cycling choices. Adds 2 if Severed Oath itself is golden-upgraded.",
                "#Does not apply to items in the {c:DEATH_CERTIFICATE} Death Certificate area.",
                "#On use, separates cycling items in the room into individual items.",
                "#{{Warning}} Requires REPENTOGON!",
            },
        },
        CEIL = {
            name = "Ceil",
            description = "Round it up!",
            eid = {
                "Rounds {{Speed}}Speed, {{Tears}}Tears, {{Damage}}Damage, {{Range}}Range, {{Shotspeed}}Shot Speed, and {{Luck}}Luck up.",
                "#Based on the second decimal place, rounds up if even 0.01 over.",
            },
        },
        ROUND = {
            name = "Round",
            description = "Halfway is enough",
            eid = {
                "Rounds {{Speed}}Speed, {{Tears}}Tears, {{Damage}}Damage, {{Range}}Range, {{Shotspeed}}Shot Speed, and {{Luck}}Luck to the nearest integer.",
                "#Based on the second decimal place, rounds up from 0.50.",
                "#Stats other than {{Luck}}Luck never become 0 and are at least 1.",
            },
            synergies = {
                ceil = "Ceil applies first, so Round has no effect.",
            },
        },
        FLOOR = {
            name = "Floor",
            description = "There is a floor",
            eid = {
                "Rounds {{Speed}}Speed, {{Tears}}Tears, {{Damage}}Damage, {{Range}}Range, {{Shotspeed}}Shot Speed, and {{Luck}}Luck down.",
                "#However, stats never drop below the character's base stats.",
                "#Modded characters use {{Player0}}Isaac's base stats.",
            },
            synergies = {
                ceil = "Ceil applies first; only the base stat guarantee is added.",
                round = "Round applies first; only the base stat guarantee is added.",
            },
        },

        REAL_EYES = {
            name = "Real Eyes",
            description = "Real eyes realize real lies",
            eid = { "See the Magic Conch's answer in advance." },
        },

        AR_GLASSES = {
            name = "AR Glasses", description = "Expand your world.",
            eid = {
                "Use to choose the Magic Conch's next answer: positive, neutral or negative",
                "#Pick with the shooting keys and press the active item key (Space) again to confirm",
                "#The answer stays reserved until the next Magic Conch use, even after changing rooms or quitting and continuing",
            },
        },
        HEMISPATIAL_NEGLECT = {
            name = "Hemispatial Neglect", description = "              am I seeing?",
            eid = { "{{Damage}} Damage ×2.", "#Tears cannot be fired from the right eye." },
        },
        CONCH_PEARL = {
            name = "Conch Pearl", description = "Destined for blessings",
            eid = {
                "Quality {{Quality0}}/{{Quality1}} items no longer appear.",
                "#Quality {{Quality2}} items have a 10% chance to turn into a Conch's Blessing item.",
                "#Increases by 10% for each copy held.",
                "#Does not turn into an item you already hold whose copies don't stack.",
            },
        },
        KIDS_MENU = {
            name = "Family Combo", description = "One more, please!",
            eid = {
                "Adds a familiar item to every item pedestal's cycle, switching every second and allowing you to choose one of the two items.",
                "#{{Warning}} Requires REPENTOGON!",
            },
        },
        JANGSEUNG = {
            name = "Jangseung",
            description = "Great General of Heaven, Lady General of the Earth",
            eid = {
                "A pair of jangseung stands on either side of every special room's door, with a geumjul bearing that room's mark between them",
                "#{c:RED_KEY} The way the Red Key opens gets a red geumjul",
                "#Within 2 tiles in front of them you are invincible, and enemies other than bosses flee in fear",
                "#{{Warning}} REPENTOGON recommended",
            },
            synergies = {
                trinket_door_stop = "A pair also stands at the door you came in by, in every room",
            },
        },
        CONCH_CERTIFICATE = {
            name = "Conch Certificate",
            description = "Certified by the Conch",
            eid = {
                "On use, takes you to the {c:DEATH_CERTIFICATE} Death Certificate area.",
                "#From the first pedestal on, this mod's items and then its trinkets take the pedestals in order, and the remaining pedestals disappear.",
                "#Choosing an item returns you to the room you came from.",
                "#Can be used again; on the same floor, items you took do not come back.",
                "#{{Warning}} Requires REPENTOGON!",
            },
        },

        JEON_WOOCHI = {
            name = "Jeon Woo-chi",
            description = "What is a Taoist?",
            eid = {
                "Picks at random one of the unfinished sets with the most progress",
                "#With his Taoist arts, Jeon Woo-chi summons as many items as it takes to complete the chosen set.",
                "#{{Warning}} Requires REPENTOGON!",
            },
        },
        LANDMINE = {
            name = "Landmine",
            description = "Don't. Move.",
            eid = {
                "{{Range}} +40 flat range, {{Damage}} x0.33 damage, {{Tears}} x0.8 tears, {{Shotspeed}} -0.2 shot speed",
                "#Attacks are locked to tears, and every tear scatters mines 2 times ({{Luck}} +1 time per 5 luck)",
                "#Each extra copy scatters one more mine at a time",
                "#{{Tears}} A tear refills completely 5 / tears seconds after it starts scattering",
                "#Mines deal your damage",
                "#10% of mines are rusty mines that deal double damage and damage you too",
                "#{{Warning}} REPENTOGON recommended",
            },
            synergies = {
                bomber_boy = "%LANDMINE_SYNERGY% chance: Mine blasts spread in a cross",
                hot_bombs = "%LANDMINE_SYNERGY% chance: Mines set enemies on fire",
                bobs_curse = "%LANDMINE_SYNERGY% chance: Mines poison enemies",
                sad_bombs = "%LANDMINE_SYNERGY% chance: Exploding mines burst into tears in every direction",
                scatter_bombs = "%LANDMINE_SYNERGY% chance: Mines scatter into small blasts",
                brimstone_bombs = "%LANDMINE_SYNERGY% chance: Exploding mines fire short Brimstone beams in a cross, as far as the blast reaches",
                ghost_bombs = "%LANDMINE_SYNERGY% chance: Mines release a ghost that flies at an enemy and bursts for half a mine's damage",
                sticky_bombs = "%LANDMINE_SYNERGY% chance: Mines make enemies sticky",
                butt_bombs = "%LANDMINE_SYNERGY% chance: Mines confuse enemies",
                nancy_bombs = "Every mine gets all your bomb synergies 100% of the time, plus one random bomb effect",
                bobby_bomb = "Mines crawl toward enemies",
            },
        },
        UNDERDOG = {
            name = "Underdog",
            description = "The underdog strikes back!",
            eid = {
                "Stats per item held, by quality:",
                "#{{Quality0}} odds x5 / {{Damage}} +1.5 Damage",
                "#{{Quality1}} odds x4 / {{Tears}} +0.4 Tears",
                "#{{Quality2}} odds x3 / {{Range}} +0.5 Range",
                "#{{Quality3}} odds x2 / {{Luck}} -0.5 Luck",
                "#{{Quality4}} odds x1 / {{Speed}} -0.1 Speed",
                "#Copies multiply odds, add stats",
            },
        },
        JOBS_BLESSING = {
            name = "Job's Blessing",
            description = "Twice as much as he had before",
            eid = {
                "Passive items, pickups, smelted trinkets and healing are multiplied by the number of Job's Blessings held",
                "#{{Pill}} Held pills become horse pills",
                "#{{Warning}} After a hit: 1/10000 chance every 4 frames to use {c:R_KEY} R Key and lose this item",
                "#{{Warning}} Requires REPENTOGON!",
            },
        },
        AGING_CURVE = {
            name = "Aging Curve",
            description = "Your prime won't last",
            eid = {
                "{{Damage}} +10 Damage {{Tears}} +5 Tears {{Speed}} +1.0 Speed {{Range}} +5 Range {{Shotspeed}} +1.0 Shot speed",
                "#Each room cleared: -0.2 Damage -0.1 Tears -0.02 Speed -0.1 Range -0.02 Shot speed",
                "#{{Luck}} After the 30th room, Luck rises by 0.1 with every room cleared",
            },
        },

        CEREAL = {
            name = "Cereal",
            description = "Milk first or cereal first?",
            eid = {
                "Using it near an item to grind drops that item's number as number cereal",
                "#Combining number cereal needs {c:BREAKFAST} Breakfast: one for a quality 0-2 item, two for a quality 3-4 item",
                "#Only items from the current room's item pool can be made (ordinary rooms use the treasure room's)",
                "#Items turn into {c:BREAKFAST} Breakfast with a 50% chance, reduced by half for each one held",
                "#{{Warning}} Requires REPENTOGON!",
            },
            synergies = {
                breakfast = "When used, drops 3 random number cereal",
            },
        },

        RAINMAKERS_ROSE = {
            name = "Rose of the Rainmaker",
            description = "To the Rainmaker who rained first",
            eid = {
                "{{Shotspeed}} Shot speed + 0.2",
                "#{{Tears}} Homing tears fall from the sky at random every 5 / tears seconds",
                "#Getting hit brings down 25 homing tears from the sky at once",
                "#Holding several makes more tears fall normally",
            },
            synergies = {
                dragon = "Twice as many tears fall from the sky",
                brimstone = "Each drop raises a red twister where it lands",
                technology = "The rain strikes down as lasers",
                tech_x = "Each drop leaves a laser ring where it lands",
                dr_fetus = "Bombs fall instead and explode",
                epic_fetus = "Rockets fall instead and explode widely",
                moms_knife = "The rain falls as piercing blades",
                spirit_sword = "The rain falls as sword beams",
                c_section = "The rain falls as fetuses",
            },
        },

        GIVEAWAY = {
            name = "Giveaway",
            description = "Just claim it for now",
            eid = {
                "Items for sale have a 25% chance to be given away for free",
                "#Leaving the room ends the giveaway",
            },
        },
        INFANT_REGRESSION = {
            name = "Infant Regression",
            description = "Waah!",
            eid = {
                "The more rooms cleared, the further Isaac regresses toward infancy, growing smaller",
                "#Child (on pickup): {{Tears}} x1.25 Tears, {{Damage}} x0.9 Damage",
                "#Toddler (from the 25th room): {{Tears}} x1.6 Tears, {{Damage}} x0.75 Damage",
                "#Newborn (from the 50th room): {{Tears}} x2 Tears, {{Damage}} x0.6 Damage",
            },
            synergies = {
                aging_curve = "Every room cleared, the values that fall rise instead of falling",
            },
        },
        PATCH_NOTES = {
            name = "Patch Notes",
            description = "See the announcement for details",
            eid = {
                "Every floor a patch comes out: 2 random stats become x1.2 or x0.8, and patches add up",
                "#20% chance a special patch comes out instead",
                "#{{ArrowUp}} Hotfix (4%) : the latest nerf is cancelled",
                "#{{ArrowUpDown}} Big Update (4%) : 4 stats go up or down",
                "#{{ConchPatchRollback}} Rollback (3%) : the previous patch is undone",
                "#{{Warning}} Emergency Maintenance (3%) : no patch (5 coins, bombs and keys each)",
                "#{{ArrowDown}} Working As Intended (2%) : the latest nerf once more",
                "#{{ConchPatchBalance}} Balance Changes (2%) : the highest goes down, the lowest goes up",
                "#{{ConchPatchSeasonReset}} Season Reset (0.5%) : every patch is deleted",
                "#{{ConchPatchBugFix}} Bug Fix (1.5%) : curses are removed",
            },
        },
        PLUNDER = {
            name = "Plunder",
            description = "Grand Theft Auto!",
            eid = {
                "Touching an item you can't afford makes you pay all your coins and fight Special Greed",
                "#Special Greed's health is the coins short x your DPS x the item's quality (at least 1)",
                "#A heart deal that would leave you less health than its price costs no health and brings the Special Fallen instead (with 33x your DPS in health each)",
                "#{{Heart}} A red heart counts as three {{SoulHeart}} soul hearts in that check",
                "#50% chance Special Satan comes instead of the Special Fallen",
                "#{{Warning}} REPENTOGON recommended",
            },
        },

        WAVE = {
            name = "Wave",
            description = "Let it resound",
            eid = {
                "Attacks become sound waves that spread in a fan as far as your range",
                "#{{Damage}} x0.4 damage, {{Tears}} x2 tears, {{Range}} x2 range",
                "#{{Damage}} The fan widens with your damage (up to 70°)",
                "#A wave passes through every enemy it reaches, hitting each once",
                "#Stronger up close, fading to nothing at the end of your range",
                "#With REPENTOGON, waves also apply native tear collision effects",
            },
            synergies = {
                brimstone = "Waves hit enemies again and again",
                technology = "Waves keep their damage at any distance. With Brimstone, they deal 1.5x damage",
                tech_x = "Rings become traveling waves that can hit repeatedly",
                technology_zero = "Electric fields form between waves",
                ludovico_technique = "The tear ball sends out waves",
                monstros_lung = "Every tear sends a wave",
                spoon_bender = "Waves diffract",
                tiny_planet = "Waves spread in a ring",
                tractor_beam = "Waves gather into one line",
                rubber_cement = "Waves bounce off walls",
                continuum = "Waves return through the opposite wall and can hit the same enemy again",
                my_reflection = "Waves come back",
                lost_contact = "Waves erase enemy shots",
            },
        },
        MJOLNIR = {
            name = "Mjolnir",
            description = "God of hammers?!",
            eid = {
                "1x hammer damage. Swing/spin/field hits: 20% (+4%/luck) for 3x lightning",
                "#{{Tears}} Tears ×0.5. Electricity and lightning ignore armor",
                "#{{Room}} {{ColorYellow}}Flooded rooms: +10% of each bolt's damage to all enemies{{CR}}",
                "#Charge: throw & plant. Press to recall, pulling pickups. Flight hits: lightning on land/catch",
                "#Planted: 50% damage/s, 0.5s paralysis",
                "#Catch: 1x damage shockwave & knockback",
                "%THOR_ISP%",
                "#{{Warning}} Requires REPENTOGON!",
            },
            synergies = {
                c_section = "Fetuses wield the hammer for you, swinging up close and throwing and recalling it at range",
                wave = "Swings send fans, spins trace spirals, planted hammers send rings every second. Spirals and rings deal 50% damage. Rings freeze for 0.5 s. Each hit can call lightning. {c:BRIMSTONE} Brimstone waves",
                epic_fetus = "Lobbed; explodes where it lands and plants",
                flat_stone = "The thrown hammer skips, lightning at every bounce, and plants at the end",
                ludovico_technique = "With the Thor set, the steered tear shocks nearby enemies",
                incubus = "Incubus swings and throws a hammer too (75% damage, with lightning)",
                twisted_pair = "The twins swing and throw hammers too (37.5% damage, with lightning)",
                inner_eye = "A hammer per shot, spun and thrown",
                mutant_spider = "A hammer per shot, spun and thrown",
                ["20_20"] = "A hammer per shot, spun and thrown",
                the_wiz = "A hammer per shot, spun and thrown",
                monstros_lung = {
                    "Charging throws 14 hammers like a shotgun",
                    "#With {c:EPIC_FETUS} Epic Fetus, 3-4 hammers are lobbed, each exploding and planting",
                },
                technology = "Swing makes a laser ring, hammer gets a tether. {c:BRIMSTONE} Brimstone changes the tether to a Brimstone beam",
                tech_x = "Ring radius grows from 40 to 80 while spinning. Keeps its size from release to recall. {c:BRIMSTONE} Blood ring from spin to recall",
                technology_2 = "Swings fire small lasers",
                ipecac = "Hammer hits explode and can break rocks and secret entrances",
                terra = "Hammer hits break rocks and secret entrances",
                sulfuric_acid = "Acidic hammer hits break rocks and secret entrances",
                jacobs_ladder = "Swing hits chain to new enemies while any are in range (50% damage, 0.5 s paralysis and a lightning chance each)",
                continuum = "Thrown hammers pass through walls and fly the remaining distance from the opposite side before landing",
                lost_contact = "When the field damages an enemy, it clears enemy shots inside it",
                strange_attractor = "Planted hammers pull enemies from up to 1 tile outside their fields toward the nearest hammer",
                lump_of_coal = "+0.6 field damage per tile the hammer travels. Lightning strikes are unchanged",
                haemolacria = "Swings burst into blood tears",
                moms_knife = "Swings hit twice",
            },
        },
        MEGINGJORD = {
            name = "Megingjord",
            description = "Girded with strength",
            eid = {
                "{{Damage}} Damage ×1.5",
                "#Breaks chests open without spending keys or bombs",
                "%THOR_ISP%",
                "#{{Warning}} Requires REPENTOGON!",
            },
            synergies = {
                mjolnir = "Chests the hammer hits break open without spending keys or bombs",
            },
        },
        JARNGREIPR = {
            name = "Jarngreipr",
            description = "Catch it, throw it back",
            eid = {
                "{{Tears}} Tears +0.7",
                "#Your attacks knock enemy shots back at their shooter for 2x your damage",
                "%THOR_ISP%",
            },
            synergies = {
                mjolnir = "No more {{Tears}} Tears ×0.5; knocked-back shots call lightning on what they hit",
                megingjord = "An enemy that touches you is grabbed and hurled instead of hurting you: it and every enemy it hits take 5x your damage (bosses are shoved away; once every 60 seconds)",
            },
        },

        -- Familiars
        TIME_MONEY = {
            name = "Time = Money",
            description = "Time is money",
            eid = {
                "Drops 5 coins on pickup.",
                "#Every 60 seconds, drops coins equal to 5% of current money (minimum 1).",
                "#Coins dropped by this familiar are replaced with nickel 5% of the time, golden coin 2% of the time, lucky coin 2% of the time, and dime 1% of the time.",
                "#The probability of the above is increased by (1+0.1×Luck{{Luck}}) times up to 4 times.",
                "#When taking damage, the number of coins dropped is reduced by 1.",
            },
            synergies = {
                bffs = "Drop rate increases to 10%.",
            },
        },
        AZURE_DRAGON = {
            name = "Azure Dragon",
            description = "Guardian of the East",
            eid = {
                "A long dragon weaves around you and lunges at nearby enemies",
                "#Enemies touching its body take 5% of your damage every tick",
                "#Lightning strikes every enemy the dragon's head runs into for 55% of your damage (once every {{Tears}} 5 / tears seconds each)",
                "#Lightning ignores armor and deals 5x damage to bosses (2.75x your damage)",
                "#{{Room}} {{ColorYellow}}In flooded rooms, each bolt deals an extra 10% of its damage to all enemies.{{CR}}",
                "#{{Range}} Its body grows longer in proportion to your range",
                "#{{Shotspeed}} It swims faster in proportion to your shot speed (at least half speed)",
            },
        },

        HERMIT_CRAB = {
            name = "Hermit Crab",
            description = "Let me carry that",
            eid = {
                "A hermit crab roams the room and picks up the trinkets you put down",
                "#It won't pick up a trinket within 2 tiles of the player",
                "#You get the effects of the trinkets it holds",
                "#With its claws full, it puts down the trinket it has held longest and takes the new one",
                "#{{Warning}} Requires REPENTOGON!",
            },
            synergies = {
                bffs = "Holds up to 2 trinkets",
                kronos = "When absorbed, the trinkets it held are smelted for good, and as many trinkets as it could hold are smelted as soon as you get them",
            },
        },
        SEONNYEO = {
            name = "Seonnyeo",
            description = "On second look, she's heavenly",
            eid = {
                "A heavenly maiden roams the room",
                "#Standing in her light makes {{Tears}} tears x1.5",
                "#Enemies in her light take damage that grows with your {{Tears}} tears",
            },
            synergies = {
                bffs = "The damaging aura gets bigger, but the tears up aura doesn't",
                kronos = "Attracts an aura around the player.",
            },
        },

        -- Trinkets
        TIME_POWER = {
            name = "Time = Power",
            description = "Time is power",
            eid = {
                "While held, gains +0.006 {{Damage}}Damage per second.",
                "#On taking damage, gain is paused for 60 seconds.",
            },
        },
        TIME_TEAR = {
            name = "Time = Tear",
            description = "Time is tears",
            eid = {
                "While held, gains +0.0066 {{Tears}}SPS per second.",
                "#On taking damage, gain is paused for 60 seconds.",
            },
        },
        TIME_LUCK = {
            name = "Time = Luck",
            description = "Time is luck",
            eid = {
                "While held, gains +0.01 {{Luck}}Luck per second.",
                "#On taking damage, gain is paused for 60 seconds.",
            },
        },
        F_MINUS = {
            name = "F -",
            description = "Just avoiding the right answer is luck too.",
            eid = {
                "Luck increases by 5.",
                "#When moving to the next floor without taking damage, evolves into {own:C_MINUS} C -.",
            },
        },
        C_MINUS = {
            name = "C -",
            description = "BETTER LUCK NEXT TIME!",
            eid = {
                "Luck increases by 4.",
                "#{{Tears}} Fixed SPS increases by 2.0.",
                "#When moving to the next floor without taking damage, evolves into {own:B_MINUS} B -.",
            },
        },
        B_MINUS = {
            name = "B -",
            description = "Well begun is half done.",
            eid = {
                "Luck increases by 3.",
                "#{{Tears}}Fixed SPS increases by 3.0.",
                "#{{Damage}}Damage increases by 3.0.",
                "#When moving to the next floor without taking damage, evolves into {own:A_MINUS} A -.",
            },
        },
        A_MINUS = {
            name = "A -",
            description = "Nice try, did he?",
            eid = {
                "Luck increases by 2.",
                "#{{Tears}} Fixed SPS increases by 4.0.",
                "#{{Damage}} Damage increases by 4.0.",
                "#4x multipliers are distributed to Damage, Luck, and SPS. (No stacking)",
                "#Multipliers are at least 0.8x.",
                "#On hit, downgrades to {own:B_MINUS} B -.",
            },
        },
        ATROPOS = {
            name = "Atropos",
            description = "Broken Destiny",
            eid = {
                "Allows picking all optioned items",
                "#{{Warning}} REPENTOGON recommended",
            },
            synergies = {
                death_certificate = {
                    "A door back to the original room opens on the left side of the first room in the Death Certificate dimension.",
                    "#After picking up an item, all other items in that room disappear, but you do not automatically return to the original room.",
                },
            },
        },
        WRONG_ANSWER_NOTE = {
            name = "Wrong Answer Note",
            description = "Never making the same mistake again!",
            eid = {
                "Each hit writes down the kind of enemy that dealt it, and you deal 50% more damage to that kind (stacks)",
                "#Moving to the next floor without being hit raises your damage against all enemies by 25% (stacks)",
                "#{{Warning}} Requires REPENTOGON!",
            },
            -- numbers in order: golden, Mom's Box, both
            specials = { normal = { 100, 50 }, moms_box = { 100, 50 }, both = { 150, 75 } },
        },
        CONCH_DEBRIS = {
            name = "Conch Debris",
            description = "Ask again later",
            eid = {
                "Byproduct of a failed Magic Conch evolution",
                "#Absorbed on pickup; collecting 3 replaces them with 1 {pocket:CONCH_TICKET} Conch Ticket",
                "#{{Warning}} Requires REPENTOGON!",
            },
        },
        ANGELS_CROWN = {
            name = "Angel's Crown",
            description = "Heavenly bargain",
            eid = {
                "Treasure Room items are replaced with {{AngelRoom}}Angel Room items, sold as {{Coin}}coin deals.",
                "#{{Warning}} REPENTOGON recommended",
            },
            specials = {
                append = {
                    "25% chance for the Angel Treasure Room to be blessed: one extra {{AngelRoom}}Angel Room item and an {{EternalHeart}}Eternal Heart",
                    "25% chance for the Angel Treasure Room to be blessed: one extra {{AngelRoom}}Angel Room item and an {{EternalHeart}}Eternal Heart",
                    "33% chance for the Angel Treasure Room to be blessed: one extra {{AngelRoom}}Angel Room item and an {{EternalHeart}}Eternal Heart",
                },
            },
        },
    },
    -- Pocket items (cards and runes), keyed like ConchBlessing.PocketData.
    pockets = {
        THURISAZ = {
            name = "Thurisaz",
            description = "Devour",
            eid = {
                "Absorbs a random familiar.",
                "#Each absorbed familiar permanently grants {{Damage}} +2 damage and its unique ability, even without Kronos",
                "#{{Warning}} REPENTOGON recommended",
            },
            -- While held it shows Kronos's synergy lines; this line replaces
            -- Kronos's on the familiars it never devours.
            synergies = {
                not_absorbed = "Cannot be absorbed by Thurisaz.",
            },
        },
        CONCH_TICKET = {
            name = "Conch Ticket",
            description = "Reserved",
            eid = {
                "Use to choose the Magic Conch's next answer: positive, neutral or negative",
                "#Pick with the shooting keys and press the card key (Q) again to confirm",
                "#The answer stays reserved until the next Magic Conch use, even after changing rooms or quitting and continuing",
                "#Several tickets reserve their answers in the order chosen",
            },
        },
        URUZ = {
            name = "Uruz",
            description = "Strength",
            eid = {
                "For 15 seconds, every enemy killed permanently grants {{Damage}} +0.05 damage. Reusing resets the duration",
            },
        },
        GEBO = {
            name = "Gebo",
            description = "Exchange",
            eid = {
                "Rearranges the digits of the nearest item's number to change the item",
                "#{{Warning}} REPENTOGON recommended",
            },
        },
    },
    ui = {
        -- The mod's name EID shows beside our items.
        eid = {
            dragon_water = "Rain darkens and floods the room.",
            dragon_rain = "Rain darkens the room.",
            mod_name = "Conch's Blessing",
        },
        real_eyes = {
            prediction = "Prediction: %s",
            numbered = "Prediction #%s: %s",
        },
        conch_ticket = {
            hint = "< > choose   %s confirm", confirm_card = "Q", confirm_glasses = "Space",
            waiting = "x%s", reserved = "Reserved: %s", separator = ", ",
        },
        cereal = {
            hint_choose = " choose", hint_add = " add", hint_remove = " remove",
            hint_confirm = "%s confirm", hint_close = "%s close",
            key_item = "Space", key_card = "Q", key_drop = "Ctrl/Esc",
            result = "%s  %s (quality %s, milk %s)",
            nocraft = "%s  %s (can't be made)",
            notroom = "%s  %s (made in: %s)",
            notroom_none = "%s  %s (no room makes it)",
            none = "%s  no such item",
            active = "Spawns near the player",
            no_milk = "Needs %s milk",
            cancel_none = "No item %s: cancelled",
            cancel_nocraft = "Item %s can't be made: cancelled",
            not_room = "Can be made in: %s",
            not_room_none = "No room can make it",
            rooms = {
                join = ", ",
                treasure = "Treasure/normal room", shop = "Shop", boss = "Boss Room", devil = "Devil Room",
                angel = "Angel Room", secret = "Secret Room", library = "Library", curse = "Curse Room",
                planetarium = "Planetarium", ultrasecret = "Ultra Secret Room",
            },
            chance = "#{{ColorYellow}}Current chance of Breakfast: %s{{CR}}",
        },
        patch_notes = {
            title = "Patch Notes v%s", up = "%s buffed", down = "%s nerfed", join = ", ",
            stats = { Damage = "Damage", Tears = "Tears", Range = "Range", Speed = "Speed", ShotSpeed = "Shot speed", Luck = "Luck" },
            kinds = {
                hotfix = "Hotfix: %s nerf cancelled",
                big_update = "Big Update: %s",
                rollback = "Rollback: previous patch undone",
                maintenance = "Emergency Maintenance: no patch (5 coins, bombs and keys each)",
                intended = "Working As Intended: %s nerfed again",
                balance = "Balance Changes: %s nerfed, %s buffed",
                season_reset = "Season Reset: every patch deleted",
                bug_fix = "Bug Fix: curses removed",
            },
        },
        plunder = { greed = "{{Warning}} Plunder: Special Greed (%s health = your DPS(%s) x quality %s x %s coins short)", fallen = "{{Warning}} Plunder: Special Fallen x%s (%s health each = your DPS(%s) x %s)", satan = "{{Warning}} Plunder: Special Satan (%s health = your DPS(%s) x %s)" },
        gebo = {
            options = "#{{Card%s}} Turns into one of %s",
            none = "#{{Card%s}} Cannot change",
        },
        morph = {
            applied = "APPLIED",
            pending = "PENDING - DEFAULT MORPH",
            controls = "R replay | Arrows select | Backspace exit",
        },
        percent = {
            standard = "%s%%",
            zero = "0%%",
            unit1 = "%s tenths",
            unit2 = "%s hundredths",
            unit3 = "%s thousandths",
            unit4 = "%s ten-thousandths",
            separator = " ",
            negative = "-%s",
        },
        kronos = {
            transfer_damage = "Damage +2",
            transfer_return = "Familiar returned",
            transfer_pretty_fly = "Projectile ignore chance +%s",
        },
        conch_mode = {
            transform = "Conch mode %s: transforms into {{item_name}}",
            flags = {
                positive = "positive",
                neutral = "neutral",
                negative = "negative",
            },
        },
        injectable_steroids = {
            death_chance = "#{{ColorRed}}Current Death Chance: %s{{CR}}",
            floor_uses = " (Used this floor: %s times)",
        },
        sealed_demon_sword = {
            remaining_kills = "#{{ColorYellow}}Remaining kills: %s{{CR}}",
        },
        jeon_woochi = {
            summon_count = "#{{ColorYellow}}Items summoned: %s{{CR}}",
        },
        underdog = {
            q0 = "#{{Collectible%s}} On pickup: {{Damage}} %s Damage",
            q1 = "#{{Collectible%s}} On pickup: {{Tears}} %s Tears",
            q2 = "#{{Collectible%s}} On pickup: {{Range}} %s Range",
            q3 = "#{{Collectible%s}} On pickup: {{Luck}} %s Luck",
            q4 = "#{{Collectible%s}} On pickup: {{Speed}} %s Speed",
        },
        tyrfing = {
            accumulated_damage = "#{{Damage}} Accumulated damage: +%s",
        },
        thor = {
            set_name = "Thor",
            set_flavor = "God of Thunder!!",
            set_effect = "You can fly, and {{Range}}range is multiplied by «1.5».#Every attack's «light:lightning» chance becomes 100%%, and lightning deals {{Damage}}«5x your damage».#A swing hit chains electricity to the next enemies, and lightning strikes each one.#All tears, including fetuses, shock nearby enemies up to 5 times per second.#Each bolt fills the «light:lightning gauge»; after 2 seconds without lightning it empties over «blue:2 seconds».#A full gauge sets off a «blue:5-second» surge: bolts strike twice, lightning falls across the room, and you cannot die.#Your bolts refill the gauge during the surge, but it drains faster and faster.",
            isp_missing = "#{{Warning}} Install the ISP mod to add the Thor set",
        },
        rabbit = {
            revive = "I left my liver hidden on land!",
            offering = "An offering to the Dragon King! Damage x%s",
        },
        utility_belt = {
            pocket_full = "#{{ColorRed}}Pocket slot already in use - cannot move{{CR}}",
            will_move = "#{{ColorGreen}}Will move: %s{{CR}}",
            no_active = "#{{ColorYellow}}No active - will move next acquired active{{CR}}",
        },
        void_dagger = {
            proc_chance = "#{{ColorYellow}}Current Proc Chance: %s{{CR}}",
            proc_detail = " (Base: %s, {{Luck}}x%s)",
        },
        mcm = {
            version = "Version : %s",
            tab_general = "General",
            tab_spawn = "Spawn",
            tab_sound = "Sound",
            sound_title = "--- Sound Settings ---",
            sound_volume = "Sound Effects: %s%%",
            sound_volume_info = {
                "Volume of every sound Conch's Blessing plays.",
                "Default: 100%%",
            },
            rain_volume = "Rain: %s%%",
            rain_volume_info = {
                "Volume of Dragon's rain, on top of Sound Effects.",
                "Default: 100%%",
            },
            options_title = "--- Conch's Blessing Options ---",
            april_fools = "April Fools 3D: %s",
            april_fools_auto = "Auto (April 1)",
            april_fools_on = "Always ON",
            april_fools_off = "OFF",
            april_fools_info = {
                "3D items and monsters; effects stay the same.",
                "Auto: on April 1 by your computer's date.",
                "Requires REPENTOGON.",
            },
            spawn_title = "--- Spawn Settings ---",
            on = "ON",
            off = "OFF",
            language = "Language: %s",
            language_holiday = "Language: %s -> Urimal (October 9)",
            language_auto = "Auto (EID / Game)",
            language_en = "English",
            language_kr = "Korean",
            language_kr_standard = "Korean (Standard)",
            language_urimal = "Urimal",
            language_ja = "Japanese",
            language_zh = "Chinese",
            language_info = {
                "Choose the language for Conch's Blessing.",
                "Korean turns into Urimal on October 9 only.",
                "Korean (Standard) never switches.",
            },
            debug_mode = "Debug Mode: %s",
            debug_mode_info = {
                "Enable debug output in the log and console.",
                "ON: show debug diagnostics",
                "OFF: hide debug diagnostics (default)",
            },
            preview_range = "Evolution Preview Range: %s (%s tiles)",
            preview_range_info = {
                "How close you must stand to an upgradeable item",
                "to see its Magic Conch results. Default: 128 (3.2 tiles)",
            },
            reset = "Reset to Default",
            reset_info = {
                "Reset all settings to their default values.",
                "This applies immediately.",
            },
            spawn_collectibles = "Collectibles: %s",
            spawn_collectibles_info = {
                "Allow mod collectibles to spawn naturally.",
                "Default: OFF",
            },
            spawn_trinkets = "Trinkets: %s",
            spawn_trinkets_info = {
                "Allow mod trinkets to spawn naturally.",
                "Default: OFF",
            },
        },
    },
}
