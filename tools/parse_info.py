#!/usr/bin/env python3
"""Turn one `/pneumaticcraft info` line into shell assignments for `tools/e2e.sh`.

The line is `support.rs`'s `readout`:

    PC pneumaticcraft:flux_compressor [302, 101, 0] air=1600 volume=10000 bar=0.160
       fe=96000 temp=297.2 eff=100 active=true t=1240

    PC pneumaticcraft:pressure_tube [303, 101, 0] air=500 volume=1000 bar=0.500
       fe=0 temp=300.0 eff=100 active=false t=1240 links=2

Prints `ok=1` and one assignment per field, or `ok=0` when the line is not a
readout (a block with no slice-1 block entity answers another sentence).
"""
from __future__ import annotations

import re
import sys

PATTERN = re.compile(
    r"^PC (?P<block>\S+) \[(?P<x>-?\d+), (?P<y>-?\d+), (?P<z>-?\d+)\] "
    r"air=(?P<air>-?\d+) volume=(?P<volume>\d+) bar=(?P<bar>-?[\d.]+) "
    r"fe=(?P<fe>-?\d+) temp=(?P<temp>-?[\d.]+) eff=(?P<eff>-?\d+) "
    r"active=(?P<active>\w+) t=(?P<t>-?\d+)(?: links=(?P<links>\d+))?"
    r"(?: closed=(?P<closed>\d+))?(?: modules=(?P<modules>\d+))?"
    r"(?: air2=(?P<air2>-?\d+) bar2=(?P<bar2>-?[\d.]+))?"
    r"(?: slot=(?P<slot>\S+) slot_air=(?P<slot_air>-?\d+))?(?: speed=(?P<speed>\d+))?"
    r"(?: cold=(?P<cold>-?[\d.]+))?"
    r"(?: tank=(?P<tank>\S+) x(?P<tank_mb>\d+)/(?P<tank_cap>\d+))?"
    r"(?: in2=(?P<in2>\S+) x(?P<in2_mb>\d+)/(?P<in2_cap>\d+))?"
    r"(?: out=(?P<out_tank>\S+) x(?P<out_mb>\d+)/(?P<out_cap>\d+))?"
    r"(?: item=(?P<item>\S+) x(?P<item_count>\d+))?"
    r"(?: out_item=(?P<out_item>\S+) x(?P<out_item_count>\d+))?"
    r"(?: progress=(?P<progress>-?\d+))?"
    r"(?: outputs=(?P<outputs>\d+))?(?: recipe=(?P<recipe>\S+))?(?: work=(?P<work>-?\d+))?"
    r"(?: program=(?P<program>\S+))?(?: status=(?P<status>\S+))?(?: machines=(?P<machines>\d+))?"
    r"(?: missing=(?P<missing>\S+))?(?: duplicate=(?P<duplicate>\w+))?"
    r"(?: held=(?P<held>\S+) x(?P<held_count>\d+))?(?: step=(?P<step>\d+))?"
    r"(?: up=(?P<up>\w+))?(?: down=(?P<down>\w+))?$"
)


def main() -> int:
    line = " ".join(sys.argv[1:]).strip()
    match = PATTERN.match(line)
    if not match:
        print("OK=0")
        return 0
    fields = match.groupdict()
    print("OK=1")
    print(f"BLOCK={fields['block']}")
    for key in ("air", "volume", "fe", "eff", "t"):
        print(f"{key.upper()}={fields[key]}")
    print(f"BAR={fields['bar']}")
    print(f"TEMP={fields['temp']}")
    print(f"ACTIVE={fields['active']}")
    # A tube's real connections; absent for a machine.
    print(f"LINKS={fields['links'] or ''}")
    # A tube's wrench-closed sides as bits (east = 32); absent for a machine.
    print(f"CLOSED={fields['closed'] or ''}")
    # A tube's safety-valve module sides as bits (south = 8); absent for a machine.
    print(f"MODULES={fields['modules'] or ''}")
    # A junction's second handler's air and pressure; absent for a one-handler block.
    print(f"AIR2={fields['air2'] or ''}")
    print(f"BAR2={fields['bar2'] or ''}")
    # The charging station's slot item and its air; absent for every other block.
    print(f"SLOT={fields['slot'] or ''}")
    print(f"SLOT_AIR={fields['slot_air'] or ''}")
    # The charging station's speed upgrades; absent for every other block.
    print(f"SPEED={fields['speed'] or ''}")
    # A vortex tube's cold-side exchanger temperature; absent for every other block.
    print(f"COLD={fields['cold'] or ''}")
    # The refinery's tank and refining state; absent for every other block.
    print(f"TANK={fields['tank'] or ''}")
    print(f"TANK_MB={fields['tank_mb'] or ''}")
    print(f"TANK_CAP={fields['tank_cap'] or ''}")
    # The fluid mixer's second input tank; absent elsewhere (the first is TANK).
    print(f"IN2={fields['in2'] or ''}")
    print(f"IN2_MB={fields['in2_mb'] or ''}")
    print(f"IN2_CAP={fields['in2_cap'] or ''}")
    # The plant's two tanks, two slots, progress and matched recipe; absent elsewhere.
    print(f"OUT_TANK={fields['out_tank'] or ''}")
    print(f"OUT_MB={fields['out_mb'] or ''}")
    print(f"OUT_CAP={fields['out_cap'] or ''}")
    print(f"ITEM={fields['item'] or ''}")
    print(f"ITEM_COUNT={fields['item_count'] or ''}")
    print(f"OUT_ITEM={fields['out_item'] or ''}")
    print(f"OUT_ITEM_COUNT={fields['out_item_count'] or ''}")
    print(f"PROGRESS={fields['progress'] or ''}")
    print(f"OUTPUTS={fields['outputs'] or ''}")
    print(f"RECIPE={fields['recipe'] or ''}")
    print(f"WORK={fields['work'] or ''}")
    # The assembly blocks: the controller's program, status and system, the platform's
    # held stack, a robot's step; absent elsewhere.
    print(f"PROGRAM={fields['program'] or ''}")
    print(f"STATUS={fields['status'] or ''}")
    print(f"MACHINES={fields['machines'] or ''}")
    print(f"MISSING={fields['missing'] or ''}")
    print(f"DUPLICATE={fields['duplicate'] or ''}")
    print(f"HELD={fields['held'] or ''}")
    print(f"HELD_COUNT={fields['held_count'] or ''}")
    print(f"STEP={fields['step'] or ''}")
    # The storage tanks' vertical wrench connections.
    print(f"UP={fields['up'] or ''}")
    print(f"DOWN={fields['down'] or ''}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
