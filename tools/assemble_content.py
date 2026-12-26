#!/usr/bin/env python3
"""Assemble the slice-1 `content/` folder from the pack's PneumaticCraft jar.

The jar is the ATM10 file (`ports/_shared/licence-cache/pneumaticcraft-repressurized-8.2.24-mc1.21.1.jar`,
SHA-1 `bced402c…864f`), kept as the licence and provenance evidence. Nothing here is invented:
the blockstates, block/item models, textures, lang file, loot tables and the pickaxe /
iron-tool tags come out of the jar, re-spelled only where 26.3 differs:

* a model's `neoforge:block/default` parent (a NeoForge model provider, absent from Horizon)
  becomes `minecraft:block/block`;
* the loot table's entry-level `conditions` list becomes one typed `condition` per pool
  (the 26.3 shape: `"condition": {"type": "minecraft:survives_explosion"}`), and the
  `copy_components` functions go — the components they name (`pneumaticcraft:air`,
  `:be_saved_rc`, `:upgrades`) are not registered by this slice.
* the item model definition 26.3 wants (`assets/<id>/items/<name>.json`) is written here.

The two block declarations are written here too (a vanilla `minecraft:stone` template with the
declared `facing`/`active` state properties upstream's blockstate JSON uses), and a creative tab.

Upstream's recipes are **not** carried: they name `compressed_iron_gear`,
`printed_circuit_board`, `turbine_rotor` and `advanced_pressure_tube`, none of which this slice
ports, so any recipe would be uncraftable and an unknown *item* ingredient is a load-time check
failure (see CONTENT.md).

Rerun it to rebuild `assets/` and `data/` at the package root (it deletes its own
generated folders first):

    python3 tools/assemble_content.py
"""

from __future__ import annotations

import hashlib
import json
from pathlib import Path
import shutil
import zipfile

ROOT = Path(__file__).resolve().parents[1]
JAR = ROOT.parent / "_shared/licence-cache/pneumaticcraft-repressurized-8.2.24-mc1.21.1.jar"
# The package root since the SDK format (2026-11-18): assets/ and data/ sit beside
# horizon-mod.toml, which is the only manifest — this script no longer writes one.
CONTENT = ROOT
MOD = "pneumaticcraft"
# The pack jar's SHA-1 (the same file `licence-precheck.csv` records).
JAR_SHA1 = "bced402c1224d948554b1e8fcca2aa002c00864f"

BLOCKS = ("flux_compressor", "pneumatic_dynamo")
# Slice 2: the three pressure tubes. They are connecting blocks on the chorus plant's
# `PipeBlock`: six `down/up/north/south/east/west` booleans, a 4-pixel arm, and the block
# state `thickness` shapes.
TUBES = ("pressure_tube", "reinforced_pressure_tube", "advanced_pressure_tube")
TUBE_TAG = "pressure_tubes"
# Slice 10: the tube junction, one block with an `axis` state property and two air handlers.
JUNCTION = "tube_junction"
# Slice 12: the charging station (a block machine with one item slot) and the air canister.
CHARGING_STATION = "charging_station"
AIR_CANISTER = "air_canister"
# Slice 16: the heat network's first half, the heat pipe and the heat sink.
HEAT_PIPE = "heat_pipe"
HEAT_SINK = "heat_sink"
# Slice 17: the vortex tube, the heat network's air-driven splitter.
VORTEX = "vortex_tube"
# Slice 18: the thermal compressor, the heat network's air maker.
THERMAL = "thermal_compressor"
# Slice 19: the refinery controller and its stacked output blocks.
REFINERY = "refinery"
REFINERY_OUTPUT = "refinery_output"
# Slice 20: the thermopneumatic processing plant, the processing family's next machine.
THERMO_PLANT = "thermopneumatic_processing_plant"
# Slice 21: the fluid mixer, the processing family's two-fluid machine, and the glycerol
# its biodiesel recipe makes as an item output.
FLUID_MIXER = "fluid_mixer"
GLYCEROL = "glycerol"
# Slice 22: the assembly system - the controller, the platform and the two robots - plus
# their program items and the aphorism tile the laser makes.
ASSEMBLY_CONTROLLER = "assembly_controller"
ASSEMBLY_PLATFORM = "assembly_platform"
ASSEMBLY_DRILL = "assembly_drill"
ASSEMBLY_LASER = "assembly_laser"
ASSEMBLY_BLOCKS = (ASSEMBLY_CONTROLLER, ASSEMBLY_PLATFORM, ASSEMBLY_DRILL, ASSEMBLY_LASER)
ASSEMBLY_PROGRAMS = ("assembly_program_drill", "assembly_program_laser")
APHORISM_TILE = "aphorism_tile"
# Slice 23: the four storage/transport tanks, one per metal tier.
FLUID_TANKS = ("small_tank", "medium_tank", "large_tank", "huge_tank")
TANK_TIERS = ("iron", "gold", "diamond", "netherite")
# Slice 3+: the items the port adds by hand: the wrench and the tube modules (the safety
# valve from slice 6, the pressure gauge from slice 7, the regulator from slice 8, the flow
# detector from slice 9), slice 11's handheld manometer, slice 12's air canister and slice
# 14's speed upgrade (the station's upgrade slot).
MODULES = (
    "safety_tube_module",
    "pressure_gauge_module",
    "regulator_tube_module",
    "flow_detector_module",
)
ITEMS = (
    "pneumatic_wrench",
    *MODULES,
    "manometer",
    AIR_CANISTER,
    "speed_upgrade",
    "dispenser_upgrade",
)

