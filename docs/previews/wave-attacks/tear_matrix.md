# 파동 호환표

2026-12-12 측정. 모든 행은 게임 안 측정 결과입니다. 측정하지 못한 것은 "미측정", 결론이 나지 않은 것은 "판정 보류"로 따로 표시했습니다.

## 2026-12-13 변경 (사용자 결정, 이후 표에서 바뀐 항목)

| 대상 | 지금 파동에서 | 확인 |
|---|---|---|
| Brimstone, Azazel | 붉고 굵은 파동, 띠가 닿아 있는 동안 진짜 혈사처럼 2업데이트마다 계속 타격 (첫 타만 눈물 효과, 같은 눈물은 같은 적을 두 번 못 때림) | `cb test wave weapons` |
| Technology | 전기 결의 얇은 파동, 거리 감쇠 없음 | `weapons` |
| Tech X | 무기 유지, 차지한 링 크기 그대로의 원형 파동 (Brimstone 붉은 띠, Technology 전기) | `weapons` |
| Monstro's Lung, Ludovico | 무기 유지 (눈물마다 부채꼴 / 구체가 원형 파동) | `tear_weapons` |
| Ludovico + Brimstone / Technology / Tech X | 레이저 고리 대신 눈물 공으로 고정, 공의 파동은 원래 무기 모양 | `tear_weapons` |
| HOMING (Spoon Bender) | 추적 대신 회절: 끝이 있는 벽 조각의 모서리만 돌아 그림자 쪽으로 퍼짐 (비스듬한 평평한 벽은 회절 없음) | `diffraction` |
| ORBIT (Tiny Planet) | 모든 방향 | `tear_shapes` |
| TRACTOR_BEAM | 일자로 응집, 거리 감소 없음, 실제 빔처럼 플레이어 이동·조준을 따라감 | `tear_shapes` |
| CONTINUUM | 반대쪽 벽에서 이어짐 | `tear_shapes` |
| BOOMERANG (My Reflection) | 되돌아와 모임, 돌아오는 시점부터 감쇠 | `tear_shapes` |
| SHIELDED (Lost Contact) | 적 탄 1발 막고 계속 | `tear_shapes` |
| LASER (Technology Zero) | 두 파동 사이 영역 전체가 전기장 (공격력 30%, 2업데이트마다: 진짜 테크 제로 레이저의 측정값) | `tear_shapes`, `zero_probe` |
| 똥, 격자 TNT, 격자 화로 | 파동이 지나간 칸마다 눈물 한 발만큼 깎임 (`Room:DamageGrid(칸, 1)`) | `props` |

## 세 갈래 기준

| 갈래 | 뜻 |
|---|---|
| ✅ 자동 적용 | 파동에 그 효과가 그대로 실림 |
| ➖ 시너지 없음 | 파동은 정상으로 때리지만, 그 효과는 사라지거나 파동에 의미가 없음 |
| ❌ 고장 | 파동 자체가 잘못 동작함 (대상을 못 맞힘, 효과가 중간에 끊김, 다른 아이템의 규칙을 무력화) |

## 측정 벤치 (모두 이름으로만 실행)

| 벤치 | 무엇을 쟀나 |
|---|---|
| `tear_flags`, `tear_flags_2`, `tear_flags_3`, `tear_variants`, `tear_variants_2`, `tear_variants_3` | 플래그·변형 하나마다 일반 눈물과 파동으로 대상 하나를 맞히기/죽이기 |
| `tear_sticking` | 달라붙는 눈물 세 가지를 수정한 뒤 다시 측정 |
| `tear_chain`, `tear_chain_2`, `tear_chain_3` | 대상 두 개를 일렬로 세우고, 첫 타격 뒤 운반 눈물이 살아남는지 측정 |
| `attack_weapons`, `attack_shots`, `attack_modes_fire`, `attack_placed`, `attack_rest`, `attack_others` | 공격 방식 아이템 52종. 아이템만 있을 때와 파동을 더했을 때를 4초씩 비교 |
| `characters` | 캐릭터 34명을 각자 새 런에서 같은 방식으로 비교 |

## 1. 눈물 플래그 (108개)

### ✅ 자동 적용 (34개)

