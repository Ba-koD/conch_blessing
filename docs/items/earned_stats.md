# Earned-stat items (Eternal Flame, Tyrfing, Sealed Demon Sword, Time = Power/Tear/Luck)

Binding project memory for this subject: user decisions, verbatim-copy rules, engine facts and bench cases. Read it before changing the subject and record new decisions here as rules, not history.

## Design and rules

- Gameplay intent is authoritative over existing implementation: Eternal Flame permanently earns +3 damage and +1 tears per curse removed per copy owned at that removal; later inventory changes must not revoke or recalculate an earned reward. Tyrfing earns +0.05 damage per kill per currently owned copy; every qualifying hit removes a fixed 50% of the accumulated total, with no copy-dependent loss mitigation. Inventory changes do not rescale past earnings; the bonus is inactive while unowned and its stored total returns on reacquisition. Reaching Sealed Demon Sword's evolution threshold converts every currently owned sword into the same number of Tyrfing copies, not just one sword; losing all swords preserves progress for reacquisition. Time = Power/Tear/Luck retain already-earned stats after being dropped; only additional growth stops. Each player earns and keeps their own, also through a character change; a hit pauses only that player.
- Sealed Demon Sword's processed enemy identities, kind/champion health baselines, and split budget belong to the actual room's saved state. Keep native ListIndex saves separate from StageAPI LevelRoom.PersistentData, and rebind on room entry/Continue/Hourglass instead of forgetting processed enemies. A health comparison is a documented fallback, not exact evidence that an NPC is an engine-created split child.

## EID copy rules

- Tyrfing's EID states the single-copy kill reward and fixed 50% hit loss. Omit stacking formulas and separate stacking explanations by user preference; the kill reward still scales with owned copies in gameplay.
