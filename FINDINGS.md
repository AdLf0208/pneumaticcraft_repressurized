# PneumaticCraft: Repressurized — slice 1 findings

Source of truth: the pack jar
`ports/_shared/licence-cache/pneumaticcraft-repressurized-8.2.24-mc1.21.1.jar`
(SHA-1 `bced402c1224d948554b1e8fcca2aa002c00864f`, SHA-256
`03fa26883002b4252ec669a277b6fecf3367284e333a2165178fd236056f0b15`, 11,885,688 B,
5,679 entries, built 2026-10-29) and the upstream repository
<https://github.com/TeamPneumatic/pnc-repressurized> (`1.21` branch, HEAD
`00b2c5fc1f995d338e9a99c761c9d72bb3fe2b67`, 2026-11-08, release 8.2.25).
The jar is 8.2.24, one patch release behind HEAD; the classes read below are
byte-identical between 8.2.24 and 8.2.25 except the pressure-gauge fix noted in
the changelog, which this slice does not touch.

## Licence (read from the jar, not the source map)

`META-INF/neoforge.mods.toml` carries `license="GNU GPLv3"`. The source map row
says `LGPL-2.1-only`; **the artefact wins** — this is **GPL-3.0-only, licence
rank 1 (copyleft, publishable with complete source)**. The upstream tree ships
the full GPLv3 text at `LICENSE` (701 lines) and the API's LGPL at
`COPYING.LESSER` (181 lines); both are copied into this port unchanged, and the
port's own source is here in full. Publishing still needs maintainer approval
(ARCHITECTURE.md §8).

## Jar inventory (what is actually in it)

5,679 entries. Content registries:

| kind | files | kind | files |
|---|---:|---|---:|
| `data/pneumaticcraft/recipe` | 459 | `assets/pneumaticcraft/blockstates` | 171 |
| `data/pneumaticcraft/advancement` | 366 | `models` | 532 |
| `data/pneumaticcraft/loot_table` | 160 | `textures` | 574 |
| `tags` | 79 | `lang` (7 files, en_us 2,274 keys) | 7 |
| `worldgen` | 12 | `sounds` | 35 |
| `structure` | 9 | `patchouli_books` | 759 |

The 171 blockstates are the mod's machine list. Families visible in the jar:
pressure generation (`air_compressor`, `advanced_air_compressor`,
`electric_compressor`, `electrostatic_compressor`, `flux_compressor`,
`liquid_compressor`, `advanced_liquid_compressor`, `solar_compressor`,
`thermal_compressor`, `creative_compressor`, `manual_compressor`,
`vacuum_pump`), air transport (`pressure_tube`, `advanced_pressure_tube`,
`reinforced_pressure_tube`, `tube_junction`), heat (`heat_pipe`, `heat_sink`,
`thermal_lagging`, `vortex_tube`, `compressed_iron_block`), processing
(`refinery`, `refinery_output`, `thermopneumatic_processing_plant`,
`fluid_mixer`, `assembly_*`), storage (`small_tank` … `huge_tank`,
`omnidirectional_hopper`, `liquid_hopper`, `smart_chest`, `reinforced_chest`),
mobility (`elevator_base`, `elevator_frame`, `elevator_caller`,
`pneumatic_door`), drones (`drone_interface`, `drone_redstone_emitter`,
`programmable_controller`, `programmer`), weapons/utility (`air_cannon`,
`sentry_turret`, `vacuum_trap`, `charging_station`, `aerial_interface`,
`security_station`, `universal_sensor`, `uv_light_box`, `spawner_extractor`,
`pressurized_spawner`, `tag_workbench`, …). Decoration/energy: `pneumatic_dynamo`,
`pneumatic_generator`, `kerosene_lamp`, plastic/reinforced brick sets and 32
wall-lamp variants.

## Why slice 1 is the FE ↔ air conversion pair

PneumaticCraft is compressed air, and **every air machine is inert without a
pressure network**: `MachineAirHandler.tick` vents a block whose connectable
face reaches no other air handler (`handleAirLeak`: `(int)(pressure * 40) + 20`
mL a tick, `PneumaticValues.AIR_LEAK_FACTOR = 40`). A lone compressor therefore
never accumulates air — measured in the model and the e2e control leg. Porting
the tube network first (six-sided connection state, volume aggregation,
dispersion, modules, camouflage: `PressureTubeBlock` 446 lines +
`PressureTubeBlockEntity` 441) is the biggest piece of the mod, not the
smallest.

