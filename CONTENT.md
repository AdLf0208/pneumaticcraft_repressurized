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

## Slice 12 - the charging station and the air canister

Carried byte-for-byte from the same jar:

| What | Jar path |
|---|---|
| block model | `assets/pneumaticcraft/models/block/charging_station.json` |
| item models | `assets/pneumaticcraft/models/item/charging_station.json`, `.../air_canister.json` |
| textures | `assets/pneumaticcraft/textures/pnc_model/charging_station.png`, `.../item/air_canister.png` |
| loot table | `data/pneumaticcraft/loot_table/blocks/charging_station.json` |

Written here: the station's blockstate (the jar's multipart with the `charge_pad` variants
dropped - the pad is the dispenser upgrade's model and that upgrade is not carried), its
`horizon/block` declaration (a stone template with the horizontal `facing` state only), its
26.3 item definition and creative-tab entry; the canister's 26.3 item definition, its
`horizon/item` declaration (the stick template) and its creative-tab entry.

No recipe is carried for either: the station's needs `pneumaticcraft:air_canister` (carried only
as an item now) plus compressed-iron parts, and the canister's needs the compressed-iron chain,
none of which this port ships.

`tools/assemble_content.py` now writes **92** carried files (was 81).

## Slice 15 - the dispenser upgrade's charge pad

Carried byte-for-byte from the same jar:

| What | Jar path |
|---|---|
| charge pad block model | `assets/pneumaticcraft/models/block/charge_pad.json` |
| dispenser upgrade face | `assets/pneumaticcraft/textures/item/upgrades/dispenser.png` |

Written here: the station's `charge_pad` boolean state (its blockstate now keeps the jar's
pad multipart variants, rotated per `facing`, which slice 12 had dropped), the dispenser
upgrade's 26.3 item definition, its `horizon/item` declaration (the stick template) and its
creative-tab entry. The upgrade's item model reuses the shared upgrade frame
(`upgrade_layer0.png`) with the dispenser face.

`tools/assemble_content.py` now writes **102** carried files (was 97).

## Slice 16 - the heat pipe and the heat sink

Carried byte-for-byte from the same jar:

| What | Jar path |
|---|---|
| heat pipe blockstate | `assets/pneumaticcraft/blockstates/heat_pipe.json` |
| heat pipe parts | `assets/pneumaticcraft/models/block/heat_pipe_{center,side}.json` |
| heat pipe texture | `assets/pneumaticcraft/textures/pnc_model/heat_pipe.png` |
| heat pipe item model | `assets/pneumaticcraft/models/item/heat_pipe.json` |
| heat sink blockstate | `assets/pneumaticcraft/blockstates/heat_sink.json` |
| heat sink model | `assets/pneumaticcraft/models/block/heat_sink.json` |
| heat sink texture | `assets/pneumaticcraft/textures/pnc_model/heatsink.png` |
| heat sink item model | `assets/pneumaticcraft/models/item/heat_sink.json` |
| loot tables | `data/pneumaticcraft/loot_table/blocks/heat_{pipe,sink}.json` |

Written here: the two `horizon/block` declarations (the pipe a stone template with the six
`down/up/north/south/east/west` booleans, the `occludes` property the tubes also declare, and a
64-entry shape table of the core plus one 4-px arm per connected side; the sink a stone
template with the six-way `facing` and its 8-px slab), their 26.3 item definitions and
creative-tab entries. The loot tables lose their `copy_name`/`copy_components` functions like
every other carried one (the `pneumaticcraft:upgrades` component is not registered).

Not carried: the recipes (`heat_pipe` needs `thermal_lagging` and the
`#pneumaticcraft:heat_pipe_conductors` tag, `heat_sink` needs `compressed_iron` and copper
ingots - none ported), the `heat_pipe_conductors` item tag (only the recipe reads it), and
`heat_pipe_end.png` (no carried model references it).

`tools/assemble_content.py` now writes **117** carried files (was 102).

## Slice 17 - the vortex tube

Carried byte-for-byte from the same jar:

| What | Jar path |
|---|---|
| blockstate (the facing rotations plus the six tube arms) | `assets/pneumaticcraft/blockstates/vortex_tube.json` |
| block model (Blockbench) | `assets/pneumaticcraft/models/block/vortex_tube.json` |
| texture | `assets/pneumaticcraft/textures/pnc_model/vortex_tube.png` |
| item model | `assets/pneumaticcraft/models/item/vortex_tube.json` |
| loot table | `data/pneumaticcraft/loot_table/blocks/vortex_tube.json` (the functions removed as above) |

