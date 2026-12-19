//! The package's glue: the block entity types and their declarations, the machine and tube
//! ticks, the neighbouring air handlers and the `/pneumaticcraft` harness commands.
//!
//! Every rule lives in [`crate::runtime`] (slice 1's FE/air pair, byte-identical to the retired
//! bundle's file) or [`crate::tubes`] (slice 2's network); this file reads the game, calls them
//! and writes the result back. Its tests pin what it *declares* (the two 100,000 FE buffers, the
//! tube block entity type over its three blocks), the saved compound's keys and types, the facing
//! rule that joins two machines, the `active` cadence, and the exact line `/pneumaticcraft info`
//! prints (the e2e parses it field by field).
//!
//! The retired `.hnmod` bundle read the game through `Game` and wrote a neighbour's compound
//! directly with `native_with_mod_block_entity`. Here a block entity's saved data is the
//! checked view the tick is handed (`event.entity.nbt`) for its **own** block, and a handle
//! (`host.block_entity(level, pos)` + `merge_data`) for a neighbour's: a ticked block entity is
//! out of the world for its own tick, so its own payload can only be written through the event.
use crate::charging;
use crate::flow;
use crate::gauge;
use crate::heat::{self, Exchanger};
use crate::junction::{self, Axis, Channel};
use crate::manometer;
use crate::overpressure::{self, Overpressure};
use crate::regulator;
use crate::runtime::{
    AMBIENT_TEMPERATURE, CRITICAL_PRESSURE, ENERGY_CAPACITY, FluxCompressor, PneumaticDynamo,
    VOLUME_FLUX_COMPRESSOR, VOLUME_PNEUMATIC_DYNAMO, disperse, harness_ceiling, heat_efficiency,
    leak, pressure,
};
use crate::safety_valve;
use crate::tubes::{
    Handler, Side, Sides, Tube, disperse_to_lower, tube_leak, tube_leaks, visual_sides,
};
use crate::wrench::rotated;
use mod_api::{
    self, BlockClick, BlockEntityEvent, BlockEntityPart, BlockEntityRef, BlockEntityTickEvent,
    BlockEntityTickReply, BlockEntityTicksEvent, BlockPart, BlockSignalEvent, BlockState,
    BlockUpdateFlags, Command, CommandArgumentValue, Compound, Direction, ENERGY,
    ExplosionInteraction, ExplosionSettings, Flow, GameMode, Hand, Host, HostBlockStates, HostSide,
    HostTransaction, Identifier, InteractionResult, InventoryTickEvent, IsSignalSourceEvent,
    ItemPart, ItemStack, LevelHost, LevelRef, LevelSide, LevelTicksHost, ModEnergyBuffer,
    NeighborChangedEvent, NeighbourUpdate, OnItemUseFirstEvent, PlayerRef, RandomSource, Registrar,
    RegistrationContext, RunModCommandEvent, ServerHost, StateForPlacementEvent, Tag, Text,
    UseItemEvent, UseItemOnEvent,
};
// Slice 12's names: the station's container and slot, and the held stack's in-place edit.
use mod_api::{
    ComponentId, ItemEntityRef, ItemPlace, ItemResource, ModContainer, UseWithoutItemEvent,
};

/// The flux compressor block and its item (`ModBlocks.FLUX_COMPRESSOR`).
pub(crate) const FLUX: &str = "pneumaticcraft:flux_compressor";
/// The pneumatic dynamo block and its item (`ModBlocks.PNEUMATIC_DYNAMO`).
pub(crate) const DYNAMO: &str = "pneumaticcraft:pneumatic_dynamo";

/// The flux compressor's block entity type, in this mod's namespace.
const FLUX_TYPE: &str = "flux_compressor";
/// The pneumatic dynamo's block entity type.
const DYNAMO_TYPE: &str = "pneumatic_dynamo";
/// The three tubes share one block entity type: the volume and the tier come from the block id,
/// which the type's tick reads at its own position.
const TUBE_TYPE: &str = "pressure_tube";
/// The block ids that type covers (`ModBlocks.PRESSURE_TUBE` and its two upgrades).
const TUBE_BLOCKS: [&str; 3] = [
    "pressure_tube",
    "reinforced_pressure_tube",
    "advanced_pressure_tube",
];
/// The tube junction block and item (`ModBlocks.TUBE_JUNCTION`): two independent crossing
/// air handlers in one block entity.
pub(crate) const JUNCTION: &str = "pneumaticcraft:tube_junction";
/// The junction's block entity type (`ModBlockEntityTypes.TUBE_JUNCTION`).
const JUNCTION_TYPE: &str = "tube_junction";
/// The heat pipe block and item (`ModBlocks.HEAT_PIPE`): a heat exchanger
/// connected to every adjacent heat handler.
pub(crate) const HEAT_PIPE: &str = "pneumaticcraft:heat_pipe";
/// The heat sink block and item (`ModBlocks.HEAT_SINK`): a heat exchanger
/// attached to the block it faces, venting to the air.
pub(crate) const HEAT_SINK: &str = "pneumaticcraft:heat_sink";
/// The heat pipe's block entity type.
const HEAT_PIPE_TYPE: &str = "heat_pipe";
/// The heat sink's block entity type.
const HEAT_SINK_TYPE: &str = "heat_sink";

/// The air handler's saved amount (`AirHandler.Air` upstream).
const KEY_AIR: &str = "air";
/// The junction's second air handler's saved amount (`TubeJunctionBlockEntity` saves
/// `tube2Handler` under `tube2`; this port's flat shape keeps it beside `air`).
const KEY_AIR2: &str = "air2";
/// The FE buffer's amount: the int the engine's energy capability reads for a mod block.
const KEY_ENERGY: &str = "energy";
/// The heat exchanger's saved temperature, kelvin.
const KEY_TEMPERATURE: &str = "temperature";
/// The flux compressor's last 5-tick air rate (upstream's transient `airPerTick` field, kept so
/// the rate survives between ticks); the dynamo's last 20-tick one, as an int.
const KEY_AIR_RATE: &str = "air_rate";
/// The machine's last rate in FE a tick (`rfPerTick`).
const KEY_FE_RATE: &str = "fe_rate";
/// The whole-millibucket carry (upstream's transient `airBuffer`).
const KEY_AIR_BUFFER: &str = "air_buffer";
/// The tubes' wrench-closed sides, as a bitmask int (`PressureTubeBlockEntity.sidesClosed`
/// upstream; this port's flat shape keeps the same bits, [`Sides::to_bits`]).
const KEY_CLOSED_SIDES: &str = "closed_sides";
/// The air at the end of the previous handler tick (upstream's transient `prevAir` field): the
/// overpressure check fires only when the handler gained air since then. Upstream keeps it in
/// memory; this port rebuilds its block entity from the compound every tick, so it saves it
/// (the same reason `air_rate` is saved).
const KEY_PREV_AIR: &str = "prev_air";
/// The junction's second handler's previous air (each `MachineAirHandler` keeps its own
/// `prevAir`).
const KEY_PREV_AIR2: &str = "prev_air2";
/// The saved block entity data component: vanilla's `TypedEntityData` on an item, applied
/// when the item is placed (`BlockItem.updateCustomBlockEntityTag`).
const BLOCK_ENTITY_DATA: &str = "minecraft:block_entity_data";
/// The safety-valve tube module item (`ModItems.SAFETY_TUBE_MODULE`).
pub(crate) const SAFETY_VALVE: &str = "pneumaticcraft:safety_tube_module";
/// The pressure-gauge tube module item (`ModItems.PRESSURE_GAUGE_MODULE`).
pub(crate) const PRESSURE_GAUGE: &str = "pneumaticcraft:pressure_gauge_module";
/// The regulator tube module item (`ModItems.REGULATOR_TUBE_MODULE`).
pub(crate) const REGULATOR: &str = "pneumaticcraft:regulator_tube_module";
/// The flow-detector tube module item (`ModItems.FLOW_DETECTOR_MODULE`).
pub(crate) const FLOW_DETECTOR: &str = "pneumaticcraft:flow_detector_module";
/// The manometer item (`ModItems.MANOMETER`): the handheld gauge that reads a block's pressure.
pub(crate) const MANOMETER: &str = "pneumaticcraft:manometer";
/// The charging station block and item (`ModBlocks.CHARGING_STATION`): the first machine that
/// charges another item from its own air.
pub(crate) const CHARGING_STATION: &str = "pneumaticcraft:charging_station";
/// The charging station's block entity type.
const CHARGING_STATION_TYPE: &str = "charging_station";
/// The air canister item (`ModItems.AIR_CANISTER`): a portable air handler.
pub(crate) const AIR_CANISTER: &str = "pneumaticcraft:air_canister";
/// Upstream's registered item component (`ModDataComponents.AIR`). This port cannot register
/// a component of its own, so the value rides vanilla's [`CUSTOM_DATA`] under the same id.
const ITEM_AIR: &str = "pneumaticcraft:air";
/// Upstream's `ModDataComponents.CHARGING_MODE`, likewise on [`CUSTOM_DATA`].
const ITEM_CHARGE_MODE: &str = "pneumaticcraft:charging_mode";
/// The vanilla component a mod's own item data rides when it has no registered component.
const CUSTOM_DATA: &str = "minecraft:custom_data";
/// The charging station's one charge slot (`CHARGE_INVENTORY_INDEX`).
const CHARGE_SLOT: u32 = 0;
/// The first of the station's four upgrade slots: upstream's upgrade handler sits beside
/// the charge slot, and this port keeps both in the one container.
const UPGRADE_SLOT_START: u32 = 1;
/// The station's upgrade slot count (`ChargingStationBlockEntity`'s constructor passes 4).
const UPGRADE_SLOTS: u32 = 4;
/// The speed upgrade item (`ModUpgrades.SPEED`): each one multiplies a machine's speed.
pub(crate) const SPEED_UPGRADE: &str = "pneumaticcraft:speed_upgrade";
/// The dispenser upgrade item (`ModUpgrades.DISPENSER`): with one in an upgrade slot the
/// charging station charges the air items on the block above it.
pub(crate) const DISPENSER_UPGRADE: &str = "pneumaticcraft:dispenser_upgrade";
/// The tube sides carrying a safety valve, as a bitmask int (`PressureTubeBlockEntity`'s
/// module map, one module per side; this port has one set per module type).
const KEY_SAFETY_VALVE_SIDES: &str = "safety_valve_sides";
/// The tube sides carrying a pressure gauge, as a bitmask int.
const KEY_GAUGE_SIDES: &str = "pressure_gauge_sides";
/// The tube sides carrying a regulator, as a bitmask int (upstream allows one inline module).
const KEY_REGULATOR_SIDES: &str = "regulator_sides";
/// The tube sides carrying a flow detector, as a bitmask int (inline too: one per tube).
const KEY_FLOW_DETECTOR_SIDES: &str = "flow_detector_sides";
/// Whether the safety valve vented at the end of the previous tick (upstream's in-memory
/// `safetyLeaking`; saved for the same reason as `prev_air`).
const KEY_SAFETY_LEAKING: &str = "safety_leaking";
/// The pneumatic wrench item (`ModItems.PNEUMATIC_WRENCH`): right-clicking a tube with it
/// toggles the clicked side open/closed, as upstream's tooltip spells out; sneak-clicking
/// any PneumaticCraft block dismantles it.
pub(crate) const WRENCH: &str = "pneumaticcraft:pneumatic_wrench";
/// Upstream's block state (`PNCBlockStateProperties.ACTIVE`).
const PROP_ACTIVE: &str = "active";
/// Upstream's `directionProperty()`.
const PROP_FACING: &str = "facing";
/// The charging station's charge pad (`ChargingStationBlock.CHARGE_PAD`): true while a
/// dispenser upgrade is installed.
const PROP_CHARGE_PAD: &str = "charge_pad";
/// The junction's block state axis (`BlockStateProperties.AXIS`): the one axis no side
/// connects through.
const PROP_AXIS: &str = "axis";

/// Which slice-1 machine a block or a part belongs to.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) enum Kind {
    Flux,
    Dynamo,
}

impl Kind {
    /// The machine a block id is, or `None` for anything else.
    pub(crate) fn of(id: &str) -> Option<Self> {
        match id {
            FLUX => Some(Self::Flux),
            DYNAMO => Some(Self::Dynamo),
            _ => None,
        }
    }

    /// The air handler's volume (`PneumaticValues.VOLUME_*`).
    pub(crate) fn volume(self) -> i32 {
        match self {
            Self::Flux => VOLUME_FLUX_COMPRESSOR,
            Self::Dynamo => VOLUME_PNEUMATIC_DYNAMO,
        }
    }

    /// The facing a machine has before anything sets the property: the block's default state.
    /// Both blocks declare `facing` with `north` as the default; a dynamo's coil is placed
    /// against the clicked face, and `north` is where 0.1.0's harness always saw it start.
    pub(crate) fn default_facing(self) -> Direction {
        match self {
            Self::Flux => Direction::North,
            Self::Dynamo => Direction::Up,
        }
    }

    /// Upstream's `ACTIVE` refresh cadence: `& 0x7` and `& 0xf`.
    pub(crate) fn active_mask(self) -> u64 {
        match self {
            Self::Flux => 0x7,
            Self::Dynamo => 0xf,
        }
    }

    /// The machine's heat exchanger thermal capacity (`FluxCompressorBlockEntity`
    /// sets 100; the dynamo keeps the registry default 1).
    pub(crate) fn heat_capacity(self) -> f64 {
        match self {
            Self::Flux => crate::runtime::COMPRESSOR_HEAT_CAPACITY,
            Self::Dynamo => crate::runtime::DYNAMO_HEAT_CAPACITY,
        }
    }
}

use std::sync::Mutex;

/// One write to a handler, held until the level's block entities have ticked.
///
/// A block entity's tick is handed the compound it started the tick with and writes it back when
/// the tick ends, so a write to it made *during* a tick is overwritten by that write-back:
/// upstream never has the problem because its handlers are live objects. Everything this mod
/// writes to another handler — a dispersion send, and the harness's `air`/`energy` setters — is
/// therefore queued here and applied in [`apply_pending`], after the tick pass, as a delta on the
/// handler's *current* air (which also makes two senders to one handler additive).
enum Pending {
    /// Add `air` mL to the handler at `pos`, under `key` (the junction has two handlers
    /// saved under different keys): the sender already took it out of its own.
    Send {
        level: LevelRef,
        pos: [i32; 3],
        key: &'static str,
        air: i32,
    },
    /// Set the handler's air (the harness's `/pneumaticcraft air`, already clamped).
    SetAir {
        level: LevelRef,
        pos: [i32; 3],
        air: i32,
    },
    /// Set the machine's FE buffer (the harness's `/pneumaticcraft energy`, already clamped).
    SetEnergy {
        level: LevelRef,
        pos: [i32; 3],
        energy: i32,
    },
    /// Add `delta` kelvin to the heat exchanger at `pos` (a heat exchange's
    /// other half; the sender already took it out of its own temperature).
    Heat {
        level: LevelRef,
        pos: [i32; 3],
        delta: f64,
    },
}

static PENDING: Mutex<Vec<Pending>> = Mutex::new(Vec::new());

fn queue(pending: Pending) {
    if let Ok(mut queue) = PENDING.lock() {
        queue.push(pending);
    }
}

/// Queue `air` mL for the handler at `pos`, under its saved `key`.
fn send_air(level: LevelRef, pos: [i32; 3], key: &'static str, air: i32) {
    if air > 0 {
        queue(Pending::Send {
            level,
            pos,
            key,
            air,
        });
    }
}

/// Queue `delta` kelvin for the heat exchanger at `pos`.
fn send_heat(level: LevelRef, pos: [i32; 3], delta: f64) {
    if delta != 0.0 {
        queue(Pending::Heat { level, pos, delta });
    }
}

/// `level_tick_post`: apply this level's queued writes, in the order they were made.
///
/// Entries for another level stay queued for that level's own post-tick; entries whose level is
/// no longer open are dropped (their handlers are unreachable, as they are upstream when a level
/// unloads mid-tick).
pub(crate) fn apply_pending(side: mod_api::HostSide<'_>, level: LevelRef) {
    let mod_api::HostSide::Server(host) = side else {
        return;
    };
    let Ok(mut queue) = PENDING.lock() else {
        return;
    };
    let pending = std::mem::take(&mut *queue);
    let open = host.levels().list_levels();
    for entry in pending {
        let at = match &entry {
            Pending::Send { level, pos, .. }
            | Pending::SetAir { level, pos, .. }
            | Pending::SetEnergy { level, pos, .. }
            | Pending::Heat { level, pos, .. } => (*level, *pos),
        };
        if at.0 != level {
            if open.contains(&at.0) {
                queue.push(entry);
            }
            continue;
        }
        let Some(entity) = host.block_entity(level, at.1) else {
            continue;
        };
        let mut patch = Compound::new();
        match entry {
            Pending::Send { key, air, .. } => {
                let current = read_int(&entity.data(&*host).unwrap_or_default(), key);
                write_int(&mut patch, key, current.saturating_add(air));
            }
            Pending::SetAir { air, .. } => write_int(&mut patch, KEY_AIR, air),
            Pending::SetEnergy { energy, .. } => write_int(&mut patch, KEY_ENERGY, energy),
            Pending::Heat { delta, .. } => {
                let current =
                    read_double(&entity.data(&*host).unwrap_or_default(), KEY_TEMPERATURE)
                        .unwrap_or(AMBIENT_TEMPERATURE);
                write_double(
                    &mut patch,
                    KEY_TEMPERATURE,
                    (current + delta).clamp(0.0, heat::MAX_TEMPERATURE),
                );
            }
        }
        let _ = entity.merge_data(host, patch);
    }
}

/// The two tube module types this port carries: one item, one saved side set and one behaviour
/// each (upstream keeps whichever module was installed per side in one map).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Module {
    SafetyValve,
    PressureGauge,
    Regulator,
    FlowDetector,
}

impl Module {
    /// Every module type, in the order the detach search and the readout walk them.
    const ALL: [Self; 4] = [
        Self::SafetyValve,
        Self::PressureGauge,
        Self::Regulator,
        Self::FlowDetector,
    ];

    /// The module an item id is, or `None` for another item.
    fn of(item: &str) -> Option<Self> {
        match item {
            SAFETY_VALVE => Some(Self::SafetyValve),
            PRESSURE_GAUGE => Some(Self::PressureGauge),
            REGULATOR => Some(Self::Regulator),
            FLOW_DETECTOR => Some(Self::FlowDetector),
            _ => None,
        }
    }