The smallest honest loop is the two machines that bracket the air system and
are **complete against each other**: `flux_compressor` turns FE into air and
`pneumatic_dynamo` turns air back into FE. Two air-capable block entities face
to face are a valid PneumaticCraft pressure connection (machines disperse
directly; tubes are one way to connect, not the only one), so this slice is
end-to-end: FE in → air → FE out, with only the mod's own numbers, and every
step observable without a GUI. It also exercises the pin's two machine
interfaces this campaign cares about: `Capabilities.Energy.BLOCK` (API 142)
both ways and block-to-block energy movement (`native_move_energy`).

## Upstream behaviour extracted (files read)

- `common/block/entity/compressor/FluxCompressorBlockEntity.java` — `BASE_FE_PRODUCTION = 40`,
  energy buffer 100,000, `PressureTier.TIER_TWO`, `PneumaticValues.VOLUME_FLUX_COMPRESSOR = 10000`,
  heat exchanger thermal capacity 100. Every 5 ticks: `airPerTick = 40 * speedUsage * heatEff/100 * fluxCompressorEfficiency/100`,
  `rfPerTick = 40 * speedUsage`. While `energy >= rfPerTick`: `airBuffer += airPerTick`, whole
  millibuckets enter the air handler, `heatExchanger.addHeat(air/20)`, `energy -= rfPerTick`.
  From all faces but `facing`: FE. Pneumatic face: `facing.opposite`. Leaks from that face when
  nothing is connected.
- `common/block/entity/compressor/PneumaticDynamoBlockEntity.java` — energy buffer 100,000,
  `TIER_TWO`, `VOLUME_PNEUMATIC_DYNAMO = 10000`, min working pressure 15 bar
  (`PneumaticValues.MIN_PRESSURE_PNEUMATIC_DYNAMO = 15`). Every 20 ticks:
  `airPerTick = (int)(40 * speedUsage * 100 / max(1, pneumaticDynamoEfficiency))`,
  `rfPerTick = (int)(40 * speedUsage * heatEff / 100)`. While pressure > 15 and the buffer has
  room for a whole `rfPerTick`: `air -= airPerTick`, `heatExchanger.addHeat(airPerTick/100)`,
  `energy += rfPerTick`; then pushes up to `rfPerTick*2` FE into the block at `facing`.
  FE faces: `facing` only. Pneumatic face: `facing.opposite`. No leak call of its own.
- `common/config/CommonConfig.java` — defaults `flux_compressor_efficiency = 40`
  (“air produced by using 100 FE”), `pneumatic_dynamo_efficiency = 40`
  (“FE produced by using 100 mL”), `air_thermal_resistance = 100`,
  `ambient_temperature_biome_modifier = 25`, `ambient_temperature_height_modifier = 0.1`.
- `common/heat/HeatUtil.java` — `getEfficiency(t) = clamp((625 - t) / 3, 0, 100)` (integer
  division on the truncated temperature); `HeatExchangerLogicTicking` — `addHeat(a)`:
  `t += a / capacity` clamped 0..2273; each tick loses heat to ambient through
  `exchange` with `totalResistance = 1 + 100` (machine thermal resistance 1, air 100), ambient
  `300 K` at plains sea level; `PneumaticRegistry` default capacity 1 where a machine does not set
  one (the dynamo).
- `common/capabilities/MachineAirHandler.java` — `pressure = air / volume` (f32); `disperseAir`
  each handler tick sends air to *strictly lower-pressure* connected handlers only: for each,
  `target = (totalAir * neighbourVolume) / totalVolume`, `toDisperse = max(0, target - neighbourAir)`,
  no backflow, unlimited per tick for machines; `handleAirLeak` vents
  `min(air, (int)(pressure * 40) + 20)`.
- `common/block/FluxCompressorBlock.java`, `PneumaticDynamoBlock.java`,
  `registry/ModBlocks.java` — `strength(3.0, 10.0)`, metal sounds, map colour metal, `active`
  (boolean) plus `facing` (4-way for the compressor, 6-way for the dynamo; the dynamo's coil is
  placed against the clicked face); both are in `minecraft:mineable/pickaxe` and
  `minecraft:needs_iron_tool`.
