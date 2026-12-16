# 자 (`RAT`)

Binding project memory for this subject: user decisions, verbatim-copy rules, engine facts and bench cases. Read it before changing the subject and record new decisions here as rules, not history.

## Design and rules

- 자 (`RAT`, Capricorn positive, `rat.lua`) follows the user's decisions of 2026-10-24. Each copy held feeds one rat a nail and makes one fake, with no cap beyond the engine's player slots (the user kept this on 2026-10-24 after seeing six fakes cost about 11 fps): a real player spawned with REPENTOGON `PlayerManager.SpawnCoPlayer2` and `Parent` set to the holder, the way Epiphany's First Page and Strawman make helpers, so the engine's own helper rules decide what it may pick up (do not add pickup code of our own) and the engine saves and restores it on Continue. It takes the holder's controller through `SetControllerIndex`, loses its starting loadout together with any temporary effect those starting items already switched on, gets the holder's passives as they are at that moment (never synced later; actives and Rat itself are not copied, and copies are not first pickups) and, for Eden and Tainted Eden, the holder's rolled base stats through REPENTOGON's Eden getters/setters, finishes REPENTOGON's post-level init first when the spawn left it unfinished (special weapons such as Azazel's, Lilith's and the Forgotten's come from it), keeps the shared coins/bombs/keys unchanged, and starts with the holder's health exactly as it is at that moment: every kind of heart in the holder's soul/black order, the Forgotten's Soul's hearts on the sub-player included, settled on the exact amounts for characters whose healing counts double (user decision 2026-10-24, replacing the single red heart of the first concept). Copy health only by differences (add what is missing first, take away what is extra last), never by emptying the body: innate low-health effects such as Eve's Whore of Babylon, which the item list does not show, would switch on in that empty moment and outlive it for the room. A two-body character's fake (Jacob & Esau, Tainted Forgotten) gets its second body from the engine, sometimes listed only after the spawn returns; a listed player whose twin is a fake is adopted into that fake's group on the next update and copies its own original (Esau from Esau). After that its health is its own. Copied revives (1UP and the like) work by the engine's rules: a fake has fallen only when it stays dead after `MC_TRIGGER_PLAYER_DEATH_POST_CHECK_REVIVES`, and a holder's real death after that callback (or their turning into a co-op ghost) takes their fakes too. Never remove a player inside the engine's death handling: the callback only marks it and the next update calls `PlayerManager.RemoveCoPlayer`. A fall empties that copy's place until the next floor (`GetFloorSave(holder).rat`); losing a copy removes a fallen place first, then the newest fake, without counting a fall, and a newly gained copy transforms at once. Fakes of a holder who left the run are removed without a fall. Each fake carries `GetRunSave(fake).ratFake = { owner, group }`, and the runtime list is rebuilt from those marks on every game start, room and reload; a fake whose save identity collides with another player's is removed before it is marked. Whenever a fake goes, a vanilla poof and the running rat the user approved (draft A, 2026-10-24: a small grey rat with the fingernail in its mouth) play. `resources/gfx/effects/conch_rat_run.png` is hand-finished 25x12 pixel art in the icon's palette (four run frames, owned by no generator; edit it directly) with `conch_rat_run.anm2`. It is drawn as a standalone sprite in `MC_POST_ROOM_RENDER_ENTITIES`, runs away from the holder for a second and a half and fades, uses no gameplay RNG, stays still while paused, and clears with the room, game exit and unload. Without REPENTOGON the item does nothing and reports that once. `cb test rat` covers it, and `cb test rat characters` (a fresh run as each of the 34 selectable characters; nobody's health is adjusted for the comparison: the fake must already have the original's exact hearts and the original's health must be what it was before the rat) checks that every fake matches its original in character, look, costumes, passives, familiars, stats, weapon, flight, kind of health and sub-player; real Continue, real co-op and the holder's true death stay outside the automatic bench.

## Bench cases

### 자 (쥐) 검사 (`cb test rat`)

`cb test rat`은 생명주기와 아래 경우를 각각 새 런에서 실행한다. 모든 경우가 REPENTOGON의
`PlayerManager.SpawnCoPlayer2`·`RemoveCoPlayer`와 사망 콜백을 요구하며, 없으면 첫 확인에서 SKIP한다.
가짜는 실제 플레이어이므로 검사는 플레이어 목록을 직접 세고, 정리 단계에서 남은 가짜를 모두 제거한다.

