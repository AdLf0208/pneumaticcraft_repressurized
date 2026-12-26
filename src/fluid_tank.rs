//! The storage/transport tanks family (slice 23), pure rules from
//! `FluidTankBlock`, `FluidTankBlock.Size` and `AbstractFluidTankBlockEntity`
//! (`StackableTank`, `isNeighbourCompatible`, `tickServer`, `getComparatorValue`).
//!
//! The four sizes are one fluid tank each, reached from every face. Two tanks may be
//! connected vertically (`up`/`down` block states, toggled by the wrench); a connected
//! stack may only hold one fluid, and every tick the lower tank sends up to
//! `capacity / 32` mB along the stack (downwards for ordinary fluids, upwards for
//! lighter-than-air ones).

/// Upstream's `FluidTankBlock.Size`: the four ids and their capacities in mB.
pub const TANKS: [(&str, i32); 4] = [
    ("pneumaticcraft:small_tank", 32_000),
    ("pneumaticcraft:medium_tank", 64_000),
    ("pneumaticcraft:large_tank", 128_000),
    ("pneumaticcraft:huge_tank", 512_000),
];

/// Upstream's `FluidUtil.tryFluidTransfer(tankBE.getTank(), tank, tank.getCapacity() / 32, true)`.
pub const TRANSFER_DIVISOR: i32 = 32;

/// The capacity of one of the four tanks, or `None` for any other block.
pub fn capacity(id: &str) -> Option<i32> {
    TANKS
        .iter()
        .find(|(tank, _)| *tank == id)
        .map(|(_, cap)| *cap)
}

/// Upstream's `StackableTank.isFluidValid`: `isNeighbourCompatible(stack, UP) &&
/// isNeighbourCompatible(stack, DOWN)`. A tank connected along an axis reaches
/// the whole connected chain of tanks on that axis; every tank in it must be empty
/// or hold the incoming fluid. `chain_up` and `chain_down` list the fluids held by
/// the connected tanks in order from this one outwards (an empty chain means no
/// connection on that side).
pub fn is_fluid_valid(
    incoming: Option<&str>,
    chain_up: &[Option<&str>],
    chain_down: &[Option<&str>],
) -> bool {
    can_connect(incoming, chain_up) && can_connect(incoming, chain_down)
}

/// Upstream's `AbstractFluidTankBlockEntity.isFluidCompatible`: an empty incoming
/// stack or an empty tank is always compatible, otherwise the fluids must match.
pub fn fluid_compatible(incoming: Option<&str>, held: Option<&str>) -> bool {
    incoming.is_none() || held.is_none() || incoming == held
}

/// Upstream's `tryToggleConnection`'s compatibility test: the neighbour tank and
/// every tank beyond it along that axis must be empty or hold `incoming`.
pub fn can_connect(incoming: Option<&str>, chain: &[Option<&str>]) -> bool {
    chain.iter().all(|held| fluid_compatible(incoming, *held))
}

/// Upstream's `tickServer`: a fluid lighter than air flows UP, every other fluid
/// flows DOWN.
pub fn transfer_direction(lighter_than_air: bool) -> &'static str {
    if lighter_than_air { "up" } else { "down" }
}

/// The amount one tick may transfer out of a tank of `capacity` mB.
pub fn transfer_amount(capacity: i32) -> i32 {
    capacity / TRANSFER_DIVISOR
}

/// Upstream's `IComparatorSupport.getComparatorValue`: 0 when empty, else
/// `1 + (amount * 14) / capacity` (1..15).
pub fn comparator(amount: i32, capacity: i32) -> i32 {
    if amount <= 0 || capacity <= 0 {
        0
    } else {
        1 + (amount * 14) / capacity
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_four_tanks_have_upstreams_capacities() {
        assert_eq!(capacity("pneumaticcraft:small_tank"), Some(32_000));
        assert_eq!(capacity("pneumaticcraft:medium_tank"), Some(64_000));
        assert_eq!(capacity("pneumaticcraft:large_tank"), Some(128_000));
        assert_eq!(capacity("pneumaticcraft:huge_tank"), Some(512_000));
        assert_eq!(capacity("pneumaticcraft:etching_tank"), None);
        assert_eq!(capacity("minecraft:stone"), None);
    }

    #[test]
    fn the_transfer_is_a_thirty_second_of_the_capacity() {
        assert_eq!(transfer_amount(32_000), 1_000);
        assert_eq!(transfer_amount(64_000), 2_000);
        assert_eq!(transfer_amount(128_000), 4_000);
        assert_eq!(transfer_amount(512_000), 16_000);
    }

    #[test]
    fn an_empty_tank_accepts_any_fluid_and_a_filled_one_only_its_own() {
        assert!(fluid_compatible(Some("minecraft:water"), None));
        assert!(fluid_compatible(None, Some("pneumaticcraft:oil")));
        assert!(fluid_compatible(
            Some("pneumaticcraft:oil"),
            Some("pneumaticcraft:oil")
        ));
        assert!(!fluid_compatible(
            Some("minecraft:water"),
            Some("pneumaticcraft:oil")
        ));
    }

    #[test]
    fn a_connected_chain_accepts_only_a_compatible_fluid() {
        assert!(is_fluid_valid(Some("pneumaticcraft:oil"), &[], &[]));
        assert!(is_fluid_valid(
            Some("pneumaticcraft:oil"),
            &[None, Some("pneumaticcraft:oil")],
            &[Some("pneumaticcraft:oil")]
        ));
        assert!(!is_fluid_valid(
            Some("minecraft:water"),
            &[None, Some("pneumaticcraft:oil")],
            &[]
        ));
        assert!(!is_fluid_valid(
            Some("minecraft:water"),
            &[],
            &[Some("pneumaticcraft:oil")]
        ));
        assert!(can_connect(
            Some("pneumaticcraft:oil"),
            &[None, Some("pneumaticcraft:oil")]
        ));
        assert!(!can_connect(
            Some("minecraft:water"),
            &[Some("pneumaticcraft:oil")]
        ));
    }

    #[test]
    fn lighter_than_air_flows_up_and_other_fluids_flow_down() {
        assert_eq!(transfer_direction(true), "up");
        assert_eq!(transfer_direction(false), "down");
    }

    #[test]
    fn the_comparator_maps_fill_to_one_through_fifteen() {
        assert_eq!(comparator(0, 32_000), 0);
        assert_eq!(comparator(1, 32_000), 1);
        assert_eq!(comparator(16_000, 32_000), 8);
        assert_eq!(comparator(32_000, 32_000), 15);
    }
}