- `common/block/entity/PneumaticEnergyStorage.java` — plain `EnergyStorage(capacity)`: both
  insert and extract are allowed; the *faces* decide which side reaches it.

## Slice 2 — the pressure tubes (read 2026-11-21 for 0.2.1)

Upstream <https://github.com/TeamPneumatic/pnc-repressurized> `1.21` @
`7bcbcbc744a851d158d924cfa3ce6e88fb8ccb28` (2026-11-15). Cloned shallow to scratch for the
analysis and deleted after the findings below were written; nothing from it is copied into the
port (the Rust is a rewrite, the carried assets come from the pack jar).

Files read: `common/block/entity/tube/{PressureTubeBlockEntity,AdvancedPressureTubeBlockEntity,
ReinforcedPressureTubeBlockEntity}.java`, `common/block/PressureTubeBlock.java`,
`common/capabilities/MachineAirHandler.java`, `common/block/entity/AbstractAirHandlingBlockEntity.java`,
`api/pressure/PressureTier.java`, `lib/PneumaticValues.java`,
`client/model/custom/pressure_tube/{PressureTubeGeometry,PressureTubeModelLoader}.java`, and the
jar's own `patchouli_books/book/en_us/entries/tubes/pressure_tubes.json`.

Behaviours extracted (each is in `notes.md` with the port's counterpart):

- A tube is its own air handler: `new MachineAirHandler(tier, volume)` in the block entity's
  constructor. **Volumes/tiers:** basic 1,000 mL / TIER_ONE (5 danger, 7 critical); reinforced
  1,000 mL / TIER_ONE_HALF (10, 12); advanced 4,000 mL / TIER_TWO (20, 25). The book says the same
  ("Tier 1 … 1000mL … Tier 1.5 (Reinforced) … 1000mL … Tier 2 (Advanced) … 4000mL").
- **Connections are discovered** (`discoverConnectedNeighbors`), not stored: a face joins when the
  neighbour exposes an air-handler capability through `canConnectPneumatic` — a tube accepts every
  side, a machine only `facing.opposite`. Only `sidesClosed` (the wrench) is saved.
- **A tube with one connection shows the opposite side** (`calculateVisuallyConnected`), so a run
  looks like a run; a closed side or a module turns that off.
- **Dispersion** (`MachineAirHandler.disperseAir`): the neighbours considered are only those at a
  strictly lower pressure; the total is this handler plus *those* neighbours; each is brought to
  `total_air * neighbour_volume / total_volume`; nothing flows backwards; `maxDispersion` is
  unlimited without a module. Air therefore moves one hop per handler tick.
- **Leak** (`PressureTubeBlockEntity.tickServer` + `handleAirLeak`): only when exactly one side
  reaches a handler and nothing is closed or attached, `(int)(pressure * 40) + 20` mL a tick,
  capped at what the tube holds; the vent's *direction* is the side opposite the connection.
- **A machine's leak** is `hasNoConnectedAirHandlers() ? facing.opposite : null`, so a compressor
  feeding a tube no longer vents.
- **Model**: `PressureTubeModelLoader` loads `block/<pfx>pressure_tube_{disconnected,connected,
  closed}` — the 4×4 face plate, the arm and the plug — and bakes them rotated per direction
  (`PressureTubeGeometry.ROTATIONS`: X180 down, X0 up, X90 north, X90/Y180 south, X90/Y270 west,
  X90/Y90 east) around the block centre, with the core from `PressureTubeBlock.CORE_SHAPE` (4 px).
  The pin has no custom model loader, so the port assembles the same parts in a multipart
  blockstate.

Not ported from this family: `sidesClosed` (the pneumatic wrench), tube modules, camouflage,
waterlogging, and `TubeJunctionBlockEntity` (two independent 4,000 mL channels on the two axes
crossing at right angles) — recorded as gaps.

## Slice boundary (what slice 1 is, and what it deliberately is not)

**In:** the two blocks and their items, carried blockstates/models/textures/lang/loot/tags;
the two block entities and their server ticks; the FE buffers (API 142); the internal air
(volume, pressure, leak, direct machine-to-machine dispersion); the heat model with the
upstream efficiency formula; the dynamo's FE push (`native_move_energy` semantics via API 142);
the `active` block state; a `/pneumaticcraft info|air|energy` harness readout. Content is
embedded in the `.hnmod` (AE2 pattern).

**Out (recorded as gaps, not faked):**

- **Pressure tubes and any network beyond two adjacent machines** — the next slice.
- **Upgrades** (speed/volume/security/dispenser): no upgrade items exist yet; the slice keeps
  the un-upgraded multipliers (1.0).
- **Menus/GUIs** — upstream has a GUI for redstone mode and upgrade slots; the slice has no
  screen, so the redstone modes are not exposed. The machines run unconditionally (upstream's
  default `RedstoneController` mode is "ignoring redstone").
- **Overpressure explosion** (`doOverpressureChecks`): not ported; recorded in `notes.md`.
  Nothing in the slice reaches 20 bar without the harness.
- **Loot `copy_components`** for `pneumaticcraft:air`/`upgrades` — the components are not
  registered, so the carried loot drops the plain item.
- **Recipes** — upstream's recipes need `compressed_iron_gear`, `printed_circuit_board`,
  `turbine_rotor`, `advanced_pressure_tube`; the blocks exist but cannot be crafted until the
  item chain is ported. Recorded, not invented.
- **Heat neighbours** (heat pipes, heat sinks, lava) and biome/height ambient modifiers: the
  slice uses the 300 K base ambient, which is the plains/sea-level value upstream computes.
- **Item components** (`pneumaticcraft:air` on dropped blocks) and the pressure gauge/manometer.

## Slice 11 - the manometer (read 2026-12-17 for 0.2.10)

Upstream `ManometerItem` is a `PressurizableItem` (30,000 mL over 3,000 mL; a measured use
costs 30 mL outside creative, and with less air it prints "out of air" and fails).
`onItemUseFirst` runs before the block: it prints the clicked block entity's display name (or
the block's description id), then the air handler's `printManometerMessage` -
`"Pressure: %s bar"` with `PneumaticCraftUtils.roundNumberTo(pressure, 1)` =
`BigDecimal.setScale(1, RoundingMode.HALF_DOWN)` - the focused tube module's `addInfo` lines on
a tube, and the heat-exchanger temperature lines. A liquid block clicked without sneaking is
measured at the adjacent position. `use` in the air prints the ambient temperature when the
item holds >= 0.1 bar; `interactLivingEntity` measures an `IManoMeasurable` entity (drones).

The item id is `pneumaticcraft:manometer` (`ModItems.MANOMETER`); `pneumaticcraft:pressure_gauge`
is the plain crafting component ("Pressure Gauge") the manometer and the pressure-gauge module
are made from - the earlier gap line's "pressure gauge" was that component, not the tool.

## Slice 17 - the vortex tube (read 2026-12-21 for 0.2.16)

Upstream `https://github.com/TeamPneumatic/pnc-repressurized`, branch `1.21`, commit
`0206d0095c7a18e130f549629481e1cd084a51ba` (2026-12-06), cloned to a scratch directory for this
job and deleted after the findings were recorded; nothing from it is copied into the port.

Files read: `common/block/entity/heat/VortexTubeBlockEntity.java`,
`common/block/VortexTubeBlock.java`, `common/block/entity/AbstractAirHandlingBlockEntity.java`,
`common/block/entity/IHeatExchangingTE.java`,
`common/heat/{HeatExchangerLogicTicking,HeatExchangerLogicAmbient}.java`,
`common/block/entity/AbstractPneumaticCraftBlockEntity.java` (`defaultServerTick`),
`common/registry/{ModBlocks,ModBlockEntityTypes}.java`.

Behaviours extracted (not code copied):

- the vortex tube is an `AbstractAirHandlingBlockEntity` with one `MachineAirHandler(TIER_TWO, 2000)`;
  `canConnectPneumatic(side)` is `side != rotation && side != rotation.getOpposite()`, so four
  sides take air and the two ends are the heat sides;
- its block entity holds three exchangers: the hot one (the block's default, saved as the base heat
  exchanger), the cold one (`coldHeat`), and a connecting one (`connector`). Hot and cold have
  thermal resistance 0.01, the connector 100, and the connector is connected to both;
- `getHeatExchanger(dir)`: the hot exchanger for `dir == null` or `rotation.opposite()`, the cold
  one for `rotation`, `null` otherwise;
- `tickServer`: the air handler's tick (dispersion + overpressure; no leak side is ever set, so the
  vortex never vents), the default hot exchanger's tick, then the connector's, the cold's, then
  `usedAir = (int)(pressure * 10)` is spent and `usedAir / 10` kelvin is added to the hot exchanger
  and removed from the cold one;
