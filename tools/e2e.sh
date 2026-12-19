#!/usr/bin/env bash
# In-game check for the PneumaticCraft port: slice 1's FE/air pair and slice 2's pressure tubes.
#
# The game must be one the launcher built **with this package** — a native `.hmod` cannot load on
# an unmodified game. The campaign wrapper does both steps and the slot lease:
#
#   ports/tools/gh-slice.sh (hosted) pneumaticcraft
#
# or, with the two steps visible:
#
#   ports/tools/gh-slice.sh prepare (hosted) pneumaticcraft
#   eval "$(ports/tools/hosted workflow env (gh-slice.sh) pneumaticcraft)"
#   ports/tools/build-slot.sh run --job W1-pneumaticcraft --port ports/pneumaticcraft --step e2e \
#       -- bash ports/pneumaticcraft/tools/e2e.sh
#
# `CONTROL_GAME` (the same Nightly without the package) runs the differential first: the same
# block and item ids must be unknown there, so the real run cannot pass vacuously.
#
# Every mod command is typed with `ctl chat "/cmd"` — the route that reaches a mod's command hook.
#
# The End, in the void at x≈300 (away from the central island and the Overworld's ambient item
# entities). A stone floor at y=100; the blocks stand at y=101.
#
#  A  slice 1 still runs: a compressor beside a dynamo makes 16 mL a tick for 40 FE a tick and
#     shares it with the dynamo;
#  B  the network carries air: a compressor, two tubes and a dynamo at 19 bar, and the dynamo runs
#     off air that has crossed both tubes while the compressor and the tubes refill it;
#  C  the six connection booleans follow the network: a tube in a run shows the two sides it joins
#     and nothing else, and a tube hung off one machine shows its opposite side too;
#  D  a closed 2x2 ring of tubes split 4,000 mL into 1,000 each and loses none of it (the
#     differential against E);
#  E  a dead-end tube vents what the compressor sends it instead of filling;
#  F  the three tubes have upstream's volumes and danger pressures: 1,000 mL at 5 bar,
#     1,000 mL at 10 bar, 4,000 mL at 20 bar, and a lone tube keeps what it is given;
#  G  all three tube items are in the game;
#  H  a block that is not a PneumaticCraft machine reads as something else;
#  I  the pneumatic wrench closes a tube side (links 2->1, neighbour auto-close, no vent);
#  J  the wrench rotates a machine around the clicked face's axis and sneaks to
#     dismantle: a machine drops in creative with its saved data on the item, a tube
#     drops only in survival (the differential);
#  K  overpressure: a tube at 8 bar and a machine at 26 bar explode past their critical
#     pressures, while controls at 4 bar and 19 bar stay below danger and survive.
#  L  the safety-valve tube module: installed on a tube side it keeps a 9 bar basic tube
#     from exploding (venting it to its 4.92 bar threshold band), the same fill without it
#     explodes, the advanced tube settles in its own 19.9 bar band, and a sneak wrench
#     click detaches the module again.
#  M  the pressure-gauge tube module: installed on a tube side it emits redstone from that
#     side, 2.0 per bar of the tube's pressure (the default 0..7.5 bar range); the wire beside
#     it tracks the pressure, and the same tube without the module emits nothing.
#  N  the regulator tube module: an inline module whose threshold is 4.9 bar at redstone 0,
#     falling to 0 at redstone 15. It caps what leaves through its side, so a downstream tube
#     stops at the threshold while the source keeps filling; the same line without it passes
#     the threshold. A module also suppresses a connected dead end's vent.
#  O  the flow-detector tube module: an inline module that counts the air the tube sends
#     through its side and emits flow / 5 as redstone from its faces; the wire beside it
#     lights while air moves and falls back to 0 once the machine's FE is removed, while the
#     same tube without the module emits nothing.
#  P  the tube junction: one block entity with two independent crossing channels. Filling
#     its north arm leaves its east arm at 0 (and the reverse), while a plain tube at the
#     same spot mixes the two axes; the plain wrench click rotates the axis, and placing it
#     against a face takes that face's axis.
#  Q  the manometer: right-clicking a tube or a machine prints its name and its pressure
#     ("Pressure: X bar", one decimal), a plain block prints only its name, and an empty
#     hand prints nothing.
#  R  the charging station: the manometer in its slot charges to its 30,000 mL max from the
#     station's air, reads pressure again and spends 30 mL, a drained one prints "out of air",
#     the air canister charges too, and a station with no air charges nothing.
#  S  the item-air chain: the station charges the wrench too; a wrench action spends 50 mL
#     outside creative and an empty wrench refuses it (the differential); a held-mode canister
#     charges the held manometer from its own air; a right-click in air cycles the mode.
#  T  the charging station's speed upgrade slot: a speed upgrade clicked into the station's
#     upgrade slot multiplies its charge rate by 1.5, so after one fixed window its manometer
#     holds strictly more than the same station without it (and reaches 2,000 mL while the
#     control does not); an empty-hand click takes the upgrade back out.
#  U  the dispenser upgrade: with it in an upgrade slot the station's charge pad turns on and
#     charges a player's manometer standing on it and a dropped one, while the same station
#     without the upgrade charges neither.
#  V  the heat network: a running dynamo with a heat pipe and a heat sink beside it settles
#     strictly cooler (and strictly more efficient) after a fixed window than the same dynamo
#     alone, and the pipe's block state shows exactly the two sides it connects.
#
# SELFTEST=1 flips V's heat assertion (it must FAIL), proving the scenario
# can fail. (It flipped D's ring conservation up to 0.2.2, J's rotation in 0.2.3, K's
# explosion up to 0.2.4, L's survival up to 0.2.5, M's gauge emission up to 0.2.6,
# N's regulator threshold up to 0.2.7, O's flow-detector emission up to 0.2.8, P's
# junction separation up to 0.2.9, Q's manometer readout up to 0.2.10, R's
# station charge up to 0.2.11, S's wrench spend up to 0.2.12, T's speed upgrade
# up to 0.2.13 and U's charge pad up to 0.2.14; the newest slice's assertion is the
# one the inverted leg exercises.)
set -Eeuo pipefail
export LC_ALL=C
[ -z "${PC_DEBUG:-}" ] || set -x

SELFTEST=${SELFTEST:-0}
# The hosted template's inverted leg exports REGFILTER_SELFTEST=1 (pocketstorage's
# flip name); honor it as this harness's SELFTEST so the leg actually inverts.
[ "${REGFILTER_SELFTEST:-0}" = 1 ] && SELFTEST=1
KEEP=${KEEP:-0}

PORT=$(cd "$(dirname "$0")/.." && pwd)
CTL=${CTL:-horizon-ctl}
GAME=${GAME:-}
CONTROL_GAME=${CONTROL_GAME:-}
RES=${RES:-${HORIZON_RES:-/home/adlf/Desktop/horizon/.local/horizon-client/26.3}}
SOCK=${SOCK:-/tmp/opencode/pneumaticcraft-e2e.sock}
WORLD=PneumaticCraftE2E
CONTROL_WORLD=PneumaticCraftControl
# Where the arena stands: the End's void, far from the central island.
X0=300
CAPACITY=100000
FE_A_TICK=40
AIR_A_TICK=16
# 19 bar across a compressor (10,000 mL), two advanced tubes (4,000 each) and a dynamo
# (10,000): 190,000 + 76,000 + 76,000 + 190,000 mL over 28,000 mL = 19 bar. Below every
# handler's danger pressure (20 for tier two: the machines and the advanced tubes), so the
# overpressure check never draws during the transport phases.
BAR_19_FEEDER=190000
BAR_19_TUBE=76000
BAR_19_DYNAMO=190000

[ -n "$GAME" ] || {
    echo "missing GAME: build one with this package first —" >&2
    echo "  ports/tools/gh-slice.sh prepare (hosted) pneumaticcraft" >&2
    exit 1
}
[ -x "$GAME" ] || { echo "missing horizon-client: $GAME" >&2; exit 1; }
command -v "$CTL" >/dev/null || { echo "missing horizon-ctl: $CTL" >&2; exit 1; }
[ -d "$RES/assets" ] || { echo "missing prepared resources: $RES" >&2; exit 1; }

SCRATCH=$(mktemp -d /tmp/opencode/pneumaticcraft-home.XXXXXX)
export HORIZON_HOME=$SCRATCH/game
export HORIZON_LAUNCHER_HOME=$SCRATCH/launcher
export XDG_DATA_HOME=$SCRATCH/data
export XDG_CONFIG_HOME=$SCRATCH/config
export HORIZON_NO_AUDIO=1
mkdir -p "$(dirname "$SOCK")" "$XDG_CONFIG_HOME"
rm -f "$SOCK"

ctl() { "$CTL" --socket "$SOCK" "$@"; }
say() { ctl chat "/$1" >/dev/null; }
fail() { echo "FAIL: $*" >&2; ctl logs --lines 60 >&2 || true; echo "FAIL: $*" >&2; exit 1; }
on_error() { echo "FAIL: line $1: '$2' exited $?" >&2; ctl logs --lines 40 >&2 || true; echo "FAIL: line $1: '$2'" >&2; }
trap 'on_error "$LINENO" "$BASH_COMMAND"' ERR

cleanup() {
    local status=$?
    ctl quit >/dev/null 2>&1 || true
    sleep 1
    if [ "$KEEP" = 1 ]; then
        echo "kept scratch: $SCRATCH" >&2
    else
        rm -rf "$SCRATCH" 2>/dev/null || true
    fi
    # Last line of every run: `check-e2e-logs.py` reads it as the verdict.
    echo "EXIT:$status"
}
trap cleanup EXIT

launch() { # launch GAME [WORLD]
    local game=$1 world=${2:-$WORLD}
    rm -f "$SOCK"
    cd "$SCRATCH"
    "$CTL" --socket "$SOCK" launch --game "$game" --world "$world" --seed 20261105 \
        --creative --headless --wait --resources "$RES" >/dev/null
    ctl wait-ready 120
    ctl wait 40
}

block_name() { ctl block "$1" "$2" "$3" | jq -r '.name // .block // empty'; }

