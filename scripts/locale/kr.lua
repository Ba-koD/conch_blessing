-- Korean text for Conch's Blessing. Same layout as en.lua (read its header);
-- anything missing here falls back to English. Keep every entry line-for-line
-- parallel with en.lua, and run `python check_locale.py` after editing.
return {
    items = {
        -- Collectibles
        LIVE_EYE = {
            name = "살아있는 눈",
            description = "놓쳐도 괜찮아",
            eid = {
                "적을 맞히면 {{Damage}}데미지 배수가 0.1 증가하고, 놓치면 0.25 감소합니다.",
                "#{{Luck}} 행운 1당 5% 확률로 감소하지 않습니다.",
                "#{{Damage}} 배수 범위 x0.5~x3 (중첩마다 최소 +0.5, 최대 +1)",
                "#눈물이 아닌 공격은 {{Damage}}데미지 배수가 최대치의 절반으로 고정됩니다.",
            },
            synergies = {
                rock_bottom = "데미지 배수가 최대치로 고정됩니다. (눈물이 아닌 공격이어도 동일)",
            },
        },
        VOID_DAGGER = {
            name = "공허의 단검",
            description = "공허가 열린다",
            eid = {
                "#내 공격으로 적에게 피해를 주면 확률로 그 위치에 내 데미지의 보이드 링을 소환합니다.",
                "#확률은 (30 - {{Tears}}연사)%로 5%보다 작아지지 않습니다",
                "#위 확률은 {{Luck}}운에 따라 (1+0.1×{{Luck}}운) 배수로 증가합니다. (최대 100%)",
                "#지속시간은 {{Damage}}데미지에 따라 증가하며 데미지 10당 5단계로 증가합니다.",
                "#{{BlackHeart}}블랙하트는 드랍되지 않습니다.",
                "#{{Warning}} REPENTOGON 권장",
            },
        },
        ETERNAL_FLAME = {
            name = "영원한 불꽃",
            description = "정화의 불길",
            eid = {
                "저주가 걸릴 때마다 저주를 제거합니다.",
                "#저주 제거 시 고정 데미지 +3.0, 연사 +1.0을 영구적으로 부여합니다.",
                "#{{EternalHeart}} 이터널 하트 1개를 획득합니다.",
            },
        },
        POWER_TRAINING = {
            name = "파워 트레이닝",
            description = "라잇웨잇 베이비!",
            eid = {
                "사용시 데미지, 연사, 사거리, 행운이 1.0~1.3배가 됩니다.",
                "#최초 획득시 게이지가 절반 차 있습니다",
                "#중첩시 합연산으로 증가합니다.",
                "#최종 배수는 0.5 아래로 내려가지 않습니다.",
            },
        },
        ORAL_STEROIDS = {
            name = "경구형 스테로이드",
            description = "주사는 무서워",
            eid = {
                "획득시 데미지, 연사, 사거리, 행운이 0.8 ~ 1.5배가 됩니다.",
                "#중첩시 합연산으로 증가합니다.",
                "#최종 배수는 0.4 아래로 내려가지 않습니다.",
            },
        },
        INJECTABLE_STEROIDS = {
            name = "주사 스테로이드",
            description = "힘을 원해...",
            eid = {
                "사용시 데미지, 연사, 사거리, 행운이 0.5~2.0배가 됩니다.",
                "#최초 획득시 게이지가 절반 차 있습니다",
                "#중첩시 합연산으로 증가합니다.",
                "#최종 배수는 0.25 아래로 내려가지 않습니다.",
                "#{{Warning}} 몸이 점점 노래집니다...",
                "#{{Warning}} 기본 1% 확률로 즉사합니다.",
                "#{{Warning}} 즉사는 보호막과 무적을 무시하지만 부활은 정상 발동합니다.",
                "#{{Warning}} 사용시 즉사 확률이 3%씩 증가하고 층마다 초기화됩니다.",
                "#방 클리어시마다 즉사확률이 0.25% 감소합니다.",
            },
        },
        RAT = {
            name = "자",
            description = "손톱 먹은 쥐",
            eid = {
                "나와 똑같은 캐릭터를 소환합니다.",
                "#{{Warning}} REPENTOGON이 필요합니다!",
            },
        },
        OX = {
            name = "축",
            description = "누렁소가 일을 더 잘합니다",
            eid = {
                "누렁소는 보스방으로, 검은소는 비밀방과 일급비밀방으로 걸어갑니다",
                "#누렁소의 고랑에서는 {{Damage}}데미지, 검은소의 도랑에서는 {{Tears}}연사가 2배가 됩니다",
                "#고랑과 도랑이 겹친 곳에 벼가 자라며, 밟으면 둘 다 2배가 되고 벗어나도 2초간 유지됩니다",
                "#누렁소만 있는 방에서 소라고둥 긍정을 띄우면 검은소가 질투하여 빨간 비밀방을 향해 나아갑니다",
                "#{{Warning}} REPENTOGON 권장",
            },
            synergies = {
                rat = {
                    "분신이 누렁소 위에 타서 자동으로 적을 공격합니다.",
                },
            },
        },
        TIGER = {
            name = "인",
            description = "산군",
            eid = {
                "적을 죽이면 1/3 확률로 창귀가 생성됩니다.",
                "#창귀는 내 데미지의 3배로 적에게 날아가 폭발합니다.",
                "#창귀에 맞은 적은 3초간 공포에 걸립니다.",
            },
        },
        RABBIT = {
            name = "묘",
            description = "간을 두고 온 토끼",
            eid = {
                "층마다 시작 방에서 4번째 방에 토끼 발자국이 있는 장애물이 생성됩니다.",
                "#해당 장애물을 부수면 블랙마켓으로 가는 사다리가 나오고, 블랙마켓에는 {c:RAW_LIVER} 생간이 생깁니다.",
                "#{c:RAW_LIVER} 생간을 얻을때마다 부활을 얻습니다(최대 4개)",
                "#{{Warning}} REPENTOGON이 필요합니다!",
            },
            synergies = {
                raw_liver = "간 +1 (최대 4개)",
                dragon = "간이 4개일 때, {c:RAW_LIVER} 생간을 또 얻게 되면 그 층 동안 공격력 배수가 0.4 증가합니다.",
            },
        },
        DRAGON = {
            name = "진",
            description = "날씨의 신",
            eid = {
                "%DRAGON_WATER%",
                "#{{Tears}} 5 / 연사 초마다 번개가 적에게 내려칩니다.",
                "#{{Luck}} 번개는 기본 50% 확률로 적중합니다.(행운당 5%, 최소 10%)",
                "#번개는 내 데미지만큼 피해를 주며 방어력을 무시합니다.",
                "#{{Room}} {{ColorYellow}}물이 찬 방에서는 번개가 칠 때마다 모든 적에게 번개 데미지의 10%를 추가로 줍니다.{{CR}}",
                "#소리 크기는 MCM에서 조절할 수 있습니다.",
            },
            synergies = {
                dragon = {
                    "번개 대신 5% 확률로 용오름이 솟습니다 (동시에 최대 5개)",
                    "#용오름은 솟은 자리에 5초 동안 남아 적을 끌어당기고 매 틱 내 데미지의 5% 피해를 줍니다",
                },
            },
        },
        SNAKE = {
            name = "사 (WIP)",
            description = "개발 중",
            eid = {
                "아직 효과가 구현되지 않았습니다.",
            },
        },
        HORSE = {
            name = "오 (WIP)",
            description = "개발 중",
            eid = {
                "아직 효과가 구현되지 않았습니다.",
            },
        },
        GOAT = {
            name = "미 (WIP)",
            description = "개발 중",
            eid = {
                "아직 효과가 구현되지 않았습니다.",
            },
        },
        MONKEY = {
            name = "신 (WIP)",
            description = "개발 중",
            eid = {
                "아직 효과가 구현되지 않았습니다.",
            },
        },
        CHICKEN = {
            name = "유 (WIP)",
            description = "개발 중",
            eid = {
                "아직 효과가 구현되지 않았습니다.",
            },
        },
        DOG = {
            name = "술 (WIP)",
            description = "개발 중",
            eid = {
                "아직 효과가 구현되지 않았습니다.",
            },
        },
        PIG = {
            name = "해 (WIP)",
            description = "개발 중",
            eid = {
                "아직 효과가 구현되지 않았습니다.",
            },
        },
        KRONOS = {
            name = "크로노스",
            description = "자식을 삼키다",
            eid = {
                "패밀리어를 흡수하여 고유능력과 데미지 2를 얻습니다",
                "#일부 패밀리어는 제외 목록에 따라 흡수되지 않습니다",
                "#현재 탄환 무시 확률: %KRONOS_BLOCK%",
            },
            synergies = {
                twisted_pair = "37.5% 데미지의 공격을 2개 추가합니다.",
                succubus = "내 주변으로 오라가 고정됩니다.",
                incubus = "75% 데미지의 공격을 1개 추가합니다.",
                seraphim = {
                    "공중, 지형관통 효과를 얻습니다.",
                    "{c:SACRED_HEART} 신성한 심장을 획득합니다. (최초 1회)",
                },
                robo_baby = "{c:TECHNOLOGY} 테크를 얻습니다.",
                robo_baby_2 = "{c:TECHNOLOGY_2} 테크 2를 얻습니다.",
                blue_babys_only_friend = "{c:LUDOVICO_TECHNIQUE} 루도비코를 얻습니다. (최초 1회)",
                lil_brimstone = "{c:BRIMSTONE} 혈사를 얻습니다.",
                bobs_brain = "{c:IPECAC} 구토제를 얻습니다. (최초 1회)",
                lil_monstro = "{c:MONSTROS_LUNG} 몬스트로의 폐를 얻습니다. (최초 1회)",
                lil_haunt = "모든 공격에 공포 효과를 부여합니다.",
                blood_puppy = "{c:GIMPY} 김피를 얻습니다. (최초 1회)",
                angelic_prism = "공격이 4갈래로 갈라져 나갑니다.",
                bot_fly = "{c:LOST_CONTACT} 잃어버린 렌즈를 얻습니다. (최초 1회)",
                freezer_baby = "{c:URANUS} 천왕성을 얻습니다. (최초 1회)",
                lil_abaddon = "{c:MAW_OF_THE_VOID} 공허의 구렁텅이를 얻습니다. (최초 1회)",
                multidimensional_baby = "{c:20_20} 20/20을 얻습니다.",
                harlequin_baby = "{c:THE_WIZ} 법사를 얻습니다.",
                brother_bobby = "{{Tears}} 고정연사 +2를 얻습니다.",
                demon_baby = "{c:MARKED} 표식을 얻습니다. (최초 1회)",
                little_gish = "모든 공격에 느림 효과를 부여합니다.",
                lil_loki = "{c:LOKIS_HORNS} 로키의 뿔을 얻습니다.",
                ghost_baby = "{c:CONTINUUM} 연속체를 얻습니다.",
                rotten_baby = {
                    "공격이 적에게 피해를 주면 50% 확률로 아군 파리를 소환합니다. ({c:7_SEALS} 7개의 도장과 합산, 최대 100%)",
                    "현재 아군 파리 소환 확률: %KRONOS_FLY%",
                },
                little_steven = "유도 효과를 얻습니다.",
                rainbow_baby = "{c:FRUIT_CAKE} 과일 케이크를 얻습니다. (최초 1회)",
                guardian_angel = "이동 속도{{Speed}} +0.3을 얻습니다.",
                censer = "향로의 오라 효과가 플레이어 위치에 고정됩니다.",
                leech = "{c:CHARM_VAMPIRE} 흡혈귀의 부적을 얻습니다. (최초 1회)",
                bomb_bag = "{c:PYRO} 파이로를 얻습니다. (최초 1회)",
                dark_bum = "{c:MITRE} 주교관을 얻습니다. (최초 1회)",
                key_bum = "{c:SKELETON_KEY} 해골 열쇠를 얻습니다. (최초 1회)",
                abel = "{c:MY_REFLECTION} 거울을 얻습니다. (최초 1회)",
                star_of_bethlehem = {
                    "베들레헴의 별 오라가 플레이어 위치에 고정됩니다.",
                    "{c:COMPASS} 나침반을 얻습니다. (최초 1회)",
                },
                farting_baby = "{c:JELLY_BELLY} 젤리 배를 얻습니다. (최초 1회)",
                samsons_chains = "{c:THUNDER_THIGHS} 천둥 허벅지를 얻습니다. (최초 1회)",
                finger = "{c:TRACTOR_BEAM} 트랙터 빔을 얻습니다. (최초 1회)",
                little_chad = "{c:CANDY_HEART} 캔디 하트를 얻습니다. (최초 1회)",
                sack_of_pennies = "{c:DOLLAR} 달러를 얻습니다. (최초 1회)",
                sack_of_sacks = "{c:SACK_HEAD} 자루 머리를 얻습니다. (최초 1회)",
                charged_baby = "{c:9_VOLT} 9볼트를 얻습니다. (최초 1회)",
                yo_listen = "{c:XRAY_VISION} 엑스레이 투시를 얻습니다. (최초 1회)",
                daddy_longlegs = {
                    "공격이 적에게 피해를 주면 10% 확률로 다리가 내려찍어 주변 적에게 공격력 x2의 피해를 줍니다. (흡수할 때마다 누적)",
                    "현재 내려찍기 확률: %KRONOS_STOMP%",
                },
                sister_maggy = "{c:CRICKETS_HEAD} 크리켓의 머리를 얻습니다. (최초 1회)",
                little_chubby = "{c:MARS} 화성을 얻습니다. (최초 1회)",
                big_chubby = {
                    "{c:MARS} 화성을 얻습니다. (최초 1회)",
                    "적의 탄환에 맞을 때 1% 확률로 피해를 무시합니다. (흡수할 때마다 누적)",
                    "현재 탄환 무시 확률: %KRONOS_BLOCK%",
                },
                peeper = "{c:MOMS_EYE} 엄마의 눈알을 얻습니다. (최초 1회)",
                bbf = "{c:FIRE_MIND} 불타는 마음을 얻습니다. (최초 1회)",
                fates_reward = "{c:20_20} 시력 2.0을 얻습니다. (최초 1회)",
                lil_gurdy = "{c:CHOCOLATE_MILK} 초콜릿 우유를 얻습니다. (최초 1회)",
                bumbo = "{c:PIGGY_BANK} 돼지 저금통을 얻습니다. (최초 1회)",
                spider_mod = "{c:SPIDER_BITE} 거미물림을 얻습니다. (최초 1회)",
                depression = "{c:HOLY_LIGHT} 신성한 빛을 얻습니다. (최초 1회)",
                king_baby = "{c:MAGIC_MUSHROOM} 마법의 버섯을 얻습니다. (최초 1회)",
                acid_baby = "{c:PHD} 박사학위를 얻습니다. (최초 1회)",
                jaw_bone = "{c:COMPOUND_FRACTURE} 복합 골절을 얻습니다. (최초 1회)",
                boiled_baby = "{c:EYE_SORE} 흉물을 얻습니다. (최초 1회)",
                lil_dumpy = "{c:JELLY_BELLY} 젤리 배를 얻습니다. (최초 1회)",
                fruity_plum = "{c:KIDNEY_STONE} 신장 결석을 얻습니다. (최초 1회)",
                ["7_seals"] = {
                    "공격이 적에게 피해를 주면 50% 확률로 아군 파리를 소환합니다. ({c:ROTTEN_BABY} 썩은 아기와 합산, 최대 100%)",
                    "현재 아군 파리 소환 확률: %KRONOS_FLY%",
                },
                juicy_sack = {
                    "공격이 적에게 피해를 주면 50% 확률로 아군 거미를 소환합니다. ({c:SISSY_LONGLEGS} 눈나 거미와 합산, 최대 100%)",
                    "현재 아군 거미 소환 확률: %KRONOS_SPIDER%",
                },
                sissy_longlegs = {
                    "공격이 적에게 피해를 주면 50% 확률로 아군 거미를 소환합니다. ({c:JUICY_SACK} 축축한 알집과 합산, 최대 100%)",
                    "현재 아군 거미 소환 확률: %KRONOS_SPIDER%",
                },
                intruder = "모든 공격에 느림 효과를 부여합니다.",
                worm_friend = "모든 공격에 느림 효과를 부여합니다.",
                halo_of_flies = {
                    "적의 탄환에 맞을 때 1% 확률로 피해를 무시합니다. (흡수할 때마다 누적)",
                    "현재 탄환 무시 확률: %KRONOS_BLOCK%",
                },
                distant_admiration = {
                    "적의 탄환에 맞을 때 1% 확률로 피해를 무시합니다. (흡수할 때마다 누적)",
                    "현재 탄환 무시 확률: %KRONOS_BLOCK%",
                },
                cube_of_meat = {
                    "적의 탄환에 맞을 때 1% 확률로 피해를 무시합니다. (흡수할 때마다 누적)",
                    "현재 탄환 무시 확률: %KRONOS_BLOCK%",
                },
                forever_alone = {
                    "적의 탄환에 맞을 때 1% 확률로 피해를 무시합니다. (흡수할 때마다 누적)",
                    "현재 탄환 무시 확률: %KRONOS_BLOCK%",
                },
                sacrificial_dagger = {
                    "적의 탄환에 맞을 때 2% 확률로 피해를 무시합니다. (흡수할 때마다 누적)",
                    "현재 탄환 무시 확률: %KRONOS_BLOCK%",
                },
                guppys_hairball = {
                    "적의 탄환에 맞을 때 1% 확률로 피해를 무시합니다. (흡수할 때마다 누적)",
                    "현재 탄환 무시 확률: %KRONOS_BLOCK%",
                },
                guillotine = {
                    "{{Damage}}공격력 +1, {{Tears}}연사 +0.5 (흡수할 때마다 누적)",
                    "적의 탄환에 맞을 때 1% 확률로 피해를 무시합니다. (흡수할 때마다 누적)",
                    "현재 탄환 무시 확률: %KRONOS_BLOCK%",
                },
                ball_of_bandages = {
                    "적의 탄환에 맞을 때 1% 확률로 피해를 무시합니다. (흡수할 때마다 누적)",
                    "현재 탄환 무시 확률: %KRONOS_BLOCK%",
                },
                smart_fly = {
                    "적의 탄환에 맞을 때 1% 확률로 피해를 무시합니다. (흡수할 때마다 누적)",
                    "현재 탄환 무시 확률: %KRONOS_BLOCK%",
                },
                best_bud = {
                    "적의 탄환에 맞을 때 1% 확률로 피해를 무시합니다. (흡수할 때마다 누적)",
                    "현재 탄환 무시 확률: %KRONOS_BLOCK%",
                },
                big_fan = {
                    "적의 탄환에 맞을 때 2% 확률로 피해를 무시합니다. (흡수할 때마다 누적)",
                    "현재 탄환 무시 확률: %KRONOS_BLOCK%",
                },
                punching_bag = {
                    "적의 탄환에 맞을 때 2% 확률로 피해를 무시합니다. (흡수할 때마다 누적)",
                    "현재 탄환 무시 확률: %KRONOS_BLOCK%",
                },
                sworn_protector = {
                    "적의 탄환에 맞을 때 5% 확률로 피해를 무시합니다. (흡수할 때마다 누적)",
                    "현재 탄환 무시 확률: %KRONOS_BLOCK%",
                },
                friend_zone = {
                    "적의 탄환에 맞을 때 1% 확률로 피해를 무시합니다. (흡수할 때마다 누적)",
                    "현재 탄환 무시 확률: %KRONOS_BLOCK%",
                },
                lost_fly = {
                    "적의 탄환에 맞을 때 1% 확률로 피해를 무시합니다. (흡수할 때마다 누적)",
                    "현재 탄환 무시 확률: %KRONOS_BLOCK%",
                },
                hushy = {
                    "적의 탄환에 맞을 때 1% 확률로 피해를 무시합니다. (흡수할 때마다 누적)",
                    "현재 탄환 무시 확률: %KRONOS_BLOCK%",
                },
                moms_razor = {
                    "적의 탄환에 맞을 때 1% 확률로 피해를 무시합니다. (흡수할 때마다 누적)",
                    "{{BleedingOut}} 공격이 적에게 피해를 주면 10% 확률로 출혈시킵니다. (흡수할 때마다 누적)",
                    "현재 탄환 무시 확률: %KRONOS_BLOCK%",
                    "현재 출혈 확률: %KRONOS_BLEED%",
                },
                angry_fly = {
                    "적의 탄환에 맞을 때 1% 확률로 피해를 무시합니다. (흡수할 때마다 누적)",
                    "현재 탄환 무시 확률: %KRONOS_BLOCK%",
                },
                leprosy = {
                    "적의 탄환에 맞을 때 1% 확률로 피해를 무시합니다. (흡수할 때마다 누적)",
                    "현재 탄환 무시 확률: %KRONOS_BLOCK%",
                },
                slipped_rib = {
                    "적의 탄환에 맞을 때 1% 확률로 피해를 무시합니다. (흡수할 때마다 누적)",
                    "현재 탄환 무시 확률: %KRONOS_BLOCK%",
                },
                pointy_rib = {
                    "적의 탄환에 맞을 때 1% 확률로 피해를 무시합니다. (흡수할 때마다 누적)",
                    "현재 탄환 무시 확률: %KRONOS_BLOCK%",
                },
                psy_fly = {
                    "적의 탄환에 맞을 때 5% 확률로 피해를 무시합니다. (흡수할 때마다 누적)",
                    "현재 탄환 무시 확률: %KRONOS_BLOCK%",
                },
                tinytoma = {
                    "적의 탄환에 맞을 때 1% 확률로 피해를 무시합니다. (흡수할 때마다 누적)",
                    "현재 탄환 무시 확률: %KRONOS_BLOCK%",
                },
                headless_baby = "{c:AQUARIUS} 물병자리를 얻습니다. (최초 1회)",
                cains_other_eye = "{c:RUBBER_CEMENT} 고무 접착제를 얻습니다. (최초 1회)",
                papa_fly = "{c:HIVE_MIND} 군체의식을 얻습니다. (최초 1회)",
                shade = "{c:LUSTY_BLOOD} 욕망의 피를 얻습니다. (최초 1회)",
                obsessed_fan = {
                    "적의 탄환에 맞을 때 1% 확률로 피해를 무시합니다. (흡수할 때마다 누적)",
                    "현재 탄환 무시 확률: %KRONOS_BLOCK%",
                },
                gemini = "접촉한 적에게 초당 6의 피해를 줍니다. (흡수할 때마다 누적)",
                cube_baby = {
                    "{{Freezing}} 공격이 적에게 피해를 주면 10% 확률로 적을 2초간 얼려 멈춥니다. (흡수할 때마다 누적)",
                    "현재 빙결 확률: %KRONOS_FREEZE%",
                },
                lil_spewer = {
                    "공격이 적에게 피해를 주면 25% 확률로 적 위치에 빨간 장판이 생깁니다. (흡수할 때마다 누적)",
                    "현재 장판 생성 확률: %KRONOS_CREEP%",
                },
                gb_bug = {
                    "흡수 시 지금까지 흡수한 다른 패밀리어 중 무작위로 절반을 되돌려줍니다.",
                    "되돌아온 패밀리어는 다시 흡수되지 않습니다.",
                },
                bum_friend = {
                    "방 클리어 시 10% 확률로 랜덤 픽업을 드랍합니다. (흡수할 때마다 누적)",
                    "현재 픽업 드랍 확률: %KRONOS_PICKUP_DROP%",
                },
                lil_chest = {
                    "{{Chest}} 방 클리어 시 10% 확률로 상자를 드랍합니다. (흡수할 때마다 누적)",
                    "현재 상자 드랍 확률: %KRONOS_CHEST_DROP%",
                },
                relic = "{{SoulHeart}} 방 6개 클리어마다 소울하트를 드랍합니다. (흡수할 때마다 1개씩 추가)",
                mystery_sack = "방 6개 클리어마다 랜덤 픽업을 드랍합니다. (흡수할 때마다 1개씩 추가)",
                rune_bag = "{{Rune}} 방 7개 클리어마다 룬을 드랍합니다. (흡수할 때마다 1개씩 추가)",
                paschal_candle = "{{Tears}} 방 클리어 시마다 연사 +0.03 (흡수할 때마다 누적)",
                holy_water = "피격 시 캐릭터 위치에 성수 장판이 생깁니다. (흡수할 때마다 1개씩 추가, 최대 4개)",
                dry_baby = {
                    "피격 시 25% 확률로 {c:NECRONOMICON} 네크로노미콘이 발동합니다. (흡수할 때마다 누적)",
                    "현재 네크로노미콘 발동 확률: %KRONOS_NECRONOMICON%",
                },
                milk = "{{Tears}} 스테이지에서 처음 피격 시 그 스테이지 동안 연사 +1 (흡수할 때마다 누적)",
                bird_cage = "피격 시 가장 가까운 적에게 45의 피해를 줍니다. (흡수할 때마다 누적)",
                mystery_egg = "{{Friendly}} 피격 시 매혹된 아군 파리를 소환합니다. (흡수할 때마다 1마리씩 추가, 최대 5마리)",
                my_shadow = "{{Friendly}} 피격 시 검은색 아군 애벌레를 소환합니다. (흡수할 때마다 1마리씩 추가, 최대 3마리)",
                hallowed_ground = "피격 시 근처에 하얀 똥을 설치합니다.",
                lost_soul = "{{EternalHeart}} 피격 없이 스테이지를 넘어가면 이터널하트를 드랍합니다. (흡수할 때마다 1개씩 추가)",
                bloodshot_eye = "피눈물 눈알이 플레이어 위치에 고정됩니다.",
                mongo_baby = "방에 들어갈 때마다 미니 아이작을 흡수한 수만큼 채워줍니다.",
                buddy_in_a_box = "스테이지마다 다른 패밀리어 하나의 흡수 효과를 무작위로 얻습니다. (흡수할 때마다 1개씩 추가)",
                lil_delirium = "스테이지마다 다른 패밀리어 하나의 흡수 효과를 무작위로 얻습니다. (흡수할 때마다 1개씩 추가)",
                box_of_friends = "사용 시 그 방에서 흡수 공격력과 고유능력이 2배가 됩니다. 방을 나가거나 이어하기 시 해제되며 변환 아이템은 추가 지급하지 않습니다.",
                monster_manual = "크로노스 획득 전후에 소환한 패밀리어를 흡수해 그 스테이지 동안 데미지 +2와 고유 효과 또는 변환 아이템을 얻습니다. 방 이동으로 같은 흡수 보상을 다시 얻지 않습니다.",
                sacrificial_altar = "사용 시 흡수한 패밀리어를 최대 2마리 제물로 바쳐 악마방 아이템을 생성합니다.",
                trinket_the_twins = "방 입장 시 50% 확률로 그 방에서 흡수한 패밀리어 하나의 효과가 2배가 됩니다.",
                ["1up"] = "{own:KRONOS} 크로노스에 흡수되지 않습니다.",
                isaacs_heart = "{own:KRONOS} 크로노스에 흡수되지 않습니다.",
                dead_cat = "{own:KRONOS} 크로노스에 흡수되지 않습니다.",
                key_piece_1 = "{own:KRONOS} 크로노스에 흡수되지 않습니다.",
                key_piece_2 = "{own:KRONOS} 크로노스에 흡수되지 않습니다.",
                knife_piece_1 = "{own:KRONOS} 크로노스에 흡수되지 않습니다.",
                knife_piece_2 = "{own:KRONOS} 크로노스에 흡수되지 않습니다.",
                damocles_passive = "{own:KRONOS} 크로노스에 흡수되지 않습니다.",
                straw_man = "{own:KRONOS} 크로노스에 흡수되지 않습니다.",
                blood_oath = "{own:KRONOS} 크로노스에 흡수되지 않습니다.",
            },
        },
        APPRAISAL_CERTIFICATE = {
            name = "감정 평가서",
            description = "이거 장물 아니죠?",
            eid = {
                "{{Coin}} 30원을 소비하여 현재 들고 있는 장신구를 모두 흡수하고 {own:ATROPOS} 아트로포스를 제외한 모든 장신구가 진열된 {c:DEATH_CERTIFICATE} 사망 증명서 차원으로 이동합니다.",
                "#첫 번째 방의 왼쪽에는 원래 방으로 돌아가는 문이 항상 열려 있습니다.",
                "#감정 평가서 공간 안에서는 {c:GLOWING_HOUR_GLASS} 빛나는 모래시계를 사용할 수 없습니다.",
            },
            synergies = {
                atropos = {
                    "각 방에서 장신구 하나를 획득하면 그 방에 남은 장신구만 사라집니다.",
                    "#획득한 장신구는 흡수되며, 다른 방에서도 하나씩 고를 수 있습니다.",
                },
            },
        },
        MONEY_TEAR = {
            name = "돈 = 연사",
            description = "돈은 연사다",
            eid = {
                "소지하고 있는 동전당 고정연사가 0.066 증가합니다.",
            },
        },
        UTILITY_BELT = {
            name = "다용도 벨트",
            description = "잇 아이템",
            eid = {
                "획득 시 현재 액티브 아이템을 포켓 슬롯으로 이동합니다.",
                "#포켓 슬롯이 이미 차있다면 이동하지 않습니다.",
                "#액티브 아이템이 없다면 다음 획득하는 액티브를 포켓 슬롯으로 이동합니다.",
                "#{{Warning}} 일부 아이템은 이동할 수 없습니다.",
            },
            synergies = {
                book_of_virtues = "{{Warning}} 해당 액티브는 포켓 슬롯으로 이동되지 않습니다",
                d_infinity = "{{Warning}} 해당 액티브는 포켓 슬롯으로 이동되지 않습니다",
                blank_card = "{{Warning}} 해당 액티브는 포켓 슬롯으로 이동되지 않습니다",
                placebo = "{{Warning}} 해당 액티브는 포켓 슬롯으로 이동되지 않습니다",
                clear_rune = "{{Warning}} 해당 액티브는 포켓 슬롯으로 이동되지 않습니다",
                glowing_hour_glass = "{{Warning}} 해당 액티브는 포켓 슬롯으로 이동되지 않습니다",
                jar_of_wisps = "{{Warning}} 해당 액티브는 포켓 슬롯으로 이동되지 않습니다",
            },
        },
        SEALED_DEMON_SWORD = {
            name = "봉인된 마검",
            description = "더 많은 피가 필요해...",
            eid = {
                "{{Speed}} 이동속도가 -0.2 감소합니다.",
                "#적이 {c:MEAT_CLEAVER} 고기 도축칼로 쪼개진 상태로 등장합니다. (체력 40%, 2마리)",
                "#보스는 쪼개지지 않습니다.",
                "#{{Warning}} 몬스터를 300마리 처치하면 {own:TYRFING} 티르핑으로 진화합니다.",
                "#{{Warning}} REPENTOGON 권장",
            },
        },
        TYRFING = {
            name = "티르핑",
            description = "저주받은 마검",
            eid = {
                "몬스터 처치 시마다 {{Damage}}공격력이 +0.05 증가합니다.",
                "#{{Warning}} 피격 시 누적된 공격력의 50%를 잃습니다.",
            },
        },
        ICE_BREATH = {
            name = "아이스 브레스",
            description = "서리의 숨결",
            eid = {
                "(15-{{Luck}}운)번 공격마다 얼음 불꽃 발사",
                "#한 번에 최대 {{Tears}}연사 수치만큼 발사 (최소 1개)",
                "#얼음 불꽃은 내 {{Damage}}데미지의 20%",
                "#적중 시 {{Luck}}운% 확률로 빙결 (최대 100%)",
                "#{{Warning}} REPENTOGON이 필요합니다!",
            },
        },
        FIRE_BREATH = {
            name = "파이어 브레스",
            description = "작열의 숨결",
            eid = {
                "(15-{{Luck}}운)번 공격마다 불꽃 발사",
                "#한 번에 최대 {{Tears}}연사 수치만큼 발사 (최소 1개)",
                "#불꽃은 내 {{Damage}}데미지의 30%",
                "#적중 시 ({{Luck}}운 x5)% 확률로 화상 (최대 100%)",
                "#{{Warning}} REPENTOGON이 필요합니다!",
            },
        },
        SOFLAM = {
            name = "SOFLAM",
            description = "타겟 조준 완료",
            eid = {
                "기본 눈물이 레이저로 대체됩니다",
                "#내 공격으로 적에게 피해를 주면 10% 확률로 타겟이 지정됩니다 ({{Luck}}운 x5% 추가)",
                "#타겟으로 지정되면 1.5초 뒤 현재 멀티샷 수만큼 {c:EPIC_FETUS} Epic Fetus 미사일이 1발씩 연속으로 떨어집니다",
                "#미사일은 내 {{Damage}}공격력의 3배 데미지",
                "#{{Warning}} REPENTOGON이 필요합니다!",
            },
            synergies = {
                mr_mega = {
                    "폭발 범위가 1.5배가 됩니다 (1회)",
                    "#미사일 데미지가 Mr. Mega 개수만큼 2배씩 중첩됩니다",
                },
            },
        },
        TWO_FACED_PENNY = {
            name = "양면 동전",
            description = "확률은 100%!",
            eid = {
                "획득 후 다음 액티브가 아닌 아이템을 하나 더 획득합니다.",
                "#피격 없이 층을 클리어하면 해당 아이템을 하나 더 획득합니다.",
            },
        },
        INF_D6 = {
            name = "무한 주사위",
            description = "마음대로 골라먹는 재미!",
            eid = {
                "편의성 아이템",
            },
        },
        SEVERED_OATH = {
            name = "절연",
            description = "이어진 운명을 끊다",
            eid = {
                "소지 중 게이지가 가득 차 있으면 새로 나타나는 아이템 받침대에 순환 선택지를 1개 추가합니다. 이미 본 아이템은 바뀌지 않습니다.",
                "#기존 순환 선택지에 중첩됩니다. 절연 자체가 황금 강화되어 있으면 2개 추가합니다.",
                "#{c:DEATH_CERTIFICATE} 사망 증명서 공간의 아이템에는 적용되지 않습니다.",
                "#사용 시 방 안의 순환 아이템을 독립된 아이템으로 분리합니다.",
                "#{{Warning}} REPENTOGON이 필요합니다!",
            },
        },
        CEIL = {
            name = "올림",
            description = "모자라면 채운다!",
            eid = {
                "{{Speed}}이동속도, {{Tears}}연사, {{Damage}}공격력, {{Range}}사거리, {{Shotspeed}}탄속, {{Luck}}행운을 올림합니다.",
                "#소수점 둘째 자리 기준으로 0.01이라도 넘으면 올라갑니다.",
            },
        },
        ROUND = {
            name = "반올림",
            description = "반만 넘으면 된다",
            eid = {
                "{{Speed}}이동속도, {{Tears}}연사, {{Damage}}공격력, {{Range}}사거리, {{Shotspeed}}탄속, {{Luck}}행운을 반올림합니다.",
                "#소수점 둘째 자리 기준으로 0.50부터 올라갑니다.",
                "#{{Luck}}행운을 제외한 스탯은 0이 되지 않고 최소 1이 됩니다.",
            },
            synergies = {
                ceil = "올림이 먼저 적용되므로 반올림은 효과가 없습니다.",
            },
        },
        FLOOR = {
            name = "내림",
            description = "바닥은 있다",
            eid = {
                "{{Speed}}이동속도, {{Tears}}연사, {{Damage}}공격력, {{Range}}사거리, {{Shotspeed}}탄속, {{Luck}}행운을 내림합니다.",
                "#단, 캐릭터의 기본 스탯보다 낮아지지 않습니다.",
                "#모드 캐릭터는 {{Player0}}아이작의 기본 스탯을 기준으로 합니다.",
            },
            synergies = {
                ceil = "올림이 먼저 적용되고, 기본 스탯 보장만 추가로 적용됩니다.",
                round = "반올림이 먼저 적용되고, 기본 스탯 보장만 추가로 적용됩니다.",
            },
        },

        REAL_EYES = {
            name = "진실된 눈",
            description = "Real eyes realize real lies",
            eid = { "소라고둥의 답변을 미리 볼 수 있습니다." },
        },

        AR_GLASSES = {
            name = "AR 안경", description = "안에 사람들이 있잖아!",
            eid = {
                "사용 시 다음 소라고둥의 대답을 긍정·중립·부정 중에서 고릅니다",
                "#공격 키로 고르고 액티브 사용 키(Space)를 다시 눌러 확정합니다",
                "#방을 옮기거나 게임을 껐다 켜도 다음 소라고둥 사용 때까지 예약이 유지됩니다",
            },
        },
        HEMISPATIAL_NEGLECT = {
            name = "편측 무시", description = "              게 보이는 거지?",
            eid = { "{{Damage}} 공격력 ×2.", "#오른쪽 눈에서 눈물이 나오지 않습니다." },
        },
        CONCH_PEARL = {
            name = "소라 진주", description = "축복받은 운명",
            eid = {
                "{{Quality0}}/{{Quality1}}등급 아이템이 등장하지 않습니다.",
                "#{{Quality2}}등급 아이템이 10% 확률로 Conch's Blessing 아이템으로 바뀝니다.",
                "#소지 갯수만큼 10%씩 증가합니다.",
                "#내가 가지고 있는 아이템중 중첩이 되지 않는 아이템으로는 바뀌지 않습니다.",
            },
        },
        KIDS_MENU = {
            name = "패밀리 세트", description = "한 명 더 주세요!",
            eid = {
                "모든 아이템에 패밀리어 회전 배열을 추가하고 1초마다 전환되며 두 아이템 중 하나를 선택할 수 있습니다.",
                "#{{Warning}} REPENTOGON이 필요합니다!",
            },
        },
        JANGSEUNG = {
            name = "장승",
            description = "천하대장군 지하여장군",
            eid = {
                "특수방 문 양옆에 장승이 서고, 사이에 그 방의 표식을 단 금줄이 걸립니다",
                "#{c:RED_KEY} 빨간 열쇠로 가는 길에는 빨간 금줄이 걸립니다",
                "#장승 앞 2칸 안에서는 무적이고, 보스가 아닌 적은 겁먹고 달아납니다",
                "#{{Warning}} REPENTOGON 권장",
            },
            synergies = {
                trinket_door_stop = "방에 들어올 때마다 들어온 문 양옆에도 장승이 섭니다",
            },
        },
        CONCH_CERTIFICATE = {
            name = "소라 증명서",
            description = "소라고둥이 보증합니다",
            eid = {
                "사용 시 {c:DEATH_CERTIFICATE} 사망 증명서 공간으로 이동합니다.",
                "#첫 받침대부터 이 모드의 아이템과 장신구가 순서대로 놓이고, 남은 받침대는 사라집니다.",
                "#아이템을 하나 고르면 원래 방으로 돌아옵니다.",
                "#여러 번 쓸 수 있으며, 같은 층에서는 가져간 아이템이 다시 나오지 않습니다.",
                "#{{Warning}} REPENTOGON이 필요합니다!",
            },
        },

        JEON_WOOCHI = {
            name = "전우치",
            description = "도사는 무엇이냐?",
            eid = {
                "현재 완성하지 못한 세트중 가장 진행도가 높은 세트를 무작위로 하나 선택합니다",
                "#전우치가 도술로 선택된 세트를 완성시킬 수 있을 만큼 아이템을 소환합니다.",
                "#{{Warning}} REPENTOGON이 필요합니다!",
            },
        },
        LANDMINE = {
            name = "지뢰",
            description = "움직이지 마!",
            eid = {
                "{{Range}} 고정 사거리 +40, {{Damage}} 공격력 x0.33, {{Tears}} 연사 x0.8, {{Shotspeed}} 탄속 -0.2",
                "#공격이 눈물로 고정되고, 눈물마다 지뢰를 2번 뿌립니다({{Luck}} 행운 5마다 +1번)",
                "#중첩할 때마다 한 번에 뿌리는 지뢰가 1개씩 늘어납니다",
                "#{{Tears}} 지뢰를 뿌리기 시작하면 5 / 연사 초 뒤 다시 가득 채워집니다",
                "#지뢰 피해는 내 공격력과 같습니다",
                "#지뢰의 10%는 녹슨 지뢰로 2배의 피해와 나에게 데미지를 줍니다",
                "#{{Warning}} REPENTOGON 권장",
            },
            synergies = {
                bomber_boy = "%LANDMINE_SYNERGY% 확률로 지뢰 폭발이 십자로 퍼집니다",
                hot_bombs = "%LANDMINE_SYNERGY% 확률로 지뢰가 적을 불태웁니다",
                bobs_curse = "%LANDMINE_SYNERGY% 확률로 지뢰가 적을 중독시킵니다",
                sad_bombs = "%LANDMINE_SYNERGY% 확률로 지뢰가 터지면 눈물이 사방으로 퍼집니다",
                scatter_bombs = "%LANDMINE_SYNERGY% 확률로 지뢰가 작은 폭탄으로 흩어집니다",
                brimstone_bombs = "%LANDMINE_SYNERGY% 확률로 지뢰가 터지면 폭발 범위만큼 짧은 혈사포가 십자로 나갑니다",
                ghost_bombs = "%LANDMINE_SYNERGY% 확률로 지뢰에서 유령이 나와 적에게 날아가 터지며, 지뢰 피해의 절반을 줍니다",
                sticky_bombs = "%LANDMINE_SYNERGY% 확률로 지뢰가 적을 끈적이게 합니다",
                butt_bombs = "%LANDMINE_SYNERGY% 확률로 지뢰가 적을 혼란에 빠뜨립니다",
                nancy_bombs = "지뢰마다 모든 폭탄 시너지가 100% 발동하고, 무작위 폭탄 효과가 하나 더 붙습니다",
                bobby_bomb = "지뢰가 적에게 기어갑니다",
            },
        },
        UNDERDOG = {
            name = "언더독",
            description = "언더독의 반란!",
            eid = {
                "아이템마다 등급별 능력치를 얻습니다",
                "#{{Quality0}} 등장 확률 x5 / {{Damage}} 공격력 +1.5",
                "#{{Quality1}} 등장 확률 x4 / {{Tears}} 연사 +0.4",
                "#{{Quality2}} 등장 확률 x3 / {{Range}} 사거리 +0.5",
                "#{{Quality3}} 등장 확률 x2 / {{Luck}} 행운 -0.5",
                "#{{Quality4}} 등장 확률 x1 / {{Speed}} 이동 속도 -0.1",
                "#중첩 시 배수는 곱하고 능력치는 더합니다",
            },
        },
        JOBS_BLESSING = {
            name = "욥의 축복",
            -- user-designated flavor (2026-11-18): Job 42:10 in 개역개정, verbatim
            description = "이전 모든 소유보다 갑절을 주신지라",
            eid = {
                "패시브 아이템, 픽업, 장신구 흡수, 회복량이 욥의 축복 개수만큼 배가 됩니다",
                "#{{Pill}} 소지한 알약이 말약으로 바뀝니다",
                "#{{Warning}} 피격 이후 4프레임마다 1/10000 확률로 {c:R_KEY} R 키가 발동하고 사라집니다",
                "#{{Warning}} REPENTOGON이 필요합니다!",
            },
        },
        AGING_CURVE = {
            name = "에이징 커브",
            description = "전성기는 짧다",
            eid = {
                "{{Damage}} 공격력 +10 {{Tears}} 연사 +5 {{Speed}} 이동속도 +1.0 {{Range}} 사거리 +5 {{Shotspeed}} 탄속 +1.0",
                "#방 클리어시마다 공격력 -0.2 연사 -0.1 이동속도 -0.02 사거리 -0.1 탄속 -0.02",
                "#{{Luck}} 30번째 방 이후로 방을 클리어할 때마다 행운이 0.1 씩 오릅니다",
            },
        },

        CEREAL = {
            name = "시리얼",
            description = "우유 먼저? 시리얼 먼저?",
            eid = {
                "분해할 아이템 근처에서 사용시 아이템 번호대로 숫자 시리얼이 떨어집니다",
                "#숫자 시리얼 조합에는 {c:BREAKFAST} 아침밥이 0~2등급 아이템은 1개, 3~4등급 아이템은 2개 필요합니다",
                "#지금 있는 방의 아이템 풀에 있는 아이템만 만들 수 있습니다(일반 방은 보물방 풀)",
                "#아이템이 50% 확률로 {c:BREAKFAST} 아침밥으로 변경되며 소지 개수만큼 확률이 절반으로 감소됩니다",
                "#{{Warning}} REPENTOGON이 필요합니다!",
            },
            synergies = {
                breakfast = "사용시 랜덤 숫자 시리얼 3개가 떨어집니다",
            },
        },

        RAINMAKERS_ROSE = {
            name = "레인메이커의 장미",
            description = "먼저 비를 내린 레인메이커에게",
            eid = {
                "{{Shotspeed}} 탄속 + 0.2",
                "#{{Tears}} 5 / 연사 초마다 하늘에서 랜덤하게 유도 눈물이 떨어집니다",
                "#피격시 하늘에서 유도 눈물 25개가 한꺼번에 쏟아집니다",
                "#여러개 소지시 평소에 떨어지는 눈물이 늘어납니다",
            },
            synergies = {
                dragon = "하늘에서 떨어지는 눈물이 2배로 늘어납니다",
                brimstone = "빗방울이 떨어진 자리에 붉은 용오름이 솟습니다",
                technology = "비가 하늘에서 내리꽂는 레이저가 됩니다",
                tech_x = "빗방울이 떨어진 자리에 레이저 고리가 생깁니다",
                dr_fetus = "비 대신 폭탄이 떨어져 폭발합니다",
                epic_fetus = "비 대신 미사일이 떨어져 크게 폭발합니다",
                moms_knife = "비가 관통하는 칼날이 됩니다",
                spirit_sword = "비가 검기가 됩니다",
                c_section = "비가 태아가 됩니다",
            },
        },

        GIVEAWAY = {
            name = "무료 배포",
            description = "일단 받아두자",
            eid = {
                "25% 확률로 거래 품목이 무료 배포 됩니다",
                "#방을 나가면 무료 배포가 사라집니다",
            },
        },
        INFANT_REGRESSION = {
            name = "유아 퇴행",
            description = "응애!",
            eid = {
                "방을 클리어할수록 아이작이 아기로 돌아가며 몸이 작아집니다",
                "#어린이(획득 시): {{Tears}} 연사 x1.25, {{Damage}} 공격력 x0.9",
                "#유아(25번째 방부터): {{Tears}} 연사 x1.6, {{Damage}} 공격력 x0.75",
                "#갓난아기(50번째 방부터): {{Tears}} 연사 x2, {{Damage}} 공격력 x0.6",
            },
            synergies = {
                aging_curve = "방을 클리어할 때마다 감소치가 감소 대신 증가합니다",
            },
        },
        PATCH_NOTES = {
            name = "패치노트",
            description = "자세한 내용은 공지사항을 확인해 주세요",
            eid = {
                "층마다 패치노트가 나와 능력치 2개가 무작위로 x1.2 또는 x0.8 되며 누적됩니다",
                "#20% 확률로 특별 패치가 대신 나옵니다",
                "#{{ArrowUp}} 핫픽스(4%) : 최근 하향 취소",
                "#{{ArrowUpDown}} 대규모 업데이트(4%) : 능력치 4개를 상/하향",
                "#{{ConchPatchRollback}} 롤백(3%) : 직전 패치 되돌리기",
                "#{{Warning}} 긴급 점검(3%) : 패치 없음(동전, 폭탄, 열쇠 5개씩)",
                "#{{ArrowDown}} 의도된 사항(2%) : 하향 한번 더",
                "#{{ConchPatchBalance}} 밸런스 조정(2%) : 가장 높은건 하향, 가장 낮은건 상향",
                "#{{ConchPatchSeasonReset}} 시즌 초기화(0.5%) : 패치 전부 삭제",
                "#{{ConchPatchBugFix}} 버그 수정(1.5%) : 저주 없애기",
            },
        },
        PLUNDER = {
            name = "약탈",
            description = "거대한 차 도둑!",
            eid = {
                "돈이 모자란 물건을 집으면 가진 동전을 모두 내고 특수 그리드와 싸웁니다",
                "#특수 그리드 체력은 모자란 동전 x 내 DPS x 아이템 퀄리티(최소 1)입니다",
                "#거래 후 남는 체력이 가격보다 적으면 체력을 내지 않고 특수 폴른과 싸웁니다(마리당 체력은 내 DPS의 33배)",
                "#{{Heart}} 빨간 하트 1칸은 {{SoulHeart}} 소울 하트 3칸으로 계산합니다",
                "#50% 확률로 특수 폴른 대신 특수 사탄이 나옵니다",
                "#{{Warning}} REPENTOGON 권장",
            },
        },

        WAVE = {
            name = "파동",
            description = "울려 퍼져라",
            eid = {
                "공격이 사거리까지 부채꼴로 퍼지는 음파로 바뀝니다",
                "#{{Damage}} 공격력 x0.4, {{Tears}} 연사 x2, {{Range}} 사거리 x2",
                "#{{Damage}} 공격력이 높을수록 부채꼴이 넓어집니다(최대 70°)",
                "#음파는 닿는 모든 적을 관통하며 한 번씩 피해를 줍니다",
                "#가까울수록 강하고 사거리 끝에서 피해가 0이 됩니다",
                "#REPENTOGON 사용 시 눈물의 충돌 효과도 적용됩니다",
            },
            synergies = {
                brimstone = "파동이 적을 연속해서 때립니다",
                technology = "거리에 따른 파동 피해 감소가 사라집니다. 혈사와 함께라면 피해가 1.5배가 됩니다",
                tech_x = "링이 이동하는 파동으로 바뀌고 적을 연속으로 때립니다",
                technology_zero = "파동 사이에 전기장이 생깁니다",
                ludovico_technique = "눈물 공이 파동을 냅니다",
                monstros_lung = "눈물마다 파동이 나갑니다",
                spoon_bender = "파동이 회절합니다",
                tiny_planet = "파동이 원형으로 퍼집니다",
                tractor_beam = "파동이 한 줄로 모입니다",
                rubber_cement = "파동이 벽에 튕깁니다",
                continuum = "반대편 벽에서 돌아온 파동은 같은 적을 다시 때릴 수 있습니다",
                my_reflection = "파동이 되돌아옵니다",
                lost_contact = "파동이 적 탄환을 지웁니다",
            },
        },
        MJOLNIR = {
            name = "묠니르",
            description = "망치의 신?!",
            eid = {
                "망치 100% 피해, 휘두름·회전·전기장 적중 시 20%(럭당 +4%)로 3배 낙뢰",
                "#{{Tears}} 연사 ×0.5, 전기·낙뢰는 방어력 무시",
                "#{{Room}} {{ColorYellow}}물이 찬 방에서 낙뢰마다 모든 적에게 낙뢰 피해의 10% 추가{{CR}}",
                "#차징해 던져 박고 재입력 회수(픽업도 끌고 옴). 비행 중 맞힌 적은 착지·회수 때 확정 낙뢰",
                "#박힘: 매초 50% 피해·0.5초 마비",
                "#회수 완료: 100% 피해 충격파·넉백",
                "%THOR_ISP%",
                "#{{Warning}} REPENTOGON이 필요합니다!",
            },
            synergies = {
                c_section = "태아가 대신 망치를 휘두르고, 먼 적에게는 던졌다 회수함",
                wave = "휘두르면 부채꼴, 회전하면 나선형, 박히면 매초 원형 파동. 나선·원형은 50% 피해, 원형은 0.5초 정지. 파동 적중 시 확률 낙뢰. {c:BRIMSTONE} 혈사면 혈사 파동",
                epic_fetus = "곡사로 던져 떨어진 곳에서 폭발 후 박힘",
                flat_stone = "던진 망치가 튈 때마다 번개, 끝에 박힘",
                ludovico_technique = "토르 세트 완성 시 조종하는 눈물이 근처 적에게 방전",
                incubus = "인큐버스도 망치를 휘두르고 던짐 (75% 피해, 번개 포함)",
                twisted_pair = "쌍둥이도 망치를 휘두르고 던짐 (37.5% 피해, 번개 포함)",
                inner_eye = "발사 수만큼 망치를 돌리고 던짐",
                mutant_spider = "발사 수만큼 망치를 돌리고 던짐",
                ["20_20"] = "발사 수만큼 망치를 돌리고 던짐",
                the_wiz = "발사 수만큼 망치를 돌리고 던짐",
                monstros_lung = {
                    "차징하면 망치 14개를 산탄처럼 던짐",
                    "#{c:EPIC_FETUS} Epic Fetus면 망치 3~4개가 곡사로 떨어져 각자 폭발 후 박힘",
                },
                technology = "휘두르면 레이저 고리, 망치와 레이저 연결. {c:BRIMSTONE} 혈사면 혈사 연결",
                tech_x = "회전 중 고리 반경 40→80. 던질 때 크기로 박힘·회수까지 유지. {c:BRIMSTONE} 회전부터 회수까지 혈사 고리",
                technology_2 = "휘두를 때 작은 레이저",
                ipecac = "망치에 맞으면 폭발, 바위·비밀방 입구 파괴",
                terra = "망치로 바위·비밀방 입구 파괴",
                sulfuric_acid = "산성 발동 시 망치로 바위·비밀방 입구 파괴",
                jacobs_ladder = "휘둘러 맞히면 사거리 내의 새 적에게 계속 연쇄 (적마다 50% 피해, 0.5초 마비, 확률로 낙뢰)",
                continuum = "던진 망치가 벽을 통과해 반대편에서 남은 사거리만큼 날아간 뒤 박힘",
                lost_contact = "전기장이 적에게 피해를 줄 때마다 범위 안의 적 탄환 제거",
                strange_attractor = "전기장 밖 1칸까지 적을 가장 가까운 망치로 끌어당김",
                lump_of_coal = "망치를 던진 거리 1칸당 전기장 피해 +0.6 (낙뢰 제외)",
                haemolacria = "휘두르면 피눈물이 터짐",
                moms_knife = "휘두르면 두 번 타격",
            },
        },
        MEGINGJORD = {
            name = "메긴교르드",
            description = "힘의 띠를 두르다",
            eid = {
                "{{Damage}} 데미지 ×1.5",
                "#상자를 부숴 열어 재화를 소모하지 않습니다",
                "%THOR_ISP%",
                "#{{Warning}} REPENTOGON이 필요합니다!",
            },
            synergies = {
                mjolnir = "망치에 맞은 상자도 부숴 열어 재화를 소모하지 않습니다",
            },
        },
        JARNGREIPR = {
            name = "야른그레이프르",
            description = "잡아서, 되던져라",
            eid = {
                "{{Tears}} 연사 +0.7",
                "#내 공격에 닿은 적 탄환을 쏜 적에게 2배 피해로 되받아침",
                "%THOR_ISP%",
            },
            synergies = {
                mjolnir = "{{Tears}} 연사 ×0.5가 사라지고, 되받아친 탄환이 맞힌 적에게 번개",
                megingjord = "닿은 적을 붙잡아 멀리 던져 피해를 막음: 그 적과 부딪힌 적에게 내 데미지 5배 (보스는 밀쳐냄, 60초마다)",
            },
        },

        -- Familiars
        TIME_MONEY = {
            name = "시간 = 돈",
            description = "시간은 돈이다",
            eid = {
                "동전 5개를 드랍합니다.",
                "#60초마다 현재 소지중인 동전의 5% 개수만큼 동전을 드랍합니다. (최소 1개)",
                "#이 패밀리어가 드랍하는 동전은 5% 확률로 5원, 2% 확률로 황금 동전, 2% 확률로 행운 동전, 1% 확률로 10원으로 대체됩니다.",
                "#행운에 따라 위 확률이 (1+0.1×운{{Luck}})배로 4배까지 증가합니다.",
                "#피격시 드랍되는 동전의 갯수가 1개 감소합니다.",
            },
            synergies = {
                bffs = "동전 드랍 비율이 10%로 증가합니다.",
            },
        },
        AZURE_DRAGON = {
            name = "청룡",
            description = "동방의 수호신",
            eid = {
                "긴 용이 캐릭터 주변을 맴돌다 가까운 적에게 달려듭니다",
                "#용의 몸에 닿은 적은 매 틱마다 내 데미지의 5% 피해를 입습니다",
                "#용의 머리가 꿰뚫은 적에게 내 데미지의 55% 번개가 떨어집니다 (같은 적은 {{Tears}} 5 / 연사 초에 한 번)",
                "#번개는 방어력을 무시하고 보스에게 5배 피해를 줍니다 (내 데미지의 2.75배)",
                "#{{Room}} {{ColorYellow}}물이 찬 방에서는 번개가 칠 때마다 모든 적에게 번개 데미지의 10%를 추가로 줍니다.{{CR}}",
                "#{{Range}} 사거리에 비례해 몸이 길어집니다",
                "#{{Shotspeed}} 탄속에 비례해 빨라집니다 (최소 절반)",
            },
        },

        HERMIT_CRAB = {
            name = "소라게",
            description = "제가 들어 드릴게요",
            eid = {
                "소라게가 방을 돌아다니다가, 내가 내려놓은 장신구를 들어줍니다",
                "#장신구가 플레이어 근처 2블럭 내에 있으면 줍지 않습니다",
                "#소라게가 든 장신구의 효과를 받습니다",
                "#손이 가득 차면 가장 먼저 든 장신구를 내려놓고 새 장신구를 듭니다",
                "#{{Warning}} REPENTOGON이 필요합니다!",
            },
            synergies = {
                bffs = "장신구를 2개까지 듭니다",
                kronos = "흡수되면 들고 있던 장신구가 영구히 흡수되고, 들 수 있던 만큼 다음 장신구를 얻자마자 흡수합니다",
            },
        },
        SEONNYEO = {
            name = "선녀",
            description = "다시보니 선녀같다",
            eid = {
                "방을 떠다니는 선녀를 소환합니다",
                "#선녀의 빛 안에 있으면 {{Tears}}연사가 1.5배가 됩니다",
                "#빛 안의 적은 {{Tears}}연사에 비례한 피해를 받습니다",
            },
            synergies = {
                bffs = "오라 범위만 증가",
                kronos = "내 주변으로 오라가 고정됩니다.",
            },
        },

        -- Trinkets
        TIME_POWER = {
            name = "시간 = 힘",
            description = "시간은 힘이다",
            eid = {
                "소지 중 초당 {{Damage}}공격력이 0.006 증가합니다.",
                "#적에게 피격 시 60초 동안 증가가 중지됩니다.",
            },
        },
        TIME_TEAR = {
            name = "시간 = 연사",
            description = "시간은 연사다",
            eid = {
                "소지 중 초당 {{Tears}}고정연사가 0.0066 증가합니다.",
                "#적에게 피격 시 60초 동안 증가가 중지됩니다.",
            },
        },
        TIME_LUCK = {
            name = "시간 = 행운",
            description = "시간은 행운이다",
            eid = {
                "소지 중 초당 {{Luck}}운이 0.01 증가합니다.",
                "#적에게 피격 시 60초 동안 증가가 중지됩니다.",
            },
        },
        F_MINUS = {
            name = "F -",
            description = "정답만 피하는 것도 행운이야",
            eid = {
                "행운이 5 증가합니다.",
                "#피격 당하지 않은 채로 다음 층으로 이동 시, {own:C_MINUS} C -로 진화합니다.",
            },
        },
        C_MINUS = {
            name = "C -",
            description = "그럴 수 있어. 이런 날도 있는 거지 뭐.",
            eid = {
                "행운이 4 증가합니다.",
                "#{{Tears}} 고정연사가 2.0 증가합니다.",
                "#피격 당하지 않은 채로 다음 층으로 이동 시, {own:B_MINUS} B -로 진화합니다.",
            },
        },
        B_MINUS = {
            name = "B -",
            description = "시작이 반이다",
            eid = {
                "행운이 3 증가합니다.",
                "#{{Tears}} 고정 연사가 3.0 증가합니다.",
                "#{{Damage}} 공격력이 3.0 증가합니다.",
                "#피격 당하지 않은 채로 다음 층으로 이동 시, {own:A_MINUS} A -로 진화합니다.",
            },
        },
        A_MINUS = {
            name = "A -",
            description = "좋은 시도였어. 아이작",
            eid = {
                "행운이 2 증가합니다.",
                "#{{Tears}} 고정연사가 4.0 증가합니다.",
                "#{{Damage}} 공격력이 4.0 증가합니다.",
                "#4배수가 공격력, 행운, 연사에 나눠서 적용됩니다. (중첩X)",
                "#0.8배이상으로 나눠서 적용됩니다.",
                "#피격 시 {own:B_MINUS} B -로 강등됩니다.",
            },
        },
        ATROPOS = {
            name = "아트로포스",
            description = "끊어진 운명",
            eid = {
                "모든 선택지 아이템을 획득할 수 있게 합니다.",
                "#{{Warning}} REPENTOGON 권장",
            },
            synergies = {
                death_certificate = {
                    "사망 증명서 공간의 첫 방 왼쪽에 원래 방으로 돌아가는 문이 열립니다.",
                    "#아이템 하나를 획득하면 해당 방에 남은 아이템이 모두 사라지지만, 자동으로 원래 방으로 돌아가지는 않습니다.",
                },
            },
        },
        WRONG_ANSWER_NOTE = {
            name = "오답노트",
            description = "같은 실수는 두번다신 하지 않아!",
            eid = {
                "피격당할 때마다 공격한 적의 종류를 기록하고, 그 종류의 적에게 주는 피해가 50% 증가합니다 (누적)",
                "#피격 없이 다음 층으로 이동 시 모든 적에게 주는 피해가 25% 증가합니다 (누적)",
                "#{{Warning}} REPENTOGON이 필요합니다!",
            },
            -- numbers in order: golden, Mom's Box, both
            specials = { normal = { 100, 50 }, moms_box = { 100, 50 }, both = { 150, 75 } },
        },
        CONCH_DEBRIS = {
            name = "소라 잔해",
            description = "다시 물어보세요",
            -- user-designated copy (2026-11-15), kept verbatim apart from the ticket's icon
            eid = {
                "소라고둥 진화 실패시 나오는 부산물",
                "#획득 즉시 흡수되며 3개를 모으면 {pocket:CONCH_TICKET} 소라 예약권 1개로 치환됩니다",
                "#{{Warning}} REPENTOGON이 필요합니다!",
            },
        },
        ANGELS_CROWN = {
            name = "천사의 왕관",
            description = "천상의 거래",
            eid = {
                "보물방 아이템이 {{AngelRoom}}천사방 아이템으로 바뀌고, {{Coin}}동전으로 사는 상점 거래가 됩니다.",
                "#{{Warning}} REPENTOGON 권장",
            },
            specials = {
                append = {
                    "25% 확률로 축복받은 보물방이 되어 {{AngelRoom}}천사방 아이템 1개와 {{EternalHeart}}영원한 하트가 추가됩니다.",
                    "25% 확률로 축복받은 보물방이 되어 {{AngelRoom}}천사방 아이템 1개와 {{EternalHeart}}영원한 하트가 추가됩니다.",
                    "33% 확률로 축복받은 보물방이 되어 {{AngelRoom}}천사방 아이템 1개와 {{EternalHeart}}영원한 하트가 추가됩니다.",
                },
            },
        },
    },
    -- Pocket items (cards and runes), keyed like ConchBlessing.PocketData.
    pockets = {
        THURISAZ = {
            name = "투리사즈",
            description = "포식",
            eid = {
                "랜덤 펫 한 마리를 흡수합니다.",
                "#흡수한 펫마다 {{Damage}} 공격력 +2와 그 펫의 고유 능력을 영구히 얻습니다 (크로노스가 없어도 유지)",
                "#{{Warning}} REPENTOGON 권장",
            },
            synergies = {
                not_absorbed = "투리사즈에 흡수되지 않습니다.",
            },
        },
        CONCH_TICKET = {
            name = "소라 예약권",
            description = "예약됨",
            eid = {
                "사용 시 다음 소라고둥의 대답을 긍정·중립·부정 중에서 고릅니다",
                "#공격 키로 고르고 카드 사용 키(Q)를 다시 눌러 확정합니다",
                "#방을 옮기거나 게임을 껐다 켜도 다음 소라고둥 사용 때까지 예약이 유지됩니다",
                "#여러 장을 쓰면 고른 순서대로 예약됩니다",
            },
        },
        URUZ = {
            name = "우루즈",
            description = "힘",
            eid = {
                "15초 동안 적을 처치할 때마다 {{Damage}} 공격력이 영구히 +0.05 증가합니다. 재사용 시 지속 시간 초기화",
            },
        },
        GEBO = {
            name = "게보",
            description = "맞교환",
            eid = {
                "가장 가까운 아이템의 번호 자리를 재배치하여 아이템을 바꿉니다",
                "#{{Warning}} REPENTOGON 권장",
            },
        },
    },
    ui = {
        -- Mod Config Menu, in this language; the language setting and its
        -- help stay English (ui.mcm.language* in en.lua) so they can always be read.
        mcm = {
            version = "버전 : %s",
            tab_general = "일반",
            tab_spawn = "등장",
            tab_sound = "소리",
            sound_title = "--- 소리 설정 ---",
            sound_volume = "효과음: %s%%",
            sound_volume_info = {
                "모드의 모든 소리 크기입니다.",
                "기본값: 100%%",
            },
            rain_volume = "빗소리: %s%%",
            rain_volume_info = {
                "진의 빗소리 크기입니다.",
                "기본값: 100%%",
            },
            options_title = "--- 소라고둥의 축복 설정 ---",
            april_fools = "만우절 3D: %s",
            april_fools_auto = "자동 (4월 1일)",
            april_fools_on = "항상 켜기",
            april_fools_off = "끄기",
            april_fools_info = {
                "아이템과 몬스터를 3D로 보여줍니다.",
                "자동: 4월 1일에만 켜짐",
                "효과는 그대로, REPENTOGON 필요",
            },
            spawn_title = "--- 등장 설정 ---",
            on = "켜짐",
            off = "꺼짐",
            debug_mode = "디버그 모드: %s",
            debug_mode_info = {
                "디버그 출력을 로그에 남깁니다.",
                "켜짐: 진단 표시",
                "꺼짐: 진단 숨김 (기본값)",
            },
            preview_range = "진화 미리보기 거리: %s (%s칸)",
            preview_range_info = {
                "소라고둥 결과가 보이는 거리입니다.",
                "기본값: 128 (3.2칸)",
            },
            reset = "기본값으로 초기화",
            reset_info = {
                "모든 설정을 기본값으로 돌립니다.",
                "바로 적용됩니다.",
            },
            spawn_collectibles = "아이템: %s",
            spawn_collectibles_info = {
                "모드 아이템이 자연 등장합니다.",
                "기본값: 꺼짐",
            },
            spawn_trinkets = "장신구: %s",
            spawn_trinkets_info = {
                "모드 장신구가 자연 등장합니다.",
                "기본값: 꺼짐",
            },
        },
        -- The mod's name EID shows beside our items.
        eid = {
            dragon_water = "비가 내려 방이 어두워지고 방에 물이 찹니다.",
            dragon_rain = "비가 내려 방이 어두워집니다.",
            mod_name = "소라고둥의 축복",
        },
        real_eyes = {
            prediction = "예측: %s",
            numbered = "예측 #%s: %s",
        },
        conch_ticket = {
            hint = "< > 고르기   %s 확정", confirm_card = "Q", confirm_glasses = "Space",
            waiting = "x%s", reserved = "예약: %s", separator = ", ",
        },
        cereal = {
            hint_choose = " 고르기", hint_add = " 넣기", hint_remove = " 빼기",
            hint_confirm = "%s 확정", hint_close = "%s 닫기",
            key_item = "Space", key_card = "Q", key_drop = "Ctrl/Esc",
            result = "%s  %s (%s등급, 우유 %s)",
            nocraft = "%s  %s (만들 수 없음)",
            notroom = "%s  %s (%s에서 생성 가능)",
            notroom_none = "%s  %s (생성 가능한 방 없음)",
            none = "%s  없는 번호",
            active = "플레이어 근처에 소환",
            no_milk = "우유가 %s개 필요해요",
            cancel_none = "%s번은 없는 번호라 취소됐어요",
            cancel_nocraft = "%s번은 만들 수 없는 아이템이라 취소됐어요",
            not_room = "%s에서 생성할 수 있어요",
            not_room_none = "생성할 수 있는 방이 없어요",
            rooms = {
                join = ", ",
                treasure = "보물방·일반 방", shop = "상점", boss = "보스방", devil = "악마방",
                angel = "천사방", secret = "비밀방", library = "도서관", curse = "저주방",
                planetarium = "천체관", ultrasecret = "일급비밀방",
            },
            chance = "#{{ColorYellow}}현재 아침밥으로 변할 확률 : %s{{CR}}",
        },
        patch_notes = {
            title = "패치노트 v%s", up = "%s 상향", down = "%s 하향", join = ", ",
            stats = { Damage = "공격력", Tears = "연사", Range = "사거리", Speed = "이동 속도", ShotSpeed = "탄속", Luck = "행운" },
            kinds = {
                hotfix = "핫픽스: %s 하향 취소",
                big_update = "대규모 업데이트: %s",
                rollback = "롤백: 직전 패치 되돌리기",
                maintenance = "긴급 점검: 패치 없음 (동전, 폭탄, 열쇠 5개씩)",
                intended = "의도된 사항: %s 하향 한번 더",
                balance = "밸런스 조정: %s 하향, %s 상향",
                season_reset = "시즌 초기화: 패치 전부 삭제",
                bug_fix = "버그 수정: 저주 없애기",
            },
        },
        plunder = { greed = "{{Warning}} 약탈 : 특수 그리드 (체력 %s = 내 DPS(%s) x 퀄리티 %s x 모자란 동전 %s)", fallen = "{{Warning}} 약탈 : 특수 폴른 %s마리 (마리당 체력 %s = 내 DPS(%s) x %s)", satan = "{{Warning}} 약탈 : 특수 사탄 (체력 %s = 내 DPS(%s) x %s)" },
        gebo = {
            options = "#{{Card%s}} %s 중 하나로 바뀝니다",
            none = "#{{Card%s}} 바꿀 수 없습니다",
        },
        morph = {
            applied = "인게임 적용",
            pending = "보류 - 현재 기본 강화 연출",
            controls = "R 다시 재생 | 방향키 선택 | Backspace 종료",
        },
        percent = {
            standard = "%s%%",
            zero = "0%%",
            unit1 = "%s할",
            unit2 = "%s푼",
            unit3 = "%s리",
            unit4 = "%s모",
            separator = " ",
            negative = "-%s",
        },
        kronos = {
            transfer_damage = "데미지 +2",
            transfer_return = "패밀리어 반환",
            transfer_pretty_fly = "탄환 무시 확률 +%s",
        },
        conch_mode = {
            transform = "소라고둥 모드 %s시 {{item_name}}으로 변환",
            flags = {
                positive = "긍정",
                neutral = "중립",
                negative = "부정",
            },
        },
        injectable_steroids = {
            death_chance = "#{{ColorRed}}현재 즉사 확률: %s{{CR}}",
            floor_uses = " (이번 층 사용: %s회)",
        },
        sealed_demon_sword = {
            remaining_kills = "#{{ColorYellow}}남은 처치 수: %s{{CR}}",
        },
        jeon_woochi = {
            summon_count = "#{{ColorYellow}}아이템 소환 : %s개{{CR}}",
        },
        underdog = {
            q0 = "#{{Collectible%s}} 획득 시 {{Damage}} 공격력 %s",
            q1 = "#{{Collectible%s}} 획득 시 {{Tears}} 연사 %s",
            q2 = "#{{Collectible%s}} 획득 시 {{Range}} 사거리 %s",
            q3 = "#{{Collectible%s}} 획득 시 {{Luck}} 행운 %s",
            q4 = "#{{Collectible%s}} 획득 시 {{Speed}} 이동 속도 %s",
        },
        tyrfing = {
            accumulated_damage = "#{{Damage}} 누적 공격력: +%s",
        },
        thor = {
            set_name = "토르",
            set_flavor = "천둥의 신!!",
            set_effect = "날 수 있으며 {{Range}}사거리가 «1.5배»가 됩니다.#모든 공격의 «light:번개» 확률이 100%%가 되고, 번개는 {{Damage}}«내 데미지의 5배» 피해를 줍니다.#휘둘러 친 경우 전기가 옆 적에게 연쇄되고, 연쇄된 적마다 번개가 떨어집니다.#태아를 포함한 모든 눈물이 근처 적에게 초당 최대 5회 방전합니다.#번개를 칠 때마다 «light:번개 게이지»가 찹니다. 2초간 번개가 없으면 «blue:2초»에 걸쳐 비워집니다.#게이지가 가득 차면 «blue:5초»간 폭주합니다: 번개가 두 번씩 치고, 방 전체에 번개가 떨어지며, 죽지 않습니다.#폭주 중에도 번개를 치면 게이지가 다시 차지만, 갈수록 빨리 닳습니다.",
            isp_missing = "#{{Warning}} ISP 모드 설치 시 토르 세트 추가",
        },
        rabbit = {
            revive = "간은 뭍에 숨겨 두고 왔지!",
            offering = "용왕께 간을 바쳤다! 공격력 ×%s",
        },
        utility_belt = {
            pocket_full = "#{{ColorRed}}포켓 슬롯이 이미 사용 중 - 이동 불가{{CR}}",
            will_move = "#{{ColorGreen}}획득 시 이동: %s{{CR}}",
            no_active = "#{{ColorYellow}}현재 액티브 없음 - 다음 획득 액티브를 이동{{CR}}",
        },
        void_dagger = {
            proc_chance = "#{{ColorYellow}}현재 발동 확률: %s{{CR}}",
            proc_detail = " (기본: %s, {{Luck}}x%s)",
        },
    },
}
