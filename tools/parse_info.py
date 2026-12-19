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
    r"(?: slot=(?P<slot>\S+) slot_air=(?P<slot_air>-?\d+))?(?: speed=(?P<speed>\d+))?$"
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
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