# Carried byte-for-byte: the jar's own assets and data.
CARRIED = [
    *(f"assets/{MOD}/blockstates/{name}.json" for name in BLOCKS),
    *(f"assets/{MOD}/models/block/{name}_{state}.json" for name in BLOCKS for state in ("off", "on")),
    *(f"assets/{MOD}/models/item/{name}.json" for name in BLOCKS),
    *(f"assets/{MOD}/textures/pnc_model/{name}_{state}.png" for name in BLOCKS for state in ("off", "on")),
    *(f"assets/{MOD}/textures/pnc_model/{name}_on.png.mcmeta" for name in BLOCKS),
    f"assets/{MOD}/lang/en_us.json",
    *(f"data/{MOD}/loot_table/blocks/{name}.json" for name in BLOCKS),
    "data/minecraft/tags/block/mineable/pickaxe.json",
    "data/minecraft/tags/block/needs_iron_tool.json",
    # Slice 2: the tubes' art and their two Blockbench parts — the up-facing arm and the
    # face plate an unconnected side shows (`PressureTubeModelLoader` loads exactly these).
    *(f"assets/{MOD}/textures/pnc_model/{name}.png" for name in TUBES),
    *(f"assets/{MOD}/models/block/{name}_connected.json" for name in TUBES),
    f"assets/{MOD}/models/block/pressure_tube_inv.json",
    *(f"assets/{MOD}/models/item/{name}.json" for name in TUBES),
    *(f"data/{MOD}/loot_table/blocks/{name}.json" for name in TUBES),
    # Slice 10: the junction's blockstate (axis variants), its Blockbench model and texture,
    # its item model and its loot table.
    f"assets/{MOD}/blockstates/{JUNCTION}.json",
    f"assets/{MOD}/models/block/{JUNCTION}.json",
    f"assets/{MOD}/models/item/{JUNCTION}.json",
    f"assets/{MOD}/textures/pnc_model/{JUNCTION}.png",
    f"data/{MOD}/loot_table/blocks/{JUNCTION}.json",
    # Slice 12: the charging station's model, item model, texture and loot table (its
    # blockstate is written below without the charge-pad variants), and the air canister.
    f"assets/{MOD}/models/block/{CHARGING_STATION}.json",
    f"assets/{MOD}/models/item/{CHARGING_STATION}.json",
    f"assets/{MOD}/textures/pnc_model/{CHARGING_STATION}.png",
    f"data/{MOD}/loot_table/blocks/{CHARGING_STATION}.json",
    f"assets/{MOD}/models/item/{AIR_CANISTER}.json",
    f"assets/{MOD}/textures/item/{AIR_CANISTER}.png",
    # The item models and textures of the port's own items.
    *(f"assets/{MOD}/models/item/{name}.json" for name in ITEMS),
    *(f"assets/{MOD}/textures/item/model/{name}.png" for name in ("pneumatic_wrench",)),
    f"assets/{MOD}/textures/item/manometer.png",
    *(f"assets/{MOD}/textures/pnc_model/modules/{texture}.png" for texture in ("safety_valve", "gauge_module", "regulator", "flow_detector")),
    # Slice 14: the speed upgrade's two layers (the shared upgrade frame and its speed face).
    f"assets/{MOD}/textures/item/upgrades/upgrade_layer0.png",
    f"assets/{MOD}/textures/item/upgrades/speed.png",
    # Slice 15: the charge pad's own model (the dispenser upgrade's block state half) and the
    # dispenser upgrade's face beside the shared upgrade frame.
    f"assets/{MOD}/models/block/charge_pad.json",
    f"assets/{MOD}/textures/item/upgrades/dispenser.png",
    # Slice 16: the heat pipe's multipart parts (a 4-px core and the arm a connected side
    # draws), its texture and item model; the heat sink's Blockbench model, texture and item
    # model; both loot tables.
    f"assets/{MOD}/blockstates/{HEAT_PIPE}.json",
    f"assets/{MOD}/models/block/{HEAT_PIPE}_center.json",
    f"assets/{MOD}/models/block/{HEAT_PIPE}_side.json",
    f"assets/{MOD}/textures/pnc_model/{HEAT_PIPE}.png",
    f"assets/{MOD}/models/item/{HEAT_PIPE}.json",
    f"assets/{MOD}/blockstates/{HEAT_SINK}.json",
    f"assets/{MOD}/models/block/{HEAT_SINK}.json",
    f"assets/{MOD}/textures/pnc_model/heatsink.png",
    f"assets/{MOD}/models/item/{HEAT_SINK}.json",
    f"data/{MOD}/loot_table/blocks/{HEAT_PIPE}.json",
    f"data/{MOD}/loot_table/blocks/{HEAT_SINK}.json",
    # Slice 17: the vortex tube's blockstate (facing rotations + the six tube arms), its
    # Blockbench model, texture, item model and loot table.
    f"assets/{MOD}/blockstates/{VORTEX}.json",
    f"assets/{MOD}/models/block/{VORTEX}.json",
    f"assets/{MOD}/textures/pnc_model/{VORTEX}.png",
    f"assets/{MOD}/models/item/{VORTEX}.json",
    f"data/{MOD}/loot_table/blocks/{VORTEX}.json",
    # Slice 18: the thermal compressor's static blockstate and Blockbench model, its
    # texture and the generic frame the model also draws, its item model and loot table.
    f"assets/{MOD}/blockstates/{THERMAL}.json",
    f"assets/{MOD}/models/block/{THERMAL}.json",
    f"assets/{MOD}/textures/pnc_model/{THERMAL}.png",
    f"assets/{MOD}/textures/block/generic/frame.png",
    f"assets/{MOD}/models/item/{THERMAL}.json",
    f"data/{MOD}/loot_table/blocks/{THERMAL}.json",
    # Slice 19: the refinery controller's and output's blockstates, Blockbench models, the
    # shared texture, their item models and loot tables.
    f"assets/{MOD}/blockstates/{REFINERY}.json",
    f"assets/{MOD}/blockstates/{REFINERY_OUTPUT}.json",
    f"assets/{MOD}/models/block/{REFINERY}.json",
    f"assets/{MOD}/models/block/{REFINERY_OUTPUT}.json",
    f"assets/{MOD}/textures/pnc_model/{REFINERY}.png",
    f"assets/{MOD}/models/item/{REFINERY}.json",
    f"assets/{MOD}/models/item/{REFINERY_OUTPUT}.json",
    f"data/{MOD}/loot_table/blocks/{REFINERY}.json",
    f"data/{MOD}/loot_table/blocks/{REFINERY_OUTPUT}.json",
    # Slice 20: the plant's blockstate (four facing variants), its Blockbench model,
    # texture, item model and loot table.
    f"assets/{MOD}/blockstates/{THERMO_PLANT}.json",
    f"assets/{MOD}/models/block/{THERMO_PLANT}.json",
    f"assets/{MOD}/textures/pnc_model/{THERMO_PLANT}.png",
    f"assets/{MOD}/models/item/{THERMO_PLANT}.json",
    f"data/{MOD}/loot_table/blocks/{THERMO_PLANT}.json",
    # Slice 21: the fluid mixer's blockstate (facing rotations + the four tube arms), its
    # Blockbench model, texture, item model and loot table; and glycerol's item model and
    # texture (the biodiesel recipe's item output).
    f"assets/{MOD}/blockstates/{FLUID_MIXER}.json",
    f"assets/{MOD}/models/block/{FLUID_MIXER}.json",
    f"assets/{MOD}/textures/pnc_model/{FLUID_MIXER}.png",
    f"assets/{MOD}/models/item/{FLUID_MIXER}.json",
    f"data/{MOD}/loot_table/blocks/{FLUID_MIXER}.json",
    f"assets/{MOD}/models/item/{GLYCEROL}.json",
    f"assets/{MOD}/textures/item/{GLYCEROL}.png",
    # Slice 22: the assembly family's Blockbench models and textures (the controller's
    # multipart draws the connector edges), the platform, the item models of the four
    # blocks and the two programs, the program textures, the four loot tables, and the
    # aphorism tile the laser makes (its item model and both textures).
    f"assets/{MOD}/blockstates/{ASSEMBLY_CONTROLLER}.json",
    f"assets/{MOD}/blockstates/{ASSEMBLY_PLATFORM}.json",
    *(f"assets/{MOD}/models/block/{name}.json" for name in ("assembly_base", "assembly_connector", "assembly_connector_edge", ASSEMBLY_CONTROLLER, ASSEMBLY_PLATFORM)),
    *(f"assets/{MOD}/textures/pnc_model/{name}.png" for name in ("assembly_base", "pressure_tube_connection", ASSEMBLY_CONTROLLER, ASSEMBLY_PLATFORM, "assembly_laser_and_drill")),
    *(f"assets/{MOD}/models/item/{name}.json" for name in (*ASSEMBLY_BLOCKS, *ASSEMBLY_PROGRAMS)),
    *(f"data/{MOD}/loot_table/blocks/{name}.json" for name in ASSEMBLY_BLOCKS),
    *(f"assets/{MOD}/textures/item/programs/program_{name}.png" for name in ("drill", "laser")),
    f"assets/{MOD}/models/item/{APHORISM_TILE}.json",
    f"assets/{MOD}/textures/block/{APHORISM_TILE}.png",
    f"assets/{MOD}/textures/block/{APHORISM_TILE}_border.png",
    # Slice 23: the four tanks' blockstates, their twelve body/top/bottom models,
    # the four inventory models, the shared texture, item models and loot tables.
    *(f"assets/{MOD}/blockstates/{name}.json" for name in FLUID_TANKS),
    *(f"assets/{MOD}/models/block/fluid_tank_{part}_{tier}.json" for part in ("body", "top", "bottom") for tier in TANK_TIERS),
    *(f"assets/{MOD}/models/block/fluid_tank_inv_{tier}.json" for tier in TANK_TIERS),
    f"assets/{MOD}/textures/pnc_model/fluid_tank.png",
    f"assets/{MOD}/textures/block/generic/plain_base.png",
    *(f"assets/{MOD}/models/item/{name}.json" for name in FLUID_TANKS),
    *(f"data/{MOD}/loot_table/blocks/{name}.json" for name in FLUID_TANKS),
]

