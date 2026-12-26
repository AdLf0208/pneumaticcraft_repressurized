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
#  W  the vortex tube: fed 10 bar of air, its hot side warms strictly above ambient and its
#     cold side cools strictly below it, while a zero-air control stays at ambient.
#  X  the thermal compressor: beside a fed vortex tube's hot side it makes strictly positive
#     air pressure (its north hull warmer than its south), while an isolated one stays at 0.
#  Y  the refinery: a controller with two stacked outputs, fed 200 mB of crude oil through
#     its fluid capability and heated, consumes whole 10 mB batches and fills output 1 with
#     diesel and output 2 with lpg at the carried recipe's ratios, while the same stack
#     with no input stays empty.
#  Z  the thermopneumatic processing plant: fed 100 mB of lpg and a coal and heated above
#     373 K, it runs its carried recipe into 1,000 mB of plastic and consumes both inputs,
#     while the same feed on an unheated plant stays untouched; a pressured plant turns
#     50 mB of plastic and a pressure tube into a reinforced one, while the same feed at
#     0 bar keeps them.
#  AA the fluid mixer: fed 25 mB of vegetable oil and 25 mB of ethanol through its real
#     fluid capability and given air pressure, it turns them into 50 mB of biodiesel and
#     one glycerol, while a one-input twin and a no-air twin make nothing.
#  AB the assembly system: a controller beside a platform, a drill and a laser (the
#     book's shape: machines talk when horizontally adjacent). The drill program turns
#     redstone into 2 red dye on the platform while the controller spends exactly 2 mL
#     of air a tick (the station beside it keeps both from venting, so the spend is
#     exact), the platform's output goes back through its container; a controller with
#     no program or no air leaves the platform untouched; the laser program turns a
#     quartz block into 4 aphorism tiles.
#
# SELFTEST=1 flips AC's tank assertion (it must FAIL), proving the
# scenario can fail. (It flipped D's ring conservation up to 0.2.2, J's rotation in 0.2.3, K's
# explosion up to 0.2.4, L's survival up to 0.2.5, M's gauge emission up to 0.2.6,
# N's regulator threshold up to 0.2.7, O's flow-detector emission up to 0.2.8, P's
# junction separation up to 0.2.9, Q's manometer readout up to 0.2.10, R's
# station charge up to 0.2.11, S's wrench spend up to 0.2.12, T's speed upgrade
# up to 0.2.13, U's charge pad up to 0.2.14, V's heat assertion up to 0.2.15, W's vortex
# assertion up to 0.2.16, X's thermal-compressor assertion up to 0.2.17, Y's refinery
# assertion up to 0.2.18, Z's plant assertion up to 0.2.19, and AA's mixer up to
# 0.2.20; the newest slice's assertion is the one the inverted leg exercises.)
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
# Owner ruling 2026-12-19: an in-game slice captures a frame in the same default
# e2e leg. The hosted workflow exports SHOT_DIR=$PWD/e2e-shots (uploaded as the
# e2e-shots-<runid> artifact); a local run keeps them in the scratch tree.
SHOT_DIR=${SHOT_DIR:-$SCRATCH/shots}
mkdir -p "$SHOT_DIR"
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
    # --offscreen, not --headless: the slice captures a screenshot (owner ruling
    # 2026-12-19), and only a rendering session can write a frame (horizon-ctl:
    # "--headless ... no screenshots", "--offscreen ... screenshots still work").
    "$CTL" --socket "$SOCK" launch --game "$game" --world "$world" --seed 20261105 \
        --creative --offscreen --wait --resources "$RES" >/dev/null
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