- each exchanger's tick exchanges with its connected exchangers at upstream's capped pairwise rule,
  divided by the number of ticking exchangers, so a node's total dispersal is constant;
- the block state carries the six connection booleans (air-handler capability presence), a six-way
  `facing` and waterlogging.

## Slice 18 - the thermal compressor (read 2026-12-21 for 0.2.17)

Upstream `https://github.com/TeamPneumatic/pnc-repressurized`, branch `1.21`, commit
`0206d0095c7a18e130f549629481e1cd084a51ba` (2026-12-06), cloned to
`/tmp/opencode/pneumaticcraft-upstream/` for this job and deleted after the findings were
recorded; nothing from it is copied into the port.

Files read: `common/block/entity/compressor/ThermalCompressorBlockEntity.java`,
`common/block/ThermalCompressorBlock.java`,
`common/block/entity/{AbstractAirHandlingBlockEntity,AbstractPneumaticCraftBlockEntity}.java`,
`common/block/AbstractPneumaticCraftBlock.java`,
`common/heat/{HeatExchangerLogicTicking,HeatExchangerLogicAmbient,HeatExchangerLogicConstant}.java`,
`lib/PneumaticValues.java`, `api/pressure/PressureTier.java`.

Behaviours extracted (not code copied):

- the thermal compressor is an `AbstractAirHandlingBlockEntity` with one
  `MachineAirHandler(TIER_ONE_HALF, 5000)` (danger 10 bar, critical 12);
  `canConnectPneumatic(side)` is `side.getAxis() == Axis.Y`, so only up and down carry air,
  and `tickServer` never sets a leak side (it does not vent);