# `defaultProps()`: `strength(3.0, 10.0).sound(METAL).mapColor(METAL)`; the
# template carries the hardness, the declared properties carry upstream's states.
PROPERTIES = {
    "hardness": 3.0,
    "explosion_resistance": 10.0,
    "requires_tool": True,
    "sounds": "minecraft:iron_block",
}

# The six sides in the order HeatPipeBlock's state definition holds them (the declaration
# below names them explicitly, so the shapes table's tuple is this list).
SIDES = ("down", "up", "north", "south", "east", "west")
# HeatPipeBlock.SIDES: the arm drawn towards a connected side (4 px square).
HEAT_PIPE_ARMS = {
    "down": [4, 0, 4, 12, 4, 12],
    "up": [4, 12, 4, 12, 16, 12],
    "north": [4, 4, 0, 12, 12, 4],
    "south": [4, 4, 12, 12, 12, 16],
    "west": [0, 4, 4, 4, 12, 12],
    "east": [12, 4, 4, 16, 12, 12],
}
# HeatPipeBlock.CORE: the 4-px centre every state keeps.
HEAT_PIPE_CORE = [4, 4, 4, 12, 12, 12]


def heat_pipe_shapes() -> dict:
    """Every connection mask's outline: the core plus one arm per connected side."""
    values = {}
    for mask in range(64):
        boxes = [HEAT_PIPE_CORE]
        for bit, side in enumerate(SIDES):
            if mask & (1 << bit):
                boxes.append(HEAT_PIPE_ARMS[side])
        key = ",".join("true" if mask & (1 << bit) else "false" for bit in range(6))
        values[key] = [[coordinate / 16 for coordinate in box] for box in boxes]
    return {"properties": list(SIDES), "values": values}