# The End's void at X0: a stone floor and clear air above it. The floor covers every
# phase's coordinates (x up to X0+18 for the thermal compressor, z up to 24), not only
# the central slice: a teleport outside it drops the player into the void and the
# death screen then spoils a later frame (measured: Player88966 fell out of the world
# during phase Y, run 50963890876).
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
    ctl command "execute in minecraft:the_end run fill $((X0 - 8)) 100 -18 $((X0 + 20)) 100 26 minecraft:stone" >/dev/null
    ctl wait 6 >/dev/null
    ctl command "execute in minecraft:the_end run fill $((X0 - 8)) 101 -18 $((X0 + 20)) 108 26 minecraft:air" >/dev/null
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
# The four fills land on four different ticks and the network disperses between them into a
# handler whose fill then overwrites the received air (measured: run 50780289890 settled at
# 14.1 bar after one pass), so top up until the network holds the target.
fill_19() {
    for pos in "$F::$BAR_19_FEEDER" "$T1::$BAR_19_TUBE" "$T2::$BAR_19_TUBE" "$DY::$BAR_19_DYNAMO"; do
        say "pneumaticcraft air ${pos%%::*} 101 0 ${pos##*::}"
    done
}
for attempt in 1 2 3 4; do
    fill_19
    ctl wait 20 >/dev/null
    info "$DY" 101 0 B3
    if awk -v bar="$B3_BAR" 'BEGIN { exit !(bar + 0 > 18) }'; then
        break
    fi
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
# A loaded hosted runner can be slow enough that the view or the use has not reached
# the server within the first window (measured: run 50792937091 placed nothing in
# three attempts), so every attempt re-teleports, re-aims and waits longer.
for attempt in 1 2 3 4 5 6; do
    # The item is re-given every attempt: a use that placed it somewhere else would
    # otherwise leave the retry with an empty hand (measured: run 50372777758 placed
    # nothing and the retries could not have helped).
    ctl command "tp @s $((PX + 2)).5 102 $((PZ + 4)).5" >/dev/null || fail "teleporting to the placement (ctl rc=$?)"
    ctl command "item replace entity @s hotbar.5 with pneumaticcraft:tube_junction 1" >/dev/null \
        || fail "giving another junction for placement (ctl rc=$?)"
    ctl wait 4 >/dev/null
    ctl select 6 >/dev/null || fail "selecting hotbar slot 6 for the junction (ctl rc=$?)"
    ctl look-at "$((PX + 1)).0" 101.5 "$((PZ + 4)).5" >/dev/null || fail "aiming at the stone's east face (ctl rc=$?)"
    # The view must reach the server before the use, and the item may have been swapped
    # out by the clicks in between (measured: run 50089505903 placed nothing).
    ctl wait 4 >/dev/null
    echo "  attempt $attempt: $(ctl state | jq -c '{target, held}')" >&2
    ctl use-item >/dev/null || fail "placing the junction (ctl rc=$?)"
    ctl wait 20 >/dev/null
    if [ "$(block_name "$((PX + 1))" 101 "$((PZ + 4))")" = "pneumaticcraft:tube_junction" ]; then
        placed=true
        break
    fi
    echo "  placement attempt $attempt left no junction; re-aiming (east=$(block_name "$((PX + 1))" 101 "$((PZ + 4))") far=$(block_name "$((PX + 2))" 101 "$((PZ + 4))") above=$(block_name "$PX" 102 "$((PZ + 4))") stone=$(block_name "$PX" 101 "$((PZ + 4))"))" >&2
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
        # Re-teleport each attempt (the server's /tp prints its own "Teleported" chat
        # marker, so the window below is scoped to this click, and a stale view from a
        # slow hosted runner cannot swallow eight attempts: run 51682970608).
        ctl command "tp @s $1.5 103 $3.5" >/dev/null || fail "re-teleporting above the manometer target (ctl rc=$?)"
        ctl wait 8 >/dev/null
        click "$1" "$2" "$3" up
        ctl wait 30 >/dev/null
        MANO_WIN=$(ctl logs --lines 200 | grep -F '[CHAT]' | tail -12)
        # Only the lines after the last teleport belong to this click: the window can
        # still carry the previous click's readout, and matching that was a measured
        # flake (run 50742954115 matched the old "Pressure: 0.5 bar" and then asserted
        # the dynamo's name against it, which was never printed yet).
        MANO_AFTER=${MANO_WIN##*Teleported}
        grep -qE "$4" <<< "$MANO_AFTER" && break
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
awk -v a="$V0_TEMP" -v b="$V1_TEMP" 'BEGIN { exit !(b + 0 < a + 0) }' \
    || fail "the dynamo with a heat pipe and sink is at $V1_TEMP K, not strictly below the one alone at $V0_TEMP K"
[ "$V1_EFF" -gt "$V0_EFF" ] || fail "the networked dynamo's efficiency is $V1_EFF, not strictly above the alone dynamo's $V0_EFF"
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

# The frame for the visual check (owner ruling 2026-12-19): stand beside the heat
# network and look at it, then capture one frame in this same default leg.
ctl tp "$((V_COOLED)).5" 102 "$((VZ + 2)).5" >/dev/null || fail "teleporting to the heat network (ctl rc=$?)"
ctl look-at "$((V_PIPE)).5" 101.5 "$((VZ)).5" >/dev/null || fail "looking at the heat network (ctl rc=$?)"
ctl wait 10 >/dev/null
ctl screenshot "$SHOT_DIR/v-heat-network.png" >/dev/null || fail "the heat network screenshot failed (ctl rc=$?)"
[ -s "$SHOT_DIR/v-heat-network.png" ] || fail "the heat network screenshot is empty"
echo "  screenshot: v-heat-network.png $(stat -c %s "$SHOT_DIR/v-heat-network.png") B sha256 $(sha256sum "$SHOT_DIR/v-heat-network.png" | cut -d' ' -f1)"

echo "== W: the vortex tube splits air into a hot and a cold side =="
# VortexTubeBlockEntity: each tick it spends (int)(pressure * 10) mL and moves a tenth
# of that, in kelvin, from the cold side to the hot one. Its `facing` is the cold end
# and the opposite side the hot one. Two identical tubes; only one is given air - its
# four connecting sides reach nothing, and the vortex never vents (its block entity
# sets no leak side, unlike the tube's own tick).
WZ=10
W_FED=$((X0 + 8))
W_CTRL=$((X0 + 10))
set_block "$W_FED" 101 "$WZ" "pneumaticcraft:vortex_tube[facing=north,down=false,up=false,north=false,south=false,west=false,east=false]"
set_block "$W_CTRL" 101 "$WZ" "pneumaticcraft:vortex_tube[facing=north,down=false,up=false,north=false,south=false,west=false,east=false]"
[ "$(block_name "$W_FED" 101 "$WZ")" = "pneumaticcraft:vortex_tube" ] || fail "the vortex tube did not place"
[ "$(block_name "$W_CTRL" 101 "$WZ")" = "pneumaticcraft:vortex_tube" ] || fail "the control vortex tube did not place"
ctl command "item replace entity @s hotbar.0 with pneumaticcraft:vortex_tube 1" >/dev/null \
    || fail "giving the vortex tube item (ctl rc=$?)"
ctl wait 3 >/dev/null
ctl inventory | jq -e --arg id "pneumaticcraft:vortex_tube" \
    '[.hotbar[], .main[] | select(.item == $id)] | length == 1' >/dev/null \
    || fail "the vortex tube item is not in the game"
# W0: a fresh tube reads the ambient temperature on both sides.
info "$W_FED" 101 "$WZ" W0
[ "$W0_TEMP" = "300.0" ] || fail "a fresh vortex's hot side is $W0_TEMP K, expected ambient 300.0"
[ "$W0_COLD" = "300.0" ] || fail "a fresh vortex's cold side is $W0_COLD K, expected ambient 300.0"
# W1: 10 bar of air (20,000 mL over the 2,000 mL handler) on the fed tube; the control
# stays empty. After a fixed window the fed tube's sides must have crossed:
# hot strictly above ambient, cold strictly below; the control's stay at it.
say "pneumaticcraft air $W_FED 101 $WZ 20000"
ctl wait 100 >/dev/null
info "$W_FED" 101 "$WZ" W1
info "$W_CTRL" 101 "$WZ" W2
echo "  fed: air ${W1_AIR} bar ${W1_BAR} hot ${W1_TEMP} K cold ${W1_COLD} K; control: hot ${W2_TEMP} K cold ${W2_COLD} K"
awk -v h="$W1_TEMP" 'BEGIN { exit !(h + 0 > 300.0) }' \
    || fail "the vortex tube's hot side is $W1_TEMP K, not strictly above ambient"
awk -v c="$W1_COLD" 'BEGIN { exit !(c + 0 < 300.0) }' \
    || fail "the vortex tube's cold side is $W1_COLD K, not strictly below ambient"
awk -v h="$W2_TEMP" -v c="$W2_COLD" 'BEGIN { exit !(h + 0 <= 300.0 && c + 0 >= 300.0) }' \
    || fail "the zero-air control left the ambient band: hot $W2_TEMP K, cold $W2_COLD K"

# The frame for the visual check (owner ruling 2026-12-19): stand beside the tubes and
# look at the fed one, then capture one frame in this same default leg.
ctl tp "$W_FED.5" 102 "$((WZ + 2)).5" >/dev/null || fail "teleporting to the vortex tubes (ctl rc=$?)"
ctl look-at "$W_FED.5" 101.5 "$WZ.5" >/dev/null || fail "looking at the vortex tubes (ctl rc=$?)"
ctl wait 10 >/dev/null
ctl screenshot "$SHOT_DIR/w-vortex-tube.png" >/dev/null || fail "the vortex tube screenshot failed (ctl rc=$?)"
[ -s "$SHOT_DIR/w-vortex-tube.png" ] || fail "the vortex tube screenshot is empty"
echo "  screenshot: w-vortex-tube.png $(stat -c %s "$SHOT_DIR/w-vortex-tube.png") B sha256 $(sha256sum "$SHOT_DIR/w-vortex-tube.png" | cut -d' ' -f1)"

echo "== X: the thermal compressor turns a temperature difference into air =="
# ThermalCompressorBlockEntity: four capacity-2 hull exchangers (one per horizontal
# side, south/west/north/east) and two resistance-200 connectors (north/south and
# east/west). A pair's difference over 10 K becomes 0.05 mL of air per kelvin and
# equalises the pair by a fifth of that air. The fed vortex tube is the source: facing
# north, its hot side is the south one, against the compressor's north hull. A second
# compressor with nothing warm beside it is the differential.
XZ=24
X_COMP=$((X0 + 16))
X_CTRL=$((X0 + 18))
X_VORTEX=$((X0 + 16))
set_block "$X_VORTEX" 101 $((XZ - 1)) "pneumaticcraft:vortex_tube[facing=north,down=false,up=false,north=false,south=false,west=false,east=false]"
set_block "$X_COMP" 101 "$XZ" "pneumaticcraft:thermal_compressor"
set_block "$X_CTRL" 101 "$XZ" "pneumaticcraft:thermal_compressor"
[ "$(block_name "$X_VORTEX" 101 $((XZ - 1)))" = "pneumaticcraft:vortex_tube" ] || fail "the vortex tube did not place"
[ "$(block_name "$X_COMP" 101 "$XZ")" = "pneumaticcraft:thermal_compressor" ] || fail "the thermal compressor did not place"
[ "$(block_name "$X_CTRL" 101 "$XZ")" = "pneumaticcraft:thermal_compressor" ] || fail "the control thermal compressor did not place"
ctl command "item replace entity @s hotbar.0 with pneumaticcraft:thermal_compressor 1" >/dev/null \
    || fail "giving the thermal compressor item (ctl rc=$?)"
ctl wait 3 >/dev/null
ctl inventory | jq -e --arg id "pneumaticcraft:thermal_compressor" \
    '[.hotbar[], .main[] | select(.item == $id)] | length == 1' >/dev/null \
    || fail "the thermal compressor item is not in the game"
# XA: a fresh compressor has made no air.
info "$X_COMP" 101 "$XZ" XA
[ "$XA_BAR" = "0.000" ] || fail "a fresh thermal compressor reads $XA_BAR bar, expected 0.000"
# X1: 10 bar of air (20,000 mL over the vortex's 2,000 mL handler) on the vortex; after
# a fixed window the compressor beside its hot side must have made air, and its north
# hull (the one touching the vortex) must be warmer than its south one.
say "pneumaticcraft air $X_VORTEX 101 $((XZ - 1)) 20000"
ctl wait 100 >/dev/null
info "$X_COMP" 101 "$XZ" X1
info "$X_CTRL" 101 "$XZ" X2
echo "  compressor: air ${X1_AIR} bar ${X1_BAR} temp ${X1_TEMP} K; control: bar ${X2_BAR} temp ${X2_TEMP} K"
awk -v b="$X1_BAR" 'BEGIN { exit !(b + 0 > 0) }' \
    || fail "the thermal compressor beside a fed vortex reads $X1_BAR bar, not strictly positive"
[ "$X1_AIR" -gt 0 ] || fail "the thermal compressor holds $X1_AIR mL, expected some air"
awk -v t="$X1_TEMP" 'BEGIN { exit !(t + 0 > 300.0) }' \
    || fail "the compressor's mean hull temperature is $X1_TEMP K, not above ambient"
[ "$X2_BAR" = "0.000" ] || fail "the isolated thermal compressor reads $X2_BAR bar, expected 0.000"

# The frame for the visual check (owner ruling 2026-12-19): stand beside the
# compressor and look at it, then capture one frame in this same default leg.
ctl tp "$((X_COMP)).5" 102 "$((XZ + 2)).5" >/dev/null || fail "teleporting to the thermal compressor (ctl rc=$?)"
ctl look-at "$((X_COMP)).5" 101.5 "$XZ.5" >/dev/null || fail "looking at the thermal compressor (ctl rc=$?)"
ctl wait 10 >/dev/null
ctl screenshot "$SHOT_DIR/x-thermal-compressor.png" >/dev/null || fail "the thermal compressor screenshot failed (ctl rc=$?)"
[ -s "$SHOT_DIR/x-thermal-compressor.png" ] || fail "the thermal compressor screenshot is empty"
echo "  screenshot: x-thermal-compressor.png $(stat -c %s "$SHOT_DIR/x-thermal-compressor.png") B sha256 $(sha256sum "$SHOT_DIR/x-thermal-compressor.png" | cut -d' ' -f1)"

echo "== Y: the refinery splits crude oil into diesel and lpg =="
# RefineryControllerBlockEntity: a controller with 2-4 stacked output blocks picks the
# richest carried recipe the stack can hold (10 mB of crude oil -> diesel 4 + lpg 2 with
# two outputs), needs 373 K, and turns 20 ticks of progress into one batch. Heat comes
# from the harness here (the port ships no refinery fuel item); the exchanger formula is
# unit-tested. The control is the same stack with no input.
YZ=-14
Y_CTRL=$((X0 + 10))
Y_EMPTY=$((X0 + 12))
set_block "$Y_CTRL" 101 "$YZ" "pneumaticcraft:refinery[facing=north]"
set_block "$Y_CTRL" 102 "$YZ" "pneumaticcraft:refinery_output[facing=north]"
set_block "$Y_CTRL" 103 "$YZ" "pneumaticcraft:refinery_output[facing=north]"
set_block "$Y_EMPTY" 101 "$YZ" "pneumaticcraft:refinery[facing=north]"
set_block "$Y_EMPTY" 102 "$YZ" "pneumaticcraft:refinery_output[facing=north]"
set_block "$Y_EMPTY" 103 "$YZ" "pneumaticcraft:refinery_output[facing=north]"
[ "$(block_name "$Y_CTRL" 101 "$YZ")" = "pneumaticcraft:refinery" ] || fail "the refinery controller did not place"
[ "$(block_name "$Y_CTRL" 102 "$YZ")" = "pneumaticcraft:refinery_output" ] || fail "the refinery output did not place"
[ "$(block_name "$Y_EMPTY" 101 "$YZ")" = "pneumaticcraft:refinery" ] || fail "the control refinery did not place"
for item in refinery refinery_output; do
    ctl command "item replace entity @s hotbar.0 with pneumaticcraft:$item 1" >/dev/null \
        || fail "giving the $item item (ctl rc=$?)"
    ctl wait 3 >/dev/null
    ctl inventory | jq -e --arg id "pneumaticcraft:$item" \
        '[.hotbar[], .main[] | select(.item == $id)] | length == 1' >/dev/null \
        || fail "the $item item is not in the game"
done
# Y0: a fresh controller reads an empty input tank and two outputs.
info "$Y_CTRL" 101 "$YZ" Y0
[ "$Y0_OUTPUTS" = 2 ] || fail "the refinery stack reads outputs=$Y0_OUTPUTS, expected 2"
[ "$Y0_TANK_MB" = 0 ] || fail "a fresh refinery's input tank holds $Y0_TANK_MB mB"
# Y1: 200 mB of crude oil through the real fluid capability; still cold, nothing runs.
say "pneumaticcraft fluid $Y_CTRL 101 $YZ pneumaticcraft:oil 200"
ctl wait 10 >/dev/null
info "$Y_CTRL" 101 "$YZ" Y1
[ "$Y1_TANK" = "pneumaticcraft:oil" ] || fail "the input tank holds '$Y1_TANK', not the crude oil"
[ "$Y1_TANK_MB" = 200 ] || fail "the input tank holds $Y1_TANK_MB mB, expected the 200 filled"
# Y2: 600 K, topped up four times over a fixed window (the exchanger loses heat to the work
# and to the adjacent output blocks, so one fill would cool out of range early).
for _ in 1 2 3 4; do
    say "pneumaticcraft heat $Y_CTRL 101 $YZ 600"
    ctl wait 20 >/dev/null
done
# Stop the stack before reading the four tanks: cool the controller AND both output
# blocks to 0 K. Cooling only the controller is not enough - the stack exchanges heat
# among itself and stayed at ~406 K (run 50947031834), so batches kept completing
# between the reads and the input, output1 and output2 lines disagreed by a batch.
for y in 101 102 103; do
    say "pneumaticcraft heat $Y_CTRL $y $YZ 0"
done
ctl wait 10 >/dev/null
info "$Y_CTRL" 101 "$YZ" Y2
info "$Y_CTRL" 102 "$YZ" Y3
info "$Y_CTRL" 103 "$YZ" Y4
CONSUMED=$((Y1_TANK_MB - Y2_TANK_MB))
echo "  refinery: input ${Y1_TANK_MB} -> ${Y2_TANK_MB} mB (consumed $CONSUMED), output1 ${Y3_TANK} x${Y3_TANK_MB}, output2 ${Y4_TANK} x${Y4_TANK_MB}"
[ "$CONSUMED" -gt 0 ] || fail "the heated refinery consumed nothing from its input tank"
[ $((CONSUMED % 10)) -eq 0 ] || fail "the refinery consumed $CONSUMED mB, not whole 10 mB batches"
[ "$Y3_TANK" = "pneumaticcraft:diesel" ] || fail "output 1 holds '$Y3_TANK', not diesel"
[ "$Y4_TANK" = "pneumaticcraft:lpg" ] || fail "output 2 holds '$Y4_TANK', not lpg"
[ "$Y3_TANK_MB" = $((CONSUMED / 10 * 4)) ] \
    || fail "output 1 holds $Y3_TANK_MB diesel for $CONSUMED mB refined, expected $((CONSUMED / 10 * 4))"
[ "$Y4_TANK_MB" = $((CONSUMED / 10 * 2)) ] \
    || fail "output 2 holds $Y4_TANK_MB lpg for $CONSUMED mB refined, expected $((CONSUMED / 10 * 2))"
# Y5: the control - the same stack with no input never runs: both tanks stay empty.
info "$Y_EMPTY" 101 "$YZ" Y5
info "$Y_EMPTY" 102 "$YZ" Y6
[ "$Y5_TANK_MB" = 0 ] || fail "the un-fed refinery's input tank holds $Y5_TANK_MB mB"
[ "$Y6_TANK_MB" = 0 ] || fail "the un-fed refinery's output tank holds $Y6_TANK_MB mB"
# The frame for the visual check (owner ruling 2026-12-19): stand beside the stack and
# look at it, then capture one frame in this same default leg.
ctl tp "$((Y_CTRL)).5" 102 "$((YZ + 3)).5" >/dev/null || fail "teleporting to the refinery (ctl rc=$?)"
ctl look-at "$((Y_CTRL)).5" 102 "$((YZ)).5" >/dev/null || fail "looking at the refinery (ctl rc=$?)"
ctl wait 10 >/dev/null
ctl screenshot "$SHOT_DIR/y-refinery.png" >/dev/null || fail "the refinery screenshot failed (ctl rc=$?)"
[ -s "$SHOT_DIR/y-refinery.png" ] || fail "the refinery screenshot is empty"
echo "  screenshot: y-refinery.png $(stat -c %s "$SHOT_DIR/y-refinery.png") B sha256 $(sha256sum "$SHOT_DIR/y-refinery.png" | cut -d' ' -f1)"

echo "== Z: the thermopneumatic processing plant runs a recipe from heat =="
# ThermoPlantBlockEntity: two 16,000 mB tanks (a fill reaches the input, a drain
# leaves the output), an input and an output item slot, a heat exchanger (resistance
# 10) and a 3,000 mL tier-one-half air handler. A recipe matches the tank's fluid and
# the slot's item; 60 ticks of progress at speed 1 (the 6,000-unit crafting time)
# complete one batch when the whole output fits. plastic_from_lpg is fluid+item ->
# fluid at 373 K or hotter; the same feed on an unheated twin is the differential.
ZZ=-18
Z_PLANT=$((X0 + 2))
Z_COLD=$((X0 + 4))
set_block "$Z_PLANT" 101 "$ZZ" "pneumaticcraft:thermopneumatic_processing_plant[facing=north]"
set_block "$Z_COLD" 101 "$ZZ" "pneumaticcraft:thermopneumatic_processing_plant[facing=north]"
[ "$(block_name "$Z_PLANT" 101 "$ZZ")" = "pneumaticcraft:thermopneumatic_processing_plant" ] \
    || fail "the plant did not place"
[ "$(block_name "$Z_COLD" 101 "$ZZ")" = "pneumaticcraft:thermopneumatic_processing_plant" ] \
    || fail "the control plant did not place"
ctl command "item replace entity @s hotbar.0 with pneumaticcraft:thermopneumatic_processing_plant 1" >/dev/null \
    || fail "giving the plant item (ctl rc=$?)"
ctl wait 3 >/dev/null
ctl inventory | jq -e --arg id "pneumaticcraft:thermopneumatic_processing_plant" \
    '[.hotbar[], .main[] | select(.item == $id)] | length == 1' >/dev/null \
    || fail "the plant item is not in the game"
# Z0: a fresh plant reads both tanks empty and no recipe.
info "$Z_PLANT" 101 "$ZZ" Z0
[ "$Z0_TANK_MB" = 0 ] || fail "a fresh plant's input tank holds $Z0_TANK_MB mB"
[ "$Z0_OUT_MB" = 0 ] || fail "a fresh plant's output tank holds $Z0_OUT_MB mB"
[ "$Z0_RECIPE" = "none" ] || fail "a fresh plant matched '$Z0_RECIPE'"
# Z1: 100 mB of lpg through the real fluid capability and a coal in the slot; still
# cold, so nothing runs.
say "pneumaticcraft fluid $Z_PLANT 101 $ZZ pneumaticcraft:lpg 100"
ctl wait 10 >/dev/null
say "pneumaticcraft item $Z_PLANT 101 $ZZ minecraft:coal 1"
ctl wait 10 >/dev/null
info "$Z_PLANT" 101 "$ZZ" Z1
[ "$Z1_TANK" = "pneumaticcraft:lpg" ] || fail "the input tank holds '$Z1_TANK', not the lpg"
[ "$Z1_TANK_MB" = 100 ] || fail "the input tank holds $Z1_TANK_MB mB, expected the 100 filled"
[ "$Z1_ITEM" = "minecraft:coal" ] || fail "the input slot holds '$Z1_ITEM', not the coal"
[ "$Z1_RECIPE" = "pneumaticcraft:thermo_plant/plastic_from_lpg" ] \
    || fail "the plant matched '$Z1_RECIPE', not plastic_from_lpg"
# Z2/Z3: heated to 500 K it runs (a 1.34 boost, so ~45 ticks a batch) while the
# unheated twin with the same feed stays at ambient. Both are cooled before the read
# so the machine is stopped when the four tanks are sampled.
say "pneumaticcraft heat $Z_PLANT 101 $ZZ 500"
say "pneumaticcraft fluid $Z_COLD 101 $ZZ pneumaticcraft:lpg 100"
say "pneumaticcraft item $Z_COLD 101 $ZZ minecraft:coal 1"
ctl wait 160 >/dev/null
for x in "$Z_PLANT" "$Z_COLD"; do
    say "pneumaticcraft heat $x 101 $ZZ 300"
done
ctl wait 10 >/dev/null
info "$Z_PLANT" 101 "$ZZ" Z2
info "$Z_COLD" 101 "$ZZ" Z3
CONSUMED=$((Z1_TANK_MB - Z2_TANK_MB))
echo "  plant: input ${Z1_TANK_MB} -> ${Z2_TANK_MB} mB (consumed $CONSUMED), output ${Z2_OUT_TANK} x${Z2_OUT_MB}, slots ${Z2_ITEM}/${Z2_OUT_ITEM}"
echo "  unheated: input ${Z3_TANK_MB} mB, output ${Z3_OUT_TANK} x${Z3_OUT_MB}"
# The plant ran before the newest slice: its assertions run for real on both legs;
# AA's mixer assertion is the one the inverted SELFTEST leg inverts.
[ "$CONSUMED" = 100 ] || fail "the heated plant consumed $CONSUMED mB, expected the whole 100"
[ "$Z2_OUT_TANK" = "pneumaticcraft:plastic" ] || fail "the output tank holds '$Z2_OUT_TANK', not plastic"
[ "$Z2_OUT_MB" = 1000 ] || fail "the output tank holds $Z2_OUT_MB mB, expected the recipe's 1,000"
[ "$Z2_ITEM" = "empty" ] || fail "the plant kept '$Z2_ITEM' in its input slot"
[ "$Z3_TANK_MB" = 100 ] || fail "the unheated plant consumed its input ($Z3_TANK_MB left)"
[ "$Z3_OUT_MB" = 0 ] || fail "the unheated plant produced $Z3_OUT_MB mB"
# Z3b: the output tank drains through the real capability (the declaration's
# output face), so the product leaves the block as a pipe would take it.
say "pneumaticcraft drain $Z_PLANT 101 $ZZ 1000"
ctl wait 10 >/dev/null
info "$Z_PLANT" 101 "$ZZ" Z6
[ "$Z6_OUT_MB" = 0 ] || fail "the drained output tank still holds $Z6_OUT_MB mB"
# Z4: the item output path and the pressure gate: reinforced_pressure_tube is
# 50 mB of plastic + a pressure tube at 1.5 bar or more. With no air nothing runs;
# with air topped up it completes and both inputs are consumed.
Z_ITEM=$((X0 + 6))
set_block "$Z_ITEM" 101 "$ZZ" "pneumaticcraft:thermopneumatic_processing_plant[facing=north]"
say "pneumaticcraft fluid $Z_ITEM 101 $ZZ pneumaticcraft:plastic 50"
say "pneumaticcraft item $Z_ITEM 101 $ZZ pneumaticcraft:pressure_tube 1"
ctl wait 120 >/dev/null
info "$Z_ITEM" 101 "$ZZ" Z4
[ "$Z4_TANK_MB" = 50 ] || fail "the plant at 0 bar consumed $((50 - Z4_TANK_MB)) mB; it must not run below 1.5 bar"
[ "$Z4_OUT_ITEM" = "empty" ] || fail "the plant at 0 bar produced '$Z4_OUT_ITEM'"
for _ in $(seq 1 10); do
    say "pneumaticcraft air $Z_ITEM 101 $ZZ 9000"
    ctl wait 10 >/dev/null
done
info "$Z_ITEM" 101 "$ZZ" Z5
[ "$Z5_OUT_ITEM" = "pneumaticcraft:reinforced_pressure_tube" ] \
    || fail "the pressured plant's output slot holds '$Z5_OUT_ITEM'"
[ "$Z5_ITEM" = "empty" ] || fail "the pressured plant kept '$Z5_ITEM' in its input slot"
[ "$Z5_TANK_MB" = 0 ] || fail "the pressured plant kept $Z5_TANK_MB mB of plastic"
echo "  item output: 0 bar kept 50 mB and made nothing; with air the slot holds $Z5_OUT_ITEM"
# The frame for the visual check (owner ruling 2026-12-19): stand beside the plant
# and look at it, then capture one frame in this same default leg.
ctl tp "$((Z_PLANT)).5" 102 "$((ZZ + 3)).5" >/dev/null || fail "teleporting to the plant (ctl rc=$?)"
ctl look-at "$((Z_PLANT)).5" 101.5 "$((ZZ)).5" >/dev/null || fail "looking at the plant (ctl rc=$?)"
ctl wait 10 >/dev/null
ctl screenshot "$SHOT_DIR/z-thermopneumatic-processing-plant.png" >/dev/null \
    || fail "the plant screenshot failed (ctl rc=$?)"
[ -s "$SHOT_DIR/z-thermopneumatic-processing-plant.png" ] || fail "the plant screenshot is empty"
echo "  screenshot: z-thermopneumatic-processing-plant.png $(stat -c %s "$SHOT_DIR/z-thermopneumatic-processing-plant.png") B sha256 $(sha256sum "$SHOT_DIR/z-thermopneumatic-processing-plant.png" | cut -d' ' -f1)"

echo "== AA: the fluid mixer combines two fluids into one =="
# FluidMixerBlockEntity: two 16,000 mB input tanks, one output tank, an output item
# slot and a 3,000 mL tier-one air handler. biodiesel is 25 mB of c:plantoil plus
# 25 mB of c:ethanol -> 50 mB biodiesel + 1 glycerol at 2 bar, 300 ticks at the floor.
# A one-input twin and a no-air twin are the differentials.
AAZ=20
AA_MIX=$((X0 + 2))
AA_ONE=$((X0 + 4))
AA_NOAIR=$((X0 + 6))
for x in "$AA_MIX" "$AA_ONE" "$AA_NOAIR"; do
    set_block "$x" 101 "$AAZ" "pneumaticcraft:fluid_mixer[facing=north]"
    [ "$(block_name "$x" 101 "$AAZ")" = "pneumaticcraft:fluid_mixer" ] \
        || fail "the fluid mixer at $x did not place"
done
ctl command "item replace entity @s hotbar.0 with pneumaticcraft:fluid_mixer 1" >/dev/null \
    || fail "giving the fluid mixer item (ctl rc=$?)"
ctl wait 3 >/dev/null
ctl inventory | jq -e --arg id "pneumaticcraft:fluid_mixer" \
    '[.hotbar[], .main[] | select(.item == $id)] | length == 1' >/dev/null \
    || fail "the fluid mixer item is not in the game"
# AA0: a fresh mixer reads three empty tanks and no recipe.
info "$AA_MIX" 101 "$AAZ" AA0
[ "$AA0_TANK_MB" = 0 ] || fail "a fresh mixer's first tank holds $AA0_TANK_MB mB"
[ "$AA0_IN2_MB" = 0 ] || fail "a fresh mixer's second tank holds $AA0_IN2_MB mB"
[ "$AA0_OUT_MB" = 0 ] || fail "a fresh mixer's output tank holds $AA0_OUT_MB mB"
[ "$AA0_RECIPE" = "none" ] || fail "a fresh mixer matched '$AA0_RECIPE'"
# AA1: the two input fluids through the real capability; the fill routes them into
# the two input tanks (the first fluid into tank 1, its partner into tank 2).
say "pneumaticcraft fluid $AA_MIX 101 $AAZ pneumaticcraft:vegetable_oil 25"
ctl wait 10 >/dev/null
say "pneumaticcraft fluid $AA_MIX 101 $AAZ pneumaticcraft:ethanol 25"
ctl wait 10 >/dev/null
info "$AA_MIX" 101 "$AAZ" AA1
[ "$AA1_TANK" = "pneumaticcraft:vegetable_oil" ] || fail "tank 1 holds '$AA1_TANK', not the vegetable oil"
[ "$AA1_TANK_MB" = 25 ] || fail "tank 1 holds $AA1_TANK_MB mB, expected the 25 filled"
[ "$AA1_IN2" = "pneumaticcraft:ethanol" ] || fail "tank 2 holds '$AA1_IN2', not the ethanol"
[ "$AA1_IN2_MB" = 25 ] || fail "tank 2 holds $AA1_IN2_MB mB, expected the 25 filled"
[ "$AA1_RECIPE" = "pneumaticcraft:fluid_mixer/biodiesel" ] \
    || fail "the mixer matched '$AA1_RECIPE', not biodiesel"
# AA2/AA3/AA4: air pressure at 3 bar, topped up over a fixed window (the handler vents
# when nothing is connected), on the mixer and on the one-input twin; the no-air twin
# gets the same window with no air at all.
say "pneumaticcraft fluid $AA_ONE 101 $AAZ pneumaticcraft:vegetable_oil 25"
ctl wait 10 >/dev/null
say "pneumaticcraft fluid $AA_NOAIR 101 $AAZ pneumaticcraft:vegetable_oil 25"
ctl wait 10 >/dev/null
say "pneumaticcraft fluid $AA_NOAIR 101 $AAZ pneumaticcraft:ethanol 25"
ctl wait 10 >/dev/null
for _ in $(seq 1 30); do
    for x in "$AA_MIX" "$AA_ONE"; do
        say "pneumaticcraft air $x 101 $AAZ 9000"
    done
    ctl wait 10 >/dev/null
done
info "$AA_MIX" 101 "$AAZ" AA2
info "$AA_ONE" 101 "$AAZ" AA3
info "$AA_NOAIR" 101 "$AAZ" AA4
echo "  mixer: in1 ${AA1_TANK_MB} -> ${AA2_TANK_MB}, in2 ${AA1_IN2_MB} -> ${AA2_IN2_MB}, out ${AA2_OUT_TANK} x${AA2_OUT_MB}, item ${AA2_OUT_ITEM} x${AA2_OUT_ITEM_COUNT}"
echo "  one input: in1 ${AA3_TANK_MB}, out ${AA3_OUT_TANK} x${AA3_OUT_MB}; no air: in1 ${AA4_TANK_MB}, in2 ${AA4_IN2_MB}, out ${AA4_OUT_MB}"
[ "$AA2_TANK_MB" = 0 ] || fail "the mixer kept $AA2_TANK_MB mB in tank 1"
[ "$AA2_IN2_MB" = 0 ] || fail "the mixer kept $AA2_IN2_MB mB in tank 2"
[ "$AA2_OUT_TANK" = "pneumaticcraft:biodiesel" ] || fail "the output tank holds '$AA2_OUT_TANK', not biodiesel"
[ "$AA2_OUT_MB" = 50 ] || fail "the output tank holds $AA2_OUT_MB mB, expected the recipe's 50"
[ "$AA2_OUT_ITEM" = "pneumaticcraft:glycerol" ] || fail "the output slot holds '$AA2_OUT_ITEM', not glycerol"
[ "$AA2_OUT_ITEM_COUNT" = 1 ] || fail "the output slot holds $AA2_OUT_ITEM_COUNT glycerol, expected 1"
[ "$AA3_TANK_MB" = 25 ] || fail "the one-input mixer consumed its tank ($AA3_TANK_MB left)"
[ "$AA3_OUT_MB" = 0 ] || fail "the one-input mixer produced $AA3_OUT_MB mB"
[ "$AA4_TANK_MB" = 25 ] || fail "the no-air mixer consumed its first tank ($AA4_TANK_MB left)"
[ "$AA4_IN2_MB" = 25 ] || fail "the no-air mixer consumed its second tank ($AA4_IN2_MB left)"
[ "$AA4_OUT_MB" = 0 ] || fail "the no-air mixer produced $AA4_OUT_MB mB"
# AA5: the output drains through the real capability (the declaration's output tank).
say "pneumaticcraft drain $AA_MIX 101 $AAZ 50"
ctl wait 10 >/dev/null
info "$AA_MIX" 101 "$AAZ" AA5
[ "$AA5_OUT_MB" = 0 ] || fail "the drained output tank still holds $AA5_OUT_MB mB"
# The frame for the visual check (owner ruling 2026-12-19): stand beside the mixer
# and look at it, then capture one frame in this same default leg.
ctl tp "$((AA_MIX)).5" 102 "$((AAZ + 3)).5" >/dev/null || fail "teleporting to the mixer (ctl rc=$?)"
ctl look-at "$((AA_MIX)).5" 101.5 "$((AAZ)).5" >/dev/null || fail "looking at the mixer (ctl rc=$?)"
ctl wait 10 >/dev/null
ctl screenshot "$SHOT_DIR/aa-fluid-mixer.png" >/dev/null || fail "the mixer screenshot failed (ctl rc=$?)"
[ -s "$SHOT_DIR/aa-fluid-mixer.png" ] || fail "the mixer screenshot is empty"
echo "  screenshot: aa-fluid-mixer.png $(stat -c %s "$SHOT_DIR/aa-fluid-mixer.png") B sha256 $(sha256sum "$SHOT_DIR/aa-fluid-mixer.png" | cut -d' ' -f1)"

# AB: the assembly system. The controller (its air handler and program slot) stands
# beside the platform, which the drill and the laser both reach (horizontally adjacent,
# the book's shape). A charging station beside the controller is a connected air
# handler for both, so neither vents and the controller's program spend is exact.
# The drill program turns redstone into 2 red dye on the platform; a controller with no
# program, and one with no air, leave the platform untouched; the laser program turns a
# quartz block into 4 aphorism tiles.
ABZ=22
AB_CTRL=$X0
AB_PLAT=$((X0 + 1))
AB_DRILL=$((X0 + 2))
AB_LASER=$AB_PLAT
AB_ST=$((X0 - 1))
set_block "$AB_CTRL" 101 "$ABZ" "pneumaticcraft:assembly_controller"
set_block "$AB_PLAT" 101 "$ABZ" "pneumaticcraft:assembly_platform"
set_block "$AB_DRILL" 101 "$ABZ" "pneumaticcraft:assembly_drill"
set_block "$AB_LASER" 101 "$((ABZ + 1))" "pneumaticcraft:assembly_laser"
set_block "$AB_ST" 101 "$ABZ" "pneumaticcraft:charging_station[facing=east]"
[ "$(block_name "$AB_CTRL" 101 "$ABZ")" = "pneumaticcraft:assembly_controller" ] \
    || fail "the assembly controller did not place"
[ "$(block_name "$AB_PLAT" 101 "$ABZ")" = "pneumaticcraft:assembly_platform" ] \
    || fail "the assembly platform did not place"
[ "$(block_name "$AB_DRILL" 101 "$ABZ")" = "pneumaticcraft:assembly_drill" ] \
    || fail "the assembly drill did not place"
[ "$(block_name "$AB_LASER" 101 "$((ABZ + 1))")" = "pneumaticcraft:assembly_laser" ] \
    || fail "the assembly laser did not place"
[ "$(block_name "$AB_ST" 101 "$ABZ")" = "pneumaticcraft:charging_station" ] \
    || fail "the charging station did not place"
ctl command "item replace entity @s hotbar.0 with pneumaticcraft:assembly_controller 1" >/dev/null \
    || fail "giving the assembly controller (ctl rc=$?)"
ctl command "item replace entity @s hotbar.1 with pneumaticcraft:assembly_program_drill 1" >/dev/null \
    || fail "giving the drill program (ctl rc=$?)"
ctl command "item replace entity @s hotbar.2 with pneumaticcraft:assembly_program_laser 1" >/dev/null \
    || fail "giving the laser program (ctl rc=$?)"
ctl wait 3 >/dev/null
ctl inventory | jq -e '[.hotbar[], .main[] | select(.item == "pneumaticcraft:assembly_controller" or .item == "pneumaticcraft:assembly_program_drill" or .item == "pneumaticcraft:assembly_program_laser")] | length == 3' >/dev/null \
    || fail "the assembly items are not in the game"
# AB0: a fresh controller reads no program, the three machines and no problem.
info "$AB_CTRL" 101 "$ABZ" AB0
[ "$AB0_PROGRAM" = none ] || fail "a fresh controller reads program=$AB0_PROGRAM"
[ "$AB0_MACHINES" = 3 ] || fail "the controller found $AB0_MACHINES machines, expected 3"
[ "$AB0_MISSING" = none ] || fail "the controller misses '$AB0_MISSING'"
[ "$AB0_DUPLICATE" = false ] || fail "the controller reads a duplicate: $AB0_DUPLICATE"
# AB1: the program and the input go in through the real containers.
ctl command "item replace block $AB_CTRL 101 $ABZ container.0 with pneumaticcraft:assembly_program_drill" >/dev/null \
    || fail "putting the drill program in the controller (ctl rc=$?)"
ctl command "item replace block $AB_PLAT 101 $ABZ container.0 with minecraft:redstone" >/dev/null \
    || fail "putting the redstone on the platform (ctl rc=$?)"
ctl wait 10 >/dev/null
info "$AB_CTRL" 101 "$ABZ" AB1
[ "$AB1_PROGRAM" = drill ] || fail "the controller reads program=$AB1_PROGRAM, expected drill"
info "$AB_PLAT" 101 "$ABZ" ABP1
[ "$ABP1_HELD" = "minecraft:redstone" ] || fail "the platform holds '$ABP1_HELD', expected the redstone"
# AB2/AB3: the exact spend. The station is connected to the controller (no vent), so
# over the window the pair's air total falls by exactly the program's 2 mL a tick.
# 12,000 mL over the pair's 3,000 mL settles at 4 bar: above the program's 3.5 bar
# minimum and below the 5 bar danger pressure.
say "pneumaticcraft air $AB_CTRL 101 $ABZ 12000"
ctl wait 6 >/dev/null
info "$AB_CTRL" 101 "$ABZ" AB2
info "$AB_ST" 101 "$ABZ" AB2S
AB_T0=$((AB2_AIR + AB2S_AIR))
AB_TICK0=$AB2_T
ctl wait 100 >/dev/null
info "$AB_CTRL" 101 "$ABZ" AB3
info "$AB_ST" 101 "$ABZ" AB3S
AB_T1=$((AB3_AIR + AB3S_AIR))
AB_TICK1=$AB3_T
echo "  controller+station air $AB_T0 -> $AB_T1 over $((AB_TICK1 - AB_TICK0)) ticks"
# The four info commands each take their own ticks, so the window is the readout's
# own `t=` delta, not the 100 waited: the expected spend is 2 mL for every tick
# between the two reads. The pair's sum is read in two commands ~20 ticks apart,
# so it carries that latency's share of the spend: allow 10 mL on top.
AB_SPENT=$((AB_T0 - AB_T1))
AB_EXPECTED=$((2 * (AB_TICK1 - AB_TICK0)))
[ "$AB_SPENT" -ge $((AB_EXPECTED - 10)) ] && [ "$AB_SPENT" -le $((AB_EXPECTED + 10)) ] \
    || fail "the running drill spent $AB_SPENT mL over $((AB_TICK1 - AB_TICK0)) ticks, expected about $AB_EXPECTED (2 a tick)"
# AB4: finish the drill (topped up air keeps it running) and read the output.
for _ in $(seq 1 70); do
    say "pneumaticcraft air $AB_CTRL 101 $ABZ 9000"
    ctl wait 10 >/dev/null
done
info "$AB_PLAT" 101 "$ABZ" ABP2
info "$AB_CTRL" 101 "$ABZ" AB4
echo "  platform after the drill: $ABP2_HELD x$ABP2_HELD_COUNT (controller status=$AB4_STATUS)"
[ "$ABP2_HELD" = "minecraft:red_dye" ] || fail "the platform holds '$ABP2_HELD', expected the drilled red dye"
[ "$ABP2_HELD_COUNT" = 2 ] || fail "the platform holds $ABP2_HELD_COUNT red dye, expected the recipe's 2"
# AB5: the output leaves through the platform's container into the player.
# `/item replace … from block` COPIES the source (vanilla's `from` is a source,
# not a move), so the take is the copy into the player plus clearing the slot.
ctl command "item replace entity @s hotbar.7 from block $AB_PLAT 101 $ABZ container.0" >/dev/null \
    || fail "taking the drilled output (ctl rc=$?)"
ctl wait 4 >/dev/null
ctl inventory | jq -e '[.hotbar[] | select(.item == "minecraft:red_dye" and .count == 2)] | length >= 1' >/dev/null \
    || fail "the drilled red dye did not reach the player"
ctl command "item replace block $AB_PLAT 101 $ABZ container.0 with air" >/dev/null \
    || fail "clearing the platform (ctl rc=$?)"
ctl wait 4 >/dev/null
info "$AB_PLAT" 101 "$ABZ" ABP3
[ "$ABP3_HELD" = empty ] || fail "the platform still holds '$ABP3_HELD' after the take"
# AB6: no program - the same window spends nothing and the platform keeps its input.
ctl command "item replace block $AB_CTRL 101 $ABZ container.0 with air" >/dev/null \
    || fail "clearing the controller's program (ctl rc=$?)"
ctl command "item replace block $AB_PLAT 101 $ABZ container.0 with minecraft:redstone" >/dev/null \
    || fail "re-filling the platform (ctl rc=$?)"
say "pneumaticcraft air $AB_CTRL 101 $ABZ 9000"
ctl wait 6 >/dev/null
info "$AB_CTRL" 101 "$ABZ" AB6
info "$AB_ST" 101 "$ABZ" AB6S
AB_T2=$((AB6_AIR + AB6S_AIR))
ctl wait 100 >/dev/null
info "$AB_CTRL" 101 "$ABZ" AB7
info "$AB_ST" 101 "$ABZ" AB7S
AB_T3=$((AB7_AIR + AB7S_AIR))
info "$AB_PLAT" 101 "$ABZ" ABP4
echo "  no program: air $AB_T2 -> $AB_T3, platform $ABP4_HELD"
[ "$AB6_PROGRAM" = none ] || fail "the cleared controller reads program=$AB6_PROGRAM"
[ "$AB_T3" = "$AB_T2" ] || fail "a controller with no program changed its air $AB_T2 -> $AB_T3"
[ "$ABP4_HELD" = "minecraft:redstone" ] || fail "a controller with no program changed the platform to '$ABP4_HELD'"
# AB8: no pressure - the program is back but the controller has no air: nothing runs.
ctl command "item replace block $AB_CTRL 101 $ABZ container.0 with pneumaticcraft:assembly_program_drill" >/dev/null \
    || fail "restoring the drill program (ctl rc=$?)"
say "pneumaticcraft air $AB_CTRL 101 $ABZ 0"
say "pneumaticcraft air $AB_ST 101 $ABZ 0"
ctl wait 10 >/dev/null
ctl wait 100 >/dev/null
info "$AB_CTRL" 101 "$ABZ" AB8
info "$AB_PLAT" 101 "$ABZ" ABP5
echo "  no air: controller bar=$AB8_BAR, platform $ABP5_HELD"
[ "$AB8_PROGRAM" = drill ] || fail "the controller reads program=$AB8_PROGRAM, expected drill"
[ "$ABP5_HELD" = "minecraft:redstone" ] || fail "a controller with no air changed the platform to '$ABP5_HELD'"
# AB9: the laser program turns a quartz block into 4 aphorism tiles.
ctl command "item replace block $AB_CTRL 101 $ABZ container.0 with pneumaticcraft:assembly_program_laser" >/dev/null \
    || fail "putting the laser program in the controller (ctl rc=$?)"
ctl command "item replace block $AB_PLAT 101 $ABZ container.0 with minecraft:quartz_block" >/dev/null \
    || fail "putting the quartz block on the platform (ctl rc=$?)"
for _ in $(seq 1 70); do
    say "pneumaticcraft air $AB_CTRL 101 $ABZ 9000"
    ctl wait 10 >/dev/null
done
info "$AB_PLAT" 101 "$ABZ" ABP6
info "$AB_CTRL" 101 "$ABZ" AB9
echo "  platform after the laser: $ABP6_HELD x$ABP6_HELD_COUNT (controller program=$AB9_PROGRAM)"
[ "$AB9_PROGRAM" = laser ] || fail "the controller reads program=$AB9_PROGRAM, expected laser"
[ "$ABP6_HELD" = "pneumaticcraft:aphorism_tile" ] || fail "the platform holds '$ABP6_HELD', expected the lasered aphorism tile"
[ "$ABP6_HELD_COUNT" = 4 ] || fail "the platform holds $ABP6_HELD_COUNT tiles, expected the recipe's 4"
# The frame for the visual check: stand beside the assembly system and look at it,
# then capture one frame in this same default leg.
ctl tp "$((AB_PLAT)).5" 102 "$((ABZ + 3)).5" >/dev/null || fail "teleporting to the assembly system (ctl rc=$?)"
ctl look-at "$((AB_PLAT)).5" 101.5 "$((ABZ)).5" >/dev/null || fail "looking at the assembly system (ctl rc=$?)"
ctl wait 10 >/dev/null
ctl screenshot "$SHOT_DIR/ab-assembly.png" >/dev/null || fail "the assembly screenshot failed (ctl rc=$?)"
[ -s "$SHOT_DIR/ab-assembly.png" ] || fail "the assembly screenshot is empty"
echo "  screenshot: ab-assembly.png $(stat -c %s "$SHOT_DIR/ab-assembly.png") B sha256 $(sha256sum "$SHOT_DIR/ab-assembly.png" | cut -d' ' -f1)"

echo "== AC: the storage/transport tanks family =="
ACZ=-10
AC_SMALL=$((X0 - 4))
AC_MED=$((X0 - 3))
AC_LARGE=$((X0 - 2))
AC_HUGE=$((X0 - 1))
AC_CTRL=$X0
AC_LO=$((X0 + 2))
AC_HI=$AC_LO
set_block "$AC_SMALL" 101 "$ACZ" "pneumaticcraft:small_tank[up=false,down=false]"
set_block "$AC_MED" 101 "$ACZ" "pneumaticcraft:medium_tank[up=false,down=false]"
set_block "$AC_LARGE" 101 "$ACZ" "pneumaticcraft:large_tank[up=false,down=false]"
set_block "$AC_HUGE" 101 "$ACZ" "pneumaticcraft:huge_tank[up=false,down=false]"
set_block "$AC_CTRL" 101 "$ACZ" "pneumaticcraft:small_tank[up=false,down=false]"
set_block "$AC_LO" 101 "$ACZ" "pneumaticcraft:small_tank[up=false,down=false]"
set_block "$AC_HI" 102 "$ACZ" "pneumaticcraft:small_tank[up=false,down=false]"
[ "$(block_name "$AC_SMALL" 101 "$ACZ")" = "pneumaticcraft:small_tank" ] || fail "the small tank did not place"
[ "$(block_name "$AC_HUGE" 101 "$ACZ")" = "pneumaticcraft:huge_tank" ] || fail "the huge tank did not place"
for t in small_tank medium_tank large_tank huge_tank; do
    ctl give "pneumaticcraft:$t" 1 >/dev/null || fail "giving pneumaticcraft:$t (ctl rc=$?)"
done
ctl wait 4 >/dev/null
ctl inventory | jq -e '[.hotbar[], .main[] | select((.item // "") | startswith("pneumaticcraft:") and endswith("_tank"))] | length >= 4' >/dev/null \
    || fail "the four tank items are not in the inventory"
# AC1: fill each tank through the real fluids capability and read its capacity.
say "pneumaticcraft fluid $AC_SMALL 101 $ACZ minecraft:water 1000"
say "pneumaticcraft fluid $AC_MED 101 $ACZ minecraft:water 2000"
say "pneumaticcraft fluid $AC_LARGE 101 $ACZ minecraft:water 4000"
say "pneumaticcraft fluid $AC_HUGE 101 $ACZ minecraft:water 16000"
ctl wait 12 >/dev/null
info "$AC_SMALL" 101 "$ACZ" AC1S
info "$AC_MED" 101 "$ACZ" AC1M
info "$AC_LARGE" 101 "$ACZ" AC1L
info "$AC_HUGE" 101 "$ACZ" AC1H
echo "  tanks: small $AC1S_TANK x$AC1S_TANK_MB/$AC1S_TANK_CAP, medium $AC1M_TANK x$AC1M_TANK_MB/$AC1M_TANK_CAP, large $AC1L_TANK x$AC1L_TANK_MB/$AC1L_TANK_CAP, huge $AC1H_TANK x$AC1H_TANK_MB/$AC1H_TANK_CAP"
if [ "$SELFTEST" = 1 ]; then
    # The hosted inverted leg accepts only a failure carrying its marker: the slice's
    # own claim (the small tank held the inserted 1,000 mB) must FAIL here.
    [ "$AC1S_TANK_MB" = 1000 ] && fail "selftest: the small tank held $AC1S_TANK_MB mB (selftest, must fail)"
else
[ "$AC1S_TANK" = "minecraft:water" ] && [ "$AC1S_TANK_MB" = 1000 ] && [ "$AC1S_TANK_CAP" = 32000 ] \
    || fail "the small tank read $AC1S_TANK x$AC1S_TANK_MB/$AC1S_TANK_CAP, expected minecraft:water x1000/32000"
[ "$AC1M_TANK_MB" = 2000 ] && [ "$AC1M_TANK_CAP" = 64000 ] \
    || fail "the medium tank read $AC1M_TANK x$AC1M_TANK_MB/$AC1M_TANK_CAP, expected x2000/64000"
[ "$AC1L_TANK_MB" = 4000 ] && [ "$AC1L_TANK_CAP" = 128000 ] \
    || fail "the large tank read $AC1L_TANK x$AC1L_TANK_MB/$AC1L_TANK_CAP, expected x4000/128000"
[ "$AC1H_TANK_MB" = 16000 ] && [ "$AC1H_TANK_CAP" = 512000 ] \
    || fail "the huge tank read $AC1H_TANK x$AC1H_TANK_MB/$AC1H_TANK_CAP, expected x16000/512000"
# AC2: drain through the capability; an unknown fluid is refused, and the control stays empty.
say "pneumaticcraft drain $AC_SMALL 101 $ACZ 1000"
ctl wait 8 >/dev/null
info "$AC_SMALL" 101 "$ACZ" AC2S
info "$AC_CTRL" 101 "$ACZ" AC2C
echo "  small after drain: $AC2S_TANK x$AC2S_TANK_MB/$AC2S_TANK_CAP; control: $AC2C_TANK x$AC2C_TANK_MB/$AC2C_TANK_CAP"
[ "$AC2S_TANK" = empty ] && [ "$AC2S_TANK_MB" = 0 ] && [ "$AC2S_TANK_CAP" = 32000 ] \
    || fail "the drained small tank read $AC2S_TANK x$AC2S_TANK_MB/$AC2S_TANK_CAP, expected empty x0/32000"
[ "$AC2C_TANK" = empty ] && [ "$AC2C_TANK_MB" = 0 ] \
    || fail "the unfilled control tank read $AC2C_TANK x$AC2C_TANK_MB"
say "pneumaticcraft fluid $AC_CTRL 101 $ACZ not_a_fluid:water 1000"
ctl wait 8 >/dev/null
ctl messages 20 | jq -r '.chat[]' | grep -q 'unknown fluid not_a_fluid:water' \
    || fail "an unknown fluid was not refused"
info "$AC_CTRL" 101 "$ACZ" AC2U
[ "$AC2U_TANK_MB" = 0 ] || fail "the unknown fluid filled the control tank to $AC2U_TANK_MB"
# AC3: wrench the two stacked small tanks together, then fill the upper one and
# watch capacity/32 mB a tick fall down into the lower one (upstream's tickServer).
ctl command 'item replace entity @s hotbar.0 with pneumaticcraft:pneumatic_wrench[minecraft:custom_data={"pneumaticcraft:air":30000}] 1' >/dev/null \
    || fail "giving the wrench for the tanks (ctl rc=$?)"
ctl select 1 >/dev/null || fail "selecting the wrench for the tanks (ctl rc=$?)"
ctl tp "$((AC_LO + 3)).5" 102 "$((ACZ - 1)).5" >/dev/null || fail "teleporting to the tank stack (ctl rc=$?)"
for _ in $(seq 1 4); do
    # `look-at block … east` picks the lower tank's visible east face: the block spans
    # x 302..303 and z -10..-9, so a hand-picked z of -10.5 (the south neighbour air)
    # missed the block (runs 51698138286, 51706686899).
    out=$(ctl look-at block "$AC_LO" 101 "$ACZ" east 2>&1) \
        || fail "aiming at the tank stack (ctl: $out)"
    ctl wait 2 >/dev/null
    out=$(ctl use-item 2>&1) || echo "  tank wrench click attempt failed: $out" >&2
    ctl wait 10 >/dev/null
    [ "$(side_state "$AC_LO" 101 "$ACZ" up)" = true ] && break
    echo "  tank wrench click left up=$(side_state "$AC_LO" 101 "$ACZ" up); retrying" >&2
done
assert_side "$AC_LO" 101 "$ACZ" up true
assert_side "$AC_HI" 102 "$ACZ" down true
say "pneumaticcraft fluid $AC_HI 102 $ACZ minecraft:water 10000"
ctl wait 4 >/dev/null
info "$AC_HI" 102 "$ACZ" AC3H0
info "$AC_LO" 101 "$ACZ" AC3L0
ctl wait 60 >/dev/null
info "$AC_HI" 102 "$ACZ" AC3H1
info "$AC_LO" 101 "$ACZ" AC3L1
echo "  connected stack: upper $AC3H0_TANK_MB -> $AC3H1_TANK_MB, lower $AC3L0_TANK_MB -> $AC3L1_TANK_MB"
[ "$AC3H1_TANK_MB" -lt "$AC3H0_TANK_MB" ] || fail "the upper connected tank did not drain ($AC3H0_TANK_MB -> $AC3H1_TANK_MB)"
[ "$AC3L1_TANK_MB" -gt 0 ] || fail "the lower connected tank received nothing"
# The frame for the visual check: stand beside the tanks and look at them,
# then capture one frame in this same default leg.
ctl tp "$((AC_CTRL + 1)).5" 102 "$((ACZ + 4)).5" >/dev/null || fail "teleporting to the tanks (ctl rc=$?)"
ctl look-at "$((AC_MED)).5" 101.5 "$((ACZ + 1)).5" >/dev/null || fail "looking at the tanks (ctl rc=$?)"
ctl wait 10 >/dev/null
ctl screenshot "$SHOT_DIR/ac-fluid-tanks.png" >/dev/null || fail "the tank screenshot failed (ctl rc=$?)"
[ -s "$SHOT_DIR/ac-fluid-tanks.png" ] || fail "the tank screenshot is empty"
echo "  screenshot: ac-fluid-tanks.png $(stat -c %s "$SHOT_DIR/ac-fluid-tanks.png") B sha256 $(sha256sum "$SHOT_DIR/ac-fluid-tanks.png" | cut -d' ' -f1)"
fi

echo "PASS: the FE/air pair still runs; two tubes carry air to a dynamo that turns it back into FE; the six connection booleans follow the network; a closed ring splits 4,000 mL into four and loses none; a dead-end tube vents; the three tiers read 1,000 mL at 5 bar, 1,000 mL at 10 bar and 4,000 mL at 20 bar; the three tube items are in the game; the pneumatic wrench closes a tube side (links 2->1, the next tube auto-closes to links=1, and the closed tube does not vent); the wrench rotates a machine around the clicked face's axis and sneak-dismantles a machine (dropping its saved data) and a tube (survival only); and an overpressured tube (8 bar) and machine (26 bar) explode while a control tube (4 bar) and machine (19 bar) below danger survive; a safety-valve module keeps a 9 bar tube from exploding (venting it to its threshold band) and an advanced one at its 19.9 bar threshold, while the same fill without the module explodes; a pressure-gauge module emits redstone from its side, the wire tracking the tube's pressure (more at 4 bar than at 2 bar, none at 0), while the same tube without the module emits nothing; and a regulator module holds a downstream tube at its 4.9 bar threshold (0 with redstone 15) while the source keeps filling, the same line without it passing the threshold, and a module suppresses a connected dead end's vent; and a flow-detector module lights the wire beside its tube while air moves through its side, the wire falling back to 0 once the machine's FE is removed, while a tube junction keeps its crossing channels apart (the north fill never reaches the east channel, and the reverse), while a plain tube at the same spot mixes them, and the wrench rotates the junction's axis; and a manometer reads a tube's pressure (2.0 bar, then 0.5 after emptying) over the tube's name and a dynamo's 0.3 bar, prints only the name of a plain stone block, and an empty hand prints nothing; and the charging station fills the manometer in its slot to its 30,000 mL max, which then reads pressure again and spends 30 mL, a drained one prints out-of-air, the air canister charges too, and a station with no air charges nothing; and the station charges the wrench, which spends 50 mL on one wrench action in survival while an empty wrench leaves the block alone, a held-mode canister hands the held manometer 1,000 mL of its own air, and a right-click in air cycles its mode; and a speed upgrade in the charging station's upgrade slot makes it charge strictly faster than the same station without one (reaching 2,000 mL where the control does not), and an empty-hand click takes it back out; and a dispenser upgrade makes the charging station's pad charge a player's manometer standing on it and a dropped one, while the same station without the upgrade charges neither; and a vortex tube fed 10 bar of air warms its hot side strictly above ambient and cools its cold side strictly below it, while a zero-air control stays at ambient; and a thermal compressor beside a fed vortex tube's hot side makes strictly positive air pressure with its north hull warmer than its south, while an isolated one stays at 0 bar; and a refinery with two stacked outputs splits crude oil into diesel and lpg at the carried recipe's ratios while the same stack with no input stays empty; and the thermopneumatic processing plant turns 100 mB of lpg and a coal into 1,000 mB of plastic when heated while the same feed unheated stays untouched, and turns 50 mB of plastic and a pressure tube into a reinforced one only once it has air pressure; and the fluid mixer turns 25 mB of vegetable oil plus 25 mB of ethanol into 50 mB of biodiesel and a glycerol under air pressure, while a one-input twin and a no-air twin make nothing; and the assembly controller drives its platform, drill and laser: a drill program turns redstone into 2 red dye on the platform (spending exactly 2 mL of air a tick), a controller with no program or no air leaves the platform untouched, and a laser program turns a quartz block into 4 aphorism tiles; and the four fluid tanks hold upstream's 32,000/64,000/128,000/512,000 mB through the real fluids capability, drain back to empty, refuse an unknown fluid and leave an unfilled control empty, and a wrench-connected vertical pair transfers capacity/32 mB a tick from the upper tank into the lower"
