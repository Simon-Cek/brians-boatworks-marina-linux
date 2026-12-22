// SPDX-License-Identifier: GPL-3.0-or-later
//! Brian's Boatworks & Marina (Linux remake): the PengVIn package.
//!
//! The mod itself is the Luau script in `scripts/`, which VISE (the script host mod) stages and
//! runs. This library is only the bridge that tells VISE where the script folder is: there is no
//! native plugin, so the spec carries no init/shutdown functions (the same shape as the
//! jasons-house and palmshift mods). `mod.toml` declares `requires = ["vise"]`, so VISE loads
//! first and the registration events emitted here are not missed.

use vise_bridge::{GenericViseMod, ViseBridgeSpec};

struct BriansMarinaSpec;

impl ViseBridgeSpec for BriansMarinaSpec {
    const NAME: &'static str = "brians-marina";
}

pengvin_mod::declare_mod!(GenericViseMod<BriansMarinaSpec>);