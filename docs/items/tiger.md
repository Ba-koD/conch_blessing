# 인 (`TIGER`)

Binding project memory for this subject: user decisions, verbatim-copy rules, engine facts and bench cases. Read it before changing the subject and record new decisions here as rules, not history.

## Design and rules

- 인 (`TIGER`, Pisces positive, `tiger.lua`) follows the user's decisions of 2026-10-31, which replace the roar concept. Its Korean EID is user-designated copy, kept verbatim and translated line for line into English and 우리말, with no REPENTOGON line because the item uses only the base API: '적을 죽이면 1/3 확률로 창귀가 생성됩니다.', '창귀는 내 데미지의 3배로 적에게 날아가 폭발합니다.', '창귀에 맞은 적은 3초간 공포에 걸립니다.' (flavor text 산군; 우리말 산의 임금). A kill is the holder's when the enemy died from damage (`MC_POST_ENTITY_KILL` reports HP at or below 0; a direct `Kill()` keeps its HP, measured 2026-10-31) and the last hit it took, read in `MC_ENTITY_TAKE_DMG` at LATE priority, traces to that living player through `DamageProvenance`. Only monsters count (`EnemyUtils`), and each death rolls once, 1/3 per copy that player holds, on their own Tiger collectible RNG (three copies make it certain). A kill by a 창귀 is the holder's kill too, so 창귀 chain (user decision 2026-10-31): the Tiger proc lineage deliberately does not block its own kill roll, which stays bounded because every 창귀 needs a new death. The 창귀 is the vanilla Purgatory soul (1000.189.1) spawned where the enemy died with the holder as its spawner, so the engine raises it, picks its enemy and flies it. It bursts into Ghost Bombs' explosion (1000.144.1), which ticks twice the player's damage up to four times with no damage source (measured with the manual `cb test tiger ghost_native`); every tick of an explosion claimed from our 창귀 is cancelled at EARLY priority, and the first one on each enemy becomes one hit of 3x the holder's damage with the explosion as source (so its kills and other items' hit effects trace back to the holder), then 90 updates of fear for monsters. The engine still decides what the explosion reaches. `M.adoptSoul(soul, player, { damage, fear, procKey })` hands another module's Purgatory soul to the same handling with a fixed hit and no fear (Landmine's Ghost Bombs ghost, half the mine's damage). Nothing is saved; runtime records clear with the room. `cb test tiger` covers the lifecycle, kill_proc, other_kills, explosion (actual HP), chain and odds; the exact odds go through `rng_report.py` and `cb test rng`.

## Bench cases

### 인 (호랑이) 검사 (`cb test tiger`)

`cb test tiger`는 생명주기와 아래 경우를 각각 새 런에서 실행한다. 처치는 모두 엔진의 실제 피해 경로를 지나는 치명타이고,
창귀는 엔진의 Purgatory 혼(1000.189.1)이며, 폭발은 적의 실제 HP로 잰다.

| 경우 | 확인하는 것 |
| --- | --- |
| `lifecycle` | 1개 → 2개 → 1개 → 0개 → 1개 → 0개마다 처치 확률이 개수 × 1/3(최대 1), 0개일 때 실제 처치로 창귀·굴림이 없음 |
| `kill_proc` | 3개를 들고 실제 치명타로 적을 죽이면(엔진의 죽음 증거를 따로 확인) 그 자리에서 내 창귀가 정확히 1마리, 굴림 1번에 확률 100% |
| `other_kills` | 3개를 들고: 다른 적의 피해, 출처 없는 피해, 내가 때린 적의 직접 `Kill()`(HP가 남은 죽음)은 창귀를 만들지 않고 굴리지도 않음. 같은 런에서 내 처치는 1마리를 만듦(대조) |
| `explosion` | 남은 적 하나에게 창귀가 날아가 터지면 그 적의 HP가 정확히 공격력 × 3만큼 한 번 줄어듦(바닐라 폭발의 2배 틱 4번은 모두 취소), 공포가 걸리고 2.5초 뒤에도 걸려 있다가 3초쯤 풀림. 날아가 터지는 모습은 LOOK |
| `chain` | 첫 창귀의 폭발이 두 번째 적(HP = 공격력 × 2)을 죽이면(HP 0 이하) 그 처치로 다음 창귀가 생겨 마지막 적을 공격력 × 3만큼 때림 |
| `odds` | 복사본 1·2·3개로 각각 적 36마리를 한꺼번에 죽여 굴림 36번: 1개 4–20마리, 2개 16–32마리(1/3·2/3의 3σ), 3개 36마리. 정확한 확률은 `cb test rng` |
| `ghost_native` | 측정 전용(이름으로만 실행): 아이템 없이 바닐라 혼을 플레이어가 소환했을 때의 비행·폭발 틱(출처 없음, 공격력 2배, 폭발의 0·3·8·13프레임)과 치명타·직접 `Kill()`의 콜백 순서와 HP를 DIAG로 기록 |

오프라인 `tests/test_tiger.py`는 같은 생산 함수를 엔진 대역으로 검사한다: 확률(0개 0, 개수당 1/3, 3개부터 1, 굴림은 확률 미만일 때만),
내 처치 한 번에 창귀 1마리(죽은 자리, 소환자는 보유자, 혈통에 인의 열쇠), 한 죽음에 굴림 한 번, 보유자 각자의 개수로 굴림, 협동의 비보유자는 굴리지 않음,
남의 처치·출처 없는 피해·직접 `Kill()`·아군·가구·죽은 보유자는 없음, 마지막 타격이 처치를 정함(내 눈물도 내 것), 폭발은 주인의 창귀가 가까이서 터졌을 때만 잡음,
출처·플래그가 없고 양이 맞으며 가까운 틱만 취소하고 적마다 공격력 × 3을 한 번(폭발이 출처), 몬스터에게 90업데이트 공포, 취소한 틱은 마지막 타격으로 남기지 않음,
창귀의 처치로 다음 창귀, 초기화, 콜백 우선순위·필터, 레지스트리·EID 문구·REPENTOGON 줄 없음.

자동 검사 밖: 혼이 어느 적을 고르는지(엔진), 폭발이 닿는 범위(엔진), 협동에서 두 보유자, 실제 Continue는 직접 보고 확인한다.
