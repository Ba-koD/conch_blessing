# 십이지 set rules (`RAT` … `PIG`)

Binding project memory for this subject: user decisions, verbatim-copy rules, engine facts and bench cases. Read it before changing the subject and record new decisions here as rules, not history.

See also: `docs/zodiac_concepts.md` and the animal docs `rat.md`, `ox.md`, `tiger.md`, `rabbit.md`, `dragon.md`.

## Design and rules

- The 십이지 items (`RAT` … `PIG`) are Magic Conch upgrades of the vanilla zodiac items, each sign paired with the branch of the month whose 중기 it starts on (Capricorn starts at the winter solstice of 자월 … Sagittarius → 해); 자, 축, 인 and 진 are implemented. By user direction (2026-10-23) each takes its motif only from Korean folktales and myths or from the animal's meaning as a 띠 (진 is 날씨의 신, 신 재주의 신, 해 복의 신), never from Chinese classics such as Journey to the West (the zodiac's own origin tales shared across East Asia, such as the 십이지 race, are allowed because the zodiac is the set's foundation; user decision 2026-10-31), in Isaac's style, may drop its sign's effect entirely, must not read as a weaker copy of a vanilla item, and takes its chances, counts, durations and multipliers from its order (자 1 … 해 12), as 진 does with 5. The concepts, the vanilla sign effects and the open decisions live in `docs/zodiac_concepts.md`; keep design notes there, not as comments in `scripts/conch_blessing_items.lua`. Confirmed concepts are marked there; 자's player-facing copy is user-designated (2026-10-23): flavor text `손톱 먹은 쥐` and the EID line `나와 똑같은 캐릭터를 소환합니다.`, followed only by the standard REPENTOGON-required line (user decision 2026-10-24). Its lookalike is a real same-character player, so it relies on the per-player state rule in Save Data.
