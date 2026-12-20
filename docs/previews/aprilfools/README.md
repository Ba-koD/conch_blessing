# April Fools 3D

The current revision builds objects from physical components: skull and muzzle,
articulated limbs, a hollow spiral shell, diamond-section cutting blades,
wrapped cylindrical grips, a zipped transparent pouch with individual pills,
complete belt/crown bands, objective barrels and a shallow ceramic plate.
Side and rear surfaces are constructed interpretations of those objects.
Whole-sprite inflation is no longer part of the production pipeline.

Front silhouettes, proportions and markings are compared with the shipped
sprites. Original interior ink conforms to the first visible model surface;
it is not wrapped around hidden sides or stamped onto the back. Painted
highlights never drive geometry. Thin paper and architectural panels are
legitimate thin solids, with edges, reverse faces and preserved openings.
The pearl is a true sphere. Source registration and mesh density do not
by themselves establish exact 1:1 fidelity or a finished aesthetic result.

## Build and review

From the repository root (Python with Pillow, NumPy, SciPy and scikit-image):

```text
python docs/previews/aprilfools/build.py
python docs/previews/aprilfools/actors.py
python docs/previews/aprilfools/extras.py
python docs/previews/aprilfools/catalogue.py
python docs/previews/aprilfools/review.py
python docs/previews/aprilfools/inspection.py
python -m unittest discover -s tests -p test_april_fools.py -v
node tests/check_april_fools_review.cjs
```

`objects.py` owns component construction and geometry-conforming source ink.
`additions.py` constructs Seonnyeo, Jeon Woo-chi and Conch Debris; `new_actors.py`
uses the project's original Jeon Woo-chi animation score for feet, timing,
poses and light cues, rendering the figure, fan, talisman and smoke as meshes.
`recipes.py` supplies mesh helpers and the smaller all-around object recipes.
`build.py` exports GLB sources and 32-frame item turntables. `actors.py`
poses actual body parts into the original ANM2 crop rectangles, timing and
attachment coordinates. `extras.py` covers props, panels and effects.
Existing authored Jangseung entity art is retained. `models/` holds GLB 2.0
exports with materials and normals, importable into Blender or another DCC.
`review.html` embeds the real models and native PNGs. Drag to orbit, pause,
select an item or download its GLB; model and PNG rotations share one angle.

The camera elevation stays fixed while each item turns around its upright
axis. Paper/coins have thin profiles, while containers and anatomy have
substantial sides. `items.json` records each camera pitch, axis and any
uniform inset required to keep the complete turn inside the 32×32 canvas.
The native preview frames are the actual runtime PNGs.

To refresh only changed sources, pass item keys to `build.py` and relative
ANM2 paths to `actors.py`. Their manifests merge with existing rows and record
each rebuilt source PNG's SHA-256; the asset test reports a later source change.
Run `catalogue.py` and `review.py` afterward. `inspection.py key ...` produces
selected front/side/back comparisons and a native rotation GIF, in addition
to the all-frame inspection pages. No source icon, ANM2 or gameplay is changed.

The actual tool is this repository's Python mesh builder/software rasterizer,
**not Blender, an installed art skill, or a trained image model**. GLB carries
PBR material parameters; review lighting is an approximation. `fidelity.py`
is the rejected silhouette-volume experiment. It and `auto.py`, `relief.py`,
`sculpt.py`, `entities.py` and old `notused` outputs are not production inputs.
`models.py` supplies the item inventory and standalone ANM2 export helper only.

## Isaac integration

Isaac consumes PNG/ANM2 rather than GLB. Item turntables contain 32 views,
32×32 pixels each, with one turn per 64 gameplay updates (about 2.13 seconds).
The native layer's crop advances through the strip; the pedestal, shadow,
animation state, tint and visibility remain native. Entities use model-rendered
sheets with the existing poses and timing, and do not spin.

`Config.aprilFools3D` / MCM → General → **April Fools 3D**:

- **Auto (April 1)**: enabled on the PC's local April 1; the saved value stays auto.
- **Always ON**: preview on any date.
- **OFF**: originals even on April 1.

This optional mode needs REPENTOGON's [Sprite layer inspection](https://repentogon.com/Sprite.html)
and [LayerState crop offset](https://repentogon.com/LayerState.html). When a
capability is unavailable, retain original art (or a static render when only
crop adjustment is unavailable). No whole-mod dependency change is made.
It substitutes only allowlisted **visible sheet paths**, never a hidden
pickup's subtype. Disable/exit/unload restores borrowed sheets/crops without
overwriting a later foreign replacement. World actors, pedestals, drops,
mod-rendered companions, grip overlays, evolution previews and effects are
covered. Additive flashes, shadows and light filaments too thin to form a
solid retain their original light imagery. Native HUD surfaces whose sprites the engine does not expose retain
their normal icons; there is no unsafe ItemConfig/global texture mutation.

`coverage.json` lists every active source PNG, its runtime companion or the
reason to preserve it. Fonts, transparent controls, the drawing pixel, light
falloff, continuous beam textures and retired sheets stay unchanged. Engine
and third-party HUD surfaces require access to a visible sprite to switch.
Original PNGs remain intact. Only the runtime companions ship with the mod.

`upgrades.py` supplies the newer item assemblies, including the grip and mine
housing shared with `upgrade_sheets.py`. Run the latter directly to rebuild
the matching poses and HUD parts without re-rendering unrelated effects.
Then run `catalogue.py`. Each hammer pose uses its animation's pommel as the
rotation pivot. The storm sheets have separate socket coordinates. The
planted pose uses the blade pivot. Preserve the lightning cells, pickup
sparkles, glow masks, UI arrows and unknown marker in mixed sheets.
The review starts on Mjolnir. Open `review.html#landmine` or another item key
to select a specific model. The Node check compares the embedded files with
the exported assets and exercises controls with instrumented WebGL calls.
Use the native rotation pages from `inspection.py` for visual review.

## Verification boundary

Automated tests cover the calendar, on/off precedence, missing APIs, a full
turn, pause behaviour, hidden/foreign sprite protection, morphs, restore and
unload, complete asset coverage, sheet sizes and clipping, and the pearl's
radius, ink visibility on slanted paper, outward/closed primitive geometry,
orthographic depth interpolation and independence of anatomy from painted brightness. These are offline checks. PNG/ANM2 changes require a **full game
restart**; a Lua reload is insufficient. No engine screenshot or visual pass
has been claimed for this set.

A live AR Glasses check on 2026-11-11 caught a wrapper-identity failure:
`Entity:GetSprite()` returned a distinct userdata each time, so treating it
as the ownership key accumulated the strip phase until the crop was millions
of pixels outside the 1024px sheet. Entity-owned baselines now use the live
entity identity and an EntityPtr. A post-fix observation across 192 live
updates saw all 32 phases, three wraparounds and zero crop mismatches.
This verifies runtime coordinates, not a captured visual pass. The regression
also reacquires wrappers twice per tick, runs garbage collection, checks
restoration/foreign replacement and removed-owner reuse.

After restart, check Auto/On/Off in MCM, a pedestal for a complete turn, a blind
pedestal and reroll, both sizes of the crab with 0/1/2 trinkets, ox walking in
each direction and sleeping, doors and custom effects. Check room/continue,
pause and exit. Run `cb test locale` for the new menu strings. The user
performs these in-game actions; this project forbids UI automation.
