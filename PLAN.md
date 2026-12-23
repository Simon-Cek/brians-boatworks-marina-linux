# Brian's Boatworks & Marina — Linux Remake

**Plan / scope document** — review before any code is written.

| | |
|---|---|
| Repo | https://github.com/Simon-Cek/brians-boatworks-marina-linux |
| Original | https://github.com/sjackp/brians-boatworks-marina (Windows-only DLL + ViceHook plugin + NMVI UI) |
| Target | PengVIn on Ubuntu, GTA VI Xbox 1.0.2.1 (`gameBuild 1794606036`) |
| Approach | **New Linux-native mod** (VISE Luau script + PengVIn package), not a port |
| Status | **Core complete + respray + finishes.** M1–M5 done (v0.1.0); M6 added the respray/paint shop and the field-test fixes (v0.2.4); M7 moved the prompt/blip to the boat ramp and the recall to the player's saved water spot (v0.2.5); M8 added paint finishes with verified swap + auto colour restore behind a Colour/Finish picker (v0.2.6); v0.2.7 replaced the screen-blocking hint banner with compact toast notices (log-only when no native bridge). M1–M8 verified in game. |

---

## 1. Why a remake, not a port

The original is a Windows DLL whose shop **and** phone UI are built on **NMVI**
(NativeUI VI), a UI framework that:

- has **no Linux version** anywhere in the PengVIn ecosystem (verified: no NMVI
  source, binary, or port in the mod tree or on the system), and
- is **not included in the original repo** (only its `nmvi.h` API surface is
  consumed by the mod).