| 경우 | 확인하는 것 |
| --- | --- |
| `lifecycle` | 1개 → 2개 → 1개 → 0개 → 1개 → 0개마다 가짜 수 = 복사본 수, 다른 도우미 플레이어 없음. 가짜마다 캐릭터·컨트롤러·`Parent`·저장 식별자·패시브(슬픈 양파·바비 형제)·주인과 같은 체력, 액티브·장신구·쥐 없음. 공용 동전·폭탄·열쇠 그대로, 쓰러짐 0 |
| `fall` | 가짜를 `Kill()`로 쓰러뜨리면 사라지고 유령이 남지 않음, 그 자리에서 쥐가 달아남(모양은 LOOK), 이번 층 쓰러짐 1, 같은 방에 다시 들어가도 새 가짜 없음, 다음 층에서 새 가짜(주인과 같은 체력, 쓰러짐 0). DIAG로 누가 제거했는지(모드/엔진) 기록 |
| `snapshot` | 둔갑 뒤 주인이 얻거나 잃은 패시브가 가짜에게 반영되지 않음, 살아남은 가짜는 다음 층에서도 같은 개체·같은 패시브 |
| `revive` | 가짜가 복사된 1UP으로 엔진 규칙대로 되살아나고(1UP 소모, 쓰러짐 0), 다시 쓰러지면 그때 쓰러짐 1 |
| `holder_revive` | 1UP을 가진 주인이 죽었다 되살아나면 가짜는 그대로 |
| `copy_changes` | 2개 중 가짜 하나가 쓰러진 뒤 1개를 잃으면 쓰러진 자리가 먼저 빠져 남은 가짜 유지·쓰러짐 0, 다시 얻으면 새 가짜가 곧바로 생김 |
| `helper_pickups` | 가짜 자리에 놓인 카드·알약·장신구를 가짜가 줍지 않음(엔진의 `Parent` 도우미 규칙). 소울 하트는 DIAG로만 기록 |
| `perf` (이름으로만 실행, 측정) | 슬픈 양파·바비 형제·매기 누나·숟가락 구부리기·귀뚜라미 머리·수호천사를 든 아이작에게 분신 0·1·3·6명을 차례로 두고, 각각 150업데이트 동안 프레임 시간, 방의 개체 수, 이 모드 콜백의 업데이트당 시간과 가장 무거운 핸들러를 DIAG로 남긴다. 판정은 하지 않는다 |
| `characters` (`same_<캐릭터>` 34개) | 선택할 수 있는 모든 캐릭터(일반 17, 알트 17)로 새 런을 시작해 주인에게 슬픈 양파·바비 형제·숟가락 구부리기·귀뚜라미 머리와 자를 준 뒤, 가짜마다 같은 캐릭터의 원본과 비교: 캐릭터 종류·이름, 겉모습(스프라이트 시트·피부색), 의상(액티브·장신구 것 제외), 패시브, 길동무, 스탯 6종(에덴은 랜덤 기본 스탯까지), 무기 종류·비행, 체력 종류, 보조 플레이어. 누구의 체력도 따로 맞추지 않고, 가짜가 처음부터 본체와 하트 종류까지 똑같은 체력인지와 본체 체력이 자를 먹기 전과 같은지 검사한다. 제이콥과 에사우처럼 둘인 캐릭터는 각각 짝지어 본다 |

오프라인 `tests/test_rat.py`는 같은 생산 함수를 엔진 대역으로 검사한다: 순수 규칙(쓰러진 자리 정산,
원하는 가짜 수, 복사할 패시브, 하트 종류), 둔갑 내용, 복사본 증감, 쓰러짐과 다음 층, 되살아남, 유령,
주인의 실제 죽음과 부활, Continue·Lua 재로드 뒤 표식으로 다시 찾기, 주인이 떠난 가짜, 엔진이 직접 제거한
가짜, 층이 바뀌도록 정리되지 않은 가짜, 저장 식별자 충돌, REPENTOGON 없음, 게임 시작 전 무동작.

자동 검사 밖: 실제 저장 후 Continue(엔진의 가짜 복원과 `Parent` 유지), 사람 둘의 협동, 주인이 부활 없이
죽는 경우(런이 끝남, 오프라인만), 같은 조작으로 함께 움직이고 쏘는지, 폭탄·액티브 버튼, HUD, 둔갑·쓰러짐 연출은
직접 보고 확인한다. 달아나는 쥐의 그림·방향·흐려짐은 오프라인 검사(`tests/test_rat.py`의 그림 파일·프레임 검사 포함)와
`fall`의 LOOK으로 확인한다.