def heat_sink_shapes() -> dict:
    """HeatSinkBlock.SHAPES: the 8-px slab on the side the sink is attached to."""
    return {
        "properties": ["facing"],
        "values": {
            "down": [[0, 0, 0, 1, 0.5, 1]],
            "up": [[0, 0.5, 0, 1, 1, 1]],
            "north": [[0, 0, 0, 1, 1, 0.5]],
            "south": [[0, 0, 0.5, 1, 1, 1]],
            "west": [[0, 0, 0, 0.5, 1, 1]],
            "east": [[0.5, 0, 0, 1, 1, 1]],
        },
    }

BLOCK_DECLARATIONS = {
    "flux_compressor": {
        "template": "minecraft:stone",
        "state_properties": {
            "facing": {"type": "enum", "values": ["north", "south", "east", "west"]},
            "active": {"type": "boolean"},
        },
        "default_state": {"facing": "north", "active": "false"},
        "properties": PROPERTIES,
        "item": True,
    },
    "pneumatic_dynamo": {
        "template": "minecraft:stone",
        "state_properties": {
            "facing": {
                "type": "enum",
                "values": ["north", "south", "east", "west", "up", "down"],
            },
            "active": {"type": "boolean"},
        },
        "default_state": {"facing": "north", "active": "false"},
        "properties": PROPERTIES,
        "item": True,
    },
}