    /// Its item id.
    fn item(self) -> &'static str {
        match self {
            Self::SafetyValve => SAFETY_VALVE,
            Self::PressureGauge => PRESSURE_GAUGE,
            Self::Regulator => REGULATOR,
            Self::FlowDetector => FLOW_DETECTOR,
        }
    }

    /// The compound key its sides are saved under.
    fn key(self) -> &'static str {
        match self {
            Self::SafetyValve => KEY_SAFETY_VALVE_SIDES,
            Self::PressureGauge => KEY_GAUGE_SIDES,
            Self::Regulator => KEY_REGULATOR_SIDES,
            Self::FlowDetector => KEY_FLOW_DETECTOR_SIDES,
        }
    }

    /// The name its feedback lines use.
    fn name(self) -> &'static str {
        match self {
            Self::SafetyValve => "safety valve",
            Self::PressureGauge => "pressure gauge",
            Self::Regulator => "regulator",
            Self::FlowDetector => "flow detector",
        }
    }

    /// Whether it sits in the tube's line (`AbstractTubeModule.isInline`): the regulator and
    /// the flow detector do, the safety valve and the gauge do not.
    fn is_inline(self) -> bool {
        matches!(self, Self::Regulator | Self::FlowDetector)
    }
}

/// One module family's published redstone: the sides carrying it and the level it emits.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
struct ModuleReading {
    sides: u8,
    level: i32,
}

/// What a tube's emitting modules last published, one reading per family (the gauge is a
/// stub module, the flow detector inline; upstream keeps one level per installed module).
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
struct ModuleReadings {
    gauge: ModuleReading,
    flow: ModuleReading,
}

/// The published table's key: the dimension id and the tube's position.
type ModuleKey = (String, [i32; 3]);

/// What the tube ticks last computed for `block_signal`, which is handed no level handle and
/// no block entity: `(dimension id, pos)` -> the emitting modules' readings. The tube's own
/// tick publishes it, the way `morered` publishes its wire power, and the signal hooks read
/// it back from a `&dyn LevelHost`.
static MODULE_SIGNALS: Mutex<Vec<(ModuleKey, ModuleReadings)>> = Mutex::new(Vec::new());

/// Publish a tube's module readings; true when what a side reads changed (or is new).
fn publish_signals(dimension: &str, pos: [i32; 3], readings: ModuleReadings) -> bool {
    let Ok(mut table) = MODULE_SIGNALS.lock() else {
        return false;
    };
    if let Some((_, entry)) = table
        .iter_mut()
        .find(|(at, _)| at.0 == dimension && at.1 == pos)
    {
        let changed = *entry != readings;
        *entry = readings;
        changed
    } else {
        table.push(((dimension.to_owned(), pos), readings));
        true
    }
}

/// Drop one module family's published reading (its module was detached).
fn forget_module(dimension: &str, pos: [i32; 3], module: Module) {
    let Ok(mut table) = MODULE_SIGNALS.lock() else {
        return;
    };
    let Some((_, readings)) = table
        .iter_mut()
        .find(|(at, _)| at.0 == dimension && at.1 == pos)
    else {
        return;
    };
    match module {
        Module::PressureGauge => readings.gauge = ModuleReading::default(),
        Module::FlowDetector => readings.flow = ModuleReading::default(),
        Module::SafetyValve | Module::Regulator => {}
    }
}

/// Drop a tube's published readings (the tube was dismantled).
fn forget_signals(dimension: &str, pos: [i32; 3]) {
    if let Ok(mut table) = MODULE_SIGNALS.lock() {
        table.retain(|(at, _)| !(at.0 == dimension && at.1 == pos));
    }
}

/// The readings a tube last published.
fn signals_at(dimension: &str, pos: [i32; 3]) -> ModuleReadings {
    MODULE_SIGNALS
        .lock()
        .ok()
        .and_then(|table| {
            table
                .iter()
                .find(|(at, _)| at.0 == dimension && at.1 == pos)
                .map(|(_, readings)| *readings)
        })
        .unwrap_or_default()
}

/// The published redstone table's key: the dimension id and the tube's position.
type RedstoneKey = (String, [i32; 3]);

/// The best redstone signal each tube last received: key -> 0..15.
///
/// The regulator's threshold reads it, and only a `neighbor_changed` hook is handed a
/// host with the signal reads (`LevelTicksHost`), so that hook publishes here and the
/// tube's own tick reads it back. Same pattern as [`MODULE_SIGNALS`], the other direction.
static REDSTONE_LEVELS: Mutex<Vec<(RedstoneKey, i32)>> = Mutex::new(Vec::new());

/// Record the signal a tube receives now, clamped to 0..15.
fn publish_redstone(dimension: &str, pos: [i32; 3], level: i32) {
    let Ok(mut table) = REDSTONE_LEVELS.lock() else {
        return;
    };
    let level = level.clamp(0, 15);
    if let Some((_, entry)) = table
        .iter_mut()
        .find(|(at, _)| at.0 == dimension && at.1 == pos)
    {
        *entry = level;
    } else {
        table.push(((dimension.to_owned(), pos), level));
    }
}

/// The signal a tube last received, 0 when its neighbours never changed since it loaded.
fn redstone_at(dimension: &str, pos: [i32; 3]) -> i32 {
    REDSTONE_LEVELS
        .lock()
        .ok()
        .and_then(|table| {
            table
                .iter()
                .find(|(at, _)| at.0 == dimension && at.1 == pos)
                .map(|(_, level)| *level)
        })
        .unwrap_or(0)
}

/// Drop a tube's published redstone level (it was dismantled).
fn forget_redstone(dimension: &str, pos: [i32; 3]) {
    if let Ok(mut table) = REDSTONE_LEVELS.lock() {
        table.retain(|(at, _)| !(at.0 == dimension && at.1 == pos));
    }
}

/// What stands at a position, as a pressure connection sees it: one of slice 1's machines, one
/// of slice 2's tubes, slice 10's tube junction (two handlers in one block entity), or slice
/// 12's charging station.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum HandlerKind {
    Machine(Kind),
    Tube(Tube),
    Junction,
    Station,
}

impl HandlerKind {
    /// The handler a block id is, or `None` for anything else.
    fn of(id: &str) -> Option<Self> {
        Kind::of(id)
            .map(Self::Machine)
            .or_else(|| Tube::of(id).map(Self::Tube))
            .or_else(|| (id == JUNCTION).then_some(Self::Junction))
            .or_else(|| (id == CHARGING_STATION).then_some(Self::Station))
    }

    /// The air handler's volume (`PneumaticValues.VOLUME_*`).
    fn volume(self) -> i32 {
        match self {
            Self::Machine(kind) => kind.volume(),
            Self::Tube(tube) => tube.volume(),
            Self::Junction => junction::VOLUME,
            Self::Station => charging::CHARGING_STATION_VOLUME,
        }
    }
}

// ---------------------------------------------------------------------------
// Declarations (registration phase)
// ---------------------------------------------------------------------------

/// Declare the block families: a block entity type each, the machines' FE buffers, and the Parts
/// that tick them.
///
/// A declaration is keyed by the block, not written into a shared output, so the retired
/// `block_entity_energy` hook's "leave a foreign block's entry alone" hazard cannot recur.
pub(crate) fn declare(registrar: &mut dyn Registrar, context: &RegistrationContext) {
    let flux = registrar.block_key(FLUX);
    registrar.block_energy(&flux, battery());
    let dynamo = registrar.block_key(DYNAMO);
    registrar.block_energy(&dynamo, battery());

    let flux_type = registrar
        .block_entity_type(FLUX_TYPE)
        .blocks(&[FLUX_TYPE])
        .build();
    let dynamo_type = registrar
        .block_entity_type(DYNAMO_TYPE)
        .blocks(&[DYNAMO_TYPE])
        .build();
    // One type for the three tubes: their volume and tier are the block's, not the entity's.
    let tube_type = registrar
        .block_entity_type(TUBE_TYPE)
        .blocks(&TUBE_BLOCKS)
        .build();
    // The junction is its own type: one block, one block entity holding two handlers.
    let junction_type = registrar
        .block_entity_type(JUNCTION_TYPE)
        .blocks(&[JUNCTION_TYPE])
        .build();
    let junction_key = registrar.block_key(JUNCTION);
    registrar.block_part(junction_key, JunctionBlockPart);
    // The heat network's two blocks: a heat pipe (six connecting sides) and a
    // heat sink (a facing side plus its air exchanger).
    let heat_pipe_type = registrar
        .block_entity_type(HEAT_PIPE_TYPE)
        .blocks(&[HEAT_PIPE_TYPE])
        .build();
    let heat_sink_type = registrar
        .block_entity_type(HEAT_SINK_TYPE)
        .blocks(&[HEAT_SINK_TYPE])
        .build();
    let sink_key = registrar.block_key(HEAT_SINK);
    registrar.block_part(sink_key, HeatSinkBlockPart);
    if let Err(error) = registrar.block_entity_part(&heat_pipe_type, HeatPipePart) {
        context.refuse(&error.to_string());
    }
    if let Err(error) = registrar.block_entity_part(&heat_sink_type, HeatSinkPart) {
        context.refuse(&error.to_string());
    }
    // The charging station: one block entity with its own handler and one item slot
    // (`ChargingStationHandler`, a one-slot container in upstream's menu).
    let station_type = registrar
        .block_entity_type(CHARGING_STATION_TYPE)
        .blocks(&[CHARGING_STATION_TYPE])
        .build();
    let station_key = registrar.block_key(CHARGING_STATION);
    registrar.block_container(
        &station_key,
        ModContainer {
            // The charge slot plus upstream's four upgrade slots.
            slots: (UPGRADE_SLOT_START + UPGRADE_SLOTS) as usize,
            faces: std::array::from_fn(|_| vec![CHARGE_SLOT as usize]),
            inputs: vec![CHARGE_SLOT as usize],
            outputs: vec![CHARGE_SLOT as usize],
            menu: None,
        },
    );
    registrar.block_part(station_key, StationBlockPart);
    if let Err(error) = registrar.block_entity_part(&station_type, StationPart) {
        context.refuse(&error.to_string());
    }
    if let Err(error) = registrar.block_entity_part(&flux_type, FluxPart) {
        context.refuse(&error.to_string());
    }
    if let Err(error) = registrar.block_entity_part(&dynamo_type, DynamoPart) {
        context.refuse(&error.to_string());
    }
    if let Err(error) = registrar.block_entity_part(&tube_type, TubePart) {
        context.refuse(&error.to_string());
    }
    if let Err(error) = registrar.block_entity_part(&junction_type, JunctionPart) {
        context.refuse(&error.to_string());
    }
    // The wrench click is a block use, dispatched only from `block_part`
    // registrations (`dispatch_use_item_on` reads the block-keys table; a
    // block-entity-kind attachment never reaches it), so it needs its own
    // part type: attaching the same type twice is refused at launch
    // ("TubePart is attached to pneumaticcraft:pressure_tube twice", hosted
    // run 49642869580), and attaching it only as a block-entity part leaves
    // `use_item_on` unfired (run 49644217356: links stayed 2 through phase I).
    for block in TUBE_BLOCKS {
        let key = registrar.block_key(&format!("pneumaticcraft:{block}"));
        registrar.block_part(key, TubeBlockPart);
    }
    // The wrench's own click, upstream's `PneumaticWrenchItem.onItemUseFirst`: it runs on the
    // item, ahead of the block, so it is the only path a **sneak** click reaches (a sneak use
    // with a held item skips the block's `useItemOn`); a plain click on a tube still falls
    // through to `TubeBlockPart` above.
    let wrench = registrar.item_key(WRENCH);
    registrar.item_part(wrench, WrenchPart);
    // The manometer's click, upstream's `ManometerItem.onItemUseFirst`: also on the item,
    // ahead of the block, so measuring a tube neither toggles a side nor installs anything.
    let manometer = registrar.item_key(MANOMETER);
    registrar.item_part(manometer, ManometerPart);
    // The canister's own click (the charging mode cycle) and inventory tick (the mode's
    // distribution), upstream's `AirCanisterItem`.
    let canister = registrar.item_key(AIR_CANISTER);
    registrar.item_part(canister, AirCanisterPart);
}

/// Both machines' FE buffer (`native_block_entity_energy`, API 142): 100,000 FE, filled and
/// drained from any face.
///
/// Upstream reaches the buffer only through `getEnergyHandler(dir)` — the flux compressor on
/// every face but its `facing`, the dynamo on `facing` alone. A declaration is keyed by the
/// block id, not by a block state, so it cannot express the two machines' face sets; both take
/// all six, which is only wider than upstream. Recorded in `notes.md`.
pub(crate) fn battery() -> ModEnergyBuffer {
    ModEnergyBuffer {
        capacity: ENERGY_CAPACITY,
        max_insert: ENERGY_CAPACITY,
        max_extract: ENERGY_CAPACITY,
        insert_faces: [true; 6],
        extract_faces: [true; 6],
    }
}

// ---------------------------------------------------------------------------
// The Parts
// ---------------------------------------------------------------------------

/// The flux compressor's behaviour.
pub(crate) struct FluxPart;

#[mod_api::horizon_part]
impl BlockPart for FluxPart {}

#[mod_api::horizon_part]
impl BlockEntityPart for FluxPart {
    /// `EntityBlock.newBlockEntity`: a fresh machine starts empty. The declared type gives the
    /// same empty compound; this states it, as the retired `block_entity` hook did.
    fn block_entity(
        &self,
        _level: LevelSide,
        _event: &mut BlockEntityEvent<'_>,
    ) -> Option<Compound> {
        Some(Compound::new())
    }

    /// `EntityBlock.getTicker`: it ticks. Never clear a value an earlier mod set.
    fn block_entity_ticks(&self, _host: &dyn Host, event: &mut BlockEntityTicksEvent<'_>) {
        event.ticks = true;
    }

    /// One server tick of a flux compressor.
    fn block_entity_tick(&self, host: &mut dyn ServerHost, event: &mut BlockEntityTickEvent<'_>) {
        tick(host, event, Kind::Flux);
    }
}

/// The pneumatic dynamo's behaviour.
pub(crate) struct DynamoPart;

#[mod_api::horizon_part]
impl BlockPart for DynamoPart {}

#[mod_api::horizon_part]
impl BlockEntityPart for DynamoPart {
    /// `EntityBlock.newBlockEntity`: a fresh machine starts empty.
    fn block_entity(
        &self,
        _level: LevelSide,
        _event: &mut BlockEntityEvent<'_>,
    ) -> Option<Compound> {
        Some(Compound::new())
    }

    /// `EntityBlock.getTicker`: it ticks on the server.
    fn block_entity_ticks(&self, _host: &dyn Host, event: &mut BlockEntityTicksEvent<'_>) {
        event.ticks = true;
    }

    /// One server tick of a pneumatic dynamo.
    fn block_entity_tick(&self, host: &mut dyn ServerHost, event: &mut BlockEntityTickEvent<'_>) {
        tick(host, event, Kind::Dynamo);
    }
}

/// The three pressure tubes' behaviour (`PressureTubeBlockEntity`).
pub(crate) struct TubePart;

/// The tubes as blocks: the wrench click (`use_item_on`) lives here, attached
/// per block id, because that hook dispatches only from `block_part`
/// registrations — a distinct type from the block-entity part, which the game
/// refuses to attach to the same blocks twice.
pub(crate) struct TubeBlockPart;

#[mod_api::horizon_part]
impl BlockPart for TubeBlockPart {
    /// A tube module (safety valve, pressure gauge, regulator) or the pneumatic wrench on a
    /// tube: install the module on the focused side (`PressureTubeBlock.tryPlaceModule`), or
    /// toggle the side closed/open (`PressureTubeBlock.useItemOn`). Other items keep the
    /// game's own behaviour.
    fn use_item_on(
        &self,
        host: &mut dyn ServerHost,
        event: &mut UseItemOnEvent<'_>,
    ) -> Option<InteractionResult> {
        if let Some(result) = install_module(host, event.click) {
            return Some(result);
        }
        wrench_toggle(host, event.click)
    }

    /// `PressureTubeBlock.getSignal`: a module passes its redstone level to the block on its
    /// own side (`event.face` is this block's side touching the reader). Non-inline modules
    /// only, and `getDirectSignal` is not overridden upstream, so a `direct` query keeps
    /// vanilla's answer.
    ///
    /// The part is registered per tube block, so the dispatch already scoped `state` to this
    /// mod's tubes.
    fn block_signal(&self, _level: &dyn LevelHost, event: &mut BlockSignalEvent) {
        if event.direct {
            return;
        }
        let Some(face) = side_of_direction(event.face) else {
            return;
        };
        let readings = signals_at(
            event.dimension.key().id(),
            [event.pos.x, event.pos.y, event.pos.z],
        );
        let gauge = gauge::signal(
            Sides::from_bits(readings.gauge.sides),
            face,
            readings.gauge.level,
        );
        let flow = flow::signal(
            Sides::from_bits(readings.flow.sides),
            face,
            readings.flow.level,
        );
        // Upstream takes the strongest level over every module on the tube.
        event.signal = gauge.max(flow);
    }

    /// `PressureTubeBlock.isSignalSource`: every tube is one, as upstream answers, so
    /// redstone wire beside a tube connects to it.
    fn is_signal_source(&self, _level: &dyn LevelHost, event: &mut IsSignalSourceEvent) {
        event.source = true;
    }

    /// Record the best redstone signal this tube receives, for the regulator's threshold
    /// (`AbstractRedstoneReceivingModule.onNeighborBlockUpdate`): only this hook is handed a
    /// host with the signal reads (`LevelTicksHost`), so it publishes and the tube's own tick
    /// reads it back.
    fn neighbor_changed(&self, level: &mut dyn LevelTicksHost, event: &mut NeighborChangedEvent) {
        let pos = [event.pos.x, event.pos.y, event.pos.z];
        let signal = level.best_neighbor_signal(pos);
        publish_redstone(event.dimension.key().id(), pos, signal);
    }
}

#[mod_api::horizon_part]
impl BlockPart for TubePart {}

#[mod_api::horizon_part]
impl BlockEntityPart for TubePart {
    /// `EntityBlock.newBlockEntity`: a fresh tube starts empty.
    fn block_entity(
        &self,
        _level: LevelSide,
        _event: &mut BlockEntityEvent<'_>,
    ) -> Option<Compound> {
        Some(Compound::new())
    }

    /// `EntityBlock.getTicker`: a tube ticks on the server.
    fn block_entity_ticks(&self, _host: &dyn Host, event: &mut BlockEntityTicksEvent<'_>) {
        event.ticks = true;
    }

    /// One server tick of a pressure tube of whichever tier stands here.
    fn block_entity_tick(&self, host: &mut dyn ServerHost, event: &mut BlockEntityTickEvent<'_>) {
        tube_tick(host, event);
    }
}

/// The tube junction as a block: its placement state (`getStateForPlacement`), attached per
/// block id in [`declare`].
pub(crate) struct JunctionBlockPart;

#[mod_api::horizon_part]
impl BlockPart for JunctionBlockPart {
    /// `TubeJunctionBlock.getStateForPlacement`: the `axis` is the clicked face's axis, so a
    /// junction placed on a wall crosses in that wall's plane. The part is registered per
    /// block, so the dispatch already scoped `state` to this mod's junction.
    fn state_for_placement(
        &self,
        level: &dyn LevelHost,
        event: &mut StateForPlacementEvent<'_>,
    ) -> Option<Option<BlockState>> {
        let axis = Axis::of_side(side_of_direction(event.context.face)?);
        let state = level.state_with_property(event.state, PROP_AXIS, axis.name())?;
        Some(Some(state))
    }
}