- four hull exchangers (`IHeatExchangerLogic[4]`, capacity 2), indexed by
  `side.get2DDataValue()` (south 0, west 1, north 2, east 3), plus two connectors of thermal
  resistance 200: `makeConnector(NORTH)` joins north and south, `makeConnector(EAST)` joins east
  and west, and each hull exchanger is reciprocally connected to its connector;
- `getHeatExchanger(dir)` is the dummy exchanger for a null side, `null` on the Y axis, and the
  hull exchanger of `dir.get2DDataValue()` otherwise;
- `tickServer`: the air handler's tick (dispersion, overpressure), then all four hull
  exchangers tick, then (when the redstone controller runs) `connector1.tick()`,
  `connector2.tick()`, `equaliseHeat(NORTH, generatePressure(NORTH))` and the same for `EAST`;
- `airProduced(side)` is `|T(side) - T(opposite)| < 10 ? 0 : diff * AIR_GEN_MULTIPLIER`
  (`AIR_GEN_MULTIPLIER = 0.05` mL per kelvin);
- `generatePressure` accumulates per axis (`side.getAxis() == Axis.Z ? 1 : 0`) in a
  `double[2]` and hands the handler the int part only while the carry is **above** 1.0;
- `equaliseHeat` moves `airProduced / 5.0` kelvin from the hotter hull to the colder one;
- the blockstate JSON is the single `""` variant: `ThermalCompressorBlock` declares no state
  property of its own (`isRotatable` is false; only waterlogging is added), and its 19-box shape
  is a static union.

## Slice 19 - the refinery (read 2026-12-21 for 0.2.18)

Upstream `https://github.com/TeamPneumatic/pnc-repressurized`, branch `1.21`, commit
`0206d0095c7a18e130f549629481e1cd084a51ba` (2026-12-06), read from the existing checkout at
`ports/_shared/upstream/pneumaticcraft/` (no new clone); nothing from it is copied into the port.