| 플래그 | 아이템 | 파동에서 |
|---|---|---|
| SLOW | Spider Bite | 감속 |
| POISON | Common Cold, Scorpio | 독과 지속 피해 |
| FREEZE | Mom's Contacts | 빙결 |
| CHARM | Mom's Eyeshadow | 매혹 |
| CONFUSION | Iron Bar | 혼란 |
| FEAR | Mom's Perfume | 공포 |
| BURN | Fire Mind | 화상과 지속 피해 |
| GODS_FLESH | God's Flesh | 축소 |
| MIDAS | Midas' Touch | 황금 빙결, 처치 시 동전 |
| MAGNETIZE | Lodestone | 자성 |
| BAIT | Rotten Tomato | 미끼 |
| PERMANENT_CONFUSION | Glaucoma | 영구 혼란 |
| PUNCH | Knockout Drops | 밀침과 혼란 |
| ICE | Uranus | 얼음 |
| HORN | Little Horn | 손이 나와 처치 |
| LIGHT_FROM_HEAVEN | Holy Light | 빛기둥 |
| JACOBS | Jacob's Ladder | 번개 |
| LASER_SHOT | Trisagion | 레이저 |
| BONE | Compound Fracture | 뼈 조각 2개 |
| NEEDLE | Euthanasia | 대상 즉사와 바늘 10개 |
| RIFT | Ocular Rift | 균열 (파동 9타, 일반 5타) |
| EGG | Parasitoid | 장판과 거미 또는 파리 |
| ENEMY_TO_WISP | (위습) | 적을 위습으로 |
| REROLL_ENEMY | D10 위습 | 적 리롤 |
| TELEPORT | - | 적 순간이동 |
| COIN_DROP | Bumbo | 동전 |
| COIN_DROP_DEATH | Reverse Hanged Man | 처치 시 동전 |
| CARD_DROP_DEATH | - | 처치 시 카드 |
| RUNE_DROP_DEATH | - | 처치 시 룬 |
| EXTRA_GORE | Donkey Jawbone | 고어 증가 |
| GLOW | Godhead | 파동 중심을 따라 오라가 침 |
| MOM_STOMP_WISP | (위습) | 엄마 발 302.9 |
| SPLIT | The Parasite | 분열 (일반 2개, 파동 6개. 원인 미확인) |
| BOUNCE | Rubber Cement | 파동이 벽에서 반사됨 (2026-12-13 벽 규칙 이후, `cb test wave bounce`) |

### ❌ 고장 (2개)

| 플래그 | 아이템 | 문제 |
|---|---|---|
| EXPLOSIVE | Ipecac | 첫 타격에서 운반 눈물이 터져 사라짐. 두 번째 대상부터는 눈물 효과 없는 피해만 들어감 (대상 2개 측정, Ipecac 실물 측정 모두 확인) |
| ECOLI | E. Coli | 첫 대상을 똥으로 바꾼 뒤, 그 똥을 때리면서 운반 눈물이 사라짐. 이후 대상은 효과 없는 피해만 받음 |

### ➖ 시너지 없음 (66개)