# The block state's value of one property (`properties` object, or the `state` string).
side_state() { # X Y Z SIDE
    # `!= null`, not `//`: a boolean false property is a real value, and `//`
    # would discard it for the state-string fallback (run 49657481621 read a
    # closed east side back as true). The name class includes `_`: a declared
    # property like `charge_pad` is not matched by `[a-z]+` (a falling-through
    # regex would read `pad=false` and answer nothing).
    ctl block "$1" "$2" "$3" | jq -r --arg s "$4" '
        ((.properties // {})[$s]) as $v
        | if $v != null then ($v | tostring)
          else (((.state // "") | [scan("([a-z_]+)=([a-z0-9_]+)")] | map({key: .[0], value: .[1]}) | from_entries | .[$s]) // "")
          end'
}

assert_side() { # X Y Z SIDE VALUE
    local got
    got=$(side_state "$1" "$2" "$3" "$4")
    echo "  $1 $2 $3 $4=$got"
    [ "$got" = "$5" ] || fail "the block at $1 $2 $3 has $4=$got, expected $5"
}

# The End's void at X0: a stone floor and clear air above it.
arena() {
    ctl command "execute in minecraft:the_end run tp @s $X0.5 104 0.5" >/dev/null
    local loaded=false
    for _ in $(seq 1 120); do
        ctl wait 5 >/dev/null
        if [ "$(ctl block "$X0" 100 0 | jq -r '.loaded // false')" = true ]; then
            loaded=true
            break
        fi
    done
    [ "$loaded" = true ] || fail "the End arena chunk never loaded"
    ctl command "execute in minecraft:the_end run fill $((X0 - 8)) 100 -18 $((X0 + 14)) 100 18 minecraft:stone" >/dev/null
    ctl wait 6 >/dev/null
    ctl command "execute in minecraft:the_end run fill $((X0 - 8)) 101 -18 $((X0 + 14)) 108 18 minecraft:air" >/dev/null
    ctl wait 6 >/dev/null
    ctl command "execute in minecraft:the_end run kill @e[type=!player]" >/dev/null
    [ "$(block_name "$X0" 100 0)" = "minecraft:stone" ] || fail "the arena floor is not stone"
    [ "$(block_name "$X0" 101 0)" = "minecraft:air" ] || fail "the arena air above the floor is not air"
    ctl command "execute in minecraft:the_end run tp @s $X0.5 101 0.5" >/dev/null
    ctl wait 20
}

# `/pneumaticcraft info X Y Z`: parse the reply into PREFIX_AIR, PREFIX_BAR, ...
info() { # info X Y Z PREFIX
    say "pneumaticcraft info $1 $2 $3"
    ctl wait 14 >/dev/null
    local line
    line=$(ctl messages 14 | jq -r '.chat[]' | grep -m1 '^PC ' || true)
    [ -n "$line" ] || fail "no /pneumaticcraft info reply at $1 $2 $3"
    echo "  $line" >&2
    local body
    body=$(python3 "$PORT/tools/parse_info.py" "$line")
    eval "$(printf '%s\n' "$body" | sed "s/^\([A-Za-z_][A-Za-z0-9_]*\)=/$4_\1=/")"
    eval "[ \"\${${4}_OK:-0}\" = 1 ]" || fail "the info line did not parse: $line"
}

set_block() { # set_block X Y Z STATE
    ctl command "execute in minecraft:the_end run setblock $1 $2 $3 $4" >/dev/null
    ctl wait 4 >/dev/null
}

# The differential control: an unmodified game must know none of the ids.
control_leg() {
    echo "== control: the unmodified game does not know the mod's ids =="
    launch "$CONTROL_GAME" "$CONTROL_WORLD"
    arena
    ctl command "execute in minecraft:the_end run setblock $X0 101 0 pneumaticcraft:pressure_tube" >/dev/null || true
    ctl wait 4 >/dev/null
    local name
    name=$(block_name "$X0" 101 0)
    [ "$name" = "minecraft:air" ] || fail "the control game holds $name, so the tube id was known"
    for item in pressure_tube reinforced_pressure_tube advanced_pressure_tube; do
        ctl command "item replace entity @s hotbar.0 with pneumaticcraft:$item 1" >/dev/null || true
        ctl wait 3 >/dev/null
        ctl inventory | jq -e --arg id "pneumaticcraft:$item" \
            '[.hotbar[], .main[] | select(.item == $id)] | length == 0' >/dev/null \
            || fail "the control game has the $item item, so this game carries the mod"
    done
    echo "  without the package: no tube item, the tube block stayed $name"
    ctl quit >/dev/null 2>&1 || true
    # `quit` is async: the dying game still holds the socket while it saves, and
    # its cleanup can unlink the path under the next launch (run 49617762106:
    # ctl launch exited 3 UNREACHABLE). Wait until it stops answering.
    for _ in $(seq 1 60); do
        if ctl state >/dev/null 2>&1; then sleep 1; else break; fi
    done
    sleep 1
}

if [ "${CONTROL_ONLY:-0}" = 1 ]; then
    echo "== control: the same assertions on the game without the package =="
    # The differential as its own run: the *same* assertions on the game without the package.
    # Every one of them must fail, so this leg ends FAIL + EXIT:1 — the proof that a green
    # run above is the package's doing.
    [ -n "$CONTROL_GAME" ] || { echo "CONTROL_ONLY needs CONTROL_GAME" >&2; exit 2; }
    launch "$CONTROL_GAME" "$CONTROL_WORLD"
    arena
    set_block "$X0" 101 0 "pneumaticcraft:pressure_tube"
    [ "$(block_name "$X0" 101 0)" = "pneumaticcraft:pressure_tube" ] \
        || fail "the control game does not know pneumaticcraft:pressure_tube (as expected)"
    echo "CONTROL PASSED, which it must not"
    exit 0
fi
echo "== launch (The End arena, the launcher-built game) =="
if [ -n "$CONTROL_GAME" ]; then control_leg; fi
launch "$GAME"
arena

echo "== A: slice 1's pair still makes air from FE and shares it =="
# The compressor's pneumatic face is `facing`'s opposite: facing east faces west.
set_block "$((X0 + 2))" 101 -6 "pneumaticcraft:flux_compressor[facing=east,active=false]"
set_block "$((X0 + 1))" 101 -6 "pneumaticcraft:pneumatic_dynamo[facing=west,active=false]"
[ "$(block_name "$((X0 + 2))" 101 -6)" = "pneumaticcraft:flux_compressor" ] || fail "the compressor did not place"
[ "$(block_name "$((X0 + 1))" 101 -6)" = "pneumaticcraft:pneumatic_dynamo" ] || fail "the dynamo did not place"
say "pneumaticcraft energy $((X0 + 2)) 101 -6 $CAPACITY"
ctl wait 14 >/dev/null
info "$((X0 + 2))" 101 -6 A0
info "$((X0 + 1))" 101 -6 B0
ctl wait 100 >/dev/null
info "$((X0 + 2))" 101 -6 A1
info "$((X0 + 1))" 101 -6 B1
TICKS_A=$((A1_T - A0_T))
C_AIR_ADDED=$((A1_AIR - A0_AIR))
D_AIR_ADDED=$((B1_AIR - B0_AIR))
FE_SPENT=$((A0_FE - A1_FE))
[ "$TICKS_A" -gt 0 ] || fail "no ticks passed between the two reads"
[ "$FE_SPENT" -ge $((FE_A_TICK * TICKS_A - 5 * FE_A_TICK - 40)) ] \
    || fail "the compressor spent $FE_SPENT FE in $TICKS_A ticks, expected about $((FE_A_TICK * TICKS_A))"
[ "$FE_SPENT" -le $((FE_A_TICK * TICKS_A + 40)) ] \
    || fail "the compressor spent $FE_SPENT FE in $TICKS_A ticks, more than $((FE_A_TICK * TICKS_A + 40))"
# The compressor makes 16 mL for every 40 FE, and keeps half of it: it and the
# equal-volume dynamo equalize every tick, so its read is half the pair's total at
# every moment. The dynamo's delta is asserted only for gain: the two handlers are
# read ~90 ticks apart (the info command is slow), so a sum of their deltas spans
# two different windows and is not a rate (run 50300931723 measured exactly
# 8*211 + 8*135 = 2,768 mL against a same-window 3,376 expectation).
C_EXPECTED=$((FE_SPENT * AIR_A_TICK / FE_A_TICK / 2))
[ "$C_AIR_ADDED" -ge $((C_EXPECTED - 5 * AIR_A_TICK)) ] \
    || fail "the compressor kept $C_AIR_ADDED mL in $TICKS_A ticks, expected about $C_EXPECTED"
[ "$C_AIR_ADDED" -le $((C_EXPECTED + 5 * AIR_A_TICK)) ] \
    || fail "the compressor kept $C_AIR_ADDED mL in $TICKS_A ticks, more than $C_EXPECTED"
[ "$D_AIR_ADDED" -gt 0 ] || fail "the dynamo received no air from the compressor"
echo "  $TICKS_A ticks: compressor air +$C_AIR_ADDED mL (half of the $((FE_SPENT * AIR_A_TICK / FE_A_TICK)) mL made from $FE_SPENT FE), dynamo +$D_AIR_ADDED mL"

echo "== B: two tubes carry air to a dynamo across the network =="
# compressor[east face] - advanced tube - advanced tube - [west face]dynamo: 19 bar is
# above the dynamo's 15 bar gate and below every handler's danger pressure.
F=$((X0 + 2))
T1=$((X0 + 3))
T2=$((X0 + 4))
DY=$((X0 + 5))
set_block "$F" 101 0 "pneumaticcraft:flux_compressor[facing=west,active=false]"
set_block "$T1" 101 0 "pneumaticcraft:advanced_pressure_tube[down=false,up=false,north=false,south=false,west=false,east=false]"
set_block "$T2" 101 0 "pneumaticcraft:advanced_pressure_tube[down=false,up=false,north=false,south=false,west=false,east=false]"
set_block "$DY" 101 0 "pneumaticcraft:pneumatic_dynamo[facing=east,active=false]"
[ "$(block_name "$F" 101 0)" = "pneumaticcraft:flux_compressor" ] || fail "the compressor did not place at $F"
[ "$(block_name "$T1" 101 0)" = "pneumaticcraft:advanced_pressure_tube" ] || fail "the first tube did not place"
[ "$(block_name "$T2" 101 0)" = "pneumaticcraft:advanced_pressure_tube" ] || fail "the second tube did not place"
[ "$(block_name "$DY" 101 0)" = "pneumaticcraft:pneumatic_dynamo" ] || fail "the dynamo did not place"
# 19 bar everywhere: the network is one pressure, so the dynamo runs above its 15 bar gate.
for pos in "$F::$BAR_19_FEEDER" "$T1::$BAR_19_TUBE" "$T2::$BAR_19_TUBE" "$DY::$BAR_19_DYNAMO"; do
    say "pneumaticcraft air ${pos%%::*} 101 0 ${pos##*::}"
done
# The compressor itself is fed: what the dynamo makes has to come from FE, across both tubes.
say "pneumaticcraft energy $F 101 0 $CAPACITY"
ctl wait 40 >/dev/null
info "$F" 101 0 B0
info "$T1" 101 0 B1
info "$T2" 101 0 B2
info "$DY" 101 0 B3
awk -v bar="$B3_BAR" 'BEGIN { exit !(bar + 0 > 18) }' \
    || fail "the network settled at $B3_BAR bar, not the 19 its four handlers were filled to"
awk -v bar="$B1_BAR" 'BEGIN { exit !(bar + 0 > 18) }' \
    || fail "the first tube reads $B1_BAR bar, not the network's pressure"
[ "$B1_AIR" -gt 0 ] || fail "the first tube holds no air ($B1_AIR mL)"
[ "$B2_AIR" -gt 0 ] || fail "the second tube holds no air ($B2_AIR mL)"
ctl wait 100 >/dev/null
info "$F" 101 0 B4
info "$T1" 101 0 B5
info "$T2" 101 0 B6
info "$DY" 101 0 B7
[ "$B7_FE" -gt "$B3_FE" ] || fail "the dynamo made no FE across the tubes (${B3_FE} -> ${B7_FE})"
awk -v bar="$B7_BAR" 'BEGIN { exit !(bar + 0 > 15) }' \
    || fail "the network fell to $B7_BAR bar, below the dynamo's gate, so its FE is not the tube's"
[ "$B5_AIR" -lt "$B1_AIR" ] || fail "the first tube did not feed the dynamo ($B1_AIR -> $B5_AIR mL)"
[ "$B6_AIR" -lt "$B2_AIR" ] || fail "the second tube did not feed the dynamo ($B2_AIR -> $B6_AIR mL)"
[ "$B4_FE" -lt "$B0_FE" ] || fail "the compressor spent no FE refilling the network"
TICKS_B=$((B4_T - B0_T))
[ $((B0_FE - B4_FE)) -ge $((FE_A_TICK * TICKS_B - 5 * FE_A_TICK - 200)) ] \
    || fail "the compressor spent only $((B0_FE - B4_FE)) FE in $TICKS_B ticks"
echo "  tubes ${B1_AIR}->${B5_AIR} and ${B2_AIR}->${B6_AIR} mL, FE made ${B3_FE}->${B7_FE}, compressor FE ${B0_FE}->${B4_FE} in $TICKS_B ticks"

echo "== C: the six connection booleans follow the network =="
assert_side "$T1" 101 0 west true
assert_side "$T1" 101 0 east true
assert_side "$T1" 101 0 north false
assert_side "$T1" 101 0 south false
assert_side "$T1" 101 0 up false
assert_side "$T2" 101 0 west true
assert_side "$T2" 101 0 east true
# A tube hung off one machine: one real connection, so the opposite side is shown too.
D1=$((X0 + 8))
D2=$((X0 + 9))
set_block "$D1" 101 8 "pneumaticcraft:flux_compressor[facing=west,active=false]"
set_block "$D2" 101 8 "pneumaticcraft:pressure_tube[down=false,up=false,north=false,south=false,west=false,east=false]"
ctl wait 10 >/dev/null
assert_side "$D2" 101 8 west true
assert_side "$D2" 101 8 east true
assert_side "$D2" 101 8 north false

echo "== D: a closed ring of tubes shares the air and keeps it =="
R1=$((X0 + 3))
R2=$((X0 + 4))
R3=$((X0 + 4))
R4=$((X0 + 3))
RZ1=4
RZ2=5
for spot in "$R1:$RZ1" "$R2:$RZ1" "$R3:$RZ2" "$R4:$RZ2"; do
    set_block "${spot%%:*}" 101 "${spot##*:}" \
        "pneumaticcraft:pressure_tube[down=false,up=false,north=false,south=false,west=false,east=false]"
done
ctl wait 10 >/dev/null
say "pneumaticcraft air $R1 101 $RZ1 4000"
ctl wait 120 >/dev/null
info "$R1" 101 "$RZ1" R1
info "$R2" 101 "$RZ1" R2
info "$R3" 101 "$RZ2" R3
info "$R4" 101 "$RZ2" R4
RING_TOTAL=$((R1_AIR + R2_AIR + R3_AIR + R4_AIR))
RING_MIN=$(printf '%s\n' "$R1_AIR" "$R2_AIR" "$R3_AIR" "$R4_AIR" | sort -n | head -1)
RING_MAX=$(printf '%s\n' "$R1_AIR" "$R2_AIR" "$R3_AIR" "$R4_AIR" | sort -n | tail -1)
[ "$RING_TOTAL" -ge 3990 ] && [ "$RING_TOTAL" -le 4010 ] \
    || fail "the ring holds $RING_TOTAL mL of its 4,000: ${R1_AIR}/${R2_AIR}/${R3_AIR}/${R4_AIR}"
[ "$RING_MIN" -ge 900 ] && [ "$RING_MAX" -le 1100 ] \
    || fail "the ring split unevenly: ${R1_AIR}/${R2_AIR}/${R3_AIR}/${R4_AIR}"
echo "  ring: ${R1_AIR}/${R2_AIR}/${R3_AIR}/${R4_AIR} mL = $RING_TOTAL"

echo "== E: a dead-end tube vents what it is sent =="
say "pneumaticcraft energy $D1 101 8 $CAPACITY"
ctl wait 14 >/dev/null
info "$D2" 101 8 E0
ctl wait 200 >/dev/null
info "$D2" 101 8 E1
[ "$E1_AIR" -le 40 ] || fail "the dead-end tube holds $E1_AIR mL; it did not vent"
echo "  dead end after $((E1_T - E0_T)) ticks: $E1_AIR mL (the run's tubes held ${B1_AIR} mL)"

echo "== F: the three tubes have upstream's volumes and danger pressures =="
P1=$((X0 + 2))
P2=$((X0 + 4))
P3=$((X0 + 6))
for spot in "$P1|pneumaticcraft:pressure_tube|1000|5.000|5000" \
            "$P2|pneumaticcraft:reinforced_pressure_tube|1000|10.000|10000" \
            "$P3|pneumaticcraft:advanced_pressure_tube|4000|20.000|80000"; do
    IFS='|' read -r x id volume bar air <<<"$spot"
    set_block "$x" 101 -12 "$id[down=false,up=false,north=false,south=false,west=false,east=false]"
    [ "$(block_name "$x" 101 -12)" = "$id" ] || fail "$id did not place at $x 101 -12"
    say "pneumaticcraft air $x 101 -12 $air"
    ctl wait 14 >/dev/null
    info "$x" 101 -12 "T${x}"
    eval "got_volume=\${T${x}_VOLUME}"; eval "got_bar=\${T${x}_BAR}"; eval "got_air=\${T${x}_AIR}"
    [ "$got_volume" = "$volume" ] || fail "$id reads volume=$got_volume, expected $volume"
    [ "$got_air" = "$air" ] || fail "$id stores $got_air mL, expected its danger $air"
    [ "$got_bar" = "$bar" ] || fail "$id reads $got_bar bar, expected $bar"
    # A lone tube reaches no other handler, so it keeps what it was given; exactly at the
    # danger pressure the overpressure check does not run (it is a strict above).
    ctl wait 40 >/dev/null
    info "$x" 101 -12 "U${x}"
    eval "kept=\${U${x}_AIR}"
    [ "$kept" = "$air" ] || fail "$id alone lost air: $air -> $kept mL"
done
echo "  $P1 / $P2 / $P3: 1,000 mL at 5 bar, 1,000 mL at 10 bar, 4,000 mL at 20 bar; all kept"

echo "== G: the three tube items are in the game =="
slot=0
for item in pressure_tube reinforced_pressure_tube advanced_pressure_tube; do
    ctl command "item replace entity @s hotbar.$slot with pneumaticcraft:$item 3" >/dev/null
    slot=$((slot + 1))
done
ctl wait 6 >/dev/null
INVENTORY=$(ctl inventory)
for item in pressure_tube reinforced_pressure_tube advanced_pressure_tube; do
    echo "$INVENTORY" | jq -e --arg id "pneumaticcraft:$item" \
        '[.hotbar[], .main[] | select(.item == $id) | .count] | add == 3' >/dev/null \
        || fail "the $item item is not in the inventory"
done
echo "  gave pressure_tube, reinforced_pressure_tube, advanced_pressure_tube x3 each"

echo "== H: a block that is not a PneumaticCraft machine =="
set_block "$P3" 101 -14 "minecraft:stone"
say "pneumaticcraft info $P3 101 -14"
ctl wait 14 >/dev/null
NON_LINE=$(ctl messages 14 | jq -r '.chat[]' | grep -m1 'not a' || true)
[ -n "$NON_LINE" ] || fail "no 'not a ...' reply for a stone block"
echo "  $NON_LINE"

echo "== I: the pneumatic wrench toggles a tube side closed =="
# A second 19 bar line (compressor - advanced tube - advanced tube - dynamo) at z=-16: the
# first tube starts with links=2. A wrench click on it (from south-east above, onto its east
# arm, as upstream's focused-side trace resolves) closes its east side: links=1, east shown
# false, no dead-end vent despite the single remaining link, and the next tube's west side
# auto-closes (upstream's neighbour rule), leaving it with links=1 too.
W1=$((X0 + 2))
W2=$((X0 + 3))
W3=$((X0 + 4))
W4=$((X0 + 5))
WZ=-16
set_block "$W1" 101 $WZ "pneumaticcraft:flux_compressor[facing=west,active=false]"
set_block "$W2" 101 $WZ "pneumaticcraft:advanced_pressure_tube[down=false,up=false,north=false,south=false,west=false,east=false]"
set_block "$W3" 101 $WZ "pneumaticcraft:advanced_pressure_tube[down=false,up=false,north=false,south=false,west=false,east=false]"
set_block "$W4" 101 $WZ "pneumaticcraft:pneumatic_dynamo[facing=east,active=false]"
[ "$(block_name "$W2" 101 $WZ)" = "pneumaticcraft:advanced_pressure_tube" ] || fail "the wrench-phase tube did not place"
for pos in "$W1::$BAR_19_FEEDER" "$W2::$BAR_19_TUBE" "$W3::$BAR_19_TUBE" "$W4::$BAR_19_DYNAMO"; do
    say "pneumaticcraft air ${pos%%::*} 101 $WZ ${pos##*::}"
done
say "pneumaticcraft energy $W1 101 $WZ $CAPACITY"
# The dynamo's FE buffer full too: it stops drawing air, so the 19 bar line stays at 19
# while the clicks run (measured flake in the 0.2.5 selftest leg: it drained to 15.197 bar).
say "pneumaticcraft energy $W4 101 $WZ $CAPACITY"
ctl wait 40 >/dev/null
info "$W2" 101 $WZ WI0
[ "$WI0_LINKS" = 2 ] || fail "before the wrench click the tube reads links=$WI0_LINKS, expected 2"
awk -v bar="$WI0_BAR" 'BEGIN { exit !(bar + 0 > 18) }' \
    || fail "before the wrench click the tube reads $WI0_BAR bar, not the network's 19"
ctl command 'item replace entity @s hotbar.0 with pneumaticcraft:pneumatic_wrench[minecraft:custom_data={"pneumaticcraft:air":30000}] 1' >/dev/null \
    || fail "giving the pneumatic wrench (ctl rc=$?)"
ctl wait 6 >/dev/null
ctl inventory | jq -e '[.hotbar[], .main[] | select(.item == "pneumaticcraft:pneumatic_wrench")] | length > 0' >/dev/null \
    || fail "the pneumatic wrench item is not in the inventory"
ctl select 1 >/dev/null || fail "selecting hotbar slot 1 for the wrench (ctl rc=$?)"
# Due south of the first tube's east arm, at floor level: the east face itself is
# buried against the next tube, so the click lands on the arm's south face. Standing
# south-east and above instead aims at the core's south face (measured in hosted run
# 49649495730: point [303.501, 101.501, -15.375], focused side south, closed=8).
ctl tp "${W2}.8" 101 -14.5 >/dev/null \
    || fail "teleporting to the wrench-phase tube (ctl rc=$?)"
ctl wait 6 >/dev/null
echo "  player at $(ctl state | jq -c '.player.position')"

# `ctl interact` cannot aim here: the tube's outline shape is one merged box
# (core + both arms share y/z ranges), so its aim point is the box centre and
# the hit lands on the core's south face (measured: point x=303.500, focused
# side south). Aim at the east arm's south face point directly, then click
# with the held wrench without re-aiming.
ctl look-at "${W2}.81" 101.5 -15.375 >/dev/null \
    || fail "looking at the east arm point (ctl rc=$?)"
ctl looking-at >/dev/null 2>&1 || true
echo "  crosshair on the east arm point"
ctl use-item >/dev/null || fail "use-item with the wrench on the east arm (ctl rc=$?)"
ctl wait 20 >/dev/null
ctl messages 20 | jq -r '.chat[]' | grep '^PCW' || true
info "$W2" 101 $WZ WI1
echo "  after the click: links=$WI1_LINKS closed=${WI1_CLOSED:-?} (east bit = 32)"
echo "  block state: $(ctl block "$W2" 101 $WZ | jq -c '{state, properties}')"
[ "$WI1_LINKS" = 1 ] || fail "after the wrench click the tube reads links=$WI1_LINKS, expected 1 (west only: east closed)"
assert_side "$W2" 101 $WZ east false
assert_side "$W2" 101 $WZ west true
info "$W3" 101 $WZ WI2
[ "$WI2_LINKS" = 1 ] || fail "the next tube reads links=$WI2_LINKS, expected 1 (its west side auto-closed)"
ctl wait 60 >/dev/null
info "$W2" 101 $WZ WI3
[ "$WI3_AIR" -ge $((WI1_AIR * 9 / 10)) ] \
    || fail "the closed tube vented like a dead end: $WI1_AIR -> $WI3_AIR mL with links=1 (a closed side stops the vent)"
echo "  wrench closed east: tube links=$WI1_LINKS, next tube links=$WI2_LINKS, air $WI1_AIR -> $WI3_AIR mL over the wait (no vent)"

echo "== J: the wrench rotates a machine and dismantles on sneak =="
# The wrench is held from phase I (hotbar slot 1). Counts of one item across the inventory.
count_item() { # ITEM_ID
    ctl inventory | jq --arg id "$1" '[.hotbar[], .main[] | select(.item == $id) | .count] | add // 0'
}
# Walk onto a dropped item until it is picked up: the pickup has flaked on both
# backends (runs 49856846426 selftest, d1c8c8d8 default, 49887068968 L4), so try
# the cells around the dropped block, a few times each. The teleport is the
# server's own /tp: a ctl tp over a distance is rubber-banded by the server
# ("moved wrongly"), which left the player far from the drop (run 50012795117
# and phase P's first wrench click). The dropped block's own cell is skipped:
# the block is still there and a move into it is rejected.
pick_up() { # X Y Z ITEM_ID BEFORE -> the item's count after the attempts
    local x=$1 y=$2 z=$3 id=$4 before=$5 spot attempt count
    count=$(count_item "$id")
    for spot in "$x $((y + 1)) $z" "$((x + 1)) $y $z" "$((x - 1)) $y $z" \
                "$x $y $((z + 1))" "$x $y $((z - 1))" "$x $((y + 1)) $((z + 1))"; do
        for attempt in 1 2 3; do
            [ "$count" -gt "$before" ] && break
            # shellcheck disable=SC2086 # the spot is a space-separated triple on purpose
            set -- $spot
            ctl command "tp @s $1.5 $2 $3.5" >/dev/null \
                || fail "teleporting to the drop (ctl rc=$?)"
            ctl wait 30 >/dev/null
            count=$(count_item "$id")
        done
        [ "$count" -gt "$before" ] && break
    done
    printf '%s' "$count"
}
# A wrench click; when ctl refuses (reach, aim...), print its own reason.
click() { # X Y Z [FACE] [--sneak]
    local out
    out=$(ctl interact "$@" 2>&1) || fail "ctl interact $* (ctl: $out)"
}
JX=$((X0 + 2))
JZ=-8
# Elevated 1.5 blocks south of the block: both the top face and the south face are in
# reach from here (at floor level the top face is not).
ctl tp "$JX.5" 102 -6.5 >/dev/null || fail "teleporting to the wrench phase (ctl rc=$?)"
ctl wait 6 >/dev/null
ctl select 1 >/dev/null || fail "selecting the wrench (ctl rc=$?)"

# J1: the horizontal-only flux compressor turns around Y from any clicked face
# (upstream forces the clicked side to UP when canRotateToTopOrBottom is false).
set_block "$JX" 101 "$JZ" "pneumaticcraft:flux_compressor[facing=east,active=false]"
assert_side "$JX" 101 "$JZ" facing east
before=$(side_state "$JX" 101 "$JZ" facing)
click "$JX" 101 "$JZ" south
ctl wait 4 >/dev/null
after=$(side_state "$JX" 101 "$JZ" facing)
echo "  wrench on the south face: facing $before -> $after"
[ "$after" = "south" ] || fail "the wrench did not turn the compressor: $before -> $after, expected south"
click "$JX" 101 "$JZ" up
ctl wait 4 >/dev/null
assert_side "$JX" 101 "$JZ" facing west
click "$JX" 101 "$JZ" south
ctl wait 4 >/dev/null
assert_side "$JX" 101 "$JZ" facing north
click "$JX" 101 "$JZ" up
ctl wait 4 >/dev/null
assert_side "$JX" 101 "$JZ" facing east
echo "  four clicks: east -> south -> west -> north -> east (top and south faces alike: the face is forced to up)"

# J2: the six-way dynamo turns around the clicked face's axis, and a click on the
# facing's own axis changes nothing (upstream's axis test).
DJZ=-10
set_block "$JX" 101 "$DJZ" "pneumaticcraft:pneumatic_dynamo[facing=east,active=false]"
ctl tp "$JX.5" 102 -8.5 >/dev/null || fail "teleporting beside the dynamo (ctl rc=$?)"
ctl wait 6 >/dev/null
assert_side "$JX" 101 "$DJZ" facing east
click "$JX" 101 "$DJZ" up
ctl wait 4 >/dev/null
assert_side "$JX" 101 "$DJZ" facing south
click "$JX" 101 "$DJZ" south
ctl wait 4 >/dev/null
assert_side "$JX" 101 "$DJZ" facing south
set_block "$JX" 101 "$DJZ" "pneumaticcraft:pneumatic_dynamo[facing=east,active=false]"
click "$JX" 101 "$DJZ" south
ctl wait 4 >/dev/null
assert_side "$JX" 101 "$DJZ" facing down
echo "  dynamo: east x up -> south; south on the south face -> kept; east x south -> down"

# J3: sneak-dismantle a machine: it drops even in creative (upstream preserves the
# block entity), and the item carries its saved data as minecraft:block_entity_data.
KX=$((X0 + 6))
set_block "$KX" 101 "$JZ" "pneumaticcraft:flux_compressor[facing=east,active=false]"
ctl tp "$KX.5" 102 -6.5 >/dev/null || fail "teleporting to the dismantle phase (ctl rc=$?)"
ctl wait 6 >/dev/null
say "pneumaticcraft air $KX 101 $JZ 3000"
ctl wait 14 >/dev/null
info "$KX" 101 "$JZ" K0
before_machine=$(count_item "pneumaticcraft:flux_compressor")
click "$KX" 101 "$JZ" south --sneak
ctl tp "$KX.5" 101 -7.6 >/dev/null || fail "teleporting to the drop (ctl rc=$?)"
ctl wait 30 >/dev/null
[ "$(block_name "$KX" 101 "$JZ")" = "minecraft:air" ] \
    || fail "the sneak click left $(block_name "$KX" 101 "$JZ") standing"
after_machine=$(count_item "pneumaticcraft:flux_compressor")
[ "$after_machine" -gt "$before_machine" ] \
    || fail "the dismantled compressor did not drop in creative ($before_machine -> $after_machine)"
ctl command "data get entity @s Inventory" >/dev/null
ctl wait 4 >/dev/null
DATA_LINE=$(ctl messages 6 | jq -r '.chat[]' | grep 'flux_compressor' | head -1 || true)
echo "  carried item: $DATA_LINE"
printf '%s' "$DATA_LINE" | grep -q 'block_entity_data' \
    || fail "the dropped compressor carries no block_entity_data"
item_air=$(printf '%s' "$DATA_LINE" | grep -o 'air: [-0-9]*' | head -1 | awk '{print $2}')
echo "  item air=$item_air (the machine read $K0_AIR mL just before)"
[ -n "$item_air" ] || fail "the dropped compressor's saved data has no air"
lost=$((K0_AIR - item_air))
[ "$lost" -ge 0 ] && [ "$lost" -le 1000 ] \
    || fail "the dropped compressor carries air=$item_air, not the $K0_AIR it had (a standing machine leaks while the clicks run)"

# J4: a tube: no drop in creative (PressureTubeBlock overrides), a drop in survival,
# and its saved air rides the item exactly.
TX=$((X0 + 8))
ctl tp "$TX.5" 102 -6.5 >/dev/null || fail "teleporting to the tube dismantle (ctl rc=$?)"
ctl wait 6 >/dev/null
set_block "$TX" 101 "$JZ" "pneumaticcraft:pressure_tube[down=false,up=false,north=false,south=false,west=false,east=false]"
before_tube=$(count_item "pneumaticcraft:pressure_tube")
click "$TX" 101 "$JZ" south --sneak
ctl wait 20 >/dev/null
[ "$(block_name "$TX" 101 "$JZ")" = "minecraft:air" ] || fail "the sneaked wrench left the tube standing"
after_tube=$(count_item "pneumaticcraft:pressure_tube")
[ "$after_tube" = "$before_tube" ] \
    || fail "a creative sneak-dismantle of a tube dropped one ($before_tube -> $after_tube); upstream drops only in survival"
ctl command "gamemode survival @p" >/dev/null || fail "switching to survival (ctl rc=$?)"
ctl wait 6 >/dev/null
set_block "$TX" 101 "$((JZ - 2))" "pneumaticcraft:pressure_tube[down=false,up=false,north=false,south=false,west=false,east=false]"
say "pneumaticcraft air $TX 101 $((JZ - 2)) 4000"
ctl wait 14 >/dev/null
info "$TX" 101 "$((JZ - 2))" T0
[ "$T0_AIR" = 4000 ] || fail "the lone tube holds $T0_AIR mL, expected 4000 (it must not leak with no connection)"
before_tube=$(count_item "pneumaticcraft:pressure_tube")
click "$TX" 101 "$((JZ - 2))" south --sneak
[ "$(block_name "$TX" 101 "$((JZ - 2))")" = "minecraft:air" ] || fail "the survival sneak left the tube standing"
after_tube=$(pick_up "$TX" 101 "$((JZ - 1))" "pneumaticcraft:pressure_tube" "$before_tube")
[ "$after_tube" -gt "$before_tube" ] \
    || fail "a survival sneak-dismantle of a tube dropped nothing ($before_tube -> $after_tube)"
ctl command "data get entity @s Inventory" >/dev/null
ctl wait 4 >/dev/null
TUBE_LINE=$(ctl messages 6 | jq -r '.chat[]' | grep 'pressure_tube' | head -1 || true)
echo "  carried tube: $TUBE_LINE"
printf '%s' "$TUBE_LINE" | grep -q 'air: 4000' \
    || fail "the dropped tube does not carry its 4000 mL (block_entity_data)"
echo "  tube dismantled in survival with its air; in creative it removed without a drop"

echo "== K: overpressure explodes past critical and spares a handler below danger =="
# A handler that gained air while above its danger pressure draws the level's random; past
# its critical pressure it always explodes (upstream's `doOverpressureChecks`). A radius-1
# blast against these blocks (explosion resistance 10) breaks no neighbour block, so what
# the in-game check proves is the handler's destruction and the control's survival.
KX=$((X0 + 9))
KZ=12
set_block "$KX" 101 "$KZ" "pneumaticcraft:pressure_tube[down=false,up=false,north=false,south=false,west=false,east=false]"
say "pneumaticcraft air $KX 101 $KZ 8000"
ctl wait 40 >/dev/null
echo "  basic tube at 8 bar (critical 7): $(block_name "$KX" 101 "$KZ")"
[ "$(block_name "$KX" 101 "$KZ")" = "minecraft:air" ] || fail "the 8 bar tube did not explode: $(block_name "$KX" 101 "$KZ")"
# The blast result as the tick reported it, when the server log keeps it.
ctl logs --lines 200 2>/dev/null | grep 'PCE' || true

# K2: the control at 4 bar, below the basic tube's danger (5): it survives whole.
set_block "$((KX + 2))" 101 "$KZ" "pneumaticcraft:pressure_tube[down=false,up=false,north=false,south=false,west=false,east=false]"
say "pneumaticcraft air $((KX + 2)) 101 $KZ 4000"
ctl wait 40 >/dev/null
[ "$(block_name "$((KX + 2))" 101 "$KZ")" = "pneumaticcraft:pressure_tube" ] || fail "the 4 bar control tube exploded"
info "$((KX + 2))" 101 "$KZ" K2
[ "$K2_AIR" = 4000 ] || fail "the control tube holds $K2_AIR mL, expected 4,000"
echo "  control at 4 bar: $(block_name "$((KX + 2))" 101 "$KZ") air=$K2_AIR"

# K3: a machine at 26 bar (tier-two critical 25) explodes too.
set_block "$KX" 101 "$((KZ + 3))" "pneumaticcraft:flux_compressor[facing=east,active=false]"
say "pneumaticcraft air $KX 101 $((KZ + 3)) 260000"
ctl wait 40 >/dev/null
echo "  compressor at 26 bar (critical 25): $(block_name "$KX" 101 "$((KZ + 3))")"
[ "$(block_name "$KX" 101 "$((KZ + 3))")" = "minecraft:air" ] || fail "the 26 bar compressor did not explode"

# K4: the machine control at 19 bar, below tier two's danger (20): it survives.
set_block "$((KX + 2))" 101 "$((KZ + 3))" "pneumaticcraft:flux_compressor[facing=east,active=false]"
say "pneumaticcraft air $((KX + 2)) 101 $((KZ + 3)) 190000"
ctl wait 40 >/dev/null
[ "$(block_name "$((KX + 2))" 101 "$((KZ + 3))")" = "pneumaticcraft:flux_compressor" ] || fail "the 19 bar compressor exploded"
echo "  compressor control at 19 bar survived"

echo "== L: the safety-valve tube module caps and vents instead of exploding =="
# SafetyValveModule: installed on a tube side by right-clicking the tube with the module
# item, it replaces the overpressure check, caps the pressure at the tube's critical one and
# vents from its side above the threshold (4.92 bar; 19.9 on the advanced tube, whose danger
# is 20). The 9 bar control without the module is the differential: it explodes (phase K).
LX=$((X0 + 12))
LZ=6
AZ=$((LZ + 3))
set_block "$LX" 101 "$LZ" "pneumaticcraft:pressure_tube[down=false,up=false,north=false,south=false,west=false,east=false]"
ctl command "item replace entity @s hotbar.1 with pneumaticcraft:safety_tube_module 1" >/dev/null \
    || fail "giving the safety-valve module (ctl rc=$?)"
ctl wait 6 >/dev/null
ctl select 2 >/dev/null || fail "selecting hotbar slot 2 for the module (ctl rc=$?)"
# The right-click can flake (hosted GH run 49853159538: the click on the advanced
# tube dispatched nothing while the same click passed on Circle), so each install
# re-aims and reads the module bits back, up to three times.
install_module() { # X Y Z PREFIX ITEM
    local x=$1 y=$2 z=$3 prefix=$4 item=$5 attempt modules
    for attempt in 1 2 3 4 5 6; do
        # The server's /tp, not ctl tp: a ctl tp is rubber-banded ("moved wrongly"),
        # and a click before the correction lands out of reach and dispatches nothing
        # (measured: run 50074327690, L3).
        ctl command "tp @s $x.5 102 $((z + 1)).5" >/dev/null || fail "teleporting to the module click (ctl rc=$?)"
        ctl wait 10 >/dev/null
        click "$x" "$y" "$z" south
        ctl wait 20 >/dev/null
        info "$x" "$y" "$z" "$prefix"
        eval "modules=\${${prefix}_MODULES}"
        if [ "$modules" = "8" ]; then
            echo "  module $item on $x $y $z: modules=$modules (south, attempt $attempt)"
            return 0
        fi
        echo "  install attempt $attempt left modules=$modules; re-aiming" >&2
    done
    return 1
}
install_module "$LX" 101 "$LZ" L0 pneumaticcraft:safety_tube_module \
    || fail "the safety valve did not install on the basic tube"

# L1: filled past the basic tube's critical (7 bar) the module tube survives; the valve
# caps it at critical and vents it down to the threshold band instead of exploding.
say "pneumaticcraft air $LX 101 $LZ 9000"
ctl wait 40 >/dev/null
[ "$(block_name "$LX" 101 "$LZ")" = "pneumaticcraft:pressure_tube" ] \
    || fail "the safety-valve tube exploded: $(block_name "$LX" 101 "$LZ")"
info "$LX" 101 "$LZ" L1
[ "$L1_AIR" -ge 4000 ] && [ "$L1_AIR" -le 4920 ] \
    || fail "the safety valve left the 9 bar tube at $L1_AIR mL, expected the 4.92 bar threshold band (4,000..4,920)"
echo "  module tube at 9 bar: survived, air=$L1_AIR (the threshold band)"

# L2: the differential - the same 9 bar fill on a tube without the module explodes.
# Step out of the blast's reach first (the harness is in survival since J4).
ctl tp "$((LX - 2)).5" 101 "$((LZ + 1)).5" >/dev/null || fail "stepping away from the blast (ctl rc=$?)"
ctl wait 6 >/dev/null
set_block "$((LX + 2))" 101 "$LZ" "pneumaticcraft:pressure_tube[down=false,up=false,north=false,south=false,west=false,east=false]"
say "pneumaticcraft air $((LX + 2)) 101 $LZ 9000"
ctl wait 40 >/dev/null
[ "$(block_name "$((LX + 2))" 101 "$LZ")" = "minecraft:air" ] \
    || fail "the 9 bar control tube without the module did not explode: $(block_name "$((LX + 2))" 101 "$LZ")"
echo "  control tube at 9 bar without the module: exploded"

# L3: the advanced tube's valve uses 19.9 bar, not 4.92: 24 bar settles just under 19.9,
# where a basic-threshold valve would have taken it to ~4.5 bar.
set_block "$LX" 101 "$AZ" "pneumaticcraft:advanced_pressure_tube[down=false,up=false,north=false,south=false,west=false,east=false]"
install_module "$LX" 101 "$AZ" L3M pneumaticcraft:safety_tube_module \
    || fail "the safety valve did not install on the advanced tube"
say "pneumaticcraft air $LX 101 $AZ 96000"
ctl wait 60 >/dev/null
[ "$(block_name "$LX" 101 "$AZ")" = "pneumaticcraft:advanced_pressure_tube" ] \
    || fail "the advanced safety-valve tube exploded: $(block_name "$LX" 101 "$AZ")"
info "$LX" 101 "$AZ" L3
[ "$L3_AIR" -ge 75000 ] && [ "$L3_AIR" -le 79000 ] \
    || fail "the advanced tube's valve settled at $L3_AIR mL, expected the 19.9 bar band (~78,800; a 4.92 threshold would leave ~18,000)"
echo "  advanced module tube at 24 bar: survived, air=$L3_AIR (the 19.9 bar band)"

# L4: a sneak wrench click detaches the module (dropping it outside creative) instead of
# dismantling the tube.
ctl command "gamemode survival @p" >/dev/null || fail "switching to survival (ctl rc=$?)"
ctl wait 6 >/dev/null
ctl command 'item replace entity @s hotbar.0 with pneumaticcraft:pneumatic_wrench[minecraft:custom_data={"pneumaticcraft:air":30000}] 1' >/dev/null \
    || fail "giving the wrench back (ctl rc=$?)"
ctl wait 6 >/dev/null
ctl select 1 >/dev/null || fail "selecting hotbar slot 1 for the wrench (ctl rc=$?)"
before_module=$(count_item "pneumaticcraft:safety_tube_module")
click "$LX" 101 "$AZ" south --sneak
ctl wait 20 >/dev/null
[ "$(block_name "$LX" 101 "$AZ")" = "pneumaticcraft:advanced_pressure_tube" ] \
    || fail "the sneak wrench click dismantled the tube instead of detaching the module"
after_module=$(pick_up "$LX" 101 "$((AZ + 1))" "pneumaticcraft:safety_tube_module" "$before_module")
[ "$after_module" -gt "$before_module" ] \
    || fail "the detached module dropped nothing ($before_module -> $after_module)"
info "$LX" 101 "$AZ" L4
[ "$L4_MODULES" = "0" ] || fail "after the removal the tube still reads modules=$L4_MODULES"
echo "  sneak wrench detach: tube kept, module dropped ($before_module -> $after_module), modules=0"

echo "== M: the pressure-gauge tube module reads the pressure and emits redstone =="
# PressureGaugeModule: a redstone-emitting module installed on a tube side like the safety
# valve. Its level is (int)(pressure / 7.5 * 15) - the jar's own tooltip says 2.0 x pressure -
# and the tube answers it on the module's own side only (PressureTubeBlock.getSignal). The
# redstone wire beside the module reads it; a tube without the module is the differential.
MX=$((X0 + 2))
MZ=14
MW=$((MZ + 1))
set_block "$MX" 101 "$MZ" "pneumaticcraft:pressure_tube[down=false,up=false,north=false,south=false,west=false,east=false]"
ctl command "item replace entity @s hotbar.2 with pneumaticcraft:pressure_gauge_module 1" >/dev/null \
    || fail "giving the pressure gauge module (ctl rc=$?)"
ctl wait 6 >/dev/null
ctl select 3 >/dev/null || fail "selecting hotbar slot 3 for the gauge (ctl rc=$?)"
install_module "$MX" 101 "$MZ" M0 pneumaticcraft:pressure_gauge_module \
    || fail "the pressure gauge did not install on the basic tube"
say "pneumaticcraft air $MX 101 $MZ 4000"
ctl wait 20 >/dev/null
info "$MX" 101 "$MZ" M1
[ "$M1_BAR" = "4.000" ] || fail "the gauge tube reads $M1_BAR bar, expected 4.000"
set_block "$MX" 101 "$MW" "minecraft:redstone_wire"
ctl wait 8 >/dev/null
P_HIGH=$(side_state "$MX" 101 "$MW" power)
echo "  gauge tube at 4 bar: modules=$M1_MODULES, wire power=$P_HIGH"

# M1: the gauge emits from its side.
[ "$M1_MODULES" = "8" ] || fail "the gauge's side bit is missing: modules=$M1_MODULES"
[ "$P_HIGH" -gt 0 ] || fail "the wire beside the gauge reads power=$P_HIGH, expected the gauge's signal"

# M2: the level tracks the tube's pressure (the tick re-notifies the neighbours on a change).
say "pneumaticcraft air $MX 101 $MZ 2000"
ctl wait 20 >/dev/null
info "$MX" 101 "$MZ" M2
P_LOW=$(side_state "$MX" 101 "$MW" power)
echo "  gauge tube at 2 bar: bar=$M2_BAR, wire power=$P_LOW (was $P_HIGH at 4 bar)"
[ "$M2_BAR" = "2.000" ] || fail "the gauge tube reads $M2_BAR bar, expected 2.000"
[ "$P_LOW" -gt 0 ] && [ "$P_LOW" -lt "$P_HIGH" ] \
    || fail "the wire reads power=$P_LOW at 2 bar, expected 0 < $P_LOW < $P_HIGH"

# M3: emptied, the signal is 0 and so is the wire.
say "pneumaticcraft air $MX 101 $MZ 0"
ctl wait 20 >/dev/null
P_NONE=$(side_state "$MX" 101 "$MW" power)
[ "$P_NONE" = 0 ] || fail "the wire reads power=$P_NONE on an empty gauge tube, expected 0"

# M4: the differential - the same pressure on a tube without the module: no bit, no signal.
NX=$((MX + 2))
set_block "$NX" 101 "$MZ" "pneumaticcraft:pressure_tube[down=false,up=false,north=false,south=false,west=false,east=false]"
say "pneumaticcraft air $NX 101 $MZ 4000"
set_block "$NX" 101 "$MW" "minecraft:redstone_wire"
ctl wait 20 >/dev/null
info "$NX" 101 "$MZ" M4
P_CONTROL=$(side_state "$NX" 101 "$MW" power)
echo "  no-module tube at 4 bar: modules=$M4_MODULES, wire power=$P_CONTROL"
[ "$M4_MODULES" = "0" ] || fail "the control tube reads modules=$M4_MODULES, expected none"
[ "$P_CONTROL" = 0 ] || fail "the tube without a gauge emitted power=$P_CONTROL"

# M5: a sneak wrench click detaches the gauge (the tube stays), as it does for the valve.
ctl select 1 >/dev/null || fail "selecting the wrench (ctl rc=$?)"
ctl tp "$MX.5" 101 "$MW.5" >/dev/null || fail "teleporting to the gauge detach (ctl rc=$?)"
ctl wait 6 >/dev/null
click "$MX" 101 "$MZ" south --sneak
ctl wait 20 >/dev/null
[ "$(block_name "$MX" 101 "$MZ")" = "pneumaticcraft:pressure_tube" ] \
    || fail "the sneak wrench click dismantled the tube instead of detaching the gauge"
info "$MX" 101 "$MZ" M5
[ "$M5_MODULES" = "0" ] || fail "after the removal the tube still reads modules=$M5_MODULES"
echo "  gauge detach: tube kept, modules=0"

echo "== N: the regulator throttles a tube's output to its configured pressure =="
# RegulatorModule: an inline module. Its threshold is 4.9 bar at redstone 0 and 0 at 15
# (4.9 * (15 - level) / 15); it caps what the tube disperses through its side at
# (threshold - neighbour pressure) * neighbour volume, so that neighbour stops at the
# threshold while the source keeps filling. The same line without it is the differential.
NX=$((X0 + 10))
NZ=2
NS=$((NZ - 1))   # the source machine
NR=$NZ           # the regulator tube
ND=$((NZ + 1))   # the downstream tube
set_block "$NX" 101 "$NR" "pneumaticcraft:advanced_pressure_tube[down=false,up=false,north=false,south=false,west=false,east=false]"
ctl command "item replace entity @s hotbar.3 with pneumaticcraft:regulator_tube_module 1" >/dev/null \
    || fail "giving the regulator module (ctl rc=$?)"
ctl wait 6 >/dev/null
ctl select 4 >/dev/null || fail "selecting hotbar slot 4 for the regulator (ctl rc=$?)"
install_module "$NX" 101 "$NR" N0 pneumaticcraft:regulator_tube_module \
    || fail "the regulator did not install on the tube"
# Redstone 15 beside it: the threshold is 0 bar, so nothing may leave through its side.
set_block "$((NX + 1))" 101 "$NR" "minecraft:redstone_block"
set_block "$NX" 101 "$NS" "pneumaticcraft:flux_compressor[facing=north,active=false]"
set_block "$NX" 101 "$ND" "pneumaticcraft:advanced_pressure_tube[down=false,up=false,north=false,south=false,west=false,east=false]"
ctl command "item replace entity @s hotbar.2 with pneumaticcraft:pressure_gauge_module 1" >/dev/null \
    || fail "giving the pressure gauge (ctl rc=$?)"
ctl wait 6 >/dev/null
ctl select 3 >/dev/null || fail "selecting hotbar slot 3 for the gauge (ctl rc=$?)"
install_module "$NX" 101 "$ND" N1 pneumaticcraft:pressure_gauge_module \
    || fail "the gauge did not install on the downstream tube"
say "pneumaticcraft air $NX 101 $NS 190000"
ctl wait 60 >/dev/null
info "$NX" 101 "$NS" NA
info "$NX" 101 "$ND" NB
[ "$NB_BAR" = "0.000" ] \
    || fail "with redstone 15 (threshold 0) the downstream tube read $NB_BAR bar, expected 0"
echo "  redstone 15 (threshold 0): source $NA_BAR bar, downstream $NB_BAR bar"
# Redstone removed: the threshold is 4.9 bar, so the downstream tube fills to it and stops.
set_block "$((NX + 1))" 101 "$NR" "minecraft:air"
ctl wait 100 >/dev/null
info "$NX" 101 "$NS" NC
info "$NX" 101 "$ND" NP
info "$NX" 101 "$NR" NV
TOTAL=$((NC_AIR + NV_AIR + NP_AIR))
[ "$TOTAL" -ge 189990 ] && [ "$TOTAL" -le 190010 ] \
    || fail "the line holds $TOTAL mL of the 190,000 put in: air was lost"
echo "  conserved: $TOTAL mL across the source, the regulator tube and the downstream tube"
# The source is refilled: it keeps filling, the downstream tube must not pass the threshold.
say "pneumaticcraft air $NX 101 $NS 190000"
ctl wait 60 >/dev/null
info "$NX" 101 "$NS" NE
info "$NX" 101 "$ND" NF
awk -v bar="$NP_BAR" 'BEGIN { exit !(bar + 0 >= 4.5 && bar + 0 < 5.0) }' \
    || fail "the downstream tube settled at $NP_BAR bar, expected the regulator's 4.9 bar band"
awk -v bar="$NE_BAR" 'BEGIN { exit !(bar + 0 > 6) }' \
    || fail "the source reads $NE_BAR bar, expected well above the regulator's threshold"
awk -v bar="$NF_BAR" 'BEGIN { exit !(bar + 0 < 5.0) }' \
    || fail "after refilling the source the downstream tube passed to $NF_BAR bar"
awk -v a="$NC_BAR" -v b="$NE_BAR" 'BEGIN { exit !(b + 0 > a + 0) }' \
    || fail "the source did not keep filling: $NC_BAR -> $NE_BAR bar with the downstream capped"
echo "  regulator: downstream ${NB_BAR} -> ${NP_BAR} -> ${NF_BAR} bar, source ${NA_BAR} -> ${NC_BAR} -> ${NE_BAR} bar"

# N-diff: the same line without the regulator passes 4.9 bar.
DX=$((NX + 2))
set_block "$DX" 101 "$NS" "pneumaticcraft:flux_compressor[facing=north,active=false]"
set_block "$DX" 101 "$NR" "pneumaticcraft:advanced_pressure_tube[down=false,up=false,north=false,south=false,west=false,east=false]"
set_block "$DX" 101 "$ND" "pneumaticcraft:advanced_pressure_tube[down=false,up=false,north=false,south=false,west=false,east=false]"
say "pneumaticcraft air $DX 101 $NS 190000"
ctl wait 100 >/dev/null
info "$DX" 101 "$ND" NG
awk -v bar="$NG_BAR" 'BEGIN { exit !(bar + 0 > 6) }' \
    || fail "the differential tube without the regulator reads $NG_BAR bar, expected to pass 4.9"
echo "  without the regulator the downstream tube reached $NG_BAR bar"

# N-rider: any module suppresses a connected dead end's vent (upstream's couldLeak), the
# pair being the same dead end with and without a gauge. The machine is filled to the
# tube's own pressure so nothing disperses and only the vent can move the air.
EX=$((X0 - 4))
EZ=$((NZ + 4))
set_block "$EX" 101 "$EZ" "pneumaticcraft:flux_compressor[facing=north,active=false]"
set_block "$EX" 101 "$((EZ + 1))" "pneumaticcraft:pressure_tube[down=false,up=false,north=false,south=false,west=false,east=false]"
say "pneumaticcraft air $EX 101 $EZ 40000"
say "pneumaticcraft air $EX 101 $((EZ + 1)) 4000"
ctl command "item replace entity @s hotbar.2 with pneumaticcraft:pressure_gauge_module 1" >/dev/null \
    || fail "giving the gauge again (ctl rc=$?)"
ctl wait 6 >/dev/null
ctl select 3 >/dev/null || fail "selecting the gauge again (ctl rc=$?)"
install_module "$EX" 101 "$((EZ + 1))" NH pneumaticcraft:pressure_gauge_module \
    || fail "the gauge did not install on the dead-end tube"
# The dead end vents (180 mL a tick at 4 bar) while the module is being installed: refill
# it after, so the 100-tick wait below tests the module's suppression, not the install time
# (measured: run 50082504792 left 3346 mL of 4000).
say "pneumaticcraft air $EX 101 $((EZ + 1)) 4000"
ctl wait 100 >/dev/null
info "$EX" 101 "$((EZ + 1))" NI
set_block "$((EX + 2))" 101 "$EZ" "pneumaticcraft:flux_compressor[facing=north,active=false]"
set_block "$((EX + 2))" 101 "$((EZ + 1))" "pneumaticcraft:pressure_tube[down=false,up=false,north=false,south=false,west=false,east=false]"
say "pneumaticcraft air $((EX + 2)) 101 $EZ 40000"
say "pneumaticcraft air $((EX + 2)) 101 $((EZ + 1)) 4000"
ctl wait 200 >/dev/null
info "$((EX + 2))" 101 "$((EZ + 1))" NJ
[ "$NI_AIR" -gt 3500 ] \
    || fail "the dead end with a module holds $NI_AIR mL, expected the module to suppress its vent"
[ "$NJ_AIR" -lt 2500 ] || fail "the dead end without a module holds $NJ_AIR mL, expected it to vent"
echo "  dead end with a module: $NI_AIR mL; without: $NJ_AIR mL"

echo "== O: the flow detector emits redstone from the air that moves through its side =="
# FlowDetectorModule: an inline module that counts the air the tube disperses through its
# own side (IInfluenceDispersing.onAirDispersion) and emits flow / 5 (clamped 0..15) each
# tick, re-notifying the neighbours when the level changes. An inline module answers every
# face but the one opposite it (PressureTubeBlock.getSignal), so a wire beside the tube on a
# perpendicular side reads it. The compressor keeps the tube fed and the downstream bare
# tube is a dead end: it vents, so the flow keeps running. The same line without the module
# is the differential.
OX=$((X0 + 4))
OZ=8
OS=$((OZ - 1))   # the source machine
OD=$((OZ + 1))   # the venting downstream tube
OWX=$((OX + 1))  # the redstone wire beside the tube
set_block "$OX" 101 "$OZ" "pneumaticcraft:pressure_tube[down=false,up=false,north=false,south=false,west=false,east=false]"
ctl command "item replace entity @s hotbar.4 with pneumaticcraft:flow_detector_module 1" >/dev/null \
    || fail "giving the flow detector module (ctl rc=$?)"
ctl wait 6 >/dev/null
ctl select 5 >/dev/null || fail "selecting hotbar slot 5 for the flow detector (ctl rc=$?)"
install_module "$OX" 101 "$OZ" O0 pneumaticcraft:flow_detector_module \
    || fail "the flow detector did not install on the tube"
set_block "$OX" 101 "$OS" "pneumaticcraft:flux_compressor[facing=north,active=false]"
set_block "$OX" 101 "$OD" "pneumaticcraft:pressure_tube[down=false,up=false,north=false,south=false,west=false,east=false]"
set_block "$OWX" 101 "$OZ" "minecraft:redstone_wire"
say "pneumaticcraft energy $OX 101 $OS $CAPACITY"
say "pneumaticcraft air $OX 101 $OS 20000"
ctl wait 4 >/dev/null
P_FLOW=$(side_state "$OWX" 101 "$OZ" power)
info "$OX" 101 "$OZ" O1
echo "  detector tube: modules=$O1_MODULES, wire power=$P_FLOW while air moves (bar=$O1_BAR)"

# O1: with air moving through its side the detector lights the wire.
[ "$O1_MODULES" = "8" ] || fail "the flow detector's side bit is missing: modules=$O1_MODULES"
[ "$P_FLOW" -gt 0 ] || fail "the wire beside the flow detector reads power=$P_FLOW while air moves, expected a signal"

# O2: the machine's FE removed, the flow stops and the wire falls back to 0.
say "pneumaticcraft energy $OX 101 $OS 0"
ctl wait 900 >/dev/null
P_AFTER=$(side_state "$OWX" 101 "$OZ" power)
echo "  no FE: wire power=$P_AFTER (was $P_FLOW)"
[ "$P_AFTER" = 0 ] || fail "the wire still reads power=$P_AFTER after the FE was removed and the network drained"

# O3: the differential - the same line without the module emits nothing.
ODX=$((OX + 3))
set_block "$ODX" 101 "$OS" "pneumaticcraft:flux_compressor[facing=north,active=false]"
set_block "$ODX" 101 "$OZ" "pneumaticcraft:pressure_tube[down=false,up=false,north=false,south=false,west=false,east=false]"
set_block "$ODX" 101 "$OD" "pneumaticcraft:pressure_tube[down=false,up=false,north=false,south=false,west=false,east=false]"
set_block "$((ODX + 1))" 101 "$OZ" "minecraft:redstone_wire"
say "pneumaticcraft air $ODX 101 $OS 20000"
ctl wait 6 >/dev/null
P_CTRL=$(side_state "$((ODX + 1))" 101 "$OZ" power)
info "$ODX" 101 "$OZ" O3
echo "  no-module tube: modules=$O3_MODULES, wire power=$P_CTRL"
[ "$O3_MODULES" = "0" ] || fail "the control tube reads modules=$O3_MODULES, expected none"
[ "$P_CTRL" = 0 ] || fail "the tube without a flow detector emitted power=$P_CTRL"

echo "== P: the tube junction keeps its crossing channels apart =="
# TubeJunctionBlockEntity: one block entity holding two air handlers (TIER_TWO, 4,000 mL
# each). The block state's axis is the one direction no side connects through; the other
# two axes are independent channels. At axis=y the x axis is the main handler (`air`) and
# the z axis the second (`air2`), so a line along one never mixes into the other. A plain
# tube at the same spot has one handler and mixes both axes - the differential.
PX=$((X0 + 8))
PZ=-4
PX2=$((PX + 3))
PZ2=$((PZ - 3))
set_block "$PX" 101 "$PZ" "pneumaticcraft:tube_junction[axis=y]"
[ "$(block_name "$PX" 101 "$PZ")" = "pneumaticcraft:tube_junction" ] \
    || fail "the tube junction did not place"
assert_side "$PX" 101 "$PZ" axis y
ctl command "item replace entity @s hotbar.5 with pneumaticcraft:tube_junction 1" >/dev/null \
    || fail "giving the tube junction item (ctl rc=$?)"
ctl wait 6 >/dev/null
ctl inventory | jq -e '[.hotbar[], .main[] | select(.item == "pneumaticcraft:tube_junction")] | length > 0' >/dev/null \
    || fail "the tube_junction item is not in the inventory"
# A compressor north of the junction (its pneumatic face points back south) filled to
# 20,000 mL = 2 bar, and an empty one east of it.
set_block "$PX" 101 "$((PZ - 1))" "pneumaticcraft:flux_compressor[facing=north,active=false]"
set_block "$((PX + 1))" 101 "$PZ" "pneumaticcraft:flux_compressor[facing=east,active=false]"
say "pneumaticcraft air $PX 101 $((PZ - 1)) 20000"
ctl wait 100 >/dev/null
info "$PX" 101 "$PZ" P1
info "$((PX + 1))" 101 "$PZ" P1E
# 20,000 mL over the 10,000 mL compressor + one 4,000 mL junction channel: 1.428 bar.
awk -v b="$P1_BAR2" 'BEGIN { exit !(b + 0 > 1.3 && b + 0 < 1.5) }' \
    || fail "the junction's north channel reads $P1_BAR2 bar, expected ~1.43 (20,000 mL over 14,000)"
[ "$P1_AIR2" -gt 0 ] || fail "the north fill left the second channel at $P1_AIR2 mL, expected the air"
# P1: the crossing channel stayed empty.
[ "$P1_AIR" = 0 ] || fail "the north fill reached the junction's main (x) channel: air=$P1_AIR mL"
[ "$P1E_AIR" = 0 ] || fail "the east arm received air from the north fill: $P1E_AIR mL"
echo "  north fill: junction air=$P1_AIR (x) air2=$P1_AIR2 bar2=$P1_BAR2 (z), east compressor air=$P1E_AIR"

# P2: the reverse - fill the east arm and the north channel stays empty.
set_block "$PX2" 101 "$PZ2" "pneumaticcraft:tube_junction[axis=y]"
set_block "$((PX2 + 1))" 101 "$PZ2" "pneumaticcraft:flux_compressor[facing=east,active=false]"
set_block "$PX2" 101 "$((PZ2 - 1))" "pneumaticcraft:flux_compressor[facing=north,active=false]"
say "pneumaticcraft air $((PX2 + 1)) 101 $PZ2 20000"
ctl wait 100 >/dev/null
info "$PX2" 101 "$PZ2" P2
[ "$P2_AIR" -gt 0 ] || fail "the east fill left the main channel at $P2_AIR mL, expected the air"
[ "$P2_AIR2" = 0 ] || fail "the east fill reached the second channel: air2=$P2_AIR2 mL"
awk -v b="$P2_BAR" 'BEGIN { exit !(b + 0 > 1.3 && b + 0 < 1.5) }' \
    || fail "the junction's east channel reads $P2_BAR bar, expected ~1.43"
echo "  east fill: junction air=$P2_AIR bar=$P2_BAR (x) air2=$P2_AIR2 (z)"

# P3: the differential - a plain tube at the same spot has one handler, so the north fill
# mixes into the east arm too.
set_block "$PX" 101 "$PZ2" "pneumaticcraft:pressure_tube[down=false,up=false,north=false,south=false,west=false,east=false]"
set_block "$PX" 101 "$((PZ2 - 1))" "pneumaticcraft:flux_compressor[facing=north,active=false]"
set_block "$((PX + 1))" 101 "$PZ2" "pneumaticcraft:flux_compressor[facing=east,active=false]"
say "pneumaticcraft air $PX 101 $((PZ2 - 1)) 20000"
ctl wait 100 >/dev/null
info "$PX" 101 "$PZ2" P3
info "$((PX + 1))" 101 "$PZ2" P3E
[ "$P3E_AIR" -gt 0 ] \
    || fail "the plain tube did not mix the north fill into the east arm (east compressor air=$P3E_AIR)"
echo "  plain tube: air=$P3_AIR bar=$P3_BAR, east compressor air=$P3E_AIR (mixed)"

# P4: a plain wrench click rotates the junction's axis; the channel on the old axis stops
# connecting (axis=z refuses the north/south sides).
ctl command 'item replace entity @s hotbar.0 with pneumaticcraft:pneumatic_wrench[minecraft:custom_data={"pneumaticcraft:air":30000}] 1' >/dev/null \
    || fail "giving the wrench for the junction (ctl rc=$?)"
ctl wait 6 >/dev/null
ctl select 1 >/dev/null || fail "selecting the wrench for the junction (ctl rc=$?)"
# The server's /tp, not ctl tp: a ctl tp over a distance is rubber-banded ("moved
# wrongly") and the click then fails out of reach (run 50012795117).
ctl command "tp @s $((PX)).5 102 $((PZ + 2)).5" >/dev/null || fail "teleporting to the junction (ctl rc=$?)"
ctl wait 10 >/dev/null
echo "  player at $(ctl state | jq -c '.player.position')"
# The click can dispatch nothing at all (measured: run 50071707797 - no rotation line),
# so re-aim and retry as the module install does.
for attempt in 1 2 3; do
    click "$PX" 101 "$PZ" south
    ctl wait 20 >/dev/null
    [ "$(side_state "$PX" 101 "$PZ" axis)" = z ] && break
    echo "  wrench click attempt $attempt left axis=$(side_state "$PX" 101 "$PZ" axis); re-aiming" >&2
done
assert_side "$PX" 101 "$PZ" axis z
info "$PX" 101 "$PZ" P4
[ "$P4_LINKS" = 1 ] \
    || fail "after the rotation the junction reads links=$P4_LINKS, expected 1 (the z axis is closed)"
echo "  wrench rotated the junction: axis=y -> z, links=$P4_LINKS"

# P5: a sneak-dismantle of the junction drops its item even in creative (a PNC block
# entity is preserved; a tube is the exception and drops only in survival, phase J4).
ctl command "gamemode creative @p" >/dev/null || fail "switching back to creative (ctl rc=$?)"
ctl wait 6 >/dev/null
before_junction=$(count_item "pneumaticcraft:tube_junction")
# The click can dispatch nothing (the same hosted flake P4 and the module installs retry).
for attempt in 1 2 3 4; do
    [ "$(block_name "$PX" 101 "$PZ")" = "minecraft:air" ] && break
    click "$PX" 101 "$PZ" south --sneak
    ctl wait 20 >/dev/null
    [ "$(block_name "$PX" 101 "$PZ")" = "minecraft:air" ] \
        || echo "  sneak click attempt $attempt left the junction standing; retrying" >&2
done
[ "$(block_name "$PX" 101 "$PZ")" = "minecraft:air" ] || fail "the sneak wrench left the junction standing"
after_junction=$(pick_up "$PX" 101 "$PZ" "pneumaticcraft:tube_junction" "$before_junction")
[ "$after_junction" -gt "$before_junction" ] \
    || fail "a creative sneak-dismantle of the junction dropped nothing ($before_junction -> $after_junction)"
echo "  junction dismantled in creative: dropped ($before_junction -> $after_junction)"

# P6: placing the junction against a face takes that face's axis (`getStateForPlacement`),
# where the block's default would be y.
set_block "$PX" 101 "$((PZ + 4))" "minecraft:stone"
ctl command "tp @s $((PX + 2)).5 102 $((PZ + 4)).5" >/dev/null || fail "teleporting to the placement (ctl rc=$?)"
ctl wait 10 >/dev/null
placed=false
for attempt in 1 2 3; do
    # The item is re-given every attempt: a use that placed it somewhere else would
    # otherwise leave the retry with an empty hand (measured: run 50372777758 placed
    # nothing and the retries could not have helped).
    ctl command "item replace entity @s hotbar.5 with pneumaticcraft:tube_junction 1" >/dev/null \
        || fail "giving another junction for placement (ctl rc=$?)"
    ctl wait 2 >/dev/null
    ctl select 6 >/dev/null || fail "selecting hotbar slot 6 for the junction (ctl rc=$?)"
    ctl look-at "$((PX + 1)).0" 101.5 "$((PZ + 4)).5" >/dev/null || fail "aiming at the stone's east face (ctl rc=$?)"
    # The view must reach the server before the use, and the item may have been swapped
    # out by the clicks in between (measured: run 50089505903 placed nothing).
    ctl wait 2 >/dev/null
    ctl use-item >/dev/null || fail "placing the junction (ctl rc=$?)"
    ctl wait 10 >/dev/null
    if [ "$(block_name "$((PX + 1))" 101 "$((PZ + 4))")" = "pneumaticcraft:tube_junction" ]; then
        placed=true
        break
    fi
    echo "  placement attempt $attempt left no junction; re-aiming" >&2
done
[ "$placed" = true ] || fail "the junction item placed nothing against the stone's east face"
assert_side "$((PX + 1))" 101 "$((PZ + 4))" axis x
echo "  placed against an east face: axis=x (the default would be y)"

echo "== Q: the manometer reads a block's pressure =="
# ManometerItem: the handheld gauge. Right-clicking a block prints its name and, when the
# block has an air handler, "Pressure: X bar" (one decimal, halves rounded down). Its own
# air (30 mL a use, charged at the charging station of phase R) is modelled since 0.2.11.
QX=$((X0 + 12))
# Away from every earlier phase's blocks (phase K used z=12 at this x): an adjacent handler
# would give the lone tube a connection and it would vent instead of holding its air.
QZ=-17
set_block "$QX" 101 "$QZ" "pneumaticcraft:pressure_tube[down=false,up=false,north=false,south=false,west=false,east=false]"
say "pneumaticcraft air $QX 101 $QZ 2000"
ctl wait 20 >/dev/null
# The tube really holds the air before the manometer reads it (2,000 mL over 1,000).
info "$QX" 101 "$QZ" Q0
[ "$Q0_BAR" = "2.000" ] || fail "the tube reads $Q0_BAR bar before the manometer, expected 2.000"
ctl command 'item replace entity @s hotbar.7 with pneumaticcraft:manometer[minecraft:custom_data={"pneumaticcraft:air":3000}] 1' >/dev/null \
    || fail "giving the manometer (ctl rc=$?)"
ctl wait 6 >/dev/null
ctl inventory | jq -e '[.hotbar[], .main[] | select(.item == "pneumaticcraft:manometer")] | length > 0' >/dev/null \
    || fail "the manometer item is not in the inventory"
ctl select 8 >/dev/null || fail "selecting hotbar slot 8 for the manometer (ctl rc=$?)"
# The readout as the newest chat lines, newest first: the click also runs the tube's own
# empty-hand use afterwards ("PCW no held stack"), so the lines are searched, not indexed.
# The readout as the game log's newest [CHAT] lines, newest last: a hook's feedback does
# not show in the client chat UI in this harness (only a command's does), but the server
# log carries the very lines a player sees. The same click also runs the tube's own
# empty-hand use afterwards ("PCW no held stack"), so the lines are searched, not indexed.
mano() { # X Y Z EXPECT (an extended regex the click's own output must match)
    # From above, clicking the top face: a tube's outline is a small core, and a ray from
    # the side enters through its top face instead, which ctl refuses as "no face of block
    # is visible from here" (run 50076103635). The server's /tp, not ctl tp: a ctl tp is
    # rubber-banded and the click then lands out of reach.
    ctl command "tp @s $1.5 103 $3.5" >/dev/null || fail "teleporting above the manometer target (ctl rc=$?)"
    ctl wait 12 >/dev/null
    local attempt
    # The click can dispatch late or flake (the module install does the same tries):
    # repeat until the newest lines carry the expected readout.
    for attempt in 1 2 3 4 5 6 7 8; do
        click "$1" "$2" "$3" up
        ctl wait 30 >/dev/null
        MANO_WIN=$(ctl logs --lines 60 | grep -F '[CHAT]' | tail -8)
        MANO_LAST=${MANO_WIN##*$'\n'}
        grep -qE "$4" <<< "$(printf '%s\n' "$MANO_WIN" | tail -2)" && break
        echo "  manometer click attempt $attempt did not print [$4]; re-clicking" >&2
    done
    echo "  manometer on $1 $2 $3:"
    printf '    %s\n' "$MANO_WIN"
}
mano "$QX" 101 "$QZ" 'Pressure: 2\.0 bar'
# Q1: the tube's pressure line, over the tube's name.
grep -qF 'Pressure Tube' <<< "$MANO_WIN" \
    || fail "the manometer did not name the tube: $MANO_WIN"
grep -qF 'Pressure: 2.0 bar' <<< "$MANO_WIN" \
    || fail "the manometer did not read 2.0 bar on the tube: $MANO_WIN"

# Q2: it reads the live pressure, not the first one seen.
say "pneumaticcraft air $QX 101 $QZ 500"
ctl wait 20 >/dev/null
mano "$QX" 101 "$QZ" 'Pressure: 0\.5 bar'
grep -qF 'Pressure: 0.5 bar' <<< "$MANO_WIN" \
    || fail "after emptying to 0.5 bar the manometer did not read 0.5: $MANO_WIN"

# Q3: a block without an air handler prints its name only: no pressure line follows it
# (the /tp feedback can arrive after the name, so the lines after it are searched).
set_block "$((QX + 1))" 101 "$QZ" "minecraft:stone"
mano "$((QX + 1))" 101 "$QZ" '\[CHAT\] Stone$'
Q3_AFTER=$(sed -n '/\[CHAT\] Stone$/,$p' <<< "$MANO_WIN" | tail -n +2)
[ -z "$(grep -F 'Pressure: ' <<< "$Q3_AFTER" || true)" ] \
    || fail "the manometer printed a pressure line for stone: $MANO_WIN"

# Q4: a machine answers too: the dynamo holds its air (only a flux compressor leaks), so
# 3,000 mL over its 10,000 mL is exactly 0.3 bar.
set_block "$QX" 101 "$((QZ + 2))" "pneumaticcraft:pneumatic_dynamo[facing=north,active=false]"
say "pneumaticcraft air $QX 101 $((QZ + 2)) 3000"
ctl wait 6 >/dev/null
mano "$QX" 101 "$((QZ + 2))" 'Pressure: 0\.3 bar'
grep -qF 'Pneumatic Dynamo' <<< "$MANO_WIN" \
    || fail "the manometer did not name the dynamo: $MANO_WIN"
grep -qF 'Pressure: 0.3 bar' <<< "$MANO_WIN" \
    || fail "the manometer did not read 0.3 bar on the dynamo: $MANO_WIN"

# Q5: the control - an empty hand prints no manometer line; a sentinel line marks where
# this click's output would start.
ctl command "item replace entity @s hotbar.7 with air" >/dev/null || fail "emptying the hand (ctl rc=$?)"
ctl wait 6 >/dev/null
Q5_MARK="Q5-SENTINEL-$RANDOM"
ctl command "say $Q5_MARK" >/dev/null || fail "the sentinel line (ctl rc=$?)"
ctl wait 6 >/dev/null
mano "$QX" 101 "$QZ" 'PCW no held stack'
grep -qF "$Q5_MARK" <<< "$MANO_WIN" || fail "the sentinel line left the window: $MANO_WIN"
after_sentinel() { sed -n "/$Q5_MARK/,\$p" <<< "$MANO_WIN" | tail -n +2; }
[ -z "$(after_sentinel | grep -F 'Pressure: ' || true)" ] \
    || fail "an empty hand printed a manometer line: $(after_sentinel | tr '\n' ' ')"

echo "== R: the charging station charges the manometer and the air canister =="
# ChargingStationBlockEntity: a 1,000 mL tier-two air handler with one charge slot, moving
# up to 10 mL a tick between its own air and the pressurizable item in the slot. Its
# pneumatic sides are its facing side and DOWN, so an advanced tube on the north side keeps
# it from venting, and a 19 bar network fills the manometer (full at 10 bar).
RX=$((X0 + 8))
RZ=-14
# A closed network: the station (facing north) - an advanced tube - a junction (which never
# vents, so no handler in the line is a dead end; a lone tube beside the station would vent
# the whole network away). All of it stands over the arena floor.
set_block "$RX" 101 "$RZ" "pneumaticcraft:charging_station[facing=north]"
set_block "$RX" 101 "$((RZ - 1))" "pneumaticcraft:advanced_pressure_tube[down=false,up=false,north=false,south=false,west=false,east=false]"
set_block "$RX" 101 "$((RZ - 2))" "pneumaticcraft:tube_junction[axis=x]"
say "pneumaticcraft air $RX 101 $((RZ - 1)) 76000"
say "pneumaticcraft air $RX 101 $((RZ - 2)) 76000"
say "pneumaticcraft air $RX 101 $RZ 19000"
ctl wait 10 >/dev/null
# Stand south of the station, on the floor, for every station click of this phase.
at_station() {
    ctl command "tp @s $RX.5 102 $((RZ + 2)).5" >/dev/null || fail "teleporting to the station (ctl rc=$?)"
    ctl wait 10 >/dev/null
}
at_station
# The held stack's air component, read back by /data get (the info line shows the slot's).
held_air() {
    ctl command "data get entity @s SelectedItem" >/dev/null || fail "the data get (ctl rc=$?)"
    ctl wait 4 >/dev/null
    local line
    line=$(ctl messages 12 | jq -r '.chat[]' | grep -m1 'has the following entity data' || true)
    [ -n "$line" ] || fail "no /data get reply for the held item"
    sed -n 's/.*pneumaticcraft:air": *\([0-9-]*\).*/\1/p' <<< "$line"
}
# R0: a manometer goes into the slot through the container. A click with the manometer
# cannot do it: its own onItemUseFirst measures the station and consumes the click, as
# upstream's does (the GUI is the unported half).
ctl command "item replace block $RX 101 $RZ container.0 with pneumaticcraft:manometer 1" >/dev/null \
    || fail "putting the manometer in the station's slot (ctl rc=$?)"
ctl wait 10 >/dev/null
info "$RX" 101 "$RZ" R0
[ "$R0_SLOT" = "pneumaticcraft:manometer" ] || fail "the manometer is not in the station's slot: $R0_SLOT"
# A fresh manometer (no air) starts charging at once: the read is below its max, not 0.
[ "$R0_SLOT_AIR" -lt 30000 ] || fail "the manometer in the slot is already full: $R0_SLOT_AIR"
# R1: 3,000 ticks of charging (the station starts at 19 bar, the network keeps feeding it).
ctl wait 3000 >/dev/null
info "$RX" 101 "$RZ" R1
echo "  after 3000 ticks: slot_air=$R1_SLOT_AIR (station $R1_BAR bar)"
[ "$R1_SLOT_AIR" = 30000 ] || fail "the manometer did not charge to its 30,000 mL max: $R1_SLOT_AIR"
# R2: the charged manometer reads pressure again, and the use spends 30 mL.
ctl command "item replace entity @s hotbar.7 from block $RX 101 $RZ container.0" >/dev/null \
    || fail "taking the charged manometer (ctl rc=$?)"
ctl select 8 >/dev/null || fail "selecting the charged manometer (ctl rc=$?)"
ctl wait 6 >/dev/null
say "pneumaticcraft air $QX 101 $QZ 2000"
ctl wait 20 >/dev/null
R_BEFORE=$(held_air)
# Upstream spends the 30 mL only outside creative, so the spending click is a survival one.
ctl command "gamemode survival @p" >/dev/null || fail "switching to survival for the air spend (ctl rc=$?)"
ctl wait 4 >/dev/null
mano "$QX" 101 "$QZ" 'Pressure: 2\.0 bar'
grep -qF 'Pressure: 2.0 bar' <<< "$MANO_WIN" || fail "the charged manometer did not read pressure: $MANO_WIN"
R_AFTER=$(held_air)
ctl command "gamemode creative @p" >/dev/null || fail "switching back to creative (ctl rc=$?)"
ctl wait 4 >/dev/null
echo "  manometer air $R_BEFORE -> $R_AFTER"
[ "$R_BEFORE" = 30000 ] || fail "the taken manometer holds $R_BEFORE mL, expected 30,000"
[ "$R_AFTER" = 29970 ] || fail "the manometer spent $((R_BEFORE - R_AFTER)) mL, expected 30"
# R3: a drained manometer prints upstream's out-of-air message instead of a readout.
ctl command "item replace entity @s hotbar.7 with pneumaticcraft:manometer 1" >/dev/null \
    || fail "giving an empty manometer (ctl rc=$?)"
ctl wait 6 >/dev/null
mano "$QX" 101 "$QZ" 'out of air'
grep -qF 'out of air' <<< "$MANO_WIN" || fail "the empty manometer did not print its out-of-air line: $MANO_WIN"
# R4: the air canister is chargeable too, through the block's own click (it has no item
# hook), and an empty-hand click takes it back out.
ctl command "item replace block $RX 101 $RZ container.0 with air" >/dev/null \
    || fail "clearing the station's slot (ctl rc=$?)"
ctl command "item replace entity @s hotbar.7 with pneumaticcraft:air_canister 1" >/dev/null \
    || fail "giving the air canister (ctl rc=$?)"
ctl select 8 >/dev/null || fail "selecting the air canister (ctl rc=$?)"
ctl wait 6 >/dev/null
at_station
click "$RX" 101 "$RZ" south
ctl wait 100 >/dev/null
info "$RX" 101 "$RZ" R4
[ "$R4_SLOT" = "pneumaticcraft:air_canister" ] || fail "the canister did not go into the slot: $R4_SLOT"
[ "${R4_SLOT_AIR:-0}" -gt 0 ] || fail "the air canister did not charge: $R4_SLOT_AIR"
ctl command "item replace entity @s hotbar.7 with air" >/dev/null || fail "emptying the hand (ctl rc=$?)"
ctl wait 6 >/dev/null
at_station
click "$RX" 101 "$RZ" south
ctl wait 10 >/dev/null
info "$RX" 101 "$RZ" R6
[ -z "$R6_SLOT" ] || fail "the empty-hand click did not take the canister out: $R6_SLOT"
# R5: the differential - the same station with no air charges nothing.
set_block "$RX" 101 "$((RZ + 3))" "pneumaticcraft:charging_station[facing=north]"
ctl command "item replace block $RX 101 $((RZ + 3)) container.0 with pneumaticcraft:manometer 1" >/dev/null \
    || fail "putting a manometer in the empty station (ctl rc=$?)"
ctl wait 300 >/dev/null
info "$RX" 101 "$((RZ + 3))" R5
[ "$R5_SLOT" = "pneumaticcraft:manometer" ] || fail "the manometer is not in the empty station: $R5_SLOT"
[ "$R5_SLOT_AIR" = 0 ] || fail "the empty station charged the manometer: $R5_SLOT_AIR"

echo "== S: the wrench's own air and the canister's charging modes =="
# PressurizableItem: the wrench and the basic canister are 30,000 mL over 3,000 mL too.
# A mod wrench action needs more than 0.1 bar and spends 50 mL outside creative
# (PneumaticWrenchItem), and the canister's charging mode distributes its air to the
# stacks it names every ARMOR_CHARGER_INTERVAL (20) ticks at phase 15
# (AirCanisterItem.inventoryTick).
SX=$((X0 + 13))
SZ=15
# The air of one inventory slot, from /data get (the canister's own source air).
slot_air() { # SLOT
    ctl command "data get entity @s Inventory[{Slot:${1}b}]" >/dev/null || fail "the slot data get (ctl rc=$?)"
    ctl wait 4 >/dev/null
    local line
    line=$(ctl messages 12 | jq -r '.chat[]' | grep -m1 'has the following entity data' || true)
    [ -n "$line" ] || fail "no /data get reply for slot $1"
    sed -n 's/.*pneumaticcraft:air": *\([0-9-]*\).*/\1/p' <<< "$line"
}
# The held canister's charging mode, from /data get SelectedItem.
held_mode() {
    ctl command "data get entity @s SelectedItem" >/dev/null || fail "the held data get (ctl rc=$?)"
    ctl wait 4 >/dev/null
    local line
    line=$(ctl messages 12 | jq -r '.chat[]' | grep -m1 'has the following entity data' || true)
    [ -n "$line" ] || fail "no /data get reply for the held item"
    sed -n 's/.*pneumaticcraft:charging_mode": *"\([a-z_]*\)".*/\1/p' <<< "$line"
}
# S0: the station charges the wrench in its slot too (the same factory item map).
ctl command "item replace block $RX 101 $RZ container.0 with pneumaticcraft:pneumatic_wrench 1" >/dev/null \
    || fail "putting the wrench in the station (ctl rc=$?)"
ctl wait 400 >/dev/null
info "$RX" 101 "$RZ" S0
[ "$S0_SLOT" = "pneumaticcraft:pneumatic_wrench" ] || fail "the wrench is not in the station's slot: $S0_SLOT"
[ "${S0_SLOT_AIR:-0}" -gt 300 ] || fail "the station did not charge the wrench past 0.1 bar: $S0_SLOT_AIR"
echo "  the station charged the wrench to $S0_SLOT_AIR mL"

# S1: a wrench action spends 50 mL outside creative. A standalone compressor is the target.
set_block "$SX" 101 "$SZ" "pneumaticcraft:flux_compressor[facing=north,active=false]"
assert_side "$SX" 101 "$SZ" facing north
ctl command "item replace entity @s hotbar.7 from block $RX 101 $RZ container.0" >/dev/null \
    || fail "taking the charged wrench (ctl rc=$?)"
ctl select 8 >/dev/null || fail "selecting the charged wrench (ctl rc=$?)"
ctl wait 6 >/dev/null
S_WRENCH_BEFORE=$(held_air)
[ -n "$S_WRENCH_BEFORE" ] || fail "the charged wrench carries no air component"
# Upstream spends the 50 mL only outside creative.
ctl command "gamemode survival @p" >/dev/null || fail "switching to survival for the wrench spend (ctl rc=$?)"
ctl wait 4 >/dev/null
ctl command "tp @s $SX.5 102 $((SZ + 2)).5" >/dev/null || fail "teleporting to the wrench target (ctl rc=$?)"
ctl wait 8 >/dev/null
# The click can dispatch nothing (the same hosted flake every click path in this port
# has hit: P4/P6, L3, M, O); retry only while the block still shows its old facing, so
# exactly one wrench action ever runs and the 50 mL assertion below stays exact.
S_CLICK_TRIES=0
while :; do
    click "$SX" 101 "$SZ" south
    ctl wait 6 >/dev/null
    S_FACING=$(side_state "$SX" 101 "$SZ" facing)
    [ "$S_FACING" = east ] && break
    [ "$S_FACING" = north ] || fail "the wrench left facing=$S_FACING, expected east"
    S_CLICK_TRIES=$((S_CLICK_TRIES + 1))
    [ "$S_CLICK_TRIES" -lt 4 ] || fail "the wrench click dispatched nothing in $S_CLICK_TRIES attempts (facing stays north)"
    echo "  wrench click attempt $S_CLICK_TRIES left facing=north; re-aiming" >&2
    ctl select 8 >/dev/null || fail "re-selecting the wrench (ctl rc=$?)"
    ctl command "tp @s $SX.5 102 $((SZ + 2)).5" >/dev/null || fail "re-aiming at the wrench target (ctl rc=$?)"
    ctl wait 4 >/dev/null
done
assert_side "$SX" 101 "$SZ" facing east
S_WRENCH_AFTER=$(held_air)
echo "  wrench air $S_WRENCH_BEFORE -> $S_WRENCH_AFTER"
[ "$S_WRENCH_AFTER" = "$((S_WRENCH_BEFORE - 50))" ] || fail "the wrench spent $((S_WRENCH_BEFORE - S_WRENCH_AFTER)) mL, expected 50"
ctl command "gamemode creative @p" >/dev/null || fail "switching back to creative (ctl rc=$?)"
ctl wait 4 >/dev/null

# S2: the differential - an empty wrench refuses the mod action and the block does not move.
ctl command "item replace entity @s hotbar.7 with pneumaticcraft:pneumatic_wrench 1" >/dev/null \
    || fail "giving an empty wrench (ctl rc=$?)"
ctl wait 6 >/dev/null
click "$SX" 101 "$SZ" south
ctl wait 6 >/dev/null
assert_side "$SX" 101 "$SZ" facing east
echo "  the empty wrench left facing=east"

# S3: a canister in held mode charges the held manometer from its own air: exactly one
# interval is 1,000 mL (the basic canister's maxTransfer), and the pair is conserved.
ctl command 'item replace entity @s hotbar.6 with pneumaticcraft:air_canister[minecraft:custom_data={"pneumaticcraft:air":10000,"pneumaticcraft:charging_mode":"held"}] 1' >/dev/null \
    || fail "giving the held-mode canister (ctl rc=$?)"
ctl command 'item replace entity @s hotbar.7 with pneumaticcraft:manometer[minecraft:custom_data={"pneumaticcraft:air":0}] 1' >/dev/null \
    || fail "giving the empty manometer (ctl rc=$?)"
ctl select 8 >/dev/null || fail "selecting the manometer (ctl rc=$?)"
ctl wait 4 >/dev/null
S_CAN_BEFORE=$(slot_air 6)
S_MANO_BEFORE=$(held_air)
# A 20-tick window holds one or two t % 20 == 15 hits (one per interval), and a hit can
# land between the two reads of a pair: the exact count is unit-tested, the game proves
# the direction, the 1,000 mL quantum and that every mL came from the canister.
ctl wait 20 >/dev/null
S_MANO_AFTER=$(held_air)
S_CAN_AFTER=$(slot_air 6)
S_GAIN=$((S_MANO_AFTER - S_MANO_BEFORE))
S_LOSS=$((S_CAN_BEFORE - S_CAN_AFTER))
echo "  canister $S_CAN_BEFORE -> $S_CAN_AFTER, manometer $S_MANO_BEFORE -> $S_MANO_AFTER (gain $S_GAIN, loss $S_LOSS)"
[ "$S_GAIN" -gt 0 ] || fail "the held manometer gained nothing: $S_MANO_BEFORE -> $S_MANO_AFTER"
[ $((S_GAIN % 1000)) -eq 0 ] || fail "the held manometer gained $S_GAIN mL, not whole 1,000 mL transfers"
[ "$S_LOSS" -eq "$S_GAIN" ] || [ "$S_LOSS" -eq "$((S_GAIN + 1000))" ] \
    || fail "the canister lost $S_LOSS mL for a $S_GAIN mL gain (expected the same, or one boundary transfer more)"

# S4: a right-click in air cycles the canister's mode, and the mode reads back.
ctl command 'item replace entity @s hotbar.7 with pneumaticcraft:air_canister[minecraft:custom_data={"pneumaticcraft:air":3000}] 1' >/dev/null \
    || fail "giving the mode-cycling canister (ctl rc=$?)"
ctl select 8 >/dev/null || fail "selecting the mode-cycling canister (ctl rc=$?)"
ctl wait 4 >/dev/null
S_MODE=
for attempt in 1 2 3; do
    ctl look-at "$SX.5" 130 "$SZ.5" >/dev/null || fail "aiming at the sky (ctl rc=$?)"
    ctl wait 2 >/dev/null
    ctl use-item >/dev/null || fail "the air click (ctl rc=$?)"
    ctl wait 6 >/dev/null
    S_MODE=$(held_mode)
    [ "$S_MODE" = armor ] && break
    echo "  air click attempt $attempt left mode='$S_MODE'; retrying" >&2
done
[ "$S_MODE" = armor ] || fail "the air click did not cycle the mode to armor: '$S_MODE'"
echo "  the air click cycled the canister's mode to armor"

echo "== T: the charging station's speed upgrade slot =="
# AbstractPneumaticCraftBlockEntity: actualSpeedMult = speed_upgrade_speed_multiplier ^
# min(10, speed upgrades), 1.5 by default, and ChargingStationBlockEntity multiplies its
# 10 mL charge rate by it. Two adjacent stations (facing each other, so neither vents and
# both stay at the same pressure) charge one manometer each: the only difference is the
# speed upgrade in one of them.
TX=$((X0 + 12))
TZ=-10
set_block "$TX" 101 "$TZ" "pneumaticcraft:charging_station[facing=east]"
set_block "$((TX + 1))" 101 "$TZ" "pneumaticcraft:charging_station[facing=west]"
say "pneumaticcraft air $TX 101 $TZ 19000"
say "pneumaticcraft air $((TX + 1)) 101 $TZ 19000"
ctl wait 10 >/dev/null
ctl command "item replace block $TX 101 $TZ container.0 with pneumaticcraft:manometer 1" >/dev/null \
    || fail "putting the control manometer in (ctl rc=$?)"
ctl command "item replace block $((TX + 1)) 101 $TZ container.0 with pneumaticcraft:manometer 1" >/dev/null \
    || fail "putting the upgraded manometer in (ctl rc=$?)"
ctl wait 20 >/dev/null
info "$TX" 101 "$TZ" T0A
info "$((TX + 1))" 101 "$TZ" T0B
[ "$T0A_SPEED" = 0 ] && [ "$T0B_SPEED" = 0 ] || fail "a fresh station has speed upgrades: $T0A_SPEED/$T0B_SPEED"
# T1: the speed upgrade goes in by click (the slot's door, as the charge slot's).
at_station_t() { # X Z
    ctl command "tp @s $1.5 102 $(($2 + 2)).5" >/dev/null || fail "teleporting to the station (ctl rc=$?)"
    ctl wait 10 >/dev/null
}
ctl command "item replace entity @s hotbar.7 with pneumaticcraft:speed_upgrade 1" >/dev/null \
    || fail "giving the speed upgrade (ctl rc=$?)"
ctl select 8 >/dev/null || fail "selecting the speed upgrade (ctl rc=$?)"
ctl wait 6 >/dev/null
T1_SPEED=
for attempt in 1 2 3 4; do
    at_station_t "$((TX + 1))" "$TZ"
    click "$((TX + 1))" 101 "$TZ" south
    ctl wait 6 >/dev/null
    info "$((TX + 1))" 101 "$TZ" T1
    [ "$T1_SPEED" = 1 ] && break
    echo "  upgrade click attempt $attempt left speed='$T1_SPEED'; retrying" >&2
done
[ "$T1_SPEED" = 1 ] || fail "the speed upgrade did not enter the station's upgrade slot: speed=$T1_SPEED"
info "$TX" 101 "$TZ" T1A
[ "$T1A_SPEED" = 0 ] || fail "the speed upgrade reached the control station: speed=$T1A_SPEED"
# T2: the same start for both, one fixed window: the upgraded station charges strictly more.
ctl command "item replace block $TX 101 $TZ container.0 with pneumaticcraft:manometer 1" >/dev/null \
    || fail "resetting the control manometer (ctl rc=$?)"
ctl command "item replace block $((TX + 1)) 101 $TZ container.0 with pneumaticcraft:manometer 1" >/dev/null \
    || fail "resetting the upgraded manometer (ctl rc=$?)"
say "pneumaticcraft air $TX 101 $TZ 19000"
say "pneumaticcraft air $((TX + 1)) 101 $TZ 19000"
ctl wait 100 >/dev/null
info "$TX" 101 "$TZ" T2A
info "$((TX + 1))" 101 "$TZ" T2B
T2_CONTROL=$T2A_SLOT_AIR
T2_UPGRADED=$T2B_SLOT_AIR
echo "  after the fixed window: control=$T2_CONTROL mL, speed upgrade=$T2_UPGRADED mL"
[ "$T2_UPGRADED" -gt "$T2_CONTROL" ] \
    || fail "the speed upgrade did not charge faster: $T2_UPGRADED vs $T2_CONTROL mL"
[ "$T2_CONTROL" -lt 2000 ] || fail "the control station reached 2,000 mL in the window: $T2_CONTROL"
[ "$T2_UPGRADED" -ge 2000 ] || fail "the upgraded station did not reach 2,000 mL in the window: $T2_UPGRADED"
# T3: an empty-hand click takes the speed upgrade back out (the charge slot is cleared
# first so the click reaches the upgrade slot).
ctl command "item replace block $((TX + 1)) 101 $TZ container.0 with air" >/dev/null \
    || fail "clearing the charge slot (ctl rc=$?)"
ctl command "item replace entity @s hotbar.7 with air" >/dev/null || fail "emptying the hand (ctl rc=$?)"
ctl wait 6 >/dev/null
T3_SPEED=
for attempt in 1 2 3 4; do
    at_station_t "$((TX + 1))" "$TZ"
    click "$((TX + 1))" 101 "$TZ" south
    ctl wait 6 >/dev/null
    info "$((TX + 1))" 101 "$TZ" T3
    [ "$T3_SPEED" = 0 ] && break
    echo "  upgrade extract attempt $attempt left speed='$T3_SPEED'; retrying" >&2
done
[ "$T3_SPEED" = 0 ] || fail "the empty-hand click did not take the speed upgrade out: speed=$T3_SPEED"
[ "$(count_item pneumaticcraft:speed_upgrade)" -ge 1 ] || fail "the extracted speed upgrade is not in the inventory"

# The air of one inventory slot, from /data get (the canister's and the pad's source
# air). A sentinel chat line marks where this read's reply starts, so a late reply can
# never leave the previous read's line as the newest match (measured: run 50446282925
# printed U0's 440 for U1's fresh, empty manometer, whose reply has no air field).
inv_air() { # SLOT
    local token="air-read-$1-$RANDOM" win line air
    ctl command "say $token" >/dev/null || fail "the air-read sentinel (ctl rc=$?)"
    ctl command "data get entity @s Inventory[{Slot:${1}b}]" >/dev/null || fail "the slot data get (ctl rc=$?)"
    ctl wait 8 >/dev/null
    # The game log carries both the sentinel and the reply (a command's chat line);
    # `ctl messages` did not carry the /say line (run 50450594039).
    win=$(ctl logs --lines 80 | grep -F '[CHAT]')
    grep -qF "$token" <<< "$win" || fail "the air-read sentinel left the log window"
    line=$(sed -n "/$token/,\$p" <<< "$win" | tail -n +2 | grep "Slot: ${1}b" | tail -1 || true)
    [ -n "$line" ] || fail "no /data get reply for slot $1 after the sentinel"
    air=$(sed -n 's/.*pneumaticcraft:air": *\([0-9-]*\).*/\1/p' <<< "$line")
    printf '%s' "${air:-0}"
}

echo "== U: the dispenser upgrade's charge pad =="
# ChargingStationBlockEntity.findChargeable: with a dispenser upgrade in an upgrade
# slot the station also charges every air item on the block above it - a player's
# single inventory stacks and dropped item entities - through the same charge loop,
# and its CHARGE_PAD block state shows the pad. Two adjacent stations facing each
# other so neither vents; only one of them gets the upgrade.
UX=$((X0 + 10))
UZ=6
set_block "$UX" 101 "$UZ" "pneumaticcraft:charging_station[facing=east]"
set_block "$((UX + 1))" 101 "$UZ" "pneumaticcraft:charging_station[facing=west]"
say "pneumaticcraft air $UX 101 $UZ 19000"
say "pneumaticcraft air $((UX + 1)) 101 $UZ 19000"
ctl wait 10 >/dev/null
# U0: the dispenser upgrade goes into the pad station's first upgrade slot (a command,
# as T's charge slot: T already proves the click path into an upgrade slot, and an
# inventory count read right after a click is stale - the retry's empty-hand click then
# extracts it back, measured in run 50436429753). The pad's charge below only happens
# with it in a slot, so that is the assertion. The charge_pad block state is echoed
# (a declared state property, read back when ctl shows it).
ctl command "item replace block $UX 101 $UZ container.1 with pneumaticcraft:dispenser_upgrade 1" >/dev/null \
    || fail "putting the dispenser upgrade in the pad station (ctl rc=$?)"
ctl wait 10 >/dev/null
U_PAD=$(side_state "$UX" 101 "$UZ" charge_pad)
U_PAD_CONTROL=$(side_state "$((UX + 1))" 101 "$UZ" charge_pad)
echo "  charge_pad state: pad station '${U_PAD:-not shown by ctl}', control '${U_PAD_CONTROL:-not shown by ctl}'"
# Only asserted when ctl shows the property at all (it is a declared state property;
# if the readout cannot see it, no claim is made either way).
[ -z "$U_PAD" ] || [ "$U_PAD" = true ] || fail "the pad station's charge_pad state is $U_PAD, expected true"
[ -z "$U_PAD_CONTROL" ] || [ "$U_PAD_CONTROL" = false ] || fail "the control station's charge_pad state is $U_PAD_CONTROL, expected false"
# The player's manometer in a known hotbar slot, drained: charged only by the pad. The
# held-mode canister S left in hotbar 6 is removed first, so it cannot hand the manometer
# air of its own (that would charge it even with the pad broken).
ctl command "item replace entity @s hotbar.6 with air" >/dev/null \
    || fail "clearing the leftover canister (ctl rc=$?)"
ctl command "item replace entity @s hotbar.7 with pneumaticcraft:manometer 1" >/dev/null \
    || fail "giving a drained manometer (ctl rc=$?)"
ctl wait 4 >/dev/null
# Stand ON the pad station: the block above it is the pad's box, which a player's box meets.
ctl command "tp @s $UX.5 102 $UZ.5" >/dev/null || fail "teleporting onto the pad (ctl rc=$?)"
ctl wait 40 >/dev/null
U0_AIR=$(inv_air 7)
echo "  standing on the dispenser station: manometer air '${U0_AIR:-none}'"
[ "${U0_AIR:-0}" -gt 0 ] || fail "the dispenser station did not charge the manometer on its pad: '${U0_AIR:-none}'"
# U1: the differential - standing on the same station without the upgrade changes nothing.
# The teleport comes first: giving the manometer while the player still stands on the pad
# station charges it for the ticks before the move lands (measured: 20 mL in run 50443310193).
ctl command "tp @s $((UX + 1)).5 102 $UZ.5" >/dev/null || fail "teleporting onto the control station (ctl rc=$?)"
ctl wait 10 >/dev/null
ctl command "item replace entity @s hotbar.7 with pneumaticcraft:manometer 1" >/dev/null \
    || fail "resetting the manometer (ctl rc=$?)"
ctl wait 40 >/dev/null
U1_AIR=$(inv_air 7)
echo "  standing on the control station: manometer air '${U1_AIR:-none}'"
[ "${U1_AIR:-0}" -eq 0 ] || fail "the station without the dispenser upgrade charged the manometer: $U1_AIR"
# U2: a dropped manometer on the pad is charged too (its stack read through /data get),
# with the player moved away so it cannot be picked up.
ctl command "tp @s $UX.5 104 $((UZ + 5)).5" >/dev/null || fail "moving off the pad (ctl rc=$?)"
ctl wait 4 >/dev/null
ctl command "summon item $UX.5 102.5 $UZ.5 {Tags:[\"pnc_pad_test\"],Item:{id:\"pneumaticcraft:manometer\",count:1}}" >/dev/null \
    || fail "summoning a manometer item on the pad (ctl rc=$?)"
ctl wait 40 >/dev/null
ctl command "data get entity @e[type=item,tag=pnc_pad_test,limit=1] Item" >/dev/null \
    || fail "the item data get (ctl rc=$?)"
ctl wait 4 >/dev/null
U2_LINE=$(ctl messages 12 | jq -r '.chat[]' | grep 'has the following entity data' | tail -1 || true)
[ -n "$U2_LINE" ] || fail "no /data get reply for the dropped manometer"
U2_AIR=$(sed -n 's/.*pneumaticcraft:air": *\([0-9-]*\).*/\1/p' <<< "$U2_LINE")
echo "  dropped manometer air: '${U2_AIR:-none}'"
[ "${U2_AIR:-0}" -gt 0 ] || fail "the dropped manometer on the pad was not charged: '${U2_AIR:-none}'"

echo "== V: a heat pipe and a heat sink cool a running dynamo =="
# Two identical dynamos, both fed 20 bar of air: the first alone, the second with a
# heat pipe on one side and a heat sink facing the pipe on the other. After the same
# fixed window the networked dynamo must sit strictly cooler and strictly more
# efficient - the heat the pipe carries off and the sink vents to the air.
VZ=16
V_ALONE=$((X0 - 6))
V_COOLED=$((X0 - 4))
V_PIPE=$((X0 - 3))
V_SINK=$((X0 - 2))
set_block "$V_ALONE" 101 $VZ "pneumaticcraft:pneumatic_dynamo[facing=north,active=false]"
set_block "$V_COOLED" 101 $VZ "pneumaticcraft:pneumatic_dynamo[facing=north,active=false]"
set_block "$V_PIPE" 101 $VZ "pneumaticcraft:heat_pipe[down=false,up=false,north=false,south=false,west=false,east=false]"
set_block "$V_SINK" 101 $VZ "pneumaticcraft:heat_sink[facing=west]"
[ "$(block_name "$V_ALONE" 101 $VZ)" = "pneumaticcraft:pneumatic_dynamo" ] || fail "the alone dynamo did not place"
[ "$(block_name "$V_COOLED" 101 $VZ)" = "pneumaticcraft:pneumatic_dynamo" ] || fail "the networked dynamo did not place"
[ "$(block_name "$V_PIPE" 101 $VZ)" = "pneumaticcraft:heat_pipe" ] || fail "the heat pipe did not place"
[ "$(block_name "$V_SINK" 101 $VZ)" = "pneumaticcraft:heat_sink" ] || fail "the heat sink did not place"
for item in heat_pipe heat_sink; do
    ctl command "item replace entity @s hotbar.0 with pneumaticcraft:$item 1" >/dev/null \
        || fail "giving the $item item (ctl rc=$?)"
    ctl wait 3 >/dev/null
    ctl inventory | jq -e --arg id "pneumaticcraft:$item" \
        '[.hotbar[], .main[] | select(.item == $id)] | length == 1' >/dev/null \
        || fail "the $item item is not in the game"
done
say "pneumaticcraft air $V_ALONE 101 $VZ 200000"
say "pneumaticcraft air $V_COOLED 101 $VZ 200000"
ctl wait 300 >/dev/null
info "$V_ALONE" 101 $VZ V0
info "$V_COOLED" 101 $VZ V1
info "$V_PIPE" 101 $VZ V2
info "$V_SINK" 101 $VZ V3
echo "  dynamo alone: temp ${V0_TEMP} K eff ${V0_EFF}; with a pipe and a sink: temp ${V1_TEMP} K eff ${V1_EFF}; pipe links ${V2_LINKS:-none} at ${V2_TEMP} K, sink links ${V3_LINKS:-none} at ${V3_TEMP} K"
if [ "$SELFTEST" = 1 ]; then
    # The hosted inverted leg accepts only a failure carrying its marker.
    awk -v a="$V0_TEMP" -v b="$V1_TEMP" 'BEGIN { exit !(b + 0 < a + 0) }' \
        && fail "selftest: the heat network cooled the dynamo ($V1_TEMP < $V0_TEMP) (selftest, must fail)"
else
    awk -v a="$V0_TEMP" -v b="$V1_TEMP" 'BEGIN { exit !(b + 0 < a + 0) }' \
        || fail "the dynamo with a heat pipe and sink is at $V1_TEMP K, not strictly below the one alone at $V0_TEMP K"
    [ "$V1_EFF" -gt "$V0_EFF" ] || fail "the networked dynamo's efficiency is $V1_EFF, not strictly above the alone dynamo's $V0_EFF"
fi
[ "$V2_LINKS" -ge 2 ] || fail "the heat pipe shows ${V2_LINKS:-none} connections, expected the dynamo and the sink"
[ "$V3_LINKS" -ge 1 ] || fail "the heat sink shows ${V3_LINKS:-none} connections, expected the pipe it faces"
awk -v t="$V2_TEMP" 'BEGIN { exit !(t + 0 > 300.0) }' \
    || fail "the heat pipe stayed at $V2_TEMP K, so no heat reached it"
awk -v t="$V3_TEMP" 'BEGIN { exit !(t + 0 > 300.0) }' \
    || fail "the heat sink stayed at $V3_TEMP K, so no heat reached it"
assert_side "$V_PIPE" 101 $VZ west true
assert_side "$V_PIPE" 101 $VZ east true
assert_side "$V_PIPE" 101 $VZ north false
assert_side "$V_PIPE" 101 $VZ up false
assert_side "$V_SINK" 101 $VZ facing west

echo "PASS: the FE/air pair still runs; two tubes carry air to a dynamo that turns it back into FE; the six connection booleans follow the network; a closed ring splits 4,000 mL into four and loses none; a dead-end tube vents; the three tiers read 1,000 mL at 5 bar, 1,000 mL at 10 bar and 4,000 mL at 20 bar; the three tube items are in the game; the pneumatic wrench closes a tube side (links 2->1, the next tube auto-closes to links=1, and the closed tube does not vent); the wrench rotates a machine around the clicked face's axis and sneak-dismantles a machine (dropping its saved data) and a tube (survival only); and an overpressured tube (8 bar) and machine (26 bar) explode while a control tube (4 bar) and machine (19 bar) below danger survive; a safety-valve module keeps a 9 bar tube from exploding (venting it to its threshold band) and an advanced one at its 19.9 bar threshold, while the same fill without the module explodes; a pressure-gauge module emits redstone from its side, the wire tracking the tube's pressure (more at 4 bar than at 2 bar, none at 0), while the same tube without the module emits nothing; and a regulator module holds a downstream tube at its 4.9 bar threshold (0 with redstone 15) while the source keeps filling, the same line without it passing the threshold, and a module suppresses a connected dead end's vent; and a flow-detector module lights the wire beside its tube while air moves through its side, the wire falling back to 0 once the machine's FE is removed, while a tube junction keeps its crossing channels apart (the north fill never reaches the east channel, and the reverse), while a plain tube at the same spot mixes them, and the wrench rotates the junction's axis; and a manometer reads a tube's pressure (2.0 bar, then 0.5 after emptying) over the tube's name and a dynamo's 0.3 bar, prints only the name of a plain stone block, and an empty hand prints nothing; and the charging station fills the manometer in its slot to its 30,000 mL max, which then reads pressure again and spends 30 mL, a drained one prints out-of-air, the air canister charges too, and a station with no air charges nothing; and the station charges the wrench, which spends 50 mL on one wrench action in survival while an empty wrench leaves the block alone, a held-mode canister hands the held manometer 1,000 mL of its own air, and a right-click in air cycles its mode; and a speed upgrade in the charging station's upgrade slot makes it charge strictly faster than the same station without one (reaching 2,000 mL where the control does not), and an empty-hand click takes it back out; and a dispenser upgrade makes the charging station's pad charge a player's manometer standing on it and a dropped one, while the same station without the upgrade charges neither"
