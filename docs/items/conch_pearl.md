# 소라 진주 (`CONCH_PEARL`, Conch Pearl)

Binding project memory for this subject: user decisions, verbatim-copy rules, engine facts and bench cases. Read it before changing the subject and record new decisions here as rules, not history.

## Pickup and choice rules

- Conch Pearl (`CONCH_PEARL`, 소라 진주) is the Magic Conch's positive upgrade of Sacred Orb (user decisions 2026-10-28). While any living player holds it, it works on every draw that goes through an item pool, in the vanilla `MC_POST_GET_COLLECTIBLE`. It never morphs a pedestal after the fact. A quality 0-1 result never appears: the same pool draws again with the original `decrease`, as Sacred Orb does. If those bounded redraws all stay quality 0-1, one of our items appears instead, except when the pool ran out on the way: the engine then gives Breakfast (its empty-pool item), and when the last redraw is Breakfast that Breakfast appears, as it does with Sacred Orb (user decision 2026-10-31). A Breakfast drawn from a pool that still holds items is redrawn like any other quality 1 item. A quality 2 result becomes one of our items 10% of the time for each copy held, counting every living player's copies together (user decision 2026-10-29: two copies 20%, three 30%, at most 100%); Sacred Orb's own 33% reroll is not added. Quality 3-4, quest items and our own items stay as drawn. Every roll uses an RNG seeded from the draw's own seed, so the item spends no gameplay RNG and has no saved state. The replacement comes from our released, non-hidden collectibles listed for that pool, else from all of them. While anyone holds an active, or an item whose registry row lacks `stackable = true`, that item is left out. Items that do stack may come again until their copies reach the row's `stackCap`, the count after which more copies change nothing (user decision 2026-10-31): from there the item is left out like one that does not stack. Copies count the way that item's effect counts them, the most any one living player holds, or every living player's together when the row says `stackShared = true`. Conch Pearl (10, shared), 인 (3) and 자 (7, shared: eight player slots, one player and seven fakes) have caps; the audit of 2026-10-31 found every other stacking item adding with each copy. Give a new stacking item a `stackCap` when more copies stop mattering, and keep it equal to the item's own numbers (`tests/test_conch_pearl.py` checks each cap against its module). Mark `stackable = true` on a new item whose copies change its effect; hidden items that stack (Tyrfing, Azure Dragon) carry it too, because the codex site (`Ba-koD/cb_site`, tboi.rnen.kr) shows that field on every collectible and trinket as its stacking fact. The item ignores the MCM `Spawn Collectibles` setting, because it picks from the registry rather than from the pools that setting empties. Since its copies stack, Conch Pearl is `stackable = true` and may itself come again while fewer than ten are held. Above a converted pedestal, the replaced item's icon rises and crumbles into the air, drawn as standalone sprites; it is not shown over question-mark pedestals. The item uses no REPENTOGON API, so its EID has no REPENTOGON line. Two Korean EID lines are user-designated copy: the third, '소지 갯수만큼 10%씩 증가합니다.' (2026-10-29), and the fourth, '내가 가지고 있는 아이템중 중첩이 되지 않는 아이템으로는 바뀌지 않습니다.' (2026-10-28). Keep them verbatim and translate English and 우리말 line for line. Actives count as items that do not stack, and the exclusion still applies to items any player holds. The icon is a white pearl with a cross-shaped highlight, a faint rose overtone, a luster arc in the shadow and a small gold sparkle; the user replaced the first, pink version on 2026-10-28.
- EID loads first and notes the pool's own pick before the pearl replaces it (the item behind a pedestal under Flip, and a crane game's prize without REPENTOGON). The pearl's result must take that note's place, as with Underdog (`docs/items/underdog.md`, EID).

## Bench cases

### 소라 진주 검사 (`cb test conch_pearl`)

모든 뽑기는 게임의 `ItemPool:GetCollectible`을 그대로 거치므로, 실제 받침대와 똑같이 아이템의
`MC_POST_GET_COLLECTIBLE`이 실행된다. 미리보기 뽑기(`decrease = false`)는 풀을 바꾸지 않는다. 각 경우는 새 런에서 시작한다.

