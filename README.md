# Brian's Boatworks & Marina — Linux (PengVIn)

A native Ubuntu/Linux remake of the boat-shop / marina mod for GTA VI, running on
[PengVIn](https://github.com/PengVIn) (the Linux mod loader) +
[VISE](https://github.com/letilav0/VISE), game build **1.0.2.1**. Buy a boat from
Brian's catalog, keep a fleet of up to five, recall a hull to your side, store it back
at the marina, and sell it for 45% of what it cost.

This is an **independent implementation** — 100% original Luau + Rust code. The boat
catalog (model hashes, names, prices), marina coordinates, the 45% resale rate and the
fleet-of-5 cap are carried over from the original mod as game/economy *facts* (see
Credits); no code was copied from it.

## Requirements

- Ubuntu (or similar) with [PengVIn](https://github.com/PengVIn) installed.
- GTA VI build **1.0.2.1** and [VISE](https://github.com/letilav0/VISE) (the
  native/Luau runtime PengVIn uses).
- VISE's `scripts/lib/game_ui.luau` (VISE ships it) — needed for the map blip and the
  menus. Without it the script logs a warning and stays quiet.

## Install

The repo bundles a prebuilt bridge (`pengvin/brians-marina/libbrians_marina.so`). Copy
the package and the script into PengVIn's mods folder:

```sh
mkdir -p ~/.local/share/PengVIn/mods/brians-marina
cp pengvin/brians-marina/{mod.toml,libbrians_marina.so} ~/.local/share/PengVIn/mods/brians-marina/
cp -r scripts ~/.local/share/PengVIn/mods/brians-marina/
```

Make sure VISE is installed and enabled (`vise = true` in
`~/.local/share/PengVIn/mods/.pengvin/state.toml`) and that this mod is enabled
(`brians-marina = true` there, or rely on `enabled = true` in its `mod.toml`). Start the
game: VISE logs `staged Luau scripts from .../brians-marina/scripts`, followed by
`brians-marina: v0.1.0 loaded ...`.

### Rebuilding the bridge (optional)

`libbrians_marina.so` is a tiny bridge-only package — no native gameplay code, the same
shape as Jason's House. It just tells VISE where the script folder is. To rebuild it you
need `sdk/pengvin-mod` and `vise-bridge` next to the package (as in a PengVIn
`mod-browser/source` checkout) and the pinned Rust toolchain (1.100.x):

```sh
cd pengvin/brians-marina
cargo build --profile quick   # -> target/quick/libbrians_marina.so
```

See `pengvin/brians-marina/README.md` for the details.

## Using it

1. Go to **Brian's Boatworks & Marina** — the dock on the west coast (map blip: a dock
   icon). An interaction prompt appears near the hoist.
2. Press the prompt to open Brian's menu:
   - **Buy a boat** — browse the 28-boat catalog (paginated) and purchase with cash from
     your wallet.
   - **My fleet** — your boats (up to 5). Recall one (it appears right next to you) or
     store it back at the marina.
   - **Sell a boat** — sell a *stored* boat for **45%** of what it cost.
   - **About** — version and credits.
3. A recalled hull is dropped right next to your character; board it and drive/sail off.

Owned boats are marked **mission entities**, so the game keeps them instead of despawning
them. If a boat you have out is destroyed or sunk, it automatically returns to storage and
can be recalled again.

## How it works

- `scripts/brians_marina.luau` is the whole gameplay mod (VISE Luau): catalog, the
  buy/sell economy, fleet persistence, the recall/store spawn state machine, and the map
  blip + prompt.
- `pengvin/brians-marina/` is the bridge: a small Rust `.so` + `mod.toml` that tells VISE
  to stage and run the script. No gameplay logic lives there.
- **Spawning** follows the proven VISE path used by the leonida-patrol mod:
  `REQUEST_MODEL` → `HAS_MODEL_LOADED` → `VISE::_CREATE_VEHICLE` (retry while the queue is
  busy) → find the hull via `PED::GET_PED_NEARBY_VEHICLES` enumeration → mark it a mission
  entity.
- **Money** uses `VISE::_ADD_CASH` (the wallet pathset) — the same cash path the
  wardrobe/bank mods use. (`PED::SET_PED_MONEY` reads a separate carried-cash field that
  stays 0 in this build.)
- **Persistence**: the fleet lives in `vise.storage` (the mod's own key-value store), not
  in your save. This mod **never touches your save files**.

## Settings (top of `scripts/brians_marina.luau`)

- `ENABLED`: `false` switches the mod off.
- `CATALOG`: the 28 boats (model hash, name, price).
- `MAX_FLEET` (5), `RESALE_PERCENT` (45), `PROMPT_RANGE`, and the marina coordinates.

## Known limits

- Made for VISE on GTA VI **1.0.2.1**; other builds may use different native hashes or
  signatures.
- This VISE build lacks `VISE::_SET_TEXT_LABEL`, so menu words are served via
  `vise.gameui.text_set` under our own hashes (the bank-heist pattern), and the prompt
  renders as a bare button marker.
- `vise.gameui.save_get/save_set` are `unavailable` in this build, so the fleet uses
  `vise.storage` instead.
- A recalled boat spawns **next to the player**, not at a fixed slip or a distant saved
  spot — the game only streams vehicles in near the player, so anything farther never
  materialises. To bring a boat "somewhere", stand there and recall it.
- No phone app, customization shops or dockmaster NPC (the original's NMVI UI has no Linux
  version); the scope is the core marina: buy / fleet / recall / store / sell.

No game files are included.

## Credits & license

- Boat catalog and economy inspired by **Brian's Boatworks & Marina** by **sjackp**
  (© 2026, all rights reserved). That mod is Windows-only; this is an independent Linux
  remake. No code is copied — only game/economy facts (model hashes, names, prices,
  coordinates, the 45% resale rate, the fleet cap). See `data/boat_catalog.txt` for the
  provenance of the catalog data.
- [VISE](https://github.com/letilav0/VISE) by letilav0, and the
  [PengVIn](https://github.com/PengVIn) mod loader.
- Spawn/persistence patterns studied from open mods in the PengVIn mod-browser
  (leonida-patrol, bank-heist, wardrobe_shop).
- This code: **GNU GPL v3.0 or later** (see `LICENSE`) — the same license as the
  `vise-bridge` crate this package links against.