BLOCK_DECLARATIONS.update(
    {
        JUNCTION: {
            # The junction is not a connecting pipe: its cross model rotates with `axis`,
            # and the template only supplies the block's base shape.
            "template": "minecraft:stone",
            "state_properties": {
                "axis": {"type": "enum", "values": ["x", "y", "z"]},
            },
            "default_state": {"axis": "y"},
            "properties": PROPERTIES,
            "item": True,
        },
        CHARGING_STATION: {
            # `ChargingStationBlock`: a horizontal `facing` and the `charge_pad` state the
            # dispenser upgrade turns on (its model is the pad above the station).
            "template": "minecraft:stone",
            "state_properties": {
                "facing": {"type": "enum", "values": ["north", "south", "east", "west"]},
                "charge_pad": {"type": "boolean"},
            },
            "default_state": {"facing": "north", "charge_pad": "false"},
            "properties": PROPERTIES,
            "item": True,
        },
        HEAT_PIPE: {
            # `HeatPipeBlock`: six connecting booleans from `CONNECTION_PROPERTIES` and the core
            # and arm outline of its shape cache; `noOcclusion()` is the `occludes` property
            # the tubes also declare.
            "template": "minecraft:stone",
            "state_properties": {side: {"type": "boolean"} for side in SIDES},
            "default_state": {side: "false" for side in SIDES},
            "shapes": heat_pipe_shapes(),
            "properties": {**PROPERTIES, "occludes": False},
            "item": True,
        },
        HEAT_SINK: {
            # `HeatSinkBlock`: a six-way `facing` (the block it is attached to) and the
            # 8-px slab of its shape per facing.
            "template": "minecraft:stone",
            "state_properties": {
                "facing": {
                    "type": "enum",
                    "values": ["down", "up", "north", "south", "east", "west"],
                },
            },
            "default_state": {"facing": "north"},
            "shapes": heat_sink_shapes(),
            "properties": PROPERTIES,
            "item": True,
        },
        VORTEX: {
            # `VortexTubeBlock`: a six-way `facing` (the cold end; the hot one is opposite)
            # plus the six tube-connection booleans its blockstate draws arms from. The
            # block's 44-box voxel shape is over the declaration's 16-box limit, so the
            # stone template's full cube stays (recorded).
            "template": "minecraft:stone",
            "state_properties": {
                "facing": {
                    "type": "enum",
                    "values": ["down", "up", "north", "south", "east", "west"],
                },
                **{side: {"type": "boolean"} for side in SIDES},
            },
            "default_state": {"facing": "north", **{side: "false" for side in SIDES}},
            "properties": {**PROPERTIES, "occludes": False},
            "item": True,
        },
        THERMAL: {
            # `ThermalCompressorBlock`: upstream declares no state property of its own
            # (its blockstate JSON is the single `""` variant; only waterlogging is
            # added), so the declaration carries none. Its 19-box voxel shape is over
            # the declaration's 16-box limit, so the stone template's full cube stays.
            "template": "minecraft:stone",
            "properties": PROPERTIES,
            "item": True,
        },
        REFINERY: {
            # `RefineryControllerBlock`: a horizontal `facing` (`directionProperty()`),
            # rotatable by the wrench. Its 34-box voxel shape is over the 16-box limit,
            # so the stone template's full cube stays.
            "template": "minecraft:stone",
            "state_properties": {
                "facing": {"type": "enum", "values": ["north", "south", "east", "west"]},
            },
            "default_state": {"facing": "north"},
            "properties": PROPERTIES,
            "item": True,
        },
        REFINERY_OUTPUT: {
            # `RefineryOutputBlock`: the same horizontal `facing`; its 33-box shape is
            # over the limit too.
            "template": "minecraft:stone",
            "state_properties": {
                "facing": {"type": "enum", "values": ["north", "south", "east", "west"]},
            },
            "default_state": {"facing": "north"},
            "properties": PROPERTIES,
            "item": True,
        },
        THERMO_PLANT: {
            # `ThermopneumaticProcessingPlantBlock`: a horizontal `facing`
            # (`directionProperty()`), rotatable and waterloggable. Its 34-box voxel
            # shape is over the declaration's 16-box limit, so the stone template's
            # full cube stays (recorded).
            "template": "minecraft:stone",
            "state_properties": {
                "facing": {"type": "enum", "values": ["north", "south", "east", "west"]},
            },
            "default_state": {"facing": "north"},
            "properties": PROPERTIES,
            "item": True,
        },
        FLUID_MIXER: {
            # `FluidMixerBlock`: a horizontal `facing` plus the four tube-connection
            # booleans its blockstate draws arms from (`AbstractPneumaticCraftBlock`).
            # The port never writes a block state, so they stay false (the vortex
            # tube's recorded deviation). Its 48-box voxel shape is over the
            # declaration's 16-box limit, so the stone template's full cube stays.
            "template": "minecraft:stone",
            "state_properties": {
                "facing": {"type": "enum", "values": ["north", "south", "east", "west"]},
                **{side: {"type": "boolean"} for side in ("north", "south", "east", "west")},
            },
            "default_state": {
                "facing": "north",
                **{side: "false" for side in ("north", "south", "east", "west")},
            },
            "properties": {**PROPERTIES, "occludes": False},
            "item": True,
        },
        ASSEMBLY_CONTROLLER: {
            # `AssemblyControllerBlock`: the four connection booleans its multipart
            # draws connector edges from (this port never writes them - recorded).
            "template": "minecraft:stone",
            "state_properties": {
                side: {"type": "boolean"} for side in ("north", "south", "east", "west")
            },
            "default_state": {
                side: "false" for side in ("north", "south", "east", "west")
            },
            "properties": PROPERTIES,
            "item": True,
        },
        ASSEMBLY_PLATFORM: {
            # `AssemblyPlatformBlock`: no state property of its own.
            "template": "minecraft:stone",
            "properties": PROPERTIES,
            "item": True,
        },
        ASSEMBLY_DRILL: {
            # `AssemblyDrillBlock`: a horizontal `facing` (`isRotatable`, four-way).
            "template": "minecraft:stone",
            "state_properties": {
                "facing": {"type": "enum", "values": ["north", "south", "east", "west"]},
            },
            "default_state": {"facing": "north"},
            "properties": PROPERTIES,
            "item": True,
        },
        ASSEMBLY_LASER: {
            # `AssemblyLaserBlock`: the same horizontal `facing`.
            "template": "minecraft:stone",
            "state_properties": {
                "facing": {"type": "enum", "values": ["north", "south", "east", "west"]},
            },
            "default_state": {"facing": "north"},
            "properties": PROPERTIES,
            "item": True,
        },
        **{
            # `FluidTankBlock`: the two vertical wrench-connection booleans.
            name: {
                "template": "minecraft:stone",
                "state_properties": {
                    "up": {"type": "boolean"},
                    "down": {"type": "boolean"},
                },
                "default_state": {"up": "false", "down": "false"},
                "properties": PROPERTIES,
                "item": True,
            }
            for name in FLUID_TANKS
        },
    }
)