| 이유 | 플래그 (아이템) |
|---|---|
| 죽을 때 생기는 효과 | QUAD_SPLIT (Cricket's Body), BURST_SPLIT (Haemolacria), MYSTERIOUS_LIQUID_CREEP (Mysterious Liquid) |
| 달라붙는 효과 | STICKY (Explosivo), BOOGER (Sinus Infection), SPORE (포자 눈물), FETUS (C Section) |
| 이동 방식 | HOMING (Spoon Bender), WIGGLE (Wiggle Worm), BOOMERANG (My Reflection), SPIRAL, BIG_SPIRAL (Ouroboros Worm), SQUARE (Hook Worm), TURN_HORIZONTAL (Brain Worm), FLAT, ORBIT (Tiny Planet), ORBIT_ADVANCED (Saturnus, Immaculate Heart), OCCULT (Eye of the Occult), CHAIN (Akeldama), LUDOVICO, TRACTOR_BEAM (Tractor Beam), WAIT (Anti-Gravity), BOUNCE_WALLS_ONLY, HYDRO_BOUNCE (Flat Stone), CONTINUUM (Continuum), TEAR_ACCELERATE, TEAR_DECELERATE |
| 파동은 원래 모두 관통함 | SPECTRAL (Ouija Board), PIERCING (Cupid's Arrow), NO_GRID_DAMAGE, PERSISTENT (Polyphemus), BELIAL (Eye of Belial: 관통 눈물 2배가 들어오지 않음) |
| 크기·거리 피해 (파동의 거리 감쇠가 대신함) | GROW (Lump of Coal), SHRINK (Proptosis), PULSE |
| 날아가는 동안의 효과 | ATTRACTOR (Strange Attractor), SHIELDED (Lost Contact), CREEP_TRAIL (Bob's Bladder), LASER (Technology Zero), POP (Pop!), ABSORB (Lachryphagy), ACID (Sulfuric Acid), ROCK (Terra), GISH (Gish 색칠) |
| 원래 눈물에는 의미 없음 | 폭탄 전용: SAD_BOMB, BUTT_BOMB, GLITTER_BOMB, SCATTER_BOMB, CROSS_BOMB, BLOOD_BOMB, BRIMSTONE_BOMB, GHOST_BOMB, GIGA_BOMB, GOLDEN_BOMB, FAST_BOMB, DETONATE (Remote Detonator) / 태아 전용: FETUS_SWORD, FETUS_BONE, FETUS_KNIFE, FETUS_TECH_X, FETUS_TECH, FETUS_BRIMSTONE, FETUS_BOMBER / 위습 전용: REROLL_ROCK_WISP / 표식용: DARK_MATTER, RAINBOW |

STICKY·BOOGER·SPORE는 처음 측정에서 파동 피해가 0이었습니다. 오늘 고쳐서 지금은 피해가 들어가고, 붙는 효과만 없습니다(`tear_sticking`).

### 판정 보류 (6개)

| 플래그 | 이유 |
|---|---|
| HP_DROP, BLACK_HP_DROP | 처치 시 확률 드롭이라 표본 하나로는 판정할 수 없음 |
| MULLIGAN (The Mulligan) | 맞힐 때 파리가 확률로 나옴. 일반 눈물에서도 나오지 않음 |
| GREED_COIN (Head of the Keeper) | 확률 동전. 일반·파동 모두 나오지 않음 |
| KNOCKBACK | 2026-12-13 `cb test wave knockback`: 파동이 표적을 바깥으로 38, Pisces와 함께 54 밀어냄 (일반 눈물 28 → 39) |
| BACKSTAB (Backstabber) | 대상 하나 측정에서는 차이가 없었고, 대상 둘 측정에서는 대상마다 2타. 측정끼리 결과가 다름 |

## 2. 눈물 변형 (50개)

변형은 대부분 겉모습과, 맞을 때 생기는 파편만 다릅니다. 파동의 운반 눈물은 보이지 않고 터지지도 않으므로 겉모습과 파편은 모두 사라집니다.

| 갈래 | 변형 (아이템) |
|---|---|
| ✅ 자동 적용 | CHAOS_CARD (Chaos Card): 즉사가 그대로 들어감 |
| ➖ 시너지 없음: 효과가 사라짐 | BOBS_HEAD (Bob's Rotten Head): 맞으면 폭발하던 것이 사라짐 |
| ➖ 시너지 없음: 외형·파편만 사라짐 | BLUE, BLOOD, TOOTH (Tough Love), METALLIC, FIRE_MIND (Fire Mind), DARK_MATTER (Dark Matter), MYSTERIOUS (Mysterious Liquid), SCHYTHE (Death's Touch), LOST_CONTACT (Lost Contact), CUPID_BLUE, CUPID_BLOOD (Cupid's Arrow), NAIL, NAIL_BLOOD, PUPULA, PUPULA_BLOOD (Pupula Duplex), GODS_FLESH, GODS_FLESH_BLOOD (God's Flesh), DIAMOND, EXPLOSIVO (Explosivo), COIN (Head of the Keeper), MULTIDIMENSIONAL (Multidimensional Baby), STONE, GLAUCOMA, GLAUCOMA_BLOOD (Glaucoma), BOOGER (Sinus Infection), EGG (Parasitoid), RAZOR, BONE (Compound Fracture), BLACK_TOOTH, NEEDLE (Euthanasia), BELIAL (Eye of Belial), EYE, EYE_BLOOD (Pop!), BALLOON, BALLOON_BRIMSTONE, BALLOON_BOMB (Haemolacria 계열, 궤적 파편이 오히려 4개 → 14개로 늘어남), HUNGRY (Lachryphagy), FIST (Knockout Drops), ICE (Uranus), ROCK (Terra), KEY, KEY_BLOOD (Sharp Key), FIRE, SWORD_BEAM (Spirit Sword), SPORE, TECH_SWORD_BEAM, FETUS (C Section) |
| 미측정 | ERASER (Eraser): 일반 눈물이 대상을 지운 뒤 그 종류가 방에 다시 나오지 않아 파동 쪽은 재지 못함 / GRIDENT: 바위 같은 격자 개체가 있어야 해서 제외 |
| ❌ 고장 | 없음 |

## 3. 그 밖의 공격 방식 (아이템 52종, 캐릭터 34명)

방식: 정면 140 거리에 고정한 대상 하나를 향해 4초 동안 오른쪽으로 쏘고, 아이템만 있을 때와 파동을 더했을 때를 비교했습니다.

### ✅ 자동 적용

| 공격 방식 | 측정 (아이템만 → 파동 추가) |
|---|---|
| Technology 2 | 레이저가 그대로 남고 눈물만 파동 (레이저 60타 → 60타) |
| Tech.5 | 무작위 레이저가 그대로 남음 (10발 → 9발) |
| Trisagion | 빛 레이저가 그대로 남음. 피해 61.2 → 86.5 |
| 20/20, Inner Eye, Mutant Spider, Loki's Horns, Mom's Eye, Eye Sore | 눈물 하나당 파동 하나, 방향도 눈물을 따름 (20/20은 파동 22개) |
| The Wiz | 눈물이 대각선이라 파동도 대각선. 정면 대상은 일반·파동 모두 0타 |
| Chocolate Milk, Cursed Eye, Soy Milk, Almond Milk, Neptunus, Kidney Stone, Marked | 발사 패턴 그대로 파동이 나감. 파동 피해는 발사 순간의 눈물 피해 (Soy Milk 파동 60개, Kidney Stone 51개) |
| Lead Pencil | 묶음 눈물도 각각 파동 |
| Tammy's Head, Isaac's Tears (액티브) | 사방으로 나가는 눈물이 각각 파동 |
| Bob's Rotten Head (액티브) | 던진 머리의 폭발과 독구름 유지. 머리는 발신 눈물로 1회 발신 |
| Ghost Pepper, Bird's Eye | 불꽃 그대로 |
| Evil Eye | 눈의 눈물도 파동 |
| Anti-Gravity | 떠 있는 눈물이 발신 눈물이 됨 (발신 68회, 피해 10.5 → 76.7) |
| Copernicus (Astro) | 적을 도는 고리 눈물 13개가 발신 눈물 (발신 34회) |
| Ptolemaeus (Astro) | 위성 11개가 발신 눈물 (발신 11회) |
| 레인메이커의 장미 | 빗방울 3개가 발신 눈물이 됨. 이번 측정에서는 범위 안에 대상이 없어 발신 0회 |
| 살아있는 눈 (Live Eye) | 파동 타격을 명중으로 셈 (피해 54.2 → 61.6) |
| Dead Eye | 파동 하나를 명중 한 번으로 셈 (눈물마다 +2/8, 초기화 없음) |
| Aquarius EX (Astro) | 적이 뿜는 눈물이 모두 파동이 되고, 뿜은 적도 전량으로 맞음 (대상 셋 161 → 666) |
| Heart Bloom, Godtech (Astro) | 꽃잎과 고리가 더 강해짐 |
| 진 | 번개 그대로 |
| Incubus / Lilith | 인큐버스의 눈물도 파동 (파동 22개) |
| T.Eve | 핏덩이의 눈물도 파동 (파동 18개) |
| Keeper, T.Keeper | 다중 발사가 각각 파동 |
| T.Lilith | 파동과 Gello 공격 모두 들어감 (49.0 → 61.9) |
| 일반 캐릭터 (Isaac, Magdalene, Cain, Judas, ???, Eve, Samson, Lazarus, Eden, The Lost, Apollyon, Bethany, Jacob & Esau와 그 Tainted 대부분) | 정상적으로 파동 |

### ➖ 시너지 없음

| 공격 방식 | 측정 | 고정을 풀면 (측정으로 본 예상) |
|---|---|---|
| Brimstone, Technology, Mom's Knife, Dr. Fetus, Epic Fetus, Tech X, Spirit Sword | 무기가 눈물로 고정되어 일반 파동이 나감 | 눈물이 없는 무기라 원래 무기 그대로 나가고 파동은 없음 |
| Monstro's Lung | 고정 → 일반 파동 | 연사 한 번의 눈물 14개가 각각 파동이 됨 |
| Ludovico Technique | 고정 → 일반 파동 | 구체는 발사 이벤트를 거치지 않으므로(0발) 발신 눈물이 됨 |
| C Section | 고정 → 일반 파동 | 태아 눈물이 발사 이벤트를 거치므로(3발) 파동으로 바뀌고, 태아가 붙어서 공격하는 행동은 사라짐 |
| Azazel, T.Azazel (혈사), The Forgotten, T.Forgotten (뼈 몽둥이) | 같은 이유로 일반 파동 | 위 무기들과 같음 |
| Technology Zero | 눈물 사이를 잇는 레이저가 사라짐 (10개 → 0개) | - |
| Haemolacria | 터지는 효과가 사라짐. 피해 95.8 → 16.5 | - |
| Eye of the Occult | 눈물 조종이 사라짐 (파동은 곧게 나감) | - |
| Tractor Beam | 빔을 따라가는 효과가 사라짐 | - |
| Immaculate Heart | 추가 궤도 눈물이 파동으로 바뀌어 궤도가 사라짐 | - |
| Brother Bobby 등 패밀리어, T.Apollyon 메뚜기, Bethany 위습 | 패밀리어의 눈물은 일반 눈물 그대로 | - |
| Saturnus | 미측정. 궤도 눈물은 방에 들어갈 때 생기는데 같은 방에서 측정함 | - |
| Abortion (Astro) | 태아가 생기지 않음 | - |
| Love Letter (Astro) | 대상이 매혹되어 판정 불가 | - |
| Holy Light, Euthanasia, Head of the Keeper, Tough Love | 확률형: 행운 0에서 6타 동안 한 번도 안 나와 판정 불가 | - |

### ❌ 고장

| 공격 방식 | 측정 | 문제 |
|---|---|---|
| Tiny Planet | 파동 11개, 정면 대상 0타 | 발사 순간 눈물이 궤도 방향으로 움직이고 있어서 파동이 옆으로 퍼지는 것으로 보임 (방향은 추정) |
| 편측 무시 (우리 아이템) | 왼눈 눈물 5발에서 효과 없는 피해 5타 | 왼눈 눈물을 지워도 파동은 남아서 때림. 왼눈 차단이 무력화됨 |
| 지뢰 (우리 아이템) | 3초 뒤에도 파동 9개가 아직 퍼지는 중 | 사거리 +40 때문에 파동이 방을 넘어 9초 가까이 퍼짐. 운반 눈물이 보이지 않아서 지뢰도 뿌려지지 않음 |
| Ipecac, E. Coli | 위 플래그 표 참고 | 첫 타격 뒤 운반 눈물이 사라짐 |
| (오늘 고침) Explosivo, Sinus Infection, 포자 눈물 | 파동 피해 0 → 2.88 | 붙는 눈물이 피해를 주지 않던 문제. 수정 완료 |

## 4. 공통으로 걸리는 점

- 벽에 닿은 광선만 멈추고 나머지 광선은 사거리 끝까지 퍼집니다. 위 지뢰 행은 이 규칙 전의 측정입니다.
- 패밀리어의 눈물은 대상에서 빠져 있습니다. 소유자를 따라가다 패밀리어에서 멈추기 때문입니다. 단, Incubus와 T.Eve 핏덩이의 눈물은 엔진이 플레이어의 발사로 기록해서 파동이 됩니다.
- 발신 눈물의 수치(사거리 절반, 두 연사 간격마다, 눈물 피해 그대로)는 초안입니다.