There is nothing to build against, so a 1:1 port is impossible. Everything
*else* the mod does — game natives, boat spawning, money, persistence, map
icons — is reachable on Linux through VISE, which is the proven mod pattern on
this setup (Jason's House uses exactly it).

**Decision (agreed 2026-12-22):** build a new mod that reproduces the *core
marina experience* the way Linux mods here actually work.

## 2. What the original does (mechanics to reproduce)

- A shop at **Brian's Boat Works and Marina, KY_41** — hoist at
  `{-2545.92, -5793.084, 2.2545}` (from `src/PersonalVessel.cpp`).
- Buy boats from a catalog of real boat models at set prices
  (`src/BoatCatalog.inc`: 28 standard boats + 18 unique-preset variants).
- Own a **fleet of up to 5 boats** (`maxVessels = 5`, `src/FleetRecord.h`),
  each either *active* (in the world) or *stored*.
- **Recall** a stored boat (spawns it for use) and **store** an active one
  again.
- **Sell** boats back for **45% of purchase price** (`src/Resale.h`:
  `price*45/100`).
- Map blip at the marina (dock sprite `0x7d52716d`), context prompts,
  phone app, customization shops (paint/livery/gear/interior), dockmaster NPC,
  ViceHook integration.

## 3. Scope

### In scope — "Core marina" (approved 2026-12-22)

1. **Map blip** at the marina (dock-style icon, text "Brian's Boatworks").
2. **Interaction prompt** near the hoist/dock → opens the marina menu
   (VISE `GameUI.prompt_at` + `GameUI.menu`, the game's own list-menu native —
   no extra UI dependency).
3. **Boat catalog** — the 28 standard boats from the original catalog: real
   model hashes, real display names, real prices. Menu paginates (the game
   list menu holds 12 rows), with a "next page" flow.
4. **Buy / register** — deducts cash (`PED::SET_PED_MONEY`), refuses when
   funds are short, adds to fleet, confirms via hint.
5. **Fleet management** — list owned boats with state (active/stored), max 5.
6. **Recall** — spawn the chosen boat **right next to the player** using
   `VISE::_CREATE_VEHICLE` (VISE's synchronous spawn hook; proven by the
   leonida-patrol mod), mark it a mission entity so the game keeps it, retry
   while the spawn queue is busy. *Finding the hull:* `GET_CLOSEST_VEHICLE`
   proved unreliable in this build, so boats are located via leonida's
   `PED::GET_PED_NEARBY_VEHICLES` enumeration — snapshot the vehicles already
   out, then adopt the new matching hull. *Why next to the player:* the game
   only streams vehicles in near the player, so a distant spawn point (the
   marina slip, or a saved "last position") never materialises — leonida's
   showroom works because its spot is where the player stands. To bring a boat
   "somewhere", stand there and recall it.
7. **Store** — near the marina with one of your boats nearby (or in it):
   delete the entity, keep the record as *stored*.
8. **Sell** — sell a stored boat for 45% of what it cost; confirmation flow.
9. **Persistence** — fleet stored in `vise.storage`, the mod's own key-value
   store (leonida/body_prop pattern). *Revision after M2 testing:* the plan
   originally said the player's save via `vise.gameui.save_get/save_set`, but
   that bridge is `unavailable` in the installed VISE build; `vise.storage`
   persists across sessions and is also where the original mod kept boat data
   (files under `%LOCALAPPDATA%`, not the save file). Save files are never
   touched directly either way.
10. **Safety** — only acts in free roam near the marina; cleans up its own
    entities on mod unload; idempotent reloads.

### Out of scope (documented, possible later rounds)

- NMVI shop/phone UI (impossible on Linux). Livery/gear/interior customization
  shops. (**Paint/respray** moved in scope in M6 — see below.)
- The 18 unique-preset variants (would need `_APPLY_VEHICLE_PRESET_BY_HASH`
  per variant — feasible later as a stretch).
- Dockmaster NPC + schedules, phone app icon, VISE pause-menu entry.
- The original's stock/bank sale databinding (`SaleBank.h` routes sale income
  through the game's checking/stash system) — we use direct cash instead.
- ViceHook plugin integration, DualSense/haptics.

## 4. Verified foundations (why this is feasible)

Everything below was verified on this machine against the installed VISE and
the original source:

| Fact | Evidence |
|---|---|
| All 20 natives the original requires exist in VISE's 1.0.2.1 profile | hash-vs-`natives.1.0.2.1.json` match: 20/20 |
| Boat/vehicle native coverage is deep | 699 `VEHICLE::`, 878 `PED::`, 382 `ENTITY::`, 120 `STREAMING::` natives |
| Synchronous vehicle spawn exists | `VISE::_CREATE_VEHICLE` `"u64,v3,f32->i32"` (model, coords, heading **radians**; returns 0 = queue busy → retry, 1 = spawned) — used by leonida-patrol showroom |
| Named natives present | `IS_THIS_MODEL_A_BOAT`, `REQUEST_MODEL`, `HAS_MODEL_LOADED`, `GET_MODEL_DIMENSIONS`, `SET_ENTITY_AS_MISSION_ENTITY`, `DELETE_ENTITY`, `SET_VEHICLE_DOORS_LOCKED`, … |
| Menu / prompt / blip APIs | `GameUI.menu` (≤12 rows, `on_select`), `GameUI.prompt_at`, `GameUI.map.blip/style` — all in installed `game_ui.luau`; blips proven by Jason's House |
| Per-save persistence | `vise.gameui.save_get/save_set` with generation counter — proven by Jason's House wardrobe (save v302→v303) |
| Money | `PED::GET_PED_MONEY` / `PED::SET_PED_MONEY` in profile |
| Entity delete chain | leonida `V.delete_entity`: `DELETE_VEHICLE` → `DELETE_ENTITY` → `_DELETE_ENTITY_DEFERRED` |
| Marina location + economy numbers | original source: hoist coords, 45% resale, fleet cap 5, full price catalog |
| Mod packaging | `GenericViseMod` bridge pattern (mod.toml + tiny `.so` that only registers `scripts/` with VISE) — exactly how Jason's House is installed and enabled |

## 5. Architecture

```
brians_marina.luau  (single script, ~500-700 lines)
├── catalog         -- 28 boats: { model hash, name, price } (converted from BoatCatalog.inc)
├── state machine   -- menu: root → buy(page) → fleet → recall/store/sell
├── tick loop       -- distance-to-marina → prompt on/off; spawn-queue phases
│                      (request → find → settle → ready, leonida pattern)
├── fleet store     -- vise.storage key-value ("fleet", { v = 1, boats = {...} })
├── menu text       -- vise.gameui.text_set under joaat("marina_"..words) hashes;
│                      menu rows are the hashes (this VISE lacks VISE::_SET_TEXT_LABEL)
└── money helpers   -- get/deduct/credit + insufficient-funds guard
```

- **No native code of its own**: the PengVIn package is the same
  bridge-only pattern as `jasons-house` (`mod.toml` + `lib<id>.so` whose only
  job is registering `scripts/` with VISE).
- **No save-file surgery**: everything goes through `vise.gameui.save_get/set`.
- Live-reloadable: VISE reloads scripts on change; `vise.log` for diagnostics.

### Fleet data format (vise.storage, one record)

```
key:   "fleet"
value: { v = 1, boats = { { model = "0x..", price = n, state = "s"|"a" }, ... } }
```

Versioned; unknown shapes are ignored, never overwrite foreign data. Active
boats are reconstructed by matching world entities by model on load (decided
in M3); everything starts `stored`.

## 6. Repository layout

```
brians-boatworks-marina-linux/
├── PLAN.md                  ← this file
├── README.md                ← install, controls, credits
├── LICENSE                  ← GPL-3.0-or-later (our code); see §9 credits note
├── scripts/
│   └── brians_marina.luau   ← the mod
├── pengvin/
│   └── brians-marina/      ← the installable PengVIn package:
│       ├── mod.toml        ← mod manifest (enabled = true)
│       ├── libbrians_marina.so  ← prebuilt bridge (bundled so the repo installs as-is)
│       ├── Cargo.toml      ← path deps ../sdk/pengvin-mod + ../vise-bridge, toolchain 1.100.1
│       ├── src/lib.rs      ← GenericViseMod bridge (copied pattern from jasons-house)
│       └── README.md       ← package-level install/build notes
└── data/
    └── boat_catalog.txt     ← converted source data + provenance note
```

Mod id: `brians-marina` (package dir name rules: no dots/slashes).

## 7. Milestones

Each milestone ends with **you testing in game** — I can't run the game, and
VISE's live reload + `vise.log` make the fix loop fast.

| # | Milestone | You verify in game |
|---|---|---|
| M0 | Plan approved; repo created | — |
| M1 | **Skeleton**: package builds, installs, enables; blip at marina; prompt near hoist; menu opens with placeholder | blip visible on map; prompt appears at the marina; menu opens |
| M2 | **Catalog + buy**: paginated catalog, purchase flow, cash deduction (`VISE::_ADD_CASH`), fleet persisted in `vise.storage` | ✅ **verified in game** — buy a boat; money decreases; quit + reload → fleet still owned |
| M3 | **Recall + store**: spawn state machine, mission-entity, store flow, cap 5 | ✅ **verified in game** — recall brings the boat out right next to the player; board it; store it. Hulls are found via `GET_PED_NEARBY_VEHICLES` enumeration; the spawn is next to the player because distant coords never stream in. |
| M4 | **Sell + polish**: sell at 45%, hints everywhere, edge cases (boat destroyed while active, mod unload cleanup) | ✅ **verified in game** — sell a stored boat → +45% refund; destroyed boats return to storage; unload cleans up prompt/blip |
| M5 | **Docs**: README (install/controls/credits), LICENSE, catalog provenance, tag v0.1.0 | ✅ **done** — README + LICENSE + `data/boat_catalog.txt`; tagged `v0.1.0` (no in-game test needed) |
| M6 | **Respray shop + field-test fixes** (post-v0.1.0): 61-colour paint shop via the equipment/mod-item system; recall lands the hull in **water** (marina slip, or beside the player with afloat verification); paint applied **asynchronously** with a verify job; store **verifies** the delete and hides the hull under the map when the game keeps it (mission entities are never deleted) | ✅ **verified in game** — recall lands afloat; live + stored respray both take; store puts the boat away quickly. Released as **v0.2.4** |
| M7 | **Boat ramp + saved water spot** (post-v0.2.4): prompt + blip moved to the boat ramp SW of the hoist (the spot the player marked; z ground-snapped at runtime); recall now spawns the hull at the player's **saved water spot** (`RECALL_X/Y/Z`, the character position read back from the mod's own position log) after direction-aware spawning (ped forward vector, then gameplay camera) kept landing the hull off to the right in this build | ✅ **verified in game** — prompt/blip at the ramp; recall surfaces the hull at the saved spot, afloat. Released as **v0.2.5** |
| M8 | **Paint finishes** (post-v0.2.5): a two-step respray picker — after picking a boat, **Colour** (61 swatches) or **Finish** (gloss / metallic / matte metallic), each with its own list. Finish is the original's separate five-type-channel layer. The 2026-12-22 read-only scan proved each channel's three type items share one slot on this build (`C22B0BD3 / 1FD596CB / DD9E4400 / 6791DBB5 / FD5446D9`) and that boats ship wearing gloss on ch1–3; it also proved `_IS_MOD_INSTALLED_ON_VEHICLE` answers "is the slot occupied", not "is this item fitted". Because changing a type can strip the paired colour on channel one (the original kept the layer read-only for that reason), a finish change is one phased job: swap the type items → settle → re-fit the colour the boat was wearing → verify both → auto-rollback (original type items back, record rolled back) if the colour does not come back. Finishes persist per boat (`vise.storage` fleet record) and re-apply on recall | ✅ **verified in game** — live + stored finishes take, colour survives the swap, picker confirmed by the player. Released as **v0.2.6** |