Files read: `common/block/entity/processing/{RefineryControllerBlockEntity,RefineryOutputBlockEntity}.java`,
`common/block/{RefineryControllerBlock,RefineryOutputBlock}.java`,
`common/recipes/machine/RefineryRecipeImpl.java`, `api/crafting/recipe/RefineryRecipe.java`,
`api/crafting/TemperatureRange.java`, `lib/PneumaticValues.java`, and the jar's
`data/pneumaticcraft/recipe/refinery/{oil_2,oil_3,oil_4}.json`,
`data/c/tags/fluid/crude_oil.json` and both blockstates.

Behaviours extracted (not code copied):

- the controller's input tank is `NORMAL_TANK_CAPACITY` = 16,000 mB, reached by
  `getFluidHandler(dir)` on every side; each `refinery_output` has its own 16,000 mB tank,
  returned raw from below (fill and drain) and wrapped elsewhere (drain only);
- the controller discovers its outputs from the first `refinery_output` block entity beside
  it (never below, `DirectionUtil.VALUES` order), then upward while the block above is one;
- the recipe is the one with the most outputs among those with `outputs.size() <= outputCount`
  and whose `SizedFluidIngredient` matches the input tank (so the tank must hold at least the
  input's 10 mB); the carried recipes are `oil_2` (diesel 4, lpg 2), `oil_3` (diesel 2,
  kerosene 3, lpg 2) and `oil_4` (diesel 2, kerosene 3, gasoline 3, lpg 2), each 10 mB of
  `c:crude_oil` at `temperature.min` 373 K;
- `TemperatureRange.inRange(double)` truncates: `(int) temp >= min && (int) temp <= max`;
- `progress = max(0, ((int) T - (min - 30)) / 30)`, capped at 5; it is added to `workTimer`
  and removed from the heat exchanger as heat (`addHeat(-progress)`) every tick;
- every whole 20 of the timer runs one batch: all recipe outputs must fill whole first
  (a partial fill blocks and returns false), then the input drains 10 mB;
- a failed simulate, fewer than two outputs or redstone refusal reset the timer;
- when the output count changes with a recipe live, `redistributeFluids` moves each tank's
  fluid to the tank its recipe index wants, through temporary tanks so tanks can swap;
- the output block finds its controller by walking down the output stack and then checking
  below or horizontally; the controller fills outputs through the DOWN-face capability;
- both blocks are horizontal-facing, rotatable, waterloggable, with an `IHeatExchangingTE`
  heat exchanger each, no air handler, and a GUI menu the pin cannot show.

## Slice 20 - the thermopneumatic processing plant (read 2026-12-22 for 0.2.19)

Upstream `https://github.com/TeamPneumatic/pnc-repressurized`, branch `1.21`, commit
`0206d0095c7a18e130f549629481e1cd084a51ba` (2026-12-06), read from the existing checkout at
`ports/_shared/upstream/pneumaticcraft/` (no new clone); nothing from it is copied into the port.

Files read: `common/block/entity/processing/ThermoPlantBlockEntity.java`,
`common/block/ThermopneumaticProcessingPlantBlock.java`,
`common/recipes/machine/ThermoPlantRecipeImpl.java`,
`api/crafting/recipe/ThermoPlantRecipe.java`, `api/crafting/TemperatureRange.java`, and the jar's
`data/pneumaticcraft/recipe/thermo_plant/*.json` (all 24), its `c:`/`pneumaticcraft:` fluid and
item tag files, `assets/pneumaticcraft/blockstates/thermopneumatic_processing_plant.json` and
the Patchouli entry `manufacturing/thermopneumatic_processing_plant.json`.

Behaviours extracted (not code copied):

- one block entity carries an `AbstractAirHandlingBlockEntity` air handler
  (`PressureTier.TIER_ONE_HALF` danger 10 / critical 12, volume 3,000 mL), one heat exchanger
  (`setThermalResistance(10)`), one input tank and one output tank of
  `PneumaticValues.NORMAL_TANK_CAPACITY` (16,000 mB), one input and one output item slot;
- `canConnectPneumatic(dir)`: `dir != getRotation().getOpposite() && dir != Direction.UP`;
- a recipe matches when `Ingredient.test` passes the tank's fluid (the amount is ignored) and
  the slot's item; a recipe with no item input needs an empty slot, one with no fluid input an
  empty tank;
