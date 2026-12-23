# Brian's Boatworks & Marina — Linux (PengVIn)

A native Ubuntu/Linux remake of the boat-shop / marina mod for GTA VI, running on
[PengVIn](https://github.com/PengVIn) (the Linux mod loader) +
[VISE](https://github.com/letilav0/VISE), game build **1.0.2.1**. Buy a boat from
Brian's catalog, keep a fleet of up to five, recall a hull to the water, store it back
at the marina, respray it in one of 61 colours or three finishes, sell it for 45% of
what it cost, or have Brian repair and refuel the boat you have out.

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
`brians-marina: v0.3.31 loaded ...`.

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

1. Go to **Brian's Boatworks & Marina** (KY_41) — the dock on the west coast. The map blip and the
   interaction prompt (E) are at the **boat ramp**, just south-west of the hoist.
2. Press the prompt to open Brian's menu. The boat you have **out** leads the list (her row only
   appears while one is out), and picking a boat, colour or finish applies it right away — no
   confirmation step. Anything that moves money asks **which account** (Cash / BuckMe) at the
   moment you choose it:
   - **<boat name> (Active)** — the hull you have **out**: her live **bodywork / engine / hull /
     tank** percentages, then **Repair** (damage-scaled — a share of her purchase price) or
     **Refuel** (per gallon, at the game's own Key Lento pump price). Each confirms its price,
     then asks **Cash or BuckMe** — greying out the account you cannot afford — before any money moves.
   - **My fleet** — your boats (up to 5). Each row carries the tap that acts on her: **(get)**
     recalls a stored hull to the water at your **saved spot** (see Known limits), **(store)**
     puts the out one away. Only **one boat is out at a time** — recalling a new one puts the
     current one away first, and Brian refuses if you are still aboard her.
   - **Buy a boat** — browse the 28-boat catalog (paginated). Tapping a boat opens the account
     picker — **Cash** / **BuckMe**, each showing your balance, with whichever you cannot afford
     **greyed out** — and buys from the one you tap. The list only shows hulls you do **not** own
     yet — one of each model — so a sold boat walks back onto it.
   - **Sell a boat** — sell a *stored* boat for **45%** of what it cost. Tapping a boat asks where
     the income lands — **Cash** or **BuckMe** (both always offered; selling needs no balance).
   - **Respray** — **Paint a boat** in one of 61 colours or change its **finish** (gloss,
     metallic, matte metallic — free, like the original's shop).
   - **About** — version and credits.
3. A recalled hull lands afloat at your saved water spot; board it and drive/sail off.

Owned boats are marked **mission entities**, so the game keeps them instead of despawning
them. If a boat you have out is destroyed or sunk, it automatically returns to storage and
can be recalled again.

## How it works

- `scripts/brians_marina.luau` is the whole gameplay mod (VISE Luau): catalog, the
  buy/sell economy, the respray/paint shop, fleet persistence, the recall/store spawn state
  machine, and the map blip + prompt.
- `pengvin/brians-marina/` is the bridge: a small Rust `.so` + `mod.toml` that tells VISE
  to stage and run the script. No gameplay logic lives there.
- **Spawning** follows the proven VISE path used by the leonida-patrol mod:
  `REQUEST_MODEL` → `HAS_MODEL_LOADED` → `VISE::_CREATE_VEHICLE` (retry while the queue is
  busy) → find the hull via `PED::GET_PED_NEARBY_VEHICLES` enumeration → mark it a mission
  entity.
- **Money** uses `VISE::_ADD_CASH` against the game's two currency pathsets — the wallet
  (pocket cash) and the **BuckMe** bank account — the same cash path the wardrobe/bank mods
  use. **Every transaction that moves money asks which account, at that moment**: buying (and
  repairs/refuels) opens a picker showing each balance and **greys out the account you cannot
  afford**; selling asks where the income lands (both always offered). A service refund always
  goes back to the account the charge came from.
  (`PED::SET_PED_MONEY` reads a separate carried-cash field that stays 0 in this build.)
- **Respray/paint** uses the game's equipment/mod-item system (the original's approach),
  not vehicle presets: each of 61 named swatches is six item hashes fitted to the boat's
  six paint slots (remove the old item, fit the new). Fitting is asynchronous, so the shop
  verifies each colour with a short polling job before reporting it. The choice is stored
  per boat and re-applied on recall. (This build has no vehicle-colour natives at all.)
- **Finish** (gloss / metallic / matte metallic) is the original's separate five-type-channel
  layer; the 2026-12-22 scan proved each channel's three type items share one slot on this
  build and that boats ship wearing gloss. Changing a type can strip the paired colour on
  channel one — the original mod kept the layer read-only for exactly that reason — so a
  finish change runs as one verified job: swap the type items, wait for them to settle,
  re-fit the colour the boat was wearing, verify both, and if the colour does not come back
  the original type items go back on and the record rolls back. Finishes are stored per boat
  and re-applied on recall.
- **Repair & refuel** live under one **Active boat** menu item. Both confirm their price, then
  ask which account to charge (**Cash**/**BuckMe** picker, same grey-out as buying), then verify
  over the following seconds (the health/fuel setters land through the game's ECS queue, not
  instantly), refunding the account charged if the hull never improves. **Repair** costs
  the worse of body/engine shortfall × purchase price × `REPAIR_RATE`, then restores health via
  `SET_VEHICLE_FIXED` + the two health setters (this build reports vehicle health as normalized
  0.0–1.0 floats).
  **Refuel** costs the gallons she is short × $4.29 — the game's own Key Lento pump price —
  with the fuel fraction read from `_GET_VEHICLE_PETROL_CAPACITY_AND_LEVEL` (level/capacity
  summed over her tanks; the old `GET_VEHICLE_PETROL_TANK_HEALTH` is tank *damage*, not level,
  and read 100% on a half-empty tank) and the fill fired through `_SET_PETROL_LEVEL_FRACTION`.
  That probe now reads real tank levels in the field, so the per-gallon price stands; a flat
  `FULL_TANK_FEE` only covers a hull whose capacity cannot be read. A `LOG_TELEMETRY` logger
  writes tank/body/engine + entity health + distance to `vise.log` every 10 s while a boat is
  out, so the prices can be tuned from real play.
- **Store** verifies the hull is really gone: the game never deletes a *mission entity*
  (the same marking that keeps your boat from despawning), so a hull that survives the
  delete chain is hidden under the map — out of sight and collision — rather than left
  standing. The fleet record keeps the hull until it is proven gone or hidden.
- **Persistence**: the fleet lives in `vise.storage` (the mod's own key-value store), not
  in your save. This mod **never touches your save files**.
- **Map blip**: the marina gets a **sailboat icon the mod bakes itself** (this build ships no
  boat/dock sprite — the original's dock hash drew a placeholder box), expanded into a custom
  sprite + blip style with a verified stock sprite as the fallback.
- **Notices**: outcomes arrive as the game's **compact toast notices** when the native bridge
  (`vise.gameui`) is present, and go to `vise.log` only when it is not — nothing blocks the
  screen.

## Settings (top of `scripts/brians_marina.luau`)

- `ENABLED`: `false` switches the mod off.
- `CATALOG`: the 28 boats (model hash, name, price).
- `MAX_FLEET` (5), `PAGE_SIZE` (10), `RESALE_PERCENT` (45), `PROMPT_RANGE`, the marina
  coordinates, the boat-ramp prompt spot (`PROMPT_X/Y`), and the recall **water spot**
  (`RECALL_X/Y/Z` — where recalled hulls materialise).
- Service prices: `FUEL_PRICE_PER_GALLON` ($4.29 — GTA VI's own Key Lento regular price;
  Rockstar says pump prices do not fluctuate), `REPAIR_RATE` (share of the hull's purchase
  price a 100%-damaged boat costs to mend), `FULL_TANK_FEE` (fill-up fallback for a hull whose
  capacity probe cannot be read), `CAPACITY_IS_LITERS` (unit switch for the probe), and the
  `LOG_TELEMETRY` calibration logger (`TELEMETRY_EVERY` seconds).
- The payment account (cash or BuckMe) is not a constant — every transaction that moves money
  (buy, sell, repair, refuel) asks which account to use at that moment, via a picker that greys
  out an account you cannot afford (selling offers both, since it needs no balance).

## Known limits

- Made for VISE on GTA VI **1.0.2.1**; other builds may use different native hashes or
  signatures.
- This VISE build lacks `VISE::_SET_TEXT_LABEL`, so menu words are served via
  `vise.gameui.text_set` under our own hashes (the bank-heist pattern), and the prompt
  renders as a bare button marker.
- `vise.gameui.save_get/save_set` are `unavailable` in this build, so the fleet uses
  `vise.storage` instead.
- A recalled boat spawns at your **saved water spot** (`RECALL_X/Y/Z` at the top of the
  script — a fixed spot you marked by standing in the water there, read back from the mod's
  own position log). The game only streams vehicles in near the player, so this works when
  you recall **from near that spot**; a recall from far away may never surface her. An
  `IS_ENTITY_IN_WATER` check plus fallback spots around the saved spot keep her off the dock
  and off land.
- Respray covers **paint + finish** only. No livery/gear/interior shops, no phone app or dockmaster
  NPC (the original's NMVI UI has no Linux version); the scope is the core marina:
  buy / fleet / recall / store / respray / sell / repair / refuel.
- Only the **marina** is marked on the map; a recalled boat carries no blip of her own. This
  build ships no boat blip sprite to borrow, and no native reads one back, so there is no
  boat tag to show.

No game files are included.

## Credits & license

- Boat catalog and economy inspired by **Brian's Boatworks & Marina** by **sjackp**
  (© 2026, all rights reserved). That mod is Windows-only; this is an independent Linux
  remake. No code is copied — only game/economy facts (model hashes, names, prices,
  coordinates, the 45% resale rate, the fleet cap, the 61-colour paint palette, and the
  finish type-channel item hashes).
  See `data/boat_catalog.txt` for the provenance of the catalog data.
- [VISE](https://github.com/letilav0/VISE) by letilav0, and the
  [PengVIn](https://github.com/PengVIn) mod loader.
- Spawn/persistence patterns studied from open mods in the PengVIn mod-browser
  (leonida-patrol, bank-heist, wardrobe_shop), and the "the game keeps mission entities —
  hide them under the map" store pattern from **vise-trailer**.
- This code: **GNU GPL v3.0 or later** (see `LICENSE`) — the same license as the
  `vise-bridge` crate this package links against.