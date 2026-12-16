# 절연 (`SEVERED_OATH`, Severed Oath)

Binding project memory for this subject: user decisions, verbatim-copy rules, engine facts and bench cases. Read it before changing the subject and record new decisions here as rules, not history.

## Pickup and choice rules

- Severed Oath works exactly like Isaac's Birthright (user decision 2026-10-28), but only while its gauge is full (user decision 2026-12-07; until then holding it was enough), implemented on its own: never by granting Birthright, a character effect or another item. It has 8 charges and starts with 4 on its first pickup (4 and 4 until the same decision); its EID does not mention the starting charge (user request). Its Korean and 우리말 name is 절연 (user decision 2026-12-07; 적사단지, 赤絲斷指, until then), its flavor text and English name unchanged. Full means the slot holding the Oath has reached its maximum charge (REPENTOGON's `GetActiveMaxCharge`, else the config's); The Battery's second bar sits on a full one, and Bethany's soul charges do not count. A pedestal made while the gauge is short never gains later, and emptying the gauge takes back no choice already given. A pedestal made during play with the gauge short is judged on its first update instead of in its init, so the reward of the room clear that fills the last charge still gains (`cb test severed_oath gauge`; measured there, the engine had already added that charge when the clear award was made, 7/8 to 8/8, so the wait is only a safeguard). "While held" below means held with a full gauge, and the golden +2 needs the golden slot itself to be full. A collectible pedestal gains the Oath's choices only when it is created while a living player holds the Oath: the stock of a room's first visit, or a pedestal that appears later in the room (a reward, a Diplopia/Crooked Penny copy, a reroll that changes `InitSeed`). Items seen before ("Previously-seen items are unaffected"), including on a revisit or Continue and after acquiring the Oath mid-room, never gain. Neither does an item a player dropped onto a pedestal (an active swap, `Touched`), a shown item that changes on the same pedestal (a native turn, a swap, a Magic Conch upgrade), an Oath split product, nor anything in the Death Certificate area (HOME rooms of subtype 33/34, dimension 2). The answer is decided once per pedestal and kept in its no-reroll pickup save (`eligible`), so turns, revisits and Continue read it back. SaveManager copies a source's record onto a fresh same-seed copy (`DUPE_PICKUP_DATA_LOAD`); the Oath drops only its own copied record so the copy is judged as new. SaveManager forgets that pairing every update, so each native turn or Morph of a pedestal with a same-seed twin would copy the twin's record over its own (measured 2026-10-28: a Morphed source took its Diplopia copy's grant); the Oath therefore refuses the copy (returns true) for a pedestal this room already classified. `cb test severed_oath birthright` runs every case against the real Birthright as the vanilla control, plus Tainted Isaac's own cycle with and without the Oath. Measured in game 2026-10-28 with that bench: an active swap leaves the dropped active on the same pedestal entity with the same `InitSeed` and `Touched = true`; a D6 reroll of that pedestal clears `Touched` and the new pedestal gains again; Birthright gives a Diplopia copy its own choice (a different item from the source's), gives Damocles' extra pedestal (another item with its own seed) its own choice, gives nothing to the 17 Death Certificate pedestals, and Tainted Isaac's own cycle is absent there too. Golden Items turns a pedestal gold by Morphing it to a trinket and back with modifiers ignored, which erases a native cycle such as Birthright's; the Oath's choice, added on the pedestal's first update, survives it, and stays (user decision 2026-10-28: do not copy Golden Items' erasure). Other installed cycle sources (AstroItems' Isaac's Frame, Glitched D6 and machines, Golden Items' golden D6) all go through the vanilla Soul of Isaac card, and Item Synergy Plus's Gift of Choice appends its own choice to existing pedestals; each keeps the other's entries, so they stack with the Oath. The bonus is one choice while holding an ordinary Severed Oath, or two while that held active itself is golden-upgraded, stacking with each pedestal's existing cycle. The target pedestal's gold appearance/state never selects the bonus. Use the optional provider's guarded held-item API and actual active slot; prefer the player/slot-aware Epiphany contract when present over Golden Items' ID-wide ledger. Do not bypass a provider's natural acquisition restrictions. Persist only its own added identities per pedestal so rotations, room revisit, and continue cannot grant the bonus again; preserve existing choices after owner loss while stopping new grants, and a pedestal created while nobody held it never gains later. A dice reroll that changes the pedestal's `InitSeed` (D6/D100 do, measured in game 2026-10-18) is a new pedestal, so a held Severed Oath grants it again like Isaac's Birthright (user decision 2026-10-18); seed-keeping Morphs and 1:1 rewrites such as Magic Conch upgrades are not rerolls. Keep foreign cycle order and duplicates intact, honor the engine's capacity, and migrate the old single `bonusItem` ledger when reading it. Recognize optional external item states through guarded provider APIs rather than sprite appearance or guessed data flags; do not maintain a whitelist of cycle-granting items.
- Severed Oath's live bonus state belongs to the exact native pickup (live `EntityPtr` plus pointer identity and current seed), never to `InitSeed` alone: clones can share seeds. Its saved grant ledger records spent bonus slots even after an external transformation removes their original IDs. Native rotations and external cycle additions/removals are authoritative; never infer that a missing historical ID must be reinserted. Preserve duplicate occurrences and order, including native/provider-selected duplicates. Verify bonus insertion before a decreasing pool draw; retain the already delivered reward on a throwing pool callback and never charge that slot twice. If a committed draw differs from its preview, reconcile the exact staged occurrence to the returned ID without another draw, persisting only the owned pending replacement. Full queues and transient append failures leave unpaid slots retryable. Diagnostic pool snapshots include both global removal and room blacklist evidence; missing capabilities are unknown, and observations spanning external callbacks do not attribute depletion to this mod.
- Every new Severed Oath bonus selection, including a later golden top-up, requests the current room's `GetPoolForRoom` mapping through the guarded room-pool resolver. `GetLastPool` is unrelated draw history, and a saved grant's pool is historical evidence; neither routes a new selection. Already-paid choices remain unchanged. The user's primary acceptance criteria are room-pool correctness, no unexplained new overlaps, and no lost cycles or duplicate grants. Tests distinguish existing legitimate duplicates from newly introduced within-pedestal and cross-pedestal overlaps; unresolved native/provider repeats require review, never blanket deduplication or an unqualified PASS.

## Verification

- Cycle integration comparisons use a separate native `UseCard(CARD_SOUL_ISAAC)` control and real held-item events for Severed Oath: its arm acquires the Oath first and creates each fixture while it is held, writing the fixture queue in the same update before the Oath's first pickup update. Birthright parity is a separate suite (`cb test severed_oath birthright`) whose control arm holds the real Birthright. Compare occurrence counts, circular order, metadata, ownership and observed pool cost; never deduplicate legitimate choices or require identical random IDs from different RNG paths. Each pool-consuming arm needs a clean run, and independent run/pool baselines must be disclosed. Native observations are evidence, not an assumption that the engine meets every mod contract; a room-wide one-shot card and a persistent per-pedestal held effect have different scopes. Pool callbacks include external providers and do not alone identify the final returned ID or attribute depletion. Missing, skipped, interrupted and real Continue checks must not be reported as passes.
- Cycle comparison metadata and cycle/cost assertions are independent. Keep price/option/auto-update failures visible in the overall result, but do not let metadata-only drift abort later copy/rewrite checks when the required pedestal identities and cycles remain valid. Missing or corrupted cycles still abort dependent checks. Exact-room comparison runs may remove only Curse of the Maze through guarded native APIs in their isolated, obligatorily reset fixture; verify the remaining curse mask and still require actual arrival at the exact destination. Every native turn re-initializes a rotating pedestal and resets a Lua-forced `AutoUpdatePrice=false` to the engine default `true`, after which the engine owns the price and re-derives it from the displayed choice; fixtures start from that turn-stable state and must survive one native turn before either arm runs. Compare options, `ShopItemId`, `AutoUpdatePrice` and a fixed price exactly, and an auto-updated price by kind (coins / unpriced / deal) while logging the exact amounts. Oath-only contracts such as "no charge on a full queue" are checks in the Oath arm and DIAG evidence in the native Soul of Isaac arm (2026-10-23). Golden Items keeps golden actives per item ID in its run save, and its new-run reset misreads its callback arguments, so that state outlives later runs (a showcase `SetGoldenItem` once made every later ordinary Oath arm gain +2). Each Oath arm therefore pins the held active's golden state through the provider's public query/set/exhaust API, requires it before the grant, and restores it at cleanup.
- Cycle comparison fixtures require a fresh native room-arrival callback, the exact destination and an idle transition before room mutation or measurement. Enumerate live room entities rather than treating `FindByType`'s exclusion of `FLAG_NO_QUERY` as removal. A missing fixture is a failed prerequisite, not evidence of lost gameplay choices; retain its spawn-time identity, live pointer state, room and transition evidence in the failure detail. A persisted retry ledger can establish recorded failures when the game log is absent, but it cannot reconstruct missing PASS/SKIP totals or prove suite completion.

## Bench cases

#### 엔진 / 절연 회전 대조

```text
luamod conch_blessing
cb test severed_oath compare
```

테스트 런에서 실행하고 콘솔을 닫으면 **50개 벤치**를 자동 실행한다. 현재 런은 재시작된다.
각 조건은 `native` → `oath` 순서이며 양쪽 모두 새 아이작 런에서 준비한다.
`native`는 AstroItems가 사용하는 공개 연산 `UseCard(CARD_SOUL_ISAAC)`을 실제 호출한다.
`oath`는 실제 절연을 먼저 지급한 뒤 받침대를 만들고, 그 업데이트 안에서 배열·가격을 기록해 첫 업데이트의 생산 콜백이 처리하도록 한다(생득권처럼 보유 중 생긴 받침대만 대상). 첫 자연 회전 뒤 가격·옵션 계약도 확인한다.
둘 다 보물방의 동일한 종류·개수·고정 생성 시드의 받침대를 준비하지만, **런 시드·풀 초기 상태·추첨 RNG는 동일하지 않다**.
따라서 최종 ID 일치나 한 번의 소비량 차이를 성능/확률의 우열로 판정하지 않는다. 사용 중인 모드 구성 그대로의 호환성 측정이다.

| 조건 이름 | 벤치 수 | 독립적인 판정 / 관측 |
| --- | ---: | --- |
| `capacity0` … `capacity8` | 18 | 대기열 0~8칸 경계; 현재 항목까지 최대 9개; 정확히 +1 또는 용량 제한; 기존 중복·원형 순서·메타데이터 보존; 가득 차 보너스가 없을 때 감소 추첨/가중치 감소/새 제외 없음 |
| `duplicates_metadata` | 2 | 받침대 3개(유료 15, 가격 없음 0, 유료)에 중복 ID를 포함한 4칸 배열; 각 받침대의 독립적인 +1, 옵션 그룹·상점 ID·자동 가격 상태 보존. 자동 가격 받침대는 엔진이 표시 중인 선택지로 금액을 다시 정하므로 가격 종류(동전/가격 없음/거래)만 비교하고 금액은 로그로 남긴다 |
| `copy` | 2 | 실제 Diplopia로 2개 생성; 원본 배열 유지, native 복제품은 사용 당시 표시된 1개, Oath 복제품은 그 1개 + 새 받침대로서 자기 선택지 1개(감소 추첨 1회)인지 확인; 같은 InitSeed도 허용하되 다른 실제 개체인지 확인; 정확한 복제품만 같은 시드 Morph/재작성해 원본 오염·과거 선택지 부활 감지 |
| `rewrite` | 2 | 같은 시드 Morph, 중복 포함 새 배열로 교체, 대기열 완전 삭제; 64업데이트 뒤 원상복구/추가 차감 금지; 추가 아이작의 영혼 호출과 이후 보존 |
| `dice` | 2 | 실제 D6 4회 + D100 1회; 각 결과와 풀 관측 후 64업데이트 안정성; D100이 실제로 보유 액티브까지 바꿀 수 있음을 반영 |
| `late_stock` | 2 | 늦게 생긴 받침대: native 1회 사용은 신규 받침대에 영향 없음, 카드 재사용은 기존 것까지 +1; Oath는 신규에만 +1; 제거·미보유 신규 생성 후 재획득하고 재입장해도 이미 본 받침대는 그대로, 재획득 뒤 새로 만든 받침대만 +1 |
| `crown`, `binge`, `crown_binge`, `birthright` | 8 | 원래 엔진이 만든 배열을 먼저 확보한 후 +1; 배열을 수동 제작해 시너지 성공으로 대체하지 않음 |
| `golden0`, `golden7`, `golden8` | 6 | native 카드 2회와 황금 절연 +2 비교; 충분한 공간/한 칸만 남음/가득 참 경계; 황금 공개 API가 없으면 Oath 쪽 SKIP |
| `room_treasure`, `room_shop`, `room_boss`, `room_secret` | 8 | 실제 보물방·상점·보스방·비밀방에 받침대 4개; 별도 풀의 실제 미감소 추첨으로 마지막 풀 기록을 오염시킨 뒤 입장; 현재 방 풀과 추가 ID 출처, 내부/다른 받침대와의 새 겹침 검사 |
| 모든 조건 공통 | 위 수에 포함 | 96업데이트 자연 회전 중 불필요한 변경/차감 없음, 실제 방 이탈·재입장 뒤 배열·가격·옵션 유지 |

개별 재실행 예시:

```text
cb test severed_oath compare_copy_native
cb test severed_oath compare_copy_oath
cb test severed_oath compare_capacity8_oath
cb test severed_oath list
```

가장 먼저 보는 판정은 **방의 풀 출처 / 새 선택지의 겹침 / 기존 배열 소실·중복 지급**이다.
모든 초기 추가 구간에서 현재 방의 `GetPoolForRoom` 결과와 추가 ID의 풀 등록 여부,
관측된 감소 추첨의 요청 풀·실제 풀을 대조한다. 다른 풀에서 나온 관측은 FAIL,
출처 불명·풀 고갈·외부 반환값 교체로 확정할 수 없는 경우는 REVIEW/SKIP이다.
기존 중복 개수를 보존하면서 새로 추가된 ID만 비교해 같은 받침대 내부/다른 받침대와의 겹침을 각각 센다.
새 겹침도 무조건 정상 처리하지 않고 REVIEW/SKIP으로 남긴다. 엔진이나 외부 모드가 정상적으로 선택한 반복인지
추가 증거가 필요하며, 이를 이유로 실제 배열에서 아이템을 삭제하지 않는다.
기존 ID·순서의 소실, 정확한 추가 수 초과, 재방문 중 재지급은 별도의 구조 검사에서 FAIL이다.

이 기준의 생산 Lua 회귀 검사로 마지막 추첨 풀과 저장된 옛 풀이 새 보너스에 재사용되는 문제를 재현했다.
수정 후 모든 새 보너스와 황금 보충은 현재 방 풀을 요청하며, 이미 지급한 선택지는 유지한다.
게임 풀의 기본 처리와 외부 모드 콜백은 그대로 실행한다.

`CYCLE_COMPARE` DIAG에는 조건·방식·단계, `expectedPool`, `source`, `newSame`, `newCross`, 전후 선택지 수, 감소/미감소 콜백 횟수,
가중치 감소 합, 원형 배열과 가격·옵션, 변경된 풀 항목, 관측 ID/요청 풀/실제 풀/시드가 남는다.
최신 명시적 비교 실행을 표로 정리하려면 다음 도구에 실제 `log.txt` 경로를 넘긴다.
이 도구는 한 번 읽으며 게임 조작이나 로그 감시를 하지 않는다.

```text
python cycle_compare_report.py --log "실제 log.txt 경로" --out .tmp/cycle-compare-report.md
```

풀 관측은 등록된 모든 엔진 풀과 전역 제거·방 블랙리스트를 포함한다.
외부 콜백의 재추첨도 횟수에 포함되며, 관측 ID가 최종 반환 ID라는 보장은 없다.
다른 모드의 비공개 Lua 풀은 관측 범위 밖이다. 보너스를 지급한 구간의 추가 추첨 횟수는 DIAG로 남기고,
보너스가 없어야 하는 구간의 소모는 FAIL로 기록한다. 감소와 증가를 상쇄해 소모를 숨기지 않는다.
“가득 찬 대기열에서는 차감하지 않는다” 같은 절연 전용 계약은 Oath 쪽에서만 FAIL로 판정하고,
native 아이작의 영혼 쪽에서는 엔진 카드의 동작을 남기는 DIAG로만 기록한다(바닐라 카드는 가득 차도 풀에서 뽑는다).
나머지 native FAIL은 “이 조건에서 엔진 호출이 우리 계약을 충족하지 않았다”는 비교 근거이며,
그것만으로 엔진 버그나 절연 원인이라고 단정하지 않는다.
회전 받침대는 엔진이 회전할 때마다 다시 초기화되며, Lua로 `AutoUpdatePrice=false`를 넣어도 기본값 true로 돌아간다.
그래서 준비 단계는 그 상태(true)에서 시작하고, 어느 쪽 방식을 쓰기 전에 받침대가 한 번 회전해도 계약이 유지되는지 먼저 확인한다(2026-10-23).
필수 배열 준비/초기 추가 구조가 실패하면 그 벤치의 종속 검사는 중단한다. 가격·옵션·자동갱신 검사는 독립된 FAIL로 남기며, 배열이 유효하면 후속 복제·변환 검사는 계속한다. DIAG의 `contract`와 `metadata`를 따로 표시하고, 하나라도 FAIL이면 해당 구간 전체도 FAIL이다. 다음 독립 벤치는 새 런에서 계속한다.

준비 단계의 방 이동은 새 `MC_POST_NEW_ROOM` 관측, 정확한 목적지, 전환 종료를 모두 기다린다. 격리된 새 테스트 런에서는 공개 API로 미로의 저주만 제거하고 다른 저주 비트는 그대로인지 검사한다. 매 방식 종료 시 새 런으로 정리하며, 일반 플레이의 저주를 변경하지 않는다.
받침대 관측은 `GetRoomEntities`로 실제 존재하는 개체를 열거해 `FLAG_NO_QUERY`에 따른 검색 누락을 피한다.
준비 개수가 맞지 않으면 생성 직후 식별자와 현재 생존/변환 상태, 방 번호·나이·전환 상태를 실패 상세에 남긴다.
준비 구간에만 정확한 포인터·시드의 업데이트와 제거를 읽기 전용으로 관측하고, 제한된 로그에 생존 여부·Timeout·위치·애니메이션 및 가능한 Lua 호출 스택을 남긴다.
관측기는 콜백 반환값이나 개체 상태를 바꾸지 않는다. 엔진에서 지연 처리한 제거는 원래 Lua 호출자가 남지 않을 수 있으므로 스택만으로 원인을 단정하지 않는다.
이 상세는 기존 재실행 기록에도 저장되지만, 실패 목록만으로 미기록 PASS/SKIP이나 전체 완료를 추정하지 않는다.

| 증거 수준 | 상태 / 범위 |
| --- | --- |
| 구현 | 위 50벤치, 별도 런 격리, 로그 비교표 생성 구현 완료 |
| 오프라인 생산 Lua | 기존 예외·재진입·복제·커밋 결과 교체 검사에 256개 fixture × 64전환(16,384전환) 스트레스 추가; 오류 시 추가 보너스 없는 차감 및 중복 지급 감지 |
| 오프라인 판정 코드 | 중복을 유지한 2,500개 추가/회전 사례, 원형 회전 열거, 순서 뒤집기·중복 삭제·형제 오염·가격/옵션 변조·불명 풀·중단 로그의 거짓 통과 방지 |
| 실제 게임 | 2026-10-15 15:02 전체 50벤치 **690 PASS / 56 FAIL / 4 SKIP**. 15:18 후속 복제 native/Oath·비밀방 Oath 세 검사 **48 PASS / 3 FAIL / 0 SKIP**, 핵심 측정 15건 모두 PASS. 같은 시드 복제본만 변환해도 원본 유지, 배열 삭제·재방문 후 부활/재지급/소모 없음, 비밀방 추가 4개 출처 모두 확인. 남은 후속 FAIL 3건은 자동 가격갱신 플래그만 변경 |
| 실제 저장·종료·Continue / 시각 표현 | 이번 자동 대조에 미포함. 실제 경계와 화면 확인을 따로 수행해야 하며 메모리 저장 재구성으로 대체하지 않음 |

2026-10-15 오프라인 실행: `python -m unittest discover -s tests -v` **584개 통과**,
런타임 Lua **120개 파일 컴파일 통과**, 비교표 도구의 Python 컴파일 및 `git diff --check` 통과.
이는 실제 엔진/설치 모드 조합의 50벤치 결과가 아니다.

2026-10-15 13:49 확인 당시에는 기본 `log.txt`가 0바이트였고, `data/conch_blessing/save1.dat`의
개발용 `conchTestFailuresV1`에서 50개 비교 명령의 동일 준비 실패를 확인했다.
이 기록에는 전체 PASS/SKIP 합계나 완료 표식, 생성 직후 상태가 없으므로 실패 원인을 전환/검색 중 하나로 확정할 수 없다.
방 이동·관측 보강 후 오프라인 전체 **587개 통과**, 런타임 Lua **120개 컴파일 통과**.

2026-10-15 13:56 재실행은 `C:\Users\rudgh\Documents\My Games\Binding of Isaac Repentance+\log.txt`
(512,741바이트)에 정상 기록되어 있다. 두 단독 명령 모두 목적지 도착과 전환 종료를 통과했고,
`5.100.1` 받침대가 시드 `740011`, `noQuery=false`로 생성된 뒤 준비 검사 전에 제거됐다.
이는 Soul of Isaac 사용 및 절연 지급 이전이므로 절연 보너스 처리의 실패 증거가 아니다.
이때 기록에는 제거 호출자가 없어 원인을 확정하지 않고, 위 생명주기 관측을 추가했다.
종료 요약이 정리용 재시작 전후에 반복 출력되므로 같은 검사의 결과를 두 번 합산하지 않는다.
생명주기 관측 보강 후 오프라인 전체 **588개 통과**, 런타임 Lua **120개 컴파일 통과**.
삭제 관측은 일반 업데이트 로그 한도에 도달해도 남으며, 관측기의 상태 미변경·범위 해제도 회귀 검사했다.

2026-10-15 14:07 단독 native 재실행도 **2 PASS / 1 FAIL / 0 SKIP**이다.
받침대는 첫 업데이트의 PRE와 POST EARLY까지 `5.100.1`, `Timeout=-1`, `Idle`로 살아 있었고,
POST LATE 전에 제거됐다. Lua 호출 스택은 이 실행 환경에서 제공되지 않았다.
읽기 전용으로 확인한 `data/da rules/save1.dat`에는 활성화·자동 로드된 규칙
`252,5:100:1:0:,2,12:696969:696969:1:,2,2849706814,;`가 있다.
설치된 Da Rules 소스에서 `252`는 `PICKUPUPDATE`, 원본 `5.100.1`은 Sad Onion,
원본 유지 값 `0`은 제거, 대상 타입 `12`는 Horf다. 첫 pickup 업데이트에서 규칙을 적용하는 경로와
`EvalRemoveGeneric`의 `PICKUPUPDATE` 제거 분기가 로그의 삭제 시점과 일치한다.
설치된 실제 `EvalRemoveGeneric`를 별도 Lua 환경에서 해당 저장 규칙으로 실행해 `Remove` 1회를 확인했다.
이는 비교용 공통 Sad Onion 받침대를 외부 규칙이 변환·제거하는 준비 충돌이며, 회전 보너스 자체의 결과가 아니다.
다른 모드 파일·설정은 변경하지 않았다. 사용자가 해당 Da Rules 규칙을 일시 해제한 뒤
`cb test severed_oath compare`를 실행해야 실제 방 풀·중복·소실 비교가 진행된다.
고정 아이템을 바꾸거나 외부 규칙을 코드로 무시해 준비 실패를 숨기지 않는다.

2026-10-15 14:18 전체 재실행 로그(5,557,379바이트)의 START·END와 개별 종료 결과를 확인했다.
50벤치 모두 실행·종료됐지만 모두 `unexpected fixture count=0`으로 준비 단계에서 실패했다.
합계 **103 PASS / 50 FAIL / 0 SKIP**의 PASS는 능력/API 준비 검사이며, `CYCLE_COMPARE` 측정은 **0건**이다.
같이 확인한 Da Rules 저장 설정(14:15:43 갱신)에는 위 규칙과 `enabled=1`, `autoload=1`이 남아 있다.
전체 비교를 반복하기 전에 해당 외부 규칙을 비활성화하고 `compare_capacity0_native` 한 건으로 준비 통과를 확인한다.

2026-10-15 14:26 최신 `compare_capacity0_native`는 **9 PASS / 1 FAIL / 0 SKIP**으로 실제 측정까지 완료됐다.
같은 로그에 있는 앞선 두 준비 실패와 구분하며, Da Rules 저장 규칙은 이제 `[data][/data]`로 비어 있다.
보물방 풀 `0`에서 아이템 `545`가 추가되어 `[1]→[1,545]`, 감소 추첨 1회·가중치 감소 1.0을 관측했다.
이 단일 받침대에서는 새 중복이 없었고, 96프레임 대기 및 재방문 중 두 선택지와 순서가 유지됐다.
대기·재방문에서 추가 감소 추첨·가중치 감소·전역 제거·방 블랙리스트 추가도 없었다.
유일한 FAIL은 대기 중 `AutoUpdatePrice=false→true` 변화다. 실제 가격 `0`, 옵션 그룹 `0`, 상점 ID `-1`,
받침대 포인터·시드 및 회전 배열은 동일하다. 절연 미보유인 엔진 비교군의 관측이므로 절연 버그로 귀속하지 않으며,
플래그를 바꾼 엔진/외부 콜백의 주체도 이 로그만으로 확정하지 않는다. 메타데이터 FAIL을 임의로 PASS로 바꾸지 않는다.
이는 보물방·단일 받침대·빈 추가 대기열의 엔진 경로 한 건이며, 다중 받침대 간 겹침과 절연 경로의 검증을 대체하지 않는다.
준비 장애가 해소됐으므로 다음 단계는 `cb test severed_oath compare` 전체 비교다.

2026-10-15 앞선 전체 실행은 같은 경로의 로그(6,004,803바이트)에서 START·END와 50개 개별 종료 결과를 확인했다.
전체 **302 PASS / 50 FAIL / 1 SKIP**, `CYCLE_COMPARE` **104건**이며, 반복 출력된 END는 한 번만 집계했다.

| 주요 기준 | 이번 실제 로그의 증거 |
| --- | --- |
| 방 풀 추종 | Oath 초기 지급 24건 모두 출처 PASS. 보물방·상점·보스방·비밀방 각 4받침대가 4→8 선택지, 감소 추첨 4회·미감소 후보 추첨 4회, 새 내부/받침대 간 겹침 0. 재방문도 8→8, 추가 소모 0 |
| 기존 배열·정상 중복 | 초기 지급에 도달한 양쪽 47건의 원형 배열을 원본 로그로 재대조: 기존 발생 횟수·원형 순서 유지 및 용량에 맞는 추가 수. Glitched Crown/Binge Eater/Birthright 및 고정 중복도 포함. 이 재분석은 기존 FAIL을 PASS로 바꾸지 않음 |
| 가득 찬 배열의 무보너스 소모 | 일반 9→9: native 감소 추첨/가중치 감소 1/1.0, Oath 0/0. 황금 9→9: native 2/2.0, Oath 0/0 |
| 황금 한 칸 남음 | 8→9: native 감소 추첨/가중치 감소 2/2.0, Oath 1/1.0. Oath는 실제 추가한 한 칸만 소모 |
| 리롤·늦은 생성·소유자 상실 | 양쪽 D6 4회·D100 및 리롤 후 정지 구간 통과. Oath는 늦은 받침대만 지급, 상실 후 기존 보너스 유지·새 지급 중지, 재획득 시 미지급 대상만 보충 검사 통과 |
| 아직 미검증 | 실제 Diplopia 복제/한 복제만 변환/외부 변환 후 옛 선택지 부활·외부 카드 후 안정성은 초기 가격 검사에 막혀 실행되지 않음. capacity1_native, capacity4_native, capacity5_oath는 방 이동 준비 실패. 실제 Continue·화면 표현은 이 자동 비교 밖 |

50 FAIL의 내역은 자동갱신 플래그 `false→true`만 변한 **45건**, 이에 더해 실제 가격도 변한
`duplicates_metadata` 양쪽 **2건**(설정 5/10/15 → 모두 15), 방 이동 준비 **3건**이다.
옵션 그룹·상점 ID는 유지됐다. 양쪽에서 같은 유형을 관측했으며, 가격 변화를 일으킨 주체를 이 로그만으로 확정하지 않는다.
방 이동 실패 세 런은 생성 기록에 모두 `Curse of Maze`가 있고, 목표 82/111/95 대신 83/85/82의 일반 방으로 도착했다.
엔진 보물방 비교군의 1 SKIP은 최종 추가 4개 중 감소 콜백으로 출처를 연결할 수 없는 1개가 있어 REVIEW 처리한 것이다.
Oath 보물방 비교군은 4개 모두 출처 증거가 있었다.

후속 테스트 보강: 배열/소모와 메타데이터를 독립 검사로 분리해 가격 실패가 복제·변환 검사를 막지 않도록 했다.
미로의 저주는 격리된 테스트 런에서만 제거하고 정확한 목적지 검증을 유지한다.
보고서의 `reason` 안에 반복되는 `before=`/`after=`가 앞의 숫자 측정값을 덮던 파싱 오류와
`CYCLE_COMPARE`라는 이름이 들어간 실제 FAIL 줄이 상세에서 빠지던 오류도 수정했다.
이 보강 코드는 위 런 이후 변경이며, 위 결과를 새 코드의 게임 실행 증거로 취급하지 않는다.
보강 후 오프라인 전체 **593개 통과**, 런타임 Lua **120개 파일 컴파일 통과**, 보고서 Python 컴파일 및 `git diff --check` 통과.

2026-10-15 15:02 재실행 로그(6,049,028바이트)는 **50/50벤치 종료, 690 PASS / 56 FAIL / 4 SKIP**, 측정 **183건**이다.
미로의 저주 준비 충돌은 더 이상 없고, 모든 초기 배열 추가 50건과 96업데이트 대기 50건의 구조 검사가 PASS다.
새 내부/다른 받침대 겹침은 50건 모두 0이며, 가득 찬 Oath의 일반/황금 배열은 모두 추가 추첨·풀 가중치 손실 0이다.
황금 한 칸 남음도 Oath 1칸/1회 차감, native 1칸/2회 차감으로 이전 결과와 같다.

`rewrite` 양쪽은 같은 시드 외부 Morph로 5→3, 추가 배열 삭제로 3→1, 외부 Soul 카드로 1→2,
후속 64업데이트 및 재방문까지 모두 통과했다. 지운 과거 보너스가 돌아오거나 추가 풀을 소모하지 않았다.
D6/D100, 늦은 생성, 소유자 상실·재획득도 실행됐다. 재방문 48건 중 47건 PASS,
Oath `duplicates_metadata` 1건은 배열 18개·순서·소모 0이 유지되지만 가격 12→15로 FAIL이다.

56 FAIL은 자동갱신 플래그만 변한 **48건**, 실제 가격도 바뀐 **4건**(중복/가격 fixture의 양쪽 초기 지급,
Oath 대기 및 재방문), Diplopia에 전체 배열 복사를 잘못 요구한 **2건**, 가득 찬 native 카드의 무보너스 소모 **2건**이다.
가격 주체를 이 로그만으로 Conch 코드에 귀속하지 않으며 기존 실패는 유지한다.
4 SKIP은 최종 ID의 출처 증거 부족이다: native `dice`(977), `room_treasure`(917), `room_shop`(902),
Oath `room_secret`(904). 마지막 것은 비밀방 풀 5의 아이템 84 감소·제거 기록과 최종 ID 904가 있으나
해당 결과의 감소/미감소 콜백이 관측되지 않아 연결을 확정하지 못했다. 잘못된 방 풀 사용으로 확정된 결과는 없다.

Diplopia 양쪽에서 원본 5개 배열은 그대로이고 복제품은 당시 표시된 Breakfast(25) 1개였다(총 5→6, 풀 소모 0).
이는 원본의 배열 소실 증거가 아니다. 기존 검사가 복제품에도 5개를 요구해 중단했으므로,
이번에 독립 native 관측에 맞춰 원본 유지/표시 항목 복사/별개 실제 개체를 검사하도록 바로잡았다.
이후 변환은 개체 열거 순서 대신 확인된 복제품의 정확한 포인터·시드로 지정하여 원본 배열을 형제 비교 기준으로 둔다.
실제 한 복제본만 바꾼 뒤의 상태 분리·재방문은 아직 미실행이며, 아래 개별 검사로 재확인한다.
재방문도 배열·풀 소모와 가격 상태를 독립 판정하되 가격 FAIL은 전체 결과에 유지한다.
이 보강 후 오프라인 전체 **596개 통과**, 런타임 Lua **120파일 컴파일 통과**, `git diff --check` 통과. 실제 복제 후속 게임 결과를 대체하지 않는다.

```text
luamod conch_blessing
cb test severed_oath compare_copy_native
cb test severed_oath compare_copy_oath
cb test severed_oath compare_room_secret_oath
```

각 개별 명령의 END까지 기다린 뒤 다음 명령을 실행한다. 마지막 비밀방 검사는 최종 ID 반환 콜백이
다시 관측되지 않으면 계속 REVIEW이며, 재실행 자체가 출처를 증명하지는 않는다.

2026-10-15 15:18 후속 로그(770,582바이트)에서 요청한 세 개별 명령의 최신 START·END를 확인했다.
중복 END를 한 번만 집계한 합계는 **48 PASS / 3 FAIL / 0 SKIP**이며, 핵심 측정 **15건 모두 `contract=PASS`**다.

| 명령 | 실제 결과 | 핵심 증거 |
| --- | --- | --- |
| `compare_copy_native` | 17 PASS / 1 FAIL / 0 SKIP | 원본 5개 유지 + 표시 아이템 1개 복제. 같은 시드 740111·별도 포인터의 복제본만 3개로 변환해도 원본 유지. 배열 삭제 8→2, 재방문 2→2, 해당 구간 풀 소모 0 |
| `compare_copy_oath` | 17 PASS / 1 FAIL / 0 SKIP | 위와 동일하게 원본/복제본 상태 분리 확인. 원본의 보너스 394를 포함한 5개 순서 유지. 복제본 변경·배열 삭제·재방문에서 과거 선택지 부활/재지급/추가 소모 없음 |
| `compare_room_secret_oath` | 14 PASS / 1 FAIL / 0 SKIP | 실제 비밀방 풀 5에서 286·669·757·823의 최종 추가 ID와 각각의 미감소/감소 추첨 연결 확인. 4→8 선택지, 감소 추첨 4회·가중치 감소 4.0, 새 내부/다른 받침대 겹침 0, 대기/재방문 추가 소모 0 |

후속 FAIL 3건은 모두 `AutoUpdatePrice=false→true`만 바뀐 엄격 메타데이터 검사다.
실제 가격·옵션 그룹·상점 ID는 유지됐다. native 비교군에도 같은 변화가 있으며, 원인을 Conch 보너스 코드로 귀속하지 않는다.
배열/풀 관련 후속 실패나 SKIP은 없다. 이전 15:02 비밀방 ID 904의 관측 누락 자체를 소급해 PASS로 바꾸지는 않는다.
이번 새 런에서 비밀방 경로의 출처 증거가 모두 확보됐다는 의미다.
기존 50벤치와 이번 후속 검사로 요청된 배열·복제·외부 변환 핵심 사례의 실제 실행 증거가 확보됐다.
전체가 무조건 PASS라는 뜻은 아니며, 기존 가격 변화 및 외부 반환값 관측 한계, 실제 저장·종료·Continue/시각 표현은 별도 범위로 남긴다.
이번 확인에서는 런타임 코드를 변경하지 않았다.

기존 `cycle_ownership`의 **가득 찬 배열에서 공간 확보 후 재시도**, `golden_cycle`의 **일반↔황금 보충·강등·분리**,
`dice_copy_split`의 **실제 액티브 분리와 옵션 그룹** 검사는 `cb test severed_oath` 전체 실행에 계속 포함된다.
배포 전 `cycle_ownership`의 복제 전제도 위 로그에 맞춰 원본 전체 배열 + 표시 아이템 1개 복제로 수정했다.
복제 전 포인터·시드로 원본을 식별하므로 열거 순서나 공유 시드로 원본/복제품이 바뀌지 않는다.
이 테스트 수정의 오프라인 검증은 위 게임 실행 결과와 구분하며, 수정된 기존 시나리오의 게임 재실행을 뜻하지 않는다.

#### 아이작 생득권 대조

```text
cb test severed_oath birthright
```

절연은 아이작 생득권과 똑같아야 한다(사용자 결정 2026-10-28). 각 조건을 새 아이작 런에서 두 번 실행한다:
`birthright`는 실제 생득권을 들고(바닐라 대조군), `oath`는 절연을 든다. 기대값은 생득권 자체의 규칙(위키:
"All new item pedestals cycle between two options. Previously-seen items are unaffected.")이므로
`birthright` 쪽이 FAIL이면 기대값이 틀린 것이고, `oath` 쪽만 FAIL이면 절연이 다른 것이다. 생득권은 대조군에만 쓰며 절연이 생득권을 주지는 않는다.

| 조건 | 판정 |
| --- | --- |
| `first_visit` | 보유한 채 처음 들어간 보물방 재고는 각 1개, 재방문해도 그대로 1개 |
| `seen_room` | 보유 전에 본 보물방 재고는 보유 후 재방문해도 0개, 그 방에서 새로 만든 받침대는 1개 |
| `mid_room` | 방 안에서 획득: 기존 받침대 0개, 액티브를 들고 획득·교체해 내려놓은 아이템 0개(Oath 쪽은 절연 받침대를 직접 집어 기존 액티브가 그 자리에 떨어지는 사용자 보고 1번), 그 뒤 만든 받침대 1개 |
| `swap_while_held` | 학교 가방으로 양쪽 슬롯을 채우고 보유 중 액티브 교체: 새 받침대 1개 → 교체로 떨어진 액티브 0개(보고 2번). 그 받침대를 D6로 돌린 결과는 DIAG |
| `dice` | 보유 중 만든 받침대 1개, D6 두 번 뒤에도 각 1개 |
| `copy` | Diplopia 복제품도 새 받침대로 1개, 원본은 1개 유지 |
| `death_certificate` | 실제 사망 증명서 사용 후 아이템 방의 모든 받침대 0개(보고 3번) |
| `damocles` | Damocles를 들고 처음 들어간 보물방: 원래 받침대와 Damocles 추가 받침대 모두 1개 |
| `removal` | 보유 중 만든 받침대 1개 → 아이템을 잃어도 그대로 1개, 잃은 뒤 처음 들어간 보물방 0개, 돌아와도 1개, 잃은 뒤 만든 받침대 0개 |
| `golden_binge` | Binge Eater + Golden Items로 황금으로 바꾼 새 받침대: 1·2·3초 뒤 표시 아이템과 배열을 양쪽 DIAG로 기록(판정 없음) |
| `combo_tainted_isaac_native`, `combo_tainted_isaac_oath` | 더럽혀진 아이작 새 런(`restart 21`). 단독은 자기 선택지 1개, 절연은 그 위에 +1: 첫 방문 재고, 재방문, 새 받침대, D6, Diplopia 복제품. 사망 증명서 받침대는 양쪽 개수를 DIAG로 남기고 절연 지급 0을 확인 |

교체 단계는 떨어진 받침대의 시드·포인터·`Touched` 변화를, 복제 단계는 원본과 복제품의 선택지 목록을 DIAG로 남긴다. 2026-10-28 실행: 14벤치 **58 PASS / 0 FAIL / 0 SKIP**. 교체한 액티브는 같은 받침대·같은 시드에 `Touched=true`로 남고, D6로 돌리면 `Touched`가 풀려 양쪽 모두 다시 선택지 1개를 받는다. 생득권 복제품도 자기 선택지 1개, 사망 증명서 받침대 17개는 양쪽 모두 0개였다. 2차 실행(20벤치) **82 PASS / 2 FAIL**: FAIL 2건은 Damocles 기대값(위키의 글리치 왕관 설명을 따라 추가 받침대는 0개로 예상)이 틀린 것이다. 실제 생득권도 Damocles 추가 받침대(다른 아이템·다른 시드)에 1개를 주며 절연도 같아서 기대값을 고쳤다. 더럽혀진 아이작은 단독 9/9, 절연 9/9 PASS, 사망 증명서에서는 양쪽 모두 0개. Golden Items 황금 받침대는 생득권 쪽 선택지가 사라지고(황금 변환이 장신구로 Morph했다 되돌리며 엔진 배열을 지움) 절연 쪽은 남는다(DIAG).
