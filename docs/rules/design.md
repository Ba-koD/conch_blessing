# Item design rules

Read before pitching an item idea, choosing what a new item does, or changing an item's balance.

Part of the documentation tiers described in `AGENTS.md`; record new rules of this kind here.

## Choosing an item

- Start from a play need, not a theme (user direction): the model is 선녀, Succubus's upgrade that keeps the role but gives fire rate instead of damage, so it shines when tears are the shortfall. Prefer upgrades of vanilla items that cover a different need than the original, or work differently and change how a run plays. The neutral answer suits sidegrades.
- Pitch in that order: the play situation and the original item's shortfall, then the upgrade and how it changes play. Theme, folklore and flavour may dress an idea but do not lead it.
- Offer only Magic Conch origin slots that are free: search `origin =` in `scripts/conch_blessing_items.lua`. Each `(origin, flag)` slot holds one result.
- No count limits or safety caps against what players do to themselves (user rule, said while reworking Landmine: give the thrill, the player is responsible). Balance through the base numbers instead.
- Runes belong to one of this mod's items (Thurisaz is Kronos's, Uruz Tyrfing's, Gebo Cereal's): a rune gives that item's own effect or reward for a while, fits the item closely, and never grants the item itself. Ask which item a new rune belongs to when the request does not say.
- Themed sets keep their own rules: the 십이지 items use Korean folktales only and the animal's number for chances, counts and durations (`docs/items/zodiac.md`, `docs/zodiac_concepts.md`).
- Idea backlogs, read when proposing: `docs/korean_item_ideas.md`, `docs/zodiac_concepts.md`, `docs/tartarus_actives.md`. Parked or on-hold ideas there stay parked until the user asks.

## Settling a design

- Resolve every unchosen gameplay or player-text decision that materially affects the result (`docs/workflows/new_item.md` step 0). Apply established user decisions and explicit values directly. Reversing a recorded decision follows `docs/workflows/change_item.md`.
- Show choices the user must judge by eye or ear as a preview they can compare (art concepts, markers, sounds, motion), and implement only the one they pick.
- Record the user's decisions in `docs/items/<key>.md` as rules, in their words where they designated wording.
