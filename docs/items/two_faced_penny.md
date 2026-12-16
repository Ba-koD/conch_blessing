# Two Faced Penny (`TWO_FACED_PENNY`)

Binding project memory for this subject: user decisions, verbatim-copy rules, engine facts and bench cases. Read it before changing the subject and record new decisions here as rules, not history.

## Pickup and choice rules

- Two Faced Penny reserves and duplicates only non-active collectibles (passives and familiars). Acquiring an active must neither consume a pending reservation nor earn a floor reward; apply the same eligibility rule to native add callbacks, inventory-scan fallback, and previously recorded reservations. Never revoke copies already awarded by older code.
- Two Faced Penny's per-coin slots (reserved item and that coin's hit flag) and the floor they belong to live in the player's run save (`twoFacedPenny`), never in `GetData`: Continue reopened GetData slots and handed the coin and its floor payouts to the next item, and Glowing Hourglass lost the next payout. A later coin's reservation never clears an earlier coin's hit. The coin claims in `MC_POST_ADD_COLLECTIBLE` at EARLY priority, before another mod's default-priority callback can answer the same pickup with a grant of its own, and ignores every add its own copies cause. Floor, damage and add handling wait for `MC_POST_GAME_STARTED`.

## Bench cases

### 양면 동전 예약·층 보상 검사 (2026-10-21)

사용자 보고: 동전 뒤에 아이템 두 개를 먹은 다음, 무피격 층 보상으로 다른 아이템이 들어오는 경우가 있었다.
`cb test two_faced_penny`는 생명주기와 아래 사례를 각각 새 런에서 실행한다(27벤치).
판정은 EID 기준이다. 동전을 얻은 뒤 처음 얻은 비액티브 아이템이 그 동전의 아이템이고, 즉시 1개, 피격 없는 층마다 1개씩 더 받는다.
실제 받침대 줍기, 직접 지급, 제거, 동전 추가를 섞고, 기대값과 인벤토리 실제 개수를 비교한다.
각 사례 끝에 그 사이의 모든 획득 이벤트(`~` 재획득, `@` 줍는 중인 아이템, `w` 위습·내장)와 동전별 예약을 `DIAG`로 남긴다.

| 사례 (`cb test two_faced_penny` 뒤에 입력) | 검사 |
| --- | --- |
| `pickup_order` | 받침대에서 동전 → A → B. A만 2개, 층마다 A만 +1, 보상 뒤에 주운 아이템도 복사하지 않음 |
| `direct_order`, `active_pedestal` | 액티브(D6)를 먼저 얻어도 예약하지 않고 다음 패시브를 복사·지급 |
| `familiar_first`, `same_update` | 펫 아이템이 동전의 아이템이 됨; 동전과 아이템 두 개를 한 업데이트에 얻어도 첫 아이템 |
| `hit_floor` | 피격 층은 지급 없음, 다음 무피격 층은 다시 지급 |
| `hit_then_new_coin` | 피격 뒤 두 번째 동전이 예약해도 첫 동전의 피격이 지워지지 않음 |
| `two_coins_first`, `second_coin_later` | 동전마다 예약 하나, 층마다 동전 수만큼 지급 |
| `reserved_item_removed`, `coin_lost_and_regained` | 예약한 아이템을 잃어도 예약 유지; 동전을 잃으면 지급 없음, 다시 얻으면 그 뒤 아이템 |
| `nested_grant` | 다른 모드(기본 우선순위)가 줍기에 응답해 아이템을 하나 더 줘도 주운 아이템이 예약됨 |
| `wisp_and_trinket` | 아이템 위습과 녹인 장신구(스멜터)는 예약하지 않음; 장신구는 1개 그대로 |
| `d4_reroll` | D4가 바꾼 아이템은 재획득(`~`)이라 예약하지 않음; 남은 동전 수만큼 지급 |
| `hourglass_floor` | 다음 층 첫 방에서 빛나는 모래시계로 이전 층에 돌아가면 그때 개수로 돌아가고, 다시 내려가면 정확히 1번 지급 |
| `hourglass_room` | 아이템을 먹은 방에서 모래시계를 쓰면 아이템·사본과 동전 예약이 함께 되돌아가고, 다시 먹으면 1번만 복사 |
| `kronos_conversion` | 크로노스가 주운 펫과 동전 사본을 흡수해 테크놀로지로 바꿔도 동전은 펫을 예약; 층 보상 펫도 흡수·변환; 크로노스를 잃으면 변환 아이템만 회수되고 펫 3개 반환 |
| `thurisaz_conversion` | 투리사즈가 이미 가진 펫을 삼켜 준 변환 아이템이 빈 동전을 가져가는지 `DIAG`로 기록(미정), 변환 지급 1회 |
| `golden_pedestal` | Golden Items: 황금 동전은 동전 2개, 황금 아이템은 원본+황금 사본+동전마다 1개, 층마다 동전 수만큼 (모드가 없으면 SKIP) |
| `shop_purchase`, `devil_deal` | 15원 상점 아이템과 1하트 악마 거래도 예약됨; 가격은 한 번만 지불; 거래 대가는 피격이 아님 |
| `xl_floor` | 미로의 저주로 합쳐진 층도 한 번만 지급 |
| `hit_kinds` | 공통 피격 판정을 엔진의 실제 피해원으로 하나씩 확인(아래 표). 피해원마다 층을 바꿔 그 층 보상이 나오는지와 머리 위 아이콘을 검사 |
| `hit_icons` | 동전·F -·시간 = 힘·티르핑·시간 = 돈을 함께 들고 적 공격 1번: 모든 아이콘과 각 아이템의 피격 처리, 면도날 1번: 아이콘·처리 없음, A -는 강등과 아이콘 |