/// The tube junction's behaviour (`TubeJunctionBlockEntity`): two air handlers in one block
/// entity, one per crossing channel.
pub(crate) struct JunctionPart;

#[mod_api::horizon_part]
impl BlockPart for JunctionPart {}

#[mod_api::horizon_part]
impl BlockEntityPart for JunctionPart {
    /// `EntityBlock.newBlockEntity`: a fresh junction starts empty.
    fn block_entity(
        &self,
        _level: LevelSide,
        _event: &mut BlockEntityEvent<'_>,
    ) -> Option<Compound> {
        Some(Compound::new())
    }

    /// `EntityBlock.getTicker`: the junction ticks on the server.
    fn block_entity_ticks(&self, _host: &dyn Host, event: &mut BlockEntityTicksEvent<'_>) {
        event.ticks = true;
    }

    /// One server tick of the junction: each crossing channel dispersed on its own.
    fn block_entity_tick(&self, host: &mut dyn ServerHost, event: &mut BlockEntityTickEvent<'_>) {
        junction_tick(host, event);
    }
}

/// The heat pipe's behaviour (`HeatPipeBlockEntity`): one hull exchanger over six
/// sides, insulated from the air.
pub(crate) struct HeatPipePart;

#[mod_api::horizon_part]
impl BlockPart for HeatPipePart {}

#[mod_api::horizon_part]
impl BlockEntityPart for HeatPipePart {
    /// `EntityBlock.newBlockEntity`: a fresh pipe starts empty (its exchanger at
    /// ambient until it first ticks).
    fn block_entity(
        &self,
        _level: LevelSide,
        _event: &mut BlockEntityEvent<'_>,
    ) -> Option<Compound> {
        Some(Compound::new())
    }

    /// `EntityBlock.getTicker`: the pipe ticks on the server.
    fn block_entity_ticks(&self, _host: &dyn Host, event: &mut BlockEntityTicksEvent<'_>) {
        event.ticks = true;
    }

    /// One server tick of a heat pipe.
    fn block_entity_tick(&self, host: &mut dyn ServerHost, event: &mut BlockEntityTickEvent<'_>) {
        heat_pipe_tick(host, event);
    }
}

/// The heat sink as a block: its placement state (`HeatSinkBlock.getStateForPlacement`).
pub(crate) struct HeatSinkBlockPart;

#[mod_api::horizon_part]
impl BlockPart for HeatSinkBlockPart {
    /// The sink attaches to the block it was clicked on: `facing` is the clicked
    /// face's opposite, and its exchanger answers only on that side.
    fn state_for_placement(
        &self,
        level: &dyn LevelHost,
        event: &mut StateForPlacementEvent<'_>,
    ) -> Option<Option<BlockState>> {
        let facing = event.context.face.opposite();
        let value = side_of_direction(facing)?.name();
        let state = level.state_with_property(event.state, PROP_FACING, value)?;
        Some(Some(state))
    }
}

/// The heat sink's behaviour (`HeatSinkBlockEntity`): a hull exchanger of capacity
/// 5 with its own air exchanger.
pub(crate) struct HeatSinkPart;

#[mod_api::horizon_part]
impl BlockPart for HeatSinkPart {}

#[mod_api::horizon_part]
impl BlockEntityPart for HeatSinkPart {
    /// `EntityBlock.newBlockEntity`: a fresh sink starts empty.
    fn block_entity(
        &self,
        _level: LevelSide,
        _event: &mut BlockEntityEvent<'_>,
    ) -> Option<Compound> {
        Some(Compound::new())
    }

    /// `EntityBlock.getTicker`: the sink ticks on the server.
    fn block_entity_ticks(&self, _host: &dyn Host, event: &mut BlockEntityTicksEvent<'_>) {
        event.ticks = true;
    }

    /// One server tick of the heat sink.
    fn block_entity_tick(&self, host: &mut dyn ServerHost, event: &mut BlockEntityTickEvent<'_>) {
        heat_sink_tick(host, event);
    }
}

/// The charging station as a block: its slot click (`use_item_on` / `use_without_item`) is
/// dispatched only from a `block_part` registration, so it is a type distinct from the tick's
/// (attaching one type twice is refused at launch).
pub(crate) struct StationBlockPart;

/// The charging station's behaviour (`ChargingStationBlockEntity`): one air handler and one
/// charge slot.
pub(crate) struct StationPart;

#[mod_api::horizon_part]
impl BlockPart for StationBlockPart {
    /// Right-click with an air item or a speed upgrade: put it in the charge slot or the
    /// first free upgrade slot. Upstream does this through its menu; this port has no
    /// screen, so the click is the slot's door (a recorded deviation).
    fn use_item_on(
        &self,
        host: &mut dyn ServerHost,
        event: &mut UseItemOnEvent<'_>,
    ) -> Option<InteractionResult> {
        station_insert(host, event.click)
    }

    /// Right-click with an empty hand: take the slot's item back.
    fn use_without_item(
        &self,
        host: &mut dyn ServerHost,
        event: &mut UseWithoutItemEvent<'_>,
    ) -> Option<InteractionResult> {
        station_extract(host, event.click)
    }
}

#[mod_api::horizon_part]
impl BlockPart for StationPart {}

#[mod_api::horizon_part]
impl BlockEntityPart for StationPart {
    /// `EntityBlock.newBlockEntity`: a fresh station starts empty.
    fn block_entity(
        &self,
        _level: LevelSide,
        _event: &mut BlockEntityEvent<'_>,
    ) -> Option<Compound> {
        Some(Compound::new())
    }

    /// `EntityBlock.getTicker`: the station ticks on the server.
    fn block_entity_ticks(&self, _host: &dyn Host, event: &mut BlockEntityTicksEvent<'_>) {
        event.ticks = true;
    }

    /// One server tick of the charging station.
    fn block_entity_tick(&self, host: &mut dyn ServerHost, event: &mut BlockEntityTickEvent<'_>) {
        station_tick(host, event);
    }
}

// ---------------------------------------------------------------------------
// The pneumatic wrench
// ---------------------------------------------------------------------------

/// The pneumatic wrench as an item (`PneumaticWrenchItem`): its click runs before the
/// block's, which is the only path a **sneak** use reaches. Attached to the wrench item
/// in [`declare`].
pub(crate) struct WrenchPart;

#[mod_api::horizon_part]
impl ItemPart for WrenchPart {
    /// `IItemExtension.onItemUseFirst`, server side: dismantle on a sneak click, rotate a
    /// machine on a plain one, and leave everything else (a tube's plain toggle included)
    /// to the block.
    fn on_item_use_first(
        &self,
        host: &mut dyn ServerHost,
        event: &mut OnItemUseFirstEvent<'_>,
    ) -> Option<InteractionResult> {
        wrench_click(host, event.click)
    }
}

/// The wrench's click on a block this port ships: upstream's `AbstractPneumaticCraftBlock`
/// `onWrenched` split by sneak. Anything else returns `None` (the game keeps its own use).
fn wrench_click(host: &mut dyn ServerHost, click: &BlockClick<'_>) -> Option<InteractionResult> {
    let stack = click.stack?;
    if stack.item().id(&*host) != WRENCH {
        return None;
    }
    let player = host.player(click.player)?;
    let level = player.level(&*host)?;
    let id = level.block(&*host, click.pos)?.id(&*host);
    let kind = HandlerKind::of(&id)?;
    // `PneumaticWrenchItem.onItemUseFirst`: the mod action needs more than 0.1 bar.
    // Below it upstream falls back to a vanilla rotation of the block state; this port
    // refuses the click instead (recorded in notes.md).
    let creative = player.game_mode(&*host) == Some(GameMode::Creative);
    let spend = match charging::wrench_use(item_air(stack), creative) {
        charging::WrenchUse::Refused => return Some(InteractionResult::Fail),
        charging::WrenchUse::Allowed { spend } => spend,
    };
    // The shift flag lives on the entity handle; the click names the player both ways.
    let sneaking = host
        .entity(click.player_entity_id as u32)
        .and_then(|entity| entity.is_shift_key_down(&*host))
        .unwrap_or(false);
    if sneaking {
        // A tube with a module on the focused side detaches the module first
        // (`PressureTubeBlock.onWrenched`); otherwise the block itself is dismantled.
        if let HandlerKind::Tube(_) = kind
            && let Some(result) = detach_module(host, level, click, player)
        {
            spend_held_air(host, click, spend);
            return Some(result);
        }
        if let HandlerKind::Tube(_) = kind {
            // The block goes: its published state must not outlive it.
            forget_signals(click.dimension.key().id(), click.pos);
            forget_redstone(click.dimension.key().id(), click.pos);
        }
        dismantle(host, level, click.pos, &id, player);
        spend_held_air(host, click, spend);
        Some(InteractionResult::SuccessServer)
    } else {
        let result = match kind {
            HandlerKind::Machine(machine) => {
                rotate(
                    host,
                    level,
                    click.pos,
                    &id,
                    machine == Kind::Dynamo,
                    click.hit.face,
                );
                Some(InteractionResult::SuccessServer)
            }
            // The charging station is a horizontal-only block: like the flux compressor,
            // a click on the top or bottom turns it around Y.
            HandlerKind::Station => {
                rotate(host, level, click.pos, &id, false, click.hit.face);
                Some(InteractionResult::SuccessServer)
            }
            // `TubeJunctionBlock.onWrenched`: a plain click rotates the axis.
            HandlerKind::Junction => {
                rotate_junction(host, level, click.pos);
                Some(InteractionResult::SuccessServer)
            }
            // A tube's plain click is the block's own (`TubeBlockPart` toggles a side);
            // that path spends the wrench's air after its toggle.
            HandlerKind::Tube(_) => None,
        };
        if result.is_some() {
            spend_held_air(host, click, spend);
        }
        result
    }
}

/// Upstream's rotate branch: the facing turns one quarter around the clicked face's axis
/// (forced to `up` for a horizontal-only block, the flux compressor), and a click on the
/// facing's own axis changes nothing. The rule is [`rotated`].
fn rotate(
    host: &mut dyn ServerHost,
    level: LevelRef,
    pos: [i32; 3],
    id: &str,
    vertical_ok: bool,
    clicked: [i32; 3],
) {
    let Some(state) = level.block_state(&*host, pos) else {
        return;
    };
    let Some(facing) = property(&*host, state, PROP_FACING)
        .and_then(|value| parse_direction(&value))
        .and_then(side_of_direction)
    else {
        return;
    };
    let Some(clicked) = crate::wrench::side_of(clicked) else {
        return;
    };
    let turned = rotated(facing, clicked, vertical_ok);
    let wrote = host.set_block_property(pos, PROP_FACING, turned.name());
    say(
        host,
        format!(
            "PCW rotated {id} facing {} -> {} (wrote {wrote})",
            facing.name(),
            turned.name()
        ),
    );
}

/// `TubeJunctionBlock.onWrenched` on a plain click: the axis rotates to the next one
/// (`Axis.values()[(ordinal + 1) % 3]`) and both handlers keep their air - they only serve
/// different faces afterwards (upstream's `onBlockRotated` re-maps the faces).
fn rotate_junction(host: &mut dyn ServerHost, level: LevelRef, pos: [i32; 3]) {
    let Some(axis) = junction_axis(&*host, level, pos) else {
        return;
    };
    let next = axis.next();
    let wrote = host.set_block_property(pos, PROP_AXIS, next.name());
    say(
        host,
        format!(
            "PCW rotated the junction axis {} -> {} (wrote {wrote})",
            axis.name(),
            next.name()
        ),
    );
}

/// Upstream's sneak dismantle: drop the block as an item and remove it. The item carries
/// the block entity's saved data as vanilla's `minecraft:block_entity_data` (upstream keeps
/// the TE on break, `setPreserveStateOnBreak`), so a machine's air or FE survives the round
/// trip. A machine drops in creative too (upstream's `preserve` is true for every PNC block
/// entity); a tube drops only outside creative, as `PressureTubeBlock.onWrenched` overrides.
fn dismantle(
    host: &mut dyn ServerHost,
    level: LevelRef,
    pos: [i32; 3],
    id: &str,
    player: PlayerRef,
) {
    let creative = player.game_mode(&*host) == Some(GameMode::Creative);
    // Upstream: a PneumaticCraft block entity is preserved in creative (`preserve = te is
    // PNC BE`), so a machine or the junction drops always; `PressureTubeBlock.onWrenched`
    // overrides to drop only outside creative.
    let drop = match HandlerKind::of(id) {
        Some(HandlerKind::Tube(_)) => !creative,
        _ => true,
    };
    let saved = host
        .block_entity(level, pos)
        .and_then(|entity| entity.data(&*host));
    let type_id = block_entity_type_id(id);
    let removed = level.remove_block(host, pos, false);
    let mut dropped = false;
    if drop
        && let Ok(item_id) = Identifier::parse(id)
        && let Some(item) = host.item_key(&item_id)
    {
        let mut stack = ItemStack::of(item);
        if let (Some(saved), Some(type_id)) = (saved, type_id) {
            let mut payload = saved;
            payload.insert("id".into(), Tag::String(type_id.into()));
            let mut patch = Compound::new();
            patch.insert(BLOCK_ENTITY_DATA.into(), Tag::Compound(payload));
            let _ = stack.apply_components(&patch);
        }
        let [x, y, z] = pos;
        dropped = level
            .spawn_item(
                host,
                f64::from(x) + 0.5,
                f64::from(y) + 0.5,
                f64::from(z) + 0.5,
                stack,
                10,
            )
            .ok()
            .flatten()
            .is_some();
    }
    say(
        host,
        format!("PCW dismantled {id} dropped={dropped} removed={removed}"),
    );
}

/// The block entity type id a dismantled block's saved data is tagged with:
/// `TypedEntityData.loadInto` loads a payload only when its `id` names the entity it is
/// placed as.
fn block_entity_type_id(id: &str) -> Option<&'static str> {
    match id {
        FLUX => Some("pneumaticcraft:flux_compressor"),
        DYNAMO => Some("pneumaticcraft:pneumatic_dynamo"),
        JUNCTION => Some("pneumaticcraft:tube_junction"),
        CHARGING_STATION => Some("pneumaticcraft:charging_station"),
        _ if Tube::of(id).is_some() => Some("pneumaticcraft:pressure_tube"),
        _ => None,
    }
}

// ---------------------------------------------------------------------------
// The manometer
// ---------------------------------------------------------------------------

/// The manometer as an item (`ManometerItem`): its click runs before the block's
/// (`onItemUseFirst`), so it measures a tube or a machine even though both consume clicks.
/// Attached to the manometer item in [`declare`].
pub(crate) struct ManometerPart;

#[mod_api::horizon_part]
impl ItemPart for ManometerPart {
    fn on_item_use_first(
        &self,
        host: &mut dyn ServerHost,
        event: &mut OnItemUseFirstEvent<'_>,
    ) -> Option<InteractionResult> {
        manometer_click(host, event.click)
    }
}

/// The manometer's click on any block: upstream prints the block's name first, then the air
/// handler's pressure when the block has one (`MachineAirHandler.printManometerMessage`), and
/// spends 30 mL of the item's own air outside creative. Anything but the manometer returns
/// `None` (the game keeps its own use).
///
/// The tube's focused-module info lines and the temperature lines are not modelled (see
/// `notes.md`); for the junction the main channel answers, as upstream's unsided
/// `getAirHandler(te)` does.
fn manometer_click(host: &mut dyn ServerHost, click: &BlockClick<'_>) -> Option<InteractionResult> {
    let stack = click.stack?;
    if stack.item().id(&*host) != MANOMETER {
        return None;
    }
    let player = host.player(click.player)?;
    let creative = player.game_mode(&*host) == Some(GameMode::Creative);
    let spend = match charging::measure(item_air(stack), creative) {
        charging::Measure::OutOfAir => {
            // `ManometerItem`: the out-of-air message with the item's hover name, then FAIL.
            let name = Text::translate("item.pneumaticcraft.manometer", Vec::new());
            tell(
                host,
                Text::translate("pneumaticcraft.message.misc.outOfAir", vec![name]),
            );
            return Some(InteractionResult::Fail);
        }
        charging::Measure::Allowed { spend } => spend,
    };
    let level = player.level(&*host)?;
    let id = level.block(&*host, click.pos)?.id(&*host);
    // The block's own name, as upstream's `getDescriptionId` (no block entity here is
    // `Nameable`): a translatable component, so the client localizes it as upstream's does.
    // A description id is `block.<namespace>.<path>`, not the registry id's colon form.
    tell(
        host,
        Text::translate(format!("block.{}", id.replace(':', ".")), Vec::new()),
    );
    if let Some(kind) = HandlerKind::of(&id) {
        let data = host
            .block_entity(level, click.pos)
            .and_then(|entity| entity.data(&*host))
            .unwrap_or_default();
        let bar = pressure(read_int(&data, KEY_AIR), kind.volume());
        tell(
            host,
            Text::translate(
                "pneumaticcraft.gui.tooltip.pressure",
                vec![Text::literal(manometer::round_1(bar))],
            ),
        );
    }
    if spend > 0 {
        spend_held_air(host, click, spend);
    }
    Some(InteractionResult::SuccessServer)
}

// ---------------------------------------------------------------------------
// The air canister's charging modes
// ---------------------------------------------------------------------------

/// The air canister as an item (`AirCanisterItem`): a right-click in air cycles its
/// charging mode, and its inventory tick charges the mode's stacks from its own air.
/// Attached to the canister item in [`declare`].
pub(crate) struct AirCanisterPart;

#[mod_api::horizon_part]
impl ItemPart for AirCanisterPart {
    /// `Item.use` in air: `ChargeMode.nextMode` written to the held stack, and the mode's
    /// name on the action bar (upstream's `displayClientMessage`).
    fn use_item(
        &self,
        host: HostSide<'_>,
        event: &mut UseItemEvent<'_>,
    ) -> Option<InteractionResult> {
        let HostSide::Server(host) = host else {
            return None;
        };
        let mode = charge_mode(event.stack).next();
        let place = ItemPlace::PlayerHand {
            player: event.player,
            hand: event.hand,
        };
        let _ = host.transaction(|host, tx| -> Result<bool, ()> {
            Ok(place.edit(host, tx, |stack| set_charge_mode(stack, mode)))
        });
        if let Some(player) = host.player(event.player) {
            let line = Text::translate(
                format!(
                    "pneumaticcraft.gui.air_canister.charging.{}",
                    mode.serialized()
                ),
                Vec::new(),
            );
            let _ = player.action_bar(&mut *host, line);
        }
        Some(InteractionResult::SuccessServer)
    }

    /// `AirCanisterItem.inventoryTick`: every `ARMOR_CHARGER_INTERVAL` ticks at phase 15,
    /// charge the mode's stacks from this canister's air.
    fn inventory_tick(&self, host: &mut dyn ServerHost, event: &mut InventoryTickEvent<'_>) {
        canister_tick(host, event);
    }
}