**v0.3.0 — one-boat marina rules (built 2026-12-22, pending field test):**
(1) the buy list shows only hulls you don't own — one ownership per model, a
sold boat walks back onto the list (this was the user's backlog request);
(2) a boat that is out gets a map blip pinned to her hull that follows her and
dies with her when stored; (3) only one boat out at a time — recalling a new
one puts the current one away first (refused if the player is still aboard).

**v0.3.1 / v0.3.2 — blip fixes (built 2026-12-22, pending field test):** the
entity-following blip native (`MAP::BLIP_ADD_FOR_ENTITY`) returns no blip on this
build, so the boat blip became a coords blip the tick walks to the hull
(`SET_BLIP_COORDS`, world_nav's pattern). Field test then showed both blips drawing
as placeholder boxes: the original mod's dock sprite hash (`0x7d52716d`) does not
exist here, and a sweep of the verified sprite registry found no boat/dock/marina
icon at all. v0.3.2 bakes a sailboat silhouette into a custom sprite + style of the
mod's own (`GameUI.map.sprite` / `map.style`, the RGBA8-bytes path) and blips with
it; a verified stock sprite is the fallback if the bridge refuses custom sprites.

**v0.3.3 — out-boat blip removed (2026-12-22, at the player's request):** the boat tag
blip is gone for now; the marina's sailboat blip stays. The game's own boat blip (the
white icon that appears after driving) could not be lifted either — no blip native reads
a sprite hash, and a blip handle is a 4-byte resource index, not a memory pointer. If a
boat icon is wanted later, the player describes it and it gets baked like the sailboat.

**v0.3.4 — repair & refuel (built 2026-12-22, pending field test):** two separate root-menu
services, both aimed at the one hull out on the water. **Repair** reads her body + engine
health (this build reports vehicle health as normalized 0.0–1.0 floats — the scale VISE's own
`vehicle_helpers` reads) and puts both back to 1.0 via `SET_VEHICLE_FIXED` + the two health
setters; **Refuel** fills the petrol tank (`SET_VEHICLE_PETROL_TANK_HEALTH`). Each menu shows
the hull's live numbers before the work and logs before → after (plus the engine-running
state). Deliberately two menus + two functions: a price can go on either later (tryBuy's
spend/rollback pattern) without touching the other — free for now, like the shop.

**v0.3.5 — services under one Active boat section (2026-12-22, at the player's request):** the
root menu's separate Repair/Refuel items become a single **Active boat** item. Clicking it shows
the out hull's live hull/engine/tank numbers, then **Repair** and **Refuel** as clean options —
the boat name and the "free" suffix stay out of the option labels. The two actions remain
separate functions, so a price can still go on either later on its own.

**v0.3.6 — priced services (built 2026-12-22, pending field test):** repair & refuel now cost
money, anchored to the game's own economy. **Refuel** = gallons short × $4.29/gal (the Key Lento
regular pump price — Rockstar says prices do not fluctuate; diesel $5.22; ~$4.45 Vice City /
~$3.40 elsewhere player-reported, unverified), the gallons coming from
`_GET_VEHICLE_PETROL_CAPACITY_AND_LEVEL` (capacity + level summed over her tanks; marshalling
`"h,buf,buf->"` mirrors the ground-Z probe and needs one field verification — until then a flat
`FULL_TANK_FEE` stands in, and the probe's raw numbers are logged so gal-vs-litres can be
settled via `CAPACITY_IS_LITERS`). **Repair** = the worse of body/engine shortfall × purchase
price × `REPAIR_RATE` (10%). Both confirm with their price, charge via `spend()`, and refund if
the work does not take. A telemetry logger (tank/body/engine + walked distance every 10 s while
out) feeds vise.log so both prices can be tuned from real play instead of guesswork.

**v0.3.7 — services verify late, not instantly (2026-12-23, field log):** the first paid
repair read the hull back in the same frame — unchanged — and refunded, while the mend
actually landed seconds later (the next telemetry sample showed 100%): the health/fuel
setters go through the game's ECS queue, not the call stack. A service now charges, fires
the setters, and a small tick job (`repairJob`/`refuelJob`) re-reads for up to 15 s —
improvement = the verdict toast, no improvement = the refund, a hull lost mid-service = a
refund too. The same field log also proved damage is real (body/engine fell while driving)
but the tank never left 100% over 123 m — fuel burn still needs longer drives to measure.

**v0.3.8 — the fuel reads were the wrong native (2026-12-23, second field log):** a half-empty
tank read 100% and refuel said "already full" because `GET_VEHICLE_PETROL_TANK_HEALTH` returns
the tank's *damage/health* (1.0 = undamaged), not its fuel level; the fill setter
(`SET_VEHICLE_PETROL_TANK_HEALTH`) had the same confusion — it mends the tank, it does not add
fuel. The fraction now comes from `_GET_VEHICLE_PETROL_CAPACITY_AND_LEVEL` (level/capacity) and
the fill fires `_SET_PETROL_LEVEL_FRACTION(1.0)`. Telemetry also logs entity health/max as a
diagnostic while the body/engine 100%-despite-damage question is open (the getters worked in the
first log — body 87% — so the second session's damage may have landed on a part group they
don't cover).

**v0.3.9 — visual damage survives the mend (2026-12-23, third field log):** refuel works
(probe: capacity=450, level=335.9 — litres; `CAPACITY_IS_LITERS` flips true, the same fill now
quotes ~$129 instead of $489) and the health numbers mend (body 96% → 100%, telemetry confirms),
but the engine cover stayed visually broken: `SET_VEHICLE_FIXED` mends health, not the visual
damage state. Repair now also fires `ENTITY::_RESET_ENTITY_DAMAGE_STATE` (logged so the next
field test shows whether the call took). The entity-health telemetry probe read 0/0 (wrong
signature for vehicles) and is removed.

**v0.3.10 — the engine cover still survived (2026-12-23, fourth field log):**
`_RESET_ENTITY_DAMAGE_STATE` fired ok but the visual damage persisted. Repair now also fires
`VEHICLE::_FORCE_VEHICLE_DOORS_CLOSED` (the bonnet is script door 4) and logs a diagnostic
readback — permanent deformation value, per-door broken state (0..5), body/engine part-group
damage (0x7570E9F7 / 0xC647B0E0) — so the next log pinpoints what is still wrong and which
native to aim at it.

**v0.3.11 — collision damage is an invisible second layer (2026-12-23, v0.3.10 session):**
the diagnostics cracked it open. Shooting the engine dropped `eng_pg` to 0.849 and the mend
fixed it (`deform=0`, no broken doors — bullet damage lives in part-group health). But a wall
crash bent the engine cover while body/engine read 100% — collision damage is *mesh
deformation*, which the health getters never see, so the health-only gate refused the job
("already in top shape"). Repair now also reads `_GET_VEHICLE_PERMANENT_DEFORMATION`, gates on
both layers, charges a flat `DEFORM_REPAIR_FEE` ($75, until the raw value's scale is known)
for deform-only mends, fires `_SET_VEHICLE_DEFORMATION_SCALE(0.0)` to snap panels back, and the
verify job counts a deform drop as a mend too.

**v0.3.12 — a bodywork indicator (2026-12-23, at the player's request):** the Active boat
menu's header line now ends in "- bodywork ok" or the raw deformation value when the hull is
bent, and every telemetry line logs the raw deform value too — free calibration data for the
unknown scale, so it can later become a proper percentage and a proportional repair price.
v0.3.13 reordered that header at the player's request: boat name - bodywork - engine - hull - tank.

**v0.3.14 — the engine cover lives in a third invisible layer (2026-12-23, v0.3.13 session):**
a wall crash bent the cover while health read 100% AND permanent deformation read 0 — the
indicator said "ok" and the gate refused the job. The cover is tracked by the door/panel broken
state (`_IS_VEHICLE_DOOR_BROKEN`; the bonnet is script door 4), which neither health nor
deformation sees. The indicator now reads "bent" when a door is broken, the gate accepts broken
panels, the mend fires `_REPAIR_VEHICLE_PART` per broken door (part-index signature is a guess,
pcall-wrapped + logged), and the verify job counts a cleared door as a mend. Telemetry logs
`doors[..]` every sample.

**v0.3.15 — the cover damage is invisible to all three detectors (2026-12-23, v0.3.14 session):**
a repair ran with `doors0=[]` and `deform0=0` (it only fixed engine health), yet the engine cover
stayed bent — so the damage lives in the part-damage system, which health, permanent deformation
and broken-doors never see. The mend now also fires `_SET_CLEAR_VEHICLE_DAMAGE` (a comprehensive
clear, signature a guess), and a `readPartProbes()` block logs the part-layer signals — broken-off
part count, body/engine damage levels, engine part-group relative damage total — in the repair log
AND every telemetry sample, so the next field test shows which signal tracks the cover and can
drive the indicator + gate next round.

**v0.3.16 — the gate was the blocker (2026-12-23, v0.3.15 session):** a repair was refused
silently ("already in top shape") because every detector read clean on a visibly bent cover — so
the comprehensive mend, including `_SET_CLEAR_VEHICLE_DAMAGE`, never even fired. The gate now
defers to the player: any repair request proceeds; no detectable health damage = a flat-fee
bodywork service. A bodywork-only job verifies by "the boat survived" (the cover's damage and its
mend are both invisible to every detector, so there is no improvement to measure) instead of the
improvement check that would always refund it.

**v0.3.17 — repair-as-rebuild (REVERTED, 2026-12-23):** a repair respawned a fresh hull instead of
mending the old one. Rejected on two counts: it *replaced* the boat rather than repairing it (the
old hull was sent away), and it was buggy — the find phase latched onto a *damaged* hull, so the
"rebuilt" boat came back at engine 99% (health never reset). Backed out; the in-place mend returns.

**v0.3.18 — the per-part damage experiment (2026-12-23):** the cover's damage reads 0 through every
*group*-level signal (health, deformation, door state, part-group damage totals), so a repair now
also probes the *per-part* layer the group getters never touch: `_ARE_ALL_VEHICLE_PARTS_INTACT_IN_GROUP`
(a boolean detector per group) and a `_GET_VEHICLE_PART_RAW_DAMAGE` sweep over part indices 0..15,
then fires the per-part setters (`_SET_VEHICLE_PART_GROUP_DAMAGE[_STATE]`, `_SET_VEHICLE_PART_DAMAGE[_STATE]`,
signatures guessed) and re-reads. One field test shows whether any per-part signal sees or mends the
cover; every call is pcall'd and logged (ERR/? on a wrong guess). If nothing moves, the cover is a
genuine limitation of this build and we say so.

**v0.3.19 — menu-routing diagnostic (2026-12-23):** field report — tapping *Active boat* showed a
list of boats the player does not own, which is exactly the **buy** menu's content (catalog minus
owned hulls), not what `openActiveBoatMenu` can render (one status line + Repair/Refuel/Back). The
routing (`index 5 -> openActiveBoatMenu`) is correct and unchanged since v0.3.16, so `openList` now
logs which menu opens (its row words) and which row index is picked. One session separates a mis-tap
from a highlight desync in the Luau list menu. Temporary; removed once routing is confirmed.

**VISE library patch — list-menu navigation (2026-12-23):** the shared `list_menu_helpers.luau`
(the backend `GameUI.menu` uses) read only the `INPUT_GAME_MENU_*` control family for
up/down/accept/cancel. This build does not keep that family mapped outside the game's own menus,
so the d-pad never registered and **every pick returned row 1** — any menu item opened "Buy a
boat." The mod's routing was always correct; the v0.3.19 field log proved it (every
`menu: picked row 1`). Patched the library to read the **three control families** (game menu /
script pad / frontend) the way `ui_kit_game.luau` does; the first hash of each button is still the
original `GAME_MENU` control, then the proven three-family ids. Applied to both copies of the lib
(`mods/vise/scripts/lib` + `mods/.pengvin/data/vise/scripts/lib`, now md5 `dffc535`); the diff is
kept at `vise-list_menu_helpers.navigation.patch`, originals at
`/tmp/opencode/vise-list-menu-backup/` (md5 `ea1f39f`). Worth reporting upstream to VISE — any mod
using `GameUI.menu` hits this.

**Menu navigation fix — verified in the field (2026-12-23):** after the library patch the log shows
picks matching the highlighted row (`picked row 5 (Active boat)`, `picked row 3 (Refuel)`,
`picked row 2 (Repair)`), so buy/sell/fleet/recall/repair all navigate correctly now.

**Engine cover (bonnet) collision damage — known limitation, closed (2026-12-23):** the repair
service fixes everything this build exposes. Field log: "mended - damage 3% -> 0%, deform 0.033 ->
0, doors [] -> []", and the header then reads "bodywork ok - engine 100% - hull 100% - tank 100%".
But the cover's *visual* collision bend is invisible to every damage layer — body/engine health,
`_GET_VEHICLE_PERMANENT_DEFORMATION`, `_IS_VEHICLE_DOOR_BROKEN`, the part-group damage totals, and
the v0.3.18 per-part sweep (log: `raw0[]`/`raw1[]` empty; the group damage setters fire but
`intact` stays false and nothing visible changes). No 1.0.2.1 native reads or mends it, so it stays
a cosmetic limitation. The player chose to stop pursuing it after extensive iteration; the repair
service remains as-is and works for all measurable damage.

**v0.3.20 — cleanup (2026-12-23):** the temporary debugging aids from the engine-cover hunt are
removed: the v0.3.19 menu-routing diagnostic (`openList` open/picked logging), the v0.3.18 per-part
damage experiment, and the v0.3.15 `readPartProbes()` signal sweep (repair log + telemetry).
Behaviour is unchanged — buy/sell/fleet/recall/refuel/repair are exactly as field-verified.

**v0.3.21 — root-menu redesign (2026-12-23):** the boat that is out leads the menu as
"<boat name> (Active)" and only appears while a boat is really out (the dead-end "No boat is out"
tap is gone); order is Active / My fleet / Buy / Sell / Respray / About. Routing became
action-tagged instead of index-based so the conditional first row can't shift the items below it.
The Active-boat submenu drops the boat name from its status line (it lives in the root label now).

**v0.3.22 — UI tweaks (2026-12-23):** the Active-boat bodywork readout is now a percentage like the
other vitals (100% clean, falling with permanent deformation; the old "ok"/"bent"/decimal states are
gone — a boat never flags a broken door, so that branch was dead). A recall raises a single toast
("Brian is bringing out the X..."); the landing confirmation is dropped.

**v0.3.23 — hotfix: E-prompt menu opens again (2026-12-23):** the v0.3.21 redesign made `openRoot`
call `outBoatIndex()`, but that helper is defined further down the file — in Luau a name that is not
a local at the call site resolves to a nil global, so `openRoot` crashed (`attempt to call a nil
value`) before `openList` could draw anything, and the menu never appeared. `outBoatIndex` is now
forward-declared next to `openActiveBoatMenu` (the pattern already used for it) and assigned below.

**v0.3.24 — My fleet one tap shallower (2026-12-23):** each boat row now reads "<name> (get)" in
storage or "<name> (store)" out on the water, and tapping the row does that action immediately — the
pick-a-boat-then-pick-get/store submenu is gone. The row drops its price/state text (the get/store
label carries the state).

**v0.3.25 — TEMP diagnostic (2026-12-23):** field report said every root-menu row opened the
Active-boat menu (every pick landing on row 1, the `(Active)` row, now that a boat is out). The root
and fleet callbacks logged the index/action the list menu returns + the rows as drawn, to tell a
stuck highlight (VISE list menu) from bad routing. **Outcome:** the logged picks varied correctly
(row 1 → active, 2 → fleet, 5 → respray, each opening its own menu) — routing is sound, and the
report was a transient highlight blip, not a code bug.

**v0.3.26 — diagnostic out + README refresh (2026-12-23):** the v0.3.25 pick-index diagnostic is
out (it proved its worth). READMEs refreshed to the current menu: Active-first order with
`<boat name> (Active)`, bodywork/engine/hull/tank percentages, one-tap `(get)`/`(store)` My fleet;
and the refuel-pricing text corrected (the capacity probe is field-verified — per-gallon price is
live, `FULL_TANK_FEE` is only the fallback).

**v0.3.27 — one less tap across the shop menus (2026-12-23):** buying, selling, and picking a
respray colour or a finish now apply on tap — the "Buy/Sell/Respray/Put … ?" confirm step is gone
(the price was already on the row). Repair and refuel still confirm their price. Every action keeps
its own guards (cash / fleet-full / owned / stored / job-running), so a bad tap just toasts.

**v0.3.28 — scan out, finish menu tidied (2026-12-23):** the appearance scan's research job is done
(it proved the paint-item hashes the live respray/finish code uses; the scan itself feeds nothing the
menus need), so the "Scan appearance" row and its whole two-pass tick job are removed. The finish
menu's "Finish for the X" row is gone too — it only ever bounced back to the paint-kind menu, and the
finish rows already apply on tap.

**v0.3.29 — pay with cash or BuckMe (2026-12-23):** the root menu gains a "Pay with: Cash/BuckMe"
row — one tap flips the account, persisted under `vise.storage` (`brians-marina:payment`). Every
dollar at Brian's follows the choice: buys/repairs/refuels charge the selected account (wallet or
the BuckMe bank pathset — the same two wardrobe_shop debits, both proven live in the field:
`cash: wallet=3186 bank=26722`), sale income lands in it, and a job refund goes back to the account
the charge came from (the job records `paidFrom`, so flipping mid-verify can't misroute a refund).
This closes the original's BuckMe-registration-price gap — the original charged bank-side; now the
player chooses.

**v0.3.30 — the choice moves to the point of sale (2026-12-23):** tapping a boat in the buy list now
opens an account picker instead of buying blind — one row per account showing its balance, and
whichever cannot cover the price is **greyed out** (the list menu blocks A on a greyed row, and
tryBuy re-checks the balance anyway). Selling opens the same picker for where the income lands (both
accounts always offered — selling needs no balance). The picked account is saved, so the root "Pay
with:" row — which repairs/refuels still use as their default — follows it.

**v0.3.31 — every transaction asks, at the point of sale (2026-12-23):** repairs and refuels gain
the same Cash/BuckMe picker buy/sell have — after the price confirm, one row per account with its
balance, whichever cannot cover the price greyed out — and the root "Pay with:" row is **removed**
(it only ever set the account for repairs/refuels, which now pick like everything else). So all four
money flows (buy / sell / repair / refuel) now ask which account at the moment you choose it; the
picked account is still saved, and a service refund still returns to the account it was charged from.

Later (your call): unique-preset variants, dockmaster NPC, phone icon, livery/gear/interior shops.

## 8. Risks & open questions

| Risk | Mitigation |
|---|---|
| ~~Water spawn point unknown~~ **Resolved in M3, refined in M6, final in M7** — the game only streams vehicles near the player, so a distant spot never materialises. M6 made the near spot water-aware; M7 settled on the player's **saved water spot** (`RECALL_X/Y/Z`, marked by standing in it), which works when the player recalls from near it, with `IS_ENTITY_IN_WATER` verification and fallback spots around it | Spawn at the saved water spot (near the player by design); find via `GET_PED_NEARBY_VEHICLES` enumeration |
| ~~`PED::SET_PED_MONEY` may be gated~~ **Resolved in M2** — it reads a separate carried-cash field that stays 0; money uses `VISE::_ADD_CASH` (WALLET/BANK pathsets), confirmed working | Use `VISE::_ADD_CASH` for every money read/write |
| Game list menu limited to 12 rows | Pagination (catalog page size 11 + "Next page") |
| Boat spawns tilted/sinking | leonida settle pattern: wait ~0.7 s, `SET_VEHICLE_ON_GROUND_PROPERLY`, re-check |
| Save-edit conflicts | N/A after the M2 revision: the fleet lives in `vise.storage`, not the save; we never write save files at all |
| Menu text | This VISE build lacks `VISE::_SET_TEXT_LABEL` (profile has no `hooks.text_labels`), so `GameUI.menu` string rows fail; words are served via `vise.gameui.text_set` under joaat hashes and rows are passed as hashes (bank-heist/vicehustling pattern) |
| Original is all-rights-reserved | We write 100% original Luau code; only *facts* (model hashes, names, prices, coords) are carried over, with credit in README (§9) |
| ~~Paint finishes may strip the colour~~ **Built in M8 with a safety net** — the original's `Paint.h` keeps the type layer read-only because "changing type can remove both paired items on channel one". The M8 job swaps the type items, re-fits the colour the boat was wearing, verifies both, and rolls the original type items + record back if the colour does not come back; the 2026-12-22 scan proved the type slots and the hazard's shape before any apply logic was written | Phased swap → settle → re-fit → verify → auto-rollback job; finish record only kept when the colour verifies |

## 9. Credits & licensing

- Original mod © 2026 sjackp, all rights reserved — **no code copied**. The
  boat catalog (model hashes, display names, prices), marina coordinates,
  45% resale rate and fleet cap are carried over as game/economy facts with
  credit: *"Boat catalog and economy inspired by Brian's Boatworks & Marina
  by sjackp."*
- Our code: GPL-3.0-or-later (same as Jason's House — the PengVIn `vise-bridge` crate this
  package links against is GPL-3.0-or-later).
- Game natives/hashes: from the game itself / VISE profile (source noted in
  the profile file).

## 10. Next step

The core marina is complete (v0.1.0), the respray shop plus field-test fixes shipped as
**v0.2.4**, and the boat-ramp prompt/blip + saved-water-spot recall shipped as **v0.2.5**.
**Paint finishes** (the original's gloss/metallic/matte type channels) shipped as **v0.2.6**
— M8 above — with the phased swap + auto colour-restore job the read-only scan made safe,
behind a Colour/Finish picker; field-verified by the player.

**Resolved (2026-12-22 evening):** the "fleet menu shows the buy list" report was traced
with temporary diagnostic builds (v0.2.8/v0.2.9, removed once identified). The cause was not
the script — the trace confirmed navigation (GAME_MENU_DOWN), row selection and the fleet
menu's contents all work when input reaches the menu module; in the failing session every
selection arrived on row 1, i.e. the up/down presses were not registering there. Input-side,
not a mod problem. v0.2.7 (compact notices) field-verified and tagged.

**v0.3.0 (built 2026-12-22, pending field test):** one-boat marina rules — the buy list
shows only hulls you do not own (one ownership per model, reappears after a sale), a blip
follows the boat that is out on the map and dies with her when stored, and recalling a new
boat puts the current one away first (refused if the player is still aboard her).

**v0.3.4–v0.3.19 (built 2026-12-22/23, pending field test):** repair & refuel services under one
**Active boat** root item (v0.3.5 moved them there at the player's request); v0.3.6 priced them
against the game's own economy — refuel per gallon at the Key Lento pump price ($4.29), repair
at 10% of hull value per damage point; v0.3.7 made both verify over a few seconds (the setters
land through the game's ECS queue) with refunds only when the hull truly never improves;
v0.3.8 fixed the fuel reads — `GET_VEHICLE_PETROL_TANK_HEALTH` is tank *damage* (always ~1.0
when undamaged), not fuel *level*; v0.3.9 flipped `CAPACITY_IS_LITERS` (probe read
capacity=450 — litres) and added `_RESET_ENTITY_DAMAGE_STATE`; v0.3.10 added
`_FORCE_VEHICLE_DOORS_CLOSED` + a damage-state diagnostic readback; v0.3.11 cracked the
collision-damage layer — the v0.3.10 diagnostics proved shooting damage lives in part-group
health (`eng_pg=0.849`) while a wall crash bends the mesh with body/engine still at 100%
(`deform` is the invisible layer). Repair now gates on both, charges a flat
`DEFORM_REPAIR_FEE` for deform-only mends, fires `_SET_VEHICLE_DEFORMATION_SCALE(0.0)`, and
the verify job counts a deform drop as a mend. v0.3.12 added a **bodywork indicator** to the Active
boat menu ("ok" when clean, the raw value when bent) and the raw deform value to every telemetry
line, so the unknown scale gets calibrated into a percentage / proportional price.

Next candidates (the user's
call): unique-preset variants, dockmaster NPC, phone icon, livery/gear/interior shops.
Service pricing shipped in v0.3.6; tune its constants from the telemetry log.