| 실행 | 결과 |
| --- | --- |
| 수정 전 | **68 PASS / 5 FAIL / 0 SKIP**. `hit_then_new_coin` 2 (첫 동전도 지급), `nested_grant` 2 (함께 받은 아이템이 예약됨), `hourglass_floor` 1 (되돌린 뒤 다시 내려가도 지급 없음) |
| 수정 후 | **73 PASS / 0 FAIL / 0 SKIP**, 18/18벤치 |
| 사례 추가 후 (27벤치) | **102 PASS / 1 FAIL**: 주인 없는 적 장판이 피해를 주지 않는 고정 오류. 테스트용 적을 주인으로 붙인 뒤 `hit_kinds` 재실행 **21 PASS / 0 FAIL** |

원인과 수정:

- 동전별 예약·층 기록이 `GetData`에 있었다. Continue하면 비어서 동전이 다시 열리고, 그 뒤 처음 얻은 아이템이 복사되며 층 보상도 그 아이템으로 바뀌었다. 보고된 증상과 가장 맞는 원인이다. 모래시계는 인벤토리만 되돌리고 층 기록은 그대로 두어 다음 보상을 잃었다. 지금은 플레이어 런 저장 `twoFacedPenny`에 둔다.
- 피격 표시가 플레이어 하나였고, 동전이 아이템을 예약할 때마다 지워졌다. 지금은 동전마다 따로 둔다.
- 동전이 기본 우선순위로 `MC_POST_ADD_COLLECTIBLE`을 받았다. 먼저 불린 다른 모드가 같은 줍기에 아이템을 주면 그 아이템이 예약됐다. 지금은 EARLY 우선순위로 먼저 예약하며, 동전 자신의 지급이 일으킨 모든 획득은 무시한다.
- 런의 첫 `MC_POST_NEW_LEVEL`은 게임 시작보다 먼저 와서 이전 런 저장을 볼 수 있으므로, 게임 시작 전에는 층·피격·획득 처리를 하지 않는다.

설치된 모드 중 Astro Items는 IsaacScript의 인벤토리 비교로 아이템 획득을 감지해 다음 업데이트에 지급하므로 같은 줍기 안에서 예약을 빼앗지 않는다. Golden Items의 두 번째 사본은 같은 아이템이다.

설명에 정해지지 않은 두 경우는 판정하지 않고 `DIAG`로만 남긴다. 둘 다 현재 지급된다: 동전을 얻기 전에 그 층에서 피격된 경우(`hit_before_coin`), 피격 뒤에 새로 예약한 동전(`hit_then_new_coin`의 두 번째 동전).
동전의 무피격 층은 그 동전이 아이템을 예약한 때부터 센다.
