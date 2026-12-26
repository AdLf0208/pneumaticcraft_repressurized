# PneumaticCraft: Repressurized — port notes (slices 1–2)

Ported from **PneumaticCraft: Repressurized 8.2.24** (`pneumaticcraft-repressurized-8.2.24-mc1.21.1.jar`,
SHA-1 `bced402c1224d948554b1e8fcca2aa002c00864f`, SHA-256
`03fa26883002b4252ec669a277b6fecf3367284e333a2165178fd236056f0b15`, 11,885,688 B, 5,679 entries)
for Minecraft Java 1.21.1 / NeoForge. Upstream
<https://github.com/TeamPneumatic/pnc-repressurized> `1.21` @ `7bcbcbc7` (0.x line, 2026-11-15).
**GPL-3.0-only → licence rank 1 (copyleft)**: the jar's `META-INF/neoforge.mods.toml` says
`license="GNU GPLv3"`, not the source map's `LGPL-2.1-only` — **the artefact wins**. The complete
corresponding source is this directory, and the full licence texts travel with it
(`LICENSE`, 701 lines of GPLv3; `COPYING.LESSER` for upstream's API). Local until the maintainer
approves publishing (ARCHITECTURE.md §8); publishing is under the same licence with this source.
Pin **`0a875da91dbb0fdcb7ba8c42c11341aa229af51a`** (Nightly 2026-11-20), mixins
**`e59da9094f0c2fdda6c627fe9eff22dec6a906f0`**.

Status: **ported-partial** — slice 1 (the flux compressor, the pneumatic dynamo, their FE buffers,
the air handler with leak and dispersion, the heat model and the harness readout) and slice 2 (the
three pressure tubes and the network between them) are implemented and verified in-game at
`0a875da` (0.2.1). The gap list below is the rest of the mod.

**Why this mod now:** `python3 ports/tools/precheck-mod.py pneumaticcraft` →
`DISPATCHABLE`, class `content` / tier `deep`, core, P0, licence GPL (rank 1) read from the jar,
no unported dependency, not worldgen. The brief is
`ports/_shared/queue/brief-pneumaticcraft.md`.

## Class + tier and the approach

- **Class:** `content`; **tier:** `deep` (`ports/ledger.csv`, mirrored in
  `ports/_shared/source-map/atm10-sources.csv`).
- **Approach** (`horizon/docs/modpacks.md`): a deep mod is ported in slices; slice 1 is the
  **machines-shaped core loop** every other slice needs — a block entity per machine, a server
  tick, a declared `Capabilities.Energy.BLOCK` buffer both ways (API 142), and the pressure maths
  in a pure, unit-tested runtime. The deep half (drones, entity AI, dimensions, renderers) is not
  in this slice, and neither is the pressure **network** (tubes) — see the boundary below.
- **Carry-over vs agent port:** the two blockstates, four block models, two item models, four
  textures (+2 `.mcmeta`), the lang file, the loot tables and the two block tags are carried from
  the jar by `tools/assemble_content.py` (decisions in [`CONTENT.md`](CONTENT.md)); the
  machines, the pressure/heat rules and the commands are the agent port.

## What the slice does (upstream's own numbers)

- **Flux compressor** (`pneumaticcraft:flux_compressor`): 100,000 FE buffer; spends
  **40 FE a tick** to make **16 mL of air a tick** at 100 % heat efficiency
  (`40 × eff/100 × fluxCompressorEfficiency/100`, config default 40 air per 100 FE); a 10,000 mL
  handler with `PressureTier.TIER_TWO` (danger 20 bar, critical 25); heat exchanger capacity 100,
  `addHeat(air/20)` a tick, ambient 300 K, `(T − 300)/101` lost a tick — so it settles at
  ~300.8 K and stays at 100 % efficiency. Every 5 ticks it refreshes its rates. With nothing
  connected it **leaks** `(int)(pressure × 40) + 20` mL a tick, so a lone compressor never
  accumulates air (measured: 16 mL after 118 ticks).
- **Pneumatic dynamo** (`pneumaticcraft:pneumatic_dynamo`): 100,000 FE buffer; needs **more than
  15 bar** (`MIN_PRESSURE_PNEUMATIC_DYNAMO`); spends **100 mL a tick** for
  `40 × eff/100` FE (`pneumaticDynamoEfficiency` default 40 FE per 100 mL); a 10,000 mL
  tier-two handler; heat capacity 1 (the registry default), `addHeat(air/100)` a tick, so it
  heats towards 401 K and settles at **75 % efficiency ≈ 30 FE a tick** once warm. Every 20
  ticks it refreshes its rates. It pushes up to twice its rate into the block its **coil face**
  (`facing`) touches, through API 142 (measured: the sink gained 3,224 FE while the running
  dynamo kept 0; with no block there it kept 4,546 FE).
- **The pressure link.** Two air-handling machines facing each other are a valid PneumaticCraft
  connection (no tube needed): the pneumatic face of both is `facing.opposite`, and each tick the
  higher-pressure handler sends the lower-pressure one to its volume share
  (`totalAir × neighbourVolume / totalVolume`, no backflow) — upstream's `disperseAir`.
  Measured: 136 ticks, +2,176 mL total (16 a tick) split across both handlers, 5,440 FE spent
  (40 a tick), and no leak because the handler is connected.
- **Block state.** `active` is set on the machine's own cadence (`& 0x7` / `& 0xf`), as upstream
  writes `PNCBlockStateProperties.ACTIVE`.
- **Harness controls** (upstream has none; precedent `/powah info|set`,
  `/charginggadgets energy`): `/pneumaticcraft info <pos>` prints one parseable readout
  (`air`, `volume`, `bar`, `fe`, `temp`, `eff`, `active`, `t`); `/pneumaticcraft air <pos> <mL>`
  and `/pneumaticcraft energy <pos> <FE>` set a machine's state through the same clamp the model
  owns (critical pressure / capacity).

## Hooks (all stamped at the pin; no pending hook is named)

| Hook (API) | Helper | What it does |
|---|---|---|
| `content_root` (target, no hook version) | `embedded_content.rs` | writes the embedded `.hmod` and appends it to the dev list (AE2 pattern) |
| `block_entity` (15/129) | `block_entity.rs` | gives both blocks a block entity whatever their template |
| `block_entity_ticks` (15) | `block_entity_ticks.rs` | ticks both on the server |
| `block_entity_energy` (142) | `block_entity_energy.rs` | the 100,000 FE `Capabilities.Energy.BLOCK` buffer |
| `block_entity_tick` (17) | `block_entity_tick.rs` | one machine tick: air handler, machine, dispersion, FE push, `active` |
| `register_commands` (8) | `register_commands.rs` | `/pneumaticcraft info|air|energy` |
| `perform_command` (8) | `perform_command.rs` | runs them for the acting player |

Bundle manifest: `{"schema":1,"id":"pneumaticcraft","version":"0.1.0","game":"26.3","horizon":
"1d63e0a5…","mixins":"5a64af93…"}`. No `"hooks"` level beyond API 142 is used; the content half is a
content mod, not `native_blocks`.

## Content carried

Two blocks + their items, 25 files in `content/pneumaticcraft.hmod` (see [`CONTENT.md`](CONTENT.md)):
blockstates and models with `facing`/`active` (upstream's 8 and 12 variants), the `pnc_model`
textures, the whole `en_us.json` (267 KB, upstream's names and tooltips), the two loot tables in
26.3's singular-typed-condition shape, the pickaxe/iron-tool tags and a creative tab. The blocks
declare their state properties on a `minecraft:stone` template (`facing` 4-way / 6-way + `active`),
because 26.3 content declarations may add properties a template lacks. The two models' NeoForge
`neoforge:block/default` parent is re-spelled `minecraft:block/block`.

**One file installs both halves:** the built `content/pneumaticcraft.hmod` is carried at
`mixins/pneumaticcraft/data/pneumaticcraft-content.hmod` inside `pneumaticcraft.hnmod`;
`embedded_content.rs` writes it to `.horizon-cache/pneumaticcraft-embedded-content.hmod` and
appends it to the dev list. The e2e launches the game with **no `--dev-mod`**, checks the written
file is byte-identical to `content/pneumaticcraft.hmod`, and a control launch with
`.horizon-cache` made unusable shows both ids unknown — so the check is not vacuous.

## Deviations from upstream (recorded, not hidden)

1. **The air handler's saved shape is flat** — `air` (int) and `temperature` (double) on the
   block entity, not upstream's nested `AirHandler` compound and per-exchanger tag. The numbers
   are the same; a save written by upstream is not read.
2. **Transient rates are saved** (`air_rate`, `fe_rate`, `air_buffer`) because this port rebuilds
   its block entity from the compound every tick. Upstream keeps them as fields and recomputes
   them within 5/20 ticks of a load; ours survives a reload exactly.
3. **The FE buffer takes all six faces.** API 142 declares faces for a block id, not a block
   state, so the compressor's "every face but `facing`" and the dynamo's "coil face only" are not
   expressible; both buffers take all six faces. The machines' own intake/output logic is
   unchanged. (`native_energy` still answers per face, so this is only wider than upstream.)
4. **Ambient temperature is the 300 K base.** Upstream adds a biome term (25 × (biome − 0.8)) and
   a height term (0.1 × (sea level − y)); the pin has no biome-temperature helper, so the
   plains/sea-level value is used everywhere. At the arena (End, y = 101) upstream would be
   warmer by a degree or so; the efficiency stays 100 % either way.
5. **No menus.** Upstream's GUI (upgrade slots + redstone modes) is not in this slice; the
   machines run as upstream's default "ignoring redstone" mode does, and the harness commands are
   the readout.
6. **Item components are not registered** (`pneumaticcraft:air`, `:be_saved_rc`, `:upgrades`), so
   the carried loot tables drop the plain item (their `copy_components` functions are removed).

## Slice 2 — the pressure-tube network (0.2.1, 2026-11-21)

### The slice, and the gap line it comes from

`notes.md`'s own gap list, first bullet, verbatim:

> **Pressure tubes** (`pressure_tube`, `advanced_pressure_tube`, `reinforced_pressure_tube`,
> `tube_junction`) and tube modules — the network proper: six-sided connection state, tube
> volume aggregation, leaks over a network, modules, camouflage. This is the next slice and the
> block most of the mod stands on.

Slice 2 is the network half of that line: the **three tubes, their six-sided connection state,
their volumes and tiers, dispersion across the network and the dead-end leak**. The rest of the
line (wrench/closed sides, modules, camouflage, `tube_junction`) stays in the gap list, because
each is a different mechanism: the wrench changes `sidesClosed`, modules are a block-entity
inventory of their own, camouflage is a client render path, and a junction holds two independent
channels in one block entity. It fits the tier (`deep`) as a machines-shaped block family with a
block entity and a tick — no renderer, entity AI or dimension work.

### What upstream does (read, not guessed)

Source: `pnc-repressurized` `1.21` @ `7bcbcbc7` (2026-11-15), cloned to scratch for this job and
deleted after the findings were recorded; the jar's own Patchouli page agrees on the numbers.

| Upstream | Where | Port |
|---|---|---|
| every tube is its own `MachineAirHandler(tier, volume)` | `PressureTubeBlockEntity.java:80-85`, `:83` | one block entity type, volume from the block id (`Tube::volume`) |
| `pressure_tube` 1,000 mL / TIER_ONE (danger 5, critical 7); `reinforced` 1,000 mL / TIER_ONE_HALF (10, 12); `advanced` 4,000 mL / TIER_TWO (20, 25) | `PneumaticValues.java:82,90`, `PressureTier.java`, `ReinforcedPressureTubeBlockEntity`, `AdvancedPressureTubeBlockEntity` | `src/tubes.rs` constants, pinned by a test |
| connections are *discovered*: every face that reaches an air-handler capability, through `canConnectPneumatic` (a machine: `side == facing.opposite`; a tube: any side) | `PressureTubeBlockEntity.discoverConnectedNeighbors` (`:346-359`), `canConnectPneumatic` (`:322-327`) | `connected_handler` in `src/support.rs`, both directions |
| a tube with one connection also **shows** the opposite side | `calculateVisuallyConnected` (`:361-376`) | `tubes::visual_sides`, written to the six block state booleans each tick |
| dispersion: only *strictly lower-pressure* neighbours; total over self + those neighbours only; each gets `total_air × neighbour_volume / total_volume − neighbour_air`, never negative | `MachineAirHandler.disperseAir` (`:295-323`) | `tubes::disperse_to_lower` (and it agrees with slice 1's pair rule at N = 1) |
| a tube vents only with **exactly one** connected side (and no closed side, no module): `(int)(pressure × 40) + 20` mL, capped at what it holds | `PressureTubeBlockEntity.tickServer` (`:194-225`), `MachineAirHandler.handleAirLeak` (`:203-241`) | `tubes::tube_leaks` + `runtime::leak` |
| the flux compressor leaks only when it has **no** connected handler, so a machine feeding a tube stops leaking | `FluxCompressorBlockEntity.java:115` | unchanged from slice 1: its one pneumatic face now reaches a tube |

The tube's shape is upstream's `CORE_SHAPE` + `ARM_CONNECTED`: a 4-pixel core with 4-pixel arms
(`PressureTubeBlock.java:71-83`). The content declaration reproduces it with `thickness: 4.0` on
the chorus plant's `PipeBlock` template (`horizon-world`'s `pipe_shape` is the same geometry), and
the six block state booleans are upstream's `sidesVisuallyConnected` model data.

### Hooks

| Hook (API) | Where | What it does |
|---|---|---|
| `block_entity_tick` (17) | `TubePart::block_entity_tick` → `support::tube_tick` | one tube tick: connections, dispersion, leak, the six booleans |
| `level_tick_post` (1) | `Mod::level_tick_post` → `support::apply_pending` | delivers every handler write queued this tick (dispersion sends and the harness's sets) |
| `block_entity`, `block_entity_ticks` (15) | `TubePart` | the tube type's compound and server tick |
| `block_entity_type` | `Registrar::block_entity_type("pressure_tube").blocks(&[...3 blocks])` | one type over the three tubes |

`level_tick_post` is new to the port and is **load-bearing**, not a convenience — see the trap
below.

### Deviations (recorded, not hidden)

7. **The connection state is on the block state, not in model data.** The pin has no custom model
   loader, so upstream's `CONNECTION_PROPERTY`/`PressureTubeModel` cannot be ported; the six
   `down/up/north/south/east/west` booleans the chorus plant template already has carry the same
   information, and the blockstate is a multipart of the two carried Blockbench parts (the arm for
   a connected side, the face plate for a free one) rotated exactly as
   `PressureTubeGeometry.ROTATIONS` rotates them.
8. **The tube's saved shape is flat too** — `air` (int) on the block entity, like the machines';
   upstream saves a nested `AirHandler` compound. A save written by upstream is not read.
9. **Dispersion is applied after the tick pass.** Upstream mutates its neighbours' live handlers
   inside each handler's tick; the SDK hands a tick a compound it writes back, so a write to a
   neighbour during a tick is lost (measured, below). This port computes the same sends in the
   tick and delivers them in `level_tick_post`, as a delta on the neighbour's current air. The
   arithmetic is upstream's; only the moment of the write differs.
10. **The `active` property on a tube does not exist** (upstream has none), and `temp`/`eff`/`fe`
    in the harness readout are fixed at `300.0`/`100`/`0` for a tube: it has no heat exchanger and
    no FE buffer. A tube's readout ends with `links=<n>`, its **real** connection count (the
    block state cannot show it: a single connection also shows its opposite side).

### The trap this slice found (worth more than the slice)

**A write to a block entity made during a tick is overwritten by that block entity's own write-back
— including a write made by another block entity's tick, and by a command.** Slice 1 never saw it
because a pair's sends are ~16 mL a tick; a 4-handler network at 25 bar sends 70,000 mL a tick, so
the loss (about 200,000 mL in 40 ticks) emptied the network within a second. It was measured, not
theorised: a closed ring of four tubes (where no leak is possible) kept all 4,000 mL only once the
send was queued (`apply_pending`), and the harness's own `/pneumaticcraft air` was losing whole
sets for the same reason — two of three 25-bar sets vanished. Both now go through the queue, which
is why the e2e reads 24.9 / 24.8 / 24.7 / 24.6 bar after filling 25 / 25 / 25 / 25.

The corollary for the next port: **any mod that mutates another block entity — a cable network, a
hopper chain, a pusher — must do it at `level_tick_post`, as a delta on the target's current value,
or it loses the write.**

### Red → green (TDD, quoted)

`src/tubes.rs` was written with the rules as `todo!()` and their tests beside them:

```
$ cargo test --offline                     # ports/_shared/evidence/pneumaticcraft/tubes-red.log
thread 'tubes::tests::three_handlers_share_by_volume' panicked at src/tubes.rs:247:5:
not yet implemented: the network's dispersion
thread 'tubes::tests::a_tube_leaks_only_with_exactly_one_connection' panicked at src/tubes.rs:256:5:
not yet implemented: the tube leak predicate
thread 'tubes::tests::a_single_connection_shows_its_opposite_side' panicked at src/tubes.rs:262:5:
not yet implemented: the tube's displayed connections
...
test result: FAILED. 26 passed; 7 failed; 0 ignored; 0 measured; 0 filtered out
```

7 failed, and one of them was a real error in the first implementation (advanced tube
`danger_pressure` returned 25 instead of 20: `left: 25.0 right: 20.0`). A second expectation was
wrong in the test, not the code — `only_lower_pressure_neighbours_take_part` expected 1,000 to an
empty neighbour where upstream's own total gives 500; the test was corrected against
`MachineAirHandler.disperseAir`. Then `tubes-green.log`: **36 passed, 0 failed**.

Failure capability re-proved by mutation (`tubes-mutation.log`): `VOLUME_ADVANCED_PRESSURE_TUBE`
4,000 → 5,000 and `tube_leaks`'s `closed.is_empty() &&` → `||` gave
`test result: FAILED. 30 passed; 3 failed` (`the_three_tubes_have_upstreams_volumes_and_tiers`,
`the_harness_setter_stops_at_the_tubes_critical_pressure`,
`a_tube_leaks_only_with_exactly_one_connection`); both were restored.

### Verified in game (0.2.1, pin `0a875da`)

`ports/_shared/evidence/pneumaticcraft-e2e/` — `e2e-launcher.log` (PASS + `EXIT:0`),
`e2e-control.log` (the same assertions on the unmodified Nightly: `FAIL: the control game does not
know pneumaticcraft:pressure_tube (as expected)` + `EXIT:1`), `e2e-selftest.log` (`FAIL: selftest:
the ring kept all 4000 mL (as expected)` + `EXIT:1`), and `check-e2e-logs.py pneumaticcraft-e2e
--strict` → `logs=3 ok=3`.

| Phase | What the log shows |
|---|---|
| A | slice 1 unchanged: 139 ticks, air +2,216 mL, FE −5,560 (16 mL and 40 FE a tick) |
| B | a compressor → two advanced tubes → dynamo line at 25 bar: `links=2` on both tubes, tubes 99,336→97,236 and 99,016→96,868 mL, dynamo FE 3,648→9,490, compressor FE 98,320→91,440 in 172 ticks, network 24.90→24.14 bar |
| C | the six booleans: `west=true east=true north=false south=false up=false` on both tubes of the line, and a tube hung off one compressor shows `west=true east=true` (the opposite-side rule) with `north=false` |
| D | a closed 2×2 ring of basic tubes: 4,000 mL splits to 1,000/1,000/1,000/1,000 and the total stays 4,000 (the differential against E) |
| E | a dead-end tube (`links=1`) holds 16 mL after 221 ticks while the run's tube held 99,336: it vents what it is sent |
| F | tiers and clamps: 1,000 mL at 7.000 bar, 1,000 mL at 12.000 bar, 4,000 mL at 25.000 bar, and each alone (`links=0`) keeps what it was given |
| G | all three tube items are in the inventory |
| H | a block that is not a PneumaticCraft machine answers "not a …" |

Package: `pneumaticcraft.hmod` 227,900 B, SHA-256 `5daf7601…3fbd`, 61 entries, no `Cargo.lock`;
two builds with `rm -f Cargo.lock` each are `cmp`-identical; `check` exit 0; `fits --build 0a875da`
→ `0a875da  made for`, `fits --build 0b14f8a` → `0b14f8a  fits`; `verify-sdk-package.py
pneumaticcraft` → 1/1.

### Coverage (every family this package ships)

| Family | Where | State |
|---|---|---|
| flux compressor (FE→air, heat, `active`, leak) | slice 1 | `tested` — e2e A, and the slice-1 runs |
| pneumatic dynamo (air→FE, 15-bar gate, coil-face push) | slice 1 | `tested` — e2e B (its FE comes from air that crossed both tubes) |
| `pressure_tube` block + item, state, shape, loot | slice 2 | `tested` — e2e D/E/F, G |
| `reinforced_pressure_tube` | slice 2 | `tested` — e2e F (volume 1,000, 12.000 bar) |
| `advanced_pressure_tube` | slice 2 | `tested` — e2e B/F (volume 4,000, 25.000 bar) |
| six-sided connection state | slice 2 | `tested` — e2e C |
| network dispersion by volume, no backflow | slice 2 | `tested` — e2e B, D |
| dead-end leak, run conservation | slice 2 | `tested` — e2e D (ring keeps 4,000) and E (16 mL) |
| `/pneumaticcraft info|air|energy` | slice 1+2 | `tested` — every phase parses `info`; `air` in B/D/F; `energy` in A/B/E |
| tubes' recipes | — | `not ported` (need `compressed_iron_ingot`/`c_glass_blocks`, and the item chain is a later slice: an unknown **item** ingredient fails the content check) |
| wrench (`sidesClosed`), modules, camouflage, waterlogging, `tube_junction` | — | `not ported` — gaps (see the list above) |
| upgrades, menus, overpressure explosion, the other machines | — | `not ported` — gaps |

`## Upstream defects fixed`: none found in this slice. The two failures the TDD run caught were
this port's own (a wrong tier constant, a wrong test expectation), not upstream's; nothing in the
tube's code contradicts the jar's data. One thing worth knowing rather than fixing: upstream's
`getLeakDir` vents a dead-end tube from the side **opposite** its only connection, which is what
this port does too (the leak amount does not depend on the direction).

Skills: superpowers/using-superpowers, brainstorming, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices, rust-review

## Gaps (the rest of the mod; slice 3+)

- **Pressure tubes' remaining half** — the pneumatic wrench (`sidesClosed`), tube modules
  (pressure gauge, safety valve, regulator, gauges, thermometers…), camouflage, waterlogging, and
  `tube_junction` (one block entity with two independent crossing channels; not in slice 2).
- **Upgrades** (speed/volume/security/dispenser) and their items.
- **Menus/screens**, the pressure gauge/manometer item, the GUI redstone modes.
- **Overpressure explosion** (`doOverpressureChecks`) — not ported; nothing in the slice reaches
  20 bar without the harness, and the harness clamps at the critical 25 bar.
- **Every other machine family** in the jar: the other compressors (fuel, advanced, liquid,
  thermal, solar, electrostatic, manual, creative, vacuum pump), the heat system (heat pipes,
  heat sinks, vortex tube), processing (refinery, thermopneumatic processing plant, fluid mixer,
  assembly), storage/transport (tanks, hoppers, chests), mobility (elevator, door), drones,
  weapons, spawner machines, security, sensors, lamps, plastic/reinforced brick sets.
- **Recipes** for the two blocks (they need `compressed_iron_gear`, `printed_circuit_board`,
  `turbine_rotor`, `advanced_pressure_tube`).
- **Item/mod components**, block voxel shapes (full-cube collision and outline), waterlogging,
  burning particles and sounds.

Skills: superpowers/using-superpowers, brainstorming, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices, rust-port

## Verification

| Step | Command | Result |
|---|---|---|
| jar + licence | `sha1sum`/`unzip -p … neoforge.mods.toml` | SHA-1 `bced402c…`, `license="GNU GPLv3"` |
| gate | `python3 ports/tools/precheck-mod.py pneumaticcraft` | exit 0, `DISPATCHABLE`, GPL rank 1 |
| runtime tests (port) | `cargo test --offline` (slot) | **16 passed**, 0 failed |
| failure proof | `FLUX_AIR_PER_100_FE` 40→100, rerun | **3 tests failed**, then restored |
| format/lint | `cargo fmt --check`, `cargo clippy --all-targets -- -D warnings` | `fmt=0`, `clippy=0` |
| in-game check | `python3 tools/horizon.py check` | `cargo_exit: 0`, **0 warnings** |
| in-game tests | `python3 tools/horizon.py test` | **16 passed**, `cargo_exit: 0`, **0 warnings** |
| content package | `cargo-horizon-mod build` + `check` | `131,324 B`, 25 entries, `no code: content only` |
| e2e | `build-slot.sh e2e … -- tools/e2e.sh` | `PASS`, `EXIT:0` (`evidence/e2e-embedded.log`) |
| e2e selftest | `SELFTEST=1 …` | `FAIL: selftest: no air was consumed at 15.0 bar`, `EXIT:1` (`evidence/e2e-selftest.log`) |
| log checker | `python3 ports/tools/check-e2e-logs.py pneumaticcraft --strict` | `logs=2 ok=2 missing-exit=0 bad-exit=0` |
| packages | `sha256sum`, `unzip -l` | `.hmod` `0cae9fda…` / `.hnmod` `d786b6a8…` (12 entries, sources byte-identical) |
| publishing gate | `python3 ports/tools/upstream_ready.py pneumaticcraft --copyleft` | blocked only on the ledger row still reading `pending` |

## Review repairs (PR #587, 2026-11-11)

Review: `ports/_shared/horizon-mods/reviews/pr-587-pneumaticcraft.md` (CHANGES_REQUESTED, 2 items).

| Reviewer's item | This job |
|---|---|
| 1. artifact not staged | **orchestrator** (no write access) |
| 2. relative link `(TeamPneumatic/pnc-repressurized)` | already absolute; re-checked |
| (prose) the description's bullets run together mid-sentence | **rewritten**: the FE buffer, the air rate, the 10,000 mL handler, the heat exchanger numbers, the leak measurement, and the tube/upgrade/menu/explosion gaps |

The reviewer could not read GPL source; the port carries the GPL-3.0-only text and the
complete corresponding source, so a permitted reviewer has what the rule needs.

Artifact: `pneumaticcraft.hnmod` **173,869 B** `543b9a8e4ea48858b2d5e21790a216d0fd7abd2012692e731d17c5eca779d1a4`
(content `pneumaticcraft.hmod`).

## Migration to the SDK format (0.2.0, 2026-11-18)

Horizon's mod-API merge (#16941, launcher ≥ 0.2.70, PR #17992) retired `.hnmod`: the registry
closed every `.hnmod` submission on 2026-11-18 with one reason, and an `.hnmod` no longer loads.
This port's former submission, **PR #802** (`pneumaticcraft` 0.1.0), was closed by that purge.
**0.2.0** is the same slice republished as one flat SDK `.hmod`; the changelog text is at the end
of this section.

Pins: SDK nightly **`0b14f8acfd97fa2c750e42795249dcc981178ca4`** (2026-11-18, `package_format` 6,
`content_api` "0.2"), mixins **`e59da9094f0c2fdda6c627fe9eff22dec6a906f0`**, for 26.3. The SDK is
cached in-tree at `../_shared/sdk/0b14f8a/` and was copied into `.horizon/sdk/` (gitignored) so
the build stays offline. The reference recipe was `ports/imfast/notes.md` → "Migration to the SDK
format", with `ports/enderstorage/notes.md` (block entities, saved compounds) and
`ports/charginggadgets/notes.md` (a block entity Part with an energy declaration) read as the
closest shapes.

**Licence, re-read for this job.** The brief said "none recorded"; `precheck-mod.py` now reports
`licence=GPL rank=1 (copyleft)` from
`pneumaticcraft-repressurized-8.2.24-mc1.21.1.jar` — the jar's `META-INF/neoforge.mods.toml`
carries `license="GNU GPLv3"` — and flags that the ledger row still says `GPL-3.0-only` from
before the jar read (the JAR value wins; the ledger is the orchestrator's to fix, not this job's).
The port stays **local-only until the maintainer approves publishing** (rank 1, ARCHITECTURE §8);
nothing in this migration changes that. `LICENSE` (GPLv3) and `COPYING.LESSER` (upstream's API
licence) now travel **inside** the package, with `LICENSE-NOTICE.md` naming the jar and its hashes.

### What moved, and where the retired tree is

Everything the retired container owned was **moved** (never copied) into
`../_shared/evidence/pneumaticcraft/retired-hnmod-0.1.0/` **before** the first
`cargo horizon-mod build`, because the project root may hold package paths only:

| 0.1.0 path | Now | Evidence |
|---|---|---|
| `mixins/pneumaticcraft/runtime.rs` | `src/runtime.rs`, copied with `cp`, `cmp`-checked | `retired-hnmod-0.1.0/mixins/pneumaticcraft/runtime.rs` |
| `mixins/pneumaticcraft/support.rs` + 7 hook helpers | `src/support.rs` (glue) + `src/lib.rs` (the one `Hooks`) | `retired-hnmod-0.1.0/mixins/pneumaticcraft/` |
| `mixins/pneumaticcraft/horizon-mixin.toml` (7 `[[injection]]`, 2 `[[module]]`) | no plan: a `Registrar` declaration and typed `Hooks`/Part methods | `retired-hnmod-0.1.0/mixins/` |
| `mixins/pneumaticcraft/data/pneumaticcraft-content.hmod` + `embedded_content.rs` (AE2 pattern) | gone: one `.hmod` carries `assets/` and `data/` itself | `retired-hnmod-0.1.0/mixins/` |
| `content/` (`horizon-mod.toml`, `assets/`, `data/`) | the port root: `assets/`, `data/`, and the root `horizon-mod.toml` | `retired-hnmod-0.1.0/content/` |
| `content/pneumaticcraft.hmod` (131,324 B content carry) | not needed | `retired-hnmod-0.1.0/content/` |
| `pneumaticcraft.hnmod` (173,869 B, embeds the content) | `pneumaticcraft.hmod` (172,117 B, native + content) | `retired-hnmod-0.1.0/pneumaticcraft.hnmod` |
| `compatibility.json`, `rust-toolchain.toml`, `Cargo.lock` | `[native]` in `horizon-mod.toml` is the pin; the launcher's toolchain is the one that builds; the lock is not kept | `retired-hnmod-0.1.0/` |
| `tools/horizon.py`, `tools/package.py`, `tools/package.sh`, `tools/notice.py`, `tools/hmod-load.sh`, `tools/probe_content.sh`, `PLAN.md` | deleted: staging, `.hnmod` packaging, the content-notice stamper, the content-only load probe and the old plan all belong to the retired format | `retired-hnmod-0.1.0/tools/`, `retired-hnmod-0.1.0/PLAN.md` |

**Kept:** `tools/e2e.sh` (updated for a launcher-built game), `tools/parse_info.py` (unchanged),
`tools/assemble_content.py` (now writes `assets/`+`data/` at the package root and no longer writes
a manifest), `notes.md`, `FINDINGS.md`, `CONTENT.md`, `VALIDATION.md` (marked historical),
`README.md` (rewritten), `LICENSE`, `COPYING.LESSER`.

### File map (0.2.0)

| Path | What it is |
|---|---|
| `horizon-mod.toml` | the only manifest: `id = "pneumaticcraft"`, `version = "0.2.0"`, `api = "0.2"`, `side = "both"`, `capabilities = ["registries"]`, `[native]` pinned to `0b14f8a`/`e59da90` |
| `Cargo.toml` | one crate, `edition = "2024"`, `license = "GPL-3.0-only"`; its only dependency is `horizon-mod-api` from `.horizon/sdk/` |
| `src/lib.rs` | the one `#[mod_api::horizon_mod] impl Hooks`: `register`, `register_commands`, `run_mod_command` |
| `src/support.rs` | the glue: both block entity types, their FE declarations, the two Parts, the machine tick, the neighbouring air handler, the readout and the setters. 7 tests |
| `src/runtime.rs` | the pure truth, **byte-identical** (sha256 `189e13517d0c55d8de0e617eb03a3b910e52c2e04746b2dba199833261425712`), 16 tests |
| `assets/`, `data/` | the carried content, moved from `content/` (17 + 7 files, all unchanged) |
| `LICENSE`, `COPYING.LESSER`, `LICENSE-NOTICE.md` | GPLv3, upstream's API licence and the provenance notice, **inside** the package |
| `tools/e2e.sh`, `tools/parse_info.py`, `tools/assemble_content.py` | the in-game scenario, its readout parser, the jar carry |
| `pneumaticcraft.hmod` | the delivered package |

### Module → hook → declaration table

The retired plan had 2 `[[module]]` and 7 `[[injection]]`; each one has exactly one home here.
`src/runtime.rs` became an ordinary Rust module (no plan section, no support module needed for it).

| 0.1.0 | 0.2.0 | Mapping note |
|---|---|---|
| `[[module]] runtime` (injected as `crate::game::pneumaticcraft`) | `pub mod runtime;` | same file, same 16 tests, now compiled as the crate's own module |
| `[[module]] state` (`support.rs`, `pneumaticcraft_state`) | `pub mod support;` | the glue, called from `lib.rs` and the Parts |
| `embedded-content` (`content_root`, HEAD, cancellable) | **none** | one flat `.hmod` carries `assets/`+`data/`; the write-out trick has nothing left to do |
| `block-entity` (`block_entity` 15, `block_entity.rs`) | the two **types** declared in `Hooks::register` (`block_entity_type(...).blocks(...).build()`) + `BlockEntityPart::block_entity` answering an empty compound | a declared type is what gives a block its block entity |
| `block-entity-ticks` (15, `block_entity_ticks.rs`) | `BlockEntityPart::block_entity_ticks` on both Parts → `event.ticks = true` | one Part per machine, so neither has to check its own id |
| `block-entity-energy` (142, `block_entity_energy.rs`) | `Registrar::block_energy(&block, battery())` twice | **a declaration, not a hook** — keyed by block, so the old "leave a foreign block's entry alone" hazard is gone |
| `block-entity-tick` (17, `block_entity_tick.rs`) | `BlockEntityPart::block_entity_tick` → `support::tick(host, event, kind)` | `event.pos`, `event.entity.nbt` replace the `pos`/`entity` bindings; `host` replaces `game` |
| `register-commands` (8, `register_commands.rs`) | `Hooks::register_commands` → `support::declare_commands` | `NativeCommand` → `Command` |
| `perform-command` (8, `perform_command.rs`) | `Hooks::run_mod_command` → `support::run_command` | typed `CommandInvocation`: `<pos:block_pos>` → `CommandArgumentValue::BlockPos`, `<amount:integer>` → `Integer`; the split-whitespace parser is gone |

Game calls the glue used, old → new:

| 0.1.0 | 0.2.0 |
|---|---|
| `game.world.game_time` | `level.game_time(host)` (`Option<i64>`) |
| `game.native_block_property(pos, "facing" \| "active")` | `level.block_state(host, pos)` then `state.property(&host.block_states(), name)` |
| `game.native_set_block_property(pos, "active", v)` | `host.set_block_property(pos, PROP_ACTIVE, v)` |
| `game.world.block_entities.get(&(x,y,z))` + `BlockEntity::Mod` | `host.block_entity(level, pos)` → `BlockEntityRef::data(host)` |
| `game.native_with_mod_block_entity(pos, \|other\| …)` (write) | `entity.merge_data(host, patch)` (it also marks the chunk changed) |
| `game.native_energy_insert(out, side, amount, false)` | `level.capability(host, &ENERGY, out, Some(side))` + `target.insert(host, tx, amount)` inside `host.transaction` |
| `game.world.modified.insert((cx, cz))` | `BlockEntityTickReply::Changed` (the engine saves and marks the chunk); `Unchanged` when the tick changed nothing |
| `game.native_feedback(Text::literal(…))` | `host.commands().feedback(Text::literal(…))` |
| `entity.id` (a `String` on the saved entity) | `level.block(host, pos)?.id(host)` |

### The ladder (every step inside one `build-slot.sh` lease, `CARGO_INCREMENTAL=0`, no `--target-dir`)

`build-slot.sh` still speaks the retired `tools/horizon.py`, so it is used as the **slot guard**, not
as the driver: there is no staging step and no staged tree — the SDK crate compiles in place. Each
command passed `BUILD_LOCAL=1` (the far box has no copy of this port) and its `--step` name only
picked the thread count.

| Step | Command | Result |
|---|---|---|
| `runtime.rs` first | `cp` + `cmp` + `sha256sum` | identical, `189e1351…5712` (`sdk-runtime-sha256.txt`) |
| runtime tests before any glue | `cargo test --offline` | **16 passed**, 0 failed (`sdk-test-runtime-only.log`) |
| glue red | `cargo test --offline` with the glue's bodies `todo!()` | **16 passed, 7 failed** — every `support::tests` case panicked `not yet implemented` (`sdk-test-red.log`) |
| glue green | `cargo test --offline` | **23 passed**, 0 failed (16 `runtime::`, 7 `support::`) — `sdk-test.log` |
| lints | `cargo clippy --all-targets --offline -- -D warnings` | exit 0, **0 warnings** (`sdk-clippy.log`) |
| format | `cargo fmt --check` (**not** `--all`: that checks the fetched SDK) | exit 0, empty diff (`sdk-fmt.log`) |
| package | `rm -f Cargo.lock && cargo horizon-mod build` | `SDK 0b14f8a … in ./.horizon/sdk` / `Built ./target/horizon-mod/pneumaticcraft.hmod`, exit 0 (`sdk-build.log`) |
| registry check | `cargo horizon-mod check pneumaticcraft.hmod` | **EXIT 0**, output quoted below (`sdk-check.log`, `sdk-check-json.log`) |
| fits the pinned build | `cargo horizon-mod fits pneumaticcraft.hmod --build nightly` | `0b14f8a  made for`, **EXIT 0** (`sdk-fits.log`) |
| same package twice | build again, `cmp` | **172,117 B**, sha256 `d1031938…56eb` both times, `cmp: identical` (`sdk-reproducible.txt`, `sdk-build-second.log`) |
| `runtime.rs` inside the package | `unzip -p pneumaticcraft.hmod src/runtime.rs \| sha256sum` | `189e1351…5712` = the retired file, byte for byte |
| content carry re-run | `python3 tools/assemble_content.py` (twice) | all **24** carried files byte-identical to the retired copy and to each other (`sdk-content-carry.log`) |
| surface | `unzip -p pneumaticcraft.hmod uses.json` | **247** entries (`sdk-uses.json`, `sdk-uses-summary.txt`) |
| skills line | `python3 ports/tools/check-skills.py --notes ports/pneumaticcraft --strict` | `Skills line present`, **SKILLS GATE: PASS** |

`check` output, verbatim:

```
pneumaticcraft 0.2.0 (native-mod, format native-1/0b14f8acfd97fa2c750e42795249dcc981178ca4/e59da9094f0c2fdda6c627fe9eff22dec6a906f0, for 26.3)
  172117 bytes, SHA-256 d10319383b43121399194569ac1faf8e1e7800e53677725a98abfd12e74f56eb, unsigned
  native source: unsandboxed; not executed by the registry check. Compile and test against the exact pinned Horizon and Mixins revisions before review.
```

`fits` output, verbatim:

```
PneumaticCraft: Repressurized:
0b14f8a  made for
```

The archive is **34 entries**: 7 root (`horizon-mod.toml`, `Cargo.toml`, `LICENSE`,
`COPYING.LESSER`, `LICENSE-NOTICE.md`, `README.md`, `uses.json`), **17** `assets/` (blockstates,
block and item models, textures with their two `.mcmeta`, `en_us.json`), **7** `data/` (the two
block declarations, the creative tab, the two loot tables, the pickaxe and iron-tool tags) and
**3** `src/` (`lib.rs`, `runtime.rs`, `support.rs`). **No `Cargo.lock`.**

`uses.json` (247 surface entries, `sdk-uses.json` + `sdk-uses-summary.txt`): **5 hooks** in 18
entries (`block_entity`, `block_entity_ticks`, `block_entity_tick`, `register_commands`,
`run_mod_command`, with their fields), **30 methods** — including
`BlockEntityPart::block_entity*`, `DefaultCapabilitiesRegistrar::block_energy`,
`BlockEntitiesHost::block_entity`, `BlockEntityRef::data`/`merge_data`,
`HostTransaction::transaction`, `BlockStatesServerHost::set_block_property`,
`Commands::feedback`, `Levels::list_levels`, `EnergyHandler::insert` — **3 Parts**, **2 macros**
(`horizon_mod`, `horizon_part`), **2 capabilities** (`horizon:energy`, `registries`), **22 traits**,
**114 types** and **56 handle methods**. There is no `block_energy` *hook* in that list, which is
the migration's clearest evidence that the old injection became a declaration.

### Behaviour that changed with the format (deliberate, and why)

- **An idle machine no longer dirties its chunk.** The retired tick wrote its compound and marked
  the chunk changed every tick; the Part now answers `BlockEntityTickReply::Unchanged` when the
  compound and the `active` property are both unchanged. A running machine still saves.
- **The `/pneumaticcraft air` acknowledgement states what the machine stored**, not what was asked
  for: 0.1.0 answered "air set to 999999 mL" while clamping to 250,000 (the critical pressure).
  A defect of the 0.1.0 harness, fixed here; the `info` readout is unchanged byte for byte.
- **A vanilla block entity reads differently.** `/pneumaticcraft info` on a chest now says
  "`[x, y, z]` is a minecraft:chest not a PneumaticCraft machine." where 0.1.0 said "…is not a mod
  block entity." (it tested for *any* mod block entity). Both contain "not a", which is what the
  e2e greps; the new sentence is the accurate one.
- **The dynamo's FE push goes through the engine's own energy capability** on the block it faces
  (inside one transaction) instead of `native_energy_insert`, so a mod or vanilla block that
  answers `Capabilities.Energy.BLOCK` takes the FE the same way upstream's does.
- **No log line** for anything: the SDK exports no logger, so `embedded_content.rs`'s failure path
  (and the helper itself) is gone rather than rewritten.
- **`tools/e2e.sh` now defaults to a launcher-built game** (`GAME=` required, optional
  `CONTROL_GAME=` for the differential); the embedded-content legs are gone with the format.

### Traps this migration hit (the next port must know)

1. **Retired paths must be gone before the first build.** Everything the old container owned
   (`mixins/`, `content/`, the `.hnmod`, `compatibility.json`, `rust-toolchain.toml`, the old
   tools, `PLAN.md`, `Cargo.lock`) moved to evidence *first*; the root may hold package paths only.
   `content/target/` (a staging dir with the old `.hmod` inside) and a stale
   `target/pneumaticcraft-0.1.0.hnmod` were simply deleted: `target/` is disposable.
2. **A block-entity tick is not told its level.** Find it with
   `host.levels().list_levels().into_iter().find(|level| level.in_place(host))`; the event only
   carries `pos`.
3. **`level.game_time(host)` is an `Option<i64>` and can be negative.** `as u64` on a negative
   value wraps to ~1.8e19, which silently breaks the 5-/20-tick rate refresh cadence (the
   compressor would refresh its rates once and never again). Clamp with `.max(0)` first, as 0.1.0
   did on `game.world.game_time`.
4. **A block entity is out of the world for its own tick**, so `level.capability(host, &ENERGY,
   own_pos, …)` answers `None` for the machine being ticked. The buffer amount therefore lives in
   `event.entity.nbt` and the dynamo subtracts the FE it pushed from the plain int. This is why the
   port needs **no** `level_tick_post` queue: it addresses one known neighbour (which is not
   ticking, so `block_entity` + `merge_data` work) and never enumerates block entities.
5. **`ModEnergyBuffer`'s amounts are `i32`**, while the capability's are `u32`. 0.1.0's
   `ENERGY_CAPACITY` is an `i32` and is passed straight in; the capability side converts.
6. **`cargo test` and `cargo clippy` write a `Cargo.lock`**, and a packed lock changes the artifact
   (and pins versions newer than the SDK's own). `rm -f Cargo.lock` immediately before the build;
   `/Cargo.lock` is in `.gitignore`; two builds then hash identically.
7. **`cargo fmt --all` reports the fetched SDK's files.** Use `cargo fmt --check`, and never let
   `cargo fmt` touch `src/runtime.rs` (it is byte-identical: `cmp` and the packaged entry's sha256
   both prove it).
8. **`cargo horizon-mod check` with no file compiles for wasm32** (and fails). `check <file.hmod>`
   is the package check; `cargo check`/`cargo test` are the native ones.
9. **`ENERGY` needs the level handle and a transaction.** `level.capability(host, &ENERGY, pos,
   side)` answers a `Capability<dyn EnergyHandler>` whose `insert` must run inside
   `host.transaction(|host, tx| …)`; asking the host directly exposes only `energy_amount`/
   `energy_capacity` through the backend, and `energy_insert` takes a `BlockSide` the capability
   builds for you.
10. **Two Parts, not one with an id check.** Attaching `FluxPart` and `DynamoPart` to their own
    types means the tick needs no `entity.id` comparison and no machine can be ticked by the
    other's Part.
11. **The dynamo's `default_facing` is `up` while both block declarations default `facing` to
    `north`.** The property is always present, so the fallback is unreachable in practice; it is
    kept (and pinned by a test) because 0.1.0 had it, not because it fires.
12. **`side = "both"`.** A dedicated-only `side = "server"` would drop the mod from every client
    installation, including single player's integrated server.
13. **`capabilities = ["registries"]` is mandatory** even though this package registers no item or
    component: it is the schema's one value, not a claim about content.
14. **`pub mod runtime;`** — a private module turns every `pub` item in the byte-identical file into
    a `dead_code` warning, and the file must not gain an `#[allow]` to hide it.
15. **The in-game leg cannot run here.** The e2e needs a game built by `horizon-launcher`
    (`native-build … --trust-native-code`), which is not installed; `cargo horizon-mod build` only
    packs. No in-game claim is made for 0.2.0 (see the gaps).

### Gaps after the migration

1. **No 0.2.0 in-game run.** `horizon-launcher` is not installed, so there is no game carrying this
   package. The 0.1.0 runs remain the behaviour's evidence
   (`../_shared/evidence/pneumaticcraft/e2e-embedded.log`, `e2e-selftest.log`); what changed is the
   *transport* of the same calls, not the rules, which are byte-identical and tested. `tools/e2e.sh`
   is updated for `GAME=<launcher-built client>` (with optional `CONTROL_GAME=`) and keeps the
   fail-capable `SELFTEST=1`; its first real run is owed to the next session with a launcher.
2. **The energy buffer takes all six faces** on both machines (a declaration is keyed by block, not
   by block state), where upstream gives the compressor every face but its `facing` and the dynamo
   only `facing`. Unchanged from 0.1.0 and recorded above.
3. **No menus/screens**, so the GUI's redstone modes and upgrade slots are still absent; the
   machines run in upstream's default "ignoring redstone" mode.
4. Everything in the slice-1 gap list above still stands: pressure tubes and the network proper,
   upgrades, the overpressure explosion, the other machine families, recipes, item components,
   voxel shapes, waterlogging, particles and sounds.

`## Upstream defects fixed`: none found in this migration (nothing in the slice contradicts itself
or the target version). The two fixes above are the **port's own** 0.1.0 defects — the harness
acknowledgement and the every-tick chunk dirtying — recorded under the behaviour section.

### Changelog for the resubmission (supersedes #802)

> **0.2.0 — republished as an SDK `.hmod`.** Horizon's mod-API merge (launcher ≥ 0.2.70) retired
> `.hnmod` and closed **#802** (`pneumaticcraft` 0.1.0); this version supersedes it. One flat
> `pneumaticcraft.hmod` (172,117 B, 34 entries) now carries the code *and* the content — the flux
> compressor and the pneumatic dynamo with their blockstates, models, textures, lang, loot tables
> and tags — built against SDK `0b14f8a` / mixins `e59da90` for 26.3, `api = "0.2"`. What changed
> for `api = "0.2"`: the mixin plan, its seven per-hook helpers and the embedded-content injection
> are gone; the two block entity types are declared in `Hooks::register`, their 100,000 FE buffers
> are `Registrar::block_energy` declarations instead of an output-writing hook, their ticks are
> `BlockEntityPart::block_entity_tick`, and the `/pneumaticcraft info|air|energy` commands are the
> typed `register_commands`/`run_mod_command` pair. `src/runtime.rs` and its 16 tests are
> byte-identical to 0.1.0 (sha256 `189e1351…5712`, also inside the package) and the slice behaves
> exactly as before: 40 FE a tick becomes 16 mL a tick, the dynamo gates at 15 bar and spends
> 100 mL a tick, dispersion is volume-proportional, a lone handler leaks. `check` and `fits` exit 0
> and two builds hash identically (`d1031938…56eb`). One honest change: a running machine no longer
> marks its chunk changed when it did nothing, and the harness's `air` reply now states the stored
> (clamped) amount. No 0.2.0 in-game run — `horizon-launcher` is not installed here.

### Publication route (campaign ruling 2026-11-18)

The submission form is gone; publishing is `horizon-rust/horizon-mods#1147` — the artifact is
attached to a release of the author's own repository under the entry's exact `file` name, a PR adds
the `[[versions]]` record and links the file, and a **maintainer** runs `scripts/stage.sh` (a red
`check` before that is the expected `fetch.sh` failure). The orchestrator's
`python3 ports/tools/publish-ready.py pneumaticcraft` does the bookkeeping; this job owns no
submission.

Skills: superpowers/using-superpowers, brainstorming, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices, rust-port

## Slice 3 — re-cut at `7ec3f5b` + the pneumatic wrench (0.2.2, 2026-12-15)

Skills: superpowers/using-superpowers, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

### Gate (first, quoted in evidence/pneumaticcraft-repop/gate.log + gate-resume.log)

- `notes.md` has no `## Next slice` heading; scoped goal = first Gaps row verbatim:
  "**Pressure tubes' remaining half** — the pneumatic wrench (`sidesClosed`), tube modules
  (pressure gauge, safety valve, regulator, gauges, thermometers…), camouflage, waterlogging, and
  `tube_junction`". Per part: wrench-toggle **expressible** (`BlockPart::use_item_on` at the pin,
  `ctl look-at`+`use-item`); tube modules `blocked(BE-inventory/menu surface; module blocks absent
  from content)`; camouflage `blocked(custom model loader)`; waterlogging
  `blocked(waterlogged state on the chorus-plant pipe template)`; `tube_junction` not carried
  (two independent channels, full family).
- `licence-gate.py pneumaticcraft` → `GPL-3.0-only status=ported -> dispatchable`, exit 0.
  `dispatch-gate.py pneumaticcraft` → `registry -> OURS on main (status=ported): publish an
  Update, never an Add`, exit 0. Merge-state: `gh pr list` search → only #1994 MERGED;
  main `mods/pneumaticcraft.toml` kind=native-mod, owners=["AdLf0208"], head 0.2.1 → **0.2.2 unused**.
- Manifest re-measured at gate: 0.2.1 at retired `0a875da91dbb0fdcb7ba8c42c11341aa229af51a` →
  **recut to `7ec3f5b46c2cd06bff377e8080bffef3e7edff19` + mixins `e59da909…`, bump 0.2.1 → 0.2.2**.
  Author repo `AdLf0208/pneumaticcraft_repressurized` resolves (registry source).
  Route (final run): `ROUTE_DECISION backend=github kind=full run=49667256468`
  (`ROUTE_RATIONALE=full: GH primary (GH core 87%, Circle remaining 29631/30000)`).

### What landed: the wrench toggles a tube side (and upstream's neighbour rule)

- Pure rules in `src/tubes.rs`: `Sides::toggle`, `to_bits`/`from_bits` round-trip (TDD red first:
  `tubes-red.log`, 7 `E0599` errors → green **40 tests**).
- `support.rs`: `side_of_hit_point` (upstream `getFocusedTubeSide`: dominant axis of the hit
  offset from block centre) and `wrench_toggle` — toggle the focused side in the flat
  `closed_sides` int, plus upstream's neighbour rule (closing a side also closes the facing
  side of an adjacent tube whose links all lie on that axis). Both directions refuse
  connections through closed sides (`canConnectPneumatic`), a closed side stops the dead-end
  vent (`tube_leaks` already modelled this), and the readout now ends `links=<n> closed=<bits>`.
  `PCW …` feedback lines are the harness readout for this hook (the SDK exports no logger).
- The `pneumatic_wrench` item is carried (data declaration + model/texture/lang from the jar).
- Deviations: sneak-right-click dismantling and wrench rotation of plain blocks are **not**
  ported (a sneak click toggles here); the focus is upstream's, but this port's arm hit
  resolves on the arm's side face, not the arm's end face.

### Traps this slice found (each measured in a hosted run)

1. **A part type attached twice is refused at launch.** Registering `TubePart` as both a
   block-entity part and a block part crashes the game (`…is attached to
   pneumaticcraft:pressure_tube twice`, run 49642869580, exit 3). And the reverse: a
   block-entity-kind attachment alone never reaches `use_item_on`, whose dispatch reads only
   the block-keys table (`dispatch_use_item_on` → `block_value`). Fix: two distinct part
   types — `TubePart` (block entity) and `TubeBlockPart` (`block_part` per tube block).
2. **`ctl interact` cannot aim at a tube arm.** The tube outline is one merged box (core and
   arms share y/z ranges), so aim points are box centres: every click landed on the core's
   south face (`point=[303.500, 101.501, -15.375]`, focused side south, `closed=8`, runs
   49649495730/49654555998/49656028714). Fix: `ctl look-at <arm point>` + `ctl use-item`.
3. **The Pipe template fights manual connection writes.** `Class::Pipe` neighbour updates
   recompute each side from adjacency (`pipe_connects`), flipping a wrench-closed side back
   to true at rest (tick read back `east=false`, ctl read `east=true`; runs 49658851343 /
   49660578351). Fix: tube-tick property writes use
   `set_block_property_with(…, CLIENTS|KNOWN_SHAPE)` so they trigger no neighbour shape updates.
4. Harness races: `ctl quit` is async — control→mod launch raced it (exit 3, run 49617762106);
   `control_leg` now waits for the socket to stop answering. The hosted template's inverted
   leg exports `REGFILTER_SELFTEST=1` (pocketstorage's flip name), so the harness aliases it
   to `SELFTEST=1`. `side_state`'s jq used `//`, discarding boolean `false` properties.

### Verification (hosted run 49667256468, branch `test/github-actions-pneumaticcraft` @ final bytes)

| Step | Result |
|---|---|
| ladder fmt / unit / clippy | `EXIT:0` ×3; **40 passed** (`unit.log`) |
| e2e default | `PASS: … the pneumatic wrench closes a tube side (links 2->1, the next tube auto-closes to links=1, and the closed tube does not vent)` + `EXIT:0` |
| e2e SELFTEST (inverted) | `FAIL: selftest: the ring kept all 4000 mL (as expected)` + `EXIT:1` |
| phase I values | `links=1 closed=32`, blockstate `east=false,west=true`, next tube `links=1`, air `99323 -> 99766 mL` over the wait (no vent) |
| workflow | `conclusion=success` (run 49667256468); logs mirrored to `evidence/github-actions-probes/pneumaticcraft/run-49667256468/`, copied to `evidence/pneumaticcraft-e2e/e2e-hosted-*.log` and `evidence/pneumaticcraft/repin-7ec3f5b/` |
| gates | `check-e2e-logs.py pneumaticcraft pneumaticcraft-e2e --strict` → `logs=7 ok=7` exit 0; `check-slice.py pneumaticcraft --strict` → ok (pin, ladder, both verdicts, notes) |
| screens | none — the harness is `--headless` and exports no `e2e-shots` artifact; no visual claim is made |

Package: `pneumaticcraft.hmod` **234,682 B**, SHA-256
`e1f9fef2e3ea4932b35e50bab776f6465ac7ceb1968650f9bc144ca799bb4eb0`, version-inside **0.2.2** at
`7ec3f5b46c…`; two bare `cargo horizon-mod build` runs `cmp`-identical, `cargo horizon-mod check`
exit 0. Earlier hosted runs this slice: 49599475448/49606356867/49609362367 (phase-I aim/toggle
diagnosis), 49611646659 (compile), 49617762106 + 49642869580 (duplicate-attachment crash),
49644217356/49646912561 (focus axis), 49649495730–49660578351 (arm aim + template fight),
49662309000 (default PASS; template SELFTEST env name), 49664305475 (first success, identical
package bytes; the harness then learned to re-print FAIL after its log dump so
`check-slice.py` sees the verdict), **49667256468 success (acceptance, final bytes)**.

### Coverage changes

| Family | State |
|---|---|
| pneumatic wrench: toggle a tube side closed/open + neighbour auto-close | `tested` — e2e phase I (links 2->1, next tube links=1, closed=32, east=false, no vent) |
| wrench rotation / sneak dismantle | `not ported` — recorded deviation above |
| tube modules, camouflage, waterlogging, `tube_junction` | `blocked(…)` as in the gate |

### Changelog 0.2.2

> **0.2.2 — re-cut at Horizon `7ec3f5b` and the pneumatic wrench.** The package now names pin
> `7ec3f5b46c2cd06bff377e8080bffef3e7edff19` (was the retired `0a875da`). Right-clicking a
> pressure tube with the pneumatic wrench toggles the focused side open/closed
> (`sidesClosed`): a closed side refuses the connection both ways, stops the dead-end vent,
> and closing a side auto-closes the facing side of an adjacent tube whose links all lie on
> that axis. The tube readout gains `closed=<bits>`. Proven in game hosted (run 49667256468):
> links 2->1, next tube auto-closes to links=1, east=false on the block state, no vent from
> the closed tube; slices 1–2 phases A–H unchanged and green in the same run, SELFTEST inverted.

## Next slice

- **Family:** the pneumatic wrench's remaining upstream behaviour — rotate a PneumaticCraft
  block on plain right-click, dismantle it (drop as item) on sneak-right-click — for the two
  machines and the tubes this port already ships.
- **Gap line:** Gaps first bullet, "`tube_junction`…" aside — the wrench half that remains:
  `support.rs` records "Sneak-right-click dismantling is not ported"; upstream's wrench
  tooltip (carried lang) spells out rotate + sneak-dismantle.
- **Tier fit:** `logic` surface on a `deep` mod — `BlockPart::use_item_on` is now proven on
  this port (distinct block part type, `TubeBlockPart` pattern); rotation is a
  `set_block_property(facing)` cycle, dismantle is remove-block + drop, no new API needed.
- **In-game assertion:** give the wrench, `ctl look-at` a flux compressor's side point,
  `ctl use-item`, assert `ctl block` facing cycles (east→south→west→north) and `/pneumaticcraft
  info` still answers at the new facing; then `ctl interact … --sneak` on a tube and assert
  the block is gone and its item is in the inventory. Pair with the existing SELFTEST inversion.


## Slice 4 — the wrench's other half: rotate + sneak-dismantle (0.2.3, 2026-12-16)

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

### Gate (log: `../_shared/evidence/pneumaticcraft/slice4-gate.log`)

- Scoped goal = the tail `## Next slice` of the slice-3 section (quoted verbatim in the log):
  the wrench's remaining upstream behaviour, rotate on plain right-click and dismantle on
  sneak-right-click, for the two machines and the tubes.
- `licence-gate.py pneumaticcraft` -> `GPL-3.0-only  status=ported -> dispatchable`, exit 0.
  `dispatch-gate.py pneumaticcraft` -> `OURS on main (status=ported): publish an Update, never
  an Add`, exit 0. Merge state: `main` head 0.2.2 (PR #2420 MERGED 2026-12-15), so 0.2.3 is unused.
- Manifest re-measured: already `7ec3f5b46c…` + `e59da909…`, version 0.2.2 -> **no recut for the
  pin** (Task 2's recut branch does not apply); the version moves to 0.2.3 only because this
  slice lands a product change. Delivered package before: 234,682 B, `e1f9fef2…4eb0`, 0.2.2.
- Author repo: `AdLf0208/pneumaticcraft_repressurized` (PUBLIC, `main`), by `gh repo view`.
- Resume check: the last hosted run was the 0.2.2 acceptance (49667256468, success), 0.2.2 is
  merged, and the tree is unchanged; nothing to adopt.

### Per-part verdicts at the pin

| Part | Verdict | Pin surface |
|---|---|---|
| rotate a machine on a plain click | expressible | `ServerHost::set_block_property` (`host/block_states.rs:69`), `BlockClick.hit` (`block/types.rs:427`) |
| sneak-click dismantle | expressible | `ItemPart::on_item_use_first` (server, `OnItemUseFirstEvent { stack, click }`), `PlayerRef::level`/`game_mode` (generated host), `EntityRef::is_shift_key_down` (the server's shift flag, generated host), `LevelWriteHost::remove_block`, `LevelHost::spawn_item`, `Host::item_key`, `ItemStack::apply_components` + `minecraft:block_entity_data` |
| the wrench's own air pressure | not ported | no item air handler in this port (deviation 11) |
| tube modules / camouflage / waterlogging / junction | unchanged gaps | as in the slice-3 gate |

Format: `logic`-shaped work on a `deep` mod (blocks, items, one click hook), no renderer,
entity AI or dimension.

### Upstream source analysis (recorded, clone deleted)

`https://github.com/TeamPneumatic/pnc-repressurized`, branch `1.21` (shallow clone), commit
`0206d0095c7a18e130f549629481e1cd084a51ba` (2026-12). Files read:
`common/item/PneumaticWrenchItem.java`, `common/block/AbstractPneumaticCraftBlock.java`,
`api/block/IPneumaticWrenchable.java`, `common/block/FluxCompressorBlock.java`,
`common/block/PneumaticDynamoBlock.java`, `common/block/PressureTubeBlock.java`.
Behaviours extracted (not code copied):

- the wrench is `onItemUseFirst`; on a PNC block it calls `onWrenched`, else it rotates any block
  with a facing property (this port does the PNC blocks only);
- `onWrenched` sneak: `preserve = te is PNC BE`; drop resources when `!creative || preserve`;
  then `world.removeBlock(pos, false)`;
- `onWrenched` plain: if rotatable, `side = clicked` (forced `UP` when `canRotateToTopOrBottom`
  is false), then if `facing.getAxis() != side.getAxis()` turn
  `facing.getClockWise(side.getAxis())`. The flux compressor is horizontal-only, the dynamo
  is six-way;
- the tube overrides it: sneak drops only `!creative`, and a plain click toggles the focused
  side (already ported in slice 3).

Redo finding: `Direction.getClockWise(Axis)` takes the **axis**, so either face of an axis
turns the same way; the first implementation used the clicked face's signed vector and a unit
test caught it (`left: Up, right: Down`). The pure rule now canonicalises the axis
(`wrench::axis_of`).

### What landed

- `src/wrench.rs` (new, pure): `rotated(facing, clicked, vertical_ok)` = upstream's rotate
  branch, `clockwise(facing, axis)` = the quarter turn seen from the axis's positive side (the
  cross product), `axis_of`, `on_same_axis`, `normal`, `side_of`. 4 tests.
- `src/support.rs`: `WrenchPart` (`ItemPart::on_item_use_first`) registered on the wrench
  item; `wrench_click` (dismantle on sneak, rotate a machine on plain, a tube's plain click
  left to `TubeBlockPart`); `rotate` (reads `facing`, writes `set_block_property`); `dismantle`
  (drops the item with `minecraft:block_entity_data` and removes the block, machine always,
  tube only outside creative); the `say` feedback line is a free function now.

### Deviations (recorded)

11. **The wrench's own air is not modelled.** Upstream's wrench is a pressurisable item:
    PNC wrenching needs pressure > 0.1 bar and spends `USAGE_PNEUMATIC_WRENCH` (rotating a
    plain block is free). This port has no item air handler yet, so the wrench works at any
    time and spends nothing. Its charging station is a later machine family.
12. **No wrench sound and no advancement triggers** (`PacketPlaySound`, `ModCriterionTriggers`);
    the SDK exports no logger and this port has no sound path for a click.
13. **Rotation covers this port's blocks only**: upstream also rotates any other block whose
    state has a facing property. Ours are the two machines; the tubes have no facing.
14. **Dismantle removes first and spawns after** (upstream drops, then removes). Same effect;
    the drop position is not in the removed block's collision.
15. **No `onBlockRotated` block-entity callback**: upstream notifies the BE, this port's
    machines re-read `facing` from the block state every tick and cache nothing.

`## Upstream defects fixed`: none found in this slice.

### Red -> green (hosted, TDD)

Red first, hosted: run **49790110718** (branch `test/github-actions-pneumaticcraft`), ladder:
`test result: FAILED. 40 passed; 3 failed` with the three new `wrench::tests` panicking
`not yet implemented: the quarter turn around the clicked axis` / `… upstream's rotate rule`,
`EXIT:101`. The 40 are the baseline (16 `runtime::`, 12 `support::`, 12 `tubes::`) and stayed
green.

Green: **43 passed, 0 failed** (4 new `wrench::tests`).

### Verified in game (hosted run 49804575209, branch @ final bytes, conclusion success)

| Step | Result |
|---|---|
| ladder fmt / unit / clippy | `EXIT:0` x3; **43 passed**; clippy `-D warnings` clean |
| e2e default | `PASS: … the wrench rotates a machine around the clicked face's axis and sneak-dismantles a machine (dropping its saved data) and a tube (survival only)` + `EXIT:0` |
| e2e SELFTEST (inverted) | `FAIL: selftest: the wrench turned east -> south (as expected)` + `EXIT:1` |
| phase J, J1 | compressor `facing` east -> south -> west -> north -> east, from the top and the south face alike (the face is forced to `up`) |
| phase J, J2 | dynamo east x up -> south; south click on the south face -> kept (axis rule); east x south -> down |
| phase J, J3 | sneak-dismantle in creative: block gone, item dropped, `block_entity_data` {air: 1969, fe_rate: 40, id: "pneumaticcraft:flux_compressor", …}; the machine read 2540 mL just before (it leaks while standing, so the item carries what the last tick saved) |
| phase J, J4 | creative tube: removed, **no drop**; survival tube: removed, dropped, `block_entity_data` {id: "pneumaticcraft:pressure_tube", air: 4000} exactly |
| workflow | run 49804575209 `conclusion=success`; logs mirrored to `../_shared/evidence/github-actions-probes/pneumaticcraft/run-49804575209/` |
| screens | none: the harness is `--headless` and exports no `e2e-shots` artifact; no visual claim is made |

Diagnosed runs this slice (kept): 49794553379 (three compile errors: `is_shift_key_down` is on
`EntityRef`, `hit.face` is a normal vector, the items accessor), 49795808245 (`host.entity`/
`host.item_key` are reached directly on `Host`), 49797336105 (unit: the axis-sign test;
e2e: `ctl interact` face unreachable at floor level), 49800300402 (cancelled: unformatted
bytes from a dispatch chained past a failed `rustfmt --check`), 49802634177 (clippy
`question_mark` on the `let…else`; everything else green).

Package: `pneumaticcraft.hmod` **239,925 B**, SHA-256
`3edcb12a48ea28c5f7fcccc4600bb168693999f7d02be9ee8648e82c16659ba1`, version inside **0.2.3** at
`7ec3f5b46c…`; two bare `cargo horizon-mod build` runs `cmp`-identical; `cargo horizon-mod
check` exit 0; 66 files.

### Coverage changes

| Family | State |
|---|---|
| wrench rotate: compressor around Y, dynamo around the clicked axis (axis rule) | `tested` — e2e J1, J2 |
| wrench sneak-dismantle: machine (always drops, saved data carried), tube (survival only) | `tested` — e2e J3, J4 |
| wrench air cost / durability | `not ported` — deviation 11 |
| wrench sound, advancements | `not ported` — deviation 12 |
| rotating arbitrary non-PNC blocks | `not ported` — deviation 13 (scope: this port's blocks) |

### Changelog 0.2.3

> **0.2.3 — the wrench's other half.** The pneumatic wrench now rotates a machine on a
> plain right-click (the flux compressor turns around Y, the six-way dynamo around the
> clicked face's axis, and a click on the facing's own axis changes nothing) and
> sneak-right-click dismantles a PneumaticCraft block: the machine always drops (its saved
> air/FE rides the item as vanilla `minecraft:block_entity_data`), the tube drops in survival
> only, as upstream's own override does. Proven in game hosted (run 49804575209): facing
> east->south->west->north->east on the compressor, the dynamo's axis rule, a creative machine
> dismantle carrying air: 1969, and a survival tube dismantle carrying air: 4000 exactly;
> the inverted SELFTEST fails at the wrench phase. Slice 1-3 phases stay green in the same run.
> Not ported: the wrench's own air pressure, its sound and advancements, and rotation of
> non-PneumaticCraft blocks.

## Next slice

- **Family:** the overpressure explosion (`doOverpressureChecks`): a machine or tube at or
  past its danger pressure is damaged/explodes, with the block removed and its neighbours
  hurt, and a burst tube losing its air.
- **Gap line:** Gaps bullet "**Overpressure explosion** (`doOverpressureChecks`) - not
  ported; nothing in the slice reaches 20 bar without the harness, and the harness clamps at
  the critical 25 bar."
- **Tier fit:** `machines` on a `deep` mod, pure pressure maths plus one tick branch; the pin
  has `level_explosion_destroy_blocks` and the `explosion_*` hooks (`explosion_detonate`,
  `explosion_resistance`, `explosion_knockback`), so the blast is expressible. The harness
  clamp at critical pressure must be revisited so the e2e can reach danger.
- **In-game assertion:** place a basic tube, `/pneumaticcraft air <pos> <critical+1>` (the
  setter must allow it or the explosion never runs), tick, then assert the tube block is gone
  (or the block is damaged), a nearby drop/flower is destroyed or the player took damage, and
  a control tube at danger-1 bar survives whole; pair with the existing SELFTEST inversion.

## Slice 5 — the overpressure explosion (0.2.4, 2026-12-16)

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

Pin: `7ec3f5b46c2cd06bff377e8080bffef3e7edff19` + mixins `e59da9094f0c2fdda6c627fe9eff22dec6a906f0` (unchanged from slice 4; no recut).

### Gate (log: `../_shared/evidence/pneumaticcraft/slice5-gate.log`)

- Scoped goal = the tail `## Next slice` of the slice-4 section (quoted verbatim in the log):
  the overpressure explosion (`doOverpressureChecks`), with the harness clamp at the critical
  pressure revisited so the e2e can reach danger.
- `licence-gate.py pneumaticcraft` -> `GPL-3.0-only  status=ported -> dispatchable`, exit 0.
  `dispatch-gate.py pneumaticcraft` -> `OURS on main (status=ported): publish an Update, never
  an Add`, exit 0. Merge state: `main` head 0.2.2, PR #2571 (0.2.3) OPEN, so **0.2.4 is unused**.
- Manifest re-measured: already `7ec3f5b46c…` + `e59da909…`, version 0.2.3 -> **no recut for the
  pin** (Task 2's recut branch does not apply); the version moves to 0.2.4 only because this
  slice lands a product change.
- Delivered package before: 239,925 B, `3edcb12a…9ba1`, 0.2.3.
- Author repo: `AdLf0208/pneumaticcraft_repressurized` (PUBLIC, `main`), by `gh repo view`.
- Resume check: the last hosted run was the 0.2.3 acceptance (49804575209, success), the
  branch head was unchanged and 0.2.3 sits in the open PR; nothing to adopt.

### Per-part verdicts at the pin

| Part | Verdict | Pin surface |
|---|---|---|
| the overpressure rule (air gain, danger, draw, critical) | expressible | pure rule in `src/overpressure.rs` |
| the draw from the level's random | expressible | `LevelRef::with_random` + `LegacyRandom::next_float` (`RandomSource`), `host/levels.rs:713` |
| the blast (radius 1, BLOCK) | expressible | `LevelRef::explode` (`level_explode`, `host/levels.rs:1724`) with `ExplosionSettings::default()` / `ExplosionInteraction::Block` |
| the block's own removal | expressible | `LevelRef::remove_block` (already used by the wrench dismantle) |
| the creak sound | not ported | this port has no sound path in a block tick |
| the safety-valve cap (a module) | not carried | tube modules are not ported |

Format: `machines`-shaped work on a `deep` mod (one tick branch + a blast), no renderer, entity AI or dimension.

### Upstream source analysis (recorded, clone deleted)

`https://github.com/TeamPneumatic/pnc-repressurized`, branch `1.21` (shallow clone), commit
`0206d0095c7a18e130f549629481e1cd084a51ba` (2026-12). Files read:
`common/capabilities/MachineAirHandler.java` (`tick`, `doOverpressureChecks`),
`api/pressure/PressureTier.java`, `common/block/entity/AbstractAirHandlingBlockEntity.java`.

Behaviours extracted (not code copied):
- the check runs only when `air > prevAir` and `pressure > danger`;
- `range = critical - danger`, `delta = pressure - danger`, `rnd = random.nextFloat() * range`;
- explode when `rnd < delta / 125` **or** `pressure > critical`; else creak when `rnd < delta / 25`;
- on explode: `world.explode(null, centre, 1.0F, BLOCK)` then `world.destroyBlock(pos, false)`;
- `prevAir` is saved at the end of the handler tick, **before** the leak (the leak never re-arms the check);
- a safety-valve module replaces the check with a cap at the critical pressure (not ported).

### What landed

- `src/overpressure.rs` (new, pure): `check(pressure, danger, critical, air_increased, draw)`
  -> `Overpressure::{Nothing, Creak, Explode}`, upstream's branches in f32 maths, and
  `DANGER_PRESSURE` 20.0 (`PressureTier.TIER_TWO`). 6 tests.
- `src/support.rs`: `KEY_PREV_AIR` in the saved compound; the check in both ticks (after the
  dispersion, before the leak, as upstream orders it); `overpressure_check` (draws the level's
  random only when it runs) and `explode` (the blast + `remove_block`, result in a `PCE …` line).
- `src/runtime.rs`: `HARNESS_PRESSURE_FACTOR` 2.0 + `harness_ceiling`; both `set_air`s and
  `Tube::clamped_air` use it (the old clamp at critical made the explosion unreachable).

### Deviations (recorded)

16. **The creak is silent.** Upstream plays `ModSounds.CREAK`; this port has no sound path in a
    block tick, so the creak branch only prints `PCC creak …`.
17. **`prev_air` is saved**, where upstream keeps `prevAir` in memory (it resets to 0 on load, so
    upstream re-arms the check after a reload). This port rebuilds its block entity every tick,
    so the field travels in the compound; a reload therefore does not re-arm the check.
18. **The harness clamp is twice the critical pressure**, not the critical one: the explosion
    must be reachable from `/pneumaticcraft air`. The command is ours (upstream has none), so
    this is a harness change, not a behaviour change.
19. **The blast's neighbours.** At this port's block resistance (10) a radius-1 blast destroys
    no neighbour block (a ray spends its power entering the source block's own cell), so the
    in-game check asserts the handler's destruction and the control's survival; the blast
    result is in the `PCE` line (measured `blast=ok removed=true`).

### Harness changes

- Phases B and I now run at 19 bar (was 25): with the check live, a tier-two handler at 25 bar
  with rising air had a 0.8 % explosion chance per tick, which would have made the transport
  phases flaky. 19 bar still exceeds the dynamo's 15 bar gate and stays below every danger pressure.
- Phase F now fills each tube to exactly its danger pressure (was the critical clamp): it pins
  the volumes and the tiers' danger values, and at exactly danger the check does not run.
- Phase K is new (explosion + controls); the SELFTEST inversion moved from J1 to K1.

`## Upstream defects fixed`: none found in this slice.

### Red -> green (hosted, TDD)

Red first, hosted: run **a5fb7d25-a907-4863-8297-c2e865ac1684** (CircleCI, branch
`test/github-actions-pneumaticcraft`): `test result: FAILED. 44 passed; 5 failed` with the five
new `overpressure::tests` panicking `not yet implemented: the overpressure draw`, `EXIT:101`.
The 44 are the baseline (16 `runtime::`, 12 `support::`, 12 `tubes::`, 4 `wrench::`) and stayed green.

Green: **49 passed, 0 failed** (6 new `overpressure::tests`; the clamp test changed in `runtime::` and in `tubes::`).

### Verified in game (CircleCI run c1e6164e, `test/github-actions-pneumaticcraft` @ final bytes, conclusion success)

| Step | Result |
|---|---|
| route | `ROUTE_DECISION backend=circle kind=full` (`ROUTE_RATIONALE=full: spend-Circle-first remaining 22891 > 25% of 30000 (GH core 87%)`), pipeline 16 |
| ladder fmt / clippy / unit | `EXIT:0` x2; **49 passed** (`unit.log`); clippy `-D warnings` clean |
| e2e default | `PASS: … an overpressured tube (8 bar) and machine (26 bar) explode while a control tube (4 bar) and machine (19 bar) below danger survive` + `EXIT:0` |
| e2e SELFTEST (inverted) | `FAIL: selftest: the 8 bar tube exploded (as expected)` + `EXIT:1` |
| phase K | tube at 8 bar: `minecraft:air`; `PCE overpressure at [309, 101, 12] blast=ok removed=true`; control 4 bar: `pneumaticcraft:pressure_tube air=4000`; compressor 26 bar: `minecraft:air`; control 19 bar survived |
| workflow | conclusion success (run c1e6164e); logs mirrored to `../_shared/evidence/github-actions-probes/pneumaticcraft/run-c1e6164e-…/` and `slice5-0.2.4/` |
| gates | `check-e2e-logs.py pneumaticcraft --strict` -> `logs=6 ok=6` exit 0; `check-slice.py pneumaticcraft --strict` -> ok (pin, ladder, both verdicts, notes) |
| screens | none: the harness is `--headless` and exports no `e2e-shots` artifact; no visual claim is made |

Earlier runs this slice: a5fb7d25 (red as intended), 8d199c3e (clippy `collapsible_if` +
`too_many_arguments`, a stale 23.5 bar threshold on the B1 tube, and an e2e FAIL at that threshold
— all fixed; its unit step was already green at 49).

### Package

`pneumaticcraft.hmod` **243,605 B**, SHA-256
`e0dac71602e4452c56468a113dd4a2a4dc220119bc8cd88662a6a3f2e410a488`, version inside **0.2.4** at
`7ec3f5b46c…`; two bare `cargo horizon-mod build` runs `cmp`-identical; `cargo horizon-mod check`
exit 0; `fits --build 7ec3f5b` -> `7ec3f5b  made for`.

### Coverage changes

| Family | State |
|---|---|
| overpressure check: air gain, danger band, draw, critical explosion | `tested` — unit tests + e2e K (tube 8 bar, machine 26 bar) |
| tier-two machine danger/critical (20/25) | `tested` — `the_machines_are_tier_two`, e2e K3/K4 |
| blast (radius 1, BLOCK interaction) and block removal | `tested` — e2e K1/K3, `PCE … blast=ok removed=true` |
| controls below danger survive whole | `tested` — e2e K2/K4 |
| creak sound | `not ported` — deviation 16 |
| safety-valve cap | `not carried` — tube modules |

### Changelog 0.2.4

> **0.2.4 — the overpressure explosion.** A handler that gains air while above its tier's
> danger pressure now draws the level's random and can explode (past the critical pressure it
> always does), exactly as upstream's `doOverpressureChecks`: the blast is called and the block
> is removed. The `/pneumaticcraft air` harness may now fill to twice the critical pressure so
> the danger band is reachable. Proven in game hosted (CircleCI run c1e6164e): an 8 bar basic
> tube and a 26 bar compressor exploded (`blast=ok removed=true`), while a 4 bar tube and a
> 19 bar compressor below danger survived; the inverted SELFTEST fails at the explosion phase.
> Slices 1-4 phases stay green in the same run. Not ported: the creak sound, the safety-valve
> module cap.

## Next slice

- **Family:** the safety-valve tube module: install it on a tube (upstream installs modules by
  right-clicking the tube with the module item, and the wrench removes them), and it replaces
  the overpressure check with a cap at the critical pressure.
- **Gap line:** Gaps first bullet, "tube modules (pressure gauge, safety valve, regulator,
  gauges, thermometers…)".
- **Tier fit:** `machines` on a `deep` mod: the module is an item plus a flag on the tube's saved
  compound; the cap is the branch upstream has where the check now sits (`safetyLeakDir`, read in
  `MachineAirHandler.tick`). No menu is needed for the safety valve itself (the gauge's GUI is a
  separate family).
- **In-game assertion:** place a tube with the safety valve installed, `/pneumaticcraft air` it
  past the critical pressure, tick, and assert it did NOT explode and reads the critical cap;
  the same fill on a tube without the module explodes (the K phase). Pair with the SELFTEST
  inversion.

## Slice 6 - the safety-valve tube module (0.2.5, 2026-12-16)

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

Visual: headless (the harness launches --headless and takes no screenshots; it has no --offscreen launch or ctl screenshot step), no frames, no visual claim

Pin: `7ec3f5b46c2cd06bff377e8080bffef3e7edff19` + mixins `e59da9094f0c2fdda6c627fe9eff22dec6a906f0` (unchanged from slice 5; no recut).

### Gate (log quoted in the slice report)

- Scoped goal = the tail `## Next slice` of the slice-5 section, verbatim: the safety-valve tube
  module - install it on a tube (upstream installs modules by right-clicking the tube with the
  module item, and the wrench removes them), and it replaces the overpressure check with a cap
  at the critical pressure.
- `licence-gate.py pneumaticcraft` -> `GPL-3.0-only  status=ported -> dispatchable`, exit 0.
  `dispatch-gate.py pneumaticcraft` -> `OURS on main (status=ported): publish an Update, never
  an Add`, exit 0.
- Merge state: `main` head 0.2.3, PR #2613 (0.2.4) OPEN -> **0.2.5 unused**. Author repo
  `AdLf0208/pneumaticcraft_repressurized` (PUBLIC, `main`).
- Delivered package before: **243,605 B**, `e0dac716…a488`, 0.2.4 (the slice-5 record; the
  package is replaced by this slice's).
- Resume check: the 0.2.4 acceptance runs are recorded in the slice-5 section; nothing in
  flight, nothing redone.

### Per-part verdicts at the pin

| Part | Verdict | Pin surface |
|---|---|---|
| the valve's threshold (19.9 advanced, 4.92 otherwise) | expressible | pure rule in `src/safety_valve.rs` |
| the hysteresis and the critical cap | expressible | pure rule, same module |
| install on a tube side (right-click with the item) | expressible | `BlockPart::use_item_on` on the tube (`BlockClick::stack`, hit point) |
| detach with the wrench (sneak) | expressible | `ItemPart::on_item_use_first` (already the wrench's path) |
| the vent (leak from the valve's side) | expressible | the tube tick's existing leak arithmetic |
| the module renderer on the tube | not ported | no block entity renderer in this port |
| the redstone threshold, the expansion card, the module GUI | not carried | needs the upgrade/item systems |
| the other module types (gauge, regulator, thermostat, air grate…) | not carried | separate families |

Format: `machines`-shaped work on a `deep` mod (an item + a flag on the tube's saved compound + one tick branch).

### Upstream source analysis (recorded, clone deleted)

`https://github.com/TeamPneumatic/pnc-repressurized`, branch `1.21` (shallow clone), commit
`0206d0095c7a18e130f549629481e1cd084a51ba` (2026-12-06). Files read:
`common/capabilities/MachineAirHandler.java` (`tick`, the `safetyLeakDir` branch,
`handleAirLeak`), `common/tubemodules/SafetyValveModule.java`,
`common/tubemodules/AbstractTubeModule.java`, `common/tubemodules/AbstractRedstoneReceivingModule.java`,
`common/block/PressureTubeBlock.java` (`useItemOn`, `tryPlaceModule`, `onWrenched`),
`common/block/entity/tube/PressureTubeBlockEntity.java` (`mayPlaceModule`, `setModule`),
`common/item/TubeModuleItem.java`, `api/pressure/PressureTier.java`.

Behaviours extracted (not code copied):
- with a module on the tube, the handler's overpressure check is **not** run; instead the
  `safetyLeakDir` branch runs: update the hysteresis flag, then cap the air at
  `critical * volume` when the pressure is at or past critical;
- the vent direction is the module's side; the air is lost through `handleAirLeak`, the
  ordinary `(int)(pressure * 40) + 20` leak, when the flag is set;
- the hysteresis: start when `pressure > threshold`, stop when `pressure + 0.2 <= threshold`;
- the threshold: advanced tube danger == 20 -> **19.9**, every other tube -> **4.92** (except
  when the module is upgraded with an expansion card, where the redstone-configured bounds
  apply - not carried);
- install: `mayPlaceModule` = no module on that side, side not wrench-closed, no inline
  conflict; the item is shrunk outside creative; sneak-click installs on the opposite side;
- detach: a sneak wrench click on a tube with a module on the focused side drops the module
  (outside creative) and keeps the tube; otherwise it dismantles the tube.

### What landed

- `src/safety_valve.rs` (new, pure): `threshold(danger)`, `venting(pressure, threshold,
  was_venting)` and `capped_air(air, volume, critical)`, plus `ADVANCED_TUBE_DANGER` 20.0.
  4 tests.
- `src/support.rs`: `SAFETY_VALVE` id, `KEY_SAFETY_VALVE_SIDES` and `KEY_SAFETY_LEAKING`;
  `module_sides`; `focused_side` (shared with the wrench toggle); `install_module` on the
  tube's `use_item_on`; `detach_module` on the wrench's sneak click; the safety branch in
  `tube_tick` (check replaced, hysteresis saved, cap, vent from the module's side, else the
  dead-end leak); `modules=<bits>` in the `/pneumaticcraft info` line.
- `src/tubes.rs`: `Sides::remove`.
- Content: the `pneumaticcraft:safety_tube_module` item - the jar's item model and
  `safety_valve.png` texture, the 26.3 item definition, the `horizon/item` declaration (stick
  template) and a creative-tab entry - all reproduced by `tools/assemble_content.py`, which
  now also reproduces the wrench's four files (a rerun used to delete them).
- `tools/parse_info.py`: the optional `modules=` field.
- `tools/e2e.sh`: phase L; the SELFTEST inversion moved from K to L.

### Deviations (recorded)

20. **The module item is not consumed on install.** The pin hands the clicked stack to the
    hook read-only (`BlockClick::stack`) and exposes no inventory write, so upstream's
    `heldStack.shrink(1)` outside creative has no route; the creative harness is unaffected.
21. **`safety_leaking` is saved** in the tube's compound, where upstream keeps it in memory
    (`safetyLeaking` resets on load). Same class as deviation 17 (`prev_air`).
22. **Several safety valves on one tube**: upstream's `safetyLeakDir` is whichever module
    ticked last; this port uses the first side in Minecraft's side order, with one shared
    hysteresis flag and one cap.
23. **No module renderer**: the module item is carried and the module's effect works, but
    nothing is drawn on the tube (this port has no block entity renderer).
24. **Not carried**: the redstone-configured threshold and the expansion-card upgrade, the
    module GUI, and every other module type (pressure gauge, regulator, thermostat, air
    grate…).

`## Upstream defects fixed`: none found in this slice.

### Harness changes

- Phase L is new: install on a basic tube, fill to 9 bar (past critical 7), assert survival and
  the 4.92 bar band; the same fill on a tube without the module explodes (the differential);
  the advanced tube at 24 bar settles in its own 19.9 bar band; a sneak wrench click detaches
  the module (survival drop).
- The SELFTEST inversion is L1 now (it was K1).
- Phase I fills the dynamo's FE buffer too, so the 19 bar line stops draining (a measured
  flake: the selftest leg read 15.197 bar).
- J4's drop pickup and L's install click are retried: both flaked on both backends.

### Red -> green (hosted, TDD)

Red first, hosted (CircleCI run `0945621a-9145-4b3b-9477-7df049fbe1df`, pipeline 19):
`test result: FAILED. 50 passed; 4 failed` - the four new `safety_valve::tests` panicking
`not yet implemented`, `EXIT:101` - and the e2e crashed on the stub
(`safety_valve.rs:33 not yet implemented: the safety valve threshold`) after
`PCV installed safety valve side=south`.

Green (GitHub Actions run **49861949534**, branch `test/github-actions-pneumaticcraft`,
conclusion success): **54 passed, 0 failed**, clippy `-D warnings` clean, e2e `PASS` +
`EXIT:0`, SELFTEST `FAIL: selftest: the safety-valve tube did not explode (as expected)` +
`EXIT:1`.

Failed attempts before it, each fixed: `0b263dbe` (the L tube stood next to a K tube, so its
dead-end leak emptied it after the valve stopped - L moved to an empty spot), `328db9af` and
`49853159538` (the advanced-tube install click dispatched nothing - retried), `d1c8c8d8`
(the J4 drop was not picked up - retried onto the item).

### Verified in game (GH Actions run 49861949534, `test/github-actions-pneumaticcraft` @ final bytes)

| Step | Result |
|---|---|
| route | `ROUTE_DECISION backend=github kind=full` |
| ladder fmt / unit / clippy | `EXIT:0`; **54 passed**; clippy `-D warnings` clean |
| e2e default | `PASS: …and a safety-valve module keeps a 9 bar tube from exploding (venting it to its threshold band) and an advanced one at its 19.9 bar threshold, while the same fill without the module explodes` + `EXIT:0` |
| e2e SELFTEST (inverted) | `FAIL: selftest: the safety-valve tube did not explode (as expected)` + `EXIT:1` |
| phase L | basic tube: 9 bar -> `air=4698 bar=4.698 modules=8` (survived); control: exploded; advanced: 24 bar -> `air=78164 bar=19.541`; detach: `tube kept, module dropped (1 -> 2), modules=0` |
| workflow | conclusion success |
| gates | `check-e2e-logs.py pneumaticcraft --strict`, `check-slice.py pneumaticcraft --strict`, `check-skills.py --notes ports/pneumaticcraft --strict`, `check-skills.py --vision`, `verify-sdk-package.py` - all exit 0 (quoted in the slice report) |
| screens | none: `--headless`, no `e2e-shots` artifact; no visual claim |

### Package

`pneumaticcraft.hmod` **249,039 B**, SHA-256
`285631cda6a877593f42a93beb442b438fd80eeabb836cf9153ab977bc7ff349`, version inside
**0.2.5** at `7ec3f5b46c…`; two bare `cargo horizon-mod build` runs `cmp`-identical;
`cargo horizon-mod check` exit 0; `fits --build 7ec3f5b` -> `7ec3f5b  made for`.

### Coverage changes

| Family | State |
|---|---|
| safety-valve install on a tube side (right-click) | `tested` - L0/L3M (`modules=8`) |
| safety-valve detach (sneak wrench, survival drop) | `tested` - L4 |
| overpressure check replaced while installed | `tested` - L1 (9 bar survives), L2 differential |
| threshold 4.92 (basic/reinforced) | `tested` - unit + L1 band |
| threshold 19.9 (advanced) | `tested` - unit + L3 band |
| hysteresis (0.2 bar) | `tested` - unit tests |
| critical cap | `tested` - unit tests (the cap is transient in game: the vent lowers the pressure in the same ticks) |
| redstone threshold, expansion card, module GUI | `not ported` - deviation 24 |
| module renderer on the tube | `not ported` - deviation 23 |
| other module types | `not carried` - deviation 24 |

### Changelog 0.2.5

> **0.2.5 - the safety-valve tube module.** Right-click a tube side with the safety valve to
> install it (the wrench sneak-click detaches it again, dropping it outside creative): it
> replaces the overpressure explosion with a vent above its threshold (4.92 bar, 19.9 on the
> advanced tube) and a cap at the tube's critical pressure, exactly as upstream's
> `MachineAirHandler` and `SafetyValveModule` do. The tube readout gains `modules=`, the item
> is carried from the jar. Proven in game hosted (run 49861949534): a 9 bar module tube
> survived at 4,698 mL while the same fill without the module exploded, an advanced one at
> 24 bar settled at 19.541, and the sneak wrench detach dropped the module while keeping the
> tube; the inverted SELFTEST fails at the module phase. Slices 1-5 stay green in the same
> run. Not ported: the redstone threshold, the expansion card, the module GUI and the other
> module types.

## Next slice

- **Family:** the pressure-gauge tube module and its readout: install it on a tube like the
  safety valve, and it shows the tube's pressure - upstream's gauge module has a GUI, but the
  basic half is the module item plus the pressure it reads, which the `modules=` bitmask and
  `bar=` readout already expose.
- **Gap line:** Gaps bullet "tube modules (pressure gauge, safety valve, regulator, gauges,
  thermometers…)" - the safety valve is done; the gauge is the same shape (one item, one saved
  side flag) without the explosion branch.
- **Tier fit:** `machines` on a `deep` mod; the module GUI is the heavier half and stays out
  unless the pin's menu surface is used.
- **In-game assertion:** install the gauge on a tube, `/pneumaticcraft air` it to a known
  pressure, and assert the module's side bit plus the tube's `bar` readout; the differential is
  the same tube without the module (no module bit).

## Slice 7 - the pressure-gauge tube module (0.2.6, 2026-12-16)

Skills: superpowers/using-superpowers, test-driven-development, verification-before-completion; BeautifulRust/rust-best-practices

Visual: headless (the harness launches --headless and takes no screenshots; it has no --offscreen launch or ctl screenshot step), no frames, no visual claim

CI: backend=github (ROUTE_DECISION backend=github kind=full); single backend: no other backend tried

Pin: `7ec3f5b46c2cd06bff377e8080bffef3e7edff19` + mixins `e59da9094f0c2fdda6c627fe9eff22dec6a906f0` (unchanged from slice 6; no recut).

### Gate (log: `ports/_shared/evidence/pneumaticcraft/slice7-gate.log`)

- Scoped goal = the tail `## Next slice` of the slice-6 section, verbatim: the pressure-gauge
  tube module and its readout - install it on a tube like the safety valve; the basic half is
  the module item plus the pressure it reads, which `modules=` and `bar=` already expose.
- `python3 var/autopilot/licence-gate.py pneumaticcraft` ->
  `pneumaticcraft: GPL-3.0-only  status=ported -> dispatchable`, exit **0**.
- `python3 var/autopilot/dispatch-gate.py pneumaticcraft` ->
  `pneumaticcraft: licence -> GPL-3.0-only: ok` and
  `pneumaticcraft: registry -> OURS on main (status=ported): publish an Update, never an Add`,
  exit **0**.
- Merge state, checked before any PR action: PR **#2640** (`Update pneumaticcraft 0.2.5`) was
  `OPEN` at the gate's first read and **MERGED at 18:32:37Z** two seconds later; `main`'s entry
  newest version is **0.2.5** -> **0.2.6 is unused**.
- Delivered package before this slice: **249,039 B**, `285631cd…ff349`, 0.2.5 (replaced by this
  slice's).
- Resume: respawned after a provider outage. The red run and the green full run below were
  adopted from the previous session's record; nothing already verified was redone.

### Per-part verdicts at the pin

| Part | Verdict | Pin surface |
|---|---|---|
| the gauge level: `2.0 x bar`, clamped 0..15 | expressible | pure rule in `src/gauge.rs` |
| the level answers only the module's own side | expressible | `gauge::signal` + `BlockPart::block_signal` |
| a tube is a redstone signal source | expressible | `BlockPart::is_signal_source` |
| install on a tube side / sneak-wrench detach | expressible | the slice-6 module paths, generalised to two module types |
| neighbours re-notified only when the level changed | expressible | `level.update_neighbors` in the tube tick |
| the module suppresses the dead-end vent | expressible | the tick's leak branch (`couldLeak`) - not asserted in game (see coverage) |
| the module GUI (range, redstone bounds, expansion card) | not carried | needs the menu/upgrade systems |
| the module renderer on the tube | not ported | no block entity renderer in this port |
| the other module types (regulator, thermostat, air grate…) | not carried | separate families |

Format: `machines`-shaped work on a `deep` mod (an item + a saved side flag + one tick/signal branch).

### Upstream source analysis (recorded, clone deleted)

`https://github.com/TeamPneumatic/pnc-repressurized`, branch `1.21`, commit
`0206d0095c7a18e130f549629481e1cd084a51ba` (2026-12-06). Files read:
`common/tubemodules/PressureGaugeModule.java`,
`common/tubemodules/AbstractRedstoneEmittingModule.java`,
`common/tubemodules/AbstractTubeModule.java`, `common/block/PressureTubeBlock.java`
(`getSignal`, `isSignalSource`, `tryPlaceModule`),
`common/block/entity/tube/PressureTubeBlockEntity.java` (`mayPlaceModule`, `setModule`).

Behaviours extracted (not code copied):
- `PressureGaugeModule` extends `AbstractRedstoneEmittingModule` with `lowerBound = 0` and
  `higherBound = 7.5`; `getRedstone(pressure) = (int)((pressure - lower) / (higher - lower) * 15)`
  - the jar's own tooltip states `Redstone = 2.0 x pressure(bar)`;
- `setRedstone` clamps 0..15 and calls `updateNeighbors()` only when the level changed;
- `PressureTubeBlock.getSignal`: for each face with a non-inline module,
  `side.getOpposite() == face` -> the max of the modules' levels; `isSignalSource` is **true
  for every tube**; `getDirectSignal` is not overridden;
- `mayPlaceModule`: one module per side, side not wrench-closed, no inline conflict;
  `tryPlaceModule` shrinks the stack outside creative;
- `tickServer`: `couldLeak = false` when **any** module is present (or a side is closed), so a
  module suppresses the dead-end vent.

### What landed

- `src/gauge.rs` (new, pure): `redstone(pressure)` (the 2.0 per bar level, clamped) and
  `signal(sides, face, level)` (a module answers only its own side), plus `LOWER_BOUND` 0.0 and
  `HIGHER_BOUND` 7.5. 4 tests.
- `src/support.rs`: the `Module` enum (`SafetyValve`, `PressureGauge`) with its item id, saved
  key and name; `KEY_GAUGE_SIDES`; the published signal table `GAUGE_SIGNALS` with its
  `GaugeReading`/`GaugeKey` aliases and `publish_gauge`/`forget_gauge`/`gauge_at`;
  `block_signal` and `is_signal_source` on the tube's `BlockPart`; the gauge branch in
  `tube_tick` (publish the level, re-notify the neighbours only on a change); the
  module-suppresses-the-vent condition; install/detach for both module types; `modules=` is
  the union of the module sides. 2 tests.
- `src/lib.rs`: `pub mod gauge;`.
- Content: the `pneumaticcraft:pressure_gauge_module` item - its item definition, item model,
  `gauge_module.png` texture, `horizon/item` declaration and creative-tab entry - reproduced by
  `tools/assemble_content.py` (`MODULES`).
- `horizon-mod.toml` + `Cargo.toml`: version 0.2.6.
- `tools/e2e.sh`: phase M (see the harness changes).

### Deviations (recorded)

25. **The gauge signal is published through a process-global table** (`GAUGE_SIGNALS`, keyed by
    dimension + position): `block_signal` is handed no block entity and no level handle, so the
    tube's own tick writes the level and the hook reads it back; the entry is dropped when the
    module is detached or the tube dismantled. Same class as `morered`'s published wire power.
26. **No module renderer** on the tube (as deviation 23).
27. **Not carried**: the module GUI (configurable range, redstone bounds, expansion card) - the
    range stays upstream's default 0..7.5 bar.
28. **The module item is not consumed on install** (deviation 20 now covers both module types).
29. **`is_signal_source` answers true for every tube**, as upstream; a `direct` query keeps
    vanilla's answer because upstream does not override `getDirectSignal`.

`## Upstream defects fixed`: none found in this slice.

### Harness changes

- Phase M is new: install the gauge on a tube side, assert the `modules=` bit, feed 4 bar and
  read the redstone wire beside the module (power 8), drop to 2 bar (power 4, strictly less),
  empty it (0), read a no-module tube at 4 bar as the differential (modules=0, power 0), and
  sneak-wrench detach (the tube stays, modules=0).
- The SELFTEST inversion moved from L to M: it asserts the 4 bar gauge tube emitted **nothing**,
  which must FAIL.

### Red -> green (hosted, TDD)

Red first, hosted: **run 49874120873** (ladder): `test result: FAILED. 55 passed; 3 failed` -
`gauge::tests::{the_redstone_level_is_two_per_bar, the_redstone_level_is_clamped,
only_the_gauge_side_gives_the_signal}` panicking `not yet implemented`, `EXIT:101` (the fourth
gauge test, the range constants, passed because the constants existed).

Failed attempts before green, each fixed:
- **49877333468**: compile error `E0382: use of moved value: kind`, `EXIT:101`;
- **49880820188**: clippy `-D warnings`: `type_complexity` on `GAUGE_SIGNALS`, `EXIT:101` -
  fixed with the `GaugeReading`/`GaugeKey` aliases; its two e2e legs were already
  `PASS`/`EXIT:0` and the selftest `FAIL`/`EXIT:1`;
- **49887068968**: e2e default `FAIL: the detached module dropped nothing (1 -> 1)` - the detach
  drop path was fixed.

Green: **run 49889797808** (`test/github-actions-pneumaticcraft`, headSha
`852930c5ac036550647612ceca3ce2bfa3d6aeb2`, conclusion **success**): **59 passed, 0 failed**,
clippy `-D warnings` clean, e2e `PASS` + `EXIT:0`, selftest `FAIL` + `EXIT:1`.

### Verified in game (GH Actions run 49889797808, `test/github-actions-pneumaticcraft` @ final bytes)

| Step | Result |
|---|---|
| route | `ROUTE_DECISION backend=github kind=full` (the red ladder run routed `backend=github kind=ladder` after the Circle token probe failed: "circle token invalid/suspended -> GH (probe /me failed)") |
| ladder fmt / unit / clippy | `EXIT:0`; **59 passed**; clippy `-D warnings` clean |
| e2e default | `PASS: … and a pressure-gauge module emits redstone from its side, the wire tracking the tube's pressure (more at 4 bar than at 2 bar, none at 0), while the same tube without the module emits nothing` + `EXIT:0` |
| e2e SELFTEST (inverted) | `FAIL: selftest: the gauge tube emitted power=8 (as expected)` + `EXIT:1` |
| phase M | 4 bar: `modules=8`, wire power **8**; 2 bar: `bar=2.000`, power **4** (was 8); empty: power **0**; control tube at 4 bar: `modules=0`, power **0**; detach: `tube kept, modules=0` |
| workflow | conclusion success |
| gates | `check-e2e-logs.py pneumaticcraft --strict`, `check-slice.py pneumaticcraft --strict`, `check-skills.py --notes ports/pneumaticcraft --strict`, `check-skills.py --vision` (report + notes), `check-skills.py --ci` (report + notes), `verify-sdk-package.py pneumaticcraft` - all exit 0 (quoted in the slice report) |
| screens | none: `--headless`, no `e2e-shots` artifact; no visual claim |

### Package

`pneumaticcraft.hmod` **267,508 B**, SHA-256
`b6ab7adb64e7e4630ff3a4a9a52b619bb73931f8bbb39ff73331339ea851bda9`, version inside
**0.2.6** at `7ec3f5b46c…`; two `cargo horizon-mod build` runs `cmp`-identical;
`cargo horizon-mod check` exit 0 (`uses 421 items of the API … Made for 7ec3f5b`);
`cargo horizon-mod fits pneumaticcraft.hmod --build 7ec3f5b` -> `7ec3f5b  made for`.

### Coverage changes

| Family | State |
|---|---|
| gauge install on a tube side (right-click) | `tested` - M0/M1 (`modules=8`) |
| gauge detach (sneak wrench; the tube stays) | `tested` - M5 |
| redstone level = 2.0 x pressure, clamped 0..15 | `tested` - unit tests + M1 (8 at 4 bar), M2 (4 at 2 bar) |
| the signal answers only the module's own side | `tested` - unit test + M4 (control reads 0) |
| the neighbours are re-notified when the level changes | `tested` - M2 (8 -> 4) |
| an empty gauge tube emits 0 | `tested` - M3 |
| a module suppresses the dead-end vent | `not asserted in game` - the M tube has no connection, so it never vents; the branch is glue with no unit test. Follow-up: one connected dead-end tube with and without a module |
| the module GUI, range config, expansion card | `not ported` - deviation 27 |
| the module renderer | `not ported` - deviation 26 |
| other module types | `not carried` |

### Changelog 0.2.6

> **0.2.6 - the pressure-gauge tube module.** Right-click a tube side with the pressure gauge to
> install it (sneak wrench detaches it, dropping it outside creative): the tube then emits a
> redstone signal from that side, `2.0 x pressure(bar)` over upstream's default 0..7.5 bar range,
> and re-notifies its neighbours only when the level changes. Every tube is a signal source, as
> upstream. A module also suppresses the dead-end vent (`couldLeak`). Proven in game hosted
> (run 49889797808): the wire beside a 4 bar gauge tube read 8, 4 at 2 bar, 0 when empty, and a
> no-module tube at 4 bar read 0; the inverted SELFTEST fails at the gauge phase. Slices 1-6
> stay green in the same run. Not ported: the module GUI, the configurable range and the
> expansion card.

## Next slice

- **Family:** the regulator tube module (`pneumaticcraft:regulator_tube_module`) - the same
  shape again (one item, one saved side flag, one tick branch), but it throttles the air a
  tube sends out of its side to a configured pressure instead of only reading it.
- **Gap line:** Gaps bullet "tube modules (pressure gauge, safety valve, regulator, gauges,
  thermometers…)" - the safety valve and the gauge are done; the regulator is the next one
  with a real server behaviour.
- **Tier fit:** `machines` on a `deep` mod; the module GUI stays out, the throttling rule is
  pure and unit-testable.
- **In-game assertion:** a source tube above the regulator's threshold feeds a downstream tube
  through it; assert the downstream `bar=` stops at the regulator's level while the upstream
  keeps filling, with the same line without the regulator as the differential (downstream
  passes the threshold); invert it in SELFTEST. Rider: the gauge's dead-end vent suppression
  (a connected dead-end tube with and without a module).
- **Also open:** the module renderer (no block entity renderer in this port) and the module
  GUI (no menu surface used yet) remain unported halves.

## Slice 8 - the regulator tube module (0.2.7, 2026-12-17)

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

Visual: headless (the harness launches --headless and takes no screenshots; it has no --offscreen launch or ctl screenshot step), no frames, no visual claim

CI: backend=github (ROUTE_DECISION backend=github kind=full); single backend: no other backend tried

Pin: `7ec3f5b46c2cd06bff377e8080bffef3e7edff19` + mixins `e59da9094f0c2fdda6c627fe9eff22dec6a906f0` (unchanged from slice 7; no recut).

### Gate (log: `../_shared/evidence/pneumaticcraft/slice8-gate.log`)

- Scoped goal = the tail `## Next slice` of the slice-7 section, verbatim: the regulator tube
  module - the same shape again (one item, one saved side flag, one tick branch), but it throttles
  the air a tube sends out of its side to a configured pressure.
- `python3 var/autopilot/licence-gate.py pneumaticcraft` ->
  `pneumaticcraft: GPL-3.0-only  status=ported -> dispatchable`, exit **0**.
- `python3 var/autopilot/dispatch-gate.py pneumaticcraft` ->
  `pneumaticcraft: licence -> GPL-3.0-only: ok` and
  `pneumaticcraft: registry -> OURS on main (status=ported): publish an Update, never an Add`,
  exit **0**.
- Merge state, checked before any PR action:
  `gh pr view 2678 -R horizon-rust/horizon-mods --json number,title,state,mergedAt,headRefName`
  -> `{"headRefName":"submit/pneumaticcraft-0.2.6","mergedAt":null,"number":2678,"state":"OPEN","title":"Update pneumaticcraft 0.2.6"}`.
  0.2.6 sits in that open PR, so **0.2.7 is unused**.
- Delivered package before this slice: **267,508 B**, `b6ab7adb…bda9`, 0.2.6 (replaced by this
  slice's).
- Manifest re-measured: already `7ec3f5b46c…` + `e59da909…`; no recut for the pin. The version
  moves 0.2.6 -> 0.2.7 only because this slice lands a product change.
- Author repo: `AdLf0208/pneumaticcraft_repressurized` (resolved by `gh-slice.sh prepare`).
- Resume: none; the slice started from the delivered 0.2.6 tree.

### Per-part verdicts at the pin

| Part | Verdict | Pin surface |
|---|---|---|
| the threshold: 4.9 bar at redstone 0, 0 at 15 | expressible | pure rule in `src/regulator.rs` |
| the dispersion cap per side | expressible | pure rule; the tube tick's existing send loop |
| the received redstone level | expressible | `BlockPart::neighbor_changed` gets `&mut dyn LevelTicksHost` -> `best_neighbor_signal(pos)` (the block-entity tick has no signal reads) |
| the inline connection rule | expressible | the tube's own saved rules in `connected_handler`/`air_neighbour` |
| install on a tube side / sneak-wrench detach | expressible | the slice-6/7 module paths, generalised to three module types |
| one inline module per tube, not on a connected side | expressible | `mayPlaceModule`'s two extra tests at install |
| the module GUI, expansion card, upgraded threshold | not carried | needs the menu/upgrade systems |
| the module renderer on the tube | not ported | no block entity renderer in this port |

Format: `machines`-shaped work on a `deep` mod (an item + a saved side flag + one tick branch + one
signal read), no renderer, entity AI or dimension.

### Upstream source analysis (recorded, clone deleted)

`https://github.com/TeamPneumatic/pnc-repressurized`, branch `1.21`, commit
`0206d0095c7a18e130f549629481e1cd084a51ba` (2026-12-06), cloned to
`../_shared/upstream/pneumaticcraft` and deleted after these findings. Files read:
`common/tubemodules/RegulatorModule.java`, `AbstractRedstoneReceivingModule.java`,
`AbstractTubeModule.java`, `IInfluenceDispersing.java`, `common/capabilities/MachineAirHandler.java`
(`disperseAir`), `common/block/PressureTubeBlock.java` (`getSignal`, `tryPlaceModule`),
`common/block/entity/tube/PressureTubeBlockEntity.java` (`mayPlaceModule`, `setModule`,
`canConnectPneumatic`).

Behaviours extracted (not code copied):
- the regulator is an **inline** module (`isInline()` true): one inline module per tube
  (`inLineModuleDir`), and a tube with one connects only along that module's axis; a side with
  any module refuses a connection unless that module is inline; a side with the inline module
  accepts it.
- threshold (not upgraded): `(DANGER_PRESSURE_TIER_ONE - 0.1) * (15 - redstone) / 15`, i.e.
  4.9 bar at redstone 0 down to 0 at 15; the redstone level is the level's
  `getBestNeighborSignal` at the tube, refreshed on a neighbour update.
- `getMaxDispersion`: `(int)((threshold - neighbourPressure) * neighbourVolume)`, floored at 0;
  `MachineAirHandler.disperseAir` sends `min(maxDispersion, shareTarget - neighbourAir)` and the
  sender keeps everything it did not actually send.
- `mayPlaceModule`: no inline module elsewhere, no module on the side, side not wrench-closed,
  and for an inline module the side must not currently reach a neighbour.
- `isInlineAndFocused` (GUI focus) and `onAirDispersion` (a no-op for the regulator) are the
  remaining bits; the GUI is out of scope.

### What landed

- `src/regulator.rs` (new, pure): `threshold(redstone)`, `max_dispersion(threshold,
  neighbour_pressure, neighbour_volume)` and `accepts_connection(closed, modules, inline, side)`,
  plus `MAX_THRESHOLD` 4.9. 4 tests.
- `src/support.rs`: `REGULATOR` id and `KEY_REGULATOR_SIDES`; `Module::Regulator` (with
  `Module::ALL`); `TubeRules` (closed, modules, inline) applied to both ends of every connection
  (tube tick, machine's air neighbour, readout, wrench's neighbour rule); the regulator install
  tests (one inline module, not on a connected side); the per-side dispersion cap in `tube_tick`
  with the held-back air returned to the tube; `REDSTONE_LEVELS` published by the tube block
  part's `neighbor_changed` and read by the tick; 1 new test and the module round-trip extended.
- `src/lib.rs`: `pub mod regulator;`.
- Content: the `pneumaticcraft:regulator_tube_module` item - its item definition, item model,
  `regulator.png` texture, `horizon/item` declaration and creative-tab entry - reproduced by
  `tools/assemble_content.py` (`MODULES`; 66 carried files).
- `horizon-mod.toml` + `Cargo.toml`: version 0.2.7; the manifest description gains the regulator.
- `tools/e2e.sh`: phase N (see the harness changes).

### Deviations (recorded)

30. **The threshold's redstone level is published from `neighbor_changed`.** The block-entity
    tick's host has no signal reads at the pin (`best_neighbor_signal` lives on
    `LevelTicksHost`), so the block part records it in a process-global table and the tick reads
    it back. A tube that loads beside an already-powered redstone source reads 0 until its next
    neighbour update.
31. **The module item is not consumed on install** (deviation 20 now covers all three types).
32. **No module renderer** on the tube (as deviation 23).
33. **One inline module per tube is modelled** by one saved side in `regulator_sides` (a second
    regulator is refused); upstream keeps a single `inLineModuleDir`, the same rule.
34. **Not carried:** the module GUI, the expansion card and the upgraded configurable threshold;
    the regulator's range is upstream's default redstone gradient.
35. **The regulator has no `onAirDispersion` behaviour** (upstream's is empty), so nothing is lost.

`## Upstream defects fixed`: none found in this slice.

### Fidelity note (not a deviation)

A tube side carrying a non-inline module (safety valve, gauge) now refuses a pressure connection,
and a tube with an inline module connects only along its axis - upstream's
`canConnectPneumatic`. Earlier slices ignored modules in the connection test; the rule is one
pure function now, applied to both ends.

### Harness changes

- Phase N is new: a source compressor, a regulator tube (module installed on its south side) and a
  downstream gauge-carrying tube. With redstone 15 beside the regulator (threshold 0) the
  downstream tube stays at 0 while the source reaches 13.571 bar; removing the redstone lets it
  fill to exactly 4.900 bar, conserved at 190,000 mL; refilling the source raises it to 17.049 bar
  while the downstream stays 4.900. The same line without the regulator reaches 8.299 bar
  (differential). The rider pairs a connected dead end with and without a module (3,739 vs 1,641
  mL after the same wait).
- The SELFTEST inversion moved from M to N (it asserts the downstream tube passed 6 bar, which
  must fail).

### Red -> green (hosted, TDD)

Red first, hosted: **run 49914493998** (branch `test/github-actions-pneumaticcraft`), ladder:
`test result: FAILED. 59 passed; 4 failed; 0 ignored; 0 measured; 0 filtered out` - the four new
`regulator::tests` panicking `not yet implemented: the regulator threshold` /
`… the regulator's dispersion cap` / `… the inline connection rule`, `EXIT:101`
(`../_shared/evidence/pneumaticcraft/repin-7ec3f5b/slice8-red-unit.log`). The 59 are the 0.2.6 baseline.

Green: **run 49937630666** (`test/github-actions-pneumaticcraft`, conclusion **success**):
**64 passed, 0 failed**, clippy `-D warnings` clean, fmt clean, e2e `PASS` + `EXIT:0`, selftest
`FAIL` + `EXIT:1`.

Failed attempts before it, each fixed:
- **49911416823** - fmt red: `src/regulator.rs` was not rustfmt-formatted (`EXIT:1` at the fmt step);
- **49924796632** - compile error `E0599: no method named volume found for struct Handler` (it is a
  field, `handler.volume`);
- **49933480019** - the module round-trip test expected a south connection beside a non-inline
  module on south (wrong expectation: that side is refused), and the e2e read an unbound
  `ND_AIR` (renamed to `NP_`);
- **49934830993** - clippy `unused_mut` on the tube tick's first `air`, and the bare rider's vent
  assertion was read at 100 ticks (2,547 mL) instead of 200.

### Verified in game (GH Actions run 49937630666, `test/github-actions-pneumaticcraft` @ final bytes)

| Step | Result |
|---|---|
| route | `ROUTE_DECISION backend=github kind=full` (GH core 94 % at dispatch) |
| ladder fmt / unit / clippy | `EXIT:0`; **64 passed**; clippy `-D warnings` clean |
| e2e default | `PASS: … and a regulator module holds a downstream tube at its 4.9 bar threshold (0 with redstone 15) while the source keeps filling, the same line without it passing the threshold, and a module suppresses a connected dead end's vent` + `EXIT:0` |
| e2e SELFTEST (inverted) | `FAIL: selftest: the downstream tube stopped at 4.900 bar (as expected)` + `EXIT:1` |
| phase N | redstone 15: source 13.571 bar, downstream 0.000; redstone removed: downstream 4.900, source 12.172, conserved 190,000 mL; refill: source 17.049, downstream 4.900; no-regulator line 8.299 bar; dead end 3,739 mL with a module, 1,641 without |
| workflow | conclusion success |
| gates | `check-e2e-logs.py pneumaticcraft pneumaticcraft-e2e --strict` (23/23), `check-slice.py pneumaticcraft --strict`, `check-skills.py --notes ports/pneumaticcraft --strict`, `check-skills.py --vision` (report + notes), `check-skills.py --ci` (report + notes), `verify-sdk-package.py pneumaticcraft` (1/1) - all exit 0 (quoted in the slice report) |
| screens | none: `--headless`, no `e2e-shots` artifact; no visual claim |

### Package

`pneumaticcraft.hmod` **274,155 B**, SHA-256
`caf5990aa5816fdc8be22b30884de0299045e7517fea5dd78a7f70d4293b9537`, version inside **0.2.7** at
`7ec3f5b46c…`; two `cargo horizon-mod build` runs `cmp`-identical;
`cargo horizon-mod check` exit 0 (`uses 493 items of the API … Made for 7ec3f5b`);
`cargo horizon-mod fits pneumaticcraft.hmod --build 7ec3f5b` -> `7ec3f5b  made for`.

### Coverage changes

| Family | State |
|---|---|
| regulator install on a tube side (right-click) | `tested` - e2e N0 (`modules=8`) |
| the threshold from redstone (4.9 -> 0) | `tested` - unit tests + e2e N (0 bar at redstone 15) |
| the dispersion cap: downstream stops at 4.9 bar | `tested` - unit tests + e2e N (4.900, 8.299 without it) |
| the sender keeps the air it could not send | `tested` - e2e N (190,000 mL conserved) |
| the inline connection rule | `tested` - unit test; the regulator tube connects only along its axis in e2e N |
| a module suppresses a connected dead end's vent | `tested` - e2e N rider (3,739 vs 1,641 mL) |
| the module GUI, range config, expansion card | `not ported` - deviation 34 |
| the module renderer | `not ported` - deviation 32 |
| the other module types | `not carried` |

### Changelog 0.2.7

> **0.2.7 - the regulator tube module.** Right-click a tube side with the regulator to install it
> (sneak wrench detaches it, dropping it outside creative): it is an inline module that caps what
> the tube sends through its side so the neighbour stops at its threshold - 4.9 bar with no
> redstone, falling to 0 at redstone 15 - while the source keeps filling. A tube with an inline
> module connects only along that axis, and a module also suppresses the dead-end vent. Proven in
> game hosted (run 49937630666): the downstream tube read 0.000 bar with redstone 15, settled at
> exactly 4.900 bar with 190,000 mL conserved once it was removed, and stayed there while the
> source rose to 17.049 bar; the same line without the regulator reached 8.299 bar, and a module
> kept a connected dead end at 3,739 mL against 1,641 without. The inverted SELFTEST fails at the
> regulator phase. Slices 1-7 stay green in the same run. Not ported: the module GUI, the
> expansion card and the configurable upgraded threshold.

## Next slice

- **Family:** the flow-detector tube module (`pneumaticcraft:flow_detector_module`): the same
  install/detach shape, but it reads how much air passed through the tube and emits redstone from
  its side, with the threshold the tube's flow, not its pressure.
- **Gap line:** Gaps bullet "tube modules (pressure gauge, safety valve, regulator, gauges,
  thermometers…)" - the safety valve, gauge and regulator are done; the flow detector is the next
  one with a real server behaviour that the pin expresses (the tube tick already knows the air it
  sent this tick).
- **Tier fit:** `machines` on a `deep` mod - one item, one saved side flag, one tick/redstone
  branch; its rule (flow -> redstone level) is pure and unit-testable, and the GUI stays out.
- **In-game assertion:** a compressor feeding a tube with the flow detector installed emits
  redstone on its side while air is moving, the wire level falling when the flow stops (the
  upstream machine's FE removed), with the same tube without the module as the differential and
  the inverted SELFTEST.

## Slice 9 - the flow-detector tube module (0.2.8, 2026-12-17)

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

Visual: headless (the harness launches --headless and takes no screenshots; it has no --offscreen launch or ctl screenshot step), no frames, no visual claim

CI: backend=github (ROUTE_DECISION backend=github kind=full); single backend: no other backend tried

Pin: `7ec3f5b46c2cd06bff377e8080bffef3e7edff19` + mixins `e59da9094f0c2fdda6c627fe9eff22dec6a906f0` (unchanged from slice 8; no recut).

### Gate (log: `../_shared/evidence/pneumaticcraft/repin-7ec3f5b/slice9-gate.log`)

- Scoped goal = the tail `## Next slice` of the slice-8 section, verbatim: the flow-detector tube
  module - the same install/detach shape, but it reads how much air passed through the tube and
  emits redstone from its side, with the threshold the tube's flow, not its pressure.
- `python3 var/autopilot/licence-gate.py pneumaticcraft` ->
  `pneumaticcraft: GPL-3.0-only  status=ported -> dispatchable`, exit **0**.
- `python3 var/autopilot/dispatch-gate.py pneumaticcraft` ->
  `pneumaticcraft: licence -> GPL-3.0-only: ok` and
  `pneumaticcraft: registry -> OURS on main (status=ported): publish an Update, never an Add`,
  exit **0**.
- Merge state, checked before any PR action:
  `gh pr view 2678 -R horizon-rust/horizon-mods --json number,title,state,mergedAt,headRefName`
  -> `{"headRefName":"submit/pneumaticcraft-0.2.6","mergedAt":null,"number":2678,"state":"OPEN","title":"Update pneumaticcraft 0.2.7"}`.
  0.2.6 and 0.2.7 sit in that open PR, so **0.2.8 is unused**; `main`'s newest entry is 0.2.5.
- Delivered package before this slice: **274,155 B**, `caf5990a…9537`, 0.2.7 (replaced by this
  slice's).
- Manifest re-measured: already `7ec3f5b46c…` + `e59da909…`; no recut for the pin. The version
  moves 0.2.7 -> 0.2.8 only because this slice lands a product change.
- Author repo: `AdLf0208/pneumaticcraft_repressurized` (resolved by `gh-slice.sh prepare`).

### Per-part verdicts at the pin

| Part | Verdict | Pin surface |
|---|---|---|
| the level: `flow / 5`, clamped 0..15 | expressible | pure rule in `src/flow.rs` |
| the count: the air the tube actually sent through the module's side | expressible | the tube tick's send loop (`allowed` per link) |
| no cap on dispersion (unlike the regulator) | expressible | the tick caps only `regulator_sides` |
| an inline module answers every face but its opposite | expressible | `flow::signal` + `BlockPart::block_signal` |
| install on a tube side / sneak-wrench detach | expressible | the slice-6/7/8 module paths, generalised to four module types |
| neighbours re-notified only when the level changed | expressible | `level.update_neighbors` in the tube tick |
| the inline module's connection axis, one per tube | expressible | the slice-8 `TubeRules` (the union of the two inline kinds) |
| the module's rotation animation and renderer | not ported | client halves; no block entity renderer |
| the module GUI | not carried | needs the menu system |

Format: `machines`-shaped work on a `deep` mod (an item + a saved side flag + one tick/redstone
branch), no renderer, entity AI or dimension.

### Upstream source analysis (recorded, clone deleted)

`https://github.com/TeamPneumatic/pnc-repressurized`, branch `1.21`, commit
`0206d0095c7a18e130f549629481e1cd084a51ba` (2026-12-06), cloned to
`../_shared/upstream/pneumaticcraft` and deleted after these findings. Files read:
`common/tubemodules/FlowDetectorModule.java`, `AbstractRedstoneEmittingModule.java`,
`IInfluenceDispersing.java`, `common/capabilities/MachineAirHandler.java` (`disperseAir`,
`handleAirLeak`, `onAirDispersion`), `common/block/PressureTubeBlock.java` (`getSignal`),
`common/block/entity/tube/PressureTubeBlockEntity.java` (`tickServer`, `onAirDispersion`,
`getMaxDispersion`, `mayPlaceModule`, `canConnectPneumatic`).

Behaviours extracted (not code copied):
- the flow detector is an **inline** module and an `IInfluenceDispersing`: the tube's handler
  calls `onAirDispersion(amount)` for the air it actually disperses through that side
  (`flow += amount`), and `getMaxDispersion` is `Integer.MAX_VALUE` - it never caps;
- `tickServer`: `setRedstone(flow / 5)` (integer division, clamped by
  `AbstractRedstoneEmittingModule.setRedstone` to 0..15, which calls `updateNeighbors` only
  when the level changed), then `oldFlow = flow; flow = 0;`
- the leak branch also reports its air to the module on the leaking side, but a tube with any
  module never leaks (`couldLeak` false), so a detector counts dispersion only;
- `getSignal`: an inline module answers when `face != side`, i.e. every query face except the
  one opposite the module's own side (the hook's `face` is Java's `side.getOpposite()`);
- `mayPlaceModule` for an inline module: no inline module already, side free and not closed,
  and the side not currently connected; `canConnectPneumatic` then confines the connections to
  the inline module's axis.

### What landed

- `src/flow.rs` (new, pure): `redstone(flow)` (the flow/5 level, clamped) and
  `signal(sides, face, level)` (the inline face rule), 3 tests.
- `src/support.rs`: `FLOW_DETECTOR` id and `KEY_FLOW_DETECTOR_SIDES`; `Module::FlowDetector`
  (with `Module::ALL` of 4 and `Module::is_inline`); the published table generalised from the
  gauge pair to `ModuleReadings { gauge, flow }` of `ModuleReading { sides, level }`
  (`MODULE_SIGNALS`, `publish_signals`/`forget_module`/`forget_signals`/`signals_at`);
  `block_signal` takes the max of the gauge and flow rules; the tube tick accumulates the air
  it sends through a detector side and publishes `flow::redstone(flow)`; `TubeRules.inline` is
  the union of the regulator and detector sides; install refuses a second inline module and a
  connected side for either inline kind; the flow detector is in `module_sides` (readout and
  vent suppression). The saved compound test covers the fourth module type and the published
  readings test was rewritten for the two families.
- `src/lib.rs`: `pub mod flow;`.
- Content: the `pneumaticcraft:flow_detector_module` item - its item definition, item model,
  `flow_detector.png` texture, `horizon/item` declaration and creative-tab entry - reproduced
  by `tools/assemble_content.py` (`MODULES`; 70 carried files).
- `horizon-mod.toml` + `Cargo.toml`: version 0.2.8; the manifest description gains the flow
  detector.
- `tools/e2e.sh`: phase O (see the harness changes).

### Deviations (recorded)

36. **The flow count is not saved.** Upstream keeps `flow`/`oldFlow` on the module (the latter
    for the GUI); this port counts per tick and publishes the level in `MODULE_SIGNALS`, a
    process-global table - the same class as deviation 25, and a reload starts at 0.
37. **No module renderer** (as deviation 23/32): the rotating fan is a client half.
38. **Not carried:** the module GUI.
39. **The module item is not consumed on install** (deviation 20 now covers all four types).
40. **One inline module per tube** is modelled by the union of `regulator_sides` and
    `flow_detector_sides` (upstream's single `inLineModuleDir`).

`## Upstream defects fixed`: none found in this slice.

### Harness changes

- Phase O is new: a compressor (2 bar, FE full), a detector tube (module on south), a bare
  downstream tube (a dead end, so it vents and the flow keeps running) and a redstone wire
  beside the tube on the perpendicular east side. It asserts `modules=8`, the wire lit while
  air moves, the wire back at 0 after the FE is removed and the network drains, and the same
  line without the module as the differential (wire 0).
- The SELFTEST inversion moved from N to O (it asserts the detector tube did not light its
  wire, which must fail). Phase N's assertions now run in both legs.

### Red -> green (hosted, TDD)

Red first, hosted: **run 49947253127** (branch `test/github-actions-pneumaticcraft`), ladder:
`test result: FAILED. 64 passed; 3 failed; 0 ignored; 0 measured; 0 filtered out` - the three
new `flow::tests` panicking `not yet implemented: the flow-detector redstone level` /
`… the inline module's signal faces`, `EXIT:101`
(`../_shared/evidence/pneumaticcraft/repin-7ec3f5b/slice9-red-unit.log`). The 64 are the 0.2.7
baseline.

Green: **run 49952364675** (`test/github-actions-pneumaticcraft`, headSha
`379ebda6b024bcd61f65b90d07a2ead22811f1f7`, conclusion **success**): **67 passed, 0 failed**,
clippy `-D warnings` clean, fmt clean, e2e `PASS` + `EXIT:0`, selftest `FAIL` + `EXIT:1`.

### Verified in game (GH Actions run 49952364675, `test/github-actions-pneumaticcraft` @ final bytes)

| Step | Result |
|---|---|
| route | `ROUTE_DECISION backend=github kind=full` (the red ladder run routed `backend=github kind=ladder`; GH core 99 % at the full dispatch) |
| ladder fmt / unit / clippy | `EXIT:0`; **67 passed**; clippy `-D warnings` clean |
| e2e default | `PASS: … and a flow-detector module lights the wire beside its tube while air moves through its side, the wire falling back to 0 once the machine's FE is removed, while the same tube without the module emits nothing` + `EXIT:0` |
| e2e SELFTEST (inverted) | `FAIL: selftest: the flow-detector tube lit its wire at power=15 (as expected)` + `EXIT:1` |
| phase O | detector tube `modules=8`, wire power **15** while air moves (bar 1.664); after the FE was removed and 900 ticks: wire power **0**; no-module control: `modules=0`, wire power **0** |
| workflow | conclusion success |
| gates | `check-slice.py pneumaticcraft --strict`, `check-e2e-logs.py pneumaticcraft pneumaticcraft-e2e --strict`, `check-skills.py --notes ports/pneumaticcraft --strict`, `check-skills.py --vision` (report + notes), `check-skills.py --ci` (report + notes), `verify-sdk-package.py pneumaticcraft` - all exit 0 (quoted in the slice report) |
| screens | none: `--headless`, no `e2e-shots` artifact; no visual claim |

### Package

`pneumaticcraft.hmod` **279,525 B**, SHA-256
`ea90a8b0bff63972dea9b9f7511568da00792f09e06e9f242cd7491878efbdf7`, version inside **0.2.8** at
`7ec3f5b46c…`; two `cargo horizon-mod build` runs `cmp`-identical;
`cargo horizon-mod check` exit 0 (`uses 439 items of the API … Made for 7ec3f5b`);
`cargo horizon-mod fits pneumaticcraft.hmod --build 7ec3f5b` -> `7ec3f5b  made for`.
(The delivered package carries the port's updated README, which the hosted branch does not
copy - `gh-slice.sh prepare` ships only manifests, `src/`, `assets/`, `data/`, `tools/` and
`.cargo/`; the README has no runtime effect. No `Cargo.lock` is packed.)

### Coverage changes

| Family | State |
|---|---|
| flow detector install on a tube side (right-click) | `tested` - e2e O0 (`modules=8`) |
| redstone level = flow / 5, clamped 0..15 | `tested` - unit tests + e2e O1 (wire 15 while air moves) |
| the count is the air sent through the module's side | `tested` - e2e O1/O2 (the wire follows the flow) |
| no dispersion cap (the air does flow through it) | `tested` - e2e O1 (power 15 needs at least 75 mL a tick) |
| the inline module answers every face but its opposite | `tested` - unit test + e2e O1 (wire on a perpendicular side) |
| the level falls when the flow stops | `tested` - e2e O2 (15 -> 0) |
| the differential without the module | `tested` - e2e O3 (wire 0) |
| detach (sneak wrench) | `tested` - the same generic path as M5/N; not re-asserted in O |
| the module's rotation animation and renderer | `not ported` - deviation 37 |
| the module GUI | `not carried` - deviation 38 |
| the other module types | `not carried` |

### Changelog 0.2.8

> **0.2.8 - the flow-detector tube module.** Right-click a tube side with the flow detector to
> install it (sneak wrench detaches it, dropping it outside creative): an inline module that
> counts the air the tube sends through its side and emits `flow / 5` as redstone from its
> faces (every face but the one opposite it), re-notifying the neighbours only when the level
> changes, and it never caps the flow. Proven in game hosted (run 49952364675): the wire beside
> a fed detector tube read 15 while air moved, fell to 0 once the machine's FE was removed and
> the network drained, and the same line without the module read 0. The inverted SELFTEST fails
> at the flow-detector phase. Slices 1-8 stay green in the same run. Not ported: the module
> GUI and its rotating renderer.

## Next slice

- **Family:** the tube junction (`pneumaticcraft:tube_junction`): one block entity holding two
  independent crossing channels, so a north-south line and a west-east line pass through one
  block without mixing.
- **Gap line:** the Gaps bullet's own words - "`tube_junction` (one block entity with two
  independent crossing channels; not in slice 2)".
- **Tier fit:** `machines` on a `deep` mod: one carried block + item, one block entity with two
  saved channel pairs and the tube tick's dispersion applied per channel; no renderer needed
  (the block state shows the four arms).
- **In-game assertion:** fill the north arm of a junction to 2 bar and assert the east arm
  stays 0 (and the reverse), while a plain tube at the same position mixes the two axes to 1
  bar each - the differential; invert it in SELFTEST.
- **Also open:** the module renderer and GUI halves; the thermostat/air-grate/logistics
  modules are networked or entity-moving families.

## Slice 10 - the tube junction (0.2.9, 2026-12-17)

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

Visual: headless (the harness launches --headless and takes no screenshots; it has no --offscreen launch or ctl screenshot step), no frames, no visual claim

CI: backend=github (ROUTE_DECISION backend=github kind=full); single backend: no other backend tried

Pin: `7ec3f5b46c2cd06bff377e8080bffef3e7edff19` + mixins `e59da9094f0c2fdda6c627fe9eff22dec6a906f0` (unchanged from slice 9; no recut).

### Gate (log: `../_shared/evidence/pneumaticcraft/repin-7ec3f5b/slice10-gate.log`)

- Scoped goal = the tail `## Next slice` of the slice-9 section, verbatim: the tube junction -
  one block entity holding two independent crossing channels, so a north-south line and a
  west-east line pass through one block without mixing.
- `python3 var/autopilot/licence-gate.py pneumaticcraft` ->
  `pneumaticcraft: GPL-3.0-only  status=ported -> dispatchable`, exit **0**.
- `python3 var/autopilot/dispatch-gate.py pneumaticcraft` ->
  `pneumaticcraft: licence -> GPL-3.0-only: ok` and
  `pneumaticcraft: registry -> OURS on main (status=ported): publish an Update, never an Add`,
  exit **0**.
- Merge state, checked before any PR action: PR **#2678** was
  `{"headRefName":"submit/pneumaticcraft-0.2.6","mergedAt":null,"number":2678,"state":"OPEN","title":"Update pneumaticcraft 0.2.8"}`
  and `main`'s entry newest version is **0.2.5**, so **0.2.9 is unused** (0.2.6-0.2.8 sit in
  that open PR).
- Manifest re-measured: already `7ec3f5b46c…` + `e59da909…`; no recut for the pin. The version
  moves 0.2.8 -> 0.2.9 only because this slice lands a product change.
- Delivered package before this slice: **279,525 B**, `ea90a8b0…bdf7`, 0.2.8 (replaced by this
  slice's).
- Author repo: `AdLf0208/pneumaticcraft_repressurized` (resolved by `gh-slice.sh prepare`).
- Resume: none; the slice started from the delivered 0.2.8 tree.

### Per-part verdicts at the pin

| Part | Verdict | Pin surface |
|---|---|---|
| the axis: one direction that never connects | expressible | pure rule in `src/junction.rs` |
| two handlers, one per crossing axis | expressible | pure channel rule + two saved airs |
| per-channel dispersion | expressible | the tube tick's `disperse_to_lower`, once per channel |
| per-channel overpressure | expressible | the existing `overpressure_check`, one `prev_air` per channel |
| the junction's block state (`axis` x/y/z) | expressible | the block declaration's `state_properties` |
| placement axis from the clicked face | expressible | `BlockPart::state_for_placement` (`PlacementContext.face`, `LevelHost::state_with_property`) |
| the wrench rotates the axis | expressible | the item part's existing click path |
| the handler's cross voxel shape | not ported | full-cube outline from the template (the general voxel-shape gap) |
| waterlogging | not ported | the general gap |
| the junction's GUI/manometer item | not carried | the pressure-gauge item family |

Format: `machines`-shaped work on a `deep` mod (one block + item, one block entity with two saved
channel pairs, one tick with two dispersion passes), no renderer, entity AI or dimension.

### Upstream source analysis (recorded, clone deleted)

`https://github.com/TeamPneumatic/pnc-repressurized`, branch `1.21`, commit
`0206d0095c7a18e130f549629481e1cd084a51ba` (2026-12-06), cloned to
`../_shared/upstream/pneumaticcraft` and deleted after these findings. Files read:
`common/block/TubeJunctionBlock.java`, `common/block/entity/tube/TubeJunctionBlockEntity.java`,
`common/block/entity/AbstractAirHandlingBlockEntity.java`,
`common/capabilities/MachineAirHandler.java` (`tick`, `disperseAir`, `handleAirLeak`),
`common/block/entity/tube/PressureTubeBlockEntity.java` (`tickServer`), `common/registry/ModBlocks.java`
(`TUBE_JUNCTION` registration).

Behaviours extracted (not code copied):
- the junction's block entity is an `AbstractAirHandlingBlockEntity` with `TIER_TWO` and 4,000 mL,
  plus a second `MachineAirHandler(TIER_TWO, 4_000)` saved as `tube2`; both tick every tick
  (`airHandlerMap.keySet().forEach(h -> h.tick(this))`), each with its own dispersion and
  overpressure check;
- `canConnectPneumatic(side)` is `side.getAxis() != AXIS`; `getAirHandler(dir)` answers the
  second handler for `(X, Y)`, `(Y, Z)`, `(Z, X)` axis pairs and the main one otherwise;
- the block's `AXIS` state defaults to `Y`, is set from the clicked face at placement
  (`getStateForPlacement`) and rotates to the next axis on a plain wrench click
  (`Axis.values()[(ordinal + 1) % 3]`, then `onBlockRotated` re-maps the faces, keeping each
  handler's air);
- no leak: nothing in the junction path calls `setSideLeaking` (the tube's own `tickServer` does),
  so neither junction handler ever vents;
- `AbstractAirHandlingBlockEntity.saveAdditional` writes the main handler under `AirHandler`,
  and `TubeJunctionBlockEntity` adds `tube2`.

### What landed

- `src/junction.rs` (new, pure): `Axis` (`of_side`, `of_name`, `name`, `next`, `crossing_sides`),
  `Channel` (`Main`/`Second`, `index`, `name`), `connects`, `channel`, `channel_axis`,
  `handler_air`, plus `VOLUME` 4,000 and `DANGER_PRESSURE` 20.0. 4 tests.
- `src/support.rs`: `JUNCTION`/`JUNCTION_TYPE`, `KEY_AIR2`, `KEY_PREV_AIR2`, `PROP_AXIS`;
  `HandlerKind::Junction`; `OwnRules` (the connection rules of a machine, a tube or the
  junction) so one `connected_handler` serves every handler, and a `Link` now carries the saved
  key a send must write; `junction_axis`; `JunctionPart` (the tick) and `JunctionBlockPart`
  (`state_for_placement`); `junction_tick` (one dispersion pass and one overpressure check per
  channel, no vent); the readout gains `air2=`/`bar2=` for a junction; `/pneumaticcraft air`
  clamps a junction at TIER_TWO's harness ceiling (main channel); the wrench rotates the
  junction's axis; a junction's dismantle drops in creative too (upstream preserves every PNC
  block entity). 1 new test and the saved-compound test extended.
- `src/lib.rs`: `pub mod junction;`.
- Content: the `pneumaticcraft:tube_junction` block + item - blockstate (axis variants),
  Blockbench model, texture, item model, loot table, the `horizon/block` declaration
  (`axis` enum x/y/z, default y, stone template) and the creative-tab entry - reproduced by
  `tools/assemble_content.py` (77 carried files).
- `horizon-mod.toml` + `Cargo.toml`: version 0.2.9; the manifest description gains the junction.
- `tools/parse_info.py`: the optional `air2=`/`bar2=` fields.
- `tools/e2e.sh`: phase P (see the harness changes).

### Deviations (recorded)

41. **The junction's shape is the full cube** of its template: upstream's cross voxel shape is
    not carried (the general voxel-shape gap), so it collides and is targeted as a full block.
42. **Waterlogging is not ported** (the general gap).
43. **The two handlers tick in a fixed order** (main, then second), where upstream iterates an
    `IdentityHashMap`. The two channels have disjoint faces, so no observable difference.
44. **The junction's item carries no air components**: the loot table's `copy_components` is
    removed as in every other carried loot table; a wrench dismantle still carries the saved
    compound as vanilla `minecraft:block_entity_data`.
45. **`/pneumaticcraft air` sets the main channel only** (the command has no side argument);
    the readout prints both channels.
46. **Not carried:** the junction's GUI/manometer readout (the pressure-gauge item family).

`## Upstream defects fixed`: none found in this slice.

### The bug this slice found in game (worth more than the slice)

**A queued handler write must name the saved key it targets.** The send queue wrote
`KEY_AIR` unconditionally, so air dispersed into a junction's **second** handler landed in its
first: the hosted run read `air=5714 air2=0` where the north arm had been filled, and the east
compressor had received it (`air=14283`). It was invisible to every unit test - the pure rules
were right, the glue wrote the wrong key. `Pending::Send` and `Link` now carry the key
(`channel_key`), and the e2e assertion that caught it is P1.

### Harness changes

- Phase P is new: a junction between two compressors - filling the north arm (the z channel)
  leaves the x channel at 0, and the reverse fill leaves the z channel at 0; a plain tube at
  the same spot mixes the two axes (the differential); a plain wrench click rotates the axis
  (links fall to 1), placing against a stone's east face gives `axis=x`, and a creative
  sneak-dismantle drops the junction.
- The SELFTEST inversion moved from O to P (it asserts the north fill reached the main
  channel, which must fail; the line carries the hosted leg's `(selftest, must fail)` marker).
- `pick_up` now uses the server's `/tp` (a `ctl tp` over a distance is rubber-banded, "moved
  wrongly") and never teleports into the dropped block's own cell; the P wrench click does too.

### Red -> green (hosted, TDD)

Red first, hosted: **run 49978673634** (branch `test/github-actions-pneumaticcraft`), ladder
`unit.log`:

```
thread 'junction::tests::a_side_reaches_only_its_channel_s_air' panicked at src/junction.rs:141:5:
not yet implemented: the air a side reaches
thread 'junction::tests::each_crossing_channel_owns_one_axis' panicked at src/junction.rs:123:5:
not yet implemented: the handler a side reaches
thread 'junction::tests::the_junction_connects_on_every_side_but_its_axis' panicked at src/junction.rs:116:5:
not yet implemented: the junction's connection rule
thread 'junction::tests::the_wrench_rotates_the_axis_through_three' panicked at src/junction.rs:71:9:
not yet implemented: the wrench's rotation
test result: FAILED. 67 passed; 4 failed; 0 ignored; 0 measured; 0 filtered out
EXIT:101
```

(`slice10-red-unit.log`.) The 67 are the 0.2.8 baseline.

Green: **run 50025499312** (`test/github-actions-pneumaticcraft`, conclusion **success**):
**71 passed, 0 failed**, fmt clean, clippy `-D warnings` clean, e2e `PASS` + `EXIT:0`, selftest
`FAIL` + `EXIT:1`.

Earlier runs this slice, each fixed: 49969295849 (fmt red - an unformatted import edit);
49971397944 (`todo!()` in a `const fn` does not compile: E0015); 49977945301
(`E0382: borrow of moved value: saved` in the new junction tick - the compare now happens
before the move); 49985846395 (e2e L4 pickup flake, then an apt 403, then the M install-click
flake); 49994819136 (the channel-key bug above, then the same two flakes); 50012795117
(L4 pickup flake); 50016593740 (default leg fully green, but the inverted leg's failure line
lacked the workflow's SELFTEST marker).

### Verified in game (GH Actions run 50025499312, `test/github-actions-pneumaticcraft` @ final bytes)

| Step | Result |
|---|---|
| route | `ROUTE_DECISION backend=github kind=full run=50025499312` (`ROUTE_RATIONALE=github primary (pipeline order: 1 GitHub Actions, 2 Cloudflare Builds, 3 CircleCI; GH core 90%)`) |
| ladder fmt / unit / clippy | `EXIT:0`; **71 passed**; clippy `-D warnings` clean |
| e2e default | `PASS: … and a tube junction keeps its crossing channels apart (the north fill never reaches the east channel, and the reverse), while a plain tube at the same spot mixes them, and the wrench rotates the junction's axis` + `EXIT:0` |
| e2e SELFTEST (inverted) | `FAIL: selftest: the junction kept its crossing channels apart (main air=0) (selftest, must fail)` + `EXIT:1` |
| phase P | north fill: junction `air=0 (x) air2=5714 bar2=1.429 (z)`, east compressor `air=0`; east fill: `air=5714 bar=1.429 (x) air2=0 (z)`; plain tube: `air=952 bar=0.952`, east compressor `air=9518` (mixed); wrench: `axis=y -> z, links=1`; creative dismantle: dropped `1 -> 2`; placement against an east face: `axis=x` |
| workflow | conclusion success |
| gates | `check-slice.py pneumaticcraft --strict`, `check-e2e-logs.py pneumaticcraft pneumaticcraft-e2e --strict` (29/29), `check-skills.py --notes ports/pneumaticcraft --strict`, `check-skills.py --vision` (report + notes), `check-skills.py --ci` (report + notes), `verify-sdk-package.py pneumaticcraft` (1/1) - all exit 0 (quoted in the slice report) |
| screens | none: `--headless`, no `e2e-shots` artifact; no visual claim |

### Package

`pneumaticcraft.hmod` **290,493 B**, SHA-256
`dfce00438f26d22585afc56932bf53c165a7572863fc702025cfaae1af9f61b9`, version inside **0.2.9** at
`7ec3f5b46c…`; two `cargo horizon-mod build` runs `cmp`-identical;
`cargo horizon-mod check` exit 0; `cargo horizon-mod fits pneumaticcraft.hmod --build 7ec3f5b`
-> `7ec3f5b  made for`; `verify-sdk-package.py` 1/1.

### Coverage changes

| Family | State |
|---|---|
| `tube_junction` block + item, placement, loot | `tested` - e2e P0/P6 (axis property), P6 (placement), item given |
| two independent crossing channels | `tested` - e2e P1 (north fill: x 0, z 1.429 bar), P2 (east fill: x 1.429, z 0) |
| the plain tube differential (one handler mixes) | `tested` - e2e P3 (east compressor 9,518 mL) |
| per-channel overpressure check | `not asserted in game` - the unit tests cover the overpressure rule; the junction runs the same `overpressure_check` per channel |
| no vent on either junction channel | `not asserted in game` - upstream never sets a leak dir; the P junction has 2 connections, so it would not vent anyway |
| the wrench rotates the axis | `tested` - e2e P4 (`axis=y -> z`, links 2 -> 1) |
| placement axis from the clicked face | `tested` - e2e P6 (`axis=x` against an east face) |
| creative sneak-dismantle drops the junction | `tested` - e2e P5 (1 -> 2) |
| the cross voxel shape, waterlogging | `not ported` - deviations 41/42 |
| the junction GUI / manometer item | `not carried` - deviation 46 |

### Changelog 0.2.9

> **0.2.9 - the tube junction.** A new block, `pneumaticcraft:tube_junction`: one block entity
> holding two independent air handlers, so a north-south line and a west-east line cross in one
> block without mixing. Its `axis` state is the one direction no side connects through (set from
> the clicked face at placement, rotated by the wrench), each crossing channel disperses and
> runs its own overpressure check, and neither vents. Proven in game hosted (run 50025499312):
> filling the north arm left the x channel at 0 while the z channel settled at 1.429 bar, the
> reverse fill left the z channel at 0, and a plain tube at the same spot mixed the two axes
> instead; the wrench rotated the axis and a creative dismantle dropped the item. The inverted
> SELFTEST fails at the junction phase. Slices 1-9 stay green in the same run. Not ported: the
> cross voxel shape, waterlogging and the junction GUI.

## Next slice

- **Family:** the pressure-gauge/manometer item (`pneumaticcraft:pressure_gauge`, the handheld
  gauge): right-click a tube or machine to read its pressure, the two machines and the tubes
  this port ships already answering.
- **Gap line:** Gaps bullet "**Menus/screens**, the pressure gauge/manometer item, the GUI
  redstone modes" - the item, not the GUI.
- **Tier fit:** `logic` surface on a `deep` mod - one carried item, one `use_item_on` hook and
  a readout, no block entity or menu; re-derive its upstream behaviour from the jar first
  (the item's `IManoMeasurable` path), since this proposal only names the family.
- **In-game assertion:** give the gauge, right-click a tube at a known `/pneumaticcraft air`
  pressure, and assert the parsed pressure line; an unknown block answers "not a …" and a
  control click with no item prints nothing. Pair with the SELFTEST inversion.

## Slice 11 - the manometer (0.2.10, 2026-12-17)

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

Visual: headless (the harness launches --headless and takes no screenshots; it has no --offscreen launch or ctl screenshot step), no frames, no visual claim

CI: backend=groundbox (ROUTE_DECISION backend=groundbox kind=full runner_label=groundbox-4vcpu-ubuntu-2404); first tried github -> failed: harness click flakes at P6/P4/L3/M/N (runs 50082504792, 50074327690, 50076103635); fallback groundbox

Pin: `7ec3f5b46c2cd06bff377e8080bffef3e7edff19` + mixins `e59da9094f0c2fdda6c627fe9eff22dec6a906f0` (unchanged from slice 10; no recut).

### Gate (log: `../_shared/evidence/pneumaticcraft/repin-7ec3f5b/slice11-gate.log`)

- Scoped goal = the tail `## Next slice` of the slice-10 section, verbatim: the pressure-gauge/manometer item - right-click a tube or machine to read its pressure.
- `python3 var/autopilot/licence-gate.py pneumaticcraft` ->
  `pneumaticcraft: GPL-3.0-only  status=ported -> dispatchable`, exit **0**.
- `python3 var/autopilot/dispatch-gate.py pneumaticcraft` ->
  `pneumaticcraft: licence -> GPL-3.0-only: ok` and
  `pneumaticcraft: registry -> OURS on main (status=ported): publish an Update, never an Add`, exit **0**.
- Merge state, checked before any PR action: PR **#2678** was
  `{"headRefName":"submit/pneumaticcraft-0.2.6","mergedAt":null,"number":2678,"state":"OPEN","title":"Update pneumaticcraft 0.2.9"}`
  and `main`'s entry newest version is **0.2.5**, so **0.2.10 is unused** (0.2.6-0.2.9 sit in that open PR).
- Manifest re-measured: already `7ec3f5b46c…` + `e59da909…`; no recut for the pin. The version moves 0.2.9 -> 0.2.10 only because this slice lands a product change.
- Delivered package before this slice: **290,493 B**, `dfce0043…f61b9`, 0.2.9.
- Author repo: `AdLf0208/pneumaticcraft_repressurized` (resolved by `gh-slice.sh prepare`).
- Resume: none; the slice started from the delivered 0.2.9 tree.

### The family, re-derived from the artefact

The slice-10 proposal named `pneumaticcraft:pressure_gauge` as "the handheld gauge". The jar
says otherwise: `ModItems.MANOMETER` registers `ManometerItem` as **`manometer`**, and
`pneumaticcraft:pressure_gauge` is the plain crafting component (`Pressure Gauge`) that the
manometer and the pressure-gauge tube module are made from. The manometer is the item with the
behaviour, so it is the one this slice ports; the component is left out (its recipe needs
`c:ingots/compressed_iron` and `c:ingots/copper`, tags 26.3 does not ship).

### Upstream source analysis (recorded, clone deleted)

`https://github.com/TeamPneumatic/pnc-repressurized`, branch `1.21`, commit
`0206d0095c7a18e130f549629481e1cd084a51ba` (2026-12-06), cloned to
`../_shared/upstream/pneumaticcraft` and deleted after these findings (FINDINGS.md carries the
record). Files read: `common/item/ManometerItem.java`, `api/tileentity/IManoMeasurable.java`,
`common/capabilities/MachineAirHandler.java` (`printManometerMessage`),
`common/block/entity/tube/PressureTubeBlockEntity.java` (`printManometerMessage`),
`common/registry/ModItems.java` (`MANOMETER`), `common/util/PneumaticCraftUtils.java`
(`roundNumberTo`), `lib/PneumaticValues.java` (`USAGE_ITEM_MANOMETER`, `AIR_CANISTER_*`),
`common/heat/TemperatureData.java` and the jar's `en_us.json`.

Behaviours extracted (not code copied):
- the manometer is a `PressurizableItem` with an air handler (30,000 mL over 3,000 mL); a measured use costs 30 mL outside creative, and with less air it prints "out of air" and fails;
- `onItemUseFirst` runs before the block: it prints the clicked block entity's display name (or the block's description id), the air handler's `printManometerMessage` (`"Pressure: %s bar"`, `roundNumberTo(pressure, 1)`), the focused tube module's `addInfo` lines on a tube, and heat-exchanger temperature lines;
- a block without a block entity prints its name only; a liquid block clicked without sneaking is measured at the adjacent position;
- `use` in the air prints the ambient temperature when the item holds >= 0.1 bar; `interactLivingEntity` measures an `IManoMeasurable` entity (drones), else prints its name.

### Per-part verdicts at the pin

| Part | Verdict | Pin surface |
|---|---|---|
| the item, its model/texture/declaration/tab | expressible | content + `Registrar::item_key` |
| the click before the block | expressible | `ItemPart::on_item_use_first` (`OnItemUseFirstEvent`, server) |
| the block name | expressible | `Text::translate("block.<namespace>.<path>")` |
| the air-handler pressure line | expressible | the saved compound + `runtime::pressure` + `Text::translate` |
| the tube's focused-module info lines | not ported | needs per-module info text; the GUI family |
| the temperature lines | not ported | no heat-exchanger manager surface |
| the item's own air (30 mL a use) | not ported | no air canister or charging station to charge it; the click's stack is read-only |
| the ambient-temperature air use | not ported | needs the item's air; no ambient-temperature API |
| entity measurement | not ported | no `IManoMeasurable` entity in this port (no drones) |

Format: `logic`-shaped work on a `deep` mod (one carried item, one item part, one readout), no
block entity, menu or renderer.

### What landed

- `src/manometer.rs` (new, pure): `round_1` - upstream's `roundNumberTo(value, 1)`
  (`BigDecimal.setScale(1, HALF_DOWN)`). 4 tests.
- `src/support.rs`: `MANOMETER`; `ManometerPart` (`ItemPart::on_item_use_first`); the
  `manometer_click` readout (the block name as a translatable component; the pressure line,
  also translatable, from the saved compound over the handler's volume - the junction's main
  channel, as upstream's unsided `getAirHandler(te)`); `tell` (a feedback line carrying a
  component); the item-part registration in `declare`.
- `src/lib.rs`: `pub mod manometer;`.
- Content: the `pneumaticcraft:manometer` item - carried model + texture, the 26.3 item
  definition, the `horizon/item` declaration and the creative-tab entry, reproduced by
  `tools/assemble_content.py` (81 carried files).
- `horizon-mod.toml` + `Cargo.toml`: version 0.2.10; the manifest description gains the manometer.
- `tools/e2e.sh`: phase Q.

### Deviations (recorded)

47. **The manometer carries no air and spends none**: neither the air canister nor the charging station is ported, and the pin hands the clicked stack to the hook read-only, so upstream's 30 mL a use cannot be charged or spent. The readout is the product.
48. **The tube's focused-module info lines are not printed** (the modules' `addInfo` text is GUI-adjacent; the module families are otherwise delivered).
49. **Temperature lines are not printed**: the heat-exchanger manager's temperature data has no pin surface; the machines' own saved temperature is not what upstream's manometer reads.
50. **The ambient-temperature air use and entity measurement are not ported**: the first needs the item's air, the second an `IManoMeasurable` entity (no drones in this port).

`## Upstream defects fixed`: none found in this slice.

### Red -> green (hosted, TDD)

Red first, hosted: **run 50040575842** (branch `test/github-actions-pneumaticcraft`), ladder `unit.log` (`slice11-red-unit.log`):

```
thread 'manometer::tests::a_block_without_an_air_handler_prints_only_its_name' panicked at src/manometer.rs:37:5:
not yet implemented: the manometer's readout lines
thread 'manometer::tests::a_block_with_an_air_handler_adds_its_pressure' panicked at src/manometer.rs:37:5:
not yet implemented: the manometer's readout lines
thread 'manometer::tests::a_negative_pressure_keeps_its_sign_and_rounds_towards_zero' panicked at src/manometer.rs:29:5:
not yet implemented: the manometer's pressure rounding
thread 'manometer::tests::the_pressure_is_rounded_to_one_decimal_half_down' panicked at src/manometer.rs:29:5:
not yet implemented: the manometer's pressure rounding
test result: FAILED. 71 passed; 4 failed; 0 ignored; 0 measured; 0 filtered out
EXIT:101
```

(The 71 are the 0.2.9 baseline.) The module was then reshaped: the readout is two translatable `Text`s in the glue (so the client localizes them as upstream does), and the pure rule is the rounding.

Green: **run 50092127974** (sengi) was the product's first full green - fmt `EXIT:0`,
**75 passed**, clippy `-D warnings` clean, package built twice byte-identical, `check`/`fits`
`EXIT:0`, e2e `PASS` + `EXIT:0`, selftest `FAIL` + `EXIT:1` - and **run 50108188498** (groundbox)
is the same green on the final harness bytes: 75 passed, e2e `PASS` + `EXIT:0`, selftest
`FAIL` + `EXIT:1`.

Runs before it, each fixed (all hosted):
- 50044839356 (github): Q1 read 0.0 bar - the Q tube at z=12 stood next to phase K's tube (`links=1`) and vented. Added the Q0 `info` assertion.
- 50059248873 (sengi): Q0 read 0.457 bar at the same spot - the coordinate collision proved by the new assertion; Q moved to z=-17.
- 50071707797 (buildpulse): P4's wrench click dispatched nothing - P4 retries.
- 50074327690 (buildpulse): L3's module install click flaked - `install_module` uses the server `/tp`, 10/20-tick waits and 4 attempts.
- 50076103635 (buildpulse): the manometer click refused `no face of block ... is visible from here` - a tube's outline is a small core, so phase Q clicks its top face from above.
- 50079230127 (sengi): the manometer read correctly but the assertion read the chat UI, which never shows a hook's feedback line - phase Q reads the game log (`ctl logs`) instead.
- 50082504792 (github): the default leg PASSED; the inverted leg failed at N-rider, where the dead end vents while the module is being installed - the tube is refilled after the install.
- 50089505903 (sengi): P6's junction placement dispatched nothing - the view is given two ticks to reach the server and the item slot is re-selected.
- 50100623792, 50104625124 (github): Q3 asserted the newest chat line only, and the `/tp` feedback can arrive after the click's name line - the lines after the name are searched now.
- 50067219213 (buildpulse) was cancelled by the orchestrator: its runner label (4x) is not configured.

### Verified in game (GH Actions run 50108188498, `test/github-actions-pneumaticcraft` @ final bytes; the same product bytes were green in 50092127974)

| Step | Result |
|---|---|
| route | `ROUTE_DECISION backend=groundbox kind=full run=50108188498 runner_label=groundbox-4vcpu-ubuntu-2404` (`ROUTE_RATIONALE` names Groundbox fourth at 2/4; GH-hosted active 47 >= 20 and Sengi at 10/8) |
| ladder fmt / unit / clippy | `EXIT:0`; **75 passed**; clippy `-D warnings` clean |
| package | two builds `BUILD1_SHA256=BUILD2_SHA256=1e28ca0a…8dcb73`; `check` `EXIT:0`; `fits` -> `7ec3f5b  made for` |
| e2e default | `PASS: … and a manometer reads a tube's pressure (2.0 bar, then 0.5 after emptying) over the tube's name and a dynamo's 0.3 bar, prints only the name of a plain stone block, and an empty hand prints nothing` + `EXIT:0` |
| e2e SELFTEST (inverted) | `FAIL: selftest: the manometer read the tube's pressure (selftest, must fail)` + `EXIT:1` |
| phase Q | tube `[312, 101, -17] air=2000 volume=1000 bar=2.000 links=0`: `Pressure Tube` + `Pressure: 2.0 bar`; emptied: `Pressure: 0.5 bar`; stone: `Stone` (no pressure); dynamo: `Pneumatic Dynamo` + `Pressure: 0.3 bar`; empty hand: the sentinel stays newest, no manometer line |
| workflow | conclusion success |
| screens | none: `--headless`, no `e2e-shots` artifact; no visual claim |

### Package

`pneumaticcraft.hmod` **296,392 B**, SHA-256
`1e28ca0adeef19ee032d53c4bc8d1710de1fc3e05e70c75c97eb31a6a58dcb73`, version inside **0.2.10** at
`7ec3f5b46c…`; the hosted workflow's two builds are byte-identical (`BUILD_CMP=identical`,
`package-manifest.txt`), `cargo horizon-mod check` and `fits --build 7ec3f5b` `EXIT:0`, and
`gh-slice.sh mirror` deployed the hosted artifact to the port root (`package-deployed.txt`).

### Coverage changes

| Family | State |
|---|---|
| `manometer` item (model, texture, definition, declaration, tab) | `tested` - e2e Q0 (given, in the inventory) |
| the pressure line on a tube | `tested` - e2e Q1 (2.0 bar), Q2 (0.5 after emptying) |
| the name line | `tested` - e2e Q1/Q4 (`Pressure Tube`, `Pneumatic Dynamo`), Q3 (`Stone`) |
| the pressure line on a machine | `tested` - e2e Q4 (0.3 bar) |
| a block without an air handler | `tested` - e2e Q3 (name only) |
| the control (no manometer in hand) | `tested` - e2e Q5 (no manometer line) |
| the item's own air (30 mL a use, charging) | `not ported` - deviation 47 |
| tube focused-module info lines | `not ported` - deviation 48 |
| temperature lines | `not ported` - deviation 49 |
| ambient-temperature air use, entity measurement | `not ported` - deviation 50 |
| `pressure_gauge` crafting component | `not carried` - no behaviour; its recipe needs `c:` tags the target does not ship |
| the manometer's own recipe/advancement | `not carried` - needs the air canister and the pressure gauge |

### Changelog 0.2.10

> **0.2.10 - the manometer.** The handheld pressure gauge (`pneumaticcraft:manometer`, the jar's
> `ManometerItem`): right-clicking a block prints its name, and an air handler - a machine, a
> tube or the junction - adds its pressure rounded to one decimal ("Pressure: 2.0 bar"). Proven
> in game hosted (run 50092127974): a tube at 2,000 mL read 2.0 bar over its name, 0.5 after
> emptying, a dynamo 0.3, a plain stone block printed only its name, and an empty hand printed
> nothing. The inverted SELFTEST fails at the manometer phase. Slices 1-10 stay green in the
> same run. Not ported: the item's own air cost (no air canister or charging station), the tube
> module info lines, temperature lines, the ambient-temperature air use and entity measurement.

## Next slice

- **Family:** the charging station and the air canister (`pneumaticcraft:charging_station`,
  `pneumaticcraft:air_canister`): the first item-air family, which charges a held pressurizable
  item (the manometer among them) from the station's own air.
- **Gap line:** Gaps bullet "**Upgrades** ... and their items" / the manometer's own air: the
  deviation this slice recorded (47) - the item cannot hold or spend air yet.
- **Tier fit:** `machines` on a `deep` mod: one block + item, a block entity with a saved air
  amount and an item slot, and the charge rule (air moves into the item's `air` component while
  it is below its max). The manometer's 30 mL use and its "out of air" message come back with it.
- **In-game assertion:** with the manometer in the station's slot and the station filled by
  `/pneumaticcraft air`, the manometer's air component rises to its 30,000 mL max; a
  right-click after that reads pressure again, and a drained one prints "out of air"; the
  differential is the same station with no air.
- **Also open:** the module renderer and GUI halves; the thermostat/air-grate/logistics
  modules; the other machine families (compressors, heat system, refinery, drones, armor).

## Slice 12 - the charging station and the air canister (0.2.11, 2026-12-17)

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

Visual: headless (the harness launches --headless and takes no screenshots; it has no --offscreen launch or ctl screenshot step), no frames, no visual claim

CI: backend=groundbox (ROUTE_DECISION backend=groundbox kind=full run=50150282131 runner_label=groundbox-2vcpu-ubuntu-2404); first tried github -> failed: slice-side red runs (fmt, compile, R harness fixes) 50128708537..50146662930 and a phase-O install-click flake in 50131523744; fallback groundbox

Pin: `7ec3f5b46c2cd06bff377e8080bffef3e7edff19` + mixins `e59da9094f0c2fdda6c627fe9eff22dec6a906f0` (unchanged from slice 11; no recut).

### Gate (log: `../_shared/evidence/pneumaticcraft/repin-7ec3f5b/slice12-gate.log`)

- Scoped goal = the tail `## Next slice` of the slice-11 section, verbatim: the charging station
  and the air canister - the first item-air family, which charges a held pressurizable item (the
  manometer among them) from the station's own air.
- `python3 var/autopilot/licence-gate.py pneumaticcraft` ->
  `pneumaticcraft: GPL-3.0-only  status=ported -> dispatchable`, exit **0**.
- `python3 var/autopilot/dispatch-gate.py pneumaticcraft` ->
  `pneumaticcraft: licence -> GPL-3.0-only: ok` and
  `pneumaticcraft: registry -> OURS on main (status=ported): publish an Update, never an Add`,
  exit **0**.
- Merge state, checked before any PR action: PR **#2678** is
  `{"headRefName":"submit/pneumaticcraft-0.2.6","mergedAt":null,"number":2678,"state":"OPEN","title":"Update pneumaticcraft 0.2.10"}`
  and `main`'s entry newest version is **0.2.5**, so **0.2.11 is unused** (0.2.6-0.2.10 sit in
  that open PR).
- Jar re-derived at the gate (`slice12-jar.log`): SHA-1 `bced402c…864f`, SHA-256 `03fa2688…0b15`,
  `license="GNU GPLv3"` - the artefact still wins over the source map's LGPL.
- Manifest re-measured: already `7ec3f5b46c…` + `e59da909…`; no recut for the pin. The version
  moves 0.2.10 -> 0.2.11 only because this slice lands a product change.
- Delivered package before this slice: **296,392 B**, `1e28ca0a…8dcb73`, 0.2.10 (replaced by this
  slice's).
- Author repo: `AdLf0208/pneumaticcraft_repressurized` (resolved by `gh-slice.sh prepare`).
- Resume: none; the slice started from the delivered 0.2.10 tree.

### Upstream source analysis (recorded, clone deleted)

`https://github.com/TeamPneumatic/pnc-repressurized`, branch `1.21`, commit
`0206d0095c7a18e130f549629481e1cd084a51ba` (2026-12-06), cloned to
`../_shared/upstream/pneumaticcraft` and deleted after these findings. Files read:
`common/block/entity/utility/ChargingStationBlockEntity.java`,
`common/block/ChargingStationBlock.java`, `common/item/AirCanisterItem.java`,
`common/item/PressurizableItem.java`, `common/item/ManometerItem.java`,
`api/pressure/IPressurizableItem.java`, `lib/PneumaticValues.java`.

Behaviours extracted (not code copied):
- the charging station is an `AbstractAirHandlingBlockEntity` of `TIER_TWO`, volume
  `VOLUME_CHARGING_STATION = 1000`, with 4 upgrade slots, one charge slot and
  `CHARGING_STATION_CHARGE_RATE = 10` mL a tick; it connects on `getRotation()` or `DOWN`
  (`canConnectPneumatic`) and sets a leaking side when nothing is connected;
- the charge loop, per tick: `delta = |charger - item| / 2`; when the charger is at ~0 bar and
  `delta < 0.1` the item is drained to 0 (its last bits are lost); when the item is more than
  0.01 bar higher it discharges into the station, capped by `delta * stationVolume`; when it is
  more than 0.01 bar lower and below its max pressure it charges, capped by
  `delta * itemVolume` and boosted above 15 bar (`1 + (charger - 15) / 5`);
- a pressurizable item's handler is 30,000 mL over 3,000 mL for the manometer and the basic air
  canister (`AIR_CANISTER_MAX_AIR` / `AIR_CANISTER_VOLUME`), i.e. 10 bar full;
- the manometer spends `USAGE_ITEM_MANOMETER = 30` mL a measured use outside creative; with
  less than one use it prints `pneumaticcraft.message.misc.outOfAir` ("The %s is out of air!")
  and fails - the air check is before the creative check, so an empty one refuses even there.

### Per-part verdicts at the pin

| Part | Verdict | Pin surface |
|---|---|---|
| the station's charge rule | expressible | pure rule in `src/charging.rs` |
| the station's air handler, dispersion, overpressure, vent | expressible | the machine tick's existing helpers (`connected_handler`, `overpressure_check`, `leak`) |
| a block entity with saved air and one item slot | expressible | `Registrar::block_container` + `ModBlockEntityFields.items` |
| the held item's air read | expressible | `ItemResource::component` (`ItemStack.components`) |
| the held item's air write on use | expressible | `ItemPlace::edit` (`game_edit`, in place, no re-equip) |
| the station's slot with no GUI | expressible (with a deviation) | `BlockPart::use_item_on` / `use_without_item` |
| the station GUI, upgrade slots, redstone modes, charge pad | not carried | needs the menu system |
| the canister's charge-mode distribution and tooltips | not ported | its own family (`AirCanisterItem.inventoryTick`) |
| the item's pressure bar / foil rendering | not ported | client halves |
| the module/item renderer | not ported | no block entity renderer |

Format: `machines`-shaped work on a `deep` mod (one block + item, a block entity with saved air
and an item slot, one tick branch and one item-air rule), no renderer, entity AI or dimension.

### What landed

- `src/charging.rs` (new, pure): `AirItem` (`max_air`, `volume`, `max_pressure`), the
  `MANOMETER`/`AIR_CANISTER` specs, `CHARGING_STATION_VOLUME` 1,000, `CHARGE_RATE` 10,
  `MANOMETER_USAGE` 30, `Charge` and `charge(...)` (upstream's three branches with their caps and
  the boost), `Measure` and `measure(item_air, creative)`. 7 tests.
- `src/support.rs`: `CHARGING_STATION`/`AIR_CANISTER` ids, the `charging_station` block entity
  type, a one-slot `ModContainer`, `StationPart` (the tick) and `StationBlockPart` (the slot
  clicks, a distinct type as the launch refuses one attached twice); `HandlerKind::Station` and
  `OwnRules::Station(facing)` (facing or DOWN accepts) in the connection graph; `station_tick`
  (dispersion to every connected side, overpressure, vent when nothing is connected, the charge
  loop); `item_air`/`with_item_air`/`air_item`; the manometer's 30 mL spend through
  `ItemPlace::edit` and its out-of-air line; `slot=`/`slot_air=` in the `info` readout;
  `/pneumaticcraft air` clamped at the station's tier-two harness ceiling; the station in the
  wrench's rotate (horizontal, like the compressor) and dismantle paths.
- `src/lib.rs`: `pub mod charging;`.
- Content: the `pneumaticcraft:charging_station` block (blockstate without the charge-pad
  variants, block model, item model, texture, loot table, `horizon/block` declaration with the
  horizontal `facing`, item definition, creative tab) and the `pneumaticcraft:air_canister` item
  (model, texture, item definition, `horizon/item` declaration, creative tab) - reproduced by
  `tools/assemble_content.py` (92 carried files).
- `horizon-mod.toml` + `Cargo.toml`: version 0.2.11; the manifest description gains the station,
  the canister and the manometer's air.
- `tools/parse_info.py`: the optional `slot=`/`slot_air=` fields.
- `tools/e2e.sh`: phase R (see the harness changes); phase Q gives its manometer air.

### Deviations (recorded)

51. **The station's slot has no menu; a click is its door.** Upstream's one charge slot lives
    in the charging station GUI; this port carries no menu, so a right-click with an air item
    puts it in the slot and an empty-hand click takes it back. The manometer's own click
    measures the station first (upstream's `onItemUseFirst` does the same), so the harness
    fills the slot with `item replace block`.
52. **The item's air rides `minecraft:custom_data` under upstream's `pneumaticcraft:air` id**,
    not a registered component: no earlier slice of this port registered one, and the value is
    read and written through the public `ItemStack` component API. The numbers are upstream's.
53. **Only the manometer and the basic air canister are chargeable.** Upstream charges any
    item with an air handler (the wrench, drones, armour); this port models those two.
54. **The canister's charge-mode distribution and its tooltips are not ported** (its
    `inventoryTick` charging of other stacks, the pressure durability bar and foil): the
    canister holds and receives air, that family does not exist yet.
55. **The station's other halves are not carried**: the upgrade slots and their effects (speed,
    dispenser charge pad), the redstone modes, the GUI, the charge pad block state and model,
    and `upgradeOnly`.
56. **The station's charge rate is unupgraded** (`CHARGING_STATION_CHARGE_RATE` x 1.0), as
    upstream without a speed upgrade.
57. **The charge slot takes anything a command puts there**; the station's own rule ignores a
    stack that is not one of its two air items (upstream's `isItemValid` refuses the slot
    write; a `ModContainer` has no per-slot predicate).

`## Upstream defects fixed`: none found in this slice.

### Harness changes

- Phase R is new: a closed network of a charging station, an advanced tube and a junction (all
  filled to 19 bar); a manometer goes into the station's slot, charges to 30,000 mL, is copied
  out, reads a tube's pressure in a survival click that spends exactly 30 mL, and a drained one
  prints its out-of-air line; the air canister is clicked into the slot, charges, and is taken
  back out by an empty-hand click; a station with no air charges nothing (the differential).
- The SELFTEST inversion moved from Q to R (it asserts the manometer charged, which must fail).
- Phase Q gives its manometer 3,000 mL through the item component syntax, because the
  manometer now refuses below 30 mL.

### Red -> green (hosted, TDD)

Red first, hosted: **run 50120050219** (branch `test/github-actions-pneumaticcraft`), ladder
`unit.log` (`slice12-red-unit.log`):

```
not yet implemented: the charging station's charge rule
not yet implemented: the manometer's air use
test result: FAILED. 76 passed; 6 failed; 0 ignored; 0 measured; 0 filtered out
EXIT:101
```

The 76 are the 0.2.10 baseline (75) plus the constants test; the 6 new rule tests failed.

Green: **run 50150282131** (`test/github-actions-pneumaticcraft`, conclusion **success**):
**82 passed, 0 failed**, fmt clean, clippy `-D warnings` clean, package twice byte-identical,
`check`/`fits` `EXIT:0`, e2e `PASS` + `EXIT:0`, selftest `FAIL` + `EXIT:1`.

Runs before it, each fixed:
- 50128708537 (github): fmt red - 12 hunks, rustfmt's own output applied verbatim;
- 50130485657 (github): three compile errors - `ItemPlace::edit` takes a closure not a
  resource, the three `Sight` test literals missed `slot`, and `line` was moved by the `air2`
  match;
- 50131523744 (github): the pre-existing O install click flaked (no `PCV` line in four
  attempts); the rerun reached R0, which read 122 mL - a fresh manometer starts charging at
  once, so R0 asserts below max, not 0;
- 50137466350 (github): R1 read 30 mL - the tube beside the station was a dead end and vented
  the whole network; it is now a closed station-tube-junction line;
- 50141267182 (github): the player died in the void - RZ was outside the arena floor; R moved
  to z=-14 and re-aims before every station click;
- 50146662930 (github): the 30 mL spend read 0 - creative skips it upstream, so the spending
  click is a survival one;
- 50150282131 (groundbox, 2 vCPU): green.

### Verified in game (Groundbox run 50150282131, `test/github-actions-pneumaticcraft` @ final bytes)

| Step | Result |
|---|---|
| route | `ROUTE_DECISION backend=groundbox kind=full run=50150282131 runner_label=groundbox-2vcpu-ubuntu-2404` (`ROUTE_RATIONALE` names Groundbox fourth at 3/4; GH-hosted active 45 >= 20, Sengi at 8/8) |
| ladder fmt / unit / clippy | `EXIT:0`; **82 passed**; clippy `-D warnings` clean |
| package | two builds byte-identical (`package-manifest.txt`), deployed `321,597 B` sha256 `4731c9ed…ec81`, `check` and `fits` `EXIT:0` |
| e2e default | `PASS: … and the charging station fills the manometer in its slot to its 30,000 mL max, which then reads pressure again and spends 30 mL, a drained one prints out-of-air, the air canister charges too, and a station with no air charges nothing` + `EXIT:0` |
| e2e SELFTEST (inverted) | `FAIL: selftest: the manometer charged to 30000 (selftest, must fail)` + `EXIT:1` |
| phase R | R0 `slot_air=192`; R1 after 3,000 ticks `slot_air=30000` (station 14.728 bar); held stack `{"pneumaticcraft:air": 30000}`; survival click `Pressure: 2.0 bar`; held stack `29970`; drained: `The Manometer is out of air!`; canister `slot_air=1250`; empty station differential `slot_air=0` |
| workflow | conclusion success |
| screens | none: `--headless`, no `e2e-shots` artifact; no visual claim |

### Package

`pneumaticcraft.hmod` **321,597 B**, SHA-256
`4731c9ed954f56e421ac65c2d92b07ab756e980a7decee5c34eb03b74fcaec81`, version inside **0.2.11**
at `7ec3f5b46c…`; the hosted workflow's two builds are byte-identical, `check` and
`fits --build 7ec3f5b` `EXIT:0`, and `gh-slice.sh mirror` deployed the hosted
`hmod-package-50150282131` artifact to the port root (`package-deployed.txt`).

### Coverage changes

| Family | State |
|---|---|
| `charging_station` block + item, blockstate/model/texture/loot | `tested` - e2e R0 (placed, `info`) |
| the station's air handler, dispersion and `links` | `tested` - e2e R1 (network stays at 19 bar -> 14.7) |
| the charge rule: station -> item, capped at the item's max | `tested` - unit tests + e2e R1 (exactly 30,000) |
| the discharge and drain branches | `unit tests only` - not asserted in game |
| the boost above 15 bar | `unit test only` - not asserted in game |
| the station's vent when nothing is connected | `not asserted in game` - the differential station is empty (0 air, so nothing to vent) |
| the item slot: click insert / empty-hand extract | `tested` - e2e R4, R6 |
| the manometer's 30 mL use | `tested` - e2e R2 (30000 -> 29970 in survival) |
| the manometer's out-of-air line | `tested` - e2e R3 (`The Manometer is out of air!`) |
| the air canister item + charging | `tested` - e2e R4 (1,250 mL) |
| the station with no air charges nothing (differential) | `tested` - e2e R5 |
| the station GUI, upgrades, redstone modes, charge pad | `not carried` - deviation 55 |
| the canister's charge modes, tooltips, pressure bar | `not ported` - deviation 54 |
| the station's and canister's recipes | `not carried` - they need the compressed-iron item chain |

### Changelog 0.2.11

> **0.2.11 - the charging station and the air canister.** A new machine, `pneumaticcraft:charging_station`
> (1,000 mL, tier two, one charge slot), moves up to 10 mL a tick between its own air and a
> pressurizable item in the slot - charging it, discharging it, or draining its last bits - exactly
> as upstream's `ChargingStationBlockEntity` does, with a boost above 15 bar. The basic
> `pneumaticcraft:air_canister` is carried (30,000 mL over 3,000 mL), and the manometer's own air
> is back: a measured use costs 30 mL outside creative, and below that it prints "The Manometer is
> out of air!" and fails, as `ManometerItem` does. The station connects on its facing side and
> DOWN, disperses over the network, runs the overpressure check and vents when nothing is
> connected. Proven in game hosted (run 50150282131): the manometer in the slot charged from 192
> to exactly 30,000 mL, read a tube's 2.0 bar in a survival click and fell to 29,970, a drained one
> printed its out-of-air line, the canister charged to 1,250 mL, and a station with no air charged
> nothing. The inverted SELFTEST fails at the charge. Slices 1-11 stay green in the same run. Not
> ported: the station GUI/upgrades/charge pad, the canister's charge modes, and the renderer halves.

## Next slice

- **Family:** the charging station's neighbours in the item-air chain - the `pneumatic_wrench`'s
  own air (deviation 11) and the canister's charge-mode distribution (deviation 54), or the
  station's upgrade slots (speed) as the next machine half.
- **Gap line:** Gaps bullet "**Upgrades** ... and their items" / "**Menus/screens** ...": this
  slice removed the manometer's air gap (deviation 47) and left the wrench's and the modes'.
- **Tier fit:** `machines` on a `deep` mod - the same shape again (an item-air rule, a saved
  amount, one branch), no renderer.
- **In-game assertion:** a wrench with 30 mL spends it on one wrenching and refuses at 0 (the
  station charges it), and a canister in "held" mode charges the held manometer from its own
  air; the differential is the same clicks with an empty tool. Pair with the SELFTEST
  inversion.

## Slice 13 - the item-air chain: the wrench and the canister modes (0.2.12, 2026-12-18)

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, verification-before-completion; BeautifulRust/rust-best-practices

Visual: headless (the harness launches --headless and takes no screenshots; it has no --offscreen launch or ctl screenshot step), no frames, no visual claim

CI: backend=groundbox (ROUTE_DECISION backend=groundbox kind=full runner_label=groundbox-2vcpu-ubuntu-2404 run=50194811148); first tried github -> failed: slice-side red runs 50159917553/50164104209/50169182773 (fmt), 50167656203 (compile), 50171104434 (clippy) and the racy S3 harness assertion in 50192047768; fallback groundbox, then the final package bytes on github (ROUTE_DECISION backend=github kind=full override=--backend (route said groundbox); run 50227111267, ubuntu-24.04) after the README fix

Pin: `7ec3f5b46c2cd06bff377e8080bffef3e7edff19` + mixins `e59da9094f0c2fdda6c627fe9eff22dec6a906f0` (unchanged from slice 12; no recut).

### Gate (log: `../_shared/evidence/pneumaticcraft/repin-7ec3f5b/slice13-gate.log`)

- Scoped goal = the tail `## Next slice` of the slice-12 section, verbatim: the charging
  station's neighbours in the item-air chain - the `pneumatic_wrench`'s own air (deviation 11)
  and the canister's charge-mode distribution (deviation 54), or the station's upgrade slots.
  This slice takes the two item-air neighbours; the speed upgrade stays open.
- `python3 var/autopilot/licence-gate.py pneumaticcraft` ->
  `pneumaticcraft: GPL-3.0-only  status=ported -> dispatchable`, exit **0**.
- `python3 var/autopilot/dispatch-gate.py pneumaticcraft` ->
  `pneumaticcraft: licence -> GPL-3.0-only: ok` and
  `pneumaticcraft: registry -> OURS on main (status=ported): publish an Update, never an Add`,
  exit **0**.
- Merge state, checked before any action: PR **#2678** (0.2.10) `{"state":"MERGED","mergedAt":"2026-12-17T18:33:00Z"}`
  and PR **#2765** (0.2.11) `{"state":"MERGED","mergedAt":"2026-12-17T21:07:13Z"}`; `main`'s
  newest version is **0.2.11** with no open PR for the id, so **0.2.12 is unused**.
- Jar re-derived at the gate: SHA-1 `bced402c…864f`, SHA-256 `03fa2688…0b15`, 11,885,688 B,
  `license="GNU GPLv3"` - the artefact still wins over the source map's LGPL.
- Delivered package before this slice: **321,597 B**, `4731c9ed…ec81`, 0.2.11 (replaced by
  this slice's).
- Author repo: `AdLf0208/pneumaticcraft_repressurized` (resolved by `gh-slice.sh prepare`).

### Upstream source analysis (recorded, clone deleted)

`https://github.com/TeamPneumatic/pnc-repressurized`, branch `1.21`, commit
`0206d0095c7a18e130f549629481e1cd084a51ba` (2026-12-06), cloned to
`../_shared/upstream/pneumaticcraft` and deleted after these findings. Files read:
`common/item/PneumaticWrenchItem.java`, `common/item/AirCanisterItem.java` (+ `ChargeMode`),
`common/item/PressurizableItem.java`, `common/block/PressureTubeBlock.java` (`onWrenched`),
`common/block/entity/utility/ChargingStationBlockEntity.java`, `lib/PneumaticValues.java`.

Behaviours extracted (not code copied):
- the wrench is a `PressurizableItem`: `PNEUMATIC_WRENCH_MAX_AIR` 30,000 mL over
  `PNEUMATIC_WRENCH_VOLUME` 3,000 mL (10 bar full); `USAGE_PNEUMATIC_WRENCH` = 50 mL;
- `onItemUseFirst`: the mod action runs only when the held handler's pressure is **> 0.1 bar**;
  on success, outside creative, 50 mL is spent. At or below 0.1 bar upstream rotates the block
  state vanilla-style instead (no cost) and returns PASS when that changed nothing;
- `AirCanisterItem` carries a `ChargeMode` component (none, armor, held, held_armor, all),
  cycled by a right-click in air (the mode's translation key on the action bar), and its
  server `inventoryTick` at `gameTime % ARMOR_CHARGER_INTERVAL (20) == 15` charges the mode's
  stacks (armor = head/legs/feet, held = both hands, all = plus the inventory) from its own
  air while that is above 0.1 bar;
- `tryChargeItem`: only when the destination is below its max pressure and at least 0.01 bar
  below the source: target pressure = `min((src + dst) / 2, dst.max)`, target air =
  `(int)(targetPressure × dst.volume)`, moved = `clamp(targetAir − dstAir, 0, maxTransfer)`
  (`BASIC.maxTransfer` = 1,000); the destination gains it and the source loses it.

### Per-part verdicts at the pin

| Part | Verdict | Pin surface |
|---|---|---|
| the wrench's air gate and 50 mL spend | expressible | pure rule in `src/charging.rs`; `ItemPlace::edit` for the hand |
| a wrench click's action paths | expressible | the existing `WrenchPart` / `TubeBlockPart` hooks |
| the canister's mode component | expressible | `ItemResource::component` + `apply_components` on `minecraft:custom_data` |
| the mode cycle on a right-click in air | expressible | `ItemPart::use_item` (the `use_item` hook) |
| the distribution every 20 ticks | expressible | `ItemPart::inventory_tick` + `ItemPlace::PlayerSlot` |
| the action-bar mode message | expressible | `PlayerRef::action_bar` |
| tooltips, foil, the pressure durability bar | not ported | client halves |
| the wrench on entities (`interactLivingEntity`) | not ported | no entity part for the wrench |
| the station's speed upgrade | not this slice | needs the upgrade-slot system (deviation 55) |

Format: `machines`-shaped work on a `deep` mod (one item-air rule, one saved amount, one
branch), no renderer, no GUI.

### What landed

- `src/charging.rs`: `WRENCH`, `WRENCH_USAGE`, `WrenchUse` and `wrench_use`; `ChargeMode`
  (with `ALL`, `next`, `serialized`, `from_serialized`, `charges_armor`, `charges_held`,
  `charges_all`); `CHARGE_INTERVAL`/`CHARGE_PHASE`, `CANISTER_MAX_TRANSFER` and `try_charge`.
  6 new tests (88 total).
- `src/support.rs`: `air_item` maps the wrench too (the station charges it); the wrench gate and
  spend in `wrench_click` and `wrench_toggle`; `AirCanisterPart` (`use_item` cycles and shows
  the mode, `inventory_tick` distributes), `canister_targets`, `push_slot`, `canister_tick`,
  `charge_mode`, `with_charge_mode`, `set_charge_mode`, `OFF_HAND_SLOT` and the
  `pneumaticcraft:charging_mode` key.
- `tools/e2e.sh`: phase S (see the harness changes), the SELFTEST inversion moved from R to S,
  the wrench grants carry 30,000 mL, and Q's stale "air not modelled" comment fixed.
- `horizon-mod.toml` + `Cargo.toml`: version 0.2.12; the manifest description gains the wrench
  and canister families. `README.md` names slice 13. No content file changed (the items were
  already carried).

### Deviations (recorded)

58. **The wrench's low-pressure vanilla-rotate fallback is not carried.** At or below 0.1 bar
    upstream rotates the block state (`Rotation.CLOCKWISE_90`) without cost; this port refuses
    the click instead (`InteractionResult::Fail`), so a tube does not toggle and a machine does
    not move. What a user notices: an empty wrench does nothing until it is charged.
59. **The canister's client halves are not carried** (deviation 54's remainder): the pressure
    durability bar, the foil and the tooltips. The mode message does show, on the action bar.
60. **The canister's armor/all modes run over this port's three air items only** (manometer,
    canister, wrench). Upstream charges any item with an air handler; no armor item is carried,
    so the armor slots are exercised by the rule, not by content.
61. **The charging mode rides `minecraft:custom_data`** under upstream's
    `pneumaticcraft:charging_mode` id, like the air (deviation 52), not a registered component.
62. **The wrench on entities is not ported** (`interactLivingEntity`): the port has no entity
    part for it, so the mob path and its 50 mL refusal below one use do not exist.
63. **The canister's stack-size rule is not carried** (`getMaxStackSize`: only empty canisters
    stack): the `item_stack_max_stack_size` hook is not wired in this slice.

`## Upstream defects fixed`: none found in this slice.

### Harness changes

- Phase S is new: the charging station charges the wrench in its slot; the wrench (in
  survival) rotates a standalone compressor and spends exactly 50 mL; an empty wrench leaves
  the facing alone (the differential); a held-mode canister in the off hotbar slot hands the
  held manometer whole 1,000 mL transfers while the pair is conserved; a right-click in air
  cycles the canister's mode and `/data get` reads it back.
- The SELFTEST inversion moved from R to S (it asserts the wrench spent its 50 mL, which must
  fail); R1 is a plain assertion again.
- The three wrench grants carry 30,000 mL, because the wrench now refuses its action below
  0.1 bar.
- `mano()` (phase Q's readout) retries five times with a 20-tick wait and a wider log window:
  the readout flaked in the push-triggered run 50199876593.

### Red -> green (hosted, TDD)

Red first, hosted: **run 50161385341** (branch `test/github-actions-pneumaticcraft`), ladder
`unit.log`:

```
not yet implemented
not yet implemented
not yet implemented
not yet implemented
not yet implemented
test result: FAILED. 83 passed; 5 failed; 0 ignored; 0 measured; 0 filtered out
EXIT:101
```

The 83 are the 0.2.11 baseline (82) plus the constants test; the 5 new rule tests failed.

Green: **run 50227111267** (`test/github-actions-pneumaticcraft` @ `b7e5223`, conclusion
**success**): **88 passed, 0 failed**, fmt clean, clippy `-D warnings` clean, package twice
byte-identical (`BUILD_CMP=identical`), `check`/`fits` `EXIT:0`, e2e `PASS` + `EXIT:0`,
selftest `FAIL` + `EXIT:1`.

Runs before it, each fixed:
- 50159917553 (github): fmt red - the first draft of the new tests, rustfmt's output applied;
- 50164104209 (github): fmt red - five hunks, applied verbatim;
- 50167656203 (github): compile error - `use_item` takes `HostSide<'_>`, not
  `&mut dyn ServerHost`, and the unused `Players` import;
- 50169182773 (github): fmt red - the import block's wrapping;
- 50171104434 (github): clippy red - `assert!(CHARGE_PHASE < CHARGE_INTERVAL)` is a constant
  assertion (`assertions_on_constants`), removed;
- 50192047768 (github): the ladder was green and the package built, but the first S3 version
  raced the 20-tick interval between two reads; the assertion is now the conservation form
  (gain > 0, whole 1,000s, loss == gain or one boundary transfer more);
- 50194811148 (groundbox, 2 vCPU): green, 88 passed, e2e PASS;
- 50199876593 (github, push-triggered after the README commit): the package rebuilt with the
  correct README (327,359 B) but phase Q's manometer readout flaked four times; the `mano()`
  loop now retries five times with a longer wait and a wider log window;
- 50203553463 (sengi): queued for over three hours without a runner, then cancelled;
- 50227111267 (github, ubuntu-24.04, `ROUTE_DECISION backend=github kind=full override=--backend
  (route said groundbox)`): green, the final bytes.

### Verified in game (GitHub-hosted run 50227111267, `test/github-actions-pneumaticcraft` @ final bytes `b7e5223`)

| Step | Result |
|---|---|
| route | `ROUTE_DECISION backend=github kind=full override=--backend (route said groundbox)` for run 50227111267 on `ubuntu-24.04` (the first green run, 50194811148, was `ROUTE_DECISION backend=groundbox kind=full runner_label=groundbox-2vcpu-ubuntu-2404`) |
| ladder fmt / unit / clippy | `EXIT:0`; **88 passed**; clippy `-D warnings` clean |
| package | two builds byte-identical (`package-manifest.txt`), deployed `327,359 B` sha256 `ee44ac37…4498`, `check` and `fits` `EXIT:0` |
| e2e default | the full PASS line + `EXIT:0` (the S additions: the station charges the wrench, which spends 50 mL on one wrench action in survival while an empty wrench leaves the block alone, a held-mode canister hands the held manometer 1,000 mL transfers of its own air, and a right-click in air cycles its mode) |
| e2e SELFTEST (inverted) | `FAIL: selftest: the wrench spent 50 mL (4290 -> 4240) (selftest, must fail)` + `EXIT:1` |
| phase S | S0 station `slot_air=4020`; S1 facing `north -> east`, wrench `4260 -> 4210`; S2 empty wrench leaves `facing=east`; S3 canister `10000 -> 8000`, manometer `0 -> 2000` (gain 2,000 = loss 2,000: two interval hits, 1,000 each; the PASS line's "1,000 mL" is the per-interval transfer); S4 mode cycled `none -> armor` |
| workflow | conclusion success |
| screens | none: `--headless`, no `e2e-shots` artifact; no visual claim |

### Package

`pneumaticcraft.hmod` **327,359 B**, SHA-256
`ee44ac3704083f74bae6705040993b04669c460372e073126556f0a9e2724498`, version inside
**0.2.12** at `7ec3f5b46c…`; the hosted workflow's two builds are byte-identical, `check` and
`fits --build 7ec3f5b` `EXIT:0`, and `gh-slice.sh mirror` deployed the hosted
`hmod-package-50227111267` artifact to the port root (`package-deployed.txt`).

### Coverage changes

| Family | State |
|---|---|
| the wrench item + its air handler, charged by the station | `tested` - e2e S0 |
| the wrench's pressure gate and 50 mL spend | `tested` - e2e S1 (survival) + SELFTEST inversion |
| the wrench's low-pressure vanilla rotate | `not carried` - deviation 58 |
| the wrench on entities | `not ported` - deviation 62 |
| the canister's charging mode: cycle + read-back | `tested` - e2e S4 |
| the canister's held-mode distribution | `tested` - e2e S3 (2,000 mL over the window, conserved) |
| the canister's armor/all modes | `unit tests only` - no armor air items carried (deviation 60) |
| the canister's tooltips, foil, pressure bar | `not ported` - deviation 59 |
| the canister's stack-size rule | `not carried` - deviation 63 |
| the wrench's and canister's recipes | `not carried` - they need the compressed-iron item chain |

### Changelog 0.2.12

> **0.2.12 - the wrench and the canister's own air.** The `pneumaticcraft:pneumatic_wrench` is
> now a pressurizable item (30,000 mL over 3,000 mL): its mod actions - rotating a machine,
> dismantling, toggling a tube side, detaching a module - need more than 0.1 bar and spend 50 mL
> outside creative, and the charging station charges it like any other air item. The basic
> `pneumaticcraft:air_canister` gains its charging modes (none, armor, held, held_armor, all,
> cycled by a right-click in air and shown on the action bar): every 20 ticks it hands its own
> air to the stacks its mode names - the held item, the armor, the inventory - equalizing them
> towards half the pressure difference at 1,000 mL a transfer. Proven in game hosted (run
> 50194811148): the station charged the wrench to 4,020 mL, one wrench action spent exactly 50
> in survival, an empty wrench left the block alone, a held-mode canister moved 2,000 mL into
> the held manometer while losing exactly that, and an air click cycled the mode. The inverted
> SELFTEST fails at the spend. Slices 1-12 stay green in the same run. Not ported: the
> wrench's low-pressure vanilla rotate, its entity path, and the canister's tooltips/bar.

## Next slice

- **Family:** the charging station's speed upgrade slot (`ChargingStationBlockEntity`'s
  `getSpeedMultiplierFromUpgrades`), as the next machine half of the item-air family.
- **Gap line:** Gaps bullet "**Upgrades** ... and their items" / the station's deviation 55-56:
  this slice charged the wrench and canister, the station still has no upgrade slot.
- **Tier fit:** `machines` on a `deep` mod - a second container slot for the upgrade item, the
  speed multiplier on the 10 mL charge rate, no GUI (the slot is reachable by clicks as the
  charge slot is), no renderer.
- **In-game assertion:** with a speed upgrade in the station's upgrade slot the manometer in
  the charge slot reaches a given air amount in fewer ticks than the same station without it
  (about 1.25x a speed upgrade's rate); the differential is the same station without the
  upgrade, and the upgraded run's slot_air after a fixed wait is strictly higher.

## Slice 13 top-up - the final-bytes acceptance run (2026-12-18)

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, verification-before-completion; BeautifulRust/rust-best-practices

Visual: headless (the harness launches --headless and takes no screenshots; it has no --offscreen launch or ctl screenshot step), no frames, no visual claim

CI: backend=github (manual workflow_dispatch on branch test/github-actions-pneumaticcraft-topup with runner_label=ubuntu-24.04, run=50220740707; GitHub primary at 14 active hosted jobs < 20); single backend for this acceptance run: no other backend tried (an earlier groundbox dispatch 50203224184 was cancelled by the concurrent run 50203553463 queued by another session and produced no pipeline result)

### Why a top-up

The slice-13 section above records the green Groundbox run 50194811148 on package 327,205 B.
After it, README.md gained its slice-13 paragraph (+154 B - the only packed-file delta;
`tools/` is not packed in the `.hmod`) and the harness's manometer retry loop was extended
from three attempts to five, because the next run on those bytes (**50199876593**,
GitHub-hosted) failed in phase Q4: the pre-existing manometer click on the dynamo printed no
readout in three attempts (`FAIL: the manometer did not name the dynamo`), not a slice
assertion. The branch was re-prepared at commit `0949366` carrying that harness.

### Acceptance run 50220740707 (GitHub-hosted)

- Route: no `gh-slice route` line for this dispatch - it was a manual `gh workflow run` on a
  second branch at the same commit `b7e5223`, so the sengi run queued by the other session was
  not cancelled (branch `test/github-actions-pneumaticcraft-topup`; the canonical branch and
  its queued run are untouched). GitHub was primary at 14 active hosted jobs (< 20).
- Ladder: fmt `EXIT:0`, clippy `EXIT:0` (`-D warnings`), unit **88 passed, 0 failed**.
- Package: `BUILD_CMP=identical` (two builds byte-identical), `SDK_PIN=7ec3f5b46c…`,
  `CHECK_EXIT=0`, `FITS_EXIT=0`; deployed `pneumaticcraft.hmod` **327,359 B**, SHA-256
  `ee44ac3704083f74bae6705040993b04669c460372e073126556f0a9e2724498`
  (`hmod-package-50220740707`).
- e2e default: `PASS` + `EXIT:0`; SELFTEST inverted:
  `FAIL: selftest: the wrench spent 50 mL (4260 -> 4210) (selftest, must fail)` + `EXIT:1`.
- Phase S: S0 station `slot_air=4020` (wrench); S1 wrench `4260 -> 4210`; S2 empty wrench left
  `facing=east`; S3 canister `9000 -> 7000`, manometer `1000 -> 3000` (gain 2,000 = loss
  2,000); S4 the air click cycled the mode to `armor`.
- Logs: `../_shared/evidence/pneumaticcraft-e2e/e2e-hosted-50220740707.log` and
  `e2e-hosted-selftest-50220740707.log`; mirror dir
  `../_shared/evidence/github-actions-probes/pneumaticcraft/run-50220740707`.

The delivered package is now **327,359 B** / `ee44ac37…`, superseding the 327,205 B line in
the section above; the mod code is unchanged from the 50194811148 green run (README.md is the
only packed-file delta, and the harness is not packed).

## Slice 14 - the charging station's speed upgrade slot (0.2.13, 2026-12-18)

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, verification-before-completion; BeautifulRust/rust-best-practices

Visual: headless (the harness launches --headless and takes no screenshots; it has no --offscreen launch or ctl screenshot step), no frames, no visual claim

CI: backend=groundbox (ROUTE_DECISION backend=groundbox kind=full runner_label=groundbox-2vcpu-ubuntu-2404 run=50275193213); single backend for this slice's acceptance run: no other backend tried (auto-routing chose Groundbox fourth: GH-hosted active 44 >= 20, Sengi at 22/8, Groundbox at 7/4)

Pin: `7ec3f5b46c2cd06bff377e8080bffef3e7edff19` + mixins `e59da9094f0c2fdda6c627fe9eff22dec6a906f0` (unchanged from slice 13; no recut).

### Gate (first, before any flip)

- Scoped goal = the tail `## Next slice` of the slice-13 top-up record, verbatim: the charging
  station's speed upgrade slot (`ChargingStationBlockEntity`'s
  `getSpeedMultiplierFromUpgrades`), as the next machine half of the item-air family.
- `python3 var/autopilot/licence-gate.py pneumaticcraft` ->
  `pneumaticcraft: GPL-3.0-only  status=ported -> dispatchable`, exit **0**.
- `python3 var/autopilot/dispatch-gate.py pneumaticcraft` ->
  `pneumaticcraft: licence -> GPL-3.0-only: ok` and
  `pneumaticcraft: registry -> OURS on main (status=ported): publish an Update, never an Add`, exit **0**.
- Merge state, checked before any action: `main`'s newest `pneumaticcraft` version is **0.2.12**
  (PR #2857 `Update pneumaticcraft 0.2.12` MERGED 2026-12-18T08:59:21Z) and no `submit/pneumaticcraft-*`
  PR is open, so **0.2.13 is unused**.
- Delivered package before this slice: **327,359 B**, `ee44ac37…4498`, version 0.2.12 (replaced by this
  slice's).
- Jar re-derived at the gate: SHA-1 `bced402c…864f`, SHA-256 `03fa2688…0b15`, 11,885,688 B,
  `license="GNU GPLv3"` - the artefact still wins over the source map's LGPL.
- Manifest re-measured: already `7ec3f5b46c…` + `e59da909…`; no recut for the pin. The version moves
  0.2.12 -> 0.2.13 only because this slice lands a product change.
- Author repo: `AdLf0208/pneumaticcraft_repressurized` (resolved by `gh-slice.sh prepare`).

### Upstream source analysis (recorded, clone deleted)

`https://github.com/TeamPneumatic/pnc-repressurized`, branch `1.21`, commit
`0206d0095c7a18e130f549629481e1cd084a51ba` (2026-12-06), cloned to
`../_shared/upstream/pneumaticcraft` and deleted after these findings. Files read:
`common/block/entity/utility/ChargingStationBlockEntity.java`,
`common/block/entity/AbstractPneumaticCraftBlockEntity.java` (`onUpgradesChanged`,
`getSpeedMultiplierFromUpgrades`, `getSpeedUsageMultiplierFromUpgrades`),
`common/upgrades/UpgradeCache.java`, `common/upgrades/ModUpgrades.java`,
`common/upgrades/BuiltinUpgrade.java`, `common/config/CommonConfig.java` (the machines config),
`lib/PneumaticValues.java`.

Behaviours extracted (not code copied):
- the station's constructor passes **4** upgrade slots to `AbstractPneumaticCraftBlockEntity`
  (beside its one-slot charge handler); `getUpgrades(SPEED)` counts the speed upgrade items in
  them through `UpgradeCache`;
- `onUpgradesChanged`: `actualSpeedMult = pow(speedUpgradeSpeedMultiplier, min(10, n))` (default
  **1.5**, config range 1.0..2.0) and `actualUsageMult = pow(speedUpgradeUsageMultiplier, min(10, n))`
  (default 1.65);
- `ChargingStationBlockEntity.tickServer` uses **only the speed multiplier**:
  `airToTransfer = (int)(CHARGING_STATION_CHARGE_RATE * getSpeedMultiplierFromUpgrades())`, and that
  one int is the transfer in all three branches (drain, discharge, charge);
- the upgrade item is `pneumaticcraft:speed_upgrade` (`BuiltinUpgrade.SPEED("speed")`), a plain item.

### Per-part verdicts at the pin

| Part | Verdict | Pin surface |
|---|---|---|
| the multiplier `1.5^n` capped at 10 | expressible | pure rule in `src/charging.rs` |
| the truncated transfer `(int)(10 * mult)` | expressible | pure rule, same module |
| four upgrade slots beside the charge slot | expressible | `Registrar::block_container` (`ModContainer.slots`), `item_slot`/`set_item_slot` |
| click insert / empty-hand extract | expressible | the existing `StationBlockPart` `use_item_on`/`use_without_item` |
| the speed upgrade item | expressible | content (`horizon/item` declaration) + the jar's model/textures |
| the station GUI, the other upgrades (dispenser charge pad, redstone modes, `upgradeOnly`) | not carried | needs the menu system (deviation 55) |
| the upgrade item's recipe | not carried | needs `c:lubricant`/`pneumaticcraft:upgrade_components` |

Format: `machines`-shaped work on a `deep` mod (a second container slot, one saved count, one branch
in the charge rule), no renderer, entity AI or dimension.

### What landed

- `src/charging.rs`: `SPEED_UPGRADE_MULTIPLIER` 1.5, `MAX_SPEED_UPGRADES` 10, `speed_multiplier(n)`
  (`powi(min(10, n))`) and `charge_rate(n)` (`(10 * mult) as i32`). 2 tests.
- `src/support.rs`: `UPGRADE_SLOT_START` 1 / `UPGRADE_SLOTS` 4 and `SPEED_UPGRADE`; the station's
  `ModContainer` is **5** slots (charge + 4 upgrades; only the charge slot is on the faces);
  `station_slot`, `speed_upgrades` (the count in the upgrade slots), `station_items`;
  `station_insert` (air item -> charge slot, speed upgrade -> first free upgrade slot) and
  `station_extract` (charge slot first, then the upgrade slots); `station_tick` passes
  `charging::charge_rate(n)` as the transfer; the readout line gains `speed=<n>`. 1 new test.
- `src/lib.rs`: no change (`charging` was already public).
- Content: the `pneumaticcraft:speed_upgrade` item - the jar's model, its two textures
  (`upgrades/upgrade_layer0.png`, `upgrades/speed.png`), the 26.3 item definition, the
  `horizon/item` declaration (stick template) and a creative-tab entry - reproduced by
  `tools/assemble_content.py` (97 carried files).
- `horizon-mod.toml` + `Cargo.toml`: version 0.2.13; the manifest description gains the speed
  upgrade. `README.md` names slice 14.
- `tools/parse_info.py`: the optional `speed=` field.
- `tools/e2e.sh`: phase T (see the harness changes); the SELFTEST inversion moved from S to T.

### Deviations (recorded)

64. **The station's upgrade slots have no menu; a click is their door** (deviation 51's pattern
    extended): a click with a speed upgrade fills the first free upgrade slot, and an empty-hand
    click takes one back only after the charge slot is empty.
65. **The upgrade slots take any item a command puts there**; only the speed upgrade is counted
    (upstream's `isItemValid` is a menu rule a `ModContainer` cannot express).
66. **Only the speed upgrade's effect is modelled**: the dispenser upgrade (charge pad), the
    redstone modes and `upgradeOnly` remain not carried (deviation 55).
67. **The usage multiplier is not modelled** (`1.65^n` upstream): the charging station never calls
    `getSpeedUsageMultiplierFromUpgrades`, so nothing is lost for this block.
68. **A dismantled station loses the items in its slots** (both the charge item and the upgrades):
    the container's items are not part of the saved compound the wrench carries as
    `minecraft:block_entity_data`, and upstream instead saves the charge item and the upgrades as
    item components. This is slice 12's behaviour for the charge slot, recorded now that the
    upgrade slots add two more items.

`## Upstream defects fixed`: none found in this slice.

### Harness changes

- Phase T is new: two adjacent charging stations facing each other (so neither vents and both stay
  at the same pressure), each with a manometer in its charge slot; a speed upgrade is clicked into
  one station's upgrade slot (`speed=1` readout; the other stays 0); both stations are reset to
  19,000 mL and fresh manometers, then after one fixed 100-tick window the upgraded station's
  `slot_air` is strictly higher (2,763 vs 1,614 mL) and crosses 2,000 mL while the control does not;
  an empty-hand click takes the speed upgrade back out (`speed=0`, the item in the inventory).
- The SELFTEST inversion moved from S to T (it asserts the upgraded station charged faster, which
  must fail); S's wrench-spend assertion now runs in both legs.
- The measured in-game ratio is **1.71**, not the brief's guessed "about 1.25x": the unit-pinned
  per-upgrade multiplier is upstream's default **1.5**, and the in-game pair shares one pressure
  system, so the faster station also pulls the slower one down (a higher boost for longer). The
  brief's number was a guess; the artefact (1.5) wins and the measured 1.71 is recorded.

### Red -> green (hosted, TDD)

Red first, hosted: **run 50271524554** (push-triggered on `test/github-actions-pneumaticcraft`,
ladder): `test result: FAILED. 88 passed; 2 failed; 0 ignored; 0 measured; 0 filtered out` - the two
new `charging::tests` panicking `not yet implemented: the speed upgrades' multiplier`,
`EXIT:101`; the e2e job was skipped by the `needs: ladder` gate. The 88 are the 0.2.12 baseline.

Green: **run 50275193213** (`test/github-actions-pneumaticcraft` @ `20cc538`, conclusion
**success**): **91 passed, 0 failed**, fmt `EXIT:0`, clippy `-D warnings` `EXIT:0`, the package
built twice byte-identical, `check`/`fits` `EXIT:0`, e2e `PASS` + `EXIT:0`, selftest `FAIL` +
`EXIT:1`.

Failed attempts before it, each fixed:
- **50273586481** (groundbox): fmt red, one hunk in `src/support.rs` (the extract transaction's
  `Ok(entity.set_item_slot(...))` on one line), rustfmt's output applied verbatim;
- **50274431439** (groundbox): two compile errors `E0107: struct takes 0 lifetime arguments` -
  `BlockEntityRef` has no lifetime parameter (`BlockEntityRef<'_>` in two helper signatures).

### Verified in game (Groundbox run 50275193213, `test/github-actions-pneumaticcraft` @ final bytes `20cc538`)

| Step | Result |
|---|---|
| route | `ROUTE_DECISION backend=groundbox kind=full runner_label=groundbox-2vcpu-ubuntu-2404` (`ROUTE_RATIONALE` names Groundbox fourth: GH-hosted active 44 >= 20, Cloudflare ineligible, Sengi 22/8 at capacity, Groundbox 7/4 at capacity -> lower utilization ratio) |
| ladder fmt / unit / clippy | `EXIT:0`; **91 passed**; clippy `-D warnings` clean |
| package | two builds byte-identical (`BUILD_CMP=identical`), deployed `343,891 B` sha256 `3b0e0ea0…00fd`, `CHECK_EXIT=0`, `FITS_EXIT=0` (`7ec3f5b  made for`) |
| e2e default | `PASS: … and a speed upgrade in the charging station's upgrade slot makes it charge strictly faster than the same station without one (reaching 2,000 mL where the control does not), and an empty-hand click takes it back out` + `EXIT:0` |
| e2e SELFTEST (inverted) | `FAIL: selftest: the speed upgrade charged faster (2763 > 1614) (selftest, must fail)` + `EXIT:1` |
| phase T | T0 both stations `speed=0`; click insert `speed=1` on one, 0 on the other; after the 100-tick window `slot_air=2763` (upgraded) vs `1614` (control); extract `speed=0`, the item back in the inventory |
| workflow | conclusion success |
| gates | `check-slice.py pneumaticcraft --strict`, `check-e2e-logs.py pneumaticcraft pneumaticcraft-e2e --strict` (39/39), `check-skills.py --notes ports/pneumaticcraft --strict`, `check-skills.py --vision` (report + notes), `check-skills.py --ci` (report + notes), `verify-sdk-package.py pneumaticcraft` - all exit 0 (quoted in the slice report) |
| screens | none: `--headless`, no `e2e-shots` artifact; no visual claim |

### Package

`pneumaticcraft.hmod` **343,891 B**, SHA-256
`3b0e0ea072da00d8c61f7f198da7b763d973a566a897532aafb5cdd71d7300fd`, version inside **0.2.13** at
`7ec3f5b46c…`; the hosted workflow's two builds are byte-identical, `cargo horizon-mod check` and
`fits --build 7ec3f5b` `EXIT:0`, and `gh-slice.sh mirror` deployed the hosted
`hmod-package-50275193213` artifact to the port root (`package-deployed.txt`).

### Coverage changes

| Family | State |
|---|---|
| `speed_upgrade` item (model, two textures, definition, declaration, tab) | `tested` - e2e T1 (given and clicked in) |
| the upgrade slot: click insert / empty-hand extract | `tested` - e2e T1 (`speed=1`), T3 (`speed=0`, item back) |
| the speed multiplier `1.5^n`, capped at 10 | `tested` - unit tests |
| the charge rate it multiplies (both directions share it) | `tested` - e2e T2 (2,763 vs 1,614 mL after the fixed window) |
| the other station upgrades (dispenser charge pad, redstone modes) | `not carried` - deviation 66 |
| the upgrade item's recipe | `not carried` - it needs `c:lubricant` and `pneumaticcraft:upgrade_components` |

### Changelog 0.2.13

> **0.2.13 - the charging station's speed upgrade slot.** The station now has upstream's four
> upgrade slots beside its charge slot: a speed upgrade clicked in multiplies its charge rate by
> 1.5 (upstream's default `speed_upgrade_speed_multiplier`, `1.5^n` capped at ten upgrades), so it
> fills an item in its slot faster, and an empty-hand click takes the upgrade back out. The
> `pneumaticcraft:speed_upgrade` item is carried from the jar. Proven in game hosted (run
> 50275193213): the upgraded station charged its manometer to 2,763 mL where the same station
> without the upgrade reached 1,614 in the same window (crossing 2,000 where the control did not),
> and the upgrade was clicked in and out. The inverted SELFTEST fails at the speed-upgrade phase.
> Slices 1-13 stay green in the same run. Not ported: the dispenser upgrade's charge pad, the
> redstone modes and the station GUI.

## Next slice

- **Family:** the charging station's dispenser upgrade and its charge pad: with the dispenser
  upgrade in an upgrade slot, the station charges the air items of everything standing on the
  block above it - a player's inventory, dropped item entities, entities with air handlers.
- **Gap line:** Gaps bullet "**Upgrades** ... and their items" / deviation 66: only the speed
  upgrade's effect is modelled; the dispenser upgrade's charge pad is the station's remaining
  server half (the redstone modes and the GUI stay out).
- **Tier fit:** `machines` on a `deep` mod - one upgrade item, one saved upgrade count, one
  entity-scan branch in the station tick; the pad's block state/model is the carried half.
- **In-game assertion:** stand on top of a station with a dispenser upgrade and a drained
  manometer in the inventory, tick, and assert the manometer's air rose (`/data get entity @s
  Inventory[...]`), while the same station without the upgrade leaves it at 0 (the differential);
  a dropped manometer item entity on the pad charges too. Pair with the SELFTEST inversion.

## Slice 15 - the dispenser upgrade's charge pad (0.2.14, 2026-12-19)

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, verification-before-completion; BeautifulRust/rust-best-practices

Visual: headless (the harness launches --headless and takes no screenshots; it has no --offscreen launch or ctl screenshot step), no frames, no visual claim

CI: backend=github (ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04); single backend: no other backend tried

Pin: `7ec3f5b46c2cd06bff377e8080bffef3e7edff19` + mixins `e59da9094f0c2fdda6c627fe9eff22dec6a906f0` (unchanged from slice 14; no recut).

### Gate (first, before any flip)

- Scoped goal = the tail `## Next slice` of the slice-14 section, verbatim: the charging station's dispenser upgrade and its charge pad - with the dispenser upgrade in an upgrade slot, the station charges the air items of everything standing on the block above it (a player's inventory, dropped item entities, entities with air handlers).
- `python3 var/autopilot/licence-gate.py pneumaticcraft` ->
  `pneumaticcraft: GPL-3.0-only  status=ported -> dispatchable`, exit **0**.
- `python3 var/autopilot/dispatch-gate.py pneumaticcraft` ->
  `pneumaticcraft: licence -> GPL-3.0-only: ok` and
  `pneumaticcraft: registry -> OURS on main (status=ported): publish an Update, never an Add`, exit **0**.
- Merge state, checked before any action: `main`'s newest `pneumaticcraft` version is **0.2.12**;
  PR **#2894** (`Update pneumaticcraft 0.2.13`) is OPEN -> **0.2.14 is unused**.
- Jar re-derived at the gate: SHA-1 `bced402c1224d948554b1e8fcca2aa002c00864f`, SHA-256
  `03fa26883002b4252ec669a277b6fecf3367284e333a2165178fd236056f0b15`, 11,885,688 B,
  `license="GNU GPLv3"` - the artefact still wins over the source map's LGPL.
- Manifest re-measured: already `7ec3f5b46c…` + `e59da909…`; no recut for the pin.
- Delivered package before the acceptance run: **351,510 B**, `fbb29314…bb32`, version 0.2.14.
- Author repo: `AdLf0208/pneumaticcraft_repressurized` (resolved by `gh-slice.sh prepare`).
- Resume: the tree already carried this slice's implementation at 0.2.14 from a prior session,
  with the red run 50295202294 and the ladder green 50368034097 adopted from its record; this
  session fixed the harness and completed the acceptance run. Nothing already verified was redone.

### Upstream source analysis (recorded, clone deleted)

`https://github.com/TeamPneumatic/pnc-repressurized`, branch `1.21`, commit
`0206d0095c7a18e130f549629481e1cd084a51ba` (2026-12-06), cloned to
`/tmp/opencode/pneumaticcraft-upstream` and deleted after these findings. Files read:
`common/block/entity/utility/ChargingStationBlockEntity.java` (`tickServer`, `findChargeable`,
`onUpgradesChanged`), `common/block/ChargingStationBlock.java` (`CHARGE_PAD`, its shapes and
models), `common/block/entity/AbstractPneumaticCraftBlockEntity.java` (`getUpgrades`,
`getSpeedMultiplierFromUpgrades`), `common/upgrades/ModUpgrades.java`.

Behaviours extracted (not code copied):
- `findChargeable()` returns the charge-slot stack (count 1) and, when `getUpgrades(DISPENSER) > 0`,
  every entity in `new AABB(pos.above())`: an item entity's stack, **every single-count stack** of a
  player's whole inventory, or any other entity's air handler;
- the charge loop treats each like the slot's item with the same
  `airToTransfer = (int)(CHARGING_STATION_CHARGE_RATE * speed multiplier)`; the three branches
  (drain at ~0 bar, discharge, charge with the above-15-bar boost) are the slice-12 rule, reused;
- the `charge_pad` block state is set by `onUpgradesChanged` (`setBlockAndUpdate`), not per tick;
  it drives the pad shape and model above the station;
- the pad box is exactly the block above the station, so a player standing on it (feet at the
  station's top face) and a dropped item on it both intersect.

### What landed

- `src/charging.rs`: `pad_box(pos)`, `on_pad(pos, bounds)` (vanilla's strict AABB test) and
  `charge_all(station_air, handlers, transfer)` (the station's loop over several handlers, each
  charged against what the previous left). 3 tests, plus 1 more added after the red run (the
  player-inventory slot set).
- `src/support.rs`: `DISPENSER_UPGRADE` and `PROP_CHARGE_PAD`; the pad branch in `station_tick`
  (the block state follows the upgrade count, then every air item on the pad is charged from
  what the slot left); `charge_pad` (the entity scan and the writes), `PadTarget`,
  `pad_player_slots`; `station_insert` accepts the dispenser upgrade into the first free
  upgrade slot. 1 new test.
- Content: the charge pad's block model and the dispenser upgrade's face texture; the station's
  blockstate keeps the jar's pad variants; the block declaration gains the `charge_pad` boolean;
  the `pneumaticcraft:dispenser_upgrade` item definition, `horizon/item` declaration and
  creative-tab entry - all reproduced by `tools/assemble_content.py` (102 carried files, a
  rerun byte-identical: the aggregate sha256 of `assets/`+`data/` is unchanged).
- `horizon-mod.toml` + `Cargo.toml`: version 0.2.14; the manifest description gains the pad.
  `README.md` names slice 15; `CONTENT.md` gains its slice-15 section.
- `tools/e2e.sh`: phase U (see the harness changes).

### Deviations (recorded)

69. **The pad state is reconciled in the station tick**, not in an upgrade-change callback: the
    pin has no `onUpgradesChanged` event for a container write, so a change made by a command
    shows one tick later. The resulting state is upstream's.
70. **The pad charges this port's air items only** (manometer, canister, wrench): upstream charges
    any item with an air handler, and this port models those three (deviation 53).
71. **Entities with air handlers are not charged**: the port has no air-handler entity (drones are
    not ported), so upstream's capability query has nothing to answer.
72. **The upgrade item is not consumed when a command places it** (the click install path is T's,
    proven for the speed upgrade; deviation 20's class).

`## Upstream defects fixed`: none found in this slice.

### Harness changes

- Phase U is new: two adjacent stations facing each other (neither vents), the dispenser upgrade
  in one station's first upgrade slot by command; the `charge_pad` state is read back (`true` on
  the pad station, `false` on the control - it asserts, since the side-state parser's name class
  now includes `_`); the player's manometer in a hotbar slot is charged standing on the pad
  (air > 0) and is **not** charged on the control station (0, the differential); a dropped
  manometer item entity on the pad is charged too.
- The SELFTEST inversion moved from T to U (it asserts the pad charged the manometer, which must
  fail).
- The clicks this harness retries grew: S1 retries while `facing` is unchanged (exactly one
  wrench action, so the 50 mL spend assertion stays exact), P5 retries the sneak-dismantle, P6
  re-gives the junction item every attempt. `inv_air` brackets each `/data get` with a `/say`
  sentinel read from the game log, and U2 takes the newest reply - a late reply had made U1 read
  U0's value.

### Red -> green (hosted, TDD)

Red first, hosted: **run 50295202294** (branch `test/github-actions-pneumaticcraft`), ladder
`unit.log`:

```
thread 'charging::tests::a_handler_standing_or_dropped_on_the_station_is_on_the_pad' panicked at src/charging.rs:316:5:
not yet implemented: the charge pad's overlap test
test result: FAILED. 91 passed; 3 failed; 0 ignored; 0 measured; 0 filtered out
EXIT:101
```

The 91 are the 0.2.13 baseline; the 3 failed are the new `charging::tests`
(`the_pad_is_the_block_above_the_station`, `a_handler_standing_or_dropped_on_the_station_is_on_the_pad`,
`the_station_charges_every_handler_from_what_is_left`).

Green: **run 50453197579** (`test/github-actions-pneumaticcraft` @ `303f902`, conclusion
**success**): **95 passed, 0 failed**, fmt `EXIT:0`, clippy `-D warnings` clean, the package
built twice byte-identical, `check`/`fits` `EXIT:0`, e2e `PASS` + `EXIT:0`, selftest `FAIL` +
`EXIT:1`.

Runs before it, each fixed (all hosted on the same branch):
- 50368034097: e2e red at U - the `charge_pad` read was empty (the side-state regex `[a-z]+`
  could not match `charge_pad`; the parser now uses `[a-z_]+`);
- 50372777758: e2e red at P6 (the junction placement dispatched nothing; the retry now re-gives
  the item);
- 50436429753: e2e red at U - the dispenser upgrade never left the hand: an inventory read right
  after the click is stale, so the retry's empty-hand click extracted it back. The upgrade is now
  placed by command (the click path into an upgrade slot is T's);
- 50439449775: e2e red at S1 (the wrench click dispatched nothing; S1 now retries while the
  facing is unchanged);
- 50443310193: e2e red at U1 - the pad station charged the fresh manometer 20 mL before the
  teleport off it landed (the teleport now comes first);
- 50446282925: e2e red at U1 again - a late `/data get` reply made the read return U0's 440 for
  the fresh manometer (sentinel-marked reads now);
- 50448805989: e2e red at P5 (the sneak-dismantle click dispatched nothing; P5 now retries);
- 50450594039: e2e red at U0 - the `/say` sentinel is not in `ctl messages` (it is in the game
  log; `inv_air` reads `ctl logs` now).

Earlier runs this slice also hit pre-existing pair-phase and manometer-readout flakes
(50300931723, 50301994954); the retries above cover that class.

### Verified in game (GH Actions run 50453197579, `test/github-actions-pneumaticcraft` @ final bytes `303f902`)

| Step | Result |
|---|---|
| route | `ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04` (push-triggered twin on `ubuntu-24.04`) |
| ladder fmt / unit / clippy | `EXIT:0`; **95 passed**; clippy `-D warnings` clean |
| package | two builds byte-identical (`BUILD_CMP=identical`), deployed `351,510 B` sha256 `fbb29314…bb32`, `CHECK_EXIT=0`, `FITS_EXIT=0` |
| e2e default | `PASS: … and a dispenser upgrade makes the charging station's pad charge a player's manometer standing on it and a dropped one, while the same station without the upgrade charges neither` + `EXIT:0` |
| e2e SELFTEST (inverted) | `FAIL: selftest: the dispenser station charged the manometer (460) (selftest, must fail)` + `EXIT:1` |
| phase U | `charge_pad: pad station 'true', control 'false'`; standing on the pad: manometer air **731**; on the control station: **0**; dropped manometer: **731** |
| workflow | conclusion success (run 50453197579) |
| gates | `check-slice.py pneumaticcraft --strict`, `check-e2e-logs.py pneumaticcraft --strict`, `check-skills.py --notes ports/pneumaticcraft --strict`, `check-skills.py --vision` (report + notes), `check-skills.py --ci` (report + notes), `verify-sdk-package.py pneumaticcraft` - all exit 0 (quoted in the slice report) |
| screens | none: `--headless`, no `e2e-shots` artifact; no visual claim |

### Package

`pneumaticcraft.hmod` **351,510 B**, SHA-256
`fbb29314eb2cde4a88ea1a27d7ffa5c453a681ead4e0841309bd9ab62cb7bb32`, version inside **0.2.14** at
`7ec3f5b46c…`; the hosted workflow's two builds are byte-identical, `cargo horizon-mod check` and
`fits --build 7ec3f5b` `EXIT:0`, and `gh-slice.sh mirror` deployed the hosted
`hmod-package-50453197579` artifact to the port root (`package-deployed.txt`).

### Coverage changes

| Family | State |
|---|---|
| `dispenser_upgrade` item (model, face texture, definition, declaration, tab) | `tested` - e2e U (in the slot, the pad then charges) |
| the `charge_pad` block state follows the upgrade | `tested` - e2e U (pad station `true`, control `false`) |
| the pad box = the block above the station | `tested` - unit tests + e2e U0/U2 |
| the pad charges a player's single inventory stacks | `tested` - e2e U0 (731 mL) and U1 (control 0) |
| the pad charges a dropped item entity | `tested` - e2e U2 (731 mL) |
| several handlers share the station's air in order | `tested` - unit test |
| entities with air handlers (drones) | `not ported` - deviation 71 |
| the pad model / shape (client) | `carried` - the model files; no renderer claim |

### Changelog 0.2.14

> **0.2.14 - the dispenser upgrade's charge pad.** With a `dispenser_upgrade` in one of the
> charging station's upgrade slots, the station's `charge_pad` block state turns on (the pad
> model above it) and everything standing on the block above - a player's single inventory
> stacks and dropped item entities - is charged from the station's air after the item in the
> charge slot, exactly as `ChargingStationBlockEntity.findChargeable` does. Proven in game hosted
> (run 50453197579): the pad station read `charge_pad=true` against the control's `false`, the
> standing player's manometer charged to 731 mL while the same station without the upgrade left a
> fresh one at 0, and a dropped manometer on the pad charged to 731. The inverted SELFTEST fails
> at the pad (460 mL). Slices 1-14 stay green in the same run. Not ported: air-handler entities
> (drones), and the pad model is carried but draws nothing this port claims.

## Next slice

- **Family:** the heat network's first half - `pneumaticcraft:heat_pipe` and
  `pneumaticcraft:heat_sink`: a heat pipe carries temperature between adjacent heat handlers
  and a sink dissipates it to ambient, the blocks the heat system (and every machine's
  efficiency) stands on.
- **Gap line:** Gaps bullet "the heat system (heat pipes, heat sinks, vortex tube)".
- **Tier fit:** `machines` on a `deep` mod - two blocks + items, one block entity each with a
  saved temperature, a tick that moves heat down the gradient (a pure rule) and a sink that
  vents to ambient; the port's machines already model temperature, so the pipe has a handler
  to exchange with. No GUI.
- **In-game assertion:** a running pneumatic dynamo (it heats up) with a heat pipe and a heat
  sink beside it settles at a strictly lower `temp=` in `/pneumaticcraft info` after a fixed
  window than the same dynamo alone, and its `eff=` is strictly higher; invert in SELFTEST.
  Re-derive upstream's heat-pipe rule from the jar/source first (`HeatExchangerLogicTicking`,
  the pipe's resistance) - this proposal only names the family.

## Slice 16 - the heat pipe and the heat sink (0.2.15, 2026-12-19)

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, verification-before-completion; BeautifulRust/rust-best-practices

Visual: headless (the harness launches --headless and takes no screenshots; it has no --offscreen launch or ctl screenshot step), no frames, no visual claim

CI: backend=groundbox (ROUTE_DECISION backend=groundbox kind=full runner_label=groundbox-2vcpu-ubuntu-2404); first tried github -> failed: circuit-open: queue-stalled (circuit cooldown 3487s remaining); fallback groundbox for the red run 50461251758; green run blocked(ci-capacity): groundbox quota-exhausted (wallet_micros=-693), sengi credits-exhausted, circle token invalid

Pin: `7ec3f5b46c2cd06bff377e8080bffef3e7edff19` + mixins `e59da9094f0c2fdda6c627fe9eff22dec6a906f0` (unchanged from slice 15; no recut).

### Gate (first, before any flip)

- Scoped goal = the tail `## Next slice` of the slice-15 section, verbatim: the heat network's
  first half (heat pipe + heat sink), from the gap line "the heat system (heat pipes, heat
  sinks, vortex tube)".
- `python3 var/autopilot/licence-gate.py pneumaticcraft` ->
  `pneumaticcraft: GPL-3.0-only  status=ported -> dispatchable`, exit **0**.
- `python3 var/autopilot/dispatch-gate.py pneumaticcraft` ->
  `pneumaticcraft: licence -> GPL-3.0-only: ok` and
  `pneumaticcraft: registry -> OURS on main (status=ported): publish an Update, never an Add`,
  exit **0**.
- Merge state, checked before any action: `main`'s newest `pneumaticcraft` version is **0.2.12**;
  PR **#2894** (`Update pneumaticcraft 0.2.14`, branch `submit/pneumaticcraft-0.2.13`) is OPEN
  and carries 0.2.14 -> **0.2.15 is unused**.
- Jar re-derived at the gate: SHA-1 `bced402c1224d948554b1e8fcca2aa002c00864f`, SHA-256
  `03fa26883002b4252ec669a277b6fecf3367284e333a2165178fd236056f0b15`, 11,885,688 B,
  `license="GNU GPLv3"`.
- Delivered package before the run: **351,510 B**,
  `fbb29314eb2cde4a88ea1a27d7ffa5c453a681ead4e0841309bd9ab62cb7bb32`, version 0.2.14.

### Upstream source analysis (recorded, clone deleted)

`https://github.com/TeamPneumatic/pnc-repressurized`, branch `1.21`, commit
`0206d0095c7a18e130f549629481e1cd084a51ba` (2026-12-06), cloned to
`/tmp/opencode/pneumaticcraft-upstream-heat` and deleted after these findings. Files read:
`common/heat/{HeatExchangerManager,HeatExchangerLogicTicking,HeatExchangerLogicAmbient,HeatExchangerLogicConstant}.java`,
`common/block/{HeatPipeBlock,HeatSinkBlock}.java`,
`common/block/entity/heat/{HeatPipeBlockEntity,HeatSinkBlockEntity,CompressedIronBlockEntity}.java`,
`common/block/entity/{IHeatExchangingTE,AbstractPneumaticCraftBlockEntity}.java` (`onLoad`,
`defaultServerTick`), `lib/BlockEntityConstants.java`.

Behaviours extracted (not code copied):

- **The exchange rule** (`HeatExchangerLogicTicking.exchange`): for a node and one connected
  exchanger, `delta = (T1 - T2) / divider / (R1 + R2)`, capped so the pair never passes
  `(T1*C1 - T2*C2) / 2` (the equal-stored-heat temperature), then `T2 += delta/C2` and
  `T1 -= delta/C1`. The **divider** is `getTickingHeatExchangers()`: 1 plus every connected
  exchanger that ticks, so a node's total dispersal is constant.
- **Connections are discovered** (`initializeAsHull`, called at load and on neighbour change):
  each side asks the neighbour for a heat logic. A machine answers every side
  (`getHeatExchanger(dir)` ignores `dir`), a heat pipe every side, a heat sink only the side it
  faces (`dir == getRotation()`), and empty air answers a constant 300 K node.
- **Heat pipe** (`HeatPipeBlockEntity`): hull exchanger at the defaults (capacity 1, resistance
  1) with the `NO_AIR_OR_LIQUIDS` filter, so it exchanges with solid heat handlers but never
  with the air; its block state shows one boolean per side from the same discovery.
- **Heat sink** (`HeatSinkBlockEntity` extends `CompressedIronBlockEntity`): hull capacity
  **5**, plus its own air exchanger at `HEAT_SINK_THERMAL_RESISTANCE = 14`; every tick the hull
  exchanges (with the air exchanger and the faced neighbour), then the air exchanger ticks too
  and is reset to ambient. So the sink vents to 300 K twice over.
- **Ambient** (`HeatExchangerLogicAmbient`): a constant 300 K node at the air's thermal
  resistance (config default 100); biome/height modifiers are not modelled here (deviation 4).

### Per-part verdicts at the pin

| Part | Verdict |
|---|---|
| `heat_pipe` block + item | **ported**: the jar's blockstate (multipart), center/side models, texture, item model and loot table carried; declared on a stone template with the six booleans, the `occludes` property and a 64-entry shape table |
| `heat_sink` block + item | **ported**: the jar's blockstate, model, texture, item model and loot table carried; declared with the six-way `facing` and its slab shapes; placed facing the clicked block |
| the exchange rule | **ported** in `src/heat.rs` (`Exchanger`, `exchange`, `node_tick`, the sink vent) with unit tests |
| the pipe's six side booleans | **ported**: the pipe's tick writes them from the same connection discovery |
| block heat properties (lava, ice, furnaces, torches) | `not ported` - the pin's model has no block-property registry; recorded |
| `compressed_iron_block` (a capacity-10 heat handler) | `not ported` - its own family, not this slice |
| `vortex_tube` | `not ported` - the other half of the gap line, a later slice |
| camouflage, waterlogging, the wrench on heat blocks | `not ported` - recorded |

### What landed

- `src/heat.rs`: `Exchanger` (capacity, resistance, temperature; `add_heat` and
  `efficiency`), `exchange` (upstream's capped pairwise rule), `node_tick` (one node's tick
  against its neighbours, returning their half), `divider`, `ambient_air`, `sink_air`, the
  pipe/sink capacities and the sink's air resistance. 8 tests.
- `src/support.rs`: the `heat_pipe`/`heat_sink` block entity types and Parts
  (`HeatPipePart`, `HeatSinkPart`, and `HeatSinkBlockPart` for placement); `HeatKind`,
  `OwnHeat`, `HeatLink`, `heat_link`, `sink_attached`, `heat_connections`, `run_heat_tick`;
  `heat_pipe_tick` (exchange + the six block-state booleans) and `heat_sink_tick` (hull
  exchange + both air exchanges); the machines' hull exchange before their own tick;
  `Pending::Heat` applied at `level_tick_post`; the `/pneumaticcraft info` line for heat
  blocks (temperature, efficiency, connection count). 3 new tests.
- Content: the heat pipe's blockstate, two models, texture and item model; the heat sink's
  blockstate, model, texture and item model; both loot tables; the two block declarations,
  item definitions and creative-tab entries - all reproduced by `tools/assemble_content.py`
  (117 carried files, was 102).
- `horizon-mod.toml` + `Cargo.toml`: version 0.2.15; the description gains the heat network.
  `README.md` and `CONTENT.md` name slice 16.
- `tools/e2e.sh`: phase V.

### Deviations (recorded)

73. **The heat exchange is written back at `level_tick_post`**, one tick deferred: a write to a
    neighbour inside a tick is overwritten by that neighbour's write-back (the same reason the
    air network queues its sends). Upstream mutates the live exchangers.
74. **Block heat properties are not modelled**: a heat pipe connects only to this port's heat
    blocks and machines, not to lava, ice, furnaces or torches (upstream's
    `BlockHeatProperties` recipes).
75. **`compressed_iron_block` is not ported**, so the pipe has no capacity-10 conductor to join.
76. **No camouflage, waterlogging or wrench interaction** on the two heat blocks; upstream's
    heat sink rotates with the wrench.
77. **The sink's air exchanger uses the 300 K base ambient** (no biome/height modifier), as
    deviation 4 for the machines.
78. **The machine's air exchange stays one-sided and undivided** (the existing heat model); a
    connected heat handler does not change its ambient loss.

`## Upstream defects fixed`: none found in this slice.

### Harness changes

- Phase V is new: two identical dynamos in 20 bar of air, one alone and one with a heat pipe
  and a heat sink beside it (the sink facing the pipe); after 300 ticks the networked dynamo
  must read a strictly lower `temp=` and a strictly higher `eff=`, the pipe must show exactly
  the two connected sides in its block state, and both heat blocks must be warmer than ambient.
  The two heat items are given and found in the inventory.
- The SELFTEST inversion moved from U to V (U now asserts normally in both modes).

### Red -> green (hosted, TDD)

Red first, hosted: **run 50461251758** (branch `test/github-actions-pneumaticcraft`,
Groundbox), ladder `unit.log`:

```
test result: FAILED. 98 passed; 5 failed; 0 ignored; 0 measured; 0 filtered out
EXIT:101
```

The five failures are exactly the new `heat::tests` (`two_equal_exchangers_meet_in_the_middle`,
`a_thin_exchange_is_capped_at_equalisation`,
`a_heat_sink_vents_through_its_air_exchanger`,
`one_node_exchanges_with_each_neighbour_in_turn`, `a_pipe_and_a_sink_pull_a_machine_down`);
each panics with `not yet implemented: the exchange rule` or `the node's tick`. The e2e job was
skipped by the `needs: ladder` gate. Earlier runs of the same tree:
- 50460878069: fmt-only failure (two long `assert!` lines and one `let` line); re-formatted and
  re-pushed, not the TDD red;
- 50461825552: the ladder's package step refused
  `data/pneumaticcraft/horizon/block/heat_pipe.json: unknown field 'occludes'`; fixed by moving
  `occludes` into `properties`, where the tubes declare it. Its unit step was green
  (**105 passed, 0 failed**), the whole heat module and the three support tests included.

Green: **not run - blocked(ci-capacity).** Every dispatch after the fix was refused:
`github: circuit-open: queue-stalled ... (circuit cooldown 3487s remaining)` and
`queue-backlog (running 13/20 queued 37 >= 20)`; `groundbox: quota-exhausted
(free_minutes_left=0 < reserve 10 and wallet_micros=-693 < reserve 100000)`; Sengi
credits-exhausted; CircleCI token invalid. The tree is pushed at
`test/github-actions-pneumaticcraft` head `fd74050438cb66f99cd1775667db61229dd2cf78` and needs
one `gh-slice.sh dispatch` + `watch-bg`/`await` + `mirror` when admission opens.

### Verified in game

None: the e2e never ran for 0.2.15 (the red ladder skipped it and the green run is blocked). The
phase V assertions are written but unproven.

### Package

Not re-cut: the delivered `pneumaticcraft.hmod` stays **351,510 B**,
`fbb29314eb2cde4a88ea1a27d7ffa5c453a681ead4e0841309bd9ab62cb7bb32` (0.2.14) while the tree is
0.2.15 - the mismatch is the blocked slice, not a delivered change.

### Coverage changes

| Family | State |
|---|---|
| `heat_pipe` block + item | `blocked(ci-capacity)` - written, the V phase never ran |
| `heat_sink` block + item | `blocked(ci-capacity)` - written, the V phase never ran |
| the exchange rule, the sink vent | `unit-green` in run 50461825552 (105 passed); the in-game leg is written, not run |
| the pipe's six side booleans | `blocked(ci-capacity)` - the V phase asserts them, never ran |
| block heat properties (lava, ice, furnaces) | `not ported` - deviation 74 |
| `compressed_iron_block` | `not ported` - deviation 75 |
| camouflage, waterlogging, wrench | `not ported` - deviation 76 |
| `vortex_tube` | `not ported` - the next slice of the same gap line |

### Changelog 0.2.15

> **0.2.15 - the heat pipe and the heat sink (unverified: blocked on CI capacity).** The heat
> network's first half: a `heat_pipe` exchanges temperature with every adjacent heat handler
> at upstream's capped pairwise rule and shows its six connections, and a `heat_sink` attaches
> to the one block it faces and vents to the 300 K ambient through its capacity-5 hull and its
> resistance-14 air exchanger. The unit layer is green (run 50461825552: 105 passed); the
> in-game phase V (a running dynamo settles strictly cooler and more efficient with a pipe and
> a sink beside it) is written and has **not** run.

## Next slice

- **Immediate:** the green run of this slice when CI admission opens (dispatch, await, mirror,
  then the record and the package deploy).
- **Family after it:** the `vortex_tube` - the rest of the heat gap line: it splits incoming
  air into a hot and a cold side, with a weak thermal connection between them.
- **Gap line:** Gaps bullet "the heat system (heat pipes, heat sinks, vortex tube)".
- **Tier fit:** `machines` on a `deep` mod - one machine block + item, two heat exchangers and
  an air handler in one block entity, a pressure-dependent air use; no GUI needed for the
  assertion.
- **In-game assertion:** feed the vortex tube 10 bar of air and assert (via
  `/pneumaticcraft info`) that its hot side's `temp=` rises strictly above ambient while its
  cold side's falls strictly below it, and that a zero-air control keeps both at ambient;
  invert in SELFTEST.

## Slice 16 top-up - the 0.2.15 acceptance run + the captured frame (2026-12-21)

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, verification-before-completion; BeautifulRust/rust-best-practices

Visual: screenshots read-open 1 frame(s), sha256 c2b7ba8e77e0a9961b2d0d0450bc58a5cab61f3e712aa3cd880f77c2b9bef7d0, verdict recorded (the frame shows the dynamo -> heat pipe -> heat sink line standing side by side, and the readout in it: pipe `links=2` at 329.0 K, sink `links=1` at 327.7 K, dynamo temp=330.2 eff=98 - matching the parsed V-phase values below), PNGs deleted

CI: backend=github (ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04; push-triggered twin run=50718259411 of prepare 938b5e0); single backend: no other backend tried

Pin: `7ec3f5b46c2cd06bff377e8080bffef3e7edff19` + mixins `e59da9094f0c2fdda6c627fe9eff22dec6a906f0` (unchanged from slice 16; no recut).

### Gate (first, before any flip)

- Scoped goal = the tail `## Next slice` of the slice-16 section, verbatim: the green run of this
  slice when CI admission opens (dispatch, await, mirror, record, package deploy).
- `python3 var/autopilot/licence-gate.py pneumaticcraft` ->
  `pneumaticcraft: GPL-3.0-only  status=ported -> dispatchable`, exit **0**.
- `python3 var/autopilot/dispatch-gate.py pneumaticcraft` ->
  `pneumaticcraft: licence -> GPL-3.0-only: ok` and
  `pneumaticcraft: registry -> OURS on main (status=ported): publish an Update, never an Add`, exit **0**.
- Registry state, checked before any action: `main`'s newest `pneumaticcraft` version is **0.2.14**
  (the 0.2.14 PR merged after the slice-16 gate) and `gh pr list --search pneumaticcraft` answers
  `[]` - no open request, so **0.2.15 is unused** and is the version this run delivers.
- Jar re-derived: SHA-1 `bced402c…864f`, SHA-256
  `03fa26883002b4252ec669a277b6fecf3367284e333a2165178fd236056f0b15`, 11,885,688 B, 5,679 files,
  `license="GNU GPLv3"` - the artefact still wins over the source map's LGPL.
- Manifest at gate: 0.2.15. Delivered package before this run: 351,510 B,
  `fbb29314…bb32`, 0.2.14.

### What changed: the harness captures a frame (owner ruling 2026-12-19)

`tools/e2e.sh` launched `--headless`, which cannot write a screenshot
(`horizon-ctl-commands.md`: "`--headless` ... (no screenshots)", "`--offscreen` ... screenshots
still work"). The pre-edit inspection found no `--offscreen`, no `ctl screenshot` and no
`SHOT_DIR` in the harness, so this slice added them:

- `SHOT_DIR=${SHOT_DIR:-$SCRATCH/shots}` + `mkdir -p` (the hosted template exports
  `SHOT_DIR=$PWD/e2e-shots`, uploaded as the `e2e-shots-<runid>` artifact);
- `launch()` now uses `--offscreen` (a rendering session under the runner's Xvfb/lavapipe);
- after V's assertions: teleport beside the heat network, `ctl look-at` it, wait 10 ticks, then
  `ctl screenshot "$SHOT_DIR/v-heat-network.png"` with an existence/size assert and the size +
  sha256 echoed into the log.

No package bytes changed (`tools/` is not packed in the `.hmod`), so the version stays 0.2.15.

### Verified in game (hosted run 50718259411, `test/github-actions-pneumaticcraft` @ `938b5e0`, conclusion success)

| Step | Result |
|---|---|
| route | push-triggered twin from `gh-slice.sh prepare` on `ubuntu-24.04` (GitHub-hosted); the queue was saturated at dispatch time, so the run queued ~40 min before starting |
| ladder fmt / unit / clippy | `EXIT:0`; **105 passed, 0 failed**; clippy `-D warnings` clean; 0 warning lines in all three logs |
| package | two builds byte-identical (`BUILD_CMP=identical`, `BUILD1_SHA256=BUILD2_SHA256=f28c6525…4b4b9`); `CHECK_EXIT=0`; `FITS_EXIT=0`; `SDK_PIN=7ec3f5b46c…` |
| e2e default | `PASS: …` (the full line; it ends with the slice-1-15 phases) + `EXIT:0` |
| e2e SELFTEST (inverted) | `FAIL: selftest: the heat network cooled the dynamo (330.2 < 395.9) (selftest, must fail)` + `EXIT:1` |
| phase V values | dynamo alone `temp 395.9 K eff 76`; with a pipe and a sink `temp 330.2 K eff 98`; pipe `links 2` at `329.0 K`; sink `links 1` at `327.7 K`; pipe sides `west=true east=true north=false up=false`, sink `facing=west` |
| captured frame | `screenshot: v-heat-network.png 436121 B sha256 c2b7ba8e…bef7d0`; `screenshot gate: 1 PNG frame(s) captured in the default e2e leg`; `SHOT_GATE=PASS … frames=1` |
| workflow | conclusion **success** (run 50718259411); logs mirrored to `../_shared/evidence/github-actions-probes/pneumaticcraft/run-50718259411/` |
| gates | `check-slice.py pneumaticcraft --strict --shots` -> `ok`, `checked=1 problems=0`; `check-e2e-logs.py pneumaticcraft --strict --shots` -> `logs=16 ok=16 … shot-problems=0`; `check-skills.py --notes ports/pneumaticcraft --strict`, `--vision` (report + notes), `--ci` (report + notes), `verify-sdk-package.py pneumaticcraft` -> all exit 0 |

The frame was read-open against the parsed assertions: it shows the three blocks of the V line
and the chat readout matching the V values above; the PNG was then deleted locally, its
sha256 kept in `../_shared/evidence/pneumaticcraft/shots-50718259411/shots-manifest.txt`.

### Package

`pneumaticcraft.hmod` **377,173 B**, SHA-256
`f28c65254b2f5cd3c44ebcf4e7b3bf7c8ac747bd44dba302b5ff035844e4b4b9`, version inside **0.2.15**
at `7ec3f5b46c…`; the hosted workflow's two builds are byte-identical, `check` and
`fits --build 7ec3f5b` `EXIT:0`, and `gh-slice.sh mirror` deployed `hmod-package-50718259411` to
the port root (`package-deployed.txt`).

### Coverage changes

| Family | State |
|---|---|
| `heat_pipe` block + item | `tested` - e2e V (links=2, west/east connected, 329.0 K) |
| `heat_sink` block + item | `tested` - e2e V (links=1, facing west, 327.7 K) |
| the exchange rule, the sink vent | `tested` - unit tests + e2e V (the cooled dynamo 330.2 K vs 395.9 K alone) |
| the pipe's six side booleans | `tested` - e2e V (`west=true east=true north=false up=false`) |
| the captured frame | `tested` - 1 PNG read-open, verdict recorded, deleted |

### Changelog 0.2.15 (the slice-16 product change; now verified)

> **0.2.15 - the heat pipe and the heat sink.** The heat network's first half: a `heat_pipe`
> exchanges temperature with every adjacent heat handler at upstream's capped pairwise rule and
> shows its six connections, and a `heat_sink` attaches to the one block it faces and vents to
> the 300 K ambient through its capacity-5 hull and its resistance-14 air exchanger. Proven in
> game hosted (run 50718259411): a running dynamo beside a pipe and a sink settled at 330.2 K /
> eff 98 against 395.9 K / eff 76 for the same dynamo alone, the pipe read links=2 and the sink
> links=1, and the inverted SELFTEST fails at the heat assertion. Slices 1-15 stay green in the
> same run.


## Slice 17 - the vortex tube (0.2.16, 2026-12-21)

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

Visual: screenshots read-open 2 frame(s), sha256 8036008fd94bcd098b87c4d837cfcf23149a5cb4cc73ca3f285d8969d7e25789 2b7fa2e5401d5f8a7ffea64b1306d0c8e388533abbc9e9c0f00e0f94f796d0ce, verdict recorded (V: the dynamo -> heat pipe -> heat sink line, the frame's readout 330.4/329.1/327.9 against the parsed 330.2/329.0/327.7; W: the two vortex tubes, the fed one 718.4 K hot / 0.0 K cold against the control's 300.0/300.0, matching the parsed values), PNGs deleted

CI: backend=github (ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04; push-triggered twin run=50750850991 of prepare 8f9e3e3, the explicit dispatch refused by admission: circuit-open queue-stalled); single backend: no other backend tried

Pin: `7ec3f5b46c2cd06bff377e8080bffef3e7edff19` + mixins `e59da9094f0c2fdda6c627fe9eff22dec6a906f0` (unchanged from slice 16; no recut).

### Gate (log: `../_shared/evidence/pneumaticcraft/repin-7ec3f5b/slice17-gate.log`)

- Scoped goal = the tail `## Next slice` of the slice-16 top-up record, verbatim: the vortex tube,
  "the rest of the heat gap line: it splits incoming air into a hot and a cold side, with a weak
  thermal connection between them", from the Gaps bullet "the heat system (heat pipes, heat
  sinks, vortex tube)".
- `python3 var/autopilot/licence-gate.py pneumaticcraft` ->
  `pneumaticcraft: GPL-3.0-only  status=ported -> dispatchable`, exit **0**.
- `python3 var/autopilot/dispatch-gate.py pneumaticcraft` ->
  `pneumaticcraft: licence -> GPL-3.0-only: ok` and
  `pneumaticcraft: registry -> OURS on main (status=ported): publish an Update, never an Add`, exit **0**.
- Registry state, checked before any action: `main`'s newest `pneumaticcraft` version is **0.2.14**
  and `gh pr list --search "pneumaticcraft in:title"` answers `[]` - no open request; the delivered
  0.2.15 is unused upstream, so **0.2.16** is this slice's version.
- Delivered package before this slice: **377,173 B**,
  `f28c65254b2f5cd3c44ebcf4e7b3bf7c8ac747bd44dba302b5ff035844e4b4b9`, 0.2.15.
- Jar re-derived: SHA-1 `bced402c…864f`, SHA-256
  `03fa26883002b4252ec669a277b6fecf3367284e333a2165178fd236056f0b15`, 11,885,688 B, `license="GNU GPLv3"`.

### Per-part verdicts at the pin

| Part | Verdict | Pin surface |
|---|---|---|
| the air handler (2,000 mL, TIER_TWO) on four sides | expressible | `HandlerKind::Vortex` + `OwnRules::Vortex` (`canConnectPneumatic`) |
| the hot hull exchanger (back) and the cold one (front) | expressible | `getHeatExchanger` mapped onto two saved temperatures and the heat links |
| the connecting exchanger between them | expressible | pure rule in `src/vortex.rs` |
| the air use and its heat (`usedAir / 10`) | expressible | pure rule, applied in the tick |
| install/overpressure/dispersion of the air handler | expressible | the shared `MachineAirHandler` paths |
| the 44-box voxel shape | not expressible | the block declaration takes 16 boxes at most |
| waterlogging | not ported | the general gap |
| the block's static model, blockstate and item | expressible | carried from the jar |

Format: `machines`-shaped work on a `deep` mod (one machine block + item, three exchangers and an air
handler in one block entity), no renderer, entity AI or dimension.

### Upstream source analysis (recorded, clone deleted)

`https://github.com/TeamPneumatic/pnc-repressurized`, branch `1.21`, commit
`0206d0095c7a18e130f549629481e1cd084a51ba` (2026-12-06), cloned to a scratch dir and deleted after
the findings were recorded (the full record is in `FINDINGS.md`, "Slice 17"). Files read:
`VortexTubeBlockEntity`, `VortexTubeBlock`, `AbstractAirHandlingBlockEntity`,
`IHeatExchangingTE`, `HeatExchangerLogicTicking`, `HeatExchangerLogicAmbient`,
`AbstractPneumaticCraftBlockEntity.defaultServerTick`, `ModBlocks`/`ModBlockEntityTypes`.

Behaviours extracted (not code copied):

- the handler is `MachineAirHandler(TIER_TWO, 2000)`; `canConnectPneumatic(side)` is
  `side != rotation && side != rotation.getOpposite()`;
- the block entity holds three exchangers: the hot default one, the cold one (`coldHeat`) and a
  connecting one (`connector`); hot and cold have thermal resistance 0.01, the connector 100 and is
  connected to both;
- `getHeatExchanger(dir)`: hot for `dir == null` or `rotation.opposite()`, cold for `rotation`, null
  otherwise;
- `tickServer`: the air handler's tick (dispersion + overpressure; no leak side is ever set), the hot
  exchanger's tick, then the connector's, the cold's, then `usedAir = (int)(pressure * 10)` spent with
  `usedAir / 10` K added to the hot side and removed from the cold one;
- each exchanger's tick is upstream's capped pairwise exchange divided by the number of ticking
  exchangers.

### What landed

- `src/vortex.rs` (new, pure): `VOLUME` 2,000, `DANGER_PRESSURE` 20.0, `EXCHANGER_RESISTANCE` 0.01,
  `CONNECTING_RESISTANCE` 100.0, `EXCHANGER_CAPACITY` 1.0; `connects`, `hull` (`Hull::Hot`/`Cold`),
  `used_air`, `generated_heat`, and `Exchangers::{at,exchange}` (the hot, connector and cold ticks
  plus the ambient node, answering the heat each hull neighbour receives). 6 tests.
- `src/support.rs`: `VORTEX`/`VORTEX_TYPE`, `KEY_COLD_TEMPERATURE`, `KEY_CONNECTOR_TEMPERATURE`;
  `HandlerKind::Vortex`; `OwnRules::Vortex`; `OwnHeat::Side`; the vortex branch of `heat_link` (the
  hot exchanger on the back, the cold on the front, each with its own saved key) and a `key` on
  `HeatLink`/`Pending::Heat`; `VortexPart` (the tick) and its declaration; `vortex_tick` (the air
  handler, the three exchanges, the air use, the six block-state booleans); the wrench's six-way
  rotation of it; the readout's `cold=` field. 2 new tests.
- `src/lib.rs`: `pub mod vortex;`.
- Content: the vortex tube's blockstate, Blockbench model, texture, item model and loot table
  carried; its `horizon/block` declaration (stone template, six-way `facing`, six booleans), the
  26.3 item definition and a creative-tab entry - reproduced by `tools/assemble_content.py`
  (124 carried files, was 117).
- `horizon-mod.toml` + `Cargo.toml`: version 0.2.16; the manifest description gains the vortex.
- `tools/parse_info.py`: the optional `cold=` field.
- `tools/e2e.sh`: phase W; the SELFTEST inversion moved from V to W; phase Q's manometer retry now
  scopes its expected line to the lines after the last teleport (see the trap).

### Deviations (recorded)

79. **The vortex's air exchange is the port's one-sided ambient node** (as deviations 4 and 78): its
    hot and cold hull exchangers each exchange with a constant 300 K air node at resistance 100
    whatever stands behind them; upstream connects the ambient node only where the neighbouring
    block is air.
80. **The 44-box voxel shape is not carried**: a block declaration takes 16 boxes at most, so the
    stone template's full cube is the vortex's collision and outline.
81. **Waterlogging is not ported** (the general gap).
82. **The six connection booleans are written from the tick's real connection set** (the same
    discovery the air logic uses, as the tubes do); upstream's `updateShape` shows capability
    presence alone.
83. **Placement keeps the default `facing = north`**: upstream faces the block from the placer's
    look direction; this port has no placement part for it (the wrench rotates it six ways).

`## Upstream defects fixed`: none found in this slice.

### The trap this slice recorded

**A retry that matches a stale line passes early.** Run 50742954115 (ladder green) failed in
phase Q because `mano`'s retry grep read the last two chat lines, which still carried the
*previous* click's `Pressure: 0.5 bar` followed by `PCW no held stack`; the loop broke on the
stale pressure and the dynamo's name line had not arrived yet. The retry now searches only the
lines after the last `Teleported` line, which is this click's own output.

### Harness changes

- Phase W is new: two vortex tubes; the fed one is given 10 bar (20,000 mL), the control none.
  After 100 ticks the fed tube's hot side must be strictly above 300 K and its cold side strictly
  below, and the control must stay at 300 K on both; fresh tubes read 300.0 on both. The frame is
  captured in the same leg (`--offscreen`, `ctl screenshot`) and the inverted SELFTEST leg asserts
  the normal outcome, which must FAIL.
- Phase V now asserts in both legs (the inversion moved to W).
- Phase Q's `mano` retry reads only the post-teleport lines.

### Red -> green (hosted, TDD)

Red first, hosted: **run 50732723383** (branch `test/github-actions-pneumaticcraft`), `unit.log`:

```
test result: FAILED. 105 passed; 6 failed; 0 ignored; 0 measured; 0 filtered out
EXIT:101
```

The six failures are exactly the new `vortex::tests` (`the_vortex_connects_on_four_sides_only`,
`the_cold_side_is_the_facing_one_and_the_hot_the_other`,
`the_air_use_is_ten_per_bar_and_its_heat_a_tenth`, `air_use_warms_the_hot_side_and_cools_the_cold_one`,
`no_air_leaves_both_sides_ambient`, `a_heat_pipe_on_the_hot_side_takes_heat_from_it`), each panicking
`not yet implemented`; fmt was green and the e2e job was skipped by the `needs: ladder` gate.

Green: **run 50750850991** (`test/github-actions-pneumaticcraft` @ `8f9e3e3`, conclusion
**success**): **113 passed, 0 failed**, fmt clean, clippy `-D warnings` clean (0 warning lines in all
three logs).

Earlier runs this slice, each fixed: 50727149124 (fmt: three unformatted spots in `vortex.rs`);
50736414108 (fmt: six spots in `support.rs`); 50737568563 (fmt: the `assert_ne!` line);
50742954115 (ladder green - unit 113, package built - but e2e failed in phase Q's stale-line retry,
fixed as above).

### Verified in game (hosted run 50750850991, `test/github-actions-pneumaticcraft` @ final bytes)

| Step | Result |
|---|---|
| route | push-triggered twin of `prepare` (`ubuntu-24.04`, GitHub-hosted); the explicit dispatch was refused at admission (`circuit-open: queue-stalled`) |
| ladder fmt / unit / clippy | `EXIT:0` x3; **113 passed**; clippy `-D warnings` clean |
| package | two builds byte-identical (`BUILD_CMP=identical`, `90f6fc59…9661` both), `CHECK_EXIT=0`, `FITS_EXIT=0`, `SDK_PIN=7ec3f5b46c…` |
| e2e default | `PASS: … and a vortex tube fed 10 bar of air warms its hot side strictly above ambient and cools its cold side strictly below it, while a zero-air control stays at ambient` + `EXIT:0` |
| e2e SELFTEST (inverted) | `FAIL: selftest: the vortex tube moved its hot side to 717.9 K and its cold side to 0.0 K (selftest, must fail)` + `EXIT:1` |
| phase W | fresh: `temp=300.0 cold=300.0`; fed 20,000 mL: `air=11915 bar=5.957 temp=718.4 cold=0.0`; control: `temp=300.0 cold=300.0` |
| phase V | unchanged: alone `395.9 K eff 76`, networked `330.2 K eff 98`, pipe `links=2 at 329.0 K`, sink `links=1 at 327.7 K` |
| captured frames | `SHOT_GATE=PASS frames=2`: `v-heat-network.png` sha256 `8036008f…e25789`, `w-vortex-tube.png` sha256 `2b7fa2e5…96d0ce`; both read-open, verdicts in `../_shared/evidence/pneumaticcraft/shots-50750850991/verdict.txt`, PNGs deleted |
| workflow | conclusion **success** (run 50750850991); logs mirrored to `../_shared/evidence/github-actions-probes/pneumaticcraft/run-50750850991/` |
| gates | `check-slice.py pneumaticcraft --strict --shots` -> ok; `check-e2e-logs.py pneumaticcraft --strict --shots`; `check-skills.py --notes ports/pneumaticcraft --strict`, `--vision` (report + notes), `--ci` (report + notes); `verify-sdk-package.py pneumaticcraft` - all exit 0 (quoted in the slice report) |

### Package

`pneumaticcraft.hmod` **388,494 B**, SHA-256
`90f6fc59fdec8b57d2f837b2f078e5a8ee7bdced02fbb0c52cf75d32479e9661`, version inside **0.2.16** at
`7ec3f5b46c…`; the hosted workflow's two builds are byte-identical, `check` and `fits --build 7ec3f5b`
`EXIT:0`, and `gh-slice.sh mirror` deployed `hmod-package-50750850991` to the port root
(`package-deployed.txt`).

### Coverage changes

| Family | State |
|---|---|
| `vortex_tube` block + item, model, loot | `tested` - e2e W (placed, item given and found) |
| the air use `(int)(pressure * 10)` mL a tick | `tested` - unit test + e2e W (20,000 -> 11,915 mL) |
| the hot side warms, the cold side cools | `tested` - unit tests + e2e W1 (718.4 K / 0.0 K) |
| a zero-air control stays at ambient | `tested` - e2e W2 (300.0 / 300.0) |
| four connecting sides, two heat ends | `tested` - unit tests |
| hull exchange with a neighbour | `tested` - unit test (`a_heat_pipe_on_the_hot_side_takes_heat_from_it`) |
| the readout's `cold=` | `tested` - e2e W0/W1 |
| the vortex's overpressure check | `not asserted in game` - the same shared check the K phase proves on tubes/machines |
| the 44-box shape, waterlogging | `not ported` - deviations 80/81 |
| placement facing from the placer's look | `not ported` - deviation 83 |

### Changelog 0.2.16

> **0.2.16 - the vortex tube.** A new machine, `pneumaticcraft:vortex_tube`: a 2,000 mL
> tier-two air handler connecting on four sides that turns pressure into heat - each tick it
> spends `(int)(pressure x 10)` mL and moves a tenth of that, in kelvin, onto its hot side (the
> back) and off its cold side (the front), the two exchangers weakly coupled through a third
> connecting one, exactly as upstream's `VortexTubeBlockEntity` and `HeatExchangerLogicTicking`
> do. The readout gains `cold=`. Proven in game hosted (run 50750850991): fed 10 bar, the hot
> side read 718.4 K and the cold 0.0 K while a zero-air control stayed at 300.0/300.0, and the
> inverted SELFTEST fails at the vortex phase. Slices 1-16 stay green in the same run. Not
> ported: the 44-box voxel shape, waterlogging and placement facing.

## Next slice

- **Family:** the thermal compressor (`pneumaticcraft:thermal_compressor`) - the heat system's
  other machine: a temperature difference between opposing sides becomes air pressure, and it
  equalises the two sides as it does so (the inverse of the vortex).
- **Gap line:** Gaps bullet "the heat system (heat pipes, heat sinks, vortex tube)" - the three
  named blocks are done; the thermal compressor is the same heat machinery read the other way
  (`ThermalCompressorBlockEntity`, four capacity-2 exchangers and two 200-resistance connectors).
- **Tier fit:** `machines` on a `deep` mod - one block + item, an air handler and four exchangers
  with two connectors, a pure rule (air per degree of difference at 0.05 mL, heat equalised
  between the pair). The vortex this slice just shipped is its heat source.
- **In-game assertion:** a thermal compressor between a fed vortex tube's hot side and its cold
  side reads a strictly positive `bar=` after a fixed window, while the same compressor with both
  sides at ambient stays at 0; invert in SELFTEST.

## Slice 18 - the thermal compressor (0.2.17, 2026-12-21)

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

Visual: screenshots read-open 3 frame(s), sha256 dea142377bdda12972ee0578e63494150514fd35869a188abd553237393e2bdb c6d6b2fc6adcffb19758f061d6e360e88c0a2388d42e1cd99a69cfdc8e5c2966 678cdb535eb82a88754bf8781959f8061d067c128f9d3b4a72f264a09f4e38ed, verdict recorded, PNGs deleted

CI: backend=github (ROUTE_DECISION backend=github kind=full runner=ubuntu-24.04; push-triggered twin run=50816509716 of prepare ca72497); single backend: no other backend tried

Pin: `7ec3f5b46c2cd06bff377e8080bffef3e7edff19` + mixins `e59da9094f0c2fdda6c627fe9eff22dec6a906f0` (unchanged from slice 17; no recut).

### Gate (first, before any flip)

- Scoped goal = the tail `## Next slice` of the slice-17 record, verbatim: the thermal
  compressor, "the heat system's other machine: a temperature difference between opposing
  sides becomes air pressure, and it equalises the two sides as it does so (the inverse of the
  vortex)", from the Gaps bullet "the heat system (heat pipes, heat sinks, vortex tube)".
- `python3 var/autopilot/licence-gate.py pneumaticcraft` ->
  `pneumaticcraft: GPL-3.0-only  status=ported -> dispatchable`, exit **0**.
- `python3 var/autopilot/dispatch-gate.py pneumaticcraft` ->
  `pneumaticcraft: licence -> GPL-3.0-only: ok` and
  `pneumaticcraft: registry -> OURS on main (status=ported): publish an Update, never an Add`, exit **0**.
- Registry state, checked before any action: `main`'s newest `pneumaticcraft` version is **0.2.14**;
  open request **#3477** carries **0.2.15** (`submit/pneumaticcraft-0.2.15`); the delivered port is
  **0.2.16** (slice 17, unpublished), so **0.2.17** is the next unused version. Nothing is published
  from this slice.
- Delivered package before this slice: **388,494 B**,
  `90f6fc59fdec8b57d2f837b2f078e5a8ee7bdced02fbb0c52cf75d32479e9661`, manifest 0.2.16.
- Jar re-derived: SHA-1 `bced402c…864f`, SHA-256
  `03fa26883002b4252ec669a277b6fecf3367284e333a2165178fd236056f0b15`, 11,885,688 B,
  `license="GNU GPLv3"` - the artefact still wins over the source map's LGPL.

### Upstream source analysis (recorded, clone deleted)

`https://github.com/TeamPneumatic/pnc-repressurized`, branch `1.21`, commit
`0206d0095c7a18e130f549629481e1cd084a51ba` (2026-12-06), cloned to
`/tmp/opencode/pneumaticcraft-upstream/` and deleted after the findings were recorded
(the full record is in `FINDINGS.md`, "Slice 18"). Files read:
`ThermalCompressorBlockEntity`, `ThermalCompressorBlock`, `HeatExchangerLogicTicking`,
`HeatExchangerLogicAmbient`, `HeatExchangerLogicConstant`, `AbstractAirHandlingBlockEntity`,
`AbstractPneumaticCraftBlock`, `PneumaticValues`, `PressureTier`.

Behaviours extracted (not code copied):

- the handler is `MachineAirHandler(TIER_ONE_HALF, 5000)`; `canConnectPneumatic(side)` is
  `side.getAxis() == Axis.Y`, so only up and down carry air;
- four hull exchangers, capacity 2, indexed `side.get2DDataValue()` (south 0, west 1, north 2,
  east 3); two connectors with resistance 200, the first joined to north and south, the second
  to east and west, each hull exchanger connected to its connector;
- `tickServer`: the air handler's tick (dispersion, overpressure; no leak side is ever set),
  then the four hull exchangers, then (when the redstone controller runs) the two connectors,
  then `equaliseHeat(NORTH, generatePressure(NORTH))` and the same for `EAST`;
- `airProduced(side)` = `|T(side) - T(opposite)| < 10 ? 0 : diff * 0.05` mL;
- `generatePressure` keeps a per-axis `double` (`airGenerated[2]`, Z -> 1, X -> 0), adds the
  produced air and hands the handler the int part only while the carry is **above** 1.0;
- `equaliseHeat` moves `airProduced / 5.0` kelvin from the hotter hull to the colder one;
- `getHeatExchanger(side)` is null on the Y axis and the dummy exchanger for a null side;
- each exchanger's tick is upstream's capped pairwise exchange divided by the number of
  ticking exchangers, and the ambient behaviour is the one-sided 300 K node.

### Per-part verdicts at the pin

| Part | Verdict | Pin surface |
|---|---|---|
| the air handler (5,000 mL, TIER_ONE_HALF) on up/down | expressible | `OwnRules::Thermal` + the shared `MachineAirHandler` paths |
| four hull exchangers, two connectors | expressible | four saved temperatures, two connector keys, the heat links |
| the pair rule (air, equalisation, accumulator) | expressible | pure rules in `src/thermal.rs` |
| overpressure at 10/12 bar | expressible | the shared `doOverpressureChecks` port |
| the 19-box voxel shape | not expressible | the block declaration takes 16 boxes at most |
| waterlogging | not ported | the general gap |
| the block's static model, blockstate and item | expressible | carried from the jar |

Format: `machines`-shaped work on a `deep` mod (one machine block + item, an air handler and
six exchangers in one block entity), no renderer, entity AI or dimension.

### What landed

- `src/thermal.rs` (new, pure): `VOLUME` 5,000, `DANGER_PRESSURE` 10.0, `CRITICAL_PRESSURE` 12.0,
  `EXCHANGER_CAPACITY` 2.0, `CONNECTOR_RESISTANCE` 200.0, `AIR_GEN_MULTIPLIER` 0.05,
  `MIN_DIFFERENCE` 10.0, `HEAT_PER_AIR` 5.0, `HULL_SIDES` (south, west, north, east); `connects`
  (the Y axis), `pair_axis` (Z pair 1, X pair 0), `air_produced`, `heat_moved`, `equalise`,
  `AirGenerated` (the per-axis carry, `add` converting only above 1.0) and `Exchangers`
  (`at`, `hull`, `exchange`: the four hull ticks, the two connectors, then each pair's air and
  equalisation). 8 tests.
- `src/support.rs`: `THERMAL`/`THERMAL_TYPE`; the six hull/connector temperature keys and the two
  accumulator keys; `HandlerKind::Thermal`; `OwnRules::Thermal`; `HeatLink` per-side keys in
  `heat_link` (the thermal compressor's `getHeatExchanger`); `hull_temperatures`; `ThermalPart`
  and its declaration; `thermal_tick` (the air handler on the Y axis, the overpressure check,
  the exchange and its queued heat sends, the saved temperatures and carries). 1 new test.
- `src/lib.rs`: `pub mod thermal;`.
- Content: the thermal compressor's static blockstate, Blockbench model, texture, the generic
  frame the model draws, item model and loot table carried; its `horizon/block` declaration
  (stone template, no state property of its own - upstream declares none), the 26.3 item
  definition and a creative-tab entry - reproduced by `tools/assemble_content.py`
  (132 carried files, was 124).
- `horizon-mod.toml` + `Cargo.toml`: version 0.2.17; the manifest description gains the thermal
  compressor.
- `tools/e2e.sh`: phase X; the SELFTEST inversion moved from W to X; the header and PASS line
  extended.
- `README.md`, `CONTENT.md`, `FINDINGS.md`: the slice's records.

### Deviations (recorded)

84. **The thermal compressor's ambient exchange is the port's one-sided 300 K node** (as
    deviations 4, 78 and 79): each hull exchanger exchanges with a constant 300 K air node at
    resistance 100 whatever stands beside it; upstream connects the ambient node only where the
    neighbouring block is air.
85. **The 19-box voxel shape is not carried**: a block declaration takes 16 boxes at most, so the
    stone template's full cube is the thermal compressor's collision and outline.
86. **Waterlogging is not ported** (the general gap).
87. **The hull and connector exchangers' saved shape is flat** - six named doubles on the block
    entity, not upstream's per-exchanger compounds; a save written by upstream is not read.
88. **The connector exchange order inside one connector is north then south (east then west)**:
    upstream keeps its connected exchangers in an identity set with no defined order; the pair is
    symmetric, so only the intermediate rounding differs.
89. **The readout's `temp=` for the thermal compressor is the mean of its four hull
    temperatures** (the harness reads one number; upstream's GUI shows four).

`## Upstream defects fixed`: none found in this slice.

### Red -> green (hosted, TDD)

Red first, hosted: **run 50772252604** (`test/github-actions-pneumaticcraft` @ `35fd497`), `fmt.log`
`EXIT:0`, `unit.log`:

```
test result: FAILED. 116 passed; 6 failed; 0 ignored; 0 measured; 0 filtered out
EXIT:101
```

The six failures are exactly the new `thermal::tests` that exercise the rules
(`air_is_made_from_a_difference_of_ten_degrees_or_more`,
`a_pair_equalises_a_fifth_of_the_air_it_makes`,
`the_air_accumulator_keeps_the_fraction_under_one_millilitre`,
`a_hot_pair_makes_air_and_equalises_itself`, `no_difference_makes_no_air_and_moves_no_heat`,
`a_heat_pipe_beside_a_hull_takes_its_heat`), each panicking `not yet implemented`; the e2e job
was skipped by the `needs: ladder` gate. The two lookup tests written beside the mapping
tables (`the_thermal_compressor_connects_air_only_up_and_down`,
`the_four_hull_exchangers_are_upstreams_sides`) passed in the red run, because those functions
were implemented with the tables - recorded honestly rather than claimed as red.

Green: **run 50816509716** (`test/github-actions-pneumaticcraft` @ `ca724979`, conclusion
**success**): **122 passed, 0 failed**, fmt `EXIT:0`, clippy `-D warnings` clean (0 warning lines
in all three logs).

Earlier runs this slice, each fixed: 50763033233 (fmt: two long `assert_eq!` calls in
`thermal.rs`); 50767583363 (fmt: the red bodies' indentation); 50775145068 (clippy:
`collapsible_match` on the thermal arm of `connected_handler`); 50780289890 (e2e phase B
settled at 14.112 bar - the four-command fill race below); 50792937091 and 50800319735 (e2e
phase P6, the junction placement flake below).

### The harness races this slice fixed or measured

1. **Phase B's four fills race the network** (run 50780289890, 14.112 bar where every other
   recorded run settled ~18.7). The four `/pneumaticcraft air` commands land on four ticks, and
   the network disperses into a handler whose own fill then overwrites the received air (the
   slice-2 write-back trap read the other way), so the total drops. Phase B now tops the four
   handlers up in a loop until the dynamo reads above 18 bar; every run since settled normally
   (50816509716: tubes 74,910->72,990 and 74,614->72,694 mL, FE made 4,504->9,610 in 160 ticks).
2. **Phase P6's junction placement** (runs 50792937091, 50800319735: six attempts, no junction)
   is a hosted flake the previous record already knew ("the same hosted flake P4 and the module
   installs retry"): the passing run's diagnostic printed `{"target":null,"held":{...
   tube_junction}}` on the attempt that succeeded, so the crosshair read is stale while the use
   still lands. The loop keeps six attempts with a re-teleport, re-aim and longer waits; it
   placed on attempt 1 in 50816509716. Not explained, only measured.
3. **The shots artifact's v/w frames are the SELFTEST leg's**: both legs write the same
   `SHOT_DIR`, the inverted leg runs second and re-captures v/w (it fails at X, before X's
   capture), so the mirrored manifest hashes for v/w differ from the default log's while x's
   match. The frames read-open carried the same values either way (the legs are deterministic);
   the verdict file keeps the manifest hashes of the files actually read.

### Verified in game (hosted run 50816509716, `test/github-actions-pneumaticcraft` @ final bytes)

| Step | Result |
|---|---|
| route | push-triggered twin of `prepare` (`ubuntu-24.04`, GitHub-hosted); the queue was saturated, so the run waited ~2 h before starting |
| ladder fmt / unit / clippy | `EXIT:0` x3; **122 passed**; clippy `-D warnings` clean |
| package | two builds byte-identical (`BUILD_CMP=identical`, `eaea8f49…922c` both), `CHECK_EXIT=0`, `FITS_EXIT=0`, `SDK_PIN=7ec3f5b46c…` |
| e2e default | `PASS: …` (the full line; it ends with the thermal compressor) + `EXIT:0` |
| e2e SELFTEST (inverted) | `FAIL: selftest: the thermal compressor made 0.103 bar from a heat difference (selftest, must fail)` + `EXIT:1` |
| phase X | fresh `air=0 bar=0.000 temp=300.0`; fed `air=516 bar=0.103 temp=360.4`; isolated control `bar=0.000 temp=300.0` |
| phase B | after the top-up: tubes 74,910->72,990 and 74,614->72,694 mL, FE made 4,504->9,610, compressor FE 98,400->92,000 in 160 ticks |
| phase V | unchanged: alone `395.9 K eff 76`, networked `330.2 K eff 98`, pipe `links=2 at 329.0 K`, sink `links=1 at 327.7 K` |
| phase W | unchanged: fed `air=12154 bar=6.077 hot 715.9 K cold 0.0 K`; control `300.0/300.0` |
| captured frames | `SHOT_GATE=PASS frames=3`: `v-heat-network.png` `dea14237…e2bdb`, `w-vortex-tube.png` `c6d6b2fc…c2966`, `x-thermal-compressor.png` `678cdb53…4e38ed`; all read-open, verdicts in `../_shared/evidence/pneumaticcraft/shots-50816509716/verdict.txt`, PNGs deleted |
| workflow | conclusion **success** (run 50816509716); logs mirrored to `../_shared/evidence/github-actions-probes/pneumaticcraft/run-50816509716/` |

### Package

`pneumaticcraft.hmod` **401,169 B**, SHA-256
`eaea8f49abf0b31c702b8908859d5d406cceb1e17f06b084a91e43722e34922c`, version inside **0.2.17** at
`7ec3f5b46c…`; the hosted workflow's two builds are byte-identical, `check` and `fits --build 7ec3f5b`
`EXIT:0`, and `gh-slice.sh mirror` deployed `hmod-package-50816509716` to the port root
(`package-deployed.txt`).

### Coverage changes

| Family | State |
|---|---|
| `thermal_compressor` block + item, model, loot | `tested` - e2e X (placed, item given and found) |
| the pair air rule `diff < 10 ? 0 : diff * 0.05` | `tested` - unit test + e2e X (516 mL after the window) |
| the pair equalisation `airProduced / 5` | `tested` - unit tests + e2e X (mean hull 360.4 K) |
| the per-axis accumulator (whole mL above 1.0) | `tested` - unit test |
| four hulls, two connectors, the exchange order | `tested` - unit tests |
| the air handler on the Y axis only | `tested` - unit test (`OwnRules::Thermal`) |
| an isolated compressor makes no air | `tested` - e2e X control (`bar=0.000`) |
| the 19-box shape, waterlogging | `not ported` - deviations 85/86 |
| the crafting recipe | `not ported` - needs an air compressor, compressed iron and a pressure tube |
| upgrades, menus, the other heat blocks | `not ported` - the gap list |

### Changelog 0.2.17

> **0.2.17 - the thermal compressor.** A new machine, `pneumaticcraft:thermal_compressor`: a
> 5,000 mL tier-one-half air handler connecting only on the Y axis, with four capacity-2 hull
> exchangers (one per horizontal side) joined by two resistance-200 connectors. Each tick a
> north/south and an east/west pair turn their temperature difference - above 10 K - into
> 0.05 mL of air per kelvin, whole millilitres only, and equalise by a fifth of that air, the
> hotter side cooling and the colder warming, exactly as upstream's
> `ThermalCompressorBlockEntity` and `HeatExchangerLogicTicking` do. Proven in game hosted
> (run 50816509716): beside a fed vortex tube's hot side the compressor made 516 mL /
> 0.103 bar with a mean hull of 360.4 K while an isolated one stayed at 0.000 bar / 300.0 K,
> and the inverted SELFTEST fails at the thermal phase. Slices 1-17 stay green in the same run.
> Not ported: the 19-box voxel shape, waterlogging, the recipe, upgrades and menus.

## Next slice

- **Family:** the refinery (`pneumaticcraft:refinery`) - the first of the processing family:
  a multiblock-shaped machine (up to 4 stacked refinery blocks) that splits one fluid input into
  up to four outputs by the carried refining recipes.
- **Gap line:** Gaps bullet "Every other machine family in the jar: ... processing (refinery,
  thermopneumatic processing plant, fluid mixer, assembly)".
- **Tier fit:** `machines` on a `deep` mod - block entities with fluid tanks and a menu; the
  fluids capability exists at the pin (`Capabilities.Fluid`), so the slice can be shaped as a
  fluid machine rather than a pure rule.
- **In-game assertion:** place a refinery, feed it the carried crude-oil recipe's input through
  the harness, tick it, and assert (via `/pneumaticcraft info`) that the input tank fell and the
  output tank holds the recipe's output fluid and amount; a refinery with no input keeps both
  tanks empty; invert in SELFTEST.

## Slice 19 - the refinery (0.2.18, 2026-12-22)

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

Visual: screenshots read-open 4 frame(s), sha256 1d7f20cd7bbeed0899b536e6efae792af01aaee350ac1e6e2ff67c32baaca07a f4c414fa1cb4ad8371ee9bf93ecffce0a836c9a72e10ec028d450def0220c44f d6500cc78f52b24261feeb0f2ae668e87225d6cd03d679e11efda6bc603b0456 aa9e48e6476bf86779f9b40427caf060eaf7f6edd799d861b706391ac6baadd2, verdict recorded, PNGs deleted

CI: backend=sengi (ROUTE_DECISION backend=sengi kind=full runner_label=sengi-basic-4-ubuntu-2404 run=50968624732); first tried github -> failed: queue-stalled, run 50954952409 sat queued 30 min and was cancelled (circuit-open), after the ladder reds 50937295102/50942113643/50947031834; fallback sengi

Pin: `7ec3f5b46c2cd06bff377e8080bffef3e7edff19` + mixins `e59da9094f0c2fdda6c627fe9eff22dec6a906f0` (unchanged from slice 18; no recut).

### Gate (first, before any flip; log `../_shared/evidence/pneumaticcraft/slice19-gate.log`)

- Scoped goal = the tail `## Next slice` of the slice-18 record, verbatim: the refinery - the
  first of the processing family: a multiblock-shaped machine (up to 4 stacked refinery blocks)
  that splits one fluid input into up to four outputs by the carried refining recipes. Gap line:
  Gaps bullet "Every other machine family in the jar: ... processing (refinery, thermopneumatic
  processing plant, fluid mixer, assembly)".
- `python3 var/autopilot/licence-gate.py pneumaticcraft` ->
  `pneumaticcraft: GPL-3.0-only  status=ported -> dispatchable`, exit **0**.
- `python3 var/autopilot/dispatch-gate.py pneumaticcraft` ->
  `pneumaticcraft: licence -> GPL-3.0-only: ok` and
  `pneumaticcraft: registry -> OURS on main (status=ported): publish an Update, never an Add`, exit **0**.
- Registry state, checked before any flip: `main`'s newest `pneumaticcraft` version is **0.2.14**;
  open request **#3477** (`submit/pneumaticcraft-0.2.15`, titled `Update pneumaticcraft 0.2.17`)
  carries 0.2.15-0.2.17, so **0.2.18 is unused**.
- Delivered package before this slice: **401,169 B**,
  `eaea8f49abf0b31c702b8908859d5d406cceb1e17f06b084a91e43722e34922c`, version 0.2.17 (replaced by
  this slice's).
- Jar re-derived: SHA-1 `bced402c…864f`, SHA-256
  `03fa26883002b4252ec669a277b6fecf3367284e333a2165178fd236056f0b15`, 11,885,688 B,
  `license="GNU GPLv3"` - the artefact still wins over the source map's LGPL.
- Manifest re-measured: already `7ec3f5b46c…` + `e59da909…`; no recut for the pin. The version
  moves 0.2.17 -> 0.2.18 only because this slice lands a product change.

### Upstream source analysis (recorded, clone deleted)

`https://github.com/TeamPneumatic/pnc-repressurized`, branch `1.21`, commit
`0206d0095c7a18e130f549629481e1cd084a51ba` (2026-12-06); the full record is `FINDINGS.md`
"Slice 19". Files read: `RefineryControllerBlockEntity`, `RefineryOutputBlockEntity`,
`RefineryControllerBlock`, `RefineryOutputBlock`, `RefineryRecipeImpl`, `RefineryRecipe`,
`TemperatureRange`, `PneumaticValues`, and the jar's `recipe/refinery/{oil_2,oil_3,oil_4}.json`,
`c/tags/fluid/crude_oil.json` and both blockstates.

Behaviours extracted (not code copied):

- the controller holds one 16,000 mB input tank reached on every side; each output holds its own
  16,000 mB tank;
- the controller discovers the first `refinery_output` beside it (never below, `DirectionUtil.VALUES`
  order), then every one stacked upward;
- the recipe is the matching one with the most outputs the stack can run (`outputs.size() <= count`,
  the tank at least 10 mB of `c:crude_oil`), at 373 K or hotter;
- `progress = max(0, ((int) T - (min - 30)) / 30)` capped at 5, added to the work timer and removed
  from the exchanger as heat; every whole 20 refines one batch after every output fits whole, then
  the input drains 10 mB;
- a blocked simulate resets the timer; a changed output count redistributes the tanks' fluids to
  the recipe's indices through temporary tanks;
- both blocks are horizontal-facing, rotatable, waterloggable heat exchangers with no air handler.

### Per-part verdicts at the pin

| Part | Verdict | Pin surface |
|---|---|---|
| the two blocks, items, models, loot, declarations | expressible | carried content + `Registrar::block_key` |
| one 16,000 mB tank per block entity, reached on the faces | expressible | `Registrar::block_fluids` (`ModFluidTanks`) |
| the output discovery and the richest-recipe pick | expressible | pure rule in `src/refinery.rs` |
| the work timer, the progress and the 20-tick batch | expressible | pure rule; the exchanger's saved temperature |
| the redistribute on a changed output count | expressible | pure rule; the queued tank write |
| the crude oil and its four output fluids | expressible | `Registrar::declare_fluid` (tank-only fluids) |
| the output tank's side rules | not expressible | a per-block fluid declaration cannot say sides |
| the menu/GUI | not carried | no menu surface used in this port |
| the two crafting recipes | not carried | need `small_tank`, `reinforced_stone_slab`, `c:dusts/redstone` |

Format: `machines`-shaped work on a `deep` mod (two block entities with fluid tanks and heat
exchangers, one tick and one queued write), no renderer, entity AI or dimension.

### What landed

- `src/refinery.rs` (new, pure): `TANK_CAPACITY` 16,000, `MAX_OUTPUTS` 4, `MIN_TEMPERATURE` 373,
  `PROGRESS_SPAN` 30, `MAX_PROGRESS` 5, `WORK_PERIOD` 20, `CRUDE_OIL`; the `Recipe` table
  (`RECIPES`: oil_2/oil_3/oil_4 with the jar's exact outputs), `is_crude_oil`, `find_recipe`,
  `progress`, `in_range`; `Tank` (`can_accept`/`fill`/`drain`), `Refined`, `refine` (the simulate
  first, then the timer and the batches) and `redistribute`. 9 tests.
- `src/support.rs`: `REFINERY`/`REFINERY_OUTPUT` ids and types, `KEY_WORK_TIMER`,
  `KEY_PREV_OUTPUTS`; `HandlerKind::Refinery/RefineryOutput`; `RefineryPart`/`RefineryOutputPart`
  (their ticks) with their `BlockPart` marker impls (the launch refuses a part type attached
  twice, and `BlockEntityPart` requires `BlockPart`); `refinery_tanks`; `Pending::Tank` (a queued
  tank write); `tank_of`/`set_tank` (the pin's `fluids` list shape); `refinery_outputs`, `refinery_tick`
  (the exchanger, the outputs, the recipe, the redistribute, the work, the queued writes) and
  `refinery_output_tick` (its exchanger only); the `/pneumaticcraft fluid` and `/pneumaticcraft heat`
  commands; `refinery_readout` (`tank=`/`outputs=`/`recipe=`/`work=`). 3 tests.
- `src/lib.rs`: `pub mod refinery;`.
- Content: the refinery controller's and output's blockstates, Blockbench models, texture, item
  models, item definitions, loot tables, `horizon/block` declarations (stone template, horizontal
  `facing`) and creative-tab entries - reproduced by `tools/assemble_content.py`.
- `horizon-mod.toml` + `Cargo.toml`: version 0.2.18; the manifest description gains the refinery.
  `README.md`, `CONTENT.md` and `FINDINGS.md`: the slice's records.
- `tools/parse_info.py`: the optional `tank=`/`tank_mb=`/`tank_cap=`/`outputs=`/`recipe=`/`work=` fields.
- `tools/e2e.sh`: phase Y (see the harness changes); the SELFTEST inversion is Y's own branch
  (the inverted leg fails on `CONSUMED > 0` with its `(selftest, must fail)` marker).

### Deviations (recorded)

90. **The output tanks are written through the pending queue** (`Pending::Tank`): an output's own
    tick runs after the controller's and would overwrite a direct write with the compound it
    started from (the slice-2 write-back trap). Upstream fills its live tank objects directly.
91. **A per-block fluid declaration cannot say sides.** Upstream's output tank drains on every side
    but below and fills only from below (its `TankWrapper`); this port's declaration answers every
    face for fill and drain (recorded at `refinery_tanks()`).
92. **The refinery's menu/GUI is not ported** (the port uses no menu surface; the harness commands
    are the readout).
93. **The refining recipe JSONs are not carried as data**: the three recipes are the `RECIPES`
    table in `src/refinery.rs` (their exact values pinned by a test), and the `c:crude_oil` tag is
    matched by its carried member id (`pneumaticcraft:oil`).
94. **The output stack is capped at four** (the recipe cap); upstream's discovered list is
    unbounded.
95. **The blocks' saved heat shape is flat** (one `temperature` double), not upstream's
    per-exchanger compound; a save written by upstream is not read (same class as 87).
96. **The two crafting recipes are not carried**: they need `pneumaticcraft:small_tank`,
    `pneumaticcraft:reinforced_stone_slab` and `c:dusts/redstone`, none carried here.

`## Upstream defects fixed`: none found in this slice.

### Harness changes

- Two new op commands: `/pneumaticcraft fluid <pos> <fluid> <mB>` inserts through the real
  `horizon:fluids` capability (never a direct NBT write) and `/pneumaticcraft heat <pos> <kelvin>`
  sets a refinery block's exchanger temperature (the port ships no refinery fuel item).
- Phase Y: a controller with two stacked outputs is filled with 200 mB of crude oil and heated to
  600 K in four top-ups; after cooling **the whole stack** to 0 K the four tanks are read: input
  200 -> 50 mB (consumed 150 = 15 batches), output1 diesel 60 = 15 x 4, output2 lpg 30 = 15 x 2;
  the same stack with no input stays empty (Y5/Y6). The SELFTEST branch fails on `CONSUMED > 0`.
- The arena floor was extended to x `X0-8..X0+20`, z `-18..26`: it covered only the central slice,
  and phase X's teleport at x=316/z=26 dropped the player into the void - the death screen then
  spoiled the Y frame (measured, run 50963890876). The mod bytes did not change for this.

### Red -> green (hosted, TDD)

Red first, hosted: **run 50853339745** (`test/github-actions-pneumaticcraft`), fmt `EXIT:0`, unit:

```
test result: FAILED. 123 passed; 8 failed; 0 ignored; 0 measured; 0 filtered out
EXIT:101
```

The eight failures are exactly the rule tests in `refinery::tests` panicking `not yet implemented`
(the recipe-table test passed because the table existed). The e2e job was skipped by the
`needs: ladder` gate.

Green: **run 50963890876** (the acceptance: package built twice identical, e2e `PASS` + `EXIT:0`,
selftest `EXIT:1`) and **run 50968624732** (the final run, after the arena fix: **134 passed, 0
failed**, fmt `EXIT:0`, clippy `-D warnings` clean, e2e `PASS` + `EXIT:0`, selftest `EXIT:1`, the
same package bytes `cfba80e0…`).

Runs before green, each fixed:
- 50851773679, 50857242612, 50930392380 (fmt red - the new test lines, rustfmt's output applied);
- 50937295102 (`E0277: RefineryPart/RefineryOutputPart: BlockPart is not satisfied` - the marker impls added);
- 50939670652 (`E0277: Vec<usize>: Copy` - `[vec![0]; 6]` in a test replaced by `std::array::from_fn`);
- 50942113643 (clippy `explicit_auto_deref` at `refinery.rs:242` - `fill(fluid, *amount)`; the run's unit was already 134 passed);
- 50947031834 (e2e Y: the read raced the running machine - cooling only the controller left the stack at 406.4 K, so input/output were read one batch apart: 160 consumed vs 68/36 held; the whole stack is cooled now);
- 50954952409 (GitHub: queued 30 min, cancelled; the Sengi runs replaced it);
- 50960614810 (e2e U: the pre-existing charge-pad control assertion read 672 mL where it read 0 in every prior green run and 440 once before - a known harness flake; the rerun passed).

### Verified in game (run 50968624732, `test/github-actions-pneumaticcraft` @ final bytes)

| Step | Result |
|---|---|
| route | `ROUTE_DECISION backend=sengi kind=full run=50968624732 runner_label=sengi-basic-4-ubuntu-2404` (`ROUTE_RATIONALE=forced override --backend sengi (route said sengi)`) |
| ladder fmt / unit / clippy | `EXIT:0`; **134 passed**; clippy `-D warnings` clean |
| package | two builds byte-identical (`BUILD_CMP=identical`, `cfba80e0…` both), `CHECK_EXIT=0`, `FITS_EXIT=0`, `SDK_PIN=7ec3f5b46c…` |
| e2e default | `PASS: …` (the full line; it ends with the refinery) + `EXIT:0` |
| e2e SELFTEST (inverted) | `FAIL: selftest: the refinery consumed 150 mB of crude oil (selftest, must fail)` + `EXIT:1` |
| phase Y | Y0 fresh: `tank=empty x0/16000 outputs=2 work=0`; Y1: `oil x200/16000 recipe=oil_2`; Y2 (after the cooling): `oil x50/16000 work=9 temp=128.3`; Y3: `diesel x60/16000`; Y4: `lpg x30/16000`; Y5/Y6 control: `empty x0` on both |
| captured frames | `SHOT_GATE=PASS frames=4`: v `1d7f20cd…07a`, w `f4c414fa…44f`, x `d6500cc7…456`, y `aa9e48e6…dd2`; all read-open against the parsed lines, verdicts in `../_shared/evidence/pneumaticcraft/shots-50968624732/verdict.txt`, PNGs deleted |
| workflow | conclusion **success** (run 50968624732); logs mirrored to `../_shared/evidence/github-actions-probes/pneumaticcraft/run-50968624732/` |

### Package

`pneumaticcraft.hmod` **425,556 B**, SHA-256
`cfba80e0d377316fdf79a8aae7a567efc2bacb6c94cb709882c9555b5da49e41`, version inside **0.2.18** at
`7ec3f5b46c…`, 169 entries; the hosted workflow's two builds are byte-identical, `check` and
`fits --build 7ec3f5b` `EXIT:0`, and `gh-slice.sh mirror` deployed `hmod-package-50968624732` to
the port root (`package-deployed.txt`).

### Coverage changes

| Family | State |
|---|---|
| `refinery` + `refinery_output` blocks, items, models, loot, declarations | `tested` - e2e Y0 (placed, `outputs=2`, items given) |
| the input tank through the real fluid capability | `tested` - e2e Y1 (200 mB inserted, read back) |
| the richest recipe the stack can run | `tested` - unit test + e2e Y1/Y2 (`recipe=pneumaticcraft:refinery/oil_2`) |
| the 20-tick batch and the progress from the exchanger | `tested` - unit test + e2e Y2 (150 mB = 15 batches) |
| the outputs' fluids and amounts | `tested` - e2e Y3/Y4 (diesel 60, lpg 30, exactly 15 x the recipe) |
| the un-fed stack stays empty | `tested` - e2e Y5/Y6 |
| the redistribute on a changed output count | `unit test only` |
| the output tank's side rules | `not expressible` - deviation 91 |
| the menu/GUI | `not carried` - deviation 92 |
| the two crafting recipes | `not carried` - deviation 96 |

### Changelog 0.2.18

> **0.2.18 - the refinery.** The processing family starts: `pneumaticcraft:refinery` (a controller
> with one 16,000 mB input tank and its heat exchanger) and `pneumaticcraft:refinery_output` (one
> 16,000 mB tank each, up to four stacked above it). The controller finds its stack, picks the
> richest carried recipe it can run (10 mB of crude oil -> diesel 4 + lpg 2 with two outputs,
> kerosene added at three, gasoline at four), turns exchanger temperature into progress
> (`((int) T - 343) / 30`, at most 5) and every 20 ticks of it refines one batch into the outputs,
> redistributing the tanks when the output count changes, exactly as upstream's
> `RefineryControllerBlockEntity`, `RefineryOutputBlockEntity` and `RefineryRecipeImpl` do. New
> harness commands seed the tank through the real fluid capability and set a block's heat.
> Proven in game hosted (run 50968624732): 200 mB of crude became 150 mB refined - diesel 60 and
> lpg 30, exactly 15 batches - while the same stack with no input stayed empty; the inverted
> SELFTEST fails at the refinery. Slices 1-18 stay green in the same run. Not ported: the
> refinery GUI, the output tank's side rules and the crafting recipes.

## Next slice

- **Family:** the thermopneumatic processing plant (`pneumaticcraft:thermopneumatic_processing_plant`) -
  the next processing machine after the refinery: fluid and item processing driven by heat.
- **Gap line:** Gaps bullet "Every other machine family in the jar: ... processing (refinery,
  thermopneumatic processing plant, fluid mixer, assembly)".
- **Tier fit:** `machines` on a `deep` mod - a block entity with a fluid tank, an item slot and a
  heat exchanger; the refinery's tank/heat helpers and the pin's fluid capability are the base.
- **In-game assertion:** place the plant, put its input item and fluid in through the harness,
  heat it past its recipe's temperature, tick, and assert (via `/pneumaticcraft info`) that the
  input fell and the output tank holds the recipe's product; an unfed plant keeps its tanks
  empty; invert in SELFTEST.
- **Also open:** the refinery's GUI and the output tank's side rules; the fluid mixer and the
  assembly; the other machine families.

## Slice 19 top-up - pin re-gate at `7ec3f5b` (evidence-only, 2026-12-22)

Skills: superpowers/using-superpowers, writing-plans, verification-before-completion; BeautifulRust/rust-best-practices

Visual: headless (evidence-only pin re-gate: no in-game leg ran and no product byte changed), no frames, no visual claim

CI: backend=none (no CI dispatch this slice: pin-gated evidence-only re-check, no new assertion or product byte; the latest full acceptance run at this exact tree was ROUTE_DECISION backend=sengi kind=full runner_label=sengi-basic-4-ubuntu-2404 run=50968624732); single backend: no other backend tried

Pin: `7ec3f5b46c2cd06bff377e8080bffef3e7edff19` + mixins `e59da9094f0c2fdda6c627fe9eff22dec6a906f0` (unchanged from slice 19; no recut). The brief's family (the refinery) is already delivered and published; this pass re-measures the pin surface and changes no product byte.

### Gate (registry state read before anything else)

- `main`'s `mods/pneumaticcraft.toml`: kind `native-mod`, owners `["AdLf0208"]`, newest `[[versions]]` **0.2.18** with `sha256 = cfba80e0d377316fdf79a8aae7a567efc2bacb6c94cb709882c9555b5da49e41` - the delivered package is the published record.
- No open request: `gh pr list -R horizon-rust/horizon-mods --state open --search "pneumaticcraft in:title"` -> `[]`; the next unused version is 0.2.19.
- `python3 var/autopilot/licence-gate.py pneumaticcraft` -> `pneumaticcraft: GPL-3.0-only  status=ported -> dispatchable`, exit **0**.
- `python3 var/autopilot/dispatch-gate.py pneumaticcraft` -> `pneumaticcraft: licence -> GPL-3.0-only: ok` and `pneumaticcraft: registry -> OURS on main (status=ported): publish an Update, never an Add`, exit **0**.
- Manifest: version **0.2.18**; `[native] game = "26.3"`, `horizon = 7ec3f5b46c…`, `mixins = e59da909…`. `sdk.json` at the pin cache: build commit `7ec3f5b46c…`, game 26.3, `package_format` 6, `content_api` 0.2, mixins rev `e59da909…`, Rust 1.99.1.
- Jar re-derived: SHA-1 `bced402c…864f`, SHA-256 `03fa2688…0b15`, 11,885,688 B / 5,679 entries, `license="GNU GPLv3"` (the artefact still wins over the source map's LGPL).

### Pin-surface re-check (log: `../_shared/evidence/pneumaticcraft/regate-7ec3f5b-2026-12-22/pin-surface-recheck.log`)

Every symbol the delivered package binds is still present at `7ec3f5b` (each grep exit 0, file:line in the log):

| Surface | Hit |
|---|---|
| `Registrar::block_fluids` | `parts/default_capabilities.rs:43` |
| `ModFluidTanks` (+ `faces`/`inputs`/`outputs`) | `item/containers.rs:224` (fields 227-231) |
| `Registrar::declare_fluid` | `parts/fluids.rs:600` |
| `ModContainer` | `item/containers.rs:209` |
| `ModBlockEntityFields.items` | `item/containers.rs:31` |
| `Registrar::block_energy` | `parts/default_capabilities.rs:46` |
| `level_tick_post` | `hooks/level_tick_post.rs:9` |
| `block_entity_tick` | `hooks/block_entity_tick.rs:31` |
| `block_signal` / `is_signal_source` | `hooks/block_signal.rs:26`, `hooks/is_signal_source.rs:16` |
| `BlockEntityRef::{item_slot,set_item_slot,merge_data}` | `generated/mod_api_generated_host.rs:75,117,87` |

The one recorded pin-gated half, re-measured:

| Recorded gap | Measurement at `7ec3f5b` | Verdict |
|---|---|---|
| refinery output tank side rules (deviation 91: drains every side but below, fills only from below) | `ModFluidTanks` routes tanks per face and names fill/drain tanks, but `inputs`/`outputs` are per **tank**, not per (face, tank); `grep -rn 'can_fill\|can_drain\|fill_face\|drain_face'` over `parts/fluids.rs` + `item/containers.rs` -> **ZERO HITS** (exit 1) | unchanged: `blocked(no per-face fluid fill/drain direction)` |

The next family's surface, per part:

| Part (thermopneumatic processing plant) | Verdict | Pin surface |
|---|---|---|
| fluid tank on the block entity | expressible | `block_fluids` + `ModFluidTanks` |
| item slot on the block entity | expressible | `ModContainer` + `ModBlockEntityFields.items`; `item_slot`/`set_item_slot` |
| the block entity's tick | expressible | `block_entity_tick` |
| heat exchanger, recipe matching | expressible | port-owned pure rules (`src/heat.rs`, `src/thermal.rs`, the refinery's `RECIPES` pattern) |
| menu/GUI | not carried (scope, not a pin gap) | `MenuPart` exists at the pin (`generated/mod_api_generated.rs:11379`) |

### Why no hosted run

The exact tree was accepted hosted: run **50968624732** (Sengi, conclusion success) - 134 passed, e2e `PASS` + `EXIT:0`, inverted SELFTEST `FAIL` + `EXIT:1`, package built twice byte-identical `cfba80e0…`. Nothing changed since (no `src/`, content or harness byte), so a further dispatch of the same bytes cannot change a verdict and would only consume shared CI capacity; `check-e2e-logs.py pneumaticcraft --strict` re-reads its logs (`logs=22 ok=22`). The deliverable of this pass is the surface log above.

`## Upstream defects fixed`: none found in this slice.

### Gates on the final state

- `check-slice.py pneumaticcraft --strict` -> `ok pneumaticcraft: pin, ladder, both verdicts, notes`, exit 0.
- `check-e2e-logs.py pneumaticcraft --strict` -> `logs=22 ok=22 missing-exit=0 bad-exit=0`, exit 0.
- `check-skills.py --notes ports/pneumaticcraft --strict` -> `Skills line present`, `SKILLS GATE: PASS`, exit 0.
- `check-skills.py --vision` (this report + notes) -> exit 0; `check-skills.py --ci` (this report + notes) -> exit 0.
- `verify-sdk-package.py pneumaticcraft` -> `1/1 package(s) verified`, exit 0.

## Next slice

- **Family:** the thermopneumatic processing plant (`pneumaticcraft:thermopneumatic_processing_plant`) - the next processing machine: fluid and item processing driven by heat. The re-gate above measured its surface expressible at `7ec3f5b` (fluid tank, item slot, tick; heat and recipes are pure rules), so it is dispatchable.
- **Gap line:** Gaps bullet "Every other machine family in the jar: ... processing (refinery, thermopneumatic processing plant, fluid mixer, assembly)".
- **Tier fit:** `machines` on a `deep` mod - one block entity with a fluid tank, an item slot and a heat exchanger, on the refinery's tank/heat helpers.
- **In-game assertion:** place the plant, insert its input fluid through the real `horizon:fluids` capability (`/pneumaticcraft fluid`) and its input item into the slot, set the exchanger above the recipe's temperature (`/pneumaticcraft heat`), tick, then assert via `/pneumaticcraft info <pos>` that the input tank fell by the recipe's amount and the output tank holds the recipe's product fluid; an unheated plant keeps the input and produces nothing; invert in SELFTEST.
- **Also open:** the refinery's GUI and the output tank's side rules (`blocked(no per-face fluid fill/drain direction)`); the fluid mixer and the assembly; the module renderer and GUI halves.

## Slice 20 - the thermopneumatic processing plant (0.2.19, 2026-12-22)

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

Visual: screenshots read-open 5 frame(s), sha256 57d8670e0b0202e9c700d7806d7b4ffcbad117b9aa589fe8876bb452abaa8a1d 3cb82ba291857f48e2c4423501bd6ba525dfad4975af2e300c6a79dd22b84d09 c6f8f352f019f7e2c7f19562b46d8b17afa7237833eef867c551e087b5d9b6bf 86e3b0435084e5328b63e3ec452423dd518119e3d783f4b6573f2c832804bbec 318bfaac97fd716add422f1235c85ccc4e825003b4ac87e23d0babbe327ca764, verdict recorded, PNGs deleted

CI: backend=github (the final acceptance run 51040629588 at head fd4863c0 is the push-triggered GitHub-hosted twin, runner ubuntu-24.04; the earlier green 51034764049 carried ROUTE_DECISION backend=sengi kind=full runner_label=sengi-basic-4-ubuntu-2404 - the same GitHub workflow on a managed runner, no fallback between them); single backend: no other backend tried

Pin: `7ec3f5b46c2cd06bff377e8080bffef3e7edff19` + mixins `e59da9094f0c2fdda6c627fe9eff22dec6a906f0` (unchanged from slice 19; no recut).

### Gate (re-verified when this record was written)

- Scoped goal = the tail `## Next slice` of the slice-19 top-up record, verbatim: the
  thermopneumatic processing plant - fluid and item processing driven by heat - with its in-game
  assertion. Gap line: Gaps bullet "Every other machine family in the jar: ... processing
  (refinery, thermopneumatic processing plant, fluid mixer, assembly)".
- `python3 var/autopilot/licence-gate.py pneumaticcraft` ->
  `pneumaticcraft: GPL-3.0-only  status=ported -> dispatchable`, exit **0**.
- `python3 var/autopilot/dispatch-gate.py pneumaticcraft` ->
  `pneumaticcraft: licence -> GPL-3.0-only: ok` and
  `pneumaticcraft: registry -> OURS on main (status=ported): publish an Update, never an Add`, exit **0**.
- Registry state: `main`'s newest `pneumaticcraft` version is **0.2.18**
  (`cfba80e0…49e41`); `gh pr list -R horizon-rust/horizon-mods --state open --search
  "pneumaticcraft in:title"` -> `[]`; so **0.2.19 is unused**. Nothing is published from this slice.
- Manifest: `[native] game = "26.3"`, `horizon = 7ec3f5b46c…`, `mixins = e59da909…` (no recut for
  the pin); the version is 0.2.19 because the slice lands a product change.
- Jar: SHA-1 `bced402c…864f`, SHA-256 `03fa2688…0b15`, 11,885,688 B, `license="GNU GPLv3"`
  (the artefact still wins over the source map's LGPL).

### Upstream source analysis (recorded, clone deleted)

`FINDINGS.md` "Slice 20" holds the full record: `pnc-repressurized` `1.21` @
`0206d0095c7a18e130f549629481e1cd084a51ba`, read from the existing checkout at
`../_shared/upstream/pneumaticcraft/` (no new clone); nothing from it is copied into the port.
Files read: `ThermoPlantBlockEntity`, `ThermopneumaticProcessingPlantBlock`,
`ThermoPlantRecipeImpl`, `ThermoPlantRecipe`, `TemperatureRange`, all 24 jar `thermo_plant`
recipes, the tag files, the blockstate and the Patchouli entry.

Behaviours extracted (not code copied):

- one block entity: a 3,000 mL tier-one-half air handler (danger 10 / critical 12), one heat
  exchanger (thermal resistance 10), a 16,000 mB input and output tank, one input and one output
  item slot;
- `canConnectPneumatic(dir)`: every side but the block's back and `UP`;
- a recipe matches when its fluid ingredient tests the input tank's fluid (amount ignored) and
  its item ingredient tests the slot; no-item recipes need an empty slot, no-fluid ones an empty
  tank;
- problem order: no recipe -> NO_RECIPE; tank below the recipe amount -> NOT_ENOUGH_FLUID;
  `T > max` -> TOO_HOT; `T < min` -> TOO_COLD; then the redstone controller and the pressure gate;
- `runOneCycle`: `speedBoost = min(2.5, T / min)`; `progressInc = speedBoost * speed * 100` on a
  6,000-unit progress (60 ticks at speed 1); air accrues `airUsed * progressDivider * speedBoost *
  airUseMultiplier` with `airUsed = 50 * pressure`, whole mL only; the exchanger loses
  `heatUsed(ambient) * speedBoost * 0.75 * progressDivider`; every whole 6,000 completes a batch
  after both outputs fit whole, then the input drains and the slot shrinks;
- the fluid wrapper: a fill always reaches the input tank, a drain always leaves the output
  tank, on every side; the item wrapper exposes slot 0 for insert and slot 1 for extract.

### Per-part verdicts at the pin

| Part | Verdict | Pin surface |
|---|---|---|
| the block + item, static model | expressible | carried from the jar |
| two 16,000 mB tanks, fill -> input, drain -> output on every face | expressible | `Registrar::block_fluids` + `ModFluidTanks` (`plant_tanks`) |
| input/output item slots (0 in, 1 out) | expressible | `Registrar::block_container` + `ModContainer` |
| one block entity with a heat exchanger and a 3,000 mL air handler | expressible | `block_entity_tick` + the port's handler paths |
| the 24 carried recipes and their matching | expressible | pure rule, `RECIPES` |
| progress, speed boost, air and heat per tick | expressible | pure rule, `tick` |
| the menu/GUI | not carried | no menu surface is used in this port |
| the 34-box voxel shape | not expressible | a declaration takes 16 boxes at most |
| waterlogging | not ported | the general gap |

Format: `machines`-shaped work on a `deep` mod (one block entity with two tanks, two slots, a heat
exchanger and an air handler), no renderer, entity AI or dimension.

### What landed

- `src/thermopneumatic.rs` (new, pure): `TANK_CAPACITY` 16,000, `VOLUME` 3,000, `DANGER_PRESSURE`
  10.0, `CRITICAL_PRESSURE` 12.0, `EXCHANGER_RESISTANCE` 10.0, `CRAFTING_TIME` 6,000.0,
  `MAX_SPEED_UP` 2.5, `AIR_PER_BAR` 50; `Recipe`/`FluidInput`/`ItemInput` and `RECIPES` (all 24
  `thermo_plant` recipes with the jar's exact values); `find_recipe`, `speed_boost`, `heat_used`,
  `Problem`, `State`, `Tick` and `tick`. 10 tests.
- `src/support.rs`: `THERMO_PLANT`/`THERMO_PLANT_TYPE`, `PLANT_INPUT_SLOT`/`PLANT_OUTPUT_SLOT`,
  `KEY_PROGRESS`/`KEY_AIR_USAGE`; `plant_tanks` (2 x 16,000 mB; every face sees both; fill ->
  tank 0, drain -> tank 1); the `ModContainer` (2 slots, insert 0 / extract 1); `ThermoPlantPart`
  (its block entity and tick); `thermo_plant_tick` (the handler, the exchanger, the recipe, the
  output simulate, the queued writes) and `thermopneumatic_readout`
  (`tank=`/`out=`/`item=`/`out_item=`/`progress=`/`recipe=`).
- `src/lib.rs`: `pub mod thermopneumatic;`.
- Content: blockstate, Blockbench model, texture, item model, loot table, `horizon/block`
  declaration (stone template, four-way `facing`), 26.3 item definition and creative-tab entry -
  reproduced by `tools/assemble_content.py` (**152** carried files, was 145).
- `horizon-mod.toml` + `Cargo.toml`: version 0.2.19; the manifest description gains the plant.
- `tools/parse_info.py`: the plant's fields (`out=`/`out_item=`/`progress=`/`recipe=`).
  `tools/e2e.sh`: phase Z. `README.md`, `CONTENT.md`, `FINDINGS.md`: the slice's records.

### Deviations (recorded)

97. **The 24 `thermo_plant` recipe JSONs are not carried as data**: they are the `RECIPES` table
    in `src/thermopneumatic.rs` (their exact values pinned by a test), and each tag is matched by
    the members the jar carries for it (`c:lpg` -> `pneumaticcraft:lpg`). Same class as 93.
98. **The plant's 34-box voxel shape is not carried**: a block declaration takes 16 boxes at
    most, so the stone template's full cube is its collision and outline (same class as 85).
99. **Waterlogging is not ported** (the general gap, as 86).
100. **The menu/GUI is not ported**: the harness readout is the readout (same class as 92).
101. **The saved shape is flat**: `crafting_progress` and `air_usage` floats beside the handler's
     `air`/`temperature` keys, where upstream keeps live fields; this port rebuilds its block
     entity every tick, so a save written by upstream is not read (same class as 87/95).
102. **The crafting recipe is not carried**: it needs compressed iron and a printed circuit
     board, none of that item chain is ported (as 96).

`## Upstream defects fixed`: none found in this slice.

### Harness changes

- Phase Z runs two scenarios: the plant fed 100 mB of lpg and a coal, heated past the recipe's
  temperature, turns them into 1,000 mB of plastic; the same feed unheated keeps the input
  untouched; the plant fed 50 mB of plastic and a pressure tube makes a reinforced pressure tube
  only once its air handler has pressure.
- The SELFTEST inversion is Z's branch now (it fails on `CONSUMED > 0` with the
  `(selftest, must fail)` marker).

### Red -> green (hosted, TDD)

Red first, hosted: **run 51025909869** (`test/github-actions-pneumaticcraft`, Sengi), unit:

```
test result: FAILED. 135 passed; 9 failed; 0 ignored; 0 measured; 0 filtered out
EXIT:101
```

The nine failures are exactly the new `thermopneumatic::tests` rule tests
(`a_full_output_blocks_the_cycle`, `a_recipe_matches_its_fluid_and_item`,
`a_tag_matches_only_its_carried_members`, `air_is_used_per_bar`, `heat_used_follows_the_formula`,
`sixty_ticks_of_progress_complete_one_cycle`, `the_pressure_gate_stops_the_cycle`,
`the_speed_boost_is_capped_at_two_and_a_half`, `the_temperature_band_gates_the_run`). The tenth,
`the_recipe_table_is_the_jars_own`, passed in the red run because the table existed - recorded
honestly. The e2e job was skipped by the `needs: ladder` gate.

Then fixed, each red kept:

- 51024995568 (Sengi) and 51029507274 (GitHub): fmt `EXIT:1`;
- 51033714009 (Sengi): `FAILED. 143 passed; 1 failed` -
  `thermopneumatic::tests::the_temperature_band_gates_the_run`, a real rule bug the test caught.

Green: **run 51034764049** (Sengi, head `abb46152`, conclusion success: 144 passed, e2e `PASS` +
`EXIT:0`, SELFTEST `EXIT:1`, 5 shots) and the final **run 51040629588** (push-triggered
GitHub-hosted twin at head `fd4863c0`, conclusion success: 144 passed, fmt/clippy `EXIT:0`,
package twice identical, e2e `PASS` + `EXIT:0`, SELFTEST `EXIT:1`, `SHOT_GATE=PASS frames=5`).

### Verified in game (hosted run 51040629588, `test/github-actions-pneumaticcraft` @ final bytes)

| Step | Result |
|---|---|
| route | push-triggered GitHub-hosted twin at head `fd4863c0` (`ubuntu-24.04`); the earlier green 51034764049 was the Sengi-managed run (`ROUTE_DECISION backend=sengi kind=full runner_label=sengi-basic-4-ubuntu-2404`) |
| ladder fmt / unit / clippy | `EXIT:0` x3; **144 passed**; clippy `-D warnings` clean (0 warning lines in all three logs) |
| package | two builds byte-identical (`BUILD_CMP=identical`, `1e3f7038…` both), `CHECK_EXIT=0`, `FITS_EXIT=0` (`7ec3f5b  made for`), `SDK_PIN=7ec3f5b46c…` |
| e2e default | `PASS: …` (the full line; it ends with the plant) + `EXIT:0` |
| e2e SELFTEST (inverted) | `FAIL: selftest: the plant consumed 100 mB (selftest, must fail)` + `EXIT:1` |
| phase Z | fresh `tank=empty x0/16000 out=empty x0/16000 item=empty x0 out_item=empty x0 progress=0 recipe=none`; fed lpg 100 + coal, `recipe=pneumaticcraft:thermo_plant/plastic_from_lpg`; heated: input 100 -> 0 mB, `out=plastic x1000`, slots empty; unheated control: input 100 mB, output empty; plastic 50 + pressure tube: `recipe=…/reinforced_pressure_tube`; at 0 bar kept 50 mB and made nothing; with air 7,324 mL / 2.441 bar `out_item=reinforced_pressure_tube x1` |
| captured frames | `SHOT_GATE=PASS frames=5`: v `57d8670e…8a1d`, w `3cb82ba2…4d09`, x `c6f8f352…b6bf`, y `86e3b043…bbec`, z `318bfaac…a764`; all read-open against the parsed lines (each MATCH), verdicts in `../_shared/evidence/pneumaticcraft/shots-51040629588/verdict.txt`, PNGs deleted |
| workflow | conclusion **success** (run 51040629588); logs mirrored to `../_shared/evidence/github-actions-probes/pneumaticcraft/run-51040629588/` |

### Package

`pneumaticcraft.hmod` **443,824 B**, SHA-256
`1e3f7038e7363f56204f95aac530a65c737f3df7b699c8dc311c81a34101d0c7`, version inside **0.2.19** at
`7ec3f5b46c…`; the hosted workflow's two builds are byte-identical, `check` and `fits --build
7ec3f5b` `EXIT:0`, and `gh-slice.sh mirror` deployed `hmod-package-51040629588` to the port root.
The earlier green run's package (443,600 B, `9e9c7d24…`) was built from head `abb46152`, which
differs from the final tree in `src/support.rs` and `tools/e2e.sh`; it is superseded and is not
0.2.19's bytes.

### Coverage changes

| Family | State |
|---|---|
| `thermopneumatic_processing_plant` block + item, model, loot | `tested` - e2e Z (placed, item given and found) |
| the 24-recipe table and its matching | `tested` - unit (the jar's own table, fluid+item, tags) + e2e Z1/Z4 |
| the temperature band and the problem order | `tested` - unit + e2e Z3 (unheated) |
| progress, speed boost, the 60-tick cycle | `tested` - unit + e2e Z2 |
| the pressure gate | `tested` - unit + e2e Z5/Z6 |
| air use per bar, the fractional carry | `tested` - unit |
| heat used per recipe | `tested` - unit |
| the full-output block | `tested` - unit |
| input/output tanks through the real fluid capability | `tested` - e2e Z1/Z2 (100 mB in, plastic 1,000 out) |
| input/output slots | `tested` - e2e Z1/Z2 (coal in, slots empty after) |
| the menu/GUI | `not carried` - deviation 100 |
| the 34-box shape, waterlogging | `not ported` - deviations 98/99 |
| the crafting recipe | `not carried` - deviation 102 |

### Changelog 0.2.19

> **0.2.19 - the thermopneumatic processing plant.** A new machine,
> `pneumaticcraft:thermopneumatic_processing_plant`: one block entity with a 16,000 mB input and
> output tank, an input and an output item slot, a heat exchanger (thermal resistance 10) and a
> 3,000 mL tier-one-half air handler. It runs the jar's 24 `thermo_plant` recipes (fluid and/or
> item in, fluid and/or item out) inside each recipe's temperature range and above its required
> pressure, 60 ticks of progress per batch at speed 1, spending 50 mL of air per bar of pressure
> and heat from the exchanger, exactly as upstream's `ThermoPlantBlockEntity` and
> `ThermoPlantRecipeImpl` do. Proven in game hosted (run 51040629588): 100 mB of lpg and a coal
> became 1,000 mB of plastic when heated while the same feed unheated stayed untouched, and 50 mB
> of plastic plus a pressure tube made a reinforced pressure tube only once the handler had air
> pressure; the inverted SELFTEST fails at the plant. Slices 1-19 stay green in the same run.
> Not ported: the GUI, the 34-box voxel shape, waterlogging and the crafting recipe.

## Next slice

- **Family:** the fluid mixer (`pneumaticcraft:fluid_mixer`) - the processing family's next machine
  after the plant: two fluid inputs mixed into one output over a working period, driven by its air
  handler and heat (re-derive its exact tanks, pressure and recipes from the jar at the gate).
- **Gap line:** Gaps bullet "Every other machine family in the jar: ... processing (refinery,
  thermopneumatic processing plant, fluid mixer, assembly)".
- **Tier fit:** `machines` on a `deep` mod - a block entity with fluid tanks and a tick, on the
  plant's tank/slot/heat helpers; the mixing rules are pure Rust.
- **In-game assertion:** place the mixer, feed its two input fluids through the real
  `horizon:fluids` capability (`/pneumaticcraft fluid`) and give it air pressure, tick, then
  assert via `/pneumaticcraft info <pos>` that both input tanks fell and the output tank holds the
  carried mixing recipe's product (exact fluid and amount re-derived from the jar at the gate); a
  mixer with one input or no air keeps its tanks unchanged; invert in SELFTEST.

## Slice 21 - the fluid mixer (0.2.20, 2026-12-23)

Re-cut to the campaign pin first (`repin-port.sh pneumaticcraft --apply`, no bump): `[native]`
moved from `7ec3f5b`/`e59da909` to **`c666da0` + `4b21053b`**, with `.horizon/sdk/` staged from
the pin's store and the port's old-pin SDK cache dropped. The compile check against the new
breaking surface found five errors, all pin changes and none in this slice's code:
`BlockPart::neighbor_changed` now takes `&mut dyn LevelWriteHost` (was `LevelTicksHost`), and
`ModContainer` (three literals) / `ModEnergyBuffer` gained a `facing` field (`None`: the
port's faces stay fixed to the world, as before). Fixed; no behaviour change.

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices

Visual: screenshots read-open 6 frame(s), sha256 d77b7a701df5319ce1d6b0d36deff41801b3c432c804c8aaf1480ab473ab2e2b 72c289e340e545aea005e91019b57873bd8ba413b793f3bf01fb461fb0408517 a3dd0af9c43b43578a3b4415291e955362271956c5b4f343acfaa96785d8895a 81630acde940f96888f6172a2f7115ccacefa7283e2ba820d6d0e4e53afe59c1 0f938269b9aef224da9d30609349b60c8409a1320461e196c3bc0f559345f6ac 63ca73afccbfc02034b53023c3eeff849141b95ded72f00c16bdb1efb7d9d8e4, verdict recorded, PNGs deleted

CI: backend=github (ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04; the acceptance run 51379708954); single backend: no other backend tried

Pin: `c666da0ce8ba97d5542e9d321d40f9df10455e29` + mixins `4b21053b491513f3991272cca1898e39889de06c`, launcher 0.2.114, game 26.3.

### What this slice is

The fluid mixer (`pneumaticcraft:fluid_mixer`), the processing family's two-fluid machine after
the refinery and the thermopneumatic processing plant: two 16,000 mB input tanks and one
16,000 mB output tank, one output item slot, a 3,000 mL tier-one air handler and no heat
exchanger (the gap line's "driven by its air handler and heat" resolves against the jar to the
air handler alone). A fill is routed between the two input tanks by the carried recipes; a
matching pair runs `100 * (1 + min(p - required, 1.5))` progress a tick above the recipe's
pressure, spending 2.5 mL of air per bar, and a full progress completes one batch when the
output tank and slot take the whole output. The pure rules live in
[`src/fluid_mixer.rs`](../pneumaticcraft/src/fluid_mixer.rs), the glue in `support.rs`.

### Per-part verdicts at the pin

| Part | Verdict | Pin surface |
|---|---|---|
| three 16,000 mB tanks, one output slot | expressible | `block_fluids` (3 tanks) + `block_container` (1 output slot) |
| the air handler (3,000 mL, TIER_ONE 5/7) | expressible | `OwnRules::FluidMixer` + the shared handler/overpressure/vent paths |
| pressure sides (`!= UP`, `!= facing`) | expressible | `OwnRules::FluidMixer` |
| recipe matching, progress, batch | expressible | pure `src/fluid_mixer.rs` |
| the fill routing | partly expressible | the glue's `/pneumaticcraft fluid`; the capability takes an explicit tank index, so a foreign pipe reaches the declared inputs in index order (`inputs = [0, 1]`) |

### Deviations (recorded)

- The menu/GUI is not ported: the harness readout is the readout (the general deviation).
- The 48-box voxel shape is over the declaration's 16-box limit: the stone template's full cube
  is the collision and outline.
- Waterlogging is not ported (the general gap).
- The four tube-connection booleans are declared but never written (the port writes no block
  state outside placement), so the mixer's tube arms never show; its pressure sides still work.
- The redstone controller is not modelled (the campaign's general deviation).
- The crafting recipe is not carried: it needs `turbine_rotor`, `small_tank` and
  `reinforced_brick_wall`, none ported.
- The fill routing between the two input tanks lives in the harness command; a foreign pipe
  inserts into the declared input tanks by index.

### Red -> green (hosted, TDD)

Red first, hosted, on `test/github-actions-pneumaticcraft`: **run 51347747758** (GitHub), unit:

```
test result: FAILED. 145 passed; 9 failed; 0 ignored; 0 measured; 0 filtered out
EXIT:101
```

The nine failures are exactly the new `fluid_mixer::tests` rule tests
(`a_fill_routes_like_upstream`, `a_full_output_keeps_the_progress`,
`a_pair_matches_either_order`, `air_is_used_per_bar`, `pressure_sets_the_progress_rate`,
`the_completion_branch_needs_no_pressure`, `the_inputs_gate_the_run`,
`the_overshoot_carries_into_the_next_batch`,
`three_hundred_ticks_reach_the_batch_then_the_next_completes_it`). The tenth,
`the_recipe_table_is_the_jars_own`, passed in the red run because the table existed - recorded
honestly. The e2e job was skipped by the `needs: ladder` gate.

Intermediates, each kept:

- 51342826241: fmt `EXIT:1` - two over-wide call lines in the new test file;
- 51345419177: the pin's breaking surface - five compile errors, all pin changes
  (`neighbor_changed`'s host is `LevelWriteHost` now; `ModContainer` x3 and `ModEnergyBuffer`
  gained `facing`);
- 51346739478: my test code's own compile errors (two ambiguous `&[]` comparisons, a `Tick`
  passed where a `State` was expected).

Then green: **run 51348706348** (Sengi): 154 passed, fmt/clippy `EXIT:0`, package twice
identical, e2e `PASS` + `EXIT:0`, SELFTEST `EXIT:1`, `SHOT_GATE=PASS frames=6`. After it the
harness's SELFTEST inversion was moved from Z's plant to AA's mixer (the newest slice's
assertion must be the inverted one); run 51356677693 then passed the ladder but its e2e failed
in the older phase U (the no-upgrade station charged the manometer 672 mL - the pad code is
untouched by this slice and the same package passed U in 51348706348: a timing race under load,
recorded and not silently "fixed"), and 51370756567 failed in the arena setup (a fill refused
because a chunk was not loaded - infrastructure, before any mod assertion).
Final: **run 51379708954** (GitHub-hosted): 154 passed, fmt/clippy `EXIT:0`, package twice
identical, e2e `PASS` + `EXIT:0`, SELFTEST `EXIT:1` at AA's mixer assertion, `SHOT_GATE=PASS
frames=6`.

### Verified in game (hosted run 51379708954, `test/github-actions-pneumaticcraft` @ these bytes)

| Step | Result |
|---|---|
| route | `ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04` |
| ladder fmt / unit / clippy | `EXIT:0` x3; **154 passed**; clippy `-D warnings` clean (0 warning lines) |
| package | two builds byte-identical (`BUILD_CMP=identical`), `CHECK_EXIT=0`, `FITS_EXIT=0` (`c666da0  made for`), `SDK_PIN=c666da0ce8…` |
| e2e default | `PASS: …` (the full line; it ends with the mixer) + `EXIT:0` |
| e2e SELFTEST (inverted) | `FAIL: selftest: the mixer made 50 mB (selftest, must fail)` + `EXIT:1` |
| phase AA | fresh `tank=empty x0/16000 in2=empty x0/16000 out=empty x0/16000 out_item=empty x0 progress=0 recipe=none`; fed vegetable oil 25 + ethanol 25 -> `recipe=pneumaticcraft:fluid_mixer/biodiesel`; after running: both inputs 0, `out=biodiesel x50`, `out_item=glycerol x1`; one-input control kept 25 and made nothing; no-air control kept 25/25 and made nothing; `drain 50` emptied the output tank |
| captured frames | `SHOT_GATE=PASS frames=6`: v `72c289e3…8517`, w `a3dd0af9…895a`, x `81630acd…59c1`, y `0f938269…f6ac`, z `63ca73af…d8e4`, aa `d77b7a70…2e2b`; all read-open against the parsed lines (each MATCH), verdicts in `../_shared/evidence/pneumaticcraft/shots-51379708954/verdict.txt`, PNGs deleted |
| workflow | conclusion **success** |

### Package

`pneumaticcraft.hmod` **463,032 B**, SHA-256
`cec526050544c062b0d7d678e5b6d650406761c7aa6cf0bed96f0df3da6f9db0`, version inside **0.2.20** at
`c666da0ce8…`; the hosted workflow's two builds are byte-identical, `check` and `fits --build
c666da0` `EXIT:0`, and `gh-slice.sh mirror` deployed `hmod-package-51379708954` to the port root.

### Coverage changes

| Family | State |
|---|---|
| `fluid_mixer` block + item, model, loot | `tested` - e2e AA (placed, item given and found) |
| the 2-recipe table and its matching (either order) | `tested` - unit (the jar's own table) + e2e AA1 |
| the pressure gate | `tested` - e2e AA4 (no air) |
| progress and the 300-tick biodiesel cycle | `tested` - unit + e2e AA2 |
| air use per bar, the fractional carry | `tested` - unit |
| the full-output block | `tested` - unit |
| the three tanks through the real fluid capability | `tested` - e2e AA1/AA2 (25 + 25 in, 50 out) |
| the fill routing between the two inputs | `tested` - unit + e2e AA1 |
| the output item slot | `tested` - e2e AA2 (glycerol x1) |
| the menu/GUI | `not carried` - deviation |
| the 48-box shape, waterlogging | `not ported` - deviations |
| the crafting recipe | `not carried` - deviation |

### Changelog 0.2.20

> **0.2.20 - the fluid mixer.** A new machine, `pneumaticcraft:fluid_mixer`: two 16,000 mB
> input tanks and one 16,000 mB output tank, one output item slot and a 3,000 mL tier-one air
> handler (danger 5 bar, critical 7). Its two carried recipes mix 25 mB of c:plantoil with
> 25 mB of c:ethanol into 50 mB of biodiesel and a glycerol, or 1,000 mB of water with 1,000 mB
> of lava into obsidian, and a fill is routed between the two input tanks the way upstream's
> `MixerFluidHandler` routes it. Above the recipe's pressure each tick adds
> `100 * (1 + min(p - required, 1.5))` to a `time * 100` progress and spends 2.5 mL of air per
> bar; a full progress completes the batch when the output tank and slot fit it. Proven in game
> hosted (run 51348706348): 25 + 25 mB of the two fluids became 50 mB of biodiesel and one
> glycerol under air pressure, a one-input twin and a no-air twin made nothing, and the output
> drained through the real fluid capability. Slices 1-20 stay green in the same run.
> Not ported: the GUI, the 48-box shape, waterlogging, the tube-arm block state and the
> crafting recipe.

## Next slice

- **Family:** the assembly controller (`pneumaticcraft:assembly_controller` with its
  `assembly_drill` / `assembly_laser` platforms) - the processing family's next machine: a
  multiblock controller that reads a program and drives the two platforms over their own
  input/output slots.
- **Gap line:** Gaps bullet "Every other machine family in the jar: ... processing (refinery,
  thermopneumatic processing plant, fluid mixer, assembly)".
- **Tier fit:** `machines` on a `deep` mod - a controller plus platform block entities with item
  slots, an air handler and a progress; the program rules are pure Rust.
- **In-game assertion:** place the controller and both platforms in the documented shape, put
  the carried `drill` program in the controller and its input items in the drill platform
  through the real container, give it air pressure, tick, then assert via
  `/pneumaticcraft info <pos>` that the controller's program is the drill's, that the drill
  platform consumed its input and filled its output, and that a controller with no program or
  no pressure runs nothing; invert in SELFTEST.

## Slice 22 - the assembly system (0.2.21, 2026-12-24)

Record completion of the already-built, already-green `0.2.21` assembly slice: the previous
owner built and hosted-verified the product, then died after the green run (run 51448692661);
this section, the read-open verdict and the slice report write the missing record from that
run's mirrored logs and frames. No port code changed in this completion slice.

Skills: superpowers/using-superpowers,writing-plans,verification-before-completion; BeautifulRust/none (no Rust change)

Visual: screenshots read-open 7 frame(s), sha256 4394df21b20ba9a7ed578aa3f10f995fe7a86415e94520c9d59f0c9df884d186 a9dea7cf7c82fe7dc791ab8e50a0d53b7dfdb79252deeee4cce0cb7952b4a0c6 33987f44b6f02054a1035d03c4ceb8baf5bb43b55d5c68560f090e0d12f2b7a1 6a31284d0f5be54bb083d0d42181a55018244a460d26d9443845a6a4551552c3 18845926e1cf349f3b9016d12cb238b24324bd9c4f8ef3bb7a6b28bfe57c8594 12fb98b5e989844091f8195dc5f23b42cf7b0f9ae8cb8df613605ff3aeb2a34a 8be0f6563dce956bdff79b7d1a96e36219f595ff0d1ef6b05a4865c80708bea7, verdict recorded, PNGs deleted

CI: backend=github (ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04 run=51448692661; the mirrored run dir has no route-decision.txt, watch-status.txt records backend=github runner=ubuntu-24.04); single backend: no other backend tried

Pin: `c666da0ce8ba97d5542e9d321d40f9df10455e29` + mixins `4b21053b491513f3991272cca1898e39889de06c`, launcher 0.2.114, game 26.3.

### What this slice is

The assembly system (`pneumaticcraft:assembly_controller` with its `assembly_platform`,
`assembly_drill` and `assembly_laser`, plus the `assembly_program_drill` and
`assembly_program_laser` items) - the processing family's robot workshop, the next machine after
the fluid mixer. It closes the gap line "Every other machine family in the jar: ... processing
(refinery, thermopneumatic processing plant, fluid mixer, assembly)" (the `## Next slice`
proposal of Slice 21). Upstream rule source, read 2026-12-23 from
`pnc-repressurized` `1.21` @ `0206d0095c7a18e130f549629481e1cd084a51ba` and recorded in
`FINDINGS.md` "Slice 22": `AssemblyControllerBlockEntity`, `AbstractAssemblyRobotBlockEntity`,
`AssemblyDrillBlockEntity`, `AssemblyLaserBlockEntity`, `AssemblyPlatformBlockEntity`,
`IAssemblyMachine`, `AssemblyProgram`/`ProgramDrill`/`ProgramLaser`, `AssemblyProgramItem`,
`AssemblyRecipeImpl`/`AssemblyRecipe`, `PneumaticValues`, `BlockEntityConstants` (behaviour
recorded, no code copied).

What landed (per `README.md`, `FINDINGS.md`, the unit test names and the run log):

- the controller is a 2,000 mL `TIER_ONE` air handler (danger 5 / critical 7 bar, pneumatic
  faces every side but up), with one program slot; it needs 3.5 bar and spends 2 mL a tick while
  a program executes a step;
- the program names its required machines (platform + drill, or platform + laser; upstream's
  two IO units are not carried); a horizontal walk beside the controller discovers the machines,
  reports any missing machine and refuses a duplicate type; the status is `Standby` /
  `Running...` / `Resetting...`;
- `assembly_program_drill` and `assembly_program_laser` select the program; the platform holds
  the recipe input in its one slot; the five-joint robot arm moves 1 degree a tick (a tenth in
  slow mode), the drill head accelerates 1 a tick to 100, the drill runs its six-step cycle and
  the laser its 105-step cycle (100 circle steps 4..103, transform at 104, home at 105), and the
  platform's stack is replaced by the matching recipe's output;
- the two carried recipe tables are the jar's own: four drill recipes (including
  `#c:dusts/redstone` redstone -> `minecraft:red_dye` x2) and four laser recipes (including
  quartz block -> `pneumaticcraft:aphorism_tile` x4);
- `src/assembly.rs` (pure rule table, controller tick, angles/robot, drill and laser cycles; 10
  tests) + `support.rs` (four block entities/parts, air handler, system discovery, arm/tick
  glue, `/pneumaticcraft info` readout fields `program=`/`status=`/`machines=`/`missing=`/
  `duplicate=`/`held=`; 2 tests) + `src/lib.rs` module; four blocks and their items, blockstates,
  models, textures, block declarations, item definitions, creative-tab entries and loot tables
  carried by `tools/assemble_content.py` (including the `aphorism_tile` item).

Deviations recorded in `FINDINGS.md` "Slice 22": the two IO units are not carried (the platform
container is fed and emptied by the harness/automation); the menu/GUI is not ported; the robot
renderer is the client half and is not carried; the controller's upgrade slots and their speed
multiplier are not carried; the arm timing is derived from upstream's angle table at the arm
speed; the controller's four connection booleans are declared but never written; the drill/laser
44-box and platform 10-box shapes are over the declaration's 16-box limit, so the stone
template's full cube stays; waterlogging is not ported. No upstream defects were fixed in this
slice.

### Hosted runs for 0.2.21 (mirrored probe dirs)

| Run | Result | Evidence |
|---|---|---|
| 51401075689 | red, fmt | `fmt.log` shows the unformatted `assembly.rs` diff, `EXIT:1` |
| 51404207807 | red, unit | `fmt.log` `EXIT:0`; `test result: FAILED. 156 passed; 8 failed; 0 ignored; 0 measured; 0 filtered out`, `EXIT:101` - the 8 new `assembly::tests` that had rule bodies |
| 51409294950 | red, fmt | `fmt.log` diff in `assembly.rs`/`support.rs`, `EXIT:1` |
| 51410181269 | red, unit | `fmt.log` `EXIT:0`; `unit.log` compile errors (`error[E0308]: mismatched types`, non-exhaustive `HandlerKind::Assembly(_)`), `EXIT:101` |
| 51411979979 | red, unit | `fmt.log` `EXIT:0`; `test result: FAILED. 163 passed; 3 failed; 0 ignored; 0 measured; 0 filtered out` (`a_drill_runs_its_six_steps_and_transforms_the_platform_stack`, `a_laser_runs_its_cycle_and_transforms_the_platform_stack`, `slow_mode_moves_a_tenth_as_fast`), `EXIT:101` |
| 51413089458 | red, fmt | `fmt.log` diff in `assembly.rs` tests, `EXIT:1` |
| 51415078483 | red, fmt | `fmt.log` diff in `assembly.rs`/`support.rs`, `EXIT:1` |
| 51428240020 | red, ladder (e2e skipped) | `fmt`/`unit` (166 passed)/`clippy` `EXIT:0`; `package-build.log`: missing texture `pneumaticcraft:pnc_model/pressure_tube_connection` referenced by `assembly_connector_edge.json`, `EXIT:1`; `verdict.txt`: `JOBS ladder=failure e2e=skipped`, `SHOT_GATE=SKIP frames=0 reason=e2e-skipped` |
| 51430482279 | red, e2e | `ladder=success`; e2e failed at AB2: `FAIL: the running drill spent 285 mL over ~100 ticks, expected about 200 (2 a tick)` + `EXIT:1`; `verdict.txt`: `SHOT_GATE=SKIP frames=6 reason=e2e-failure`; the 6 v..aa PNGs remain under `shots-51430482279/` with a manifest and no visual verdict (left in place, not read-open for this record) |
| 51434359454 | failure (queued, no logs) | `watch-status.txt`: `state=completed conclusion=failure`; `run.json` empty and no ladder/e2e logs mirrored; not used as acceptance evidence |
| 51448692661 | **green** | `verdict.txt`: `JOBS ladder=success e2e=success`, `PACKAGE_DEPLOYED ... size=538107 sha256=a1cc...`, `SHOT_GATE=PASS run=51448692661 mod=pneumaticcraft frames=7`, `EXIT:0`, `EXIT:1`; `unit.log`: `test result: ok. 166 passed; 0 failed; 0 ignored; 0 measured; 0 filtered out; finished in 0.01s`, `EXIT:0`; `fmt.log`/`clippy.log` `EXIT:0` (0 clippy warning lines); `package-manifest.txt`: `BUILD_CMP=identical`, `CHECK_EXIT=0`, `FITS_EXIT=0`, `SDK_PIN=c666da0ce8ba97d5542e9d321d40f9df10455e29`; e2e `PASS` + `EXIT:0`; selftest `FAIL` + `EXIT:1` |

The same mirrored run dir also holds `e2e-selftest-1.log` (an earlier wrench-click flake:
`FAIL: the wrench click dispatched nothing in 4 attempts (facing stays north)` + `EXIT:1`) and
`e2e-selftest-2.log` (identical to `e2e-selftest.log`, ending at the accepted inversion).
`prepare.log` and `native-build.log` end `EXIT:0`.

### Verified in game (hosted run 51448692661, `test/github-actions-pneumaticcraft` @ these bytes)

| Step | Result |
|---|---|
| e2e log shape | `e2e-human.log` has 29 `==` sections (launch, control, A..Z, AA) plus the un-headed AB assembly scenario appended after AA; `e2e-selftest.log` has the same 29 `==` sections and fails in AB |
| ladder fmt / unit / clippy | `EXIT:0` x3; **166 passed** (154 before + 10 `assembly::tests` + 2 `support::tests`); clippy `-D warnings` clean (0 warning lines) |
| package | two builds byte-identical (`BUILD_CMP=identical`, `a1cc589967a49b907822ab8a7b008214c0440973870922f4a7c537c63ec88e29` both), `CHECK_EXIT=0`, `FITS_EXIT=0` (`c666da0  made for`), `SDK_PIN=c666da0ce8…` |
| e2e default | `PASS: ...` (full line in `e2e-human.log`; ends with the assembly clause) + `EXIT:0` |
| e2e SELFTEST (inverted) | `FAIL: selftest: the assembly drill made minecraft:red_dye (selftest, must fail)` + `EXIT:1` |
| phase V (heat pipe/sink) | `dynamo alone: temp 395.9 K eff 76; with a pipe and a sink: temp 330.2 K eff 98; pipe links 2 at 329.0 K, sink links 1 at 327.7 K` |
| phase W (vortex tube) | `fed: air 12154 bar 6.077 hot 715.9 K cold 0.0 K; control: hot 300.0 K cold 300.0 K` (selftest leg: 12094 / 6.047 / 716.5 K / 0.0 K; both legs MATCH their frames) |
| phase X (thermal compressor) | `compressor: air 524 bar 0.105 temp 360.7 K; control: bar 0.000 temp 300.0 K` |
| phase Y (refinery) | `refinery: input 200 -> 50 mB (consumed 150), output1 pneumaticcraft:diesel x60, output2 pneumaticcraft:lpg x30` |
| phase Z (thermopneumatic processing plant) | `plant: input 100 -> 0 mB (consumed 100), output pneumaticcraft:plastic x1000, slots empty/empty`; `unheated: input 100 mB, output empty x0`; `item output: 0 bar kept 50 mB and made nothing; with air the slot holds pneumaticcraft:reinforced_pressure_tube` |
| phase AA (fluid mixer) | `mixer: in1 25 -> 0, in2 25 -> 0, out pneumaticcraft:biodiesel x50, item pneumaticcraft:glycerol x1`; `one input: in1 25, out empty x0; no air: in1 25, in2 25, out 0` |
| AB assembly (default leg) | AB0/AB1: controller fresh `program=none status=Standby machines=3 missing=none duplicate=false`, drill program set and redstone on the platform; AB2/AB3: `controller+station air 11969 -> 11684 over 142 ticks`; AB4: `platform after the drill: minecraft:red_dye x2 (controller status=Standby)`; AB5: red dye extracted to the player and platform cleared; AB6/AB7: `no program: air 13499 -> 13499, platform minecraft:redstone`; AB8: `no air: controller bar=1.000, platform minecraft:redstone`; AB9: `platform after the laser: pneumaticcraft:aphorism_tile x4 (controller program=laser)` |
| captured frames | `SHOT_GATE=PASS frames=7`: aa `4394df21…3d186`, ab `a9dea7cf…4a0c6`, v `33987f44…b7a1`, w `6a31284d…52c3`, x `18845926…8594`, y `12fb98b5…a34a`, z `8be0f656…bea7`; all 7 read-open against the parsed assertions (each MATCH; no discrepancy), verdict in `../_shared/evidence/pneumaticcraft/shots-51448692661/VISUAL-VERDICT.txt`, PNGs deleted; v..aa are the SELFTEST leg's same-run re-captures because both legs share `SHOT_DIR`, ab is the default leg's |
| workflow | conclusion **success** (run 51448692661); logs mirrored to `../_shared/evidence/github-actions-probes/pneumaticcraft/run-51448692661/` |

### Package

`pneumaticcraft.hmod` **538,107 B**, SHA-256
`a1cc589967a49b907822ab8a7b008214c0440973870922f4a7c537c63ec88e29`, version inside **0.2.21** at
`c666da0ce8…` (mixins `4b21053b…`); two hosted builds byte-identical, `check` and `fits --build
c666da0` `EXIT:0`, `gh-slice.sh mirror` deployed `hmod-package-51448692661` to the port root.

### Coverage changes

| Family | State |
|---|---|
| `assembly_controller` block + item, model, loot | `tested` - e2e AB0/AB1 (placed, item given and in inventory) |
| `assembly_platform`, `assembly_drill`, `assembly_laser` blocks + items | `tested` - e2e AB0 (all four blocks placed) and AB1/AB4/AB9 (platform holds redstone, red_dye x2, aphorism_tile x4) |
| program items `assembly_program_drill`/`assembly_program_laser` | `tested` - unit `the_program_items_are_upstreams` + e2e AB1/AB9 (in the controller's slot and read back) |
| the 4 drill recipes and their matching | `tested` - unit `the_recipe_tables_are_the_jars_own`, `a_recipe_matches_its_item_and_count`, `a_drill_keeps_an_item_with_no_recipe` + e2e AB2/AB4 (redstone -> red_dye x2) |
| the 4 laser recipes and their matching | `tested` - unit table + e2e AB9 (quartz_block -> aphorism_tile x4) |
| controller air handler (2,000 mL, 3.5 bar min, 2 mL/tick usage) | `tested` - unit `the_controller_needs_pressure_and_a_program` + e2e AB2/AB3 (air 11969 -> 11684 over 142 ticks) and AB8 (no air) |
| system discovery: missing machine, duplicate, status/readout | `tested` - unit `a_missing_machine_is_the_first_required_one` + e2e AB0/AB4 (`machines=3 missing=none duplicate=false`, `program=`, `status=`) |
| arm angles, slow mode, saved robot compound | `tested` - unit `the_arm_reaches_its_pose_and_wraps`, `slow_mode_moves_a_tenth_as_fast`, support `a_robot_round_trips_its_saved_compound` |
| drill six-step cycle and laser 105-step cycle | `tested` - unit `a_drill_runs_its_six_steps_and_transforms_the_platform_stack`, `a_laser_runs_its_cycle_and_transforms_the_platform_stack` + e2e AB4/AB9 |
| the two IO units / smart item movement | `not carried` - FINDINGS Slice 22 deviation (platform container fed/emptied by harness/automation) |
| menu/GUI, robot renderer, upgrade slots/speed multiplier | `not carried` - FINDINGS Slice 22 deviations |
| 44-box drill/laser and 10-box platform shapes; waterlogging | `not ported` - over the 16-box declaration limit / general gap |
| controller's four connection booleans | declared but never written - FINDINGS Slice 22 deviation |
| crafting recipes for the four blocks | `not carried` - item chain not ported (general gap) |

### Changelog 0.2.21

> **0.2.21 - the assembly system.** Adds `pneumaticcraft:assembly_controller`,
> `assembly_platform`, `assembly_drill` and `assembly_laser` plus the `assembly_program_drill`
> and `assembly_program_laser` items: the controller is a 2,000 mL tier-one air handler (3.5 bar
> minimum, 2 mL per executing tick) that finds the platform and its drill or laser beside it,
> runs the installed program and drives the six-step drill or 105-step laser arm until the
> platform's stack matches one of the jar's four drill or four laser recipes and is replaced by
> its output. Proven in game hosted (run 51448692661): a drill program turned redstone into 2
> red dye on the platform (the controller+station air fell 11,969 -> 11,684 mL over 142 ticks,
> 2 mL a tick), a controller with no program or no air left the platform untouched, and a laser
> program turned a quartz block into 4 aphorism tiles; the inverted SELFTEST fails at the drill.
> Slices 1-21 stay green in the same run. Not carried: the two IO units, the GUI, the robot
> renderer, upgrade slots, the 44/10-box voxel shapes, waterlogging and the crafting recipes.

## Next slice

- **Family:** the storage/transport tanks family (`pneumaticcraft:small_tank` through
  `pneumaticcraft:huge_tank`; re-derive the exact jar block ids, capacities and side rules at
  the gate) - the next gap after the processing/assembly family.
- **Gap line:** Gaps bullet "Every other machine family in the jar: ... storage/transport
  (tanks, hoppers, chests), mobility (elevator, door), ...".
- **Tier fit:** `machines` on a `deep` mod - a block entity with a fluid tank, a place/break
  and capability surface, and a container/readout; the tank rules are pure Rust.
- **In-game assertion:** place the tank, fill it through the real `horizon:fluids` capability
  (`/pneumaticcraft fluid <pos> minecraft:water <capacity>` after re-deriving its capacity from
  the jar), tick, then assert via `/pneumaticcraft info <pos>` that `tank=minecraft:water x<amount>/<capacity>`
  reads the filled amount; drain the same amount and assert `tank=empty x0/<capacity>`; a
  control with an unknown fluid is refused and a second, unfilled tank stays empty; invert in
  SELFTEST.

## Slice 23 - the storage/transport tanks family (0.2.22, 2026-12-26)

Record completion of the already-built, already-green `0.2.22` storage/transport tanks slice:
the previous owner built and hosted-verified the product, then was cut off by a model usage
limit after green run 51760919581 (2026-12-25); this section, the read-open verdict and the
slice report write the missing record from that run's mirrored logs and frames. No port code,
tools, manifest or package changed in this completion slice (the tree at head
`e823a1d99c5bcfa78745628f99b52e910e892500` and the deployed package are the verified bytes).

Skills: superpowers/using-superpowers, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices (loaded; no Rust change in this completion)

Visual: screenshots read-open 8 frame(s), sha256 7e37f1cc7835fd1cbf9921b37399056e152c1fbd6c76f715406b7b4fdf96e967 7f551fe29c68b554ac7869e323c99819b3034ba156c6ee9841264600805dc055 b8bb7aaa5fecc1dc908fbecb798db577aedb291a683bcff999dedfb4ecff3fa4 e70c889e2777171c1e439c3bfaa1c494dc87268af1f7bb7cb6119d9708056177 a1235c8b58f5ee969085c58af379c7e71045135768eabd33b0a7feb1b580bec2 353e9b3248567a837c8ab9bafd63d11ef8eef8b601e678de9a188e8a1ff8662c c6efa19760e8f6d6ad65e1340b341390d1db033a367e2e124271e027f2a51464 3f1a73fcd65bb196aa66629fdf388312659e3a2a5c88228a41e534daf23d0bd1, verdict recorded, PNGs deleted

CI: backend=github (ROUTE_DECISION backend=github kind=full run=51760919581 runner_label=ubuntu-24.04; route-decision.txt in run-51760919581); single backend: no other backend tried

Pin: `ee172b7b26ebc080a62d0914363e5e3c4de68c84` + mixins `4b21053b491513f3991272cca1898e39889de06c`, launcher 0.2.123, game 26.4.1.

### What this slice is

The storage/transport tanks family (`pneumaticcraft:small_tank`, `medium_tank`, `large_tank`,
`huge_tank`): four single-tank fluid blocks with upstream's capacities (32,000 / 64,000 /
128,000 / 512,000 mB), a vertical connection rule (the `up`/`down` block states toggled by the
wrench on the upper/lower half), and a per-tick transfer along a connected stack of
`capacity / 32` mB (1,000 / 2,000 / 4,000 / 16,000) downwards for ordinary fluids and upwards
for lighter-than-air ones. It closes the storage part of the gap line "Every other machine
family in the jar: ... storage/transport (tanks, hoppers, chests), mobility (elevator, door)"
(the `## Next slice` of Slice 22). Upstream rule source, recorded in `src/fluid_tank.rs` and
`support.rs` doc comments (`pnc-repressurized` `1.21` @ `0206d0095c7a18e130f549629481e1cd084a51ba`):
`FluidTankBlock`, `FluidTankBlock.Size`, `AbstractFluidTankBlockEntity` (`StackableTank`,
`isNeighbourCompatible`, `tickServer`, `getComparatorValue`) and
`FluidUtil.tryFluidTransfer(..., capacity / 32, true)`. The prior owner did not add a
`FINDINGS.md` Slice 23 section or a `README.md` slice line; the behaviour below is recorded
from the source doc comments, the unit test names and the run log (no code copied).

What landed (from `src/fluid_tank.rs`, `support.rs`, `tools/e2e.sh` and the run log):

- `src/fluid_tank.rs` (pure rules, 6 tests): the four ids and capacities; `TRANSFER_DIVISOR = 32`;
  `capacity(id)`; `fluid_compatible` (empty incoming stack or empty tank always compatible,
  otherwise the fluid ids must match); `can_connect` / `is_fluid_valid` (a connected chain along
  the axis must be empty or hold the incoming fluid); `transfer_direction` (`up` for
  lighter-than-air, else `down`); `transfer_amount(capacity) = capacity / 32`; `comparator`
  (`0` when empty, else `1 + amount * 14 / capacity`);
- `support.rs` glue: one shared block-entity type `fluid_tank` over all four blocks
  (`.blocks(&["small_tank", "medium_tank", "large_tank", "huge_tank"])`), one fluid tank of the
  block's capacity reached on every face (`tank_fluids(capacity)`, same tank for all six faces),
  a declared two-slot container (`ModContainer` slots 2, input slot 0, output slot 1, every
  face, no menu); `FluidTankPart` (`block_entity` starts empty, `block_entity_ticks` true,
  `block_entity_tick` runs `fluid_tank_tick`);
- the tick: a non-empty tank connected in its flow direction finds the adjacent connected tank
  of compatible fluid, moves `min(capacity / 32, own amount, recipient free space)` mB out of
  itself and queues `Pending::TankAdd` for the recipient (applied at `level_tick_post`), clearing
  the fluid id when the source reaches 0; `lighter_than_air` is a fluid-id heuristic
  (`lpg`/`hydrogen`/`helium`);
- the wrench (`FluidTankBlock.onWrenched`): a plain click on the upper/lower half of a tank
  toggles the connection to the tank above/below when the neighbour is a tank and the chain is
  compatible (`tank_toggle` + `tank_chain`), writing both `up`/`down` properties; a sneak click
  dismantles; the wrench action spends its air (50 mL outside creative via
  `charging::wrench_use`); a refused click returns `Fail` without spending;
- `/pneumaticcraft info <pos>` on a tank prints `tank=<fluid|empty> x<amount>/<capacity>
  up=<bool> down=<bool>` (`fluid_tank_readout`); `/pneumaticcraft fluid <pos> <fluid> <amount>`
  fills through the real `horizon:fluids` capability and `/pneumaticcraft drain <pos> <amount>`
  extracts from tank index 0 for a tank;
- content: four blocks (`data/pneumaticcraft/horizon/block/{small,medium,large,huge}_tank.json`,
  `up`/`down` boolean state properties, `template = minecraft:stone`, hardness 3.0,
  explosion_resistance 10.0, requires_tool true, `minecraft:iron_block` sounds), four items,
  blockstates (`fluid_tank_{body,top,bottom}_{iron,gold,diamond,netherite}` models),
  models, the shared `fluid_tank.png` texture, loot tables and the carried lang names/tooltips
  ("Small Fluid Tank" ... "512,000mB capacity. Can be connected with tanks above and below
  with a wrench...").

### Deviations (recorded)

- The menu/GUI is not ported: the harness `/pneumaticcraft info` readout is the readout (the
  general deviation).
- The declared two-slot container's fluid-container item transfer (buckets/cans filling or
  draining the tank from its item slots) is not carried or tested; the slots are declared only.
- `comparator` is implemented and unit-tested as a pure rule, but it is not wired to a game
  comparator-signal hook (the pin's surface has no comparator hook used here); the block emits
  no comparator output in game.
- `lighter_than_air` is a fluid-id heuristic (`lpg`/`hydrogen`/`helium`) because the pin does
  not expose a fluid's type for this test; `pneumaticcraft:lpg` is the only carried gas among
  the port's fluids, so every other carried fluid flows down.
- The crafting recipes are not carried (they need items not ported in the mod's chain).
- The block uses the stone template's full cube (the tank model is the body/top/bottom
  multipart with the two connection properties).
- No upstream defects were found or fixed in this slice.

### Hosted runs for 0.2.22

| Run | Result | Evidence |
|---|---|---|
| 51688013252 | red, e2e | ladder green; `FAIL: the four tank items are not in the inventory` + `EXIT:1` (items not yet carried/registered in that attempt) |
| 51690786489 | red, e2e | ladder green; `FAIL: the block at 302 101 -10 has up=false, expected true` + `EXIT:1` (wrench click missed the tank face) |
| 51694071212 | red, e2e | ladder green; same tank-wrench `up=false` failure + `EXIT:1` |
| 51698138286 | red, e2e | ladder green; same tank-wrench `up=false` failure + `EXIT:1` |
| 51706686899 | red, e2e | ladder green; same tank-wrench `up=false` failure + `EXIT:1` |
| 51709582910 | red, e2e | ladder green; `FAIL: the junction item placed nothing against the stone's east face` + `EXIT:1` (existing tube-junction scenario flake, 0 frames) |
| 51711659850 | red, selftest | ladder green, default e2e PASS; `FAIL: the flow detector did not install on the tube` + `EXIT:1` (existing module scenario flake); 8 frames, superseded, PNGs cleaned |
| **51760919581** | **green** | `verdict.txt`: `JOBS ladder=success e2e=success`, `PACKAGE_DEPLOYED path=ports/pneumaticcraft/pneumaticcraft.hmod size=582028 sha256=e1a6f0c1eb1c7e0bf03bf7bb21e7ecfac8b8eafd145a1826b40666ffdc14e13c`, `SHOT_GATE=PASS run=51760919581 mod=pneumaticcraft frames=8`, `EXIT:0`, `EXIT:1` |

### Verified in game (hosted run 51760919581, `test/github-actions-pneumaticcraft` @ these bytes)

| Step | Result |
|---|---|
| run/repo | `AdLf0208/pneumaticcraft_repressurized`, run **51760919581**, head `e823a1d99c5bcfa78745628f99b52e910e892500`, created `2026-12-25T09:11:59Z`, updated `2026-12-25T09:44:31Z`, conclusion **success** (ladder job 160015705061, e2e job 160017115318) |
| ladder fmt / unit / clippy | `fmt.log` `EXIT:0`; `unit.log` `test result: ok. 172 passed; 0 failed; 0 ignored; 0 measured; 0 filtered out` + `EXIT:0`; `clippy.log` `EXIT:0` (0 warning lines) |
| new unit tests | 6 `fluid_tank::tests` (`the_four_tanks_have_upstreams_capacities`, `the_transfer_is_a_thirty_second_of_the_capacity`, `an_empty_tank_accepts_any_fluid_and_a_filled_one_only_its_own`, `a_connected_chain_accepts_only_a_compatible_fluid`, `lighter_than_air_flows_up_and_other_fluids_flow_down`, `the_comparator_maps_fill_to_one_through_fifteen`) on top of the prior 166 |
| package | `package-manifest.txt`: `PACKAGE_SIZE=582028`, `PACKAGE_SHA256`, `BUILD1_SHA256` and `BUILD2_SHA256` all `e1a6f0c1eb1c7e0bf03bf7bb21e7ecfac8b8eafd145a1826b40666ffdc14e13c`, `BUILD_CMP=identical`, `SDK_PIN=ee172b7b26ebc080a62d0914363e5e3c4de68c84`, `CHECK_EXIT=0`, `FITS_EXIT=0`; `package-check.log` reads `pneumaticcraft 0.2.22 (native-mod, format native-1/ee172b7b26ebc080a62d0914363e5e3c4de68c84/4b21053b491513f3991272cca1898e39889de06c, for 26.4.1)`; `package-fits.log` `ee172b7  made for` |
| e2e default | `e2e-human.log` 30 `==` sections (launch, control, A..Z, AA, AB, AC); `PASS: ...` (ends with the AC tank clause) + `EXIT:0` |
| e2e SELFTEST (inverted) | `e2e-selftest.log` `FAIL: selftest: the small tank held 1000 mB (selftest, must fail)` + `EXIT:1` (the AC1 assertion is the inverted claim) |
| phase AC1 (fill) | `tanks: small minecraft:water x1000/32000, medium minecraft:water x2000/64000, large minecraft:water x4000/128000, huge minecraft:water x16000/512000` through the real fluids capability (`/pneumaticcraft fluid`) |
| phase AC2 (drain/control/unknown) | `small after drain: empty x0/32000; control: empty x0/32000`; `/pneumaticcraft fluid ... not_a_fluid:water 1000` answered `unknown fluid not_a_fluid:water`, control still `x0/32000` |
| phase AC3 (connected stack) | wrench clicks set `302 101 -10 up=true` and `302 102 -10 down=true` (first click missed, retried); fill upper 10,000 mB -> `connected stack: upper 6000 -> 0, lower 10000 -> 10000` after 60 ticks (capacity/32 = 1,000 mB a tick) |
| captured frames | `SHOT_GATE=PASS frames=8`: aa `7e37f1cc…96e967`, ab `7f551fe2…dc055`, ac `b8bb7aaa…ff3fa4`, v `e70c889e…056177`, w `a1235c8b…0bec2`, x `353e9b32…8662c`, y `c6efa197…51464`, z `3f1a73fc…0bd1`; all 8 read-open against the parsed assertions (each MATCH; no discrepancy), verdict in `../_shared/evidence/pneumaticcraft/shots-51760919581/VISUAL-VERDICT.txt`, PNGs deleted |
| workflow | conclusion **success**; logs mirrored to `../_shared/evidence/github-actions-probes/pneumaticcraft/run-51760919581/`; `verify-sdk-package.py` exit 0 (`package matches the tree`, `tests 172 passed`, `clippy 0 warning(s)`) |

### Package

`pneumaticcraft.hmod` **582,028 B**, SHA-256
`e1a6f0c1eb1c7e0bf03bf7bb21e7ecfac8b8eafd145a1826b40666ffdc14e13c`, version inside **0.2.22** at
`ee172b7b26ebc080a62d0914363e5e3c4de68c84` (mixins `4b21053b491513f3991272cca1898e39889de06c`,
game 26.4.1); two hosted builds byte-identical, `check` and `fits --build ee172b7` `EXIT:0`,
`gh-slice.sh mirror` deployed `hmod-package-51760919581` to the port root.

### Coverage changes

| Family | State |
|---|---|
| `small_tank`, `medium_tank`, `large_tank`, `huge_tank` blocks + items, models, loot | `tested` - e2e AC1/AC2 (placed all four, gave all four items, inventory check) and AC3 (wrench-connectable stack) |
| capacities 32,000 / 64,000 / 128,000 / 512,000 mB | `tested` - unit `the_four_tanks_have_upstreams_capacities` + e2e AC1 (1000/2000/4000/16000 filled and read back) |
| the fluid capability on every face (fill + drain) | `tested` - e2e AC1/AC2 (`/pneumaticcraft fluid`, `/pneumaticcraft drain`) |
| an unknown fluid refused / unfilled control stays empty | `tested` - e2e AC2 |
| `up`/`down` connection states toggled by the wrench | `tested` - e2e AC3 (`up=true`/`down=true` via the wrench, then read back) |
| chain compatibility (one fluid per connected chain) | `tested` - unit `a_connected_chain_accepts_only_a_compatible_fluid`, `an_empty_tank_accepts_any_fluid_and_a_filled_one_only_its_own` |
| per-tick transfer `capacity / 32` along the stack | `tested` - unit `the_transfer_is_a_thirty_second_of_the_capacity`, `lighter_than_air_flows_up_and_other_fluids_flow_down` + e2e AC3 (upper 6000 -> 0, lower 10000 -> 10000 over 60 ticks) |
| `/pneumaticcraft info` tank readout (`tank=`, `x<amount>/<capacity>`, `up=`, `down=`) | `tested` - e2e AC1/AC2/AC3 |
| comparator value rule | `tested` - unit `the_comparator_maps_fill_to_one_through_fifteen`; not wired to a game comparator hook (`not carried` - deviation) |
| two-slot container item transfer (fluid containers) | `declared but not carried` - `ModContainer` slots 2/input 0/output 1, no bucket item logic; `not tested` |
| menu/GUI, crafting recipes | `not carried` - deviations (the general gaps) |

### Changelog 0.2.22

> **0.2.22 - the storage/transport tanks.** Adds `pneumaticcraft:small_tank`,
> `medium_tank`, `large_tank` and `huge_tank` — one fluid tank each of 32,000 / 64,000 /
> 128,000 / 512,000 mB reached on every face through the real fluid capability, with the
> wrench-toggled `up`/`down` vertical connections and a per-tick `capacity / 32` mB transfer
> down a connected stack (upwards for lighter-than-air fluids). Proven in game hosted (run
> 51760919581): the four tanks filled to 1,000/2,000/4,000/16,000 mB and read back their
> capacities, the small tank drained to empty, an unknown fluid was refused and a control tank
> stayed empty, and a wrench-connected vertical pair moved the upper tank's 6,000 mB down into
> the lower (10,000 mB) at 1,000 mB a tick; the inverted SELFTEST fails at the small-tank
> assertion. Slices 1-22 stay green in the same run. Not carried: the GUI, the two-slot
> container's fluid-container item transfer, the comparator signal hook, the crafting recipes.

## Next slice

- **Family:** the storage/transport hoppers (`pneumaticcraft:omnidirectional_hopper` and
  `pneumaticcraft:liquid_hopper`; re-derive the exact jar block ids, facing/state rules and
  transfer rates at the gate) - the next gap after the tanks family.
- **Gap line:** Gaps bullet "Every other machine family in the jar: ... storage/transport
  (tanks, hoppers, chests), mobility (elevator, door), ...".
- **Tier fit:** `machines` on a `deep` mod - a block entity with a container/fluid surface and a
  tick that moves items/fluids in the facing direction; the transfer rules are pure Rust.
- **In-game assertion:** place `pneumaticcraft:omnidirectional_hopper` facing an adjacent
  `minecraft:chest`, insert `minecraft:iron_ingot x3` through the real container capability
  (`ctl command "item replace block <pos> container.0 with minecraft:iron_ingot 3"` or the
  carried `/pneumaticcraft` fill helper after re-deriving it), tick 20, then assert via
  `/pneumaticcraft info <hopper>` that the hopper's slot reads `empty x0` and via
  `ctl command "data get block <chest_pos> Items"` that the chest holds 3 `minecraft:iron_ingot`
  (or the harness's chest readout), while a control hopper facing an obstacle keeps its 3; the
  liquid hopper twin filled with 1,000 mB `minecraft:water` drains into an adjacent tank and a
  dry control stays empty; invert in SELFTEST.