/// The off-hand slot number `InventoryTickEvent.slot` uses (`ItemAccess.forPlayerSlot`).
const OFF_HAND_SLOT: i32 = -106;

/// The mode's target places, in upstream's order (`ChargeMode.getStacksToCharge`), minus
/// the canister's own stack.
fn canister_targets(
    mode: charging::ChargeMode,
    player: PlayerRef,
    own_slot: i32,
    host: &dyn Host,
) -> Vec<ItemPlace> {
    let uuid = player.uuid();
    let selected = player.selected_slot(host).map(|slot| slot as i32);
    let mut targets = Vec::new();
    if mode.charges_armor() {
        // Head, legs and feet: upstream skips the chest slot.
        for slot in [103, 101, 100] {
            push_slot(&mut targets, uuid, slot, own_slot);
        }
    }
    if mode.charges_held() {
        if selected != Some(own_slot) {
            targets.push(ItemPlace::PlayerHand {
                player: uuid,
                hand: Hand::Main,
            });
        }
        if own_slot != OFF_HAND_SLOT {
            targets.push(ItemPlace::PlayerHand {
                player: uuid,
                hand: Hand::Off,
            });
        }
    }
    if mode.charges_all() {
        for slot in 0..36 {
            push_slot(&mut targets, uuid, slot, own_slot);
        }
    }
    targets
}

/// Add one inventory slot to a canister's targets, unless it holds the canister itself.
fn push_slot(targets: &mut Vec<ItemPlace>, uuid: u128, slot: i32, own_slot: i32) {
    if slot != own_slot {
        targets.push(ItemPlace::PlayerSlot { player: uuid, slot });
    }
}

/// One `inventory_tick` of the canister: distribute its air over the mode's stacks.
fn canister_tick(host: &mut dyn ServerHost, event: &InventoryTickEvent<'_>) {
    let mode = charge_mode(event.stack);
    if mode == charging::ChargeMode::None {
        return;
    }
    let Some(player) = host.players().acting_player() else {
        return;
    };
    let Some(level) = player.level(&*host) else {
        return;
    };
    let Some(now) = level.game_time(&*host) else {
        return;
    };
    if now % charging::CHARGE_INTERVAL != charging::CHARGE_PHASE {
        return;
    }
    let mut src_air = item_air(event.stack);
    for place in canister_targets(mode, player, event.slot, &*host) {
        if pressure(src_air, charging::AIR_CANISTER.volume) < 0.1 {
            break;
        }
        let Some(stack) = place.stack(&mut *host) else {
            continue;
        };
        if stack.count() != 1 {
            continue;
        }
        let id = stack.item().id(&*host).to_owned();
        let Some(dest) = air_item(&id) else {
            continue;
        };
        if id == AIR_CANISTER && charge_mode(&stack) != charging::ChargeMode::None {
            continue;
        }
        let dest_air = item_air(&stack);
        let (src_after, dest_after) = charging::try_charge(
            src_air,
            charging::AIR_CANISTER,
            dest_air,
            dest,
            charging::CANISTER_MAX_TRANSFER,
        );
        if dest_after == dest_air {
            continue;
        }
        let Some(updated) = with_item_air(&stack, dest_after) else {
            continue;
        };
        let wrote = host
            .transaction(|host, tx| -> Result<bool, ()> {
                Ok(place.edit(host, tx, |stack| *stack = updated))
            })
            .unwrap_or(false);
        if wrote {
            src_air = src_after;
        }
    }
    if src_air != item_air(event.stack) {
        let place = ItemPlace::PlayerSlot {
            player: player.uuid(),
            slot: event.slot,
        };
        let _ = host.transaction(|host, tx| -> Result<bool, ()> {
            Ok(place.edit(host, tx, |stack| {
                if let Some(updated) = with_item_air(stack, src_air) {
                    *stack = updated;
                }
            }))
        });
    }
}

/// The `pneumaticcraft:charging_mode` entry of a stack's custom data (upstream's
/// `ModDataComponents.CHARGING_MODE`): absent or unknown reads as
/// [`charging::ChargeMode::None`].
fn charge_mode(stack: &ItemStack) -> charging::ChargeMode {
    let Some(id) = ComponentId::new(CUSTOM_DATA) else {
        return charging::ChargeMode::None;
    };
    match ItemResource::of(stack).component(&id) {
        Some(Tag::Compound(data)) => match data.get(&ITEM_CHARGE_MODE.into()) {
            Some(Tag::String(name)) => name
                .to_string()
                .ok()
                .and_then(|name| charging::ChargeMode::from_serialized(&name))
                .unwrap_or_default(),
            _ => charging::ChargeMode::None,
        },
        _ => charging::ChargeMode::None,
    }
}

/// A copy of `stack` carrying the charging mode, keeping every other custom-data key.
fn with_charge_mode(stack: &ItemStack, mode: charging::ChargeMode) -> Option<ItemStack> {
    let id = ComponentId::new(CUSTOM_DATA)?;
    let mut data = match ItemResource::of(stack).component(&id) {
        Some(Tag::Compound(data)) => data,
        _ => Compound::new(),
    };
    data.insert(
        ITEM_CHARGE_MODE.into(),
        Tag::String(mode.serialized().into()),
    );
    let mut patch = Compound::new();
    patch.insert(CUSTOM_DATA.into(), Tag::Compound(data));
    let mut updated = stack.clone();
    updated.apply_components(&patch).ok()?;
    Some(updated)
}

/// Write the mode onto a live stack in place.
fn set_charge_mode(stack: &mut ItemStack, mode: charging::ChargeMode) {
    if let Some(updated) = with_charge_mode(stack, mode) {
        *stack = updated;
    }
}

// ---------------------------------------------------------------------------
// The charging station
// ---------------------------------------------------------------------------

/// The air handler of a carried item, if this port models it: the manometer, the basic air
/// canister and the pneumatic wrench are `PressurizableItem`s.
fn air_item(item: &str) -> Option<charging::AirItem> {
    match item {
        MANOMETER => Some(charging::MANOMETER),
        AIR_CANISTER => Some(charging::AIR_CANISTER),
        WRENCH => Some(charging::WRENCH),
        _ => None,
    }
}

/// The air a stack carries in its `pneumaticcraft:air` entry of `minecraft:custom_data`
/// (upstream's registered `ModDataComponents.AIR`): absent reads as 0.
fn item_air(stack: &ItemStack) -> i32 {
    let Some(id) = ComponentId::new(CUSTOM_DATA) else {
        return 0;
    };
    match ItemResource::of(stack).component(&id) {
        Some(Tag::Compound(data)) => read_int(&data, ITEM_AIR),
        _ => 0,
    }
}

/// A copy of `stack` carrying `air`, keeping every other custom-data key.
fn with_item_air(stack: &ItemStack, air: i32) -> Option<ItemStack> {
    let id = ComponentId::new(CUSTOM_DATA)?;
    let mut data = match ItemResource::of(stack).component(&id) {
        Some(Tag::Compound(data)) => data,
        _ => Compound::new(),
    };
    write_int(&mut data, ITEM_AIR, air);
    let mut patch = Compound::new();
    patch.insert(CUSTOM_DATA.into(), Tag::Compound(data));
    let mut updated = stack.clone();
    updated.apply_components(&patch).ok()?;
    Some(updated)
}

/// Spend `amount` mL of the held item's air in place (`PressurizableItem.addAir(-30)`): the
/// live hand stack is edited through the pin's item access, never re-equipped.
fn spend_held_air(host: &mut dyn ServerHost, click: &BlockClick<'_>, amount: i32) {
    let Some(stack) = click.stack else {
        return;
    };
    let Some(updated) = with_item_air(stack, item_air(stack) - amount) else {
        return;
    };
    let place = ItemPlace::PlayerHand {
        player: click.player,
        hand: click.hand,
    };
    let _ = host.transaction(|host, tx| -> Result<bool, ()> {
        Ok(place.edit(host, tx, |stack| *stack = updated.clone()))
    });
}

/// One server tick of the charging station (`ChargingStationBlockEntity.tickServer`): the air
/// handler's tick (disperse, overpressure, vent), then the charge of the item in its slot.
fn station_tick(host: &mut dyn ServerHost, event: &mut BlockEntityTickEvent<'_>) {
    let mut saved = std::mem::take(&mut event.entity.nbt);
    let before = saved.clone();
    let Some(level) = level_in_place(host) else {
        event.entity.nbt = saved;
        return;
    };
    let pos = event.pos;
    let state = level.block_state(&*host, pos);
    let facing = state
        .and_then(|state| property(&*host, state, PROP_FACING))
        .and_then(|value| parse_direction(&value))
        .unwrap_or(Direction::North);
    let mut air = read_int(&saved, KEY_AIR);

    // 1. The connected sides (upstream: the rotation side and DOWN) and the network's
    //    dispersion to every strictly lower-pressure one.
    let mut links: Vec<Link> = Vec::new();
    for dir in [facing, Direction::Down] {
        if let Some(link) = connected_handler(&*host, level, pos, dir, OwnRules::Station(facing))
            && !links.iter().any(|other| other.pos == link.pos)
        {
            links.push(link);
        }
    }
    let theirs: Vec<Handler> = links.iter().map(|link| link.handler).collect();
    let (left, moved) = disperse_to_lower(
        Handler::new(air, charging::CHARGING_STATION_VOLUME),
        &theirs,
    );
    air = left;
    for (link, send) in links.iter().zip(moved) {
        send_air(level, link.pos, link.key, send);
    }

    // 2. The overpressure check (a tier-two handler, as every other machine).
    let prev_air = read_int(&saved, KEY_PREV_AIR);
    if overpressure_check(
        host,
        level,
        pos,
        OverpressureInput {
            air,
            volume: charging::CHARGING_STATION_VOLUME,
            danger: overpressure::DANGER_PRESSURE,
            critical: CRITICAL_PRESSURE,
            prev_air,
        },
    ) {
        event.entity.nbt = saved;
        return;
    }
    write_int(&mut saved, KEY_PREV_AIR, air);
    // 3. The vent: upstream gives the station a leaking side when nothing is connected.
    if links.is_empty() {
        air -= leak(air, charging::CHARGING_STATION_VOLUME);
    }
    write_int(&mut saved, KEY_AIR, air);

    // 4. The charge of the item in the slot (upstream's `findChargeable` and its loop).
    let mut item_changed = false;
    // `airToTransfer = (int)(CHARGING_STATION_CHARGE_RATE * speed multiplier)`.
    let rate = charging::charge_rate(upgrade_count(&*host, &event.entity.items, SPEED_UPGRADE));
    let mut station_air = air;
    let slot = event.entity.items.first().cloned().flatten();
    let spec = slot
        .as_ref()
        .filter(|stack| stack.count() == 1)
        .and_then(|stack| air_item(&stack.item().id(&*host)));
    if let (Some(stack), Some(spec)) = (slot, spec) {
        let tick = charging::charge(station_air, item_air(&stack), spec, rate);
        item_changed = tick.item_air != item_air(&stack);
        if item_changed && let Some(updated) = with_item_air(&stack, tick.item_air) {
            event.entity.items[0] = Some(updated);
        }
        station_air = tick.station_air;
    }
    // 5. The pad: its block state follows the dispenser upgrade in an upgrade slot
    //    (upstream's `onUpgradesChanged`, also for one a command put there), and with the
    //    upgrade the station charges everything on the block above it.
    let dispenser = upgrade_count(&*host, &event.entity.items, DISPENSER_UPGRADE);
    let pad_wanted = if dispenser > 0 { "true" } else { "false" };
    let pad_now = state.and_then(|state| property(&*host, state, PROP_CHARGE_PAD));
    let mut pad_changed = false;
    if pad_now.as_deref() != Some(pad_wanted) {
        pad_changed = host.set_block_property(pos, PROP_CHARGE_PAD, pad_wanted);
    }
    if dispenser > 0 {
        let (left, charged) = charge_pad(host, level, pos, station_air, rate);
        station_air = left;
        pad_changed |= charged;
    }
    if station_air != air {
        write_int(&mut saved, KEY_AIR, station_air);
    }
    let changed = saved != before || item_changed || pad_changed;
    event.entity.nbt = saved;
    if !changed {
        *event.reply = BlockEntityTickReply::Unchanged;
    }
}

/// The stack in one of the station's container slots, if any.
fn station_slot(host: &dyn Host, entity: BlockEntityRef, slot: u32) -> Option<ItemStack> {
    entity.item_slot(host, slot).ok().flatten()
}

/// How many of one upgrade item sit in a station's four upgrade slots
/// (`getUpgrades(ModUpgrades.SPEED)` and the other upgrade kinds count them).
fn upgrade_count(host: &dyn Host, items: &[Option<ItemStack>], upgrade: &str) -> u32 {
    items
        .iter()
        .skip(UPGRADE_SLOT_START as usize)
        .take(UPGRADE_SLOTS as usize)
        .flatten()
        .filter(|stack| stack.item().id(host) == upgrade)
        .count() as u32
}

/// Every slot of the station's container, read through its block entity handle.
fn station_items(host: &dyn Host, entity: BlockEntityRef) -> Vec<Option<ItemStack>> {
    (0..UPGRADE_SLOT_START + UPGRADE_SLOTS)
        .map(|slot| station_slot(host, entity, slot))
        .collect()
}

/// Put the held item into the station's container: an air item into the charge slot, an
/// upgrade (speed, dispenser) into the first free upgrade slot (upstream's menu slots,
/// without a screen).
fn station_insert(host: &mut dyn ServerHost, click: &BlockClick<'_>) -> Option<InteractionResult> {
    let stack = click.stack?;
    let id = stack.item().id(&*host);
    let is_air_item = air_item(&id).is_some();
    let is_upgrade = [SPEED_UPGRADE, DISPENSER_UPGRADE].contains(&id.as_str());
    if !is_air_item && !is_upgrade {
        return None;
    }
    let level = level_in_place(host)?;
    let entity = host.block_entity(level, click.pos)?;
    let slot = if is_air_item {
        if station_slot(&*host, entity, CHARGE_SLOT).is_some() {
            return None;
        }
        CHARGE_SLOT
    } else {
        (UPGRADE_SLOT_START..UPGRADE_SLOT_START + UPGRADE_SLOTS)
            .find(|slot| station_slot(&*host, entity, *slot).is_none())?
    };
    let place = ItemPlace::PlayerHand {
        player: click.player,
        hand: click.hand,
    };
    let resource = ItemResource::of(stack);
    let inserted = host
        .transaction(|host, tx| -> Result<bool, ()> {
            if place.extract(host, tx, &resource, 1) == 0 {
                return Ok(false);
            }
            Ok(entity
                .set_item_slot(host, tx, slot, Some(stack.clone()))
                .unwrap_or(false))
        })
        .unwrap_or(false);
    inserted.then_some(InteractionResult::SuccessServer)
}

/// Take a stack back into an empty hand: the charge slot first, then the upgrade slots.
fn station_extract(host: &mut dyn ServerHost, click: &BlockClick<'_>) -> Option<InteractionResult> {
    let level = level_in_place(host)?;
    let entity = host.block_entity(level, click.pos)?;
    let slot = if station_slot(&*host, entity, CHARGE_SLOT).is_some() {
        CHARGE_SLOT
    } else {
        (UPGRADE_SLOT_START..UPGRADE_SLOT_START + UPGRADE_SLOTS)
            .rev()
            .find(|slot| station_slot(&*host, entity, *slot).is_some())?
    };
    let current = station_slot(&*host, entity, slot)?;
    let place = ItemPlace::PlayerHand {
        player: click.player,
        hand: click.hand,
    };
    let resource = ItemResource::of(&current);
    let took = host
        .transaction(|host, tx| -> Result<bool, ()> {
            if place.insert(host, tx, &resource, 1) == 0 {
                return Ok(false);
            }
            Ok(entity.set_item_slot(host, tx, slot, None).unwrap_or(false))
        })
        .unwrap_or(false);
    took.then_some(InteractionResult::SuccessServer)
}

/// Where one pad-charged stack lives: a dropped item entity, or a player's inventory slot.
enum PadTarget {
    Item(ItemEntityRef),
    Slot(ItemPlace),
}

/// The player inventory slots a pad charge visits, as `ItemPlace::PlayerSlot` numbers them:
/// upstream iterates the whole `Inventory` (main, armour, off hand).
fn pad_player_slots() -> impl Iterator<Item = i32> {
    (0..36).chain(100..=103).chain([OFF_HAND_SLOT])
}

/// The pad's charge (`ChargingStationBlockEntity.findChargeable`'s dispenser branch): every
/// air item on the block above the station - a dropped item's stack, or a player's single
/// inventory stacks - is charged from the station's air after the slot's item. A player's
/// stack counts only when it is exactly one item, as upstream's `getCount() == 1`.
/// Returns the station's air and whether anything moved.
fn charge_pad(
    host: &mut dyn ServerHost,
    level: LevelRef,
    pos: [i32; 3],
    station_air: i32,
    transfer: i32,
) -> (i32, bool) {
    let [min, max] = charging::pad_box(pos);
    let Some(entities) = level.entities_in(&*host, min, max) else {
        return (station_air, false);
    };
    let mut handlers: Vec<(PadTarget, charging::AirItem, i32)> = Vec::new();
    for entity in entities {
        // The engine already narrows the query to the box; the pure rule re-checks the exact
        // AABB intersection upstream's getEntitiesOfClass does.
        let Some(bounds) = entity.bounding_box(&*host) else {
            continue;
        };
        if !charging::on_pad(pos, bounds) {
            continue;
        }
        if let Some(item) = host.item_entity(entity) {
            let Some(stack) = item.stack(&*host) else {
                continue;
            };
            if let Some(spec) = air_item(&stack.item().id(&*host)) {
                handlers.push((PadTarget::Item(item), spec, item_air(&stack)));
            }
        } else if let Some(uuid) = entity.known_uuid(&*host)
            && host.player(uuid).is_some()
        {
            for slot in pad_player_slots() {
                let place = ItemPlace::PlayerSlot { player: uuid, slot };
                let Some(stack) = place.stack(&mut *host) else {
                    continue;
                };
                if stack.count() != 1 {
                    continue;
                }
                if let Some(spec) = air_item(&stack.item().id(&*host)) {
                    handlers.push((PadTarget::Slot(place), spec, item_air(&stack)));
                }
            }
        }
        // Any other entity: this port models no air handler on entities (drones are not
        // ported), so upstream's capability query has nothing to charge here.
    }
    if handlers.is_empty() {
        return (station_air, false);
    }
    let specs: Vec<(i32, charging::AirItem)> = handlers
        .iter()
        .map(|(_, spec, air)| (*air, *spec))
        .collect();
    let (mut left, airs) = charging::charge_all(station_air, &specs, transfer);
    let mut changed = false;
    for ((target, _, before), after) in handlers.into_iter().zip(airs) {
        if after == before {
            continue;
        }
        let wrote = match target {
            PadTarget::Item(item) => item
                .stack(&*host)
                .and_then(|stack| with_item_air(&stack, after))
                .is_some_and(|updated| matches!(item.set_stack(&mut *host, updated), Ok(true))),
            PadTarget::Slot(place) => host
                .transaction(|host, tx| -> Result<bool, ()> {
                    Ok(place.edit(host, tx, |stack| {
                        if let Some(updated) = with_item_air(stack, after) {
                            *stack = updated;
                        }
                    }))
                })
                .unwrap_or(false),
        };
        if wrote {
            changed = true;
        } else {
            // The move did not happen: the air stays in the station (never lost).
            left += after - before;
        }
    }
    (left, changed)
}