ITEM_DEFINITION = {
    name: {"model": {"type": "minecraft:model", "model": f"{MOD}:item/{name}"}}
    for name in BLOCKS
}
ITEM_DEFINITION.update(
    {name: {"model": {"type": "minecraft:model", "model": f"{MOD}:item/{name}"}} for name in TUBES}
)
ITEM_DEFINITION[JUNCTION] = {
    "model": {"type": "minecraft:model", "model": f"{MOD}:item/{JUNCTION}"}
}
ITEM_DEFINITION[CHARGING_STATION] = {
    "model": {"type": "minecraft:model", "model": f"{MOD}:item/{CHARGING_STATION}"}
}
ITEM_DEFINITION[HEAT_PIPE] = {
    "model": {"type": "minecraft:model", "model": f"{MOD}:item/{HEAT_PIPE}"}
}
ITEM_DEFINITION[HEAT_SINK] = {
    "model": {"type": "minecraft:model", "model": f"{MOD}:item/{HEAT_SINK}"}
}
ITEM_DEFINITION[VORTEX] = {
    "model": {"type": "minecraft:model", "model": f"{MOD}:item/{VORTEX}"}
}
ITEM_DEFINITION[THERMAL] = {
    "model": {"type": "minecraft:model", "model": f"{MOD}:item/{THERMAL}"}
}
ITEM_DEFINITION[REFINERY] = {
    "model": {"type": "minecraft:model", "model": f"{MOD}:item/{REFINERY}"}
}
ITEM_DEFINITION[REFINERY_OUTPUT] = {
    "model": {"type": "minecraft:model", "model": f"{MOD}:item/{REFINERY_OUTPUT}"}
}
ITEM_DEFINITION[THERMO_PLANT] = {
    "model": {"type": "minecraft:model", "model": f"{MOD}:item/{THERMO_PLANT}"}
}
ITEM_DEFINITION[FLUID_MIXER] = {
    "model": {"type": "minecraft:model", "model": f"{MOD}:item/{FLUID_MIXER}"}
}
ITEM_DEFINITION[GLYCEROL] = {
    "model": {"type": "minecraft:model", "model": f"{MOD}:item/{GLYCEROL}"}
}
ITEM_DEFINITION.update(
    {
        name: {"model": {"type": "minecraft:model", "model": f"{MOD}:item/{name}"}}
        for name in (*ASSEMBLY_BLOCKS, *ASSEMBLY_PROGRAMS, APHORISM_TILE)
    }
)
ITEM_DEFINITION.update(
    {name: {"model": {"type": "minecraft:model", "model": f"{MOD}:item/{name}"}} for name in ITEMS}
)
ITEM_DEFINITION.update(
    {name: {"model": {"type": "minecraft:model", "model": f"{MOD}:item/{name}"}} for name in FLUID_TANKS}
)