Written here: the `horizon/block` declaration (a stone template with the six-way `facing` and the six connection booleans its blockstate draws the tube arms from; the block's 44-box voxel shape is over the declaration's 16-box limit, so the template's full cube stays), the 26.3 item definition and a creative-tab entry.

Not carried: the recipe (it needs compressed-iron parts and a pressure tube, which the item chain does not port yet).

`tools/assemble_content.py` now writes **124** carried files (was 117).

## Slice 18 - the thermal compressor

Carried byte-for-byte from the same jar:

| What | Jar path |
|---|---|
| blockstate (the single static variant) | `assets/pneumaticcraft/blockstates/thermal_compressor.json` |
| block model (Blockbench) | `assets/pneumaticcraft/models/block/thermal_compressor.json` |
| texture | `assets/pneumaticcraft/textures/pnc_model/thermal_compressor.png` |
| the generic frame the model also draws | `assets/pneumaticcraft/textures/block/generic/frame.png` |
| item model | `assets/pneumaticcraft/models/item/thermal_compressor.json` |
| loot table | `data/pneumaticcraft/loot_table/blocks/thermal_compressor.json` (the functions removed as above) |

Written here: the `horizon/block` declaration (a stone template with no state property of its own - upstream's blockstate is the single `""` variant, only waterlogging is added, and its 19-box voxel shape is over the declaration's 16-box limit so the template's full cube stays), the 26.3 item definition and a creative-tab entry.

Not carried: the recipe (it needs an air compressor, compressed iron and a pressure tube, which the item chain does not port yet).

`tools/assemble_content.py` now writes **132** carried files (was 124).

## Slice 19 - the refinery

Carried byte-for-byte from the same jar:

| What | Jar path |
|---|---|
| controller blockstate (the facing rotations) | `assets/pneumaticcraft/blockstates/refinery.json` |
| output blockstate (the facing rotations) | `assets/pneumaticcraft/blockstates/refinery_output.json` |
| controller block model (Blockbench) | `assets/pneumaticcraft/models/block/refinery.json` |
| output block model (Blockbench) | `assets/pneumaticcraft/models/block/refinery_output.json` |
| texture (both models draw it) | `assets/pneumaticcraft/textures/pnc_model/refinery.png` |
| item models | `assets/pneumaticcraft/models/item/refinery{,_output}.json` |
| loot tables | `data/pneumaticcraft/loot_table/blocks/refinery{,_output}.json` (the functions removed as above) |

Written here: the two `horizon/block` declarations (a stone template each with the four-way
horizontal `facing`; both voxel shapes - 34 boxes for the controller, 33 for the output - are over
the declaration's 16-box limit, so the template's full cube stays), their 26.3 item definitions
and creative-tab entries.

Not carried: the crafting recipes (the refinery needs a small tank and reinforced stone slabs,
the output glass and a diamond - none of those item chains are ported), and the refining recipe
JSONs (`data/pneumaticcraft/recipe/refinery/oil_{2,3,4}.json`): their `pneumaticcraft:refinery`
recipe type is Java code the pin has no serializer for, so the three recipes live in the Rust
rule table (`src/refinery.rs`) with their exact values, and the `c:crude_oil` tag is matched by
its member (`pneumaticcraft:oil`).

`tools/assemble_content.py` now writes **145** carried files (was 132).

## Slice 20 - the thermopneumatic processing plant

| Kind | File |
|---|---|
| blockstate (the four facing rotations) | `assets/pneumaticcraft/blockstates/thermopneumatic_processing_plant.json` |
| block model (Blockbench) | `assets/pneumaticcraft/models/block/thermopneumatic_processing_plant.json` |
| texture | `assets/pneumaticcraft/textures/pnc_model/thermopneumatic_processing_plant.png` |
| item model | `assets/pneumaticcraft/models/item/thermopneumatic_processing_plant.json` |
| loot table | `data/pneumaticcraft/loot_table/blocks/thermopneumatic_processing_plant.json` (the functions removed as above) |

Written here: the `horizon/block` declaration (a stone template with the four-way horizontal
`facing`; the block's 34-box voxel shape is over the declaration's 16-box limit, so the
template's full cube stays), the 26.3 item definition and the creative-tab entry.

Not carried: the crafting recipe (it needs compressed iron and a printed circuit board, none
of that item chain is ported), and the 24 `thermo_plant` recipe JSONs
(`data/pneumaticcraft/recipe/thermo_plant/*.json`): their `pneumaticcraft:thermo_plant` recipe
type is Java code the pin has no serializer for, so the recipes live in the Rust rule table
(`src/thermopneumatic.rs`) with their exact values, and each tag is matched by the members the
jar carries for it (e.g. `c:lpg` -> `pneumaticcraft:lpg`).

`tools/assemble_content.py` now writes **152** carried files (was 145).

## Slice 21 - the fluid mixer

| Kind | File |
|---|---|
| blockstate (facing rotations + the four tube arms) | `assets/pneumaticcraft/blockstates/fluid_mixer.json` |
| block model (Blockbench) | `assets/pneumaticcraft/models/block/fluid_mixer.json` |
| texture | `assets/pneumaticcraft/textures/pnc_model/fluid_mixer.png` |
| item model | `assets/pneumaticcraft/models/item/fluid_mixer.json` |
| loot table | `data/pneumaticcraft/loot_table/blocks/fluid_mixer.json` (the functions removed as above) |
| glycerol item model + texture | `assets/pneumaticcraft/models/item/glycerol.json`, `assets/pneumaticcraft/textures/item/glycerol.png` |

Written here: the `horizon/block` declaration (a stone template with the four-way horizontal
`facing` plus the four tube-connection booleans the blockstate draws arms from; the block's
48-box voxel shape is over the declaration's 16-box limit, so the template's full cube stays),
the 26.3 item definitions (the mixer and glycerol) and the creative-tab entries.

Not carried: the crafting recipe (it needs `turbine_rotor`, `small_tank` and
`reinforced_brick_wall`, none ported), and the two `fluid_mixer` recipe JSONs
(`data/pneumaticcraft/recipe/fluid_mixer/*.json`): their `pneumaticcraft:fluid_mixer` recipe
type is Java code the pin has no serializer for, so the recipes live in the Rust rule table
(`src/fluid_mixer.rs`) with their exact values, and each tag is matched by the members the jar
carries for it (`c:plantoil` -> `pneumaticcraft:vegetable_oil`, `c:ethanol` ->
`pneumaticcraft:ethanol`).

`tools/assemble_content.py` now writes **163** carried files (was 152).