| 경우 | 확인하는 것 |
| --- | --- |
| `lifecycle` | 1개 → 2개 → 1개 → 0개 → 1개 → 0개마다 보유 여부대로 켜지고 꺼지며, 변환 확률이 개수 × 10%. 가졌을 때는 보물방 풀 400번 뽑기에 품질 0–1이 하나도 없고 다시 뽑기가 일어남, 없을 때는 다시 뽑기·변환이 0 |
| `draws` | 같은 시드 400개 × 보물방·보스방·악마방·상점 풀을 먼저 아이템 없이 뽑아 바닐라 답을 얻고, 아이템을 가진 뒤 다시 뽑아 시드마다 비교: 품질 3–4·퀘스트·우리 아이템은 그대로, 품질 2는 그대로이거나 우리 아이템, 품질 0–1은 품질 2 이상이거나 우리 아이템. 품질 2의 변환율이 10% ± 3σ(품질 2 표본 100개 미만이면 SKIP), 두 개를 더 가져 3개가 되면 30% ± 3σ이고 1개일 때 바뀐 시드는 모두 그대로 바뀜(시드로 정해지는 굴림이라 개수가 늘면 변환만 늘어남). 변환된 아이템은 그 풀에 등록된 우리 아이템에서, 없으면(보스방) 전체에서 나옴. DIAG로 다시 뽑기·변환·대체 횟수와 MCM `Spawn Collectibles` 값 |
| `exclusions` | 진주(중첩됨)·크로노스(중첩 안 됨)·파워 트레이닝(액티브)·진(중첩됨)을 들고 후보와 실제 뽑기 1600번 확인: 크로노스·파워 트레이닝은 나오지 않고 진과 진주는 나올 수 있음. 크로노스를 버리면 다시 후보가 됨. 중첩 상한(`stackCap`): 인 2개는 후보, 3개(100%)면 후보에서 빠지고 실제 뽑기 1600번에도 나오지 않음, 진주 9개(90%)는 후보, 10개(100%)면 빠짐 |
| `empty_pool` | 모든 아이템을 풀에서 빼서 풀을 비운 뒤: 진주가 없을 때 보물방·보스방·악마방·상점 풀 40번씩이 모두 아침밥(전제), 진주를 가진 뒤 미리보기·실제 뽑기도 모두 아침밥이고 우리 아이템으로 바뀐 것이 없음, 빈 풀에서 소환한 실제 받침대도 아침밥이고 아이콘 효과가 없음 |
| `pedestal` | 실제 무작위 받침대를 하나씩 소환해(최대 300개) 변환된 받침대가 나올 때까지: 품질 0–1 받침대가 하나도 없음, 변환된 받침대는 우리 아이템이고 원래 아이템 아이콘 효과가 붙음, 효과가 시간이 지나면 끝남. 뽑기의 풀·`decrease`는 DIAG. 아이콘이 받침대 위로 떠올랐다가 공중으로 흩어지는 모습은 LOOK |
| `eid_flip` | 보물방 8곳에서 EID가 받침대 뒷면으로 적은 아이템과 뒤집기(Flip)를 써서 실제로 나온 아이템이 모두 같음. 진주가 다시 뽑거나 바꾼 것이 하나도 없던 런은 SKIP |

오프라인 `tests/test_conch_pearl.py`는 같은 생산 함수를 엔진 대역으로 검사한다: 살아 있는 보유자만 켜짐(죽은 플레이어·협동 유령 제외,
2P 보유), 품질 3–4·퀘스트·우리 아이템·알 수 없는 아이템 유지, 품질 0–1의 같은 풀 다시 뽑기와 중첩 호출 통과, 다시 뽑은 품질 2의 변환,
10% 경계(0.0999 변환, 0.1 유지), 개수당 10%(2개면 0.19 변환·0.2 유지, 2P 것까지 합쳐 3개면 0.29 변환, 죽은 보유자 제외, 10개부터 100%), 작은 연속 시드도 10%(3개면 30%)(엔진 RNG의 첫 값 치우침을 시드 섞기로 제거, 게임에서 섞기 전 25% 측정), 미리보기 뽑기는 풀을 건드리지 않음, 다시 뽑기 20번 실패 뒤 우리 아이템, 풀이 비어 마지막이 아침밥이면 아침밥 유지(진주 없이 처음부터 아침밥이면 그대로, 다시 뽑다 풀이 비면 아침밥), 풀이 남은 아침밥은 다른 1등급처럼 다시 뽑기, 후보가 없으면 그대로,
풀 우선·보유 제외(중첩 안 되는 패시브와 액티브는 누가 들든 제외, 중첩되는 것은 허용해 들고 있는 진주도 다시 나옴, 숨김·콘솔·WIP 제외, ID 순),
중첩 상한(한 사람이 상한만큼 들면 제외하고 두 사람이 상한 아래로 나눠 들면 허용, `stackShared`면 살아 있는 사람 것을 합쳐 상한에서 제외, 죽은 사람·협동 유령은 세지 않음, 상한 없는 중첩 아이템은 몇 개든 허용, 상한이 있어도 중첩 안 되는 아이템은 그대로 제외), 레지스트리의 상한이 각 아이템의 수치에서 나옴(진주 10 = 1/10%, 인 3 = 1/(1/3), 자 7 = 플레이어 칸 8 - 1), 같은 시드 같은 답,
효과는 자기 받침대에만 붙고 짝 없는 기록은 다음 업데이트에 버림, 새 방에서는 그 방을 불러오며 생긴 받침대의 효과만 남김, 저주로 가려진 받침대는 효과 없음, 일시정지 중 멈춤·끝남·초기화,
퀘스트 태그 기능이 없으면 바꾸지 않고 한 번 보고, 다시 뽑기 오류 뒤 보호 해제.

자동 검사 밖: D6 등 재굴림 받침대 위의 흩어지는 아이콘(엔진이 Morph에서 `MC_POST_PICKUP_INIT`을 부르는지에 달림), 회전 받침대의
꼬리 선택지 변환 표시, 실제 Continue, 사람 둘의 협동은 직접 보고 확인한다.