// ---------------------------------------------------------------------------
// The machine tick
// ---------------------------------------------------------------------------

/// One server tick (`native_block_entity_tick`, API 17) of the machine `kind`.
///
/// The order is upstream's: the air handler's tick (disperse to a lower-pressure connected
/// machine, then vent what a lone handler cannot keep), the machine itself, the dynamo's push
/// into the block its coil faces, then the block state.
pub(crate) fn tick(host: &mut dyn ServerHost, event: &mut BlockEntityTickEvent<'_>, kind: Kind) {
    let mut saved = std::mem::take(&mut event.entity.nbt);
    let before = saved.clone();
    let Some(level) = level_in_place(host) else {
        event.entity.nbt = saved;
        return;
    };
    let pos = event.pos;
    let now = level.game_time(&*host).unwrap_or(0).max(0) as u64;
    let state = level.block_state(&*host, pos);
    let facing = state
        .and_then(|state| property(&*host, state, PROP_FACING))
        .and_then(|value| parse_direction(&value))
        .unwrap_or_else(|| kind.default_facing());
    let active_now = state.and_then(|state| property(&*host, state, PROP_ACTIVE));
    let air_face = facing.opposite();

    let mut air = read_int(&saved, KEY_AIR);
    let mut energy = read_int(&saved, KEY_ENERGY).clamp(0, ENERGY_CAPACITY);
    let temperature = read_double(&saved, KEY_TEMPERATURE).unwrap_or(AMBIENT_TEMPERATURE);
    // The hull exchanger's tick comes before the machine's own (`defaultServerTick`):
    // exchange with the heat handlers around it, then run the machine on the result.
    let heat_links = heat_connections(&*host, level, pos, OwnHeat::Machine);
    let temperature = if heat_links.is_empty() {
        temperature
    } else {
        let own = Exchanger::new(kind.heat_capacity(), heat::DEFAULT_RESISTANCE, temperature);
        run_heat_tick(level, own, &heat_links).temperature
    };

    // 1. The air handler's tick: disperse to a lower-pressure connected handler, then (below)
    //    vent what a lone handler cannot keep.
    let mut connected = false;
    if let Some(seen) = air_neighbour(&*host, level, pos, air_face) {
        connected = true;
        let (mine, theirs) = disperse((air, kind.volume()), (seen.air, seen.volume));
        air = mine;
        send_air(level, seen.pos, seen.key, theirs - seen.air);
    }

    // 1b. Upstream's `MachineAirHandler.doOverpressureChecks`, between the dispersion and the
    //     leak: a handler that gained air above its danger pressure may explode.
    let prev_air = read_int(&saved, KEY_PREV_AIR);
    if overpressure_check(
        host,
        level,
        pos,
        OverpressureInput {
            air,
            volume: kind.volume(),
            danger: overpressure::DANGER_PRESSURE,
            critical: CRITICAL_PRESSURE,
            prev_air,
        },
    ) {
        // The blasting handler is gone; nothing else this tick could write to it.
        event.entity.nbt = saved;
        return;
    }
    write_int(&mut saved, KEY_PREV_AIR, air);
    if !connected && kind == Kind::Flux {
        air -= leak(air, kind.volume());
    }

    // 2. The machine itself, from the pure runtime.
    let run = match kind {
        Kind::Flux => {
            let mut machine = FluxCompressor::with_rates(
                energy,
                air,
                temperature,
                read_double(&saved, KEY_AIR_RATE).unwrap_or(0.0),
                read_int(&saved, KEY_FE_RATE),
            );
            machine.set_air_buffer(read_double(&saved, KEY_AIR_BUFFER).unwrap_or(0.0));
            let run = machine.tick(now);
            air = machine.air;
            energy = machine.energy;
            write_double(&mut saved, KEY_TEMPERATURE, machine.heat.temperature);
            write_double(&mut saved, KEY_AIR_RATE, machine.air_per_tick());
            write_int(&mut saved, KEY_FE_RATE, machine.rf_per_tick());
            write_double(&mut saved, KEY_AIR_BUFFER, machine.air_buffer());
            run
        }
        Kind::Dynamo => {
            let mut machine = PneumaticDynamo::with_rates(
                energy,
                air,
                temperature,
                read_int(&saved, KEY_AIR_RATE),
                read_int(&saved, KEY_FE_RATE),
            );
            let run = machine.tick(now);
            air = machine.air;
            energy = machine.energy;
            write_double(&mut saved, KEY_TEMPERATURE, machine.heat.temperature);
            write_int(&mut saved, KEY_AIR_RATE, machine.air_per_tick());
            write_int(&mut saved, KEY_FE_RATE, machine.rf_per_tick());
            run
        }
    };

    // 3. The dynamo pushes up to twice its rate into the block the coil faces, through the
    //    engine's own energy capability on that block (upstream's `Capabilities.Energy.BLOCK`
    //    both ways). Its own buffer is written here: a block entity out of the world for its
    //    tick answers no capability, so it cannot take its FE back through one.
    if kind == Kind::Dynamo && run.fe_made > 0 {
        let out = offset(pos, facing);
        let offered = energy.min(run.fe_made.saturating_mul(2));
        if offered > 0
            && let Some(target) = level.capability(host, &ENERGY, out, Some(facing.opposite()))
        {
            let asked = offered as u32;
            let moved = host
                .transaction(|host, tx| Ok::<u32, ()>(target.insert(host, tx, asked)))
                .unwrap_or(0)
                .min(asked);
            if moved > 0 {
                energy -= moved as i32;
            }
        }
    }

    write_int(&mut saved, KEY_AIR, air);
    write_int(&mut saved, KEY_ENERGY, energy);

    // 4. `active` changes on the machine's own cadence, as upstream writes it.
    let wanted = if run.ran { "true" } else { "false" };
    let mut touched = saved != before;
    if active_now.as_deref() != Some(wanted) && now & kind.active_mask() == 0 {
        host.set_block_property(pos, PROP_ACTIVE, wanted);
        touched = true;
    }
    event.entity.nbt = saved;
    // An idle machine leaves the chunk alone: the retired bundle marked it changed every tick.
    if !touched {
        *event.reply = BlockEntityTickReply::Unchanged;
    }
}

// ---------------------------------------------------------------------------
// The heat network
// ---------------------------------------------------------------------------

/// Which heat block stands at a position (`ModBlocks.HEAT_PIPE`, `HEAT_SINK`).
/// The compressed iron block is the same family upstream and is not ported.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum HeatKind {
    Pipe,
    Sink,
}

impl HeatKind {
    /// The heat block a block id is, or `None` for anything else.
    fn of(id: &str) -> Option<Self> {
        match id {
            HEAT_PIPE => Some(Self::Pipe),
            HEAT_SINK => Some(Self::Sink),
            _ => None,
        }
    }

    /// The hull exchanger's thermal capacity (`HeatSinkBlockEntity` sets 5 on
    /// its own; the pipe keeps the registry default 1).
    fn capacity(self) -> f64 {
        match self {
            Self::Pipe => heat::PIPE_CAPACITY,
            Self::Sink => heat::SINK_CAPACITY,
        }
    }
}

/// A connected heat exchanger, read from its own saved compound.
struct HeatLink {
    pos: [i32; 3],
    /// The side of the node this connection leaves through (the pipe shows it in
    /// its block state).
    side: Side,
    exchanger: Exchanger,
}

/// What a block's own heat exchanger accepts, upstream's `getHeatExchanger(side)`:
/// a machine or a pipe answers every side; a heat sink only the side it faces.
#[derive(Clone, Copy)]
enum OwnHeat {
    Machine,
    Pipe,
    Sink(Direction),
}

impl OwnHeat {
    fn accepts(self, side: Direction) -> bool {
        match self {
            Self::Sink(facing) => facing == side,
            Self::Machine | Self::Pipe => true,
        }
    }
}

/// The heat exchanger a block at `pos` reaches on `dir`, if the neighbour there has
/// one and accepts the face pointing back (`getHeatExchanger` on both ends).
///
/// A machine takes every side, a heat pipe every side, a heat sink only the block it
/// was placed on. Blocks without a heat exchanger (air, stone, tubes) answer nothing:
/// upstream's block heat properties (lava, ice, furnaces) are not modelled.
fn heat_link(
    host: &dyn ServerHost,
    level: LevelRef,
    pos: [i32; 3],
    dir: Direction,
) -> Option<HeatLink> {
    let at = offset(pos, dir);
    let block = level.block(host, at)?;
    let id = block.id(host);
    let capacity = if let Some(kind) = HeatKind::of(&id) {
        if kind == HeatKind::Sink && !sink_attached(host, level, at, dir) {
            return None;
        }
        kind.capacity()
    } else {
        Kind::of(&id)?.heat_capacity()
    };
    let entity = host.block_entity(level, at)?;
    let data = entity.data(host).unwrap_or_default();
    Some(HeatLink {
        pos: at,
        side: side_of_direction(dir)?,
        exchanger: Exchanger::new(
            capacity,
            heat::DEFAULT_RESISTANCE,
            read_double(&data, KEY_TEMPERATURE).unwrap_or(AMBIENT_TEMPERATURE),
        ),
    })
}

/// `HeatSinkBlockEntity.getHeatExchanger(dir)`: the sink answers only on the side it
/// faces (the block it was placed on).
fn sink_attached(host: &dyn Host, level: LevelRef, sink: [i32; 3], dir: Direction) -> bool {
    level
        .block_state(host, sink)
        .and_then(|state| property(host, state, PROP_FACING))
        .and_then(|value| parse_direction(&value))
        == Some(dir.opposite())
}

/// Every heat exchanger connected to the block at `pos` through `own`.
fn heat_connections(
    host: &dyn ServerHost,
    level: LevelRef,
    pos: [i32; 3],
    own: OwnHeat,
) -> Vec<HeatLink> {
    Side::ALL
        .into_iter()
        .filter_map(|side| {
            let dir = direction(side);
            if !own.accepts(dir) {
                return None;
            }
            heat_link(host, level, pos, dir)
        })
        .collect()
}

/// One node's exchanger tick: exchange with every connected neighbour, queue the
/// other half to each, and answer the node's new temperature.
///
/// A write made inside a block entity's tick is overwritten by that tick's
/// write-back, so the neighbour's half goes through `apply_pending`, like the air
/// network's sends.
fn run_heat_tick(level: LevelRef, own: Exchanger, links: &[HeatLink]) -> Exchanger {
    let mut node = own;
    let neighbours: Vec<Exchanger> = links.iter().map(|link| link.exchanger).collect();
    let received = heat::node_tick(&mut node, &neighbours);
    for (link, delta) in links.iter().zip(received) {
        send_heat(level, link.pos, delta);
    }
    node
}

/// One server tick of a heat pipe: exchange with every adjacent heat handler and
/// show the connections on its six block-state booleans (`HeatPipeBlock.recalculateState`).
fn heat_pipe_tick(host: &mut dyn ServerHost, event: &mut BlockEntityTickEvent<'_>) {
    let mut saved = std::mem::take(&mut event.entity.nbt);
    let before = saved.clone();
    let Some(level) = level_in_place(host) else {
        event.entity.nbt = saved;
        return;
    };
    let pos = event.pos;
    let links = heat_connections(&*host, level, pos, OwnHeat::Pipe);
    let own = Exchanger::new(
        heat::PIPE_CAPACITY,
        heat::DEFAULT_RESISTANCE,
        read_double(&saved, KEY_TEMPERATURE).unwrap_or(AMBIENT_TEMPERATURE),
    );
    let node = run_heat_tick(level, own, &links);
    write_double(&mut saved, KEY_TEMPERATURE, node.temperature);
    if let Some(state) = level.block_state(&*host, pos) {
        for side in Side::ALL {
            let wanted = if links.iter().any(|link| link.side == side) {
                "true"
            } else {
                "false"
            };
            if property(&*host, state, side.name()).as_deref() != Some(wanted) {
                host.set_block_property(pos, side.name(), wanted);
            }
        }
    }
    let changed = saved != before;
    event.entity.nbt = saved;
    if !changed {
        *event.reply = BlockEntityTickReply::Unchanged;
    }
}

/// One server tick of a heat sink (`HeatSinkBlockEntity.tickServer`): its hull
/// exchanger ticks, then its air exchanger ticks and resets to ambient.
fn heat_sink_tick(host: &mut dyn ServerHost, event: &mut BlockEntityTickEvent<'_>) {
    let mut saved = std::mem::take(&mut event.entity.nbt);
    let before = saved.clone();
    let Some(level) = level_in_place(host) else {
        event.entity.nbt = saved;
        return;
    };
    let pos = event.pos;
    let facing = level
        .block_state(&*host, pos)
        .and_then(|state| property(&*host, state, PROP_FACING))
        .and_then(|value| parse_direction(&value))
        .unwrap_or(Direction::North);
    let links = heat_connections(&*host, level, pos, OwnHeat::Sink(facing));
    let own = Exchanger::new(
        heat::SINK_CAPACITY,
        heat::DEFAULT_RESISTANCE,
        read_double(&saved, KEY_TEMPERATURE).unwrap_or(AMBIENT_TEMPERATURE),
    );
    let mut node = run_heat_tick(level, own, &links);
    // The air exchanger is a second, non-ticking node: the hull exchange above,
    // then its own tick (which exchanges back) and its reset to 300 K.
    let mut air = heat::sink_air();
    let delta = heat::exchange(&air, &node, heat::divider(links.len()));
    node.add_heat(delta);
    air.add_heat(-delta);
    let back = heat::exchange(&node, &air, heat::divider(1));
    node.add_heat(-back);
    write_double(&mut saved, KEY_TEMPERATURE, node.temperature);
    let changed = saved != before;
    event.entity.nbt = saved;
    if !changed {
        *event.reply = BlockEntityTickReply::Unchanged;
    }
}

/// One handler's overpressure inputs: its air and volume, its tier's two pressures, and the
/// air at the end of its previous handler tick.
struct OverpressureInput {
    air: i32,
    volume: i32,
    danger: f32,
    critical: f32,
    prev_air: i32,
}

/// Upstream's `MachineAirHandler.doOverpressureChecks`: a handler that gained air since its
/// previous handler tick and stands above its tier's danger pressure draws the level's random
/// and may explode or creak. Answers true when the block was destroyed.
///
/// The draw comes from the level's own stream, as upstream's `world.random` does, and only
/// when the check runs, so a skipped check moves no later vanilla draw.
fn overpressure_check(
    host: &mut dyn ServerHost,
    level: LevelRef,
    pos: [i32; 3],
    input: OverpressureInput,
) -> bool {
    let OverpressureInput {
        air,
        volume,
        danger,
        critical,
        prev_air,
    } = input;
    let p = pressure(air, volume);
    if air <= prev_air || p <= danger {
        return false;
    }
    let draw = level
        .with_random(host, |random| random.next_float())
        .unwrap_or(0.0);
    match overpressure::check(p, danger, critical, true, draw) {
        Overpressure::Explode => {
            explode(host, level, pos);
            true
        }
        Overpressure::Creak => {
            // Upstream plays `ModSounds.CREAK`; the SDK exports no sound path for a block
            // tick, so the creak is a readout line only (recorded deviation).
            say(host, format!("PCC creak at {pos:?} bar={p:.3}"));
            false
        }
        Overpressure::Nothing => false,
    }
}

/// Upstream's blast and removal: `world.explode(null, x+0.5, y+0.5, z+0.5, 1.0F, BLOCK)` then
/// `world.destroyBlock(pos, false)` (no drops from the block itself; the blast's own blocks
/// drop by vanilla's rule).
///
/// At this port's blocks (explosion resistance 10) a radius-1 blast destroys nothing around
/// it: a ray spends its whole power entering the source block's own cell. The blast is still
/// upstream's call, and its result is printed for the harness log.
fn explode(host: &mut dyn ServerHost, level: LevelRef, pos: [i32; 3]) {
    let [x, y, z] = pos;
    let center = [f64::from(x) + 0.5, f64::from(y) + 0.5, f64::from(z) + 0.5];
    let blast = level.explode(
        host,
        None,
        center,
        1.0,
        false,
        ExplosionInteraction::Block,
        ExplosionSettings::default(),
    );
    let removed = level.remove_block(host, pos, false);
    let blast = match blast {
        Ok(()) => "ok".to_owned(),
        Err(error) => format!("{error:?}"),
    };
    say(
        host,
        format!("PCE overpressure at {pos:?} blast={blast} removed={removed}"),
    );
}

/// The facing property of a block, the charging station's connection side.
fn station_facing(host: &dyn Host, level: LevelRef, pos: [i32; 3]) -> Direction {
    level
        .block_state(host, pos)
        .and_then(|state| property(host, state, PROP_FACING))
        .and_then(|value| parse_direction(&value))
        .unwrap_or(Direction::North)
}

/// The machine's air handler on `dir`, if a slice-1 machine, one of the tubes or the junction
/// connects back.
///
/// The pneumatic face of both machines is `facing.opposite`, as
/// `canConnectPneumatic(side) { side == getRotation().getOpposite() }` says: a neighbour at
/// `dir` reaches us only through its own pneumatic face, so its `facing` must be `dir`. A tube
/// (`PressureTubeBlockEntity.canConnectPneumatic`) accepts every side but the closed or
/// module-blocked ones; the junction accepts every side off its axis.
fn air_neighbour(
    host: &dyn ServerHost,
    level: LevelRef,
    pos: [i32; 3],
    dir: Direction,
) -> Option<Neighbour> {
    // A machine accepts whatever side reaches it: its own face set is the one `dir` already is.
    let link = connected_handler(host, level, pos, dir, OwnRules::Machine)?;
    Some(Neighbour {
        pos: link.pos,
        key: link.key,
        air: link.handler.air,
        volume: link.handler.volume,
    })
}

/// A connected neighbour, read from its own saved compound.
struct Neighbour {
    pos: [i32; 3],
    /// The saved key a send to it must write.
    key: &'static str,
    air: i32,
    volume: i32,
}

/// Which handler stands at `pos`, if one does.
fn handler_kind_at(host: &dyn Host, level: LevelRef, pos: [i32; 3]) -> Option<HandlerKind> {
    let block = level.block(host, pos)?;
    HandlerKind::of(&block.id(host))
}

// ---------------------------------------------------------------------------
// The tube tick
// ---------------------------------------------------------------------------