# The port's own items: a plain item on the stick template (no block behind it).
ITEM_DECLARATION = {"template": "minecraft:stick"}

# The tubes: `defaultProps().noOcclusion()` upstream, and the chorus plant's own six
# connecting booleans (the template carries them, so no `state_properties` here).
TUBE_PROPERTIES = {**PROPERTIES, "occludes": False}

BLOCK_DECLARATIONS.update(
    {
        name: {
            "template": "minecraft:chorus_plant",
            "connects_to": f"#{MOD}:{TUBE_TAG}",
            "thickness": 4.0,
            "properties": TUBE_PROPERTIES,
            "item": True,
        }
        for name in TUBES
    }
)

# The arm that is drawn for a connected side, and the face plate for a free one: both are the
# jar's own Blockbench parts, in the UP orientation, rotated by the blockstate
# (`PressureTubeGeometry.ROTATIONS`: X180 for down, X0 for up, X90 for north, X90/Y180 for
# south, X90/Y270 for west, X90/Y90 for east).
TUBE_ROTATIONS = {
    "down": {"x": 180},
    "up": {},
    "north": {"x": 90},
    "south": {"x": 90, "y": 180},
    "west": {"x": 90, "y": 270},
    "east": {"x": 90, "y": 90},
}


def tube_blockstate(name: str) -> dict:
    """Every side draws the arm when it connects and the face plate when it does not."""
    multipart = []
    for side, rotation in TUBE_ROTATIONS.items():
        for connected in ("true", "false"):
            part = f"{name}_connected" if connected == "true" else f"{name}_collar"
            multipart.append(
                {
                    "when": {side: connected},
                    "apply": {"model": f"{MOD}:block/{part}", **rotation},
                }
            )
    return {"multipart": multipart}

TAB = {
    "title": "itemGroup.pneumaticcraft",
    "icon": f"{MOD}:flux_compressor",
    "items": [
        f"{MOD}:{name}"
        for name in (*BLOCKS, *TUBES, JUNCTION, CHARGING_STATION, HEAT_PIPE, HEAT_SINK, VORTEX, THERMAL, REFINERY, REFINERY_OUTPUT, THERMO_PLANT, FLUID_MIXER, GLYCEROL, *ASSEMBLY_BLOCKS, *ASSEMBLY_PROGRAMS, APHORISM_TILE, *FLUID_TANKS, *MODULES, "manometer", AIR_CANISTER, "speed_upgrade", "dispenser_upgrade")
    ],
}



def upgrade_model(model: dict) -> dict:
    """A NeoForge model provider is not part of Horizon's asset root."""
    if model.get("loader") == "pneumaticcraft:fluid_container_item":
        # The tank item's fluid-level overlay is a client renderer; keep its base model.
        model = model.get("base_model", {})
    if model.get("parent") == "neoforge:block/default":
        model["parent"] = "minecraft:block/block"
    return model


def upgrade_loot(loot: dict) -> dict:
    """26.3's one typed condition per pool, and no unregistered components."""
    for pool in loot.get("pools", []):
        pool.pop("conditions", None)
        pool["condition"] = {"type": "minecraft:survives_explosion"}
        for entry in pool.get("entries", []):
            entry.pop("functions", None)
    return loot