- `tickServer` problem order: no recipe -> NO_RECIPE (progress reset); input tank below the
  recipe's amount -> NOT_ENOUGH_FLUID; `T > max` -> TOO_HOT; `T < min` -> TOO_COLD; else the
  redstone controller and the pressure gate (`pressure >= required` for a positive one);
- `runOneCycle`: `speedBoost = min(2.5, T / min)`; `progressInc = speedBoost * speed * 100`
  added to a 6,000-unit progress (`CRAFTING_TIME = 60 * 100`); air accrues
  `airUsed * progressDivider * speedBoost * airUseMultiplier` where `airUsed = 50 * pressure`,
  whole mL leaving the handler; the exchanger loses
  `heatUsed(ambient) * speedBoost * 0.75 * progressDivider`; every whole 6,000 refines one
  batch after BOTH outputs fit whole (fluid simulate + item insert simulate), then the input
  tank drains and the input slot extracts the ingredient's first-stack count;
- `ThermopneumaticFluidHandler`: a fill always goes to the input tank, a drain always comes
  from the output tank, on every side; the item wrapper exposes slot 0 for insert and slot 1
  for extract;
- the block is horizontal-facing, rotatable, waterloggable, with no state property of its own
  besides the facing.

## Slice 21 - the fluid mixer (read 2026-12-23 for 0.2.20)

Upstream `https://github.com/TeamPneumatic/pnc-repressurized`, branch `1.21`, commit
`0206d0095c7a18e130f549629481e1cd084a51ba` (2026-12-06), read from the existing checkout at
`ports/_shared/upstream/pneumaticcraft/` (no new clone); nothing from it is copied into the port.

Files read: `common/block/entity/processing/FluidMixerBlockEntity.java`,
`common/block/FluidMixerBlock.java`, `common/recipes/machine/FluidMixerRecipeImpl.java`,
`api/crafting/recipe/FluidMixerRecipe.java`, `lib/PneumaticValues.java`,
`api/pressure/PressureTier.java`, `common/block/entity/AbstractAirHandlingBlockEntity.java`,
`common/block/entity/AbstractPneumaticCraftBlockEntity.java`,
`common/block/AbstractPneumaticCraftBlock.java`, and the jar's
`data/pneumaticcraft/recipe/fluid_mixer/{biodiesel,mix_obsidian}.json`,
`data/c/tags/fluid/{plantoil,ethanol}.json`, `assets/pneumaticcraft/blockstates/fluid_mixer.json`,
`assets/pneumaticcraft/models/{block,item}/fluid_mixer.json`,
`data/pneumaticcraft/loot_table/blocks/fluid_mixer.json` and the Patchouli entry
`manufacturing/fluid_mixer.json`.

Behaviours extracted (not code copied):

- one block entity carries an `AbstractAirHandlingBlockEntity` air handler
  (`PressureTier.TIER_ONE` danger 5 / critical 7, volume `VOLUME_FLUID_MIXER` = 3,000 mL,
  four upgrade slots), two input tanks and one output tank of
  `PneumaticValues.NORMAL_TANK_CAPACITY` (16,000 mB), one output item slot; no heat exchanger;
- `canConnectPneumatic(side)`: `side != Direction.UP && side != getRotation()` (the facing);
- `FluidMixerRecipeImpl.matches`: both fluids satisfy the two ingredients in either order,
  amounts ignored (it tests the plain `FluidIngredient`, not the sized one);
- `findApplicableRecipe` is the first recipe whose fluids match; `searchRecipes` re-runs only
  when a tank's fluid identity changes (`InputTank.onContentsChanged`);
- progress branch (`craftingProgress < maxProgress`): with `pressure >= required` and
  `takeInputIngredients(SIMULATE)`, `craftingProgress += 100 * (1 + min(p - required, 1.5f))`,
  `didWork = true`, `airUsed += 2.5f * p`, and while `airUsed > 1f` the whole part leaves the
  handler (`airUsed -= (int) airUsed`);
- completion branch (`craftingProgress >= maxProgress`): no pressure check and no air, only
  `hasOutputSpace()` and `takeInputIngredients(EXECUTE)`; the output fluid fills, the output
  item inserts, and `craftingProgress -= maxProgress` (the overshoot stays);