/// One server tick of a pressure tube (`PressureTubeBlockEntity.tickServer` plus its air
/// handler's `MachineAirHandler.disperseAir`).
///
/// The order is upstream's: find what is connected, disperse to the lower-pressure neighbours,
/// vent if the tube is a dead end, then show the connections on the block state.
fn tube_tick(host: &mut dyn ServerHost, event: &mut BlockEntityTickEvent<'_>) {
    let mut saved = std::mem::take(&mut event.entity.nbt);
    let before = saved.clone();
    let Some(level) = level_in_place(host) else {
        event.entity.nbt = saved;
        return;
    };
    let pos = event.pos;
    let Some(tube) = level
        .block(&*host, pos)
        .and_then(|block| Tube::of(&block.id(&*host)))
    else {
        event.entity.nbt = saved;
        return;
    };
    let volume = tube.volume();
    let air = read_int(&saved, KEY_AIR);
    let closed = closed_sides(&saved);
    let rules = TubeRules::of(&saved);

    // 1. The connected sides: every face that reaches an air handler and whose rules accept
    //    it (`canConnectPneumatic`: closed sides, modules and an inline module's axis).
    let mut connected = Sides::NONE;
    let mut links: Vec<Link> = Vec::new();
    for side in Side::ALL {
        if let Some(link) =
            connected_handler(&*host, level, pos, direction(side), OwnRules::Tube(rules))
        {
            connected.insert(side);
            links.push(link);
        }
    }

    // 2. The network's dispersion: each strictly lower-pressure neighbour takes its share of
    //    the air by volume, and the tube keeps the rest (never backwards). A regulator on a
    //    side caps what leaves through it, so that neighbour stops at the threshold
    //    (`RegulatorModule.getMaxDispersion`). The air leaves this tube now and reaches the
    //    neighbour at `level_tick_post` (`apply_pending`).
    let mine = Handler::new(air, volume);
    let theirs: Vec<Handler> = links.iter().map(|link| link.handler).collect();
    let (left, moved) = disperse_to_lower(mine, &theirs);
    let mut air = left;
    let regulators = regulator_sides(&saved);
    let flows = flow_sides(&saved);
    // What the flow detectors on this tube counted this tick: the air it actually sent
    // through their sides (`FlowDetectorModule.onAirDispersion`), reset every tick.
    let mut flow = 0;
    let threshold = regulator::threshold(
        level
            .dimension()
            .id(&*host)
            .as_deref()
            .map_or(0, |dimension| redstone_at(dimension, pos)),
    );
    for (link, send) in links.iter().zip(moved) {
        let allowed = if regulators.has(link.side) {
            send.min(regulator::max_dispersion(
                threshold,
                link.handler.pressure(),
                link.handler.volume,
            ))
        } else {
            send
        };
        // What the regulator held back stays in this tube: upstream subtracts only the air it
        // actually disperses (`addAir(-air)` after the cap), never the whole share.
        air += send - allowed;
        if flows.has(link.side) {
            flow += allowed;
        }
        send_air(level, link.pos, link.key, allowed);
    }

    // 2b. The overpressure check - or, with a safety valve on the tube, its branch
    //     (`MachineAirHandler.tick`'s `safetyLeakDir`): the valve replaces the check, caps
    //     the pressure at the tube's critical one and vents from its side above its threshold.
    let prev_air = read_int(&saved, KEY_PREV_AIR);
    let valve_venting = if valve_sides(&saved).is_empty() {
        if overpressure_check(
            host,
            level,
            pos,
            OverpressureInput {
                air,
                volume,
                danger: tube.danger_pressure(),
                critical: tube.critical_pressure(),
                prev_air,
            },
        ) {
            event.entity.nbt = saved;
            return;
        }
        false
    } else {
        let threshold = safety_valve::threshold(tube.danger_pressure());
        let was_venting = read_int(&saved, KEY_SAFETY_LEAKING) != 0;
        let venting = safety_valve::venting(pressure(air, volume), threshold, was_venting);
        write_int(&mut saved, KEY_SAFETY_LEAKING, i32::from(venting));
        air = safety_valve::capped_air(air, volume, tube.critical_pressure());
        venting
    };
    write_int(&mut saved, KEY_PREV_AIR, air);

    // 3. The leak: the safety valve's vent while it is venting, else a dead end vents what
    //    it cannot keep (a closed side stops the dead-end vent). A module also stops it:
    //    upstream's `couldLeak` is false as soon as any module sits on the tube.
    if valve_venting {
        air -= leak(air, volume);
    } else if module_sides(&saved).is_empty() && tube_leaks(connected, closed) {
        air -= tube_leak(air, volume);
    }
    write_int(&mut saved, KEY_AIR, air);

    // 3b. The modules' redstone levels, published for `block_signal` (it gets no level handle
    //     and no block entity), and the neighbours re-notified when a level changed, as
    //     `AbstractRedstoneEmittingModule.setRedstone` calls `updateNeighbors` only then.
    let gauges = gauge_sides(&saved);
    if (!gauges.is_empty() || !flows.is_empty())
        && let Some(dimension) = level.dimension().id(&*host)
    {
        let readings = ModuleReadings {
            gauge: ModuleReading {
                sides: gauges.to_bits(),
                level: gauge::redstone(pressure(air, volume)),
            },
            flow: ModuleReading {
                sides: flows.to_bits(),
                level: flow::redstone(flow),
            },
        };
        if publish_signals(&dimension, pos, readings)
            && let Some(state) = level.block_state(&*host, pos)
        {
            let _ = level.update_neighbors(host, pos, state, NeighbourUpdate::Neighbours);
        }
    }
    // 4. The six connection booleans the blockstate draws (upstream's model data).
    let shown = visual_sides(connected, closed);
    let mut touched = saved != before;
    if let Some(state) = level.block_state(&*host, pos) {
        // `KNOWN_SHAPE`: these writes must not trigger neighbour shape updates.
        // The tubes stand on the chorus-plant `PipeBlock` template, whose
        // neighbour update recomputes every side from adjacency alone
        // (`pipe_connects`: same block or the `connects_to` tag) — it would
        // flip a wrench-closed side straight back to true whenever a
        // neighbour's own write triggered it (hosted runs 49658851343 /
        // 49660578351: tick read back east=false, rest state east=true).
        // Clients are still told (`CLIENTS`).
        let flags = (BlockUpdateFlags::CLIENTS | BlockUpdateFlags::KNOWN_SHAPE).bits();
        for side in Side::ALL {
            let wanted = if shown.has(side) { "true" } else { "false" };
            if property(&*host, state, side.name()).as_deref() != Some(wanted) {
                host.set_block_property_with(pos, side.name(), wanted, flags);
                touched = true;
            }
        }
    }
    event.entity.nbt = saved;
    if !touched {
        *event.reply = BlockEntityTickReply::Unchanged;
    }
}

/// The junction's `axis` block state: the one axis no side connects through
/// (`BlockStateProperties.AXIS`, default `y`).
fn junction_axis(host: &dyn Host, level: LevelRef, pos: [i32; 3]) -> Option<Axis> {
    let state = level.block_state(host, pos)?;
    property(host, state, PROP_AXIS).and_then(|value| Axis::of_name(&value))
}

/// One server tick of the tube junction (`TubeJunctionBlockEntity`): each of its two air
/// handlers ticks on its own - dispersion among the neighbours of its crossing axis, then its
/// own overpressure check - and neither vents: upstream never gives a junction handler a leak
/// direction (`PressureTubeBlockEntity.tickServer` is what calls `setSideLeaking`, and the
/// junction is not a pressure tube).
fn junction_tick(host: &mut dyn ServerHost, event: &mut BlockEntityTickEvent<'_>) {
    let mut saved = std::mem::take(&mut event.entity.nbt);
    let before = saved.clone();
    let Some(level) = level_in_place(host) else {
        event.entity.nbt = saved;
        return;
    };
    let pos = event.pos;
    let Some(axis) = junction_axis(&*host, level, pos) else {
        event.entity.nbt = saved;
        return;
    };
    // [main, second], upstream's `airHandler` and `tube2Handler`.
    let mut airs = [read_int(&saved, KEY_AIR), read_int(&saved, KEY_AIR2)];
    // Each handler keeps its own `prevAir` for its own overpressure check.
    let mut prev = [
        read_int(&saved, KEY_PREV_AIR),
        read_int(&saved, KEY_PREV_AIR2),
    ];
    // One tick per handler, upstream's `airHandlerMap.keySet().forEach(h -> h.tick(this))`.
    for channel in Channel::ALL {
        let index = channel.index();
        let mut links: Vec<Link> = Vec::new();
        for side in Side::ALL {
            if junction::channel(axis, side) != Some(channel) {
                continue;
            }
            if let Some(link) = connected_handler(
                &*host,
                level,
                pos,
                direction(side),
                OwnRules::Junction(axis),
            ) {
                links.push(link);
            }
        }
        let theirs: Vec<Handler> = links.iter().map(|link| link.handler).collect();
        let (left, moved) = disperse_to_lower(Handler::new(airs[index], junction::VOLUME), &theirs);
        airs[index] = left;
        for (link, send) in links.iter().zip(moved) {
            send_air(level, link.pos, link.key, send);
        }
        if overpressure_check(
            host,
            level,
            pos,
            OverpressureInput {
                air: airs[index],
                volume: junction::VOLUME,
                danger: junction::DANGER_PRESSURE,
                critical: CRITICAL_PRESSURE,
                prev_air: prev[index],
            },
        ) {
            event.entity.nbt = saved;
            return;
        }
        prev[index] = airs[index];
    }
    write_int(&mut saved, KEY_AIR, airs[0]);
    write_int(&mut saved, KEY_AIR2, airs[1]);
    write_int(&mut saved, KEY_PREV_AIR, prev[0]);
    write_int(&mut saved, KEY_PREV_AIR2, prev[1]);
    let changed = saved != before;
    event.entity.nbt = saved;
    if !changed {
        *event.reply = BlockEntityTickReply::Unchanged;
    }
}

/// A connected air handler as a tube sees it.
struct Link {
    pos: [i32; 3],
    /// The tube's own side the connection leaves through (the regulator caps by it).
    side: Side,
    /// The saved key a send to that handler must write (the junction has two handlers).
    key: &'static str,
    handler: Handler,
}

/// The compound key one of a junction's channels is saved under.
fn channel_key(channel: Channel) -> &'static str {
    match channel {
        Channel::Main => KEY_AIR,
        Channel::Second => KEY_AIR2,
    }
}

/// The handler a tube reaches on `dir`, if the neighbour accepts a connection on the face
/// pointing back: a machine on its pneumatic face, another tube on any side its rules accept,
/// or the junction on any side off its axis. Both ends' saved rules apply
/// (`canConnectPneumatic` on each).
fn connected_handler(
    host: &dyn ServerHost,
    level: LevelRef,
    pos: [i32; 3],
    dir: Direction,
    own: OwnRules,
) -> Option<Link> {
    let side = side_of_direction(dir)?;
    if !own.accepts(side) {
        return None;
    }
    let at = offset(pos, dir);
    let kind = handler_kind_at(host, level, at)?;
    let back = side.opposite();
    match kind {
        HandlerKind::Machine(_) => {
            let state = level.block_state(host, at)?;
            let facing =
                property(host, state, PROP_FACING).and_then(|value| parse_direction(&value))?;
            if facing != dir {
                return None;
            }
        }
        HandlerKind::Station => {
            // The station accepts a connection on its facing side or DOWN.
            let state = level.block_state(host, at)?;
            let facing = property(host, state, PROP_FACING)
                .and_then(|value| parse_direction(&value))
                .unwrap_or(Direction::North);
            if !OwnRules::Station(facing).accepts(back) {
                return None;
            }
        }
        _ => {}
    }
    let entity = host.block_entity(level, at)?;
    let data = entity.data(host).unwrap_or_default();
    let (handler, key) = match kind {
        HandlerKind::Machine(_) => (
            Handler::new(read_int(&data, KEY_AIR), kind.volume()),
            KEY_AIR,
        ),
        HandlerKind::Tube(_) => {
            // The tube's own rules on the face pointing back: a closed side, a module, or an
            // inline module on another axis refuses the connection.
            if !TubeRules::of(&data).accepts(back) {
                return None;
            }
            (
                Handler::new(read_int(&data, KEY_AIR), kind.volume()),
                KEY_AIR,
            )
        }
        HandlerKind::Junction => {
            // The junction connects off its axis only, and the face reaches the handler
            // whose crossing axis it lies on (`getAirHandler`).
            let axis = junction_axis(host, level, at)?;
            let (channel, air) = junction::handler_air(
                axis,
                back,
                read_int(&data, KEY_AIR),
                read_int(&data, KEY_AIR2),
            )?;
            (Handler::new(air, kind.volume()), channel_key(channel))
        }
        HandlerKind::Station => (
            Handler::new(read_int(&data, KEY_AIR), kind.volume()),
            KEY_AIR,
        ),
    };
    Some(Link {
        pos: at,
        side,
        key,
        handler,
    })
}

/// What a handler's own sides accept (`canConnectPneumatic`): a machine accepts every side
/// reaching its pneumatic face, a tube its saved rules, the junction every side off its axis,
/// the charging station its facing side and `down`.
#[derive(Clone, Copy, Debug)]
enum OwnRules {
    Machine,
    Tube(TubeRules),
    Junction(Axis),
    Station(Direction),
}

impl OwnRules {
    /// Whether this handler accepts a connection on `side`.
    fn accepts(self, side: Side) -> bool {
        match self {
            Self::Machine => true,
            Self::Tube(rules) => rules.accepts(side),
            Self::Junction(axis) => junction::connects(axis, side),
            // `ChargingStationBlockEntity.canConnectPneumatic`: getRotation() or DOWN.
            Self::Station(facing) => side_of_direction(facing) == Some(side) || side == Side::Down,
        }
    }
}

/// The wrench-closed sides saved on a tube's compound.
fn closed_sides(nbt: &Compound) -> Sides {
    Sides::from_bits((read_int(nbt, KEY_CLOSED_SIDES) & 0b11_1111) as u8)
}

/// The safety-valve module sides saved on a tube's compound.
fn valve_sides(nbt: &Compound) -> Sides {
    module_sides_of(nbt, Module::SafetyValve)
}

/// The pressure-gauge module sides saved on a tube's compound.
fn gauge_sides(nbt: &Compound) -> Sides {
    module_sides_of(nbt, Module::PressureGauge)
}

/// The regulator module sides saved on a tube's compound (upstream allows one inline module).
fn regulator_sides(nbt: &Compound) -> Sides {
    module_sides_of(nbt, Module::Regulator)
}

/// The flow-detector module sides saved on a tube's compound (inline too).
fn flow_sides(nbt: &Compound) -> Sides {
    module_sides_of(nbt, Module::FlowDetector)
}

/// One module type's sides saved on a tube's compound.
fn module_sides_of(nbt: &Compound, module: Module) -> Sides {
    Sides::from_bits((read_int(nbt, module.key()) & 0b11_1111) as u8)
}

/// Every module side: one module fits a side upstream (`mayPlaceModule`), so the union is the
/// "a module sits here" test and what the readout prints.
fn module_sides(nbt: &Compound) -> Sides {
    Module::ALL.into_iter().fold(Sides::NONE, |all, module| {
        all.union(module_sides_of(nbt, module))
    })
}

/// What a tube's connections consult (`PressureTubeBlockEntity.canConnectPneumatic`): its
/// wrench-closed sides, its module sides, and the one inline module's side, if any.
#[derive(Clone, Copy, Debug, Default)]
struct TubeRules {
    closed: Sides,
    modules: Sides,
    inline: Option<Side>,
}

impl TubeRules {
    /// The rules saved in a tube's compound.
    fn of(nbt: &Compound) -> Self {
        Self {
            closed: closed_sides(nbt),
            modules: module_sides(nbt),
            inline: regulator_sides(nbt).union(flow_sides(nbt)).the_only(),
        }
    }

    /// Whether this tube accepts a connection on `side`.
    fn accepts(self, side: Side) -> bool {
        regulator::accepts_connection(self.closed, self.modules, self.inline, side)
    }
}

/// The [`Side`] a game [`Direction`] names (the inverse of [`direction`]).
fn side_of_direction(dir: Direction) -> Option<Side> {
    Side::ALL.into_iter().find(|side| direction(*side) == dir)
}

/// The [`Side`] a wrench click focuses, from the hit point's offset from the block centre:
/// upstream's `getFocusedTubeSide` — a hit on a connected arm names that arm's side, a hit on
/// the core names the face hit; both are the dominant axis of the offset.
fn side_of_hit_point(offset: [f64; 3]) -> Side {
    let axis = (0..3)
        .max_by(|&a, &b| {
            offset[a]
                .abs()
                .partial_cmp(&offset[b].abs())
                .unwrap_or(std::cmp::Ordering::Equal)
        })
        .unwrap_or(0);
    let positive = offset[axis] >= 0.0;
    match (axis, positive) {
        (0, true) => Side::East,
        (0, false) => Side::West,
        (1, true) => Side::Up,
        (1, false) => Side::Down,
        (_, true) => Side::South,
        (_, false) => Side::North,
    }
}

/// Whether two sides share an axis (upstream's neighbour auto-close test).
fn same_axis(a: Side, b: Side) -> bool {
    a.opposite() == b || a == b
}

/// A feedback line: the harness's only window into the wrench hooks (the SDK exports no
/// logger), read back by `PCW …` greps in `tools/e2e.sh`.
fn say(host: &mut dyn ServerHost, text: String) {
    tell(host, Text::literal(text));
}

/// A feedback line carrying a component: the manometer's lines stay translatable, so the
/// client localizes them as upstream's `displayClientMessage` does.
fn tell(host: &mut dyn ServerHost, text: Text) {
    let _ = host.commands().feedback(text);
}

/// The tube side a click focuses, from the hit point's offset from the block centre
/// (upstream's `getFocusedTubeSide`).
fn focused_side(click: &BlockClick<'_>) -> Side {
    side_of_hit_point([
        click.hit.point[0] - f64::from(click.pos[0]) - 0.5,
        click.hit.point[1] - f64::from(click.pos[1]) - 0.5,
        click.hit.point[2] - f64::from(click.pos[2]) - 0.5,
    ])
}

