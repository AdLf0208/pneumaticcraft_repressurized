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

CI: backend=sengi (ROUTE_DECISION backend=sengi kind=full runner_label=sengi-basic-4-ubuntu-2404); first tried github -> failed: harness click flakes at P6/P4/L3/M/N (runs 50082504792, 50074327690, 50076103635); fallback sengi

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

Green: **run 50092127974** (`test/github-actions-pneumaticcraft` @ final bytes, conclusion **success**): fmt `EXIT:0`, **75 passed**, clippy `-D warnings` clean, package built twice byte-identical, `check`/`fits` `EXIT:0`, e2e `PASS` + `EXIT:0`, selftest `FAIL` + `EXIT:1`.

Runs before it, each fixed (all hosted):
- 50044839356 (github): Q1 read 0.0 bar - the Q tube at z=12 stood next to phase K's tube (`links=1`) and vented. Added the Q0 `info` assertion.
- 50059248873 (sengi): Q0 read 0.457 bar at the same spot - the coordinate collision proved by the new assertion; Q moved to z=-17.
- 50071707797 (buildpulse): P4's wrench click dispatched nothing - P4 retries.
- 50074327690 (buildpulse): L3's module install click flaked - `install_module` uses the server `/tp`, 10/20-tick waits and 4 attempts.
- 50076103635 (buildpulse): the manometer click refused `no face of block ... is visible from here` - a tube's outline is a small core, so phase Q clicks its top face from above.
- 50079230127 (sengi): the manometer read correctly but the assertion read the chat UI, which never shows a hook's feedback line - phase Q reads the game log (`ctl logs`) instead.
- 50082504792 (github): the default leg PASSED; the inverted leg failed at N-rider, where the dead end vents while the module is being installed - the tube is refilled after the install.
- 50089505903 (sengi): P6's junction placement dispatched nothing - the view is given two ticks to reach the server and the item slot is re-selected.
- 50067219213 (buildpulse) was cancelled by the orchestrator: its runner label (4x) is not configured.

### Verified in game (GH Actions run 50092127974, `test/github-actions-pneumaticcraft` @ final bytes)

| Step | Result |
|---|---|
| route | `ROUTE_DECISION backend=sengi kind=full run=50092127974 runner_label=sengi-basic-4-ubuntu-2404` (`ROUTE_RATIONALE` names Sengi third at 4 vCPU; GH-hosted at its 20-job limit) |
| ladder fmt / unit / clippy | `EXIT:0`; **75 passed**; clippy `-D warnings` clean |
| package | two builds `BUILD1_SHA256=BUILD2_SHA256=d3bf1466…027d0`; `check` `EXIT:0`; `fits` -> `7ec3f5b  made for` |
| e2e default | `PASS: … and a manometer reads a tube's pressure (2.0 bar, then 0.5 after emptying) over the tube's name and a dynamo's 0.3 bar, prints only the name of a plain stone block, and an empty hand prints nothing` + `EXIT:0` |
| e2e SELFTEST (inverted) | `FAIL: selftest: the manometer read the tube's pressure (selftest, must fail)` + `EXIT:1` |
| phase Q | tube `[312, 101, -17] air=2000 volume=1000 bar=2.000 links=0`: `Pressure Tube` + `Pressure: 2.0 bar`; emptied: `Pressure: 0.5 bar`; stone: `Stone` (no pressure); dynamo: `Pneumatic Dynamo` + `Pressure: 0.3 bar`; empty hand: the sentinel stays newest, no manometer line |
| workflow | conclusion success |
| screens | none: `--headless`, no `e2e-shots` artifact; no visual claim |

### Package

`pneumaticcraft.hmod` **295,894 B**, SHA-256
`d3bf146633177cb4a4c15c063e2f693f9a1e5723958c3035ddede5c782f027d0`, version inside **0.2.10** at
`7ec3f5b46c…`; the hosted workflow's two builds are byte-identical (`package-manifest.txt`),
`cargo horizon-mod check` and `fits --build 7ec3f5b` `EXIT:0`, and `gh-slice.sh mirror` deployed
the hosted artifact to the port root (`package-deployed.txt`).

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
