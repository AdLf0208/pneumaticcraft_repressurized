# PneumaticCraft slice 1 — content carry

> **Paths since the SDK format (0.2.0).** The carried files live at the package root —
> `assets/pneumaticcraft/…` and `data/…` — not under `content/`, and the root
> `horizon-mod.toml` is the only manifest (`content/horizon-mod.toml` is retired evidence).
> `tools/assemble_content.py` writes them there and reproduces all 77 files byte for byte.
> The retired copy is `../_shared/evidence/pneumaticcraft/retired-hnmod-0.1.0/content/`.

Built by `tools/assemble_content.py` from the pack jar
(`ports/_shared/licence-cache/pneumaticcraft-repressurized-8.2.24-mc1.21.1.jar`,
SHA-1 `bced402c…`, the file `licence-precheck.csv` records). Everything below comes out of that
jar; only the re-spellings 26.3 needs are made.

## Carried byte-for-byte (21 files)

| What | Jar path |
|---|---|
| blockstates | `assets/pneumaticcraft/blockstates/{flux_compressor,pneumatic_dynamo}.json` |
| block models | `assets/pneumaticcraft/models/block/{flux_compressor,pneumatic_dynamo}_{off,on}.json` |
| item models | `assets/pneumaticcraft/models/item/{flux_compressor,pneumatic_dynamo}.json` |
| textures | `assets/pneumaticcraft/textures/pnc_model/{flux_compressor,pneumatic_dynamo}_{off,on}.png` + the two `_on.png.mcmeta` |
| lang | `assets/pneumaticcraft/lang/en_us.json` (whole, 2,274 keys, 267 KB) |
| loot tables | `data/pneumaticcraft/loot_table/blocks/{flux_compressor,pneumatic_dynamo}.json` |
| tags | `data/minecraft/tags/block/mineable/pickaxe.json`, `…/needs_iron_tool.json` |

## Re-spelled for 26.3

1. **Model parent.** Both `_off` models name `neoforge:block/default` (a NeoForge model provider);
   Horizon's asset root has no `neoforge:` namespace, so the parent becomes
   `minecraft:block/block` (the vanilla `block/block` parent, which the prepared 26.3 root ships).