/// Right-clicking a tube with a tube module: install it on the focused side
/// (`PressureTubeBlock.tryPlaceModule` and `PressureTubeBlockEntity.mayPlaceModule` - no
/// module there yet, the side not wrench-closed). Any other item returns `None`.
///
/// The item is not consumed: the pin hands the clicked stack to the hook read-only
/// ([`BlockClick::stack`]) and exposes no inventory write, so upstream's
/// `heldStack.shrink(1)` outside creative has no route here (recorded deviation).
fn install_module(host: &mut dyn ServerHost, click: &BlockClick<'_>) -> Option<InteractionResult> {
    let stack = click.stack?;
    let held = stack.item().id(&*host).to_owned();
    let module = Module::of(&held)?;
    let dimension = click.dimension.key().id();
    let Some(level) = host.level(dimension) else {
        say(host, format!("PCV no level for dimension {dimension}"));
        return None;
    };
    let side = focused_side(click);
    let Some(entity) = host.block_entity(level, click.pos) else {
        say(host, "PCV no block entity at the tube".into());
        return None;
    };
    let data = entity.data(&*host).unwrap_or_default();
    let rules = TubeRules::of(&data);
    if rules.closed.has(side) {
        say(
            host,
            format!("PCV module refused: side {} is closed", side.name()),
        );
        return None;
    }
    if rules.modules.has(side) {
        say(
            host,
            format!("PCV module refused: side {} already has one", side.name()),
        );
        return None;
    }
    if module.is_inline() {
        // PressureTubeBlockEntity.mayPlaceModule: one inline module per tube, and it may not
        // go on a side that already reaches a neighbour (it is placed in line, not on a stub).
        if rules.inline.is_some() {
            say(
                host,
                "PCV module refused: the tube already has an inline module".into(),
            );
            return None;
        }
        if connected_handler(
            &*host,
            level,
            click.pos,
            direction(side),
            OwnRules::Tube(rules),
        )
        .is_some()
        {
            say(
                host,
                format!("PCV module refused: side {} is connected", side.name()),
            );
            return None;
        }
    }
    let mut sides = module_sides_of(&data, module);
    sides.insert(side);
    let mut patch = Compound::new();
    write_int(&mut patch, module.key(), i32::from(sides.to_bits()));
    if entity.merge_data(&mut *host, patch).is_err() {
        say(host, "PCV merge_data refused".into());
        return None;
    }
    say(
        host,
        format!("PCV installed {} side={}", module.name(), side.name()),
    );
    Some(InteractionResult::SuccessServer)
}

/// Sneak-right-clicking a tube with a module on the focused side: detach it
/// (`PressureTubeBlock.onWrenched`), dropping the module item outside creative, and leave
/// the tube standing. Answers `None` when no module sits there (the tube is dismantled).
fn detach_module(
    host: &mut dyn ServerHost,
    level: LevelRef,
    click: &BlockClick<'_>,
    player: PlayerRef,
) -> Option<InteractionResult> {
    let side = focused_side(click);
    let entity = host.block_entity(level, click.pos)?;
    let data = entity.data(&*host).unwrap_or_default();
    let module = Module::ALL
        .into_iter()
        .find(|module| module_sides_of(&data, *module).has(side))?;
    let mut sides = module_sides_of(&data, module);
    sides.remove(side);
    let mut patch = Compound::new();
    write_int(&mut patch, module.key(), i32::from(sides.to_bits()));
    if module == Module::SafetyValve {
        // SafetyValveModule.onRemoved disables the venting and clears the leak side.
        write_int(&mut patch, KEY_SAFETY_LEAKING, 0);
    } else {
        forget_module(click.dimension.key().id(), click.pos, module);
    }
    if entity.merge_data(&mut *host, patch).is_err() {
        say(host, "PCV merge_data refused".into());
        return None;
    }
    let creative = player.game_mode(&*host) == Some(GameMode::Creative);
    let mut dropped = false;
    if !creative
        && let Ok(item_id) = Identifier::parse(module.item())
        && let Some(item) = host.item_key(&item_id)
    {
        let [x, y, z] = click.pos;
        dropped = level
            .spawn_item(
                host,
                f64::from(x) + 0.5,
                f64::from(y) + 0.5,
                f64::from(z) + 0.5,
                ItemStack::of(item),
                10,
            )
            .ok()
            .flatten()
            .is_some();
    }
    say(
        host,
        format!(
            "PCV removed {} side={} dropped={dropped}",
            module.name(),
            side.name()
        ),
    );
    Some(InteractionResult::SuccessServer)
}

/// Right-clicking a tube with the pneumatic wrench: toggle the clicked side closed/open
/// (`PressureTubeBlock.useItemOn`), including upstream's neighbour rule — closing a side
/// also closes the facing side of an adjacent tube whose every connection lies along that
/// axis, so the dead end it would strand does not vent. The sneak half (dismantle) is the
/// wrench item's own click, [`WrenchPart`].
fn wrench_toggle(host: &mut dyn ServerHost, click: &BlockClick<'_>) -> Option<InteractionResult> {
    let Some(stack) = click.stack else {
        say(host, "PCW no held stack".into());
        return None;
    };
    let held = stack.item().id(&*host).to_owned();
    if held != WRENCH {
        say(host, format!("PCW held item is {held}, not the wrench"));
        return None;
    }
    let side = focused_side(click);
    say(
        host,
        format!(
            "PCW wrench hit face={:?} point={:?} side={}",
            click.hit.face,
            click.hit.point,
            side.name()
        ),
    );
    let dimension = click.dimension.key().id();
    let Some(level) = host.level(dimension) else {
        say(host, format!("PCW no level for dimension {dimension}"));
        return None;
    };
    if !matches!(
        handler_kind_at(&*host, level, click.pos),
        Some(HandlerKind::Tube(_))
    ) {
        say(host, "PCW clicked block is not a tube".into());
        return None;
    }
    let Some(entity) = host.block_entity(level, click.pos) else {
        say(host, "PCW no block entity at the tube".into());
        return None;
    };
    let data = entity.data(&*host).unwrap_or_default();
    let mut closed = closed_sides(&data);

    // Upstream's neighbour rule, read from the state before this click lands.
    let neighbour_to_close = if closed.has(side) {
        None
    } else {
        let at = offset(click.pos, direction(side));
        match handler_kind_at(&*host, level, at) {
            Some(HandlerKind::Tube(_)) => {
                let theirs = host
                    .block_entity(level, at)
                    .and_then(|entity| entity.data(&*host))
                    .unwrap_or_default();
                let rules = TubeRules::of(&theirs);
                let theirs_links: Vec<Side> = Side::ALL
                    .into_iter()
                    .filter(|other| {
                        connected_handler(
                            &*host,
                            level,
                            at,
                            direction(*other),
                            OwnRules::Tube(rules),
                        )
                        .is_some()
                    })
                    .collect();
                (!theirs_links.is_empty()
                    && theirs_links.iter().all(|other| same_axis(*other, side)))
                .then_some(at)
            }
            _ => None,
        }
    };

    closed.toggle(side);
    let mut patch = Compound::new();
    write_int(&mut patch, KEY_CLOSED_SIDES, i32::from(closed.to_bits()));
    if entity.merge_data(&mut *host, patch).is_err() {
        say(host, "PCW merge_data refused".into());
        return None;
    }
    say(
        host,
        format!("PCW toggled {} closed={}", side.name(), closed.to_bits()),
    );

    if let Some(at) = neighbour_to_close
        && let Some(other) = host.block_entity(level, at)
    {
        let mut theirs = closed_sides(&other.data(&*host).unwrap_or_default());
        theirs.toggle(side.opposite());
        let mut patch = Compound::new();
        write_int(&mut patch, KEY_CLOSED_SIDES, i32::from(theirs.to_bits()));
        let _ = other.merge_data(&mut *host, patch);
    }
    // `PneumaticWrenchItem` spends its 50 mL on a successful `onWrenched`, not in creative.
    let creative = host
        .player(click.player)
        .and_then(|player| player.game_mode(&*host))
        == Some(GameMode::Creative);
    if let charging::WrenchUse::Allowed { spend } = charging::wrench_use(item_air(stack), creative)
    {
        spend_held_air(host, click, spend);
    }
    Some(InteractionResult::SuccessServer)
}

/// A [`Side`] as the game's direction.
fn direction(side: Side) -> Direction {
    match side {
        Side::Down => Direction::Down,
        Side::Up => Direction::Up,
        Side::North => Direction::North,
        Side::South => Direction::South,
        Side::West => Direction::West,
        Side::East => Direction::East,
    }
}

/// The level the server is ticking now: the one a block-entity tick runs in.
fn level_in_place(host: &dyn ServerHost) -> Option<LevelRef> {
    host.levels()
        .list_levels()
        .into_iter()
        .find(|&level| level.in_place(host))
}

/// A block state property's value, as `/setblock` writes it.
fn property(host: &dyn Host, state: mod_api::BlockState, name: &str) -> Option<String> {
    let facts = host.block_states();
    state
        .property(&facts, name)
        .ok()
        .flatten()
        .map(str::to_owned)
}

/// A block state's `facing` value as a [`Direction`].
fn parse_direction(value: &str) -> Option<Direction> {
    match value {
        "down" => Some(Direction::Down),
        "up" => Some(Direction::Up),
        "north" => Some(Direction::North),
        "south" => Some(Direction::South),
        "west" => Some(Direction::West),
        "east" => Some(Direction::East),
        _ => None,
    }
}

fn offset(pos: [i32; 3], dir: Direction) -> [i32; 3] {
    let [dx, dy, dz] = dir.normal();
    [pos[0] + dx, pos[1] + dy, pos[2] + dz]
}

// ---------------------------------------------------------------------------
// The `/pneumaticcraft` harness controls
// ---------------------------------------------------------------------------

/// The commands (`native_register_commands`, API 8). Upstream has none: they exist so the
/// harness can read and set a machine without a GUI or a pressure network (precedent
/// `/powah info|set`, `/charginggadgets energy`).
pub(crate) fn declare_commands(commands: &mut Vec<Command>) {
    commands.push(Command::new("pneumaticcraft info <pos:block_pos>"));
    commands.push(Command::op(
        "pneumaticcraft air <pos:block_pos> <amount:integer>",
        2,
    ));
    commands.push(Command::op(
        "pneumaticcraft energy <pos:block_pos> <amount:integer>",
        2,
    ));
}

/// `/pneumaticcraft info|air|energy` (`native_perform_command`, API 8).
pub(crate) fn run_command(host: &mut dyn ServerHost, event: &mut RunModCommandEvent<'_>) -> Flow {
    let literals: Vec<&str> = event.command.literals.iter().map(String::as_str).collect();
    let pos = block_pos(event.command.argument("pos"));
    let amount = match event.command.argument("amount") {
        Some(CommandArgumentValue::Integer(amount)) => Some(*amount),
        _ => None,
    };
    let line = match (literals.as_slice(), pos, amount) {
        (["pneumaticcraft", "info"], Some(pos), _) => readout(host, pos),
        (["pneumaticcraft", "air"], Some(pos), Some(amount)) => match set_air(host, pos, amount) {
            // The machine clamps at the critical pressure, so the reply states what it stored,
            // not what was asked for (the 0.1.0 line repeated the request).
            Some(stored) => format!("PneumaticCraft at {pos:?}: air set to {stored} mL."),
            None => format!("{pos:?} is not a PneumaticCraft machine."),
        },
        (["pneumaticcraft", "energy"], Some(pos), Some(amount)) => {
            match set_energy(host, pos, amount) {
                Some(stored) => format!("PneumaticCraft at {pos:?}: FE set to {stored}."),
                None => format!("{pos:?} is not a PneumaticCraft machine."),
            }
        }
        _ => return Flow::Continue,
    };
    let _ = host.commands().feedback(Text::literal(line));
    Flow::Cancel
}

/// The command's `<pos:block_pos>` argument.
fn block_pos(argument: Option<&CommandArgumentValue>) -> Option<[i32; 3]> {
    match argument? {
        CommandArgumentValue::BlockPos(pos) => Some(*pos),
        _ => None,
    }
}

/// What `/pneumaticcraft info` prints about one machine.
pub(crate) struct Sight<'a> {
    pub(crate) id: &'a str,
    pub(crate) pos: [i32; 3],
    pub(crate) air: i32,
    pub(crate) volume: i32,
    pub(crate) energy: i32,
    pub(crate) temperature: f64,
    pub(crate) active: &'a str,
    /// A tube's real connections; `None` for a machine, which has one pneumatic face.
    pub(crate) links: Option<usize>,
    /// A tube's wrench-closed sides as bits; `None` for a machine.
    pub(crate) closed: Option<u8>,
    /// A tube's safety-valve module sides as bits; `None` for a machine.
    pub(crate) modules: Option<u8>,
    /// A junction's second handler's air (`tube2` upstream); `None` for a one-handler block.
    pub(crate) air2: Option<i32>,
    /// The charging station's slot item and the air it carries; `None` for every other block.
    pub(crate) slot: Option<(String, i32)>,
    /// A charging station's speed upgrades; `None` for every other block.
    pub(crate) speed: Option<u32>,
    pub(crate) now: i64,
}

impl Sight<'_> {
    /// The report line, one field per number the model owns: the 0.1.0 e2e parses every one.
    pub(crate) fn line(&self) -> String {
        // A heat block has no air handler: its volume is 0, and pressure(0, 0) is NaN.
        let bar = if self.volume > 0 {
            pressure(self.air, self.volume)
        } else {
            0.0
        };
        let line = format!(
            "PC {} {:?} air={} volume={} bar={:.3} fe={} temp={:.1} eff={} active={} t={}",
            self.id,
            self.pos,
            self.air,
            self.volume,
            bar,
            self.energy,
            self.temperature,
            heat_efficiency(self.temperature),
            self.active,
            self.now
        );
        let line = match self.links {
            Some(links) => format!("{line} links={links}"),
            None => line,
        };
        let line = match self.closed {
            Some(closed) => format!("{line} closed={closed}"),
            None => line,
        };
        let line = match self.modules {
            Some(modules) => format!("{line} modules={modules}"),
            None => line,
        };
        let line = match self.air2 {
            Some(air2) => format!("{line} air2={air2} bar2={:.3}", pressure(air2, self.volume)),
            None => line,
        };
        let line = match &self.slot {
            Some((item, air)) => format!("{line} slot={item} slot_air={air}"),
            None => line,
        };
        match self.speed {
            Some(speed) => format!("{line} speed={speed}"),
            None => line,
        }
    }
}

/// `/pneumaticcraft info <pos>`: one line the harness parses.
fn readout(host: &mut dyn ServerHost, pos: [i32; 3]) -> String {
    let Some(level) = level_in_place(host) else {
        return format!("{pos:?} is not a mod block entity.");
    };
    let Some(entity) = host.block_entity(level, pos) else {
        return format!("{pos:?} is not a mod block entity.");
    };
    let Some(block) = level.block(&*host, pos) else {
        return format!("{pos:?} is not a mod block entity.");
    };
    let id = block.id(&*host);
    let data = entity.data(&*host).unwrap_or_default();
    let state = level.block_state(&*host, pos);
    // A heat block answers the same line: no air handler, its saved temperature, and its
    // heat connections in the `links` field.
    if let Some(kind) = HeatKind::of(&id) {
        let facing = state
            .and_then(|state| property(&*host, state, PROP_FACING))
            .and_then(|value| parse_direction(&value))
            .unwrap_or(Direction::North);
        let own = match kind {
            HeatKind::Pipe => OwnHeat::Pipe,
            HeatKind::Sink => OwnHeat::Sink(facing),
        };
        let sight = Sight {
            id: &id,
            pos,
            air: 0,
            volume: 0,
            energy: 0,
            temperature: read_double(&data, KEY_TEMPERATURE).unwrap_or(AMBIENT_TEMPERATURE),
            active: "false",
            links: Some(heat_connections(&*host, level, pos, own).len()),
            closed: None,
            modules: None,
            air2: None,
            slot: None,
            speed: None,
            now: level.game_time(&*host).unwrap_or(0),
        };
        return sight.line();
    }
    let Some(kind) = HandlerKind::of(&id) else {
        return format!("{pos:?} is a {id} not a PneumaticCraft machine.");
    };
    let active = state
        .and_then(|state| property(&*host, state, PROP_ACTIVE))
        .unwrap_or_else(|| "false".to_owned());
    // A tube, the junction and the station hold air and nothing else: no FE buffer, no heat
    // exchanger.
    let (energy, temperature) = match kind {
        HandlerKind::Machine(_) => (
            read_int(&data, KEY_ENERGY).clamp(0, ENERGY_CAPACITY),
            read_double(&data, KEY_TEMPERATURE).unwrap_or(AMBIENT_TEMPERATURE),
        ),
        _ => (0, AMBIENT_TEMPERATURE),
    };
    let own = match kind {
        HandlerKind::Machine(_) => None,
        HandlerKind::Tube(_) => Some(OwnRules::Tube(TubeRules::of(&data))),
        HandlerKind::Junction => junction_axis(&*host, level, pos).map(OwnRules::Junction),
        HandlerKind::Station => Some(OwnRules::Station(station_facing(&*host, level, pos))),
    };
    let sight = Sight {
        id: &id,
        pos,
        air: read_int(&data, KEY_AIR),
        volume: kind.volume(),
        energy,
        temperature,
        active: &active,
        links: own.map(|rules| {
            // A handler's *real* connections, which the block state cannot tell from the
            // opposite side a tube shows for a single one.
            Side::ALL
                .into_iter()
                .filter(|side| {
                    connected_handler(&*host, level, pos, direction(*side), rules).is_some()
                })
                .count()
        }),
        closed: match kind {
            HandlerKind::Tube(_) => Some(closed_sides(&data).to_bits()),
            _ => None,
        },
        modules: match kind {
            HandlerKind::Tube(_) => Some(module_sides(&data).to_bits()),
            _ => None,
        },
        air2: match kind {
            HandlerKind::Junction => Some(read_int(&data, KEY_AIR2)),
            _ => None,
        },
        slot: match kind {
            HandlerKind::Station => entity
                .item_slot(&*host, CHARGE_SLOT)
                .ok()
                .flatten()
                .map(|stack| (stack.item().id(&*host).to_owned(), item_air(&stack))),
            _ => None,
        },
        speed: match kind {
            HandlerKind::Station => Some(upgrade_count(
                &*host,
                &station_items(&*host, entity),
                SPEED_UPGRADE,
            )),
            _ => None,
        },
        now: level.game_time(&*host).unwrap_or(0),
    };
    sight.line()
}

/// `/pneumaticcraft air <pos> <mL>`: set the handler's amount through the same clamp the model
/// owns (never above the critical pressure). Answers what the block will store.
fn set_air(host: &mut dyn ServerHost, pos: [i32; 3], amount: i32) -> Option<i32> {
    let level = level_in_place(host)?;
    let kind = handler_kind_at(&*host, level, pos)?;
    let data = host
        .block_entity(level, pos)
        .and_then(|entity| entity.data(&*host))
        .unwrap_or_default();
    let temperature = read_double(&data, KEY_TEMPERATURE).unwrap_or(AMBIENT_TEMPERATURE);
    let clamped = match kind {
        HandlerKind::Machine(Kind::Flux) => {
            let mut machine = FluxCompressor::new(0, 0, temperature);
            machine.set_air(amount);
            machine.air
        }
        HandlerKind::Machine(Kind::Dynamo) => {
            let mut machine = PneumaticDynamo::new(0, 0, temperature);
            machine.set_air(amount);
            machine.air
        }
        HandlerKind::Tube(tube) => tube.clamped_air(amount),
        // The junction's two handlers both take TIER_TWO's ceiling. The command has no side
        // argument, so it sets the main channel only; the readout prints both.
        HandlerKind::Junction => {
            amount.clamp(0, harness_ceiling(CRITICAL_PRESSURE, junction::VOLUME))
        }
        // The station is a tier-two handler of 1,000 mL, like a machine.
        HandlerKind::Station => amount.clamp(
            0,
            harness_ceiling(CRITICAL_PRESSURE, charging::CHARGING_STATION_VOLUME),
        ),
    };
    // Queued, not merged now: a write made inside the level tick is lost when the handler's own
    // tick writes its starting compound back (`Pending`).
    queue(Pending::SetAir {
        level,
        pos,
        air: clamped,
    });
    Some(clamped)
}

