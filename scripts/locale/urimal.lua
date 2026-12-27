-- Native-Korean-leaning Urimal text for Conch's Blessing. Same layout as en.lua (read its header);
-- anything missing here falls back to English. Keep every entry line-for-line
-- parallel with en.lua, and run `python check_locale.py` after editing.
return {
    items = {
        -- Collectibles
        LIVE_EYE = {
            name = "살아있는 눈",
            description = "놓쳐도 괜찮아",
            eid = {
                "괴물을 맞히면 {{Damage}}때리는 힘의 배수가 0.1 늘고, 맞히지 못하면 0.25 줄어듭니다.",
                "#{{Luck}} 행운 1당 5푼의 확률로 줄어들지 않습니다.",
                "#{{Damage}} 배수의 폭 x0.5~x3 (하나 더 가질 때마다 가장 낮은 값 +0.5, 가장 높은 값 +1)",
                "#눈물 말고 다른 것으로 때리면 {{Damage}}때리는 힘의 배수가 가장 높은 값의 절반에 머무릅니다.",
            },
            synergies = {
                rock_bottom = "때리는 힘의 배수가 가장 높은 값에 머무릅니다. (눈물 말고 다른 것으로 때려도 같음)",
            },
        },
        VOID_DAGGER = {
            name = "공허의 짧은 칼",
            description = "공허가 열린다",
            eid = {
                "#내 공격으로 적을 다치게 하면 확률에 따라 그 자리에 내 때리는 힘만큼 아프게 하는 공허의 고리를 불러냅니다.",
                "#확률은 (30 - {{Tears}}쏘는 빠르기)%로 5푼보다 작아지지 않습니다",
                "#위 확률은 {{Luck}}운에 따라 (1+0.1×{{Luck}}운) 배수로 늘어납니다. (많아도 100%)",
                "#고리가 머무는 시간은 {{Damage}}때리는 힘에 따라 늘어나며 때리는 힘 10당 5단계로 늘어납니다.",
                "#{{BlackHeart}}검은 하트는 떨어지지 않습니다.",
                "#{{Warning}} REPENTOGON 권장",
            },
        },
        ETERNAL_FLAME = {
            name = "꺼지지 않는 불꽃",
            description = "씻어 내는 불길",
            eid = {
                "저주가 걸릴 때마다 저주를 없앱니다.",
                "#저주를 없앨 때 때리는 힘(고정) +3.0, 쏘는 빠르기 +1.0을 더하며, 이 힘은 사라지지 않습니다.",
                "#{{EternalHeart}} 영원한 하트 1개를 얻습니다.",
            },
        },
        POWER_TRAINING = {
            name = "힘 기르기",
            description = "이쯤이야 가뿐하지!",
            eid = {
                "쓰면 때리는 힘, 쏘는 빠르기, 닿는 거리, 행운이 1.0~1.3배가 됩니다.",
                "#처음 얻을 때 쓸 힘이 반 차 있습니다",
                "#거듭 쓰면 배수가 바뀐 만큼을 더합니다.",
                "#마지막 배수는 0.5 아래로 내려가지 않습니다.",
            },
        },
        ORAL_STEROIDS = {
            name = "먹는 스테로이드",
            description = "바늘은 무서워",
            eid = {
                "얻을 때 때리는 힘, 쏘는 빠르기, 닿는 거리, 행운이 0.8 ~ 1.5배가 됩니다.",
                "#더 얻으면 배수가 바뀐 만큼을 더합니다.",
                "#마지막 배수는 0.4 아래로 내려가지 않습니다.",
            },
        },
        INJECTABLE_STEROIDS = {
            name = "주사 스테로이드",
            description = "힘을 원해...",
            eid = {
                "쓰면 때리는 힘, 쏘는 빠르기, 닿는 거리, 행운이 0.5~2.0배가 됩니다.",
                "#처음 얻을 때 쓸 힘이 반 차 있습니다",
                "#거듭 쓰면 배수가 바뀐 만큼을 더합니다.",
                "#마지막 배수는 0.25 아래로 내려가지 않습니다.",
                "#{{Warning}} 몸이 갈수록 노래집니다...",
                "#{{Warning}} 처음에는 1% 확률로 곧바로 죽습니다.",
                "#{{Warning}} 곧바로 죽는 것은 보호막이나 무적으로도 막지 못하지만, 되살아나는 힘까지 막지는 않습니다.",
                "#{{Warning}} 쓰면 곧바로 죽을 확률이 3%씩 늘고, 층을 바꾸면 처음 값으로 돌아갑니다.",
                "#방 안의 적을 모두 없앨 때마다 곧바로 죽을 확률이 0.25% 줄어듭니다.",
            },
        },
        RAT = {
            name = "자",
            description = "손톱 먹은 쥐",
            eid = {
                "나와 똑같은 캐릭터를 불러냅니다.",
                "#{{Warning}} 덧붙임 도우미(REPENTOGON)가 있어야 합니다!",
            },
        },
        OX = {
            name = "축",
            description = "누렁소가 일을 더 잘합니다",
            eid = {
                "누렁소는 우두머리 방으로, 검은소는 숨은 방과 더 깊이 숨은 방으로 걸어갑니다",
                "#누렁소의 고랑에서는 {{Damage}}때리는 힘, 검은소의 도랑에서는 {{Tears}}쏘는 빠르기가 2배가 됩니다",
                "#고랑과 도랑이 겹친 곳에 벼가 자라며, 밟으면 둘 다 2배가 되고 벗어나도 2초 동안 이어집니다",
                "#누렁소만 있는 방에서 소라고둥이 긍정으로 대답하면 검은소가 샘이 나서 가장 깊이 숨은 빨간 방을 향해 나아갑니다",
                "#{{Warning}} 덧붙임 도우미(REPENTOGON)를 쓰면 좋습니다",
            },
            synergies = {
                rat = {
                    "나와 똑같은 캐릭터가 누렁소 위에 타서 저절로 적을 칩니다.",
                },
            },
        },
        TIGER = {
            name = "인",
            description = "산의 임금",
            eid = {
                "적을 죽이면 1/3 확률로 창귀가 생겨납니다.",
                "#창귀는 내 때리는 힘의 3배로 적에게 날아가 터집니다.",
                "#창귀에 맞은 적은 3초 동안 겁에 질립니다.",
            },
        },
        RABBIT = {
            name = "묘",
            description = "간을 두고 온 토끼",
            eid = {
                "층마다 첫 방에서 4번째 방에 토끼 발자국이 있는 장애물이 생겨납니다.",
                "#그 장애물을 깨면 뒷장터(블랙마켓)로 가는 사다리가 나오고, 뒷장터에는 {c:RAW_LIVER} 날간이 생깁니다.",
                "#{c:RAW_LIVER} 날간을 얻을 때마다 되살아날 목숨을 하나 얻습니다(많아야 4개)",
                "#{{Warning}} 덧붙임 도우미(REPENTOGON)가 있어야 합니다!",
            },
            synergies = {
                raw_liver = "간 +1 (많아야 4개)",
                dragon = "간이 4개일 때, {c:RAW_LIVER} 날간을 또 얻게 되면 그 층 동안 때리는 힘 배수가 0.4 늘어납니다.",
            },
        },
        DRAGON = {
            name = "진",
            description = "날씨의 신",
            eid = {
                "%DRAGON_WATER%",
                "#{{Tears}} 5 / 쏘는 빠르기 초마다 번개가 적에게 내려칩니다.",
                "#{{Luck}} 번개는 기본 5할 확률로 맞습니다.(행운마다 5푼, 적어도 1할)",
                "#번개는 내 때리는 힘만큼 다치게 하며 방어력을 무시합니다.",
                "#{{Room}} {{ColorYellow}}물이 찬 방에서는 번개가 칠 때마다 모든 적이 번개가 주는 아픔의 1할만큼 더 다칩니다.{{CR}}",
                "#소리 크기는 설정 메뉴(MCM)에서 바꿀 수 있습니다.",
            },
            synergies = {
                dragon = {
                    "번개 대신 5푼 확률로 용오름이 솟습니다 (한꺼번에 5개까지)",
                    "#용오름은 솟은 자리에 5초 동안 남아 적을 끌어당기고 매 순간 내 때리는 힘의 5푼만큼 다치게 합니다",
                },
            },
        },
        SNAKE = {
            name = "사 (WIP)",
            description = "만드는 중",
            eid = {
                "아직 효과가 만들어지지 않았습니다.",
            },
        },
        HORSE = {
            name = "오 (WIP)",
            description = "만드는 중",
            eid = {
                "아직 효과가 만들어지지 않았습니다.",
            },
        },
        GOAT = {
            name = "미 (WIP)",
            description = "만드는 중",
            eid = {
                "아직 효과가 만들어지지 않았습니다.",
            },
        },
        MONKEY = {
            name = "신 (WIP)",
            description = "만드는 중",
            eid = {
                "아직 효과가 만들어지지 않았습니다.",
            },
        },
        CHICKEN = {
            name = "유 (WIP)",
            description = "만드는 중",
            eid = {
                "아직 효과가 만들어지지 않았습니다.",
            },
        },
        DOG = {
            name = "술 (WIP)",
            description = "만드는 중",
            eid = {
                "아직 효과가 만들어지지 않았습니다.",
            },
        },
        PIG = {
            name = "해 (WIP)",
            description = "만드는 중",
            eid = {
                "아직 효과가 만들어지지 않았습니다.",
            },
        },
        KRONOS = {
            name = "크로노스",
            description = "제 새끼를 삼키다",
            eid = {
                "길동무를 삼켜 저마다의 재주와 때리는 힘 2를 얻습니다",
                "#따로 빼 둔 길동무는 삼켜지지 않습니다",
                "#지금 탄알에 다치지 않을 확률: %KRONOS_BLOCK%",
            },
            synergies = {
                twisted_pair = "때리는 힘이 37.5%인 공격을 2개 더합니다.",
                succubus = "기운이 내 둘레를 따라다닙니다.",
                incubus = "때리는 힘이 75%인 공격을 1개 더합니다.",
                seraphim = {
                    "날아다닐 수 있고, 쏜 것은 바위 같은 걸림돌을 꿰뚫습니다.",
                    "{c:SACRED_HEART} 신성한 심장을 얻습니다. (처음 1번만)",
                },
                robo_baby = "{c:TECHNOLOGY} 테크를 얻습니다.",
                robo_baby_2 = "{c:TECHNOLOGY_2} 테크 2를 얻습니다.",
                blue_babys_only_friend = "{c:LUDOVICO_TECHNIQUE} 루도비코를 얻습니다. (처음 1번만)",
                lil_brimstone = "{c:BRIMSTONE} 혈사를 얻습니다.",
                bobs_brain = "{c:IPECAC} 구토제를 얻습니다. (처음 1번만)",
                lil_monstro = "{c:MONSTROS_LUNG} 몬스트로의 폐를 얻습니다. (처음 1번만)",
                lil_haunt = "무엇으로 때리든 적이 겁에 질리게 합니다.",
                blood_puppy = "{c:GIMPY} 김피를 얻습니다. (처음 1번만)",
                angelic_prism = "공격이 4갈래로 갈라져 나갑니다.",
                bot_fly = "{c:LOST_CONTACT} 잃어버린 렌즈를 얻습니다. (처음 1번만)",
                freezer_baby = "{c:URANUS} 천왕성을 얻습니다. (처음 1번만)",
                lil_abaddon = "{c:MAW_OF_THE_VOID} 공허의 구렁텅이를 얻습니다. (처음 1번만)",
                multidimensional_baby = "{c:20_20} 20/20을 얻습니다.",
                harlequin_baby = "{c:THE_WIZ} 법사를 얻습니다.",
                brother_bobby = "{{Tears}} 쏘는 빠르기(고정) +2를 얻습니다.",
                demon_baby = "{c:MARKED} 표식을 얻습니다. (처음 1번만)",
                little_gish = "무엇으로 때리든 적을 느리게 만듭니다.",
                lil_loki = "{c:LOKIS_HORNS} 로키의 뿔을 얻습니다.",
                ghost_baby = "{c:CONTINUUM} 연속체를 얻습니다.",
                rotten_baby = {
                    "적을 때려 다치게 하면 50% 확률로 우리 편 파리를 불러냅니다. ({c:7_SEALS} 7개의 도장과 더함, 많아도 100%)",
                    "지금 우리 편 파리를 불러낼 확률: %KRONOS_FLY%",
                },
                little_steven = "쏜 것이 적을 뒤쫓습니다.",
                rainbow_baby = "{c:FRUIT_CAKE} 과일 케이크를 얻습니다. (처음 1번만)",
                guardian_angel = "움직이는 빠르기{{Speed}} +0.3을 얻습니다.",
                censer = "향로의 기운이 내 자리를 따라다닙니다.",
                leech = "{c:CHARM_VAMPIRE} 흡혈귀의 부적을 얻습니다. (처음 1번만)",
                bomb_bag = "{c:PYRO} 파이로를 얻습니다. (처음 1번만)",
                dark_bum = "{c:MITRE} 주교관을 얻습니다. (처음 1번만)",
                key_bum = "{c:SKELETON_KEY} 해골 열쇠를 얻습니다. (처음 1번만)",
                abel = "{c:MY_REFLECTION} 거울을 얻습니다. (처음 1번만)",
                star_of_bethlehem = {
                    "베들레헴의 별 기운이 내 자리를 따라다닙니다.",
                    "{c:COMPASS} 나침반을 얻습니다. (처음 1번만)",
                },
                farting_baby = "{c:JELLY_BELLY} 젤리 배를 얻습니다. (처음 1번만)",
                samsons_chains = "{c:THUNDER_THIGHS} 천둥 허벅지를 얻습니다. (처음 1번만)",
                finger = "{c:TRACTOR_BEAM} 트랙터 빔을 얻습니다. (처음 1번만)",
                little_chad = "{c:CANDY_HEART} 캔디 하트를 얻습니다. (처음 1번만)",
                sack_of_pennies = "{c:DOLLAR} 달러를 얻습니다. (처음 1번만)",
                sack_of_sacks = "{c:SACK_HEAD} 자루 머리를 얻습니다. (처음 1번만)",
                charged_baby = "{c:9_VOLT} 9볼트를 얻습니다. (처음 1번만)",
                yo_listen = "{c:XRAY_VISION} 엑스레이 투시를 얻습니다. (처음 1번만)",
                daddy_longlegs = {
                    "적을 때려 다치게 하면 10% 확률로 다리가 내려찍어 둘레의 적에게 때리는 힘 x2의 피해를 줍니다. (삼킬 때마다 쌓임)",
                    "지금 내려찍기 확률: %KRONOS_STOMP%",
                },
                sister_maggy = "{c:CRICKETS_HEAD} 크리켓의 머리를 얻습니다. (처음 1번만)",
                little_chubby = "{c:MARS} 화성을 얻습니다. (처음 1번만)",
                big_chubby = {
                    "{c:MARS} 화성을 얻습니다. (처음 1번만)",
                    "적이 쏜 탄알에 맞을 때 1% 확률로 다치지 않습니다. (삼킬 때마다 쌓임)",
                    "지금 탄알에 다치지 않을 확률: %KRONOS_BLOCK%",
                },
                peeper = "{c:MOMS_EYE} 엄마의 눈알을 얻습니다. (처음 1번만)",
                bbf = "{c:FIRE_MIND} 불타는 마음을 얻습니다. (처음 1번만)",
                fates_reward = "{c:20_20} 시력 2.0을 얻습니다. (처음 1번만)",
                lil_gurdy = "{c:CHOCOLATE_MILK} 초콜릿 우유를 얻습니다. (처음 1번만)",
                bumbo = "{c:PIGGY_BANK} 돼지 저금통을 얻습니다. (처음 1번만)",
                spider_mod = "{c:SPIDER_BITE} 거미물림을 얻습니다. (처음 1번만)",
                depression = "{c:HOLY_LIGHT} 신성한 빛을 얻습니다. (처음 1번만)",
                king_baby = "{c:MAGIC_MUSHROOM} 마법의 버섯을 얻습니다. (처음 1번만)",
                acid_baby = "{c:PHD} 박사학위를 얻습니다. (처음 1번만)",
                jaw_bone = "{c:COMPOUND_FRACTURE} 복합 골절을 얻습니다. (처음 1번만)",
                boiled_baby = "{c:EYE_SORE} 흉물을 얻습니다. (처음 1번만)",
                lil_dumpy = "{c:JELLY_BELLY} 젤리 배를 얻습니다. (처음 1번만)",
                fruity_plum = "{c:KIDNEY_STONE} 신장 결석을 얻습니다. (처음 1번만)",
                ["7_seals"] = {
                    "적을 때려 다치게 하면 50% 확률로 우리 편 파리를 불러냅니다. ({c:ROTTEN_BABY} 썩은 아기와 더함, 많아도 100%)",
                    "지금 우리 편 파리를 불러낼 확률: %KRONOS_FLY%",
                },
                juicy_sack = {
                    "적을 때려 다치게 하면 50% 확률로 우리 편 거미를 불러냅니다. ({c:SISSY_LONGLEGS} 눈나 거미와 더함, 많아도 100%)",
                    "지금 우리 편 거미를 불러낼 확률: %KRONOS_SPIDER%",
                },
                sissy_longlegs = {
                    "적을 때려 다치게 하면 50% 확률로 우리 편 거미를 불러냅니다. ({c:JUICY_SACK} 축축한 알집과 더함, 많아도 100%)",
                    "지금 우리 편 거미를 불러낼 확률: %KRONOS_SPIDER%",
                },
                intruder = "무엇으로 때리든 적을 느리게 만듭니다.",
                worm_friend = "무엇으로 때리든 적을 느리게 만듭니다.",
                halo_of_flies = {
                    "적이 쏜 탄알에 맞을 때 1% 확률로 다치지 않습니다. (삼킬 때마다 쌓임)",
                    "지금 탄알에 다치지 않을 확률: %KRONOS_BLOCK%",
                },
                distant_admiration = {
                    "적이 쏜 탄알에 맞을 때 1% 확률로 다치지 않습니다. (삼킬 때마다 쌓임)",
                    "지금 탄알에 다치지 않을 확률: %KRONOS_BLOCK%",
                },
                cube_of_meat = {
                    "적이 쏜 탄알에 맞을 때 1% 확률로 다치지 않습니다. (삼킬 때마다 쌓임)",
                    "지금 탄알에 다치지 않을 확률: %KRONOS_BLOCK%",
                },
                forever_alone = {
                    "적이 쏜 탄알에 맞을 때 1% 확률로 다치지 않습니다. (삼킬 때마다 쌓임)",
                    "지금 탄알에 다치지 않을 확률: %KRONOS_BLOCK%",
                },
                sacrificial_dagger = {
                    "적이 쏜 탄알에 맞을 때 2% 확률로 다치지 않습니다. (삼킬 때마다 쌓임)",
                    "지금 탄알에 다치지 않을 확률: %KRONOS_BLOCK%",
                },
                guppys_hairball = {
                    "적이 쏜 탄알에 맞을 때 1% 확률로 다치지 않습니다. (삼킬 때마다 쌓임)",
                    "지금 탄알에 다치지 않을 확률: %KRONOS_BLOCK%",
                },
                guillotine = {
                    "{{Damage}}때리는 힘 +1, {{Tears}}쏘는 빠르기 +0.5 (삼킬 때마다 쌓임)",
                    "적이 쏜 탄알에 맞을 때 1% 확률로 다치지 않습니다. (삼킬 때마다 쌓임)",
                    "지금 탄알에 다치지 않을 확률: %KRONOS_BLOCK%",
                },
                ball_of_bandages = {
                    "적이 쏜 탄알에 맞을 때 1% 확률로 다치지 않습니다. (삼킬 때마다 쌓임)",
                    "지금 탄알에 다치지 않을 확률: %KRONOS_BLOCK%",
                },
                smart_fly = {
                    "적이 쏜 탄알에 맞을 때 1% 확률로 다치지 않습니다. (삼킬 때마다 쌓임)",
                    "지금 탄알에 다치지 않을 확률: %KRONOS_BLOCK%",
                },
                best_bud = {
                    "적이 쏜 탄알에 맞을 때 1% 확률로 다치지 않습니다. (삼킬 때마다 쌓임)",
                    "지금 탄알에 다치지 않을 확률: %KRONOS_BLOCK%",
                },
                big_fan = {
                    "적이 쏜 탄알에 맞을 때 2% 확률로 다치지 않습니다. (삼킬 때마다 쌓임)",
                    "지금 탄알에 다치지 않을 확률: %KRONOS_BLOCK%",
                },
                punching_bag = {
                    "적이 쏜 탄알에 맞을 때 2% 확률로 다치지 않습니다. (삼킬 때마다 쌓임)",
                    "지금 탄알에 다치지 않을 확률: %KRONOS_BLOCK%",
                },
                sworn_protector = {
                    "적이 쏜 탄알에 맞을 때 5% 확률로 다치지 않습니다. (삼킬 때마다 쌓임)",
                    "지금 탄알에 다치지 않을 확률: %KRONOS_BLOCK%",
                },
                friend_zone = {
                    "적이 쏜 탄알에 맞을 때 1% 확률로 다치지 않습니다. (삼킬 때마다 쌓임)",
                    "지금 탄알에 다치지 않을 확률: %KRONOS_BLOCK%",
                },
                lost_fly = {
                    "적이 쏜 탄알에 맞을 때 1% 확률로 다치지 않습니다. (삼킬 때마다 쌓임)",
                    "지금 탄알에 다치지 않을 확률: %KRONOS_BLOCK%",
                },
                hushy = {
                    "적이 쏜 탄알에 맞을 때 1% 확률로 다치지 않습니다. (삼킬 때마다 쌓임)",
                    "지금 탄알에 다치지 않을 확률: %KRONOS_BLOCK%",
                },
                moms_razor = {
                    "적이 쏜 탄알에 맞을 때 1% 확률로 다치지 않습니다. (삼킬 때마다 쌓임)",
                    "{{BleedingOut}} 적을 때려 다치게 하면 10% 확률로 피를 흘리게 합니다. (삼킬 때마다 쌓임)",
                    "지금 탄알에 다치지 않을 확률: %KRONOS_BLOCK%",
                    "지금 피를 흘리게 할 확률: %KRONOS_BLEED%",
                },
                angry_fly = {
                    "적이 쏜 탄알에 맞을 때 1% 확률로 다치지 않습니다. (삼킬 때마다 쌓임)",
                    "지금 탄알에 다치지 않을 확률: %KRONOS_BLOCK%",
                },
                leprosy = {
                    "적이 쏜 탄알에 맞을 때 1% 확률로 다치지 않습니다. (삼킬 때마다 쌓임)",
                    "지금 탄알에 다치지 않을 확률: %KRONOS_BLOCK%",
                },
                slipped_rib = {
                    "적이 쏜 탄알에 맞을 때 1% 확률로 다치지 않습니다. (삼킬 때마다 쌓임)",
                    "지금 탄알에 다치지 않을 확률: %KRONOS_BLOCK%",
                },
                pointy_rib = {
                    "적이 쏜 탄알에 맞을 때 1% 확률로 다치지 않습니다. (삼킬 때마다 쌓임)",
                    "지금 탄알에 다치지 않을 확률: %KRONOS_BLOCK%",
                },
                psy_fly = {
                    "적이 쏜 탄알에 맞을 때 5% 확률로 다치지 않습니다. (삼킬 때마다 쌓임)",
                    "지금 탄알에 다치지 않을 확률: %KRONOS_BLOCK%",
                },
                tinytoma = {
                    "적이 쏜 탄알에 맞을 때 1% 확률로 다치지 않습니다. (삼킬 때마다 쌓임)",
                    "지금 탄알에 다치지 않을 확률: %KRONOS_BLOCK%",
                },
                headless_baby = "{c:AQUARIUS} 물병자리를 얻습니다. (처음 1번만)",
                cains_other_eye = "{c:RUBBER_CEMENT} 고무 접착제를 얻습니다. (처음 1번만)",
                papa_fly = "{c:HIVE_MIND} 군체의식을 얻습니다. (처음 1번만)",
                shade = "{c:LUSTY_BLOOD} 욕망의 피를 얻습니다. (처음 1번만)",
                obsessed_fan = {
                    "적이 쏜 탄알에 맞을 때 1% 확률로 다치지 않습니다. (삼킬 때마다 쌓임)",
                    "지금 탄알에 다치지 않을 확률: %KRONOS_BLOCK%",
                },
                gemini = "몸이 닿은 적에게 초당 6의 피해를 줍니다. (삼킬 때마다 쌓임)",
                cube_baby = {
                    "{{Freezing}} 적을 때려 다치게 하면 10% 확률로 적을 2초 동안 얼려 멈춥니다. (삼킬 때마다 쌓임)",
                    "지금 얼려 멈출 확률: %KRONOS_FREEZE%",
                },
                lil_spewer = {
                    "적을 때려 다치게 하면 25% 확률로 적이 있는 자리의 바닥에 빨간 웅덩이가 생깁니다. (삼킬 때마다 쌓임)",
                    "지금 웅덩이가 생길 확률: %KRONOS_CREEP%",
                },
                gb_bug = {
                    "삼킬 때 지금까지 삼킨 다른 길동무 가운데 아무렇게나 반을 골라 되돌려줍니다.",
                    "되돌아온 길동무는 다시 삼켜지지 않습니다.",
                },
                bum_friend = {
                    "방 안의 적을 모두 없애면 10% 확률로 주울 것을 아무거나 떨어뜨립니다. (삼킬 때마다 쌓임)",
                    "지금 주울 것을 떨어뜨릴 확률: %KRONOS_PICKUP_DROP%",
                },
                lil_chest = {
                    "{{Chest}} 방 안의 적을 모두 없애면 10% 확률로 상자를 떨어뜨립니다. (삼킬 때마다 쌓임)",
                    "지금 상자를 떨어뜨릴 확률: %KRONOS_CHEST_DROP%",
                },
                relic = "{{SoulHeart}} 방 6개에서 적을 모두 없앨 때마다 푸른 하트를 떨어뜨립니다. (삼킬 때마다 1개씩 더함)",
                mystery_sack = "방 6개에서 적을 모두 없앨 때마다 주울 것을 아무거나 떨어뜨립니다. (삼킬 때마다 1개씩 더함)",
                rune_bag = "{{Rune}} 방 7개에서 적을 모두 없앨 때마다 룬을 떨어뜨립니다. (삼킬 때마다 1개씩 더함)",
                paschal_candle = "{{Tears}} 방 안의 적을 모두 없앨 때마다 쏘는 빠르기 +0.03 (삼킬 때마다 쌓임)",
                holy_water = "맞았을 때 내 발밑에 성수 웅덩이가 생깁니다. (삼킬 때마다 1개씩 더함, 많아도 4개)",
                dry_baby = {
                    "맞았을 때 25% 확률로 {c:NECRONOMICON} 네크로노미콘의 힘이 나옵니다. (삼킬 때마다 쌓임)",
                    "지금 네크로노미콘의 힘이 나올 확률: %KRONOS_NECRONOMICON%",
                },
                milk = "{{Tears}} 층에서 처음 맞았을 때 그 층 동안 쏘는 빠르기 +1 (삼킬 때마다 쌓임)",
                bird_cage = "맞았을 때 가장 가까운 적에게 45의 피해를 줍니다. (삼킬 때마다 쌓임)",
                mystery_egg = "{{Friendly}} 맞았을 때 홀린 우리 편 파리를 불러냅니다. (삼킬 때마다 1마리씩 더함, 많아도 5마리)",
                my_shadow = "{{Friendly}} 맞았을 때 검은 우리 편 애벌레를 불러냅니다. (삼킬 때마다 1마리씩 더함, 많아도 3마리)",
                hallowed_ground = "맞았을 때 가까운 곳에 하얀 똥을 놓습니다.",
                lost_soul = "{{EternalHeart}} 맞지 않고 층을 넘어가면 영원한 하트를 떨어뜨립니다. (삼킬 때마다 1개씩 더함)",
                bloodshot_eye = "피눈물 눈알이 내 자리를 따라다닙니다.",
                mongo_baby = "방에 들어갈 때마다 미니 아이작을 삼킨 수만큼 채워줍니다.",
                buddy_in_a_box = "층마다 다른 길동무 하나를 아무렇게나 골라 삼킨 힘을 얻습니다. (삼킬 때마다 1개씩 더함)",
                lil_delirium = "층마다 다른 길동무 하나를 아무렇게나 골라 삼킨 힘을 얻습니다. (삼킬 때마다 1개씩 더함)",
                box_of_friends = "쓰면 삼켜 얻은 때리는 힘과 저마다의 재주가 그 방에 있는 동안 2배가 됩니다. 방을 나가거나 이어하면 풀리며, 바꿔 받은 아이템은 더 주지 않습니다.",
                monster_manual = "크로노스를 얻기 앞뒤에 불러낸 길동무를 삼켜 그 층에 있는 동안 때리는 힘 +2와 저마다의 재주 또는 바꿔 받은 아이템을 얻습니다. 방을 옮겨도 삼킨 몫을 다시 받지는 않습니다.",
                sacrificial_altar = "쓰면 삼킨 길동무를 많아도 2마리까지 바쳐 악마방 아이템을 만들어 냅니다.",
                trinket_the_twins = "방에 들어가면 50% 확률로 그 방에 있는 동안 삼킨 길동무 하나의 힘이 2배가 됩니다.",
                ["1up"] = "{own:KRONOS} 크로노스에 삼켜지지 않습니다.",
                isaacs_heart = "{own:KRONOS} 크로노스에 삼켜지지 않습니다.",
                dead_cat = "{own:KRONOS} 크로노스에 삼켜지지 않습니다.",
                key_piece_1 = "{own:KRONOS} 크로노스에 삼켜지지 않습니다.",
                key_piece_2 = "{own:KRONOS} 크로노스에 삼켜지지 않습니다.",
                knife_piece_1 = "{own:KRONOS} 크로노스에 삼켜지지 않습니다.",
                knife_piece_2 = "{own:KRONOS} 크로노스에 삼켜지지 않습니다.",
                damocles_passive = "{own:KRONOS} 크로노스에 삼켜지지 않습니다.",
                straw_man = "{own:KRONOS} 크로노스에 삼켜지지 않습니다.",
                blood_oath = "{own:KRONOS} 크로노스에 삼켜지지 않습니다.",
            },
        },
        APPRAISAL_CERTIFICATE = {
            name = "값매김 글",
            description = "이거 훔친 건 아니죠?",
            eid = {
                "{{Coin}} 30원을 써서 지금 들고 있는 장신구를 모두 삼키고 {own:ATROPOS} 아트로포스를 뺀 모든 장신구가 놓인 {c:DEATH_CERTIFICATE} 사망 증명서 차원으로 갑니다.",
                "#첫 번째 방의 왼쪽에는 원래 방으로 돌아가는 문이 늘 열려 있습니다.",
                "#값매김 글로 간 곳에서는 {c:GLOWING_HOUR_GLASS} 빛나는 모래시계를 쓸 수 없습니다.",
            },
            synergies = {
                atropos = {
                    "방마다 장신구 하나를 얻으면 그 방에 남은 장신구만 사라집니다.",
                    "#얻은 장신구는 삼켜지며, 다른 방에서도 하나씩 고를 수 있습니다.",
                },
            },
        },
        MONEY_TEAR = {
            name = "돈 = 쏘는 빠르기",
            description = "돈은 쏘는 빠르기다",
            eid = {
                "지닌 동전 하나마다 쏘는 빠르기(고정)가 0.066 늘어납니다.",
            },
        },
        UTILITY_BELT = {
            name = "여러모로 쓰는 허리띠",
            description = "꼭 갖고 싶은 것",
            eid = {
                "얻을 때 지금 지닌 직접 쓰는 아이템을 주머니 자리로 옮깁니다.",
                "#주머니 자리가 이미 차 있다면 옮기지 않습니다.",
                "#직접 쓰는 아이템이 없다면 다음에 얻는 직접 쓰는 아이템을 주머니 자리로 옮깁니다.",
                "#{{Warning}} 옮길 수 없는 아이템도 있습니다.",
            },
            synergies = {
                book_of_virtues = "{{Warning}} 이 아이템은 주머니 자리로 옮길 수 없습니다",
                d_infinity = "{{Warning}} 이 아이템은 주머니 자리로 옮길 수 없습니다",
                blank_card = "{{Warning}} 이 아이템은 주머니 자리로 옮길 수 없습니다",
                placebo = "{{Warning}} 이 아이템은 주머니 자리로 옮길 수 없습니다",
                clear_rune = "{{Warning}} 이 아이템은 주머니 자리로 옮길 수 없습니다",
                glowing_hour_glass = "{{Warning}} 이 아이템은 주머니 자리로 옮길 수 없습니다",
                jar_of_wisps = "{{Warning}} 이 아이템은 주머니 자리로 옮길 수 없습니다",
            },
        },
        SEALED_DEMON_SWORD = {
            name = "묶인 마검",
            description = "더 많은 피가 필요해...",
            eid = {
                "{{Speed}} 움직이는 빠르기 -0.2",
                "#적이 {c:MEAT_CLEAVER} 고기 도축칼로 쪼개진 채 나타납니다. (체력 40%, 2마리)",
                "#우두머리는 쪼개지지 않습니다.",
                "#{{Warning}} 괴물을 300마리 쓰러뜨리면 {own:TYRFING} 티르핑으로 거듭납니다.",
                "#{{Warning}} REPENTOGON 권장",
            },
        },
        TYRFING = {
            name = "티르핑",
            description = "저주받은 마검",
            eid = {
                "괴물을 쓰러뜨릴 때마다 {{Damage}}때리는 힘이 +0.05 늘어납니다.",
                "#{{Warning}} 맞았을 때 쌓인 때리는 힘의 50%를 잃습니다.",
            },
        },
        ICE_BREATH = {
            name = "얼음 숨결",
            description = "서리의 숨결",
            eid = {
                "(15-{{Luck}}운)번 공격마다 얼음 불꽃 쏘기",
                "#한 번에 많아도 {{Tears}}쏘는 빠르기 수치만큼 쏘기 (적어도 1개)",
                "#얼음 불꽃은 내 {{Damage}}때리는 힘의 20%",
                "#맞히면 {{Luck}}운% 확률로 적이 얼어붙습니다 (많아도 100%)",
                "#{{Warning}} REPENTOGON이 필요합니다!",
            },
        },
        FIRE_BREATH = {
            name = "불꽃 숨결",
            description = "타오르는 숨결",
            eid = {
                "(15-{{Luck}}운)번 공격마다 불꽃 쏘기",
                "#한 번에 많아도 {{Tears}}쏘는 빠르기 수치만큼 쏘기 (적어도 1개)",
                "#불꽃은 내 {{Damage}}때리는 힘의 30%",
                "#맞히면 ({{Luck}}운 x5)% 확률로 적에게 불이 붙습니다 (많아도 100%)",
                "#{{Warning}} REPENTOGON이 필요합니다!",
            },
        },
        SOFLAM = {
            name = "SOFLAM",
            description = "겨눴다!",
            eid = {
                "기본 눈물이 레이저로 바뀝니다",
                "#내 공격으로 적을 다치게 하면 10% 확률로 그 적을 겨눕니다 ({{Luck}}운 x5% 더함)",
                "#겨눈 뒤 1.5초가 지나면 지금 한 번에 쏘는 수만큼 {c:EPIC_FETUS} Epic Fetus 미사일이 1발씩 잇달아 떨어집니다",
                "#미사일이 때리는 힘은 내 {{Damage}}때리는 힘의 3배",
                "#{{Warning}} REPENTOGON이 필요합니다!",
            },
            synergies = {
                mr_mega = {
                    "터지는 범위가 1.5배가 됩니다 (1회)",
                    "#미사일이 때리는 힘에 지닌 Mr. Mega 수만큼 2배씩 거듭 곱합니다",
                },
            },
        },
        TWO_FACED_PENNY = {
            name = "두 얼굴의 돈잎",
            description = "확률은 100%!",
            eid = {
                "얻은 뒤 다음으로 얻는 아이템을 하나 더 얻습니다. 직접 쓰는 아이템은 뺍니다.",
                "#맞지 않고 층을 마치면 그 아이템을 하나 더 얻습니다.",
            },
        },
        INF_D6 = {
            name = "끝없는 주사위",
            description = "마음대로 골라먹는 재미!",
            eid = {
                "더 손쉽게 즐기도록 돕는 아이템",
            },
        },
        SEVERED_OATH = {
            name = "절연",
            description = "이어진 운명을 끊다",
            eid = {
                "지니고 있는 동안 쓸 힘이 가득 차 있으면 새로 나타나는 아이템 받침대에 돌아가며 고를 것을 1개 더합니다. 이미 본 아이템은 그대로입니다.",
                "#이미 고를 수 있던 것에 더해집니다. 절연 자체가 황금 강화되어 있으면 2개 더합니다.",
                "#{c:DEATH_CERTIFICATE} 사망 증명서로 간 곳의 아이템에는 쓰이지 않습니다.",
                "#쓰면 방 안에서 돌아가며 보이던 아이템을 하나씩 따로 나눕니다.",
                "#{{Warning}} REPENTOGON이 필요합니다!",
            },
        },
        CEIL = {
            name = "올림",
            description = "모자라면 채운다!",
            eid = {
                "{{Speed}}움직이는 빠르기, {{Tears}}쏘는 빠르기, {{Damage}}때리는 힘, {{Range}}닿는 거리, {{Shotspeed}}날아가는 빠르기, {{Luck}}행운을 올림합니다.",
                "#소수점 둘째 자리 기준으로 0.01이라도 넘으면 올라갑니다.",
            },
        },
        ROUND = {
            name = "반올림",
            description = "반만 넘으면 된다",
            eid = {
                "{{Speed}}움직이는 빠르기, {{Tears}}쏘는 빠르기, {{Damage}}때리는 힘, {{Range}}닿는 거리, {{Shotspeed}}날아가는 빠르기, {{Luck}}행운을 반올림합니다.",
                "#소수점 둘째 자리 기준으로 0.50부터 올라갑니다.",
                "#{{Luck}}행운을 뺀 나머지 값은 0이 되지 않고 적어도 1이 됩니다.",
            },
            synergies = {
                ceil = "먼저 올림하므로 반올림해도 달라지지 않습니다.",
            },
        },
        FLOOR = {
            name = "내림",
            description = "바닥은 있다",
            eid = {
                "{{Speed}}움직이는 빠르기, {{Tears}}쏘는 빠르기, {{Damage}}때리는 힘, {{Range}}닿는 거리, {{Shotspeed}}날아가는 빠르기, {{Luck}}행운을 내림합니다.",
                "#다만, 캐릭터의 기본값보다 낮아지지 않습니다.",
                "#모드에서 더해진 캐릭터는 {{Player0}}아이작의 기본값을 따릅니다.",
            },
            synergies = {
                ceil = "먼저 올림하고, 기본값보다 낮아지지 않게만 해 줍니다.",
                round = "먼저 반올림하고, 기본값보다 낮아지지 않게만 해 줍니다.",
            },
        },

        REAL_EYES = {
            name = "진실된 눈",
            description = "Real eyes realize real lies",
            eid = { "소라고둥의 대답을 미리 볼 수 있습니다." },
        },

        AR_GLASSES = {
            name = "AR 안경", description = "안에 사람들이 있잖아!",
            eid = {
                "쓰면 다음 소라고둥의 대답을 긍정·중립·부정 가운데서 고릅니다",
                "#쏘는 키로 고르고 직접 쓰는 아이템 키(Space)를 한 번 더 눌러 굳힙니다",
                "#방을 옮기거나 게임을 껐다 켜도 다음에 소라고둥을 쓸 때까지 그대로 남습니다",
            },
        },
        HEMISPATIAL_NEGLECT = {
            name = "편측 무시", description = "              게 보이는 거지?",
            eid = { "{{Damage}} 때리는 힘 ×2.", "#오른쪽 눈에서 눈물이 나오지 않습니다." },
        },
        CONCH_PEARL = {
            name = "소라 진주", description = "타고난 복",
            eid = {
                "{{Quality0}}/{{Quality1}}등급 아이템이 나오지 않습니다.",
                "#{{Quality2}}등급 아이템이 1할 확률로 Conch's Blessing 아이템으로 바뀝니다.",
                "#지닌 개수만큼 1할씩 늘어납니다.",
                "#내가 지닌 아이템 가운데 여러 개 지녀도 소용없는 아이템으로는 바뀌지 않습니다.",
            },
        },
        KIDS_MENU = {
            name = "식구 꾸러미", description = "한 명 더 주세요!",
            eid = {
                "모든 아이템에 길동무 회전 배열을 더하고 1초마다 번갈아 바뀌며 두 아이템 중 하나를 고를 수 있습니다.",
                "#{{Warning}} 덧붙임 도우미(REPENTOGON)가 있어야 합니다!",
            },
        },
        JANGSEUNG = {
            name = "장승",
            description = "천하대장군 지하여장군",
            eid = {
                "남다른 방 문 양옆에 장승이 서고, 사이에 그 방의 표시를 단 금줄이 걸립니다",
                "#{c:RED_KEY} 빨간 열쇠로 가는 길에는 빨간 금줄이 걸립니다",
                "#장승 앞 2칸 안에서는 다치지 않고, 우두머리가 아닌 적은 겁먹고 달아납니다",
                "#{{Warning}} 덧붙임 도우미(REPENTOGON)를 쓰면 좋습니다",
            },
            synergies = {
                trinket_door_stop = "방에 들어올 때마다 들어온 문 양옆에도 장승이 섭니다",
            },
        },
        CONCH_CERTIFICATE = {
            name = "소라 증명 글",
            description = "소라고둥이 틀림없다고 합니다",
            eid = {
                "쓰면 {c:DEATH_CERTIFICATE} 사망 증명서로 가는 곳으로 갑니다.",
                "#첫 받침대부터 이 모드의 아이템과 장신구가 차례로 놓이고, 남은 받침대는 사라집니다.",
                "#아이템을 하나 고르면 원래 방으로 돌아옵니다.",
                "#여러 번 쓸 수 있으며, 같은 층에서는 가져간 아이템이 다시 나오지 않습니다.",
                "#{{Warning}} 덧붙임 도우미(REPENTOGON)가 있어야 합니다!",
            },
        },

        JEON_WOOCHI = {
            name = "전우치",
            description = "도사는 무엇이냐?",
            eid = {
                "아직 다 모으지 못한 묶음 가운데 가장 많이 모은 묶음을 하나 아무렇게나 고릅니다",
                "#전우치가 도술로 고른 묶음을 다 채울 만큼 아이템을 불러냅니다.",
                "#{{Warning}} 덧붙임 도우미(REPENTOGON)가 있어야 합니다!",
            },
        },
        LANDMINE = {
            name = "지뢰",
            description = "움직이지 마!",
            eid = {
                "{{Range}} 고정 닿는 거리 +40, {{Damage}} 때리는 힘 x0.33, {{Tears}} 쏘는 빠르기 x0.8, {{Shotspeed}} 날아가는 빠르기 -0.2",
                "#눈물만 쏘게 되고, 눈물마다 지뢰를 2번 뿌립니다({{Luck}} 행운 5마다 +1번)",
                "#겹쳐 가질 때마다 한 번에 뿌리는 지뢰가 1개씩 늘어납니다",
                "#{{Tears}} 지뢰를 뿌리기 시작하면 5 / 쏘는 빠르기 초 뒤 다시 가득 채워집니다",
                "#지뢰는 내 때리는 힘만큼 아프게 합니다",
                "#지뢰 1할은 녹슨 지뢰로 두 배로 아프게 하고 나도 아프게 합니다",
                "#{{Warning}} 덧붙임 도우미(REPENTOGON)를 쓰면 좋습니다",
            },
            synergies = {
                bomber_boy = "%LANDMINE_SYNERGY% 확률로 지뢰 터짐이 열십자로 퍼집니다",
                hot_bombs = "%LANDMINE_SYNERGY% 확률로 지뢰가 적을 불태웁니다",
                bobs_curse = "%LANDMINE_SYNERGY% 확률로 지뢰가 적에게 독을 퍼뜨립니다",
                sad_bombs = "%LANDMINE_SYNERGY% 확률로 지뢰가 터지면 눈물이 사방으로 퍼집니다",
                scatter_bombs = "%LANDMINE_SYNERGY% 확률로 지뢰가 작은 폭탄으로 흩어집니다",
                brimstone_bombs = "%LANDMINE_SYNERGY% 확률로 지뢰가 터지면 터지는 자리만큼 짧은 혈사포가 열십자로 나갑니다",
                ghost_bombs = "%LANDMINE_SYNERGY% 확률로 지뢰에서 넋이 나와 적에게 날아가 터지며, 지뢰가 주는 아픔의 절반을 줍니다",
                sticky_bombs = "%LANDMINE_SYNERGY% 확률로 지뢰가 적을 끈적이게 합니다",
                butt_bombs = "%LANDMINE_SYNERGY% 확률로 지뢰가 적을 어지럽게 합니다",
                nancy_bombs = "지뢰마다 가진 폭탄 효과가 10할 모두 붙고, 아무 폭탄 효과나 하나 더 붙습니다",
                bobby_bomb = "지뢰가 적에게 기어갑니다",
            },
        },
        UNDERDOG = {
            name = "언더독",
            description = "언더독의 반란!",
            eid = {
                "아이템마다 등급에 맞는 능력을 얻습니다",
                "#{{Quality0}} 나올 확률 x5 / {{Damage}} 때리는 힘 +1.5",
                "#{{Quality1}} 나올 확률 x4 / {{Tears}} 쏘는 빠르기 +0.4",
                "#{{Quality2}} 나올 확률 x3 / {{Range}} 닿는 거리 +0.5",
                "#{{Quality3}} 나올 확률 x2 / {{Luck}} 행운 -0.5",
                "#{{Quality4}} 나올 확률 x1 / {{Speed}} 움직이는 빠르기 -0.1",
                "#여럿이면 배수는 곱하고 능력은 더합니다",
            },
        },
        JOBS_BLESSING = {
            name = "욥의 복",
            -- Job 42:10 in 새번역, the same verse as kr's 개역개정 flavor
            description = "이전에 가졌던 모든 것보다 갑절을 주셨다",
            eid = {
                "아이템, 주운 것, 녹여 삼킨 장신구, 채우는 체력이 지닌 욥의 복 개수만큼 곱해집니다",
                "#{{Pill}} 지닌 알약이 말약으로 바뀝니다",
                "#{{Warning}} 맞은 뒤로 4프레임마다 1/10000로 {c:R_KEY} R 키가 쓰이고 사라집니다",
                "#{{Warning}} 덧붙임 도우미(REPENTOGON)가 있어야 합니다!",
            },
        },
        AGING_CURVE = {
            name = "나이 곡선",
            description = "한창때는 짧다",
            eid = {
                "{{Damage}} 때리는 힘 +10 {{Tears}} 쏘는 빠르기 +5 {{Speed}} 움직이는 빠르기 +1.0 {{Range}} 닿는 거리 +5 {{Shotspeed}} 날아가는 빠르기 +1.0",
                "#방 안의 적을 모두 없앨 때마다 때리는 힘 -0.2 쏘는 빠르기 -0.1 움직이는 빠르기 -0.02 닿는 거리 -0.1 날아가는 빠르기 -0.02",
                "#{{Luck}} 30번째 방 뒤로는 방 안의 적을 모두 없앨 때마다 행운이 0.1씩 오릅니다",
            },
        },

        CEREAL = {
            name = "시리얼",
            description = "우유 먼저? 시리얼 먼저?",
            eid = {
                "부술 아이템 가까이에서 쓰면 아이템 번호대로 숫자 시리얼이 떨어집니다",
                "#숫자 시리얼을 짜맞추려면 {c:BREAKFAST} 아침밥이 0~2등급 아이템은 하나, 3~4등급 아이템은 둘 있어야 합니다",
                "#지금 있는 방에서 나오는 아이템만 만들 수 있습니다(여느 방은 보물방에서 나오는 아이템)",
                "#아이템이 5할 확률로 {c:BREAKFAST} 아침밥으로 바뀌며 가진 개수만큼 확률이 절반으로 줄어듭니다",
                "#{{Warning}} 덧붙임 도우미(REPENTOGON)가 있어야 합니다!",
            },
            synergies = {
                breakfast = "쓰면 아무 숫자 시리얼 3개가 떨어집니다",
            },
        },

        RAINMAKERS_ROSE = {
            name = "레인메이커의 장미",
            description = "먼저 비를 내린 레인메이커에게",
            eid = {
                "{{Shotspeed}} 날아가는 빠르기 + 0.2",
                "#{{Tears}} 5 / 쏘는 빠르기 초마다 하늘에서 아무 데나 적을 뒤쫓는 눈물이 떨어집니다",
                "#맞으면 하늘에서 적을 뒤쫓는 눈물 25개가 한꺼번에 쏟아집니다",
                "#여럿 가지면 늘 떨어지는 눈물이 늘어납니다",
            },
            synergies = {
                dragon = "하늘에서 떨어지는 눈물이 두 배로 늘어납니다",
                brimstone = "빗방울이 떨어진 자리에 붉은 회오리가 솟습니다",
                technology = "비가 하늘에서 내리꽂는 빛줄기가 됩니다",
                tech_x = "빗방울이 떨어진 자리에 빛 고리가 생깁니다",
                dr_fetus = "비 대신 폭탄이 떨어져 터집니다",
                epic_fetus = "비 대신 미사일이 떨어져 크게 터집니다",
                moms_knife = "비가 꿰뚫는 칼날이 됩니다",
                spirit_sword = "비가 칼바람이 됩니다",
                c_section = "비가 아기가 됩니다",
            },
        },

        GIVEAWAY = {
            name = "거저 나눔",
            description = "일단 받아 두자",
            eid = {
                "2할 5푼 확률로 사고파는 물건을 거저 나눠 줍니다",
                "#방을 나가면 거저 나눔이 사라집니다",
            },
        },
        INFANT_REGRESSION = {
            name = "아기로 돌아가기",
            description = "응애!",
            eid = {
                "방 안의 적을 모두 없앨수록 아이작이 아기로 돌아가며 몸이 작아집니다",
                "#어린이(얻을 때): {{Tears}} 쏘는 빠르기 x1.25, {{Damage}} 때리는 힘 x0.9",
                "#걸음마쟁이(25번째 방부터): {{Tears}} 쏘는 빠르기 x1.6, {{Damage}} 때리는 힘 x0.75",
                "#갓난아기(50번째 방부터): {{Tears}} 쏘는 빠르기 x2, {{Damage}} 때리는 힘 x0.6",
            },
            synergies = {
                aging_curve = "방 안의 적을 모두 없앨 때마다 줄어드는 값이 줄지 않고 늘어납니다",
            },
        },
        PATCH_NOTES = {
            name = "고침 알림",
            description = "자세한 내용은 알림판을 보아 주세요",
            eid = {
                "층마다 고침 알림이 나와 능력 2개가 아무렇게나 x1.2 또는 x0.8 되며 쌓입니다",
                "#2할 꼴로 특별한 고침이 대신 나옵니다",
                "#{{ArrowUp}} 급한 고침(4푼) : 가장 최근 내림 없던 일로",
                "#{{ArrowUpDown}} 큰 고침(4푼) : 능력 4개를 올리거나 내림",
                "#{{ConchPatchRollback}} 되돌리기(3푼) : 바로 앞 고침 되돌리기",
                "#{{Warning}} 급한 손질(3푼) : 고침 없음(동전, 폭탄, 열쇠 5개씩)",
                "#{{ArrowDown}} 일부러 그랬음(2푼) : 내림 한 번 더",
                "#{{ConchPatchBalance}} 고르게 맞춤(2푼) : 가장 높은 건 내리고, 가장 낮은 건 올림",
                "#{{ConchPatchSeasonReset}} 철 새로 시작(5리) : 고침 모두 지우기",
                "#{{ConchPatchBugFix}} 벌레 잡기(1푼 5리) : 저주 없애기",
            },
        },
        PLUNDER = {
            name = "빼앗기",
            description = "거대한 차 도둑!",
            eid = {
                "돈이 모자란 물건을 집으면 가진 동전을 모두 내고 특수 그리드와 싸웁니다",
                "#특수 그리드 체력은 모자란 동전 x 내 초당 피해 x 물건 등급(적어도 1)입니다",
                "#치르고 남는 체력이 값보다 적으면 체력을 치르지 않고 특수 폴른과 싸웁니다(하나마다 체력은 내 초당 피해의 33배)",
                "#{{Heart}} 빨간 하트 1칸은 {{SoulHeart}} 넋 하트 3칸으로 셉니다",
                "#5할 꼴로 특수 폴른 대신 특수 사탄이 나옵니다",
                "#{{Warning}} 덧붙임 도우미(REPENTOGON)를 쓰면 좋습니다",
            },
        },

        WAVE = {
            name = "울림",
            description = "울려 퍼져라",
            eid = {
                "치는 것이 닿는 거리까지 부채꼴로 퍼지는 소리 물결로 바뀝니다",
                "#{{Damage}} 때리는 힘 x0.4, {{Tears}} 쏘는 빠르기 x2, {{Range}} 닿는 거리 x2",
                "#{{Damage}} 때리는 힘이 셀수록 부채꼴이 넓어집니다(가장 넓게 70°)",
                "#소리 물결은 닿는 모든 적을 꿰뚫으며 한 번씩 때립니다",
                "#가까울수록 세고 닿는 거리 끝에서 힘이 다 빠집니다",
                "#덧붙임 도우미(REPENTOGON)를 쓰면 눈물이 부딪칠 때의 효과도 붙습니다",
            },
            synergies = {
                brimstone = "소리 물결이 적을 잇달아 때립니다",
                technology = "소리 물결은 멀리 가도 아픔이 줄지 않습니다. 피줄기와 함께하면 1.5배로 아픕니다",
                tech_x = "고리가 움직이는 소리 물결로 바뀌어 적을 잇달아 때립니다",
                technology_zero = "소리 물결 사이에 전기장이 생깁니다",
                ludovico_technique = "눈물 공이 소리 물결을 냅니다",
                monstros_lung = "눈물마다 소리 물결이 나갑니다",
                spoon_bender = "소리 물결이 에돌아 퍼집니다",
                tiny_planet = "소리 물결이 둥글게 퍼집니다",
                tractor_beam = "소리 물결이 한 줄로 모입니다",
                rubber_cement = "소리 물결이 벽에 튕깁니다",
                continuum = "맞은편 벽에서 돌아온 소리 물결은 같은 적을 다시 때릴 수 있습니다",
                my_reflection = "소리 물결이 되돌아옵니다",
                lost_contact = "소리 물결이 적이 쏜 탄을 지웁니다",
            },
        },
        MJOLNIR = {
            name = "묠니르",
            description = "망치의 신?!",
            eid = {
                "망치 1배 아픔, 휘두름·돌림·전기장 적중 시 2할(행운마다 4푼 더)로 3배 벼락",
                "#{{Tears}} 쏘는 빠르기 ×0.5, 전기와 벼락은 방어력 무시",
                "#{{Room}} {{ColorYellow}}물이 찬 방에서 벼락마다 모든 적이 벼락 아픔의 1할만큼 더 다침{{CR}}",
                "#모아 던져 박고 다시 눌러 돌아옴(주울 것도 끌고 옴). 비행 적중 시 착지·회수 때 반드시 벼락",
                "#박힘: 1초마다 5할 아픔·0.5초 저림",
                "#손에 오면: 1배 아픔·밀침 물결",
                "%THOR_ISP%",
                "#{{Warning}} 덧붙임 도우미(REPENTOGON)가 있어야 합니다!",
            },
            synergies = {
                c_section = "아기가 대신 망치를 휘두르고, 먼 괴물에게는 던졌다 되가져옴",
                wave = "휘두르면 부채꼴, 돌리면 소용돌이, 박히면 1초마다 둥근 소리 물결. 소용돌이와 둥근 물결은 5할 아픔, 둥근 물결은 반 초 얼림. 물결이 맞으면 가끔 벼락. {c:BRIMSTONE} 혈사면 혈사 물결",
                epic_fetus = "높이 던져 떨어진 곳에서 터진 뒤 박힘",
                flat_stone = "던진 망치가 튈 때마다 벼락, 끝에 박힘",
                ludovico_technique = "토르 한 벌을 모으면 부리는 눈물 공이 곁의 괴물에게 전기를 쏨",
                incubus = "인큐버스도 망치를 휘두르고 던짐 (7할 5푼 힘, 벼락도 침)",
                twisted_pair = "쌍둥이도 망치를 휘두르고 던짐 (3할 7푼 5리 힘, 벼락도 침)",
                inner_eye = "쏘는 갈래만큼 망치를 돌리고 던짐",
                mutant_spider = "쏘는 갈래만큼 망치를 돌리고 던짐",
                ["20_20"] = "쏘는 갈래만큼 망치를 돌리고 던짐",
                the_wiz = "쏘는 갈래만큼 망치를 돌리고 던짐",
                monstros_lung = {
                    "모으면 망치 14개를 흩뿌려 던짐",
                    "#{c:EPIC_FETUS} Epic Fetus와 함께면 망치 3~4개가 높이 떨어져 저마다 터진 뒤 박힘",
                },
                technology = "휘두르면 빛줄기 고리, 망치와 빛줄기로 이어짐. {c:BRIMSTONE} 피줄기와 함께면 피줄기로 이어짐",
                tech_x = "돌릴수록 고리 반지름 40→80. 던진 크기로 박히고 돌아옴. {c:BRIMSTONE} 돌릴 때부터 돌아올 때까지 피줄기 고리",
                technology_2 = "휘두를 때 작은 빛줄기",
                ipecac = "망치에 맞으면 터짐, 바위·숨은 방 들머리를 부숨",
                terra = "망치로 바위·숨은 방 들머리를 부숨",
                sulfuric_acid = "삭이는 힘이 생기면 망치로 바위·숨은 방 들머리를 부숨",
                jacobs_ladder = "휘둘러 맞히면 닿는 거리 안의 새 적에게 계속 이어짐 (적마다 5할 아픔, 0.5초 저림, 가끔 벼락)",
                continuum = "던진 망치가 벽을 뚫고 맞은편에서 남은 거리만큼 더 날아가 박힘",
                lost_contact = "전기장이 괴물을 때릴 때마다 안에 있는 적의 탄을 지움",
                strange_attractor = "전기장 바깥 1칸까지 적을 가장 가까운 망치로 끌어당김",
                lump_of_coal = "망치가 날아간 거리 1칸마다 전기장 아픔 +0.6 (벼락 제외)",
                haemolacria = "휘두르면 피눈물이 터짐",
                moms_knife = "휘두르면 두 번 때림",
            },
        },
        MEGINGJORD = {
            name = "힘의 띠 메긴교르드",
            description = "힘의 띠를 두르다",
            eid = {
                "{{Damage}} 때리는 힘 ×1.5",
                "#상자를 부숴 열어 열쇠나 폭탄을 쓰지 않습니다",
                "%THOR_ISP%",
                "#{{Warning}} 덧붙임 도우미(REPENTOGON)가 있어야 합니다!",
            },
            synergies = {
                mjolnir = "망치에 맞은 상자도 부숴 열어 열쇠나 폭탄을 쓰지 않습니다",
            },
        },
        JARNGREIPR = {
            name = "쇠장갑 야른그레이프르",
            description = "잡아서, 되던져라",
            eid = {
                "{{Tears}} 쏘는 빠르기 +0.7",
                "#내 공격에 닿은 괴물 탄알을 쏜 괴물에게 때리는 힘 2배로 되받아침",
                "%THOR_ISP%",
            },
            synergies = {
                mjolnir = "{{Tears}} 쏘는 빠르기 ×0.5가 사라지고, 되받아친 탄알이 맞힌 괴물에게 벼락",
                megingjord = "닿은 괴물을 붙잡아 멀리 던져 아픔을 막음: 그 괴물과 부딪힌 괴물에게 때리는 힘 5배 (우두머리는 밀쳐냄, 60초마다)",
            },
        },

        -- Familiars
        TIME_MONEY = {
            name = "시간 = 돈",
            description = "시간은 돈이다",
            eid = {
                "동전 5개를 떨어뜨립니다.",
                "#60초마다 지금 지닌 동전의 5%만큼 동전을 떨어뜨립니다. (적어도 1개)",
                "#이 길동무가 떨어뜨리는 동전은 5% 확률로 5원, 2% 확률로 황금 동전, 2% 확률로 행운 동전, 1% 확률로 10원으로 바뀝니다.",
                "#행운에 따라 위 확률이 (1+0.1×운{{Luck}})배로 4배까지 늘어납니다.",
                "#맞으면 떨어뜨리는 동전이 1개 줄어듭니다.",
            },
            synergies = {
                bffs = "떨어뜨리는 동전의 몫이 10%로 늘어납니다.",
            },
        },
        AZURE_DRAGON = {
            name = "푸른 용",
            description = "해 뜨는 쪽을 지키는 신",
            eid = {
                "기다란 용이 곁을 맴돌다 가까이 온 적에게 달려듭니다",
                "#용의 몸에 닿은 적은 매 순간 내 때리는 힘의 5푼만큼 다칩니다",
                "#용의 머리가 꿰뚫은 적에게 내 때리는 힘의 5할 5푼으로 번개가 떨어집니다 (같은 적은 {{Tears}} 5 / 쏘는 빠르기 초에 한 번)",
                "#번개는 방어력을 무시하고 우두머리를 5배 세게 때립니다 (때리는 힘의 2.75배)",
                "#{{Room}} {{ColorYellow}}물이 찬 방에서는 번개가 칠 때마다 모든 적이 번개가 주는 아픔의 1할만큼 더 다칩니다.{{CR}}",
                "#{{Range}} 닿는 거리에 맞춰 몸이 길어집니다",
                "#{{Shotspeed}} 날아가는 빠르기에 맞춰 빨라집니다 (적어도 절반)",
            },
        },

        HERMIT_CRAB = {
            name = "집게",
            description = "제가 들어 드릴게요",
            eid = {
                "집게가 방을 돌아다니다가, 내가 내려놓은 장신구를 들어줍니다",
                "#장신구가 플레이어 가까이 2칸 안에 있으면 줍지 않습니다",
                "#집게가 든 장신구의 힘을 받습니다",
                "#집게발이 가득 차면 가장 먼저 든 장신구를 내려놓고 새 장신구를 듭니다",
                "#{{Warning}} 덧붙임 도우미(REPENTOGON)가 있어야 합니다!",
            },
            synergies = {
                bffs = "장신구를 2개까지 듭니다",
                kronos = "삼켜지면 들고 있던 장신구가 길이 녹아들고, 들 수 있던 만큼 다음 장신구를 얻자마자 녹여 삼킵니다",
            },
        },
        SEONNYEO = {
            name = "선녀",
            description = "다시보니 선녀같다",
            eid = {
                "방을 떠다니는 선녀를 불러냅니다",
                "#선녀의 빛 안에 있으면 {{Tears}}쏘는 빠르기가 1.5배가 됩니다",
                "#빛 안의 적은 {{Tears}}쏘는 빠르기에 따라 커지는 피해를 받습니다",
            },
            synergies = {
                bffs = "기운이 닿는 곳만 넓어집니다",
                kronos = "기운이 내 둘레를 따라다닙니다.",
            },
        },

        -- Trinkets
        TIME_POWER = {
            name = "시간 = 힘",
            description = "시간은 힘이다",
            eid = {
                "지니고 있으면 초당 {{Damage}}때리는 힘이 0.006 늘어납니다.",
                "#적에게 맞았을 때 60초 동안 더 늘어나지 않습니다.",
            },
        },
        TIME_TEAR = {
            name = "시간 = 쏘는 빠르기",
            description = "시간은 쏘는 빠르기다",
            eid = {
                "지니고 있으면 초당 {{Tears}}쏘는 빠르기(고정)가 0.0066 늘어납니다.",
                "#적에게 맞았을 때 60초 동안 더 늘어나지 않습니다.",
            },
        },
        TIME_LUCK = {
            name = "시간 = 행운",
            description = "시간은 행운이다",
            eid = {
                "지니고 있으면 초당 {{Luck}}운이 0.01 늘어납니다.",
                "#적에게 맞았을 때 60초 동안 더 늘어나지 않습니다.",
            },
        },
        F_MINUS = {
            name = "F -",
            description = "정답만 피하는 것도 행운이야",
            eid = {
                "행운이 5 늘어납니다.",
                "#맞지 않은 채로 다음 층으로 넘어가면 {own:C_MINUS} C -로 거듭납니다.",
            },
        },
        C_MINUS = {
            name = "C -",
            description = "그럴 수 있어. 이런 날도 있는 거지 뭐.",
            eid = {
                "행운이 4 늘어납니다.",
                "#{{Tears}} 쏘는 빠르기(고정)가 2.0 늘어납니다.",
                "#맞지 않은 채로 다음 층으로 넘어가면 {own:B_MINUS} B -로 거듭납니다.",
            },
        },
        B_MINUS = {
            name = "B -",
            description = "시작이 반이다",
            eid = {
                "행운이 3 늘어납니다.",
                "#{{Tears}} 쏘는 빠르기(고정)가 3.0 늘어납니다.",
                "#{{Damage}} 때리는 힘이 3.0 늘어납니다.",
                "#맞지 않은 채로 다음 층으로 넘어가면 {own:A_MINUS} A -로 거듭납니다.",
            },
        },
        A_MINUS = {
            name = "A -",
            description = "잘해 봤어. 아이작",
            eid = {
                "행운이 2 늘어납니다.",
                "#{{Tears}} 쏘는 빠르기(고정)가 4.0 늘어납니다.",
                "#{{Damage}} 때리는 힘이 4.0 늘어납니다.",
                "#4배를 때리는 힘, 행운, 쏘는 빠르기에 나누어 곱합니다. (거듭 겹치지 않음)",
                "#각각 0.8배보다 작지 않게 나눕니다.",
                "#맞으면 {own:B_MINUS} B -로 내려갑니다.",
            },
        },
        ATROPOS = {
            name = "아트로포스",
            description = "끊어진 운명",
            eid = {
                "하나만 골라야 했던 아이템을 모두 얻을 수 있습니다.",
                "#{{Warning}} REPENTOGON 권장",
            },
            synergies = {
                death_certificate = {
                    "사망 증명서로 간 곳의 첫 방 왼쪽에 원래 방으로 돌아가는 문이 열립니다.",
                    "#아이템 하나를 얻으면 그 방에 남은 아이템이 모두 사라지지만, 저절로 원래 방으로 돌아가지는 않습니다.",
                },
            },
        },
        WRONG_ANSWER_NOTE = {
            name = "틀린 답 공책",
            description = "같은 잘못은 두 번 다시 하지 않아!",
            eid = {
                "맞을 때마다 때린 적의 갈래를 적어 두고, 그 갈래의 적에게 주는 피해가 5할 늘어납니다 (쌓임)",
                "#맞지 않고 다음 층으로 가면 모든 적에게 주는 피해가 5할의 절반만큼 늘어납니다 (쌓임)",
                "#{{Warning}} 덧붙임 도우미(REPENTOGON)가 있어야 합니다!",
            },
            -- 2할 5푼 would take two numbers, so the no-hit step is "half of 5할";
            -- in order: golden, Mom's Box, both
            specials = { normal = { 10, 10 }, moms_box = { 10, 10 }, both = { 15, 15 } },
        },
        CONCH_DEBRIS = {
            name = "소라 부스러기",
            description = "다시 물어보세요",
            eid = {
                "소라고둥으로 거듭나지 못하면 나오는 부스러기",
                "#줍자마자 삼켜지며 3개를 모으면 {pocket:CONCH_TICKET} 소라 예약권 1장으로 바뀝니다",
                "#{{Warning}} 덧붙임 도우미(REPENTOGON)가 있어야 합니다!",
            },
        },
        ANGELS_CROWN = {
            name = "천사의 머리테",
            description = "하늘에서 값을 치르다",
            eid = {
                "보물방 아이템이 {{AngelRoom}}천사방 아이템으로 바뀌고, 가게처럼 {{Coin}}동전으로 사게 됩니다.",
                "#{{Warning}} REPENTOGON 권장",
            },
            specials = {
                append = {
                    "25% 확률로 축복받은 보물방이 되어 {{AngelRoom}}천사방 아이템 1개와 {{EternalHeart}}영원한 하트가 더해집니다.",
                    "25% 확률로 축복받은 보물방이 되어 {{AngelRoom}}천사방 아이템 1개와 {{EternalHeart}}영원한 하트가 더해집니다.",
                    "33% 확률로 축복받은 보물방이 되어 {{AngelRoom}}천사방 아이템 1개와 {{EternalHeart}}영원한 하트가 더해집니다.",
                },
            },
        },
    },
    -- Pocket items (cards and runes), keyed like ConchBlessing.PocketData.
    pockets = {
        THURISAZ = {
            name = "투리사즈",
            description = "집어삼킴",
            eid = {
                "무작위 길동무 한 마리를 삼킵니다.",
                "#삼킨 길동무마다 {{Damage}} 때리는 힘 +2와 그 길동무만의 힘을 영영 얻습니다 (크로노스가 없어도 남습니다)",
                "#{{Warning}} 덧붙임 도우미(REPENTOGON)를 쓰면 좋습니다",
            },
            synergies = {
                not_absorbed = "투리사즈에 삼켜지지 않습니다.",
            },
        },
        CONCH_TICKET = {
            name = "소라 예약권",
            description = "미리 잡아 둠",
            eid = {
                "쓰면 다음 소라고둥의 대답을 긍정·중립·부정 가운데서 고릅니다",
                "#쏘는 키로 고르고 카드 쓰는 키(Q)를 한 번 더 눌러 굳힙니다",
                "#방을 옮기거나 게임을 껐다 켜도 다음에 소라고둥을 쓸 때까지 그대로 남습니다",
                "#여러 장을 쓰면 고른 차례대로 미리 잡힙니다",
            },
        },
        URUZ = {
            name = "우루즈",
            description = "굳센 힘",
            eid = {
                "15초 동안 적을 쓰러뜨릴 때마다 {{Damage}} 때리는 힘이 영영 0.05 늘어납니다. 다시 쓰면 지속 시간이 처음부터 시작됩니다",
            },
        },
        GEBO = {
            name = "게보",
            description = "맞바꿈",
            eid = {
                "가장 가까운 아이템의 번호 자리를 다시 늘어놓아 아이템을 바꿉니다",
                "#{{Warning}} 덧붙임 도우미(REPENTOGON)를 쓰면 좋습니다",
            },
        },
    },
    ui = {
        -- Mod Config Menu, in this language; the language setting and its
        -- help stay English (ui.mcm.language* in en.lua) so they can always be read.
        mcm = {
            version = "버전 : %s",
            tab_general = "일반",
            tab_spawn = "나오기",
            tab_sound = "소리",
            sound_title = "--- 소리 맞춤 ---",
            sound_volume = "효과음: %s%%",
            sound_volume_info = {
                "이 모드의 모든 소리 크기입니다.",
                "처음 값: 100%%",
            },
            rain_volume = "빗소리: %s%%",
            rain_volume_info = {
                "진의 빗소리 크기입니다.",
                "처음 값: 100%%",
            },
            options_title = "--- 소라고둥의 축복 맞춤 ---",
            april_fools = "만우절 3D: %s",
            april_fools_auto = "저절로 (4월 1일)",
            april_fools_on = "늘 켜기",
            april_fools_off = "끄기",
            april_fools_info = {
                "아이템과 몬스터를 3D로 보여 줍니다.",
                "저절로: 4월 1일에만 켜짐",
                "덧붙임 도우미(REPENTOGON) 필요",
            },
            spawn_title = "--- 나오기 맞춤 ---",
            on = "켜짐",
            off = "꺼짐",
            debug_mode = "디버그 모드: %s",
            debug_mode_info = {
                "디버그 글을 기록에 남깁니다.",
                "켜짐: 진단 글 보이기",
                "꺼짐: 숨기기 (처음 값)",
            },
            preview_range = "진화 미리보기 거리: %s (%s칸)",
            preview_range_info = {
                "소라고둥 결과가 보이는 거리입니다.",
                "처음 값: 128 (3.2칸)",
            },
            reset = "처음 값으로 되돌리기",
            reset_info = {
                "모든 맞춤을 처음 값으로 돌립니다.",
                "바로 적용됩니다.",
            },
            spawn_collectibles = "아이템: %s",
            spawn_collectibles_info = {
                "모드 아이템이 저절로 나옵니다.",
                "처음 값: 꺼짐",
            },
            spawn_trinkets = "장신구: %s",
            spawn_trinkets_info = {
                "모드 장신구가 저절로 나옵니다.",
                "처음 값: 꺼짐",
            },
        },
        -- The mod's name EID shows beside our items.
        eid = {
            dragon_water = "비가 내려 방이 어두워지고 방에 물이 찹니다.",
            dragon_rain = "비가 내려 방이 어두워집니다.",
            mod_name = "소라고둥의 축복",
        },
        real_eyes = {
            prediction = "미리 보기: %s",
            numbered = "미리 보기 #%s: %s",
        },
        conch_ticket = {
            hint = "< > 고르기   %s 굳히기", confirm_card = "Q", confirm_glasses = "Space",
            waiting = "x%s", reserved = "미리 잡음: %s", separator = ", ",
        },
        cereal = {
            hint_choose = " 고르기", hint_add = " 넣기", hint_remove = " 빼기",
            hint_confirm = "%s 정하기", hint_close = "%s 닫기",
            key_item = "Space", key_card = "Q", key_drop = "Ctrl/Esc",
            result = "%s  %s (%s등급, 우유 %s)",
            nocraft = "%s  %s (만들 수 없음)",
            notroom = "%s  %s (%s에서 만들 수 있음)",
            notroom_none = "%s  %s (만들 수 있는 방 없음)",
            none = "%s  없는 번호",
            active = "플레이어 가까이에 소환",
            no_milk = "우유가 %s개 있어야 해요",
            cancel_none = "%s번은 없는 번호라 그만뒀어요",
            cancel_nocraft = "%s번은 만들 수 없는 아이템이라 그만뒀어요",
            not_room = "%s에서 만들 수 있어요",
            not_room_none = "만들 수 있는 방이 없어요",
            rooms = {
                join = ", ",
                treasure = "보물방·여느 방", shop = "가게", boss = "우두머리 방", devil = "악마방",
                angel = "천사방", secret = "숨은 방", library = "책방", curse = "저주받은 방",
                planetarium = "별 보는 방", ultrasecret = "더 깊이 숨은 방",
            },
            chance = "#{{ColorYellow}}지금 아침밥으로 바뀔 확률 : %s{{CR}}",
        },
        patch_notes = {
            title = "고침 알림 v%s", up = "%s 올림", down = "%s 내림", join = ", ",
            stats = { Damage = "때리는 힘", Tears = "쏘는 빠르기", Range = "닿는 거리", Speed = "움직이는 빠르기", ShotSpeed = "날아가는 빠르기", Luck = "행운" },
            kinds = {
                hotfix = "급한 고침: %s 내림 없던 일로",
                big_update = "큰 고침: %s",
                rollback = "되돌리기: 바로 앞 고침 되돌리기",
                maintenance = "급한 손질: 고침 없음 (동전, 폭탄, 열쇠 5개씩)",
                intended = "일부러 그랬음: %s 한 번 더 내림",
                balance = "고르게 맞춤: %s 내림, %s 올림",
                season_reset = "철 새로 시작: 고침 모두 지우기",
                bug_fix = "벌레 잡기: 저주 없애기",
            },
        },
        plunder = { greed = "{{Warning}} 빼앗기 : 특수 그리드 (체력 %s = 내 초당 피해(%s) x 등급 %s x 모자란 동전 %s)", fallen = "{{Warning}} 빼앗기 : 특수 폴른 %s마리 (하나마다 체력 %s = 내 초당 피해(%s) x %s)", satan = "{{Warning}} 빼앗기 : 특수 사탄 (체력 %s = 내 초당 피해(%s) x %s)" },
        gebo = {
            options = "#{{Card%s}} %s 가운데 하나로 바뀝니다",
            none = "#{{Card%s}} 바꿀 수 없습니다",
        },
        morph = {
            applied = "게임에 적용",
            pending = "보류 - 현재 기본 강화 연출",
            controls = "R 다시 보기 | 방향키 고르기 | Backspace 닫기",
        },
        percent = {
            standard = "%s%%",
            zero = "0할",
            unit1 = "%s할",
            unit2 = "%s푼",
            unit3 = "%s리",
            unit4 = "%s모",
            separator = " ",
            negative = "-%s",
        },
        kronos = {
            transfer_damage = "때리는 힘 +2",
            transfer_return = "길동무 돌려보내기",
            transfer_pretty_fly = "탄알에 다치지 않을 확률 +%s",
        },
        conch_mode = {
            transform = "소라고둥 모드 %s일 때 {{item_name}}으로 바뀜",
            flags = {
                positive = "긍정",
                neutral = "중립",
                negative = "부정",
            },
        },
        injectable_steroids = {
            death_chance = "#{{ColorRed}}곧바로 죽을 확률: %s{{CR}}",
            floor_uses = " (이번 층에서 쓴 횟수: %s회)",
        },
        sealed_demon_sword = {
            remaining_kills = "#{{ColorYellow}}더 쓰러뜨려야 할 수: %s{{CR}}",
        },
        jeon_woochi = {
            summon_count = "#{{ColorYellow}}불러낼 아이템 : %s개{{CR}}",
        },
        underdog = {
            q0 = "#{{Collectible%s}} 얻으면 {{Damage}} 때리는 힘 %s",
            q1 = "#{{Collectible%s}} 얻으면 {{Tears}} 쏘는 빠르기 %s",
            q2 = "#{{Collectible%s}} 얻으면 {{Range}} 닿는 거리 %s",
            q3 = "#{{Collectible%s}} 얻으면 {{Luck}} 행운 %s",
            q4 = "#{{Collectible%s}} 얻으면 {{Speed}} 움직이는 빠르기 %s",
        },
        tyrfing = {
            accumulated_damage = "#{{Damage}} 쌓인 때리는 힘: +%s",
        },
        thor = {
            set_name = "토르",
            set_flavor = "천둥의 신!!",
            set_effect = "날 수 있으며 {{Range}}닿는 거리가 «1.5곱»이 됩니다.#모든 공격에 «light:벼락»이 늘 떨어지고, 벼락은 {{Damage}}«때리는 힘의 5곱» 아픔을 줍니다.#휘둘러 친 경우 전기가 곁의 괴물에게 이어지고, 이어진 괴물마다 벼락이 떨어집니다.#아기도 눈물도 곁의 괴물에게 1초에 5번까지 전기를 쏩니다.#벼락을 칠 때마다 «light:벼락 눈금»이 찹니다. 2초 동안 벼락이 없으면 «blue:2초»에 걸쳐 비워집니다.#눈금이 가득 차면 «blue:5초» 동안 폭주합니다: 벼락이 두 번씩 치고, 방 전체에 벼락이 떨어지며, 죽지 않습니다.#폭주하는 동안에도 벼락을 치면 눈금이 다시 차지만, 갈수록 빨리 닳습니다.",
            isp_missing = "#{{Warning}} 아이템 갖춤 더하기(ISP)를 깔면 토르 갖춤이 더해짐",
        },
        rabbit = {
            revive = "간은 뭍에 숨겨 두고 왔지!",
            offering = "용왕께 간을 바쳤다! 때리는 힘 ×%s",
        },
        utility_belt = {
            pocket_full = "#{{ColorRed}}주머니 자리가 이미 차 있음 - 옮길 수 없음{{CR}}",
            will_move = "#{{ColorGreen}}얻으면 옮길 것: %s{{CR}}",
            no_active = "#{{ColorYellow}}직접 쓰는 아이템 없음 - 다음에 얻는 직접 쓰는 아이템을 옮김{{CR}}",
        },
        void_dagger = {
            proc_chance = "#{{ColorYellow}}지금 나타날 확률: %s{{CR}}",
            proc_detail = " (기본: %s, {{Luck}}x%s)",
        },
    },
}