2. **Loot tables.** The jar's entry-level `conditions` list becomes one typed `"condition":
   {"type": "minecraft:survives_explosion"}` per pool (the 26.3 shape; the 1.21.1 plural list
   silently evaluates false). The `copy_name` / `copy_components` functions are removed: the
   components they name (`pneumaticcraft:air`, `:be_saved_rc`, `:upgrades`) are not registered by
   this slice.
3. **Item model definitions.** 26.3 reads `assets/<id>/items/<name>.json`:
   `{"model": {"type": "minecraft:model", "model": "pneumaticcraft:item/<name>"}}`, over the
   carried `models/item/<name>.json`.

## Written here (3 files + the manifest)

- **Block declarations** (`data/pneumaticcraft/horizon/block/`): a `minecraft:stone` template
  (full cube, `strength(3.0, 10.0)` = upstream's `defaultProps()`, metal sound, iron tool) with
  the declared state properties the blockstate JSON uses —
  `facing` 4 values for the compressor, 6 for the dynamo (upstream's coil is placed against the
  clicked face), and `active` (boolean, default false). 26.3 lets a block declare properties its
  template does not have, and these two blocks are not vanilla-shaped.
- **Creative tab** (`data/pneumaticcraft/horizon/creative_tab/pneumaticcraft.json`): upstream's
  `itemGroup.pneumaticcraft`.
- **`horizon-mod.toml`**: id `pneumaticcraft`, version `0.1.0` (the port's own version), API 0.2,
  `side = "both"`, capability `registries`.

## Slice 10 carry (2026-12-17): the tube junction

The junction is a normal block with one `axis` state property, so it is declared on the
`minecraft:stone` template (upstream's `defaultProps()`) with `axis` an enum of `x`/`y`/`z`,
default `y`. Carried from the jar by `tools/assemble_content.py`:

| What | Jar path |
|---|---|
| blockstate (three axis variants rotating the model) | `assets/pneumaticcraft/blockstates/tube_junction.json` |
| block model (the cross, Blockbench) | `assets/pneumaticcraft/models/block/tube_junction.json` |
| item model | `assets/pneumaticcraft/models/item/tube_junction.json` |
| texture | `assets/pneumaticcraft/textures/pnc_model/tube_junction.png` |
| loot table | `data/pneumaticcraft/loot_table/blocks/tube_junction.json` (the `copy_name`/`copy_components` functions removed as above) |

Written here: `data/pneumaticcraft/horizon/block/tube_junction.json` (the declaration),
`assets/pneumaticcraft/items/tube_junction.json` (the 26.3 item model definition) and the
creative-tab entry.

## Deliberately not carried

- **Recipes.** The jar's recipes name `pneumaticcraft:compressed_iron_gear`,
  `printed_circuit_board`, `turbine_rotor` and `advanced_pressure_tube`, none of which this slice
  ports. An unknown *item* ingredient fails the content check (an unknown *tag* would silently
  never match), so both recipes are left for the slice that brings the item chain. The blocks are
  reachable in creative and by `/give`.
- **Advancements** for the two blocks: they depend on the item chain above.
- **Patchouli book pages**, sounds, particles and the block entity renderers: not part of this
  slice; the block models are static like upstream's.

## Slice 2 — the three pressure tubes

Carried byte-for-byte from the same jar:

| What | Jar path |
|---|---|
| textures | `assets/pneumaticcraft/textures/pnc_model/{pressure_tube,reinforced_pressure_tube,advanced_pressure_tube}.png` |
| the arm a connected side draws, in the UP orientation | `assets/pneumaticcraft/models/block/{…}_connected.json` (4 elements, Blockbench) |
| the inventory model both item models parent | `assets/pneumaticcraft/models/block/pressure_tube_inv.json` |
| item models | `assets/pneumaticcraft/models/item/{…}.json` (parent `pressure_tube_inv` + a `pipe` texture override) |
| loot tables | `data/pneumaticcraft/loot_table/blocks/{…}.json` (re-spelt like the machines': one typed condition, no unregistered components) |

Written here:

1. **The face plate** (`{…}_collar.json`): the jar's one `pressure_tube_disconnected.json` — the
   4×4 plate a free side shows (`PressureTubeModelLoader` loads it as the "core" part) — its `pipe`
   and `particle` textures pointed at the tube it belongs to. Geometry unchanged.
2. **The blockstates** (`{…}.json`): a multipart of 12 selectors — for each of the six sides the
   arm when the boolean is `true` and the face plate when it is `false`, rotated exactly as
   `PressureTubeGeometry.ROTATIONS` rotates the parts (X180 down, X0 up, X90 north, X90/Y180 south,
   X90/Y270 west, X90/Y90 east). Upstream's single custom-loader blockstate cannot be ported (the
   pin has no custom model loader), so the same parts are assembled by the blockstate instead.
3. **The block declarations** (`data/pneumaticcraft/horizon/block/{…}.json`): the chorus plant's
   `PipeBlock` template with `connects_to: "#pneumaticcraft:pressure_tubes"` and
   `thickness: 4.0`, which is upstream's `CORE_SHAPE`/`ARM_CONNECTED` geometry (a 4-pixel core and
   arms); `occludes: false` = `defaultProps().noOcclusion()`. The six
   `down/up/north/south/east/west` booleans are the template's own.
4. **The tube tag** (`data/pneumaticcraft/tags/block/pressure_tubes.json`): the three tubes, which
   is what the engine's `PipeBlock` joins (a machine joins through its own pneumatic face, which
   the port sets on the block state).
5. **The item definitions** (`assets/pneumaticcraft/items/{…}.json`): the 26.3 `minecraft:model`
   shape, like the machines'.

The creative tab now lists the five blocks. `tools/assemble_content.py` writes all of it (and
rewrites `assets/`/`data/` from scratch, so it is reproducible).

## Size and hashes
The 0.1.0 content package was `content/pneumaticcraft.hmod` — 131,324 B, SHA-256
`0cae9fda259bc50b9a7e167636a38103d129b5ed4ead61e09a9b0ca2daf9f205`, 25 entries, `no code: content
only`, carried inside the `.hnmod` (the AE2 pattern). Both are retired evidence. The same 24 files
are now part of the one flat package, `pneumaticcraft.hmod` (0.2.0).

## Slice 6 - the safety-valve tube module

Carried byte-for-byte from the same jar:

| What | Jar path |
|---|---|
| item model | `assets/pneumaticcraft/models/item/safety_tube_module.json` |
| texture | `assets/pneumaticcraft/textures/pnc_model/modules/safety_valve.png` |

Written here:

1. **The 26.3 item definition** `assets/pneumaticcraft/items/safety_tube_module.json`
   (`{"model": {"type": "minecraft:model", "model": "pneumaticcraft:item/safety_tube_module"}}`).
2. **The item declaration** `data/pneumaticcraft/horizon/item/safety_tube_module.json`
   (the stick template - the module is a plain item, no block behind it) and a creative-tab
   entry.

The recipe and advancement are not carried (they need the item chain, as the machines'
recipes). `tools/assemble_content.py` reproduces every file; it now also reproduces the
wrench's carried files, which an earlier rerun would have deleted.

## Slices 7-9 - the pressure-gauge, regulator and flow-detector tube modules

Carried byte-for-byte from the same jar:

| What | Jar path |
|---|---|
| gauge item model + texture | `assets/pneumaticcraft/models/item/pressure_gauge_module.json`, `…/textures/pnc_model/modules/gauge_module.png` |
| regulator item model + texture | `assets/pneumaticcraft/models/item/regulator_tube_module.json`, `…/textures/pnc_model/modules/regulator.png` |
| flow-detector item model + texture | `assets/pneumaticcraft/models/item/flow_detector_module.json`, `…/textures/pnc_model/modules/flow_detector.png` |

Written here: each module's 26.3 item definition (`assets/pneumaticcraft/items/<name>.json`),
its `horizon/item` declaration (the stick template) and its creative-tab entry. No module
recipe is carried: the gauge's names `pneumaticcraft:pressure_gauge` (a later family) and
`c:dusts/redstone` (26.3 ships no `c` tags); the regulator's (`safety_tube_module` +
`pressure_tube`) is portable and left for a recipe slice; the flow detector's needs
`pneumaticcraft:turbine_blade`, which this port does not carry.

The file count is now 66 under `assets/` and `data/`; `tools/assemble_content.py` writes all of
them and prints the list.

## Slice 11 - the manometer

Carried byte-for-byte from the same jar:

| What | Jar path |
|---|---|
| item model | `assets/pneumaticcraft/models/item/manometer.json` |
| texture | `assets/pneumaticcraft/textures/item/manometer.png` |

Written here: the 26.3 item definition `assets/pneumaticcraft/items/manometer.json`, its
`horizon/item` declaration (the stick template - a plain item) and its creative-tab entry.

The item id is `pneumaticcraft:manometer`, not `pressure_gauge`: the jar registers
`ManometerItem` as `manometer`, while `pneumaticcraft:pressure_gauge` is the crafting component
the manometer and the gauge module are made from (`Pressure Gauge`, a plain item). That component
is not carried - it has no behaviour, and its recipe needs `c:ingots/compressed_iron` and
`c:ingots/copper`, tags 26.3 does not ship. The manometer's own recipe needs the air canister and
the pressure gauge, neither carried, so no recipe is carried either.

`tools/assemble_content.py` now writes **81** carried files (was 77).