/// `/pneumaticcraft energy <pos> <FE>`: set the buffer's amount, clamped to its capacity. A tube
/// has no buffer, so it is refused.
fn set_energy(host: &mut dyn ServerHost, pos: [i32; 3], amount: i32) -> Option<i32> {
    let level = level_in_place(host)?;
    if !matches!(
        handler_kind_at(&*host, level, pos)?,
        HandlerKind::Machine(_)
    ) {
        return None;
    }
    host.block_entity(level, pos)?;
    let stored = amount.clamp(0, ENERGY_CAPACITY);
    queue(Pending::SetEnergy {
        level,
        pos,
        energy: stored,
    });
    Some(stored)
}

// ---------------------------------------------------------------------------
// Saved-compound reads
// ---------------------------------------------------------------------------

fn read_int(nbt: &Compound, key: &str) -> i32 {
    match nbt.get(&key.into()) {
        Some(Tag::Int(value)) => *value,
        _ => 0,
    }
}

fn write_int(nbt: &mut Compound, key: &str, value: i32) {
    nbt.insert(key.into(), Tag::Int(value));
}

/// A saved double, kept as its IEEE bits (`Tag::Double`); `None` when absent or another type.
fn read_double(nbt: &Compound, key: &str) -> Option<f64> {
    match nbt.get(&key.into()) {
        Some(Tag::Double(bits)) => Some(f64::from_bits(*bits)),
        _ => None,
    }
}

fn write_double(nbt: &mut Compound, key: &str, value: f64) {
    nbt.insert(key.into(), Tag::Double(value.to_bits()));
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::runtime::{VOLUME_FLUX_COMPRESSOR, VOLUME_PNEUMATIC_DYNAMO};

    #[test]
    fn the_two_machines_declare_the_same_hundred_thousand_fe_buffer() {
        let buffer = battery();
        assert_eq!(buffer.capacity, ENERGY_CAPACITY, "100,000 FE each");
        assert_eq!(buffer.max_insert, ENERGY_CAPACITY);
        assert_eq!(buffer.max_extract, ENERGY_CAPACITY);
        assert_eq!(
            buffer.insert_faces, [true; 6],
            "a declaration is keyed by the block, not the state, so all six faces"
        );
        assert_eq!(buffer.extract_faces, [true; 6]);
    }

    #[test]
    fn the_two_machines_have_their_own_volumes() {
        assert_eq!(Kind::Flux.volume(), VOLUME_FLUX_COMPRESSOR);
        assert_eq!(Kind::Dynamo.volume(), VOLUME_PNEUMATIC_DYNAMO);
        assert_eq!(Kind::of(FLUX), Some(Kind::Flux));
        assert_eq!(Kind::of(DYNAMO), Some(Kind::Dynamo));
        assert_eq!(Kind::of("minecraft:stone"), None);
    }

    #[test]
    fn the_pneumatic_face_is_behind_the_coil() {
        assert_eq!(Kind::Flux.default_facing(), Direction::North);
        assert_eq!(Kind::Dynamo.default_facing(), Direction::Up);
        assert_eq!(Direction::East.opposite(), Direction::West);
        assert_eq!(Direction::Up.opposite(), Direction::Down);
        for (value, direction) in [
            ("down", Direction::Down),
            ("up", Direction::Up),
            ("north", Direction::North),
            ("south", Direction::South),
            ("west", Direction::West),
            ("east", Direction::East),
        ] {
            assert_eq!(parse_direction(value), Some(direction), "{value}");
        }
        assert_eq!(parse_direction("sideways"), None);
    }

    #[test]
    fn the_active_cadence_is_upstreams() {
        assert_eq!(Kind::Flux.active_mask(), 0x7, "FluxCompressorBlockEntity");
        assert_eq!(
            Kind::Dynamo.active_mask(),
            0xf,
            "PneumaticDynamoBlockEntity"
        );
    }

    #[test]
    fn the_three_tubes_are_one_block_entity_type_over_three_blocks() {
        assert_eq!(TUBE_TYPE, "pressure_tube");
        assert_eq!(
            TUBE_BLOCKS,
            [
                "pressure_tube",
                "reinforced_pressure_tube",
                "advanced_pressure_tube"
            ],
            "the type's blocks, as ModBlocks declares them"
        );
        for tube in [Tube::Pressure, Tube::Reinforced, Tube::Advanced] {
            assert_eq!(
                HandlerKind::of(tube.id()),
                Some(HandlerKind::Tube(tube)),
                "{} is a tube handler",
                tube.id()
            );
            assert_eq!(HandlerKind::Tube(tube).volume(), tube.volume());
        }
        assert_eq!(
            HandlerKind::of(FLUX),
            Some(HandlerKind::Machine(Kind::Flux)),
            "a machine stays a machine handler"
        );
        assert_eq!(HandlerKind::of("minecraft:stone"), None);
    }

    #[test]
    fn the_tubes_have_no_energy_buffer() {
        // `set_energy` refuses a tube: only a machine answers the FE harness command.
        for tube in [Tube::Pressure, Tube::Reinforced, Tube::Advanced] {
            assert!(
                !matches!(HandlerKind::of(tube.id()), Some(HandlerKind::Machine(_))),
                "{} must not take FE",
                tube.id()
            );
        }
    }

    #[test]
    fn the_saved_compound_round_trips_its_keys_and_types() {
        let mut nbt = Compound::new();
        assert_eq!(read_int(&nbt, KEY_AIR), 0, "an absent key reads 0");
        assert_eq!(read_double(&nbt, KEY_TEMPERATURE), None);
        write_int(&mut nbt, KEY_AIR, 1_600);
        write_double(&mut nbt, KEY_TEMPERATURE, 300.875);
        assert_eq!(read_int(&nbt, KEY_AIR), 1_600);
        assert_eq!(read_double(&nbt, KEY_TEMPERATURE), Some(300.875));
        assert_eq!(
            nbt.get(&KEY_AIR.into()),
            Some(&Tag::Int(1_600)),
            "the energy capability and the air amount are ints, as 0.1.0 wrote them"
        );
        assert_eq!(
            nbt.get(&KEY_TEMPERATURE.into()),
            Some(&Tag::Double(300.875f64.to_bits())),
            "the heat exchanger is a double"
        );
        assert_eq!(
            read_int(&nbt, KEY_TEMPERATURE),
            0,
            "a double read as an int is 0, never a wrong number"
        );
    }

    #[test]
    fn a_fresh_machine_reads_empty_at_ambient() {
        let nbt = Compound::new();
        assert_eq!(read_int(&nbt, KEY_AIR), 0);
        assert_eq!(read_int(&nbt, KEY_ENERGY), 0);
        assert_eq!(
            read_double(&nbt, KEY_TEMPERATURE).unwrap_or(AMBIENT_TEMPERATURE),
            AMBIENT_TEMPERATURE
        );
    }

    #[test]
    fn the_info_line_is_byte_identical_to_the_one_the_e2e_parses() {
        let sight = Sight {
            id: FLUX,
            pos: [302, 101, 0],
            air: 1_600,
            volume: VOLUME_FLUX_COMPRESSOR,
            energy: 96_000,
            temperature: 297.2,
            active: "true",
            links: None,
            closed: None,
            modules: None,
            air2: None,
            slot: None,
            speed: None,
            now: 1_240,
        };
        assert_eq!(
            sight.line(),
            "PC pneumaticcraft:flux_compressor [302, 101, 0] air=1600 volume=10000 bar=0.160 \
             fe=96000 temp=297.2 eff=100 active=true t=1240"
        );
        let idle = Sight {
            id: DYNAMO,
            pos: [-8, 64, 12],
            air: 0,
            volume: VOLUME_PNEUMATIC_DYNAMO,
            energy: 0,
            temperature: 300.0,
            active: "false",
            links: None,
            closed: None,
            modules: None,
            air2: None,
            slot: None,
            speed: None,
            now: 0,
        };
        assert_eq!(
            idle.line(),
            "PC pneumaticcraft:pneumatic_dynamo [-8, 64, 12] air=0 volume=10000 bar=0.000 \
             fe=0 temp=300.0 eff=100 active=false t=0"
        );
    }

    #[test]
    fn the_closed_sides_round_trip_the_saved_compound() {
        let mut nbt = Compound::new();
        assert_eq!(
            closed_sides(&nbt),
            Sides::NONE,
            "a fresh tube has no closed side"
        );
        write_int(
            &mut nbt,
            KEY_CLOSED_SIDES,
            i32::from(Sides::of([Side::East, Side::Up]).to_bits()),
        );
        assert_eq!(
            closed_sides(&nbt),
            Sides::of([Side::East, Side::Up]),
            "the wrench's bits survive the flat compound"
        );
        assert_eq!(
            nbt.get(&KEY_CLOSED_SIDES.into()),
            Some(&Tag::Int(0b100_010)),
            "east (32) and up (2) in Minecraft's side order"
        );
    }

    #[test]
    fn the_module_sides_round_trip_the_saved_compound() {
        let mut nbt = Compound::new();
        assert!(module_sides(&nbt).is_empty(), "a fresh tube has no module");
        write_int(
            &mut nbt,
            KEY_SAFETY_VALVE_SIDES,
            i32::from(Sides::of([Side::South]).to_bits()),
        );
        assert_eq!(
            module_sides(&nbt),
            Sides::of([Side::South]),
            "the installed module survives the flat compound"
        );
        assert_eq!(
            nbt.get(&KEY_SAFETY_VALVE_SIDES.into()),
            Some(&Tag::Int(0b001_000)),
            "south (8) in Minecraft's side order"
        );
        // The second module type is its own saved set; the readout's view is the union.
        write_int(
            &mut nbt,
            KEY_GAUGE_SIDES,
            i32::from(Sides::of([Side::East]).to_bits()),
        );
        assert_eq!(valve_sides(&nbt), Sides::of([Side::South]));
        assert_eq!(gauge_sides(&nbt), Sides::of([Side::East]));
        assert_eq!(
            module_sides(&nbt),
            Sides::of([Side::South, Side::East]),
            "one module per side, so the union is the whole map"
        );
        // The third module type: the inline regulator.
        write_int(
            &mut nbt,
            KEY_REGULATOR_SIDES,
            i32::from(Sides::of([Side::North]).to_bits()),
        );
        assert_eq!(regulator_sides(&nbt), Sides::of([Side::North]));
        let rules = TubeRules::of(&nbt);
        assert_eq!(rules.inline, Some(Side::North), "the regulator is inline");
        assert!(
            rules.accepts(Side::North),
            "the inline module's own side passes"
        );
        assert!(!rules.accepts(Side::West), "another axis is refused");
        assert!(
            !rules.accepts(Side::South),
            "a non-inline module refuses its side"
        );
        // The fourth module type: the inline flow detector, its own saved set.
        let mut detector = Compound::new();
        write_int(
            &mut detector,
            KEY_FLOW_DETECTOR_SIDES,
            i32::from(Sides::of([Side::West]).to_bits()),
        );
        assert_eq!(flow_sides(&detector), Sides::of([Side::West]));
        assert_eq!(
            module_sides(&detector),
            Sides::of([Side::West]),
            "the readout's union covers the flow detector too"
        );
        let detector_rules = TubeRules::of(&detector);
        assert_eq!(
            detector_rules.inline,
            Some(Side::West),
            "the flow detector is inline"
        );
        assert!(detector_rules.accepts(Side::West));
        assert!(!detector_rules.accepts(Side::Up), "another axis is refused");
        // The junction's two handlers are saved under two keys: a send must name the one
        // its channel is stored under.
        assert_eq!(channel_key(Channel::Main), KEY_AIR);
        assert_eq!(channel_key(Channel::Second), KEY_AIR2);
        assert_ne!(KEY_AIR, KEY_AIR2);
    }

    #[test]
    fn the_published_redstone_level_reads_back_and_forgets() {
        let dimension = "test:pneumaticcraft_redstone";
        let pos = [4, 5, 6];
        assert_eq!(redstone_at(dimension, pos), 0, "nothing published yet");
        publish_redstone(dimension, pos, 15);
        assert_eq!(redstone_at(dimension, pos), 15);
        publish_redstone(dimension, pos, 99);
        assert_eq!(redstone_at(dimension, pos), 15, "a level clamps to 15");
        publish_redstone(dimension, pos, 7);
        assert_eq!(
            redstone_at(dimension, pos),
            7,
            "the entry is updated in place"
        );
        forget_redstone(dimension, pos);
        assert_eq!(redstone_at(dimension, pos), 0, "a dismantled tube forgets");
    }

    #[test]
    fn the_published_module_readings_read_back_and_forget() {
        let dimension = "test:pneumaticcraft_signals";
        let pos = [1, 2, 3];
        assert_eq!(
            signals_at(dimension, pos),
            ModuleReadings::default(),
            "nothing published yet"
        );
        let gauge = ModuleReading {
            sides: Sides::of([Side::South]).to_bits(),
            level: 7,
        };
        let readings = ModuleReadings {
            gauge,
            flow: ModuleReading::default(),
        };
        assert!(
            publish_signals(dimension, pos, readings),
            "a new entry is a change"
        );
        assert_eq!(signals_at(dimension, pos), readings);
        assert!(
            !publish_signals(dimension, pos, readings),
            "the same value is not a change"
        );
        let flow = ModuleReading {
            sides: Sides::of([Side::East]).to_bits(),
            level: 3,
        };
        let both = ModuleReadings { gauge, flow };
        assert!(publish_signals(dimension, pos, both), "a new flow level is");
        assert_eq!(signals_at(dimension, pos), both);
        forget_module(dimension, pos, Module::PressureGauge);
        assert_eq!(
            signals_at(dimension, pos),
            ModuleReadings {
                gauge: ModuleReading::default(),
                flow,
            },
            "only the detached family is dropped"
        );
        forget_module(dimension, pos, Module::FlowDetector);
        assert_eq!(signals_at(dimension, pos), ModuleReadings::default());
        publish_signals(dimension, pos, both);
        forget_signals(dimension, pos);
        assert_eq!(
            signals_at(dimension, pos),
            ModuleReadings::default(),
            "a dismantled tube forgets everything"
        );
    }

    #[test]
    fn a_wrench_hit_focuses_its_dominant_axis() {
        // A core hit names the face hit; an arm hit (offset along the arm) names the arm.
        for (offset, side) in [
            ([0.0, -0.125, 0.0], Side::Down),
            ([0.0, 0.125, 0.0], Side::Up),
            ([0.0, 0.0, -0.125], Side::North),
            ([0.0, 0.0, 0.125], Side::South),
            ([-0.125, 0.0, 0.0], Side::West),
            ([0.125, 0.0, 0.0], Side::East),
            ([0.375, 0.0, 0.125], Side::East),
            ([-0.375, 0.05, -0.125], Side::West),
            ([0.05, 0.375, 0.1], Side::Up),
        ] {
            assert_eq!(side_of_hit_point(offset), side, "{offset:?}");
            assert_eq!(side_of_direction(direction(side)), Some(side), "{side:?}");
        }
    }

    #[test]
    fn a_tube_s_line_ends_with_its_real_connections() {
        let tube = Sight {
            id: "pneumaticcraft:pressure_tube",
            pos: [303, 101, 0],
            air: 500,
            volume: 1_000,
            energy: 0,
            temperature: 300.0,
            active: "false",
            links: Some(2),
            closed: Some(0),
            modules: Some(8),
            air2: None,
            slot: None,
            speed: None,
            now: 1_240,
        };
        assert_eq!(
            tube.line(),
            "PC pneumaticcraft:pressure_tube [303, 101, 0] air=500 volume=1000 bar=0.500 \
             fe=0 temp=300.0 eff=100 active=false t=1240 links=2 closed=0 modules=8",
            "a tube's real connections, not the opposite side it shows, and its module sides"
        );
    }

    #[test]
    fn a_station_s_line_ends_with_its_slot_and_speed_upgrades() {
        let station = Sight {
            id: CHARGING_STATION,
            pos: [308, 101, -14],
            air: 19_000,
            volume: charging::CHARGING_STATION_VOLUME,
            energy: 0,
            temperature: 300.0,
            active: "false",
            links: Some(2),
            closed: None,
            modules: None,
            air2: None,
            slot: Some(("pneumaticcraft:manometer".to_owned(), 1_234)),
            speed: Some(2),
            now: 4_200,
        };
        assert_eq!(
            station.line(),
            "PC pneumaticcraft:charging_station [308, 101, -14] air=19000 volume=1000 \
             bar=19.000 fe=0 temp=300.0 eff=100 active=false t=4200 links=2 \
             slot=pneumaticcraft:manometer slot_air=1234 speed=2"
        );
    }

    #[test]
    fn the_pad_visits_the_whole_player_inventory() {
        // Upstream iterates `Inventory.getContainerSize()` (41): main 0..36, the armour
        // 100..=103, the off hand -106, in this pin's `ItemPlace::PlayerSlot` numbering.
        let slots: Vec<i32> = pad_player_slots().collect();
        assert_eq!(slots.len(), 41);
        assert_eq!(slots.first(), Some(&0));
        assert_eq!(slots.get(35), Some(&35));
        assert_eq!(slots.get(36..40), Some(&[100, 101, 102, 103][..]));
        assert_eq!(slots.last(), Some(&OFF_HAND_SLOT));
    }

    #[test]
    fn the_heat_blocks_are_their_own_kinds_with_upstreams_capacities() {
        assert_eq!(HeatKind::of(HEAT_PIPE), Some(HeatKind::Pipe));
        assert_eq!(HeatKind::of(HEAT_SINK), Some(HeatKind::Sink));
        assert_eq!(HeatKind::of(FLUX), None, "a machine is not a heat block");
        assert_eq!(HeatKind::Pipe.capacity(), heat::PIPE_CAPACITY);
        assert_eq!(HeatKind::Sink.capacity(), heat::SINK_CAPACITY);
        assert_eq!(
            HeatKind::Sink.capacity(),
            5.0,
            "HeatSinkBlockEntity sets its hull exchanger to 5"
        );
    }

    #[test]
    fn a_heat_pipe_s_line_has_no_air_and_no_nan_bar() {
        let pipe = Sight {
            id: HEAT_PIPE,
            pos: [303, 101, 16],
            air: 0,
            volume: 0,
            energy: 0,
            temperature: 320.0,
            active: "false",
            links: Some(2),
            closed: None,
            modules: None,
            air2: None,
            slot: None,
            speed: None,
            now: 42,
        };
        assert_eq!(
            pipe.line(),
            "PC pneumaticcraft:heat_pipe [303, 101, 16] air=0 volume=0 bar=0.000 fe=0 \
             temp=320.0 eff=100 active=false t=42 links=2",
            "a heat block has no air handler: its bar is 0, never NaN"
        );
    }
}