- `hasOutputSpace`: the output item insert (simulated) is empty and the output tank accepts the
  whole fluid output (simulated);
- `takeInputIngredients`: order-insensitive; drains each tank by its ingredient's amount and
  answers true only when both drained fully;
- `MixerFluidHandler.fill` routing: both inputs empty -> tank 1; only tank 2 empty -> tank 1
  for the same fluid, tank 2 for a compatible one; only tank 1 empty -> tank 2 for the same
  fluid, tank 1 for a compatible one; both occupied -> tank 1 then tank 2; drain always from
  the output tank; every side reaches the handler;
- the block is horizontal-facing with four tube-connection booleans, rotatable
  (`reversePlacementRotation`), waterloggable, with a 48-box voxel shape.

Where the rewrite differs: the menu/GUI is not ported (the harness readout is the readout);
the 48-box shape is over the declaration's 16-box limit, so the stone template's full cube
stays; waterlogging is not ported; the four connection booleans are declared but never written
(the port writes no block state outside placement), so the tube arms never show; the redstone
controller is not modelled (the campaign's general deviation); the crafting recipe is not
carried (it needs `turbine_rotor`, `small_tank` and `reinforced_brick_wall`, none ported).

## Slice 22 - the assembly controller, platform, drill and laser

Source: `https://github.com/TeamPneumatic/pnc-repressurized`, branch `1.21` at
`0206d0095c7a18e130f549629481e1cd084a51ba` (2026-12-06), read from the existing checkout (no new
clone); nothing from it is copied into the port. Files read: `AssemblyControllerBlockEntity`,
`AbstractAssemblyRobotBlockEntity`, `AssemblyDrillBlockEntity`, `AssemblyLaserBlockEntity`,
`AssemblyPlatformBlockEntity`, `IAssemblyMachine`, `AssemblyProgram`, `ProgramDrill`,
`ProgramLaser`, `AssemblyProgramItem`, `AssemblyRecipeImpl`, `AssemblyRecipe`, the four block
classes, `PneumaticValues` and `BlockEntityConstants`.

Behaviours extracted (not code copied):

- the controller is an air handler of `PressureTier.TIER_ONE` (danger 5 / critical 7 bar) and
  `VOLUME_ASSEMBLY_CONTROLLER` 2,000 mL, with one program slot and four upgrade slots; it runs
  a program only at or above `MIN_PRESSURE_ASSEMBLY_CONTROLLER` 3.5 bar and spends
  `USAGE_ASSEMBLING` 2 mL a tick whenever the program's `executeStep` answers "use air";
- `findMachines` walks the controller's horizontally adjacent assembly machines (bounded by
  twice the program's required machine count); a second machine of one type is a duplicate and
  stops the system; the program names its required machines (platform + drill, or platform +
  laser, plus the two IO units);
- `canConnectPneumatic` on the controller is every side but UP;
- a program item (`assembly_program_drill`/`_laser`) selects `ProgramDrill`/`ProgramLaser`;
  their `executeStep` starts the robot when the platform holds a recipe input and otherwise
  asks the IO units to move items;
- the drill's six steps are home, hover, spin up, slow approach, hover with the head off and
  the platform's stack replaced by the first matching drill recipe's output, home; the laser
  runs 105 steps (a 100-step circle firing the beam) and transforms at step 104;
- the arm moves each joint toward its target by `ASSEMBLY_IO_UNIT_ARM_SPEED` 1 degree a tick
  (a tenth in slow mode); the drill head accelerates 1 a tick to 100;
- the assembly recipes are `assembly_drill` / `assembly_laser` typed, `SizedIngredient` in,
  `ItemStack` out, matched when the ingredient tests the stack and the count is at least the
  recipe's.

Where the rewrite differs: the two IO units are not carried (the platform's container is fed
and emptied by the harness and automation instead); the menu/GUI is not ported; the robot
renderer is the client half and is not carried; the controller's upgrade slots and their speed
multiplier are not carried; the arm timing is derived from upstream's angle table at the arm
speed (the renderer that draws the arm is the client half); the controller's four connection
booleans are declared but never written; the 44-box (drill/laser) and the platform's 10-box
shapes are over the declaration's 16-box limit, so the stone template's full cube stays.