def write(path: Path, data) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    if isinstance(data, bytes):
        path.write_bytes(data)
    else:
        path.write_text(json.dumps(data, indent=2, sort_keys=True) + "\n")


def main() -> None:
    raw = JAR.read_bytes()
    digest = hashlib.sha1(raw).hexdigest()
    if digest != JAR_SHA1:
        raise SystemExit(f"jar SHA-1 {digest} is not the pack record {JAR_SHA1}")
    archive = zipfile.ZipFile(JAR)
    for folder in ("assets", "data"):
        shutil.rmtree(CONTENT / folder, ignore_errors=True)

    for name in CARRIED:
        data = archive.read(name)
        if "/models/block/" in name or "/models/item/" in name:
            data = (json.dumps(upgrade_model(json.loads(data)), indent=2) + "\n").encode()
        elif "/loot_table/blocks/" in name:
            data = (json.dumps(upgrade_loot(json.loads(data)), indent=2) + "\n").encode()
        write(CONTENT / name, data)

    for block, declaration in BLOCK_DECLARATIONS.items():
        write(CONTENT / f"data/{MOD}/horizon/block/{block}.json", declaration)
        write(CONTENT / f"assets/{MOD}/items/{block}.json", ITEM_DEFINITION[block])
    # The tubes' face plates: the jar's one `pressure_tube_disconnected` part (a 4x4 plate on
    # a free side), its texture pointed at the tube it belongs to.
    collar = json.loads(
        archive.read(f"assets/{MOD}/models/block/pressure_tube_disconnected.json")
    )
    for name in TUBES:
        plate = json.loads(json.dumps(collar))
        plate["textures"] = {
            "particle": f"{MOD}:pnc_model/{name}",
            "pipe": f"{MOD}:pnc_model/{name}",
        }
        write(CONTENT / f"assets/{MOD}/models/block/{name}_collar.json", plate)
        write(CONTENT / f"assets/{MOD}/blockstates/{name}.json", tube_blockstate(name))
    # The charging station's blockstate verbatim, charge-pad variants included: the pad's
    # model is carried beside the station's and the `charge_pad` state is declared above.
    station = json.loads(
        archive.read(f"assets/{MOD}/blockstates/{CHARGING_STATION}.json")
    )
    write(CONTENT / f"assets/{MOD}/blockstates/{CHARGING_STATION}.json", station)
    write(
        CONTENT / f"data/{MOD}/tags/block/{TUBE_TAG}.json",
        {"values": [f"{MOD}:{name}" for name in TUBES]},
    )
    for item in ITEMS:
        write(CONTENT / f"assets/{MOD}/items/{item}.json", ITEM_DEFINITION[item])
        write(CONTENT / f"data/{MOD}/horizon/item/{item}.json", ITEM_DECLARATION)
    # Slice 21: glycerol, the fluid mixer's item output, is a plain item too.
    write(CONTENT / f"assets/{MOD}/items/{GLYCEROL}.json", ITEM_DEFINITION[GLYCEROL])
    write(CONTENT / f"data/{MOD}/horizon/item/{GLYCEROL}.json", ITEM_DECLARATION)
    # Slice 22: the two assembly programs and the aphorism tile are plain items; the drill
    # and the laser blockstates are written with their four facing variants (the jar's
    # single variant is a catch-all the 26.3 loader need not honour).
    for item in (*ASSEMBLY_PROGRAMS, APHORISM_TILE):
        write(CONTENT / f"assets/{MOD}/items/{item}.json", ITEM_DEFINITION[item])
        write(CONTENT / f"data/{MOD}/horizon/item/{item}.json", ITEM_DECLARATION)
    for name in (ASSEMBLY_DRILL, ASSEMBLY_LASER):
        write(
            CONTENT / f"assets/{MOD}/blockstates/{name}.json",
            {
                "variants": {
                    facing: {"model": f"{MOD}:block/assembly_base"}
                    for facing in ("north", "south", "east", "west")
                }
            },
        )
    # The assembly drill's red dye recipe tests `#c:dusts/redstone`: 26.3 ships no
    # convention tags, so the port declares the tag its recipes need.
    write(
        CONTENT / "data/c/tags/item/dusts/redstone.json",
        {"values": ["minecraft:redstone"]},
    )
    write(CONTENT / f"data/{MOD}/horizon/creative_tab/pneumaticcraft.json", TAB)

    files = sorted(
        path
        for folder in ("assets", "data")
        for path in (CONTENT / folder).rglob("*")
        if path.is_file()
    )
    print(f"{len(files)} carried files under {CONTENT}")
    for path in files:
        print(" ", path.relative_to(CONTENT))


if __name__ == "__main__":
    main()
