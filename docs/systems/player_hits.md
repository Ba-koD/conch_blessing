# Player hits (`scripts/lib/player_hits.lua`)

Which damage counts as the player being hit, and how hit-reacting items register, show and recover.

Binding project memory for this subject: user decisions, verbatim-copy rules, engine facts and bench cases. Read it before changing the subject and record new decisions here as rules, not history.

## How a handler works

- `Hits.register(key, handler)` hands every damage a player takes to every registered handler as `handler(_, entity, amount, flags, source, countdown)`; the dispatcher does not filter. Each handler first checks `Hits.counts(flags)` (self-damage and Sacrifice Room spikes are not hits), that this player is alive and holds the item, and only then acts.
- A trinket handler reads its strength from `TrinketUtils.getMultiplier(player, id)` (held, smelted, golden, Mom's Box) instead of `HasTrinket`.
- It returns `true` when it counted the hit (its own icon shows above the head), a list of ItemData keys to show instead, or nothing.
- An item that only registers here calls no REPENTOGON API itself, so its EID carries no REPENTOGON phrase; the module's base-game fallback (counting before damage is final) is the accepted limit. An item that also calls a REPENTOGON-only API follows `docs/rules/text.md`.
- `Hits.show(player, keys)` also displays the red rising icon for an expiring effect. Pocket keys resolve their own registered sprite in `PocketData` (Uruz).
- An item whose condition lasts the floor and breaks on any hit declares `Hits.watchFloor(key)`; one whose growth pauses calls `Hits.recover(player, keys)` when it resumes (the green reverse animation).

## The hit rule

- Every item that reacts to the player being hit (F-/C-/B- evolution, A- demotion, the Time = series and Time = Money penalties, Tyrfing's loss and Two Faced Penny's payout) registers its handler with `scripts/lib/player_hits.lua` instead of its own damage callback. User rule (2026-10-21): every damage the player really takes is a hit except self-damage, and Sacrifice Room spikes are never a hit. Self-damage is what the engine marks as such (`DAMAGE_NO_PENALTIES`, `DAMAGE_FAKE`, `DAMAGE_IV_BAG`, `DAMAGE_RED_HEARTS`, `DAMAGE_DEVIL`, `DAMAGE_CURSED_DOOR`); never classify by source entity type or magic flag values (the old classifier ignored damage from effects, grid hazards or no source unless it carried one of a few flags). Measured in game: enemy projectiles, creep (`ACID`), fireplaces (`FIRE`), spikes and the player's own bombs are hits; Razor Blade, IV Bag and the Blood Donation Machine carry `RED_HEARTS`, and Sacrifice Room spikes carry `NO_PENALTIES`. A Holy Mantle block never reaches the damage callbacks, so it is not a hit. With REPENTOGON only damage that landed (`MC_POST_ENTITY_TAKE_DMG`) counts, so a hit another mod or Kronos cancels is not one; the base fallback counts before damage is final. A handler returns whether it counted the hit, and the module shows those items' icons small above the player's head for one second (user request, 2026-10-21) so the player can see the hit registered; the icons are cosmetic and clear on room change and game exit. When such an item starts working again, its icon plays the hit's animation backwards in green (user decision 2026-11-13): it fades in above the head, comes down and sinks in, with a faint green throughout and a green flash at the end. The Time = series call `Hits.recover` when their pause ends and growth resumes; items whose condition lasts the floor and breaks on any hit while held (Two Faced Penny, F-/C-/B-, Wrong Answer Note) declare `Hits.watchFloor(key)` and recover on the next floor's first update for every player who broke them and still holds them, a continued run reporting a broken floor from its save through `Hits.markBroken`. Items with no moment of starting again (Time = Money's penalty, A- demotion, Tyrfing's loss) show none. Kronos's absorbed-familiar hurt effects keep their own vanilla-familiar semantics. The F-/C-/B- floor no-hit flag is per player (`GetFloorSave(player).minusChainHit`), so Continue keeps an earlier hit; it is read in SaveManager's `PRE_FLOOR_DATA_RESET`, because SaveManager clears floor saves in its own early `MC_POST_NEW_LEVEL`, and evolution does nothing before game start. Evolution and demotion re-read the trinket slots after each removal. A smelted (흡수한) trinket is fixed for good (user rule, 2026-10-23): only carried copies change, so a hit never demotes a smelted A- and a no-hit floor never evolves a smelted F-/C-/B-. `cb test two_faced_penny hit_kinds` measures each engine damage source and `hit_icons` checks every holder.

## Bench cases

#### 공통 피격 판정 (2026-10-21)

피격에 반응하는 아이템(F -·C -·B - 진화, A - 강등, 시간 = 힘·연사·행운 정지, 시간 = 돈 감소, 티르핑 손실, 양면 동전 보상)은 모두 `scripts/lib/player_hits.lua`의 한 규칙과 한 감지기를 쓴다.
사용자 규칙: **자해 피해가 아니면 모두 피격, 희생방 가시는 피격이 아니다.** 자해는 엔진이 표시한 것이다: `NO_PENALTIES`, `FAKE`, `IV_BAG`, `RED_HEARTS`, `DEVIL`, `CURSED_DOOR`.
REPENTOGON에서는 실제로 들어간 피해(`MC_POST_ENTITY_TAKE_DMG`)만 센다. 다른 모드나 크로노스가 취소한 공격은 피격이 아니다.
아이템이 피격으로 처리하면 머리 위에 그 아이템 아이콘이 작게 1초 떴다가 사라진다. 여러 아이템이면 나란히 뜬다.
크로노스가 흡수한 펫의 피격 반응은 바닐라 펫 동작을 따르므로 이 규칙에 넣지 않았다.

`cb test two_faced_penny hit_kinds` 실측 (21 PASS / 0 FAIL):

| 피해원 | 엔진 플래그 / 출처 | 판정 | 층 보상 |
| --- | --- | --- | --- |
| 적 탄환 | 없음 / 탄환(9) | 피격 | 없음 |
| 적 장판 (빨간 장판) | `ACID` / 효과(1000) | 피격 | 없음 |
| 모닥불 | `FIRE` / 모닥불(33) | 피격 | 없음 |
| 일반 방 가시 | `SPIKES` / 없음 | 피격 | 없음 |
| 내 폭탄 | `EXPLOSION`·`IGNORE_ARMOR` / 폭탄(4) | 피격 | 없음 |
| 면도날 | `INVINCIBLE`·`RED_HEARTS` | 자해 | 지급 |
| IV 백 | `INVINCIBLE`·`IV_BAG`·`RED_HEARTS` | 자해 | 지급 |
| 헌혈 기계 | `RED_HEARTS` / 슬롯(6) | 자해 | 지급 |
| 희생방 가시 | `NO_PENALTIES`·`SPIKES` | 피격 아님 | 지급 |
| 다른 모드가 취소한 공격 | 피해 전 콜백만, 실제 피해 없음 | 피격 아님 | 지급 |
| 홀리 맨틀로 막힘 | 피해 콜백 자체가 오지 않음 | 피격 아님 | 지급 |

예전 판정은 출처 엔티티 종류와 몇 가지 플래그(가시·산성·폭발·TNT·구덩이)로 세었고, 그 밖의 효과·그리드·출처 없는 피해는 자해로 넘겼다. 실제 피해가 아니어도(취소된 공격) 셌다.
저주방 문(`CURSED_DOOR`)은 벤치로 일으키지 못해 규칙으로만 자해로 둔다.
공통 판정으로 옮긴 뒤 다른 피격 아이템의 기존 전체 검사도 게임에서 다시 실행했다: F - 40, C - 40, B - 40, A - 32, 시간 = 힘 39, 시간 = 연사 39, 시간 = 행운 39, 시간 = 돈 42, 티르핑 50 PASS, 모두 FAIL·SKIP 0.
`tests/test_player_hits.py`가 규칙·분배·아이콘(머리 위 위치, 1초, 같은 업데이트 합치기, 물 반사 제외, 방 이동 초기화, 그림 없음 1회 보고)을 검사한다. 아이콘의 실제 모습은 화면 확인(LOOK)이 필요하다.

실제 Continue는 벤치로 일으킬 수 없다. `tests/test_penny_and_choice.py`가 런 저장을 디스크 대신 두고 Continue·모래시계·게임 시작 전 콜백을 검사한다(통과). 게임에서는 동전 → 아이템 A → 저장 후 종료 → 이어하기 → 아이템 B → 다음 층으로 A만 늘어나는지 확인해야 한다. **아직 미실행**이다.
