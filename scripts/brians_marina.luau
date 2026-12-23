-- Brian's Boatworks & Marina - Linux remake, v0.1.0 (first release: buy, recall, store, sell)
-- The original mod (c) 2026 sjackp is Windows-only (DLL + ViceHook + NMVI UI); this is an
-- independent Linux implementation for PengVIn + VISE. The boat catalog, prices, 45% resale
-- rate and fleet-of-5 economy are inspired by the original; see PLAN.md for the roadmap.
--
-- M1 (done): map blip at the marina, interaction prompt at the hoist, menu.
-- M2 (done): the 28-boat catalog, buying with cash, fleet of up to 5.
-- M3 (done): recall a stored boat (it appears right next to the player) and store it again.
--   Spawning follows leonida-patrol's proven VISE path: REQUEST_MODEL -> HAS_MODEL_LOADED ->
--   VISE::_CREATE_VEHICLE (retry while it answers 0) -> find the hull via GET_PED_NEARBY_VEHICLES
--   enumeration -> mark it a mission entity so the game keeps it.
-- M4 (done): sell a stored boat for 45% of what it cost (with a confirmation); a boat
--   destroyed while out returns to storage; prompt/blip/fleet are cleaned up on mod unload.
-- Fix (0.1.1): recall only re-links a hull that is a mission entity (one WE spawned), so an
--   ambient boat of the same model parked near the dock is no longer mistaken for yours and
--   swallowing the recall (seen 2026-12-22 with an S23 CCS at the hoist).
-- 0.2.0: the respray shop. The 2026-12-22 appearance scan proved the original mod's paint-item
--   hashes are live in this build (the scanned hull read back the "White" swatch slot-for-slot),
--   so the shop fits those 61 named swatches through the equipment system - remove the old paint
--   item, fit the new one, read back to verify - free of charge like the original's shop. The
--   choice is stored per boat and re-applied whenever she is recalled.
-- 0.2.1: three field-test fixes (2026-12-22):
--   * respray verification is now a polling job (up to 10 s) instead of an immediate read-back -
--     fitting items is asynchronous, so the old check falsely reported "channel 1 did not take"
--     on a live boat. Out boats are painted live; stored boats queue the colour for next recall.
--   * recall lands the hull in WATER at the player's saved spot (their character's last logged
--     position), with afloat verification and up to 4 fallback spots around it.
--   * re-linking an old hull now teleports it to the player - a re-link used to report success
--     while the boat was still out in the water where it drifted.
-- 0.2.2: the store fix (2026-12-22: "store said it worked but the boat was still there"):
--   * storing is now a verified job: DELETE_VEHICLE's buffer-zeroing is only a dispatch signal,
--     so the script polls DOES_ENTITY_EXIST and escalates DELETE_ENTITY -> deferred delete; a
--     hull that survives all of them goes back to "out" with an honest message instead of being
--     forgotten. The fleet record keeps the hull until it is PROVEN gone, so a standing hull can
--     never become an untracked orphan again.
--   * hull identity now logs as bare 8-hex digits: vise.log drops lines carrying "=xxxxxxxx"
--     tags too (every store/recall line with one went missing), while bare hex passes.
--   * recall logs how many same-model mission hulls are already out (twin/orphan diagnostic).
-- 0.2.3: the store, for real this time (2026-12-22: v0.2.2's escalation still left the boat
--   standing - it survived DELETE_VEHICLE, DELETE_ENTITY and the deferred delete alike):
--   * root cause, proven by vise-trailer's source: the game only deletes what the calling
--     script owns, and a MISSION entity is one it never clears. Our own "keep it for the
--     player" marking is what makes the boat undeletable.
--   * store now mirrors vise-trailer: fire the delete chain, check DOES_ENTITY_EXIST, retry
--     the whole chain up to 4 times, and if the game still keeps her, hide her under the map
--     (invisible, no collision, frozen at z=-150, deferred delete + release) so "stored" is
--     true where it matters - she is gone from the world.
--   * hull identity finally reaches the log: handles are 16 RAW bytes and vise.log drops any
--     line carrying them, so hullTag now renders them as 0x-prefixed hex text (printable,
--     filter-safe) - every store/recall line names its hull at last.
-- 0.2.4: store is quick again (2026-12-22: it worked, but took ~10 s). The retry loop was the
--   delay: five straight passes all answered "deferred" and the boat stood every time, because
--   the game never deletes a mission entity - so retrying could never help. Now: one delete
--   pass, a 1.5 s grace for a queued delete to land, then straight to the hide. A boat that can
--   be deleted is still confirmed gone inside the pass (or within a tick or two); one that the
--   game keeps is hidden under the map in ~1.5 s instead of ~10.
-- 0.2.5: the boat ramp + the saved water spot (2026-12-22, both field-verified):
--   * prompt + map blip moved from the dock beside the hoist to the boat ramp south-west of
--     it - the exact spot the player marked by standing there. The height is not hardcoded:
--     groundZAt() snaps z to the ramp surface at runtime (MISC::GET_GROUND_Z_AND_NORMAL probe,
--     PATH::GET_APPROX_HEIGHT_FOR_POINT fallback, then a fixed z).
--   * recall now spawns the hull at the player's SAVED WATER SPOT (RECALL_X/Y/Z): the
--     character position the player marked by standing in the water there, read back from
--     this mod's own position log. This replaces two earlier attempts at "next to the
--     player" - the ped forward vector and then the gameplay camera both landed the hull off
--     to the right in this build - so the player chose a fixed spot instead. The game only
--     streams hulls near the player, so the spot works when the player recalls from near it;
--     the afloat check + fallback ring around the spot still apply.
--   * recall logs the landing spot, so a bad spawn is diagnosable from vise.log.
-- 0.2.6: paint finishes (2026-12-22): picking a boat in the respray shop now opens a two-step
--   picker - Colour (the 61 swatches) or Finish (gloss, metallic, matte metallic) - each with
--   its own list. The original mod kept its type layer read-only
--   because "changing type can remove both paired items on channel one" (src/Paint.h), so a
--   finish change here is one verified job: swap the five type-channel items, wait for them to
--   settle, re-fit whatever colour the boat was wearing, verify both - and if the colour does
--   not come back, the original type items go back on and the saved record rolls back. The
--   2026-12-22 scan proved each channel's three type items share one slot on this build
--   (C22B0BD3 / 1FD596CB / DD9E4400 / 6791DBB5 / FD5446D9) and that boats ship wearing gloss
--   on channels 1-3. Finishes persist per boat and are re-applied on recall.
-- 0.2.7: compact notices (2026-12-22): the big hint banner that blocked the screen for seconds
--   is gone. Messages go out as the game's own compact toast notices when the native bridge
--   (vise.gameui) is present; without a bridge they go to vise.log only (the notice helper logs
--   every message too). The mode is re-read per message, logged on change, and a refused toast
--   falls back to the log.
-- 0.3.0: one-boat marina rules (2026-12-22): (1) the buy list only shows hulls you do not
--   already own - one ownership per model, and a sold boat walks back onto the list; (2) a boat
--   that is out gets a map blip pinned to her hull (the dock sprite, named after her) that follows
--   her and dies with her when she is stored; (3) only one boat is out at a time - recalling a new
--   one puts the current one away first (refused if the player is still aboard her).
-- 0.3.1: the boat blip is a coords blip the tick walks to the hull - this build's
--   MAP::BLIP_ADD_FOR_ENTITY returns no blip (2026-12-22 field test), while the coords
--   path the marina's own blip uses works; SET_BLIP_COORDS moves it (world_nav's pattern).
-- 0.3.2: the marina and boat blips get a real icon. This build ships no boat/dock sprite
--   (the original's dock hash drew a placeholder box), so the mod bakes a sailboat
--   silhouette into a custom sprite + style of its own (GameUI.map.sprite/map.style, the
--   RGBA8-bytes path) and blips with it; a verified stock sprite is the fallback.
-- 0.3.3: the out-boat map blip is removed for now (the player asked for it). The marina's own
--   sailboat blip stays. No blip natives read a sprite hash and a blip handle is a 4-byte
--   resource index, not a pointer, so the game's own boat blip could not be lifted either.
-- 0.3.4: repair & refuel (2026-12-22): two separate services on the root menu, both aimed at
--   the one hull that is out. Repair reads her body + engine health (this build reports vehicle
--   health as normalized 0.0-1.0 floats - the scale VISE's own vehicle_helpers uses), puts them
--   back to 1.0 with SET_VEHICLE_FIXED + the two health setters, and logs the before -> after
--   numbers plus the engine-running state; Refuel fills her petrol tank the same way. Each
--   service is its own menu + function on purpose, so either can grow a price later (tryBuy's
--   spend/rollback pattern) without touching the other. Free for now, like the shop.
-- 0.3.5: the services move under one Active boat section (2026-12-22, at the player's request):
--   the root menu's separate Repair/Refuel items become a single "Active boat" item. Clicking
--   it shows the out hull's live hull/engine/tank numbers, then Repair and Refuel as clean
--   options - the boat name and the "free" suffix stay out of the option labels. The two
--   actions remain separate functions, so either can still grow a price later on its own.
-- 0.3.6: priced services (2026-12-22): repair and refuel now cost money, anchored to the
--   game's own economy. Refuel charges the Key Lento pump price ($4.29/gal regular - GTA VI
--   prices do not fluctuate, per Rockstar) per gallon she is short, the gallons coming from
--   _GET_VEHICLE_PETROL_CAPACITY_AND_LEVEL (capacity + level summed over her tanks); until
--   that probe is field-verified a flat full-tank fee stands in, and the probe's raw numbers
--   are logged so the unit (gal vs litres) can be settled. Repair charges REPAIR_RATE (10%)
--   of the hull's purchase price per point of damage (the worse of body/engine shortfall),
--   with a refund if the work does not take. Each service confirms with its price first, and
--   a telemetry logger (tank/body/engine + distance every 10 s while out) feeds vise.log so
--   the prices can be tuned from real play.
-- 0.3.7: the services verify late, not instantly (2026-12-23, field log): the first paid
--   repair read the hull back in the same frame - unchanged - and refunded, while the mend
--   actually landed seconds later (the next telemetry sample showed 100%). The health/fuel
--   setters go through the game's ECS queue, so a service now charges, fires the setters and
--   starts a small tick job (repairJob/refuelJob) that re-reads for up to 15 s: improvement =
--   the verdict toast, no improvement = the refund, and a hull that slips away mid-service is
--   refunded too. (The same field log: damage is real - body/engine fell while driving - but
--   the tank never left 100% over 123 m, so fuel burn still needs longer drives to measure.)
-- 0.3.8: the fuel reads were the wrong native entirely (2026-12-23, second field log): a
--   half-empty tank read 100% and refuel said "already full" because GET_VEHICLE_PETROL_TANK_HEALTH
--   returns the tank's damage/health (1.0 = undamaged), not its fuel level. The fill setter had
--   the same confusion - SET_VEHICLE_PETROL_TANK_HEALTH mends the tank, it does not add fuel.
--   Now the fuel fraction comes from _GET_VEHICLE_PETROL_CAPACITY_AND_LEVEL (level/capacity over
--   all CFuelTank entries) and the fill fires _SET_PETROL_LEVEL_FRACTION(1.0). Telemetry also
--   logs entity health/max as a diagnostic while the body/engine 100%-despite-damage mystery
--   is still open (the getters worked in the first log - body 87% - so the second session's
--   damage may have landed on a part group the boat getters do not cover).
-- 0.3.9: visual damage survives the mend (2026-12-23, third field log): refuel works (probe
--   read capacity=450 level=335.9 - litres, so CAPACITY_IS_LITERS flips true and the same
--   fill now quotes ~$129 instead of $489) and the health numbers mend (body 96% -> 100%),
--   but the engine cover stayed visually broken: SET_VEHICLE_FIXED mends health, not the
--   visual damage state. Repair now also fires ENTITY::_RESET_ENTITY_DAMAGE_STATE (logged
--   so the next field test shows whether the call took). The entity-health telemetry probe
--   read 0/0 (wrong signature for vehicles) and is removed.
-- 0.3.10: the engine cover still survived v0.3.9 (2026-12-23, fourth field log):
--   _RESET_ENTITY_DAMAGE_STATE fired ok but the visual damage persisted. Repair now also fires
--   VEHICLE::_FORCE_VEHICLE_DOORS_CLOSED (the bonnet is script door 4) and logs a diagnostic
--   readback - permanent deformation, per-door broken state (0..5), body/engine part-group
--   damage (0x7570E9F7 / 0xC647B0E0) - so the next log pinpoints what is still wrong and which
--   native to aim at it.
-- 0.3.11: collision damage is a second, invisible layer (2026-12-23, v0.3.10 session): the
--   diagnostics cracked it - shooting the engine dropped eng_pg to 0.849 and the mend fixed it
--   (deform=0, no broken doors), but a wall crash bent the engine cover while body/engine read
--   100% - collision damage is mesh deformation, which the health getters never see, so the
--   health-only gate refused the job ("already in top shape"). Repair now also reads
--   _GET_VEHICLE_PERMANENT_DEFORMATION, gates on both layers, charges a flat DEFORM_REPAIR_FEE
--   for deform-only mends, fires _SET_VEHICLE_DEFORMATION_SCALE(0.0) to snap panels back, and
--   the verify job counts a deform drop as a mend too.
-- 0.3.12: a bodywork indicator (2026-12-23, at the player's request): the Active boat menu's
--   header line now ends in "- bodywork ok" or the raw deformation value when the hull is bent
--   (the scale is still unknown - the telemetry lines log it every 10 s so it can be calibrated
--   into a proper percentage / proportional price later).
-- 0.3.13: the Active boat header reordered at the player's request: boat name - bodywork -
--   engine - hull - tank.
-- 0.3.14: the engine cover lives in a third invisible layer (2026-12-23, v0.3.13 session): a
--   wall crash bent the cover while health read 100% AND permanent deformation read 0, so the
--   bodywork indicator said "ok" and the repair gate refused the job. The cover is tracked by
--   the door/panel broken state (_IS_VEHICLE_DOOR_BROKEN; the bonnet is script door 4), which
--   neither health nor deformation sees. The indicator now reads "bent" when a door is broken,
--   the repair gate accepts broken panels, the mend fires _REPAIR_VEHICLE_PART per broken door
--   (part-index signature is a guess, pcall-wrapped + logged), and the verify job counts a
--   cleared door as a mend. Telemetry logs doors[..] every sample.
-- 0.3.15: the cover damage is invisible to ALL THREE detectors (2026-12-23, v0.3.14 session):
--   a repair ran with doors0=[] and deform0=0 (it only fixed engine health), yet the engine
--   cover stayed bent - so the damage lives in the part-damage system, which health, permanent
--   deformation and broken-doors never see. The mend now also fires _SET_CLEAR_VEHICLE_DAMAGE
--   (a comprehensive clear, signature a guess), and a readPartProbes() block logs the part-layer
--   signals - broken-off part count, body/engine damage levels, engine part-group relative
--   damage total - in the repair log AND every telemetry sample, so the next field test shows
--   which signal actually tracks the cover and can drive the indicator + gate next round.
-- 0.3.16: the gate was the blocker (2026-12-23, v0.3.15 session): a repair was refused silently
--   ("already in top shape") because every detector read clean on a visibly bent cover - so the
--   comprehensive mend, including _SET_CLEAR_VEHICLE_DAMAGE, never even fired. The gate now
--   defers to the player: any repair request proceeds; no detectable health damage = a flat-fee
--   bodywork service. A bodywork-only job verifies by "the boat survived" (the cover's damage and
--   its mend are both invisible to every detector, so there is no improvement to measure) instead
--   of the improvement check that would always refund it.
-- 0.3.17 (reverted): a repair-as-rebuild that respawned a fresh hull - rejected: it replaced the
--   boat instead of mending it, and the find phase latched onto a damaged hull (health stayed 99%).
--   Backed out; the in-place mend returns, plus the per-part experiment below.
-- 0.3.18: the per-part damage experiment. The cover's damage reads 0 through every GROUP-level
--   signal, so a repair now also probes the per-part layer the group getters never touch -
--   _ARE_ALL_VEHICLE_PARTS_INTACT_IN_GROUP (a boolean detector) and a _GET_VEHICLE_PART_RAW_DAMAGE
--   sweep over part indices 0..15 - then fires the per-part setters (group + individual damage/state
--   reset, signatures guessed) and re-reads. One field test shows whether any per-part signal sees
--   or mends the cover; every call is pcall'd and logged (ERR/? on a wrong guess, not a crash).
-- 0.3.19: menu-routing diagnostic. Field report: tapping Active boat showed a list of boats the
--   player does not own - which is exactly the BUY menu's content (catalog minus owned hulls), not
--   what openActiveBoatMenu can render (one status line + Repair/Refuel/Back). The routing code
--   (index 5 -> openActiveBoatMenu) is correct and unchanged, so openList now logs which menu
--   opens (its row words) and which row index is picked, to tell a mis-tap from a highlight
--   desync in the Luau list menu. Temporary; removed once routing is confirmed.
--
-- Two VISE-build quirks this script works around (both with patterns proven by other mods):
-- * this VISE has no VISE::_SET_TEXT_LABEL (the profile lacks hooks.text_labels), so the
--   game's list menu cannot show our own words directly. Words go in through
--   vise.gameui.text_set under our own joaat hashes instead, and the menu rows are those
--   hashes - the game looks the words up when it draws the list (bank-heist/vicehustling).
-- * vise.gameui.save_get/save_set are "unavailable" in this build, so the fleet lives in
--   vise.storage (the mod's own key-value store) instead - which is where the original mod
--   kept boat data too (files under %LOCALAPPDATA%, not the save file).

local VERSION = "0.3.19"
local ENABLED = true

local okUI, GameUI = pcall(require, "game_ui")

-- Brian's Boat Works and Marina, KY_41: the hoist both the lift and the sling placements use
-- (coordinates from the original mod's source).
local MARINA_X, MARINA_Y, MARINA_Z = -2545.92, -5793.084, 2.2545
local PROMPT_RANGE = 40.0      -- meters from the hoist at which the hint appears
-- The prompt + blip sit at the boat ramp south-west of the hoist - the exact spot the user
-- marked by standing there (x/y read back from this mod's own position log). The height is
-- not guessed: groundZAt() snaps z to the ramp surface at runtime, so the prompt lands on
-- the ground where the player stands. RAMP_FALLBACK_Z is only used if every probe misses.
-- This VISE build cannot give the prompt words (the profile lacks hooks.interaction_text),
-- so it shows as a bare button marker; the hint below says what it is.
local PROMPT_X, PROMPT_Y = -2554.5, -5801.3
local RAMP_FALLBACK_Z = 1.5

local MAX_FLEET = 5            -- the original's maxVessels
local PAGE_SIZE = 10           -- boats per catalog page (menu holds 12 rows: + prev + next)
-- Brian buys a boat back for 45% of what it cost (the original's resale rate, src/Resale.h).
local RESALE_PERCENT = 45
local function resaleOf(price)
    return math.floor(price * RESALE_PERCENT / 100)
end

-- Service prices (2026-12-22). GTA VI's fuel economy: pumps charge per gallon and Rockstar
-- says prices do not fluctuate - $4.29/gal regular in the Key Lento starting area (the KY_41
-- marina's region), $5.22 diesel; player-reported ~$4.45 Vice City / ~$3.40 elsewhere
-- (unverified). Brian charges the Key Lento regular price per gallon of what she is short.
local FUEL_PRICE_PER_GALLON = 4.29
local FUEL_LITERS_PER_GALLON = 3.78541
-- The capacity probe (VEHICLE::_GET_VEHICLE_PETROL_CAPACITY_AND_LEVEL) reports in litres:
-- the 2026-12-23 field log read capacity=450 for the S23 CCS - 450 gal would be ship-sized,
-- 450 L (~119 gal) is a realistic powerboat tank. The "refuel probe:" log line shows the raw
-- numbers if this ever needs revisiting.
local CAPACITY_IS_LITERS = true
-- A 100%-damaged hull costs this share of its purchase price to mend (damage = the worse of
-- the body/engine shortfall). Tunable from the telemetry log below.
local REPAIR_RATE = 0.10
-- Collision damage is a second, invisible layer: the field logs (2026-12-23) proved a wall
-- crash leaves the engine cover bent while body/engine read 100% AND permanent deformation
-- reads 0 - the cover lives in the door/panel broken-state layer, which only
-- _IS_VEHICLE_DOOR_BROKEN sees. A bodywork-only mend (no health damage) charges this flat fee
-- until the raw deformation value's scale is known from the logs.
local BODYWORK_REPAIR_FEE = 75
-- Used only while the capacity probe fails: a flat fill-up fee for a full tank, any boat.
local FULL_TANK_FEE = 250
-- Telemetry logger: while a boat is out, log her tank %, body/engine % and the distance she
-- has covered every TELEMETRY_EVERY seconds, so the real fuel burn and the damage a crash
-- does can be read out of vise.log and the two prices above tuned from play. Switch off once
-- the prices feel right.
local LOG_TELEMETRY = true
local TELEMETRY_EVERY = 10.0

-- The recall spawn spot: the water spot the player marked - their character's last position
-- before they closed the game, read back from this mod's own position log (vise.log). The
-- recall drops the hull here and verifies she floats (see getRecallSpot). NOTE: the game only
-- streams vehicles in near the player, so this works when the player recalls from near the spot.
local RECALL_X, RECALL_Y, RECALL_Z = -2555.5, -5789.6, -0.2
local RECALL_HEADING = 0.0     -- radians; 0 for now, the hull floats and is steered once aboard
local MODEL_LOAD_TIMEOUT = 15.0  -- seconds to wait for the model before giving up
local CREATE_TIMEOUT = 10.0      -- seconds the create call may keep answering "queue busy"
local FIND_TIMEOUT = 10.0        -- seconds to wait for the hull to show up near the spot
local FIND_RADIUS = 45.0         -- metres around the spot to look for the spawned hull

-- The 28 standard boats from the original's catalog (model hash, name, price), cheapest first.
local CATALOG = {
    { model = "0x590417B30B283C70", name = "Kayak", price = 750 },
    { model = "0x56A1339AB42CC155", name = "Azure", price = 7500 },
    { model = "0x22E9AE3CD4DC5EFF", name = "Hydroblast", price = 10000 },
    { model = "0x5C11A6E01395A464", name = "Sedna", price = 12500 },
    { model = "0xAF87F68524660D3C", name = "L20S", price = 12500 },
    { model = "0xC82C4ABAAC7897A2", name = "S23 CCS", price = 15000 },
    { model = "0x10880FEC5B245C35", name = "Airboat 09", price = 20000 },
    { model = "0x743D62FABE07D567", name = "Hemming", price = 22500 },
    { model = "0xCA0D7CD291657C2A", name = "Como", price = 25000 },
    { model = "0x4788466D317AC90C", name = "L35P", price = 27500 },
    { model = "0xFA7E8F53297907DC", name = "Tao", price = 30000 },
    { model = "0x32C29D59D28ACF7A", name = "Nepa", price = 35000 },
    { model = "0x1894B0C683E7E218", name = "Squalo", price = 40000 },
    { model = "0x9B5FFA9D722EF2D7", name = "Rhode", price = 45000 },
    { model = "0x1D607A69053F1E1D", name = "Sea Enchantress", price = 45000 },
    { model = "0x14B868D41CBF2B96", name = "Fortune", price = 50000 },
    { model = "0xEB823EA1DAEE0460", name = "Cretacean", price = 65000 },
    { model = "0xBACEFD457E065833", name = "Marquis", price = 65000 },
    { model = "0x786497C08FD081F8", name = "Pontoon", price = 75000 },
    { model = "0xEED924E131E0F119", name = "Speeder 700 GT", price = 85000 },
    { model = "0xE8C66FF6F335D9C2", name = "Clarion", price = 95000 },
    { model = "0x59428F74A4FF74E6", name = "Shasa", price = 95000 },
    { model = "0xC5BD523449A93C6F", name = "Flatdeck", price = 100000 },
    { model = "0x0AF5430C4343839E", name = "Blade 500", price = 150000 },
    { model = "0x132AA45AE110FEDB", name = "Torlan", price = 175000 },
    { model = "0x7929BE798B1D0469", name = "CB69", price = 350000 },
    { model = "0x253F459366E7DC59", name = "Dibnah", price = 600000 },
    { model = "0x13BE53D008CE965F", name = "Yakuruna", price = 750000 },
}

-- The respray palette: 61 named colours from the original mod's src/PaintPalette.inc (game facts;
-- © sjackp). Each swatch is six equipment item hashes for the six paint slots below - three
-- colour/specular channel pairs. The 2026-12-22 scan proved these are the hashes this build's
-- boats actually wear (the scanned S23 CCS read back the "White" swatch slot-for-slot).
local PAINT_SLOTS = { 0xFDB508CB, 0xACE68306, 0x96853611, 0x7F520968, 0x5A3D8325, 0x05271C29 }
local PAINT_NAMES = {
   "White", "Pure White", "Alpine White", "Frost White", "Brilliant Silver", "Silver",
   "Blue Silver", "Dark Silver", "Shadow Silver", "Midnight Silver", "Ash Grey", "Smoke Grey",
   "Steel Grey", "Harbor Grey", "Iron Grey", "Anthracite Grey", "Graphite Black",
   "Black Steel", "Black", "Pure Black", "Black Red", "Maroon", "Cabernet Red", "Garnet Red",
   "Dark Red", "Plum Red", "Red", "Formula Red", "Bright Red", "Torino Red", "Lava Red",
   "Worn Red", "Desert Red", "Orange", "Amber Orange", "Champagne", "Honey Yellow",
   "Taxi Yellow", "Race Yellow", "Lemon Yellow", "Lime", "Lime Green", "Sea Green",
   "Util Green", "Hunter Green", "Forest Green", "Dark Green", "Moss Brown", "Surf Blue",
   "Ultra Blue", "Harbor Blue", "Spinnaker Blue", "Nautical Blue", "Steel Blue", "Blue",
   "Dark Blue", "Galaxy Blue", "Midnight Blue", "Black Blue", "Black Purple", "Dark Magenta",
}
-- The original's 5 paint "type" channels (gloss / metallic / matte metallic), from src/Paint.h:
-- a separate finish layer from the 61 colour swatches. The 2026-12-22 scan proved that on this
-- build each channel's three type items share one slot (the hashes below, resolved at runtime
-- with _GET_VEHICLE_MOD_ITEM_SLOT), and that the original kept the layer read-only because
-- changing a type can strip the paired colour on channel one - so a finish change re-fits the
-- colour right after (see the finish job below).
local FINISH_SLOTS = { 0xC22B0BD3, 0x1FD596CB, 0xDD9E4400, 0x6791DBB5, 0xFD5446D9 }
local FINISH_TYPES = {
    { 0xFB76CEB1, 0x11682522, 0x3EC79964 }, -- channel 1: gloss, metallic, matte metallic
    { 0x6FDFBF3F, 0x642A68CA, 0x3AFA0810 }, -- channel 2
    { 0xF33FD98E, 0xDE2F9A81, 0x19A3FA89 }, -- channel 3
    { 0x94C04466, 0x9438CE08, 0x10C5820E }, -- channel 4
    { 0x0428811B, 0x2FD9CA46, 0x05AC7C01 }, -- channel 5
}
local FINISH_NAMES = { "Gloss", "Metallic", "Matte Metallic" }
local PAINT_SWATCHES = {
    { 0x7607D92B, 0xBEECEB6E, 0x9F1B818E, 0xE2C8C412, 0x87DF3C39, 0x1363BEE4 }, -- White
    { 0xBF536A49, 0x1BAB7252, 0x5FA909BF, 0xAC499A0A, 0xFDCFC205, 0xBA1CCE2D }, -- Pure White
    { 0x2C0A4902, 0x34B657CC, 0xFFB3CAF8, 0x17E09272, 0x1C820C0E, 0xCB142770 }, -- Alpine White
    { 0x0EA55BBC, 0x9F9E57F6, 0xA9B1BC70, 0x9697DDF0, 0xDEB43B7A, 0xEF6569B4 }, -- Frost White
    { 0xD25216A1, 0x2F74F687, 0x7B8AA18D, 0xF696B474, 0xE3F289F1, 0x594AB95E }, -- Brilliant Silver
    { 0x0CE57BBB, 0x1AF1C903, 0xB2FCA22A, 0x4B605C33, 0x0A73BFCD, 0xBFB6428E }, -- Silver
    { 0xF67DC2A7, 0x0B03BEDF, 0xD13108FD, 0x856012DE, 0x5AA3E82D, 0xBB1269A0 }, -- Blue Silver
    { 0x40E49872, 0x4CB8E974, 0xE4B635F4, 0xF657CEB6, 0x5E36B700, 0x26BA6B96 }, -- Dark Silver
    { 0x3F8F0105, 0xBDA1BEB5, 0x3472E716, 0x49766C84, 0x274D825E, 0x8A345893 }, -- Shadow Silver
    { 0x8816E209, 0x697B5005, 0xA38AB2C4, 0xC7F00C39, 0xB833A393, 0x65AB52BA }, -- Midnight Silver
    { 0x2FF78DFF, 0xFD590C78, 0x2060036F, 0xF23301AF, 0x852D4730, 0x27BC8518 }, -- Ash Grey
    { 0x2F0DE63E, 0x9B09BF50, 0xB265C5D6, 0x8BF04C5F, 0x1124481A, 0x1DF161F5 }, -- Smoke Grey
    { 0x654EB661, 0x43549B06, 0x201D1CB3, 0x9ED12E4B, 0xA0964AEA, 0xE2D87E86 }, -- Steel Grey
    { 0xE99C8FA2, 0x9C6EA4FB, 0x0556A130, 0xA2736A85, 0xDDAC12BF, 0x86D288DE }, -- Harbor Grey
    { 0xE327842A, 0x9AF478BB, 0x970C0351, 0x3C2F1349, 0x3F090650, 0x6AF93FBF }, -- Iron Grey
    { 0x5298EAE0, 0xCF249D8E, 0xE2EFAE02, 0xC0158197, 0x96A6407D, 0x13408EEC }, -- Anthracite Grey
    { 0xAA45A056, 0x812FF3FE, 0xE5F0CDEF, 0xF61E7BB8, 0xD892273A, 0xBCAE8FE5 }, -- Graphite Black
    { 0x311C7357, 0xC922F5E4, 0xB9B93E06, 0x6357FD6E, 0xF2502DA4, 0xEC044FF9 }, -- Black Steel
    { 0xCD483452, 0xD063CED8, 0x7D72166D, 0x26C65390, 0x82B443E2, 0xD9359958 }, -- Black
    { 0x7EDEED60, 0xFCCB5EA3, 0xF4C66348, 0x7256CBC1, 0x5ABD7FEF, 0xC034E258 }, -- Pure Black
    { 0xF0C0647B, 0x09466243, 0x16A70A81, 0xE055F681, 0x02838CD6, 0x3D440475 }, -- Black Red
    { 0x4D51534E, 0x61D38228, 0x23C534C5, 0x9F59EB22, 0x4531479E, 0xE6867907 }, -- Maroon
    { 0xCB39DD49, 0x5EAC04DF, 0x684F6C3F, 0x530B4052, 0x62374E6E, 0xBCD8DC59 }, -- Cabernet Red
    { 0x0853D6E9, 0xE617BAB7, 0x3FDAE19E, 0xA5A2D39D, 0x81359947, 0x39C1842E }, -- Garnet Red
    { 0xA50A3F46, 0x129B7E42, 0x1116FBEB, 0x05FE88E0, 0xE299A819, 0x83A3E3ED }, -- Dark Red
    { 0xBF01EB6E, 0x426518ED, 0x91282967, 0xC6434FE7, 0x745F439D, 0xDBF222C8 }, -- Plum Red
    { 0x3FAFF71E, 0xA6956BE9, 0xA0789AD9, 0x42F101AF, 0x38E0F8B0, 0x78800DD8 }, -- Red
    { 0x3FEFF3E4, 0x81B0A905, 0x3B9EEA1D, 0x6F8448C8, 0xFB63DEDA, 0x8441DFB6 }, -- Formula Red
    { 0x28FCA27B, 0x846CAE06, 0x7F7B63BB, 0x287C4416, 0x1207B54A, 0xCFE696C5 }, -- Bright Red
    { 0x5A7E41DE, 0x7BC4F880, 0x4F348581, 0xCB9033BE, 0x8B991087, 0xBAD0B06E }, -- Torino Red
    { 0x4AB71456, 0x52B87144, 0x6DEE263B, 0xB5BD6B32, 0xC451444E, 0xF54092FD }, -- Lava Red
    { 0x8BA3A6CD, 0x3A3D9097, 0x90E342B5, 0x3F49726E, 0x9C2BC85C, 0xACBFC38F }, -- Worn Red
    { 0x4C5CEA23, 0x2ECB494E, 0x38DEF21F, 0x3500C828, 0xB0AD97FD, 0x16A7A9D7 }, -- Desert Red
    { 0xF8CAE7EC, 0x464742C8, 0x8BBA92CC, 0x0C914BFA, 0x87357A6E, 0x2B8CB07F }, -- Orange
    { 0x43CA0FE7, 0xF9C151ED, 0x3C030F90, 0xB1D09F25, 0x75A27B4B, 0x5B0F9AA0 }, -- Amber Orange
    { 0x6E9EBE7F, 0x300AD2B8, 0x0C5512CA, 0xA3A9BD49, 0xCFFD2D3E, 0x8E523525 }, -- Champagne
    { 0x1C5BBF5A, 0x41CD6964, 0x216A0015, 0x6C5B0928, 0x7F99B298, 0x886C594C }, -- Honey Yellow
    { 0x79B22037, 0xEC303B62, 0xFAA46813, 0x16BFFA1C, 0x6F3318E6, 0xAB597D7D }, -- Taxi Yellow
    { 0x4177F85D, 0xD6DEA63D, 0xA02C4799, 0x64CBBE69, 0xF290DA18, 0x86D9CD41 }, -- Race Yellow
    { 0x176C8ED0, 0xFA74A976, 0xCD3686B9, 0xB919A747, 0x9ED03393, 0xC4619685 }, -- Lemon Yellow
    { 0x191948E6, 0x939111CD, 0x642D30A9, 0xDC0EB309, 0xC3F51C6F, 0xC924C733 }, -- Lime
    { 0x0237F55A, 0x0CD78526, 0xC219BCB6, 0x42E567E1, 0xA08E7A7C, 0xAA296706 }, -- Lime Green
    { 0x4B777CAE, 0x9ACAEBFF, 0xE4C98211, 0x8965B907, 0x5FE0CDCE, 0x4ACDCE9A }, -- Sea Green
    { 0x27E2751E, 0xFA32FBD9, 0x87BAF20E, 0x1EAD3015, 0xCDE870D6, 0x969A8E0E }, -- Util Green
    { 0xE57D2029, 0x3C8E18E3, 0x1058F856, 0x66DB9690, 0xFBDEE690, 0xED0E1D50 }, -- Hunter Green
    { 0x77744027, 0x8012B2BE, 0xDF14A1C3, 0x34D82C24, 0x5BE9D4E7, 0xD5E3B73D }, -- Forest Green
    { 0x13AC6127, 0xD5B777EE, 0xED4073A9, 0x42E40E5A, 0x6E0A9B3E, 0xD14A4D49 }, -- Dark Green
    { 0x685311DE, 0x760E1291, 0x6E8D1A1A, 0x331EC7A1, 0x56A31AB5, 0x1B71114D }, -- Moss Brown
    { 0x7F3586B2, 0x5F672AAD, 0x59208C6F, 0xF8531603, 0x5BA793F6, 0x60CBD3D8 }, -- Surf Blue
    { 0x6DD1E799, 0x9C017686, 0xD6EB51EA, 0xAFAED23A, 0x781FD6F7, 0x7264DC13 }, -- Ultra Blue
    { 0x82E4A48E, 0x9390DC84, 0x243D892F, 0x28E9AF9E, 0xB75E9F29, 0xA4EACF8C }, -- Harbor Blue
    { 0xF2FCE65A, 0x42C71996, 0x7999E0FF, 0x2193AFD6, 0x4A253578, 0x44611986 }, -- Spinnaker Blue
    { 0x4442482F, 0x4B263371, 0xC17FA3F7, 0x9B6ABCE7, 0x30CEEA4B, 0x17B1847B }, -- Nautical Blue
    { 0xA3397BA1, 0xA84D288A, 0x70FB1252, 0xB504291B, 0x49208BA3, 0xF9B5031C }, -- Steel Blue
    { 0x0A5CB938, 0x30908D50, 0x8D44CC25, 0x5CE2F2B5, 0x7B7C44A6, 0x9F7134DA }, -- Blue
    { 0xE0CE7BEB, 0x50F2A24C, 0xC0AD5BB4, 0x5ACC8309, 0xEC664350, 0x80441F8C }, -- Dark Blue
    { 0xFD191627, 0x31E8A225, 0x613143F7, 0xE84EF5A2, 0x26835ADB, 0xA8C6FD11 }, -- Galaxy Blue
    { 0x88A79028, 0x607B25C1, 0xB32EB152, 0x7F85DF28, 0x9EB2F2A2, 0x06D9FD9F }, -- Midnight Blue
    { 0xDE15D170, 0x5C32A908, 0x483C3B03, 0x71B0FA37, 0x65AE9FF8, 0x30546A85 }, -- Black Blue
    { 0xEE0CEF10, 0xCD08AF46, 0xC2106162, 0x4743BAEC, 0xF1E9828F, 0xCF2BF0D9 }, -- Black Purple
    { 0xA9D2D2CE, 0xDE08F6EB, 0x902B822D, 0x1ECD46E1, 0xFDAAD867, 0x6D4AF24B }, -- Dark Magenta
}

local queue = {}
local function say(s) table.insert(queue, "brians-marina: " .. s) end
local function call(name, sig, ...)
    local r = table.pack(pcall(vise.native.call, name, sig, ...))
    if not r[1] then return nil, r[2] end
    return r[2], nil, r[3], r[4]
end
local function me() return call("PLAYER::PLAYER_PED_ID", "->h") end
local function myPos()
    local ped = me()
    if not ped then return nil end
    local ok, x, y, z = pcall(vise.native.call, "ENTITY::GET_ENTITY_COORDS", "h,b->v3", ped, true)
    if ok and x then return x, y, z end
    return nil
end
-- Snap a world point down to the ground so the prompt/blip sit exactly on the boat-ramp
-- surface the user marked (no guessed height). Asks for collision first, then probes
-- straight down from above the marina, stepping lower if a probe misses. Falls back to the
-- pathfinder's approximate height, then to fb. Mirrors vise's world_nav ground probe (same
-- native + buffer conventions: "v3,buf,buf->b").
local function groundZAt(x, y, fb)
    pcall(vise.native.call, "STREAMING::REQUEST_COLLISION_AT_COORD", "v3->", x, y, 30.0)
    local probes = { 30.0, 15.0, 6.0 }
    for i = 1, #probes do
        local out_z = buffer.create(4)
        local out_norm = buffer.create(16)
        local ok, hit = pcall(vise.native.call, "MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD",
            "v3,buf,buf->b", x, y, probes[i], out_z, out_norm)
        if ok and hit == true then
            local gz = buffer.readf32(out_z, 0)
            if type(gz) == "number" and gz > -100.0 and gz < 500.0 then
                return gz
            end
        end
    end
    local ok2, h = pcall(vise.native.call, "PATH::GET_APPROX_HEIGHT_FOR_POINT", "f32,f32->f32", x, y)
    if ok2 and type(h) == "number" and h > -100.0 and h < 500.0 then
        return h
    end
    return fb
end
-- ---------- notices (compact toast when the bridge has one, silent log when it doesn't) ----------
-- The old GameUI.hint box was a big banner that blocked the screen for seconds - the player
-- hates it, so it is gone. Messages now go out as the game's own compact toast notices when
-- the native bridge (vise.gameui, compiled into libvise.so) is present; without a bridge they
-- go to vise.log only - every call site already says() the same information. The mode is
-- re-read per message (GameUI.update refreshes the capabilities every tick, and the bridge
-- can appear after the script loads), logged whenever it changes, and a toast the bridge
-- refuses falls back to the log so nothing is ever silently lost.
local noticeMode = nil -- "toast" | "log" | nil (not resolved yet)

local function notice(text, secs)
    local mode = "log"
    if okUI and type(GameUI.capabilities) == "table"
        and GameUI.capabilities.notice_kinds == "native" then
        mode = "toast"
    end
    if mode ~= noticeMode then
        noticeMode = mode
        if mode == "toast" then
            say("ui: native notice bridge found - messages go out as compact toasts")
        else
            say("ui: no native notice bridge - the hint banner is removed, messages go to vise.log only")
        end
    end
    if mode == "toast" then
        local id, err = GameUI.notice("toast", "Brian's Boatworks", text, { seconds = secs or 4 })
        if id == false or id == nil then
            say("ui: toast refused (" .. tostring(err) .. ") - logged instead: " .. text)
        end
    else
        -- No bridge: the banner is gone, but the words still reach vise.log so nothing is lost.
        say("ui: " .. text)
    end
end
local function moneyText(n)
    if type(n) ~= "number" then return "$???" end
    local s = string.format("%d", math.floor(n))
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    if out:sub(1, 1) == "," then out = out:sub(2) end
    return "$" .. out
end

-- ---------- boat map icon (a custom blip sprite baked from embedded pixels) ----------
-- This build ships no boat/dock/marina blip sprite: the 2026-12-22 sweep of the verified sprite
-- registry (scripts/lib/game_ui_sprites.luau, dumped from live game blips) found none, and the
-- original mod's dock hash draws as a placeholder box here. So the marina bakes its own - a small
-- sailboat silhouette stored as string art and expanded to the width*height*4 RGBA8 byte string
-- GameUI.map.sprite wants. The sprite is wrapped in a blip style of this mod's (the documented
-- custom-sprite flow, the one Jason's House uses); if any step is unsupported the blips fall back
-- to a verified stock sprite, so they still draw a real icon instead of a box.
local BOAT_ICON_ART = {
    "................................",
    "................................",
    "................................",
    "................................",
    "................####............",
    "................###.............",
    "................####............",
    "................####............",
    "................#####...........",
    "................######..........",
    "................######..........",
    "................#######.........",
    "................########........",
    "................########........",
    "................#########.......",
    "................#########.......",
    "............##########..........",
    "............#.#.#.#.##..........",
    "............#.#.#.#.##..........",
    "............#.#.#.#.##..........",
    "............##############......",
    ".......###################......",
    ".......###################......",
    "........#################.......",
    "........#################.......",
    ".........###############........",
    "..........#############.........",
    "............#########...........",
    "................................",
    "................................",
    "................................",
    "................................",
}
local BOAT_ICON_W = 32
local BOAT_ICON_H = 32
local BOAT_ICON_CLEAR = string.char(0, 0, 0, 0)         -- transparent pixel
local BOAT_ICON_SOLID = string.char(255, 255, 255, 255) -- white silhouette; the game tints it

-- Expands the string art to the RGBA8 byte string map.sprite expects (#BOAT_ICON_W *
-- #BOAT_ICON_H * 4 bytes). "#" is the silhouette; anything else is transparent.
local function expandBoatIcon()
    local parts = table.create(#BOAT_ICON_ART * BOAT_ICON_W)
    for _, row in ipairs(BOAT_ICON_ART) do
        for i = 1, #row do
            local px = BOAT_ICON_CLEAR
            if row:sub(i, i) == "#" then
                px = BOAT_ICON_SOLID
            end
            parts[#parts + 1] = px
        end
    end
    return table.concat(parts)
end

-- A stock sprite from this build's verified registry (blip_garage), used only if the custom icon
-- cannot be baked - it at least draws a real icon instead of the placeholder box.
local MARINA_FALLBACK_SPRITE = 0x79B23F08

-- Bakes the boat sprite and wraps it in a style of this mod's, once, and hands back the style hash
-- for map.blip. Returns nil (and logs why) when the bridge cannot do custom sprites.
local marinaStyleId = nil
local marinaStyleTried = false
local function getMarinaBlipStyle()
    if marinaStyleTried then
        return marinaStyleId
    end
    marinaStyleTried = true
    if not okUI then
        return nil
    end
    local ok, spriteHash, serr = pcall(GameUI.map.sprite, "brians_marina_boat",
        { rgba = expandBoatIcon(), width = BOAT_ICON_W, height = BOAT_ICON_H })
    if not ok then
        say("boat icon: sprite bake error: " .. tostring(spriteHash))
        return nil
    end
    if spriteHash == nil then
        say("boat icon: sprite bake refused: " .. tostring(serr))
        return nil
    end
    local ok2, styleHash, sterr = pcall(GameUI.map.style, "brians_marina_boat", { sprite = spriteHash })
    if not ok2 then
        say("boat icon: style error: " .. tostring(styleHash))
        return nil
    end
    if styleHash == nil then
        say("boat icon: style refused: " .. tostring(sterr))
        return nil
    end
    marinaStyleId = styleHash
    say(string.format("boat icon: sailboat sprite baked (sprite %s, style %s)",
        tostring(spriteHash), tostring(styleHash)))
    return styleHash
end

-- ---------- map blip ----------
local blipDone = false
local blipId = nil
local function makeBlip()
    blipDone = true
    if not okUI then
        say("map blip: game_ui.luau not found in scripts\\lib (VISE ships it)")
        return
    end
    local coords = { x = PROMPT_X, y = PROMPT_Y, z = groundZAt(PROMPT_X, PROMPT_Y, RAMP_FALLBACK_Z) }
    local style = getMarinaBlipStyle()
    local id, err
    if style ~= nil then
        id, err = GameUI.map.blip(coords, { style = style, text = "Brian's Boatworks" })
        if id == nil then
            say("map blip: styled blip refused (" .. tostring(err) .. "), using a stock marker")
        end
    end
    if id == nil then
        id, err = GameUI.map.blip(coords, { sprite = MARINA_FALLBACK_SPRITE, text = "Brian's Boatworks" })
    end
    blipId = id
    say("map blip: " .. tostring(id) .. (err and (" (" .. tostring(err) .. ")") or ""))
end

-- ---------- money (VISE::_ADD_CASH, the ecosystem's cash path) ----------
-- This build's PED::GET_PED_MONEY reads a field that stays 0 while the wallet has money;
-- VISE::_ADD_CASH(pathset, delta) is what wardrobe_shop and bank-heist use: adding 0 reads
-- the balance, -price spends. WALLET is pocket cash, BANK the account (the two stacks).
local WALLET_PATHSET = 0x96F2DE61
local BANK_PATHSET = 0x545AA73A
-- NOTE: call() returns (value, error, ...); the balance is the FIRST return, not the second.
local function readBalance(pathset: number): number?
    local balance, err = call("VISE::_ADD_CASH", "u32,i64->i64", pathset, 0)
    if err ~= nil then
        say("money: balance read failed: " .. tostring(err))
        return nil
    end
    if type(balance) ~= "number" or balance < 0 then
        say("money: unexpected balance value: " .. tostring(balance))
        return nil
    end
    return balance
end
local function getMoney()
    return readBalance(WALLET_PATHSET)
end
local function credit(amount)
    if amount > 0 then
        local _, err = call("VISE::_ADD_CASH", "u32,i64->i64", WALLET_PATHSET, amount)
        if err ~= nil then say("money: credit failed: " .. tostring(err)) end
    end
end
-- wardrobe_shop's spend(): refuse when the balance would go down or clamps short, and put
-- back anything the game took on a short spend.
local function spend(amount)
    local before = getMoney()
    if before == nil then
        say("money: wallet unavailable")
        return false
    end
    if before < amount then return false end
    local after, err = call("VISE::_ADD_CASH", "u32,i64->i64", WALLET_PATHSET, -amount)
    if err ~= nil or type(after) ~= "number" or after < 0 then
        say("money: spend refused (" .. tostring(err or after) .. ")")
        return false
    end
    local taken = before - after
    if taken < amount then
        if taken > 0 then credit(taken) end
        say("money: wallet clamped short - refunded what it took")
        return false
    end
    say(string.format("money: spent %d, wallet %s -> %s", amount, tostring(before), tostring(after)))
    return true
end

-- ---------- fleet store (vise.storage, the mod's own key-value store) ----------
local fleet = {} -- fleet[i] = { model = "0x..", price = n, state = "s"|"a", paint = 1-61?, finish = 1-3? }
local function loadFleet()
    local ok, stored = pcall(vise.storage.get, "fleet")
    if not ok or type(stored) ~= "table" or stored.v ~= 1 or type(stored.boats) ~= "table" then
        say("fleet: no stored fleet yet (starting empty)")
        return
    end
    fleet = {}
    for _, b in ipairs(stored.boats) do
        if type(b) == "table" and type(b.model) == "string" and type(b.price) == "number" then
            local st = "s"
            if b.state == "a" then st = "a" end
            local paint = nil
            if type(b.paint) == "number" and b.paint >= 1 and b.paint <= #PAINT_SWATCHES then
                paint = math.floor(b.paint)
            end
            local finish = nil
            if type(b.finish) == "number" and b.finish >= 1 and b.finish <= 3 then
                finish = math.floor(b.finish)
            end
            table.insert(fleet, { model = b.model, price = b.price, state = st, paint = paint, finish = finish })
        end
    end
    say(string.format("fleet: %d boat(s) loaded from mod storage", #fleet))
end
local function saveFleet()
    local boats = {}
    for _, b in ipairs(fleet) do
        table.insert(boats, { model = b.model, price = b.price, state = b.state, paint = b.paint, finish = b.finish })
    end
    local ok, a = pcall(vise.storage.set, "fleet", { v = 1, boats = boats })
    local good = ok and a ~= false
    local extra = ""
    if a ~= nil and a ~= true and a ~= false then extra = " (" .. tostring(a) .. ")" end
    say("fleet: storage set " .. tostring(good) .. extra)
    return good
end
local function catalogFor(model)
    for _, c in ipairs(CATALOG) do
        if c.model == model then return c end
    end
end
-- True when this model is already in the fleet: Brian sells one of each hull, and a sold boat
-- walks back onto the buy list.
local function isOwned(model)
    for _, b in ipairs(fleet) do
        if b.model == model then return true end
    end
    return false
end

-- ---------- M3: where a recalled boat lands ----------
-- The player's saved water spot (RECALL_X/Y/Z - their character's last position before they
-- closed the game, read back from this mod's position log). The hull is dropped there and the
-- spawn verifies she floats, walking her to fallback spots around the spot if she does not.
-- (The game only streams vehicles in near the player, so this works when the player recalls from
-- near the spot - a spot far away never materialises.)
local function getRecallSpot()
    return RECALL_X, RECALL_Y, RECALL_Z, "your saved water spot"
end

-- Extra spots to try (in order) if the first one turns out not to float: a ring of 10 m
-- offsets around the player.
local function recallFallbackSpots(px, py, pz)
    local spots = {}
    local dirs = { { 0.0, 1.0 }, { -1.0, 0.0 }, { 0.0, -1.0 }, { 1.0, 0.0 } }
    for _, d in ipairs(dirs) do
        table.insert(spots, { px + d[1] * 10.0, py + d[2] * 10.0, pz + 1.0 })
    end
    return spots
end

-- Teleport a hull to (x, y, z) - used when re-linking a boat that drifted away from the player.
-- Returns true when the game reports her at the new spot afterwards.
local function moveHullTo(h, x, y, z)
    local sigs = { { "h,v3,b,b,b->", true, false, false }, { "h,v3,b,b,b,f32->", true, false, false, 0.0 } }
    for _, row in ipairs(sigs) do
        local sig, b3, b4, b5, f = row[1], row[2], row[3], row[4], row[5]
        local ok, err
        if f ~= nil then
            ok, err = pcall(vise.native.call, "ENTITY::SET_ENTITY_COORDS_NO_OFFSET", sig, h, x, y, z, b3, b4, b5, f)
        else
            ok, err = pcall(vise.native.call, "ENTITY::SET_ENTITY_COORDS_NO_OFFSET", sig, h, x, y, z, b3, b4, b5)
        end
        if ok then
            local okc, hx, hy, hz = pcall(vise.native.call, "ENTITY::GET_ENTITY_COORDS", "h,b->v3", h, true)
            if okc and hx and math.abs(hx - x) < 3.0 and math.abs(hy - y) < 3.0 and math.abs(hz - z) < 3.0 then
                say("move: hull placed via " .. sig)
                return true
            end
        else
            say("move: " .. sig .. " failed: " .. tostring(err))
        end
    end
    return false
end

-- ---------- M3: entities, spawning, recall/store ----------
-- VISE entity handles are 16-char hex strings. Natives taking "h" return/accept them; the
-- buffer deletes ("buf->") zero the handle buffer when they succeed (leonida-patrol's chain).
local function handleValid(h)
    return type(h) == "string" and vise.native.handle_valid(h)
end
local function handleBuf(h)
    local b = buffer.create(16)
    buffer.writestring(b, 0, h)
    return b
end
local function entityExists(h)
    if not handleValid(h) then return false end
    local ok, exists = pcall(vise.native.call, "ENTITY::DOES_ENTITY_EXIST", "h->b", h)
    return ok and exists == true
end
-- Ownership test: hulls we spawn are marked mission entities, ambient traffic is not. Used to
-- keep recall from "re-linking" to a same-model boat that isn't yours (2026-12-22 bug).
local function isMissionEntity(h)
    if not handleValid(h) then return false end
    local ok, m = pcall(vise.native.call, "ENTITY::IS_ENTITY_A_MISSION_ENTITY", "h->b", h)
    return ok and m == true
end
-- VISE entity handles are 16 RAW bytes (little-endian), mostly non-printable, and vise.log
-- silently drops any line carrying them - raw, "=prefixed", or bare-byte sliced (seen
-- 2026-12-22: every log line with a handle went missing, while printable text passes). So a
-- hull's identity goes into the log as hex TEXT (the debug_inspect handle_to_hex pattern):
-- the first 8 bytes as 0x-prefixed hex, which is printable and survives the filter.
local function hullTag(h)
    if type(h) ~= "string" or #h == 0 then return "nil" end
    local n = math.min(#h, 8)
    local parts = table.create(n)
    for i = 1, n do
        parts[i] = string.format("%02X", string.byte(h, i))
    end
    return "0x" .. table.concat(parts)
end

-- ---------- respray core (equipment paint, the original mod's system) ----------
-- A swatch is six item hashes for the six paint slots (three colour/specular channel pairs).
-- Fitting follows the original's Paint.h fit(): take the old item off the slot, then fit the
-- new one. The 2026-12-22 scan proved these slots/hashes are the ones this build uses.
-- The item currently fitted in a paint slot (u32 hash), or nil when the slot is empty.
local function paintSlotItem(veh, slot)
    local item, err = call("VEHICLE::_GET_CURRENT_MOD_ITEM_IN_SLOT_ON_VEHICLE", "h,u32->u32", veh, slot)
    if err ~= nil or type(item) ~= "number" then return nil end
    if item == 0 or item == 4294967295 then return nil end
    return item
end

-- ---------- live paint (fit, then verify over a few ticks) ----------
-- Fitting items is asynchronous in this game: the original mod waited for each requested item
-- before touching another slot, and a read-back straight after the fit lies (2026-12-22: a live
-- respray reported "channel 1 did not take" while the game was still applying it). So after
-- fitting we poll the six slots and only then report whether the colour took.
local paintJob = nil -- { veh, idx, name, wait } while a respray is being verified

local function paintAllMatch(veh, idx)
    local sw = PAINT_SWATCHES[idx]
    if not sw then return false end
    for i = 1, 6 do
        if paintSlotItem(veh, PAINT_SLOTS[i]) ~= sw[i] then return false end
    end
    return true
end

-- Fit swatch `idx` onto the boat's paint slots (remove the old item, fit the new one) and start
-- verifying it on the following ticks.
local function startPaint(veh, idx, name, refit)
    if not PAINT_SWATCHES[idx] then return end
    if refit then
        local sw = PAINT_SWATCHES[idx]
        for i = 1, 6 do
            local old = paintSlotItem(veh, PAINT_SLOTS[i])
            if old ~= sw[i] then
                if old then call("VEHICLE::_REMOVE_MOD_ITEM_FROM_VEHICLE", "h,u32->", veh, old) end
                call("VEHICLE::_ADD_MOD_ITEM_TO_VEHICLE", "h,u32,b->", veh, sw[i], false)
            end
        end
    end
    paintJob = { veh = veh, idx = idx, name = name, wait = 0.0 }
    say(string.format("respray: laying %s on the %s (swatch %d), verifying...", PAINT_NAMES[idx], name, idx))
end

local function tickPaint(_dt: number)
    local j = paintJob
    if not j then return end
    j.wait += _dt
    if not entityExists(j.veh) then
        paintJob = nil
        say(string.format("respray: the %s went away mid-respray - the colour is saved for her next recall", j.name))
        notice(string.format("The %s went away - the colour is saved for her next recall.", j.name), 5)
        return
    end
    if paintAllMatch(j.veh, j.idx) then
        paintJob = nil
        say(string.format("respray: the %s is now %s (swatch %d)", j.name, PAINT_NAMES[j.idx], j.idx))
        notice(string.format("The %s is now in %s. Looking sharp.", j.name, PAINT_NAMES[j.idx]), 5)
        return
    end
    if j.wait > 10.0 then
        paintJob = nil
        say(string.format("respray: the %s could not take %s (swatch %d): it never showed up", j.name, PAINT_NAMES[j.idx], j.idx))
        notice(string.format("The %s refused that paint - the game never showed it.", j.name), 6)
    end
end

-- ---------- live finish (type-channel swap, colour re-fit, verify, rollback) ----------
-- The finish layer is the original's 5 type channels (FINISH_SLOTS / FINISH_TYPES above). The
-- 2026-12-22 scan proved each channel's three type items share one slot on this build, and the
-- original's Paint.h hazard is real: changing a type can strip the paired colour on channel one.
-- So a finish change is one job with phases: swap the type items and wait for them to settle,
-- re-fit whatever colour the boat was wearing, verify both - and if the colour does not come
-- back, the original type items go back on and the saved record is rolled back.
local finishJob = nil -- { veh, name, idx, orig, want, target, rec, prev, phase, wait, swapped }

-- The six colour items a boat is wearing right now (nil where a slot is empty). A finish change
-- must not change the colour, so this snapshot is what the re-fit aims at.
local function captureColorTarget(veh)
    local t = {}
    for i = 1, 6 do
        t[i] = paintSlotItem(veh, PAINT_SLOTS[i])
    end
    return t
end

-- The finish (1-3) a boat's type slots mostly wear, and how many of the five slots wear a type
-- item at all. nil / 0 when the hull has no finish layer fitted.
local function finishWorn(veh)
    local counts, layers = {}, 0
    for ch = 1, 5 do
        local item = paintSlotItem(veh, FINISH_SLOTS[ch])
        if item then
            for t = 1, 3 do
                if FINISH_TYPES[ch][t] == item then
                    counts[t] = (counts[t] or 0) + 1
                    layers += 1
                    break
                end
            end
        end
    end
    local best, bestN = nil, 0
    for t = 1, 3 do
        if (counts[t] or 0) > bestN then
            best = t
            bestN = counts[t]
        end
    end
    return best, layers
end

-- Put the original type items back (used by the rollback path).
local function restoreOriginalFinish(veh, j)
    for ch, old in pairs(j.orig) do
        local cur = paintSlotItem(veh, FINISH_SLOTS[ch])
        if cur ~= old then
            if cur then call("VEHICLE::_REMOVE_MOD_ITEM_FROM_VEHICLE", "h,u32->", veh, cur) end
            call("VEHICLE::_ADD_MOD_ITEM_TO_VEHICLE", "h,u32,b->", veh, old, false)
        end
    end
end

-- Re-fit the six colour slots onto the snapshot taken before the swap (remove what is off-target,
-- fit the target item). Idempotent per state: once everything matches, nothing is re-issued.
local function issueColorRefit(veh, target)
    for i = 1, 6 do
        local want = target[i]
        local old = paintSlotItem(veh, PAINT_SLOTS[i])
        if old ~= want then
            if old then call("VEHICLE::_REMOVE_MOD_ITEM_FROM_VEHICLE", "h,u32->", veh, old) end
            if want then call("VEHICLE::_ADD_MOD_ITEM_TO_VEHICLE", "h,u32,b->", veh, want, false) end
        end
    end
end

local function finishWornMatch(veh, j)
    for ch, desired in pairs(j.want) do
        if paintSlotItem(veh, FINISH_SLOTS[ch]) ~= desired then return false end
    end
    return true
end

local function colorTargetMatch(veh, target)
    for i = 1, 6 do
        if paintSlotItem(veh, PAINT_SLOTS[i]) ~= target[i] then return false end
    end
    return true
end

-- Swap the boat's type items to finish `idx` and start verifying the job. `target` is the six
-- colour items to keep (captureColorTarget, or a PAINT_SWATCHES row on recall). `rec` / `prev`
-- roll the saved record back if the colour does not survive; pass nil for both when there is no
-- record to undo.
local function startFinish(veh, name, idx, target, rec, prev)
    if not FINISH_NAMES[idx] or not target then return false end
    if finishJob then
        say("finish: a finish job is already running - this one was skipped")
        return false
    end
    local orig, want, swaps = {}, {}, 0
    for ch = 1, 5 do
        local current = paintSlotItem(veh, FINISH_SLOTS[ch])
        if current then
            local isType = false
            for t = 1, 3 do
                if FINISH_TYPES[ch][t] == current then
                    isType = true
                    break
                end
            end
            if isType then
                orig[ch] = current
                want[ch] = FINISH_TYPES[ch][idx]
                if current ~= want[ch] then
                    swaps += 1
                    call("VEHICLE::_REMOVE_MOD_ITEM_FROM_VEHICLE", "h,u32->", veh, current)
                    call("VEHICLE::_ADD_MOD_ITEM_TO_VEHICLE", "h,u32,b->", veh, want[ch], false)
                end
            end
        end
    end
    finishJob = { veh = veh, name = name, idx = idx, orig = orig, want = want, target = target,
        rec = rec, prev = prev, phase = "finish", wait = 0.0, swapped = swaps > 0 }
    if swaps > 0 then
        say(string.format("finish: swapping %d type slot(s) to %s on the %s, then re-fitting the colour",
            swaps, FINISH_NAMES[idx], name))
    else
        say(string.format("finish: the %s already wears %s on every fitted type slot - re-fitting the colour",
            name, FINISH_NAMES[idx]))
    end
    return true
end

-- Recall: the hull is fresh, so the colour target is the saved swatch (or whatever the hull is
-- wearing when no colour is saved); the finish swap runs first and the colour re-fit after it.
local function startFinishFromRecord(veh, name, finishIdx, paintIdx)
    local target
    if paintIdx and PAINT_SWATCHES[paintIdx] then
        target = PAINT_SWATCHES[paintIdx]
    else
        target = captureColorTarget(veh)
    end
    return startFinish(veh, name, finishIdx, target, nil, nil)
end

local function tickFinishJob(_dt: number)
    local j = finishJob
    if not j then return end
    j.wait += _dt
    if not entityExists(j.veh) then
        finishJob = nil
        say(string.format("finish: the %s went away mid-finish - her record keeps the finish for the next recall", j.name))
        notice(string.format("The %s went away - the finish is saved for her next recall.", j.name), 5)
        return
    end
    if j.phase == "finish" then
        if finishWornMatch(j.veh, j) then
            j.phase = "color"
            j.wait = 0.0
            issueColorRefit(j.veh, j.target)
        elseif j.wait > 4.0 then
            j.phase = "rollback"
            j.wait = 0.0
            say(string.format("finish: the type items never settled on the %s - restoring her original finish", j.name))
            if j.rec then
                j.rec.finish = j.prev
                saveFleet()
            end
            restoreOriginalFinish(j.veh, j)
            issueColorRefit(j.veh, j.target)
        end
        return
    end
    if j.phase == "color" then
        if colorTargetMatch(j.veh, j.target) then
            finishJob = nil
            say(string.format("finish: the %s wears %s and her colour verified", j.name, FINISH_NAMES[j.idx]))
            if j.swapped then
                notice(string.format("The %s is now in %s finish. Looking sharp.", j.name, FINISH_NAMES[j.idx]), 5)
            else
                notice(string.format("The %s already wears %s finish - colour verified.", j.name, FINISH_NAMES[j.idx]), 4)
            end
            return
        end
        if j.wait > 8.0 then
            j.phase = "rollback"
            j.wait = 0.0
            say(string.format("finish: the colour did not survive the swap on the %s - restoring her original finish", j.name))
            if j.rec then
                j.rec.finish = j.prev
                saveFleet()
            end
            restoreOriginalFinish(j.veh, j)
            issueColorRefit(j.veh, j.target)
        end
        return
    end
    -- phase == "rollback": verify the restore, then report either way
    local finishOk = true
    for ch, old in pairs(j.orig) do
        if paintSlotItem(j.veh, FINISH_SLOTS[ch]) ~= old then
            finishOk = false
            break
        end
    end
    if finishOk and colorTargetMatch(j.veh, j.target) then
        finishJob = nil
        say(string.format("finish: the %s is back to her original finish and colour", j.name))
        notice(string.format("The %s kept her original finish - the new one did not take cleanly.", j.name), 6)
    elseif j.wait > 8.0 then
        finishJob = nil
        say(string.format("finish: the %s could not be stabilised after the finish change", j.name))
        notice(string.format("Something went wrong with the %s's finish - Brian is sorry.", j.name), 6)
    end
end

local function inWater(h)
    if not handleValid(h) then return nil end
    local ok, w = pcall(vise.native.call, "ENTITY::IS_ENTITY_IN_WATER", "h->b", h)
    if ok then return w end
    return nil
end
-- Normalise a model hash to 16 upper-case hex digits so the catalog's "0x.." strings compare
-- equal to whatever GET_ENTITY_MODEL hands back.
local function normModel(h)
    if type(h) ~= "string" then return nil end
    local s = h:gsub("^0[xX]", ""):upper()
    if #s == 0 or not s:match("^[0-9A-F]+$") then return nil end
    while #s < 16 do s = "0" .. s end
    return s
end
-- Leonida's proven enumeration: GET_PED_NEARBY_VEHICLES fills a buffer with a pointer to the
-- game's nearby-vehicles array; read that array (16-byte handles) and keep the entities that
-- exist and are vehicles. GET_CLOSEST_VEHICLE proved unreliable in this build (it never saw a
-- spawned hull), so this is how we find boats.
local nearbyBuf = buffer.create(8)
local function nearbyVehicles()
    local list = {}
    local ped = me()
    if not ped then return list end
    buffer.fill(nearbyBuf, 0, 0)
    local ok, err = pcall(vise.native.call, "PED::GET_PED_NEARBY_VEHICLES", "h,buf->", ped, nearbyBuf)
    if not ok then
        say("nearby: GET_PED_NEARBY_VEHICLES failed: " .. tostring(err))
        return list
    end
    local lo, hi = buffer.readu32(nearbyBuf, 0), buffer.readu32(nearbyBuf, 4)
    local addr = hi * 4294967296 + lo
    if addr < 65536 then return list end -- no array yet
    local mem = vise.memory.read(addr, 1024) or vise.memory.read(addr, 256)
    if mem == nil then return list end
    local seen = {}
    local size = buffer.len(mem)
    local off = 0
    while off + 16 <= size do
        local h = buffer.readstring(mem, off, 16)
        if not seen[h] and handleValid(h) then
            seen[h] = true
            if entityExists(h) then
                local okT, kind = pcall(vise.native.call, "ENTITY::GET_ENTITY_TYPE", "h->u32", h)
                if okT and kind == 2 then
                    table.insert(list, h)
                end
            end
        end
        off += 8
    end
    return list
end
-- The model hash of a hull as GET_ENTITY_MODEL reports it (a "0x.." string), or nil.
local function modelOf(h)
    local ok, m = pcall(vise.native.call, "ENTITY::GET_ENTITY_MODEL", "h->u64", h)
    if ok and type(m) == "string" then return m end
    return nil
end
-- Find a hull of `model` near (x,y,z) within `radius`, among the vehicles near the player.
-- `exclude` (an optional handle set) skips hulls that were already out before the spawn, so the
-- find phase locks onto the boat we just created and not a neighbour. Returns the handle.
local function findHull(model, x, y, z, radius, exclude)
    local want = normModel(model)
    if want == nil then return nil end
    local best, bestD = nil, radius * radius
    for _, h in nearbyVehicles() do
        if not (exclude and exclude[h]) and normModel(modelOf(h)) == want then
            local okc, hx, hy, hz = pcall(vise.native.call, "ENTITY::GET_ENTITY_COORDS", "h,b->v3", h, true)
            if okc and hx then
                local d = (hx - x) ^ 2 + (hy - y) ^ 2 + (hz - z) ^ 2
                if d < bestD then
                    best, bestD = h, d
                end
            end
        end
    end
    return best
end
-- ---------- store: send the hull away, then PROVE she is gone ----------
-- The delete chain (claim, DELETE_VEHICLE, DELETE_ENTITY, deferred) zeroes the handle buffer
-- when it RUNS, but 2026-12-22 a stored boat survived all of it: the game only deletes what the
-- calling script owns, and a MISSION entity is one it never clears (vise-trailer hit the same
-- wall - "the game keeps it"). So: fire the chain, check DOES_ENTITY_EXIST on the following
-- ticks, retry a few times, and if she still stands, hide her under the map out of sight and
-- collision (vise-trailer's proven answer) and hand her to the game. The fleet record keeps the
-- hull until she is PROVEN gone or hidden - forgetting it early is how a standing hull becomes
-- an untracked orphan.
-- One go at the delete chain: claim her for this script, then each delete in turn, returning
-- after the first that makes DOES_ENTITY_EXIST say she is gone (vise-trailer's delete_once).
local function deleteOnce(h)
    call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", h, true, true)
    if pcall(vise.native.call, "VEHICLE::DELETE_VEHICLE", "buf->", handleBuf(h))
        and not entityExists(h) then
        return "DELETE_VEHICLE"
    end
    if pcall(vise.native.call, "ENTITY::DELETE_ENTITY", "buf->", handleBuf(h))
        and not entityExists(h) then
        return "DELETE_ENTITY"
    end
    if pcall(vise.native.call, "ENTITY::_DELETE_ENTITY_DEFERRED", "h->", h) then
        return "deferred"
    end
    return "none"
end

-- The game keeps a mission entity she is: out of sight, out of collision, frozen under the map,
-- with a deferred delete and a release so the game can clear her like any parked car (vise-trailer).
local function hideUnderMap(h)
    call("ENTITY::SET_ENTITY_VISIBLE", "h,b->", h, false)
    call("ENTITY::SET_ENTITY_COLLISION", "h,b,b,b->", h, false, false, false)
    call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", h, true)
    local okc, hx, hy = pcall(vise.native.call, "ENTITY::GET_ENTITY_COORDS", "h,b->v3", h, true)
    if okc and hx then
        call("ENTITY::SET_ENTITY_COORDS", "h,v3,b,b,b,b,f32->", h, hx, hy, -150.0,
            false, false, false, false, 0.0)
    end
    call("ENTITY::_DELETE_ENTITY_DEFERRED", "h->", h)
    call("ENTITY::SET_VEHICLE_AS_NO_LONGER_NEEDED", "buf->", handleBuf(h))
end

local deleteJob = nil -- { veh, name, rec, wait } while a stored hull is being put away
-- How long a queued (deferred) delete gets to land before we conclude the game keeps her and
-- hide her. Our boats are mission entities and the game never deletes those (five straight
-- passes said "deferred" and she stood - 2026-12-22), so there is nothing to gain by retrying:
-- one short grace, then straight to the hide. A boat that CAN be deleted is confirmed gone
-- inside deleteOnce (or within a tick or two), well under this window.
local DELETE_GRACE = 1.5

-- Fire the chain once and start verifying on the next ticks. The caller keeps the fleet's record
-- tied to the hull until the job proves her gone (or hidden) - never before.
local function startDelete(h, name, rec)
    local how = deleteOnce(h)
    deleteJob = { veh = h, name = name, rec = rec, wait = 0.0 }
    say(string.format("store: sending the %s (hull %s) away - first pass said %s",
        name, hullTag(h), how))
end

local function tickDelete(_dt: number)
    local j = deleteJob
    if not j then return end
    j.wait += _dt
    if not handleValid(j.veh) or not entityExists(j.veh) then
        say(string.format("store: the %s (hull %s) is gone for real", j.name, hullTag(j.veh)))
        if j.rec then j.rec.veh = nil end
        saveFleet()
        deleteJob = nil
        return
    end
    if j.wait < DELETE_GRACE then return end -- let a queued delete land
    -- She survived the chain: the game keeps mission entities. Take her out of the world the
    -- only way left - hidden, frozen, under the map - so "stored" is true where it matters.
    hideUnderMap(j.veh)
    say(string.format("store: the %s (hull %s) could not be removed - the game keeps it; hidden under the map",
        j.name, hullTag(j.veh)))
    if j.rec then j.rec.veh = nil end
    saveFleet()
    -- No second info box: the "Brian is storing the..." hint from storeBoat is the only one the
    -- player sees (2026-12-22: one box, not two). The outcome still goes to the log.
    deleteJob = nil
end

-- A boat that was out (state "a") but whose hull is gone - destroyed, sunk, or a record left
-- over from a previous session - goes back to "stored", so the fleet stays truthful and the
-- player can recall it again, GTA-style. Run periodically and whenever a fleet menu opens.
local function reconcileFleet()
    local changed = false
    for _, b in ipairs(fleet) do
        if b.state == "a" and (b.veh == nil or not entityExists(b.veh)) then
            local c = catalogFor(b.model)
            say(string.format("fleet: the %s is gone (hull %s) - back in storage",
                c and c.name or "boat", hullTag(b.veh)))
            b.state = "s"
            b.veh = nil
            changed = true
        elseif b.state == "s" and b.veh and not entityExists(b.veh) then
            -- A record still holding a hull that is no longer there (e.g. the script reloaded
            -- mid-store): drop the stale handle so the fleet stays clean.
            b.veh = nil
            changed = true
        end
    end
    if changed then saveFleet() end
end

-- One recall runs at a time; the tick walks these phases (leonida's load/create/find machine).
local spawning = nil -- { idx, model, name, phase, wait }

local function failRecall(why)
    if spawning then
        say("recall failed: " .. why)
        notice("Brian couldn't bring the " .. spawning.name .. " out: " .. why .. ".", 6)
        spawning = nil
    end
end

local function startRecall(index)
    if spawning then
        notice("Brian is still bringing out your last boat - one at a time.", 4)
        return
    end
    local b = fleet[index]
    if not b then return end
    if deleteJob and deleteJob.rec == b then
        notice("Brian is still putting her away - one at a time.", 4)
        return
    end
    if b.state == "a" and entityExists(b.veh) then
        notice("That boat is already out on the water.", 4)
        return
    end
    -- One boat on the water at a time: if another hull is already out, Brian puts her away
    -- before bringing this one out. If the player is still aboard that boat, refuse rather
    -- than strand them mid-water.
    local activeIdx = nil
    for i, ob in ipairs(fleet) do
        if i ~= index and ob.state == "a" and ob.veh and entityExists(ob.veh) then
            activeIdx = i
            break
        end
    end
    if activeIdx then
        local ob = fleet[activeIdx]
        local oc = catalogFor(ob.model)
        local oname = oc and oc.name or "boat"
        local drv = call("VEHICLE::GET_DRIVER_OF_VEHICLE", "h->h", ob.veh)
        local ped = me()
        if drv ~= nil and ped ~= nil and drv == ped then
            notice(string.format("Step out of the %s first - Brian will bring another out after.", oname), 5)
            return
        end
        ob.state = "s"
        saveFleet()
        startDelete(ob.veh, oname, ob)
        say(string.format("recall: putting the %s away first - one boat at a time", oname))
    end
    local c = catalogFor(b.model)
    local name = c and c.name or "boat"
    local sx, sy, sz, spotName, camYaw = getRecallSpot()
    say(string.format("recall: landing at (%.1f, %.1f, %.1f) - %s%s", sx, sy, sz, spotName,
        camYaw and string.format(" (look yaw %.0f deg)", camYaw) or ""))
    -- Maybe an old hull of ours never went away: re-link it instead of spawning a twin. Only a
    -- hull that is a mission entity (one WE spawned) counts - a same-model ambient boat in the
    -- water nearby is not yours. (2026-12-22: an ambient S23 CCS near the dock was re-linked and
    -- the player's boat never appeared; worse, storing it afterwards deleted the stranger's hull.)
    local existing = findHull(b.model, sx, sy, sz, FIND_RADIUS)
    if existing then
        if isMissionEntity(existing) then
            b.state = "a"
            b.veh = existing
            saveFleet()
            -- An old hull of ours still out there: bring it to the player. (2026-12-22: a
            -- re-link reported the recall done while the boat was still in the water elsewhere.)
            local moved = moveHullTo(existing, sx, sy, sz)
            notice(string.format("The %s was already out - I've tied her up again.", name), 4)
            say(string.format("recall: re-linked the %s (hull %s), %s",
                name, hullTag(existing), moved and "now next to you" or "left where she was"))
            if b.finish then
                startFinishFromRecord(existing, name, b.finish, b.paint)
            elseif b.paint then
                startPaint(existing, b.paint, name, true)
            end
            return
        end
        say("recall: a same-model boat nearby is not ours (hull " .. hullTag(existing) ..
            ", not a mission entity) - spawning a fresh " .. name)
    end
    -- Remember what is already out so the find phase adopts only the boat we are about to make.
    local known = {}
    for _, h in nearbyVehicles() do known[h] = true end
    -- Diagnostic: how many same-model mission hulls are already out near the player? A second
    -- one would be an orphan from an earlier store that never really died (twins show up here).
    local outThere = 0
    for _, h in nearbyVehicles() do
        local m = call("ENTITY::GET_ENTITY_MODEL", "h->u64", h)
        if type(m) == "string" and normModel(m) == b.model and isMissionEntity(h) then
            outThere += 1
        end
    end
    if outThere > 0 then
        say(string.format("recall: %d same-model mission hull(s) already out near you", outThere))
    end
    spawning = { idx = index, model = b.model, name = name, sx = sx, sy = sy, sz = sz,
        phase = "load", wait = 0.0, known = known }
    notice(string.format("Brian is bringing out the %s...", name), 4)
    say(string.format("recall: %s (model %s) -> %s (%.1f, %.1f, %.1f) hdg %.2f",
        name, b.model, spotName, sx, sy, sz, RECALL_HEADING))
end

local function tickSpawning(dt)
    local s = spawning
    if not s then return end
    s.wait += dt
    if s.phase == "load" then
        if s.wait > MODEL_LOAD_TIMEOUT then
            failRecall("her model never loaded")
            return
        end
        call("STREAMING::REQUEST_MODEL", "u64->", s.model) -- keep asking until it loads
        local loaded, err = call("STREAMING::HAS_MODEL_LOADED", "u64->b", s.model)
        if err == nil and loaded == true then
            s.phase, s.wait = "create", 0.0
        end
    elseif s.phase == "create" then
        if s.wait > CREATE_TIMEOUT then
            failRecall("the slip was busy")
            return
        end
        local taken, err = call("VISE::_CREATE_VEHICLE", "u64,v3,f32->i32",
            s.model, s.sx, s.sy, s.sz, RECALL_HEADING)
        if err == nil and taken == 0 then
            return -- queue busy: try again next tick
        elseif err == nil and taken == 1 then
            s.phase, s.wait = "find", 0.0
        else
            local what = "an error"
            if err == nil then what = tostring(taken) end
            failRecall("the crane answered " .. what)
        end
    elseif s.phase == "find" then
        if s.wait > FIND_TIMEOUT then
            failRecall("she was created but never surfaced")
            return
        end
        local hull = findHull(s.model, s.sx, s.sy, s.sz, FIND_RADIUS, s.known)
        if hull then
            call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", hull, true, true)
            s.hull = hull
            s.spots = recallFallbackSpots(s.sx, s.sy, s.sz)
            s.tried = 0
            s.phase, s.wait = "settle", 0.0
        end
    elseif s.phase == "settle" then
        -- She surfaced - now make sure she is actually afloat. A blind player offset dropped
        -- her on the dock or on land (2026-12-22), so when she is not in water we walk her
        -- around the player to the next spot that is, instead of handing over a grounded hull.
        local hull = s.hull
        if not handleValid(hull) then
            failRecall("she never made it to solid ground")
            return
        end
        local w = inWater(hull)
        if w == true or s.tried >= #s.spots then
            local b = fleet[s.idx]
            if b then
                b.state = "a"
                b.veh = hull
                saveFleet()
                if b.finish then
                    startFinishFromRecord(hull, s.name, b.finish, b.paint)
                elseif b.paint then
                    startPaint(hull, b.paint, s.name, true)
                end
            end
            local okc, hx, hy, hz = pcall(vise.native.call, "ENTITY::GET_ENTITY_COORDS", "h,b->v3", hull, true)
            local posStr = "n/a"
            if okc and hx then posStr = string.format("%.1f, %.1f, %.1f", hx, hy, hz) end
            say(string.format("recall: the %s is out (hull %s) at (%s) inWater=%s",
                s.name, hullTag(hull), posStr, tostring(inWater(hull))))
            notice(string.format("The %s is right next to you.", s.name), 5)
            spawning = nil
        elseif s.wait > 1.0 then
            -- Not afloat: try the next spot around the player.
            s.tried += 1
            local spot = s.spots[s.tried]
            s.wait = 0.0
            local ok = moveHullTo(hull, spot[1], spot[2], spot[3])
            say(string.format("recall: she was not afloat - moved to (%.1f, %.1f, %.1f): %s",
                spot[1], spot[2], spot[3], ok and "placed" or "the game refused"))
        end
    end
end

local function storeBoat(index)
    local b = fleet[index]
    if not b then return end
    if deleteJob and deleteJob.rec == b then
        notice("Brian is still putting her away - one at a time.", 4)
        return
    end
    local c = catalogFor(b.model)
    local name = c and c.name or "boat"
    if b.state ~= "a" or not b.veh or not entityExists(b.veh) then
        b.state = "s"
        b.veh = nil
        saveFleet()
        notice(string.format("The %s is already at the marina.", name), 4)
        return
    end
    -- Don't yank a boat out from under the player.
    local drv, derr = call("VEHICLE::GET_DRIVER_OF_VEHICLE", "h->h", b.veh)
    local ped = me()
    if derr == nil and drv ~= nil and ped ~= nil and drv == ped then
        notice("Step out of the boat first, then Brian will store it.", 4)
        return
    end
    -- Fire the delete, but keep the record tied to the hull until the job proves she is gone:
    -- forgetting the hull early is how a standing boat becomes an untracked orphan.
    b.state = "s"
    saveFleet()
    startDelete(b.veh, name, b)
    notice(string.format("Brian is storing the %s...", name), 3)
end

-- ---------- appearance scan (research for the respray/paint shop) ----------
-- This build has no vehicle-colour natives (no SET_VEHICLE_COLOR / SET_VEHICLE_COLOURS): a boat's
-- look is built from equipment / mod items - hashes fitted to slots with _ADD_MOD_ITEM_TO_VEHICLE,
-- the same system the original mod's paint shop used. Before a paint shop can offer real colours we
-- must learn what slots and items each boat actually has in this build. This READ-ONLY scan logs,
-- for one recalled boat: its model, the item fitted in each known paint slot, every mod slot, every
-- fitted item, every kit item (the options that could be fitted) and any presets. It never fits or
-- removes anything, so it is safe to run.
--
-- The game returns these lists as script arrays (a pointer written into a buffer, like
-- GET_PED_NEARBY_VEHICLES). Layout seen in game by leonida-patrol on 2026-12-12: +0x08 u32 count,
-- +0x28 first u32 element (stride 4). NOTE: _GET_MOD_ITEMS_FOR_SLOT is deliberately NOT used - with
-- a null filter it crashed the game (leonida, 2026-12-12); instead every item is read and grouped by
-- its slot with _GET_VEHICLE_MOD_ITEM_SLOT.

-- The paint slots to probe by name: leonida's four PAINT slots first, then the original mod's
-- remaining paint slots (src/Paint.h), in case this build uses them too.
local SCAN_PAINT_SLOTS = {
    { "paint1", 0xFDB508CB }, { "paint2", 0x96853611 }, { "paint3", 0x5A3D8325 }, { "paint4", 0x32A87BF6 },
    { "paint5", 0xACE68306 }, { "paint6", 0x7F520968 }, { "paint7", 0x05271C29 }, { "paint8", 0xE2A9482F },
    { "paint9", 0x68DBE4F2 }, { "paint10", 0xCA4430C4 }, { "paint11", 0x69D2023B }, { "paint12", 0x805D8F10 },
}
local SCAN_RADIUS = 80.0 -- metres: how far an active boat may be and still be scanned

-- A u32 hash as 8 hex digits, or "empty" for the 0 / 0xFFFFFFFF sentinels the game uses for
-- "no item in this slot".
local function hashOrEmpty(v)
    local n
    if type(v) == "number" then
        n = v
    elseif type(v) == "string" then
        n = tonumber(v, 16)
    end
    if n == 0 or n == 4294967295 then return "empty" end
    if type(v) == "number" then return string.format("%08X", math.floor(v)) end
    if type(v) == "string" then return v:upper() end
    return tostring(v)
end

-- Read one of the game's script-array natives (slots / items / presets / kit). Returns a list of
-- u32 hashes, or nil if the native failed or returned nothing.
local scanBuf = buffer.create(8)
local function readArray(label, native, sig, veh)
    buffer.fill(scanBuf, 0, 0)
    local ok, err = pcall(vise.native.call, native, sig, veh, scanBuf)
    if not ok then
        say("scan: " .. label .. " FAILED: " .. tostring(err))
        return nil
    end
    local addr = buffer.readu32(scanBuf, 4) * 4294967296 + buffer.readu32(scanBuf, 0)
    if addr < 65536 then
        say("scan: " .. label .. ": no array")
        return nil
    end
    local head = vise.memory.read(addr, 64)
    if head == nil then
        say("scan: " .. label .. ": header unreadable")
        return nil
    end
    local count = buffer.readu32(head, 8)
    if count > 2000 then
        say("scan: " .. label .. ": odd count " .. tostring(count))
        return nil
    end
    local mem = vise.memory.read(addr, 0x28 + count * 4)
    if mem == nil then
        say("scan: " .. label .. ": data unreadable")
        return nil
    end
    local list = {}
    for k = 0, count - 1 do
        table.insert(list, buffer.readu32(mem, 0x28 + k * 4))
    end
    return list
end

-- Log a flat list of hashes, 12 per line.
local function scanLogList(label, list)
    say(string.format("scan: %s: %d entries", label, #list))
    local row = {}
    for k, h in ipairs(list) do
        table.insert(row, string.format("%08X", h))
        if #row == 12 or k == #list then
            say("scan:   " .. table.concat(row, " "))
            row = {}
        end
    end
end

-- The nearest active fleet boat with a hull we can read (within SCAN_RADIUS), or nil.
local function pickScanTarget()
    local px, py, pz = myPos()
    if not px then return nil, nil end
    local best, bestD, bestName = nil, SCAN_RADIUS * SCAN_RADIUS, nil
    for i, b in ipairs(fleet) do
        if b.state == "a" and b.veh and entityExists(b.veh) then
            local okc, hx, hy, hz = pcall(vise.native.call, "ENTITY::GET_ENTITY_COORDS", "h,b->v3", b.veh, true)
            if okc and hx then
                local d = (hx - px) ^ 2 + (hy - py) ^ 2 + (hz - pz) ^ 2
                if d < bestD then
                    local c = catalogFor(b.model)
                    best, bestD = b.veh, d
                    bestName = c and c.name or ("boat " .. i)
                end
            end
        end
    end
    return best, bestName
end

-- The scan runs as a small two-pass job driven by the tick (grouping ~150 items by slot is 2 native
-- calls each, so it is spread out instead of hitching one frame): pass 1 = fitted items, pass 2 =
-- kit items (what could be fitted). `scan` is nil when no scan is running.
local scan = nil

local function scanLogGrouped(label, by_slot, order)
    say(string.format("scan: %s, grouped by slot:", label))
    for _, slot in ipairs(order) do
        local items = by_slot[slot]
        say(string.format("scan:   slot %08X (%d):", slot, #items))
        for i = 1, #items, 12 do
            local row = {}
            for k = i, math.min(i + 11, #items) do
                table.insert(row, items[k])
            end
            say("scan:     " .. table.concat(row, " "))
        end
    end
end

local function startScan()
    if scan then
        notice("A scan is already running.", 3)
        return
    end
    local veh, name = pickScanTarget()
    if not veh then
        notice("Recall a boat from My fleet, stand near her, then run the scan.", 6)
        say("scan: no active boat nearby to scan")
        return
    end
    say(string.format("scan: === appearance scan of the %s (hull %s) ===", name, hullTag(veh)))
    say("scan: model " .. tostring(modelOf(veh)))
    -- what is fitted in each known paint slot right now
    for _, s in ipairs(SCAN_PAINT_SLOTS) do
        local item, err = call("VEHICLE::_GET_CURRENT_MOD_ITEM_IN_SLOT_ON_VEHICLE", "h,u32->u32", veh, s[2])
        if err == nil then
            say(string.format("scan: slot %s (%08X) current: %s", s[1], s[2], hashOrEmpty(item)))
        else
            say(string.format("scan: slot %s (%08X) read failed: %s", s[1], s[2], tostring(err)))
        end
    end
    -- Finish/type report (read-only): what the hull's five type slots wear right now. (The first
    -- version of this diagnostic asked _IS_MOD_INSTALLED_ON_VEHICLE per type item, but that
    -- native answers "is this slot occupied", not "is this exact item fitted" - it claimed
    -- matte_metallic on a hull the grouped list showed wearing gloss. Reading the slot's item
    -- and matching it against the channel's three type items is the truthful way.)
    say("scan: --- finish/type report ---")
    for ch = 1, 5 do
        local item = paintSlotItem(veh, FINISH_SLOTS[ch])
        local fitted = "none"
        if item then
            fitted = "other (" .. hashOrEmpty(item) .. ")"
            for t = 1, 3 do
                if FINISH_TYPES[ch][t] == item then
                    fitted = FINISH_NAMES[t] .. " (" .. hashOrEmpty(item) .. ")"
                end
            end
        end
        say(string.format("scan: finish ch%d (slot %s): %s", ch, hashOrEmpty(FINISH_SLOTS[ch]), fitted))
    end
    local worn, layers = finishWorn(veh)
    say(string.format("scan: finish summary: %d of 5 type slots fitted, majority = %s",
        layers, worn and FINISH_NAMES[worn] or "none"))
    -- the slots, the presets, then the fitted items (grouped on the following ticks)
    local slots = readArray("mod-slots", "VEHICLE::_GET_MOD_SLOTS_FOR_VEHICLE", "h,buf->", veh)
    if slots then scanLogList("mod-slots", slots) end
    local presets = readArray("presets", "VEHICLE::_GET_POSSIBLE_PRESETS_FOR_VEHICLE", "h,buf->", veh)
    if presets then scanLogList("presets", presets) end
    local items = readArray("fitted items", "VEHICLE::_GET_MOD_ITEMS_ON_VEHICLE", "h,buf->", veh)
    if items == nil then
        notice("Brian could not read that boat's items.", 5)
        say("scan: fitted items unreadable - aborting")
        return
    end
    scan = { veh = veh, name = name, label = "fitted items", items = items, at = 1,
        by_slot = {}, order = {}, pass = 1 }
    notice(string.format("Scanning the %s - the results go to vise.log.", name), 4)
end

local function tickScan()
    local j = scan
    if not j then return end
    -- group up to 40 items this tick (2 natives each), then log the pass and move on
    local last = math.min(#j.items, j.at + 39)
    for k = j.at, last do
        local item = j.items[k]
        local okS, slot = pcall(vise.native.call, "VEHICLE::_GET_VEHICLE_MOD_ITEM_SLOT", "u32->u32", item)
        local okI, inst = pcall(vise.native.call, "VEHICLE::_IS_MOD_INSTALLED_ON_VEHICLE", "h,u32->b", j.veh, item)
        if not okS or type(slot) ~= "number" then slot = 0 end
        if j.by_slot[slot] == nil then
            j.by_slot[slot] = {}
            table.insert(j.order, slot)
        end
        local mark = ""
        if okI and inst == true then mark = "*" end
        table.insert(j.by_slot[slot], string.format("%08X%s", item, mark))
    end
    j.at = last + 1
    if j.at <= #j.items then return end -- more to group next tick
    scanLogGrouped(j.label, j.by_slot, j.order)
    if j.pass == 1 then
        -- second pass: everything the boat's mod kit offers (the paint options we could fit)
        local kit = readArray("kit items", "VEHICLE::_GET_MOD_KIT_ITEMS", "h,buf->b", j.veh)
        if kit == nil then
            scan = nil
            notice("Scan done (kit list unreadable - see vise.log).", 6)
            say("scan: kit items unreadable - done")
            return
        end
        scan = { veh = j.veh, name = j.name, label = "kit items (could be fitted)", items = kit,
            at = 1, by_slot = {}, order = {}, pass = 2 }
        say("scan: now the kit items (what could be fitted)")
    else
        scan = nil
        say("scan: done")
        notice("Appearance scan done - everything is in vise.log.", 6)
    end
end

-- ---------- menu text (this VISE serves custom words by hash) ----------
-- The game's list menu shows text labels; this build has no VISE::_SET_TEXT_LABEL, so each
-- row's words are served under our own joaat hash via vise.gameui.text_set, and the menu
-- rows are those hashes (the bank-heist/vicehustling pattern).
local rowHashes = {} -- words -> hash | false (false = text_set refused for it)
local function rowLabel(words: string): number?
    local g = (vise :: any).gameui
    if type(g) ~= "table" or type(g.text_set) ~= "function" then return nil end
    local cached = rowHashes[words]
    if cached ~= nil then
        if cached == false then return nil end
        return cached
    end
    local oko, hash = pcall(vise.joaat, "marina_" .. words)
    if not oko or type(hash) ~= "number" or hash <= 0 then
        rowHashes[words] = false
        return nil
    end
    local okt, set = pcall(g.text_set, hash, string.upper(words))
    if not (okt and set ~= false and set ~= nil) then
        say("menu: text_set refused for \"" .. words .. "\": " .. tostring(set))
        rowHashes[words] = false
        return nil
    end
    rowHashes[words] = hash
    return hash
end
-- descs: { { text = words, enabled = boolean? }, ... } -> GameUI rows (hashes) or nil
local function gameRows(descs: { { text: string, enabled: boolean? } }): { any }?
    local rows = {}
    for i, d in ipairs(descs) do
        local h = rowLabel(d.text)
        if h == nil then return nil end
        if d.enabled == false then
            rows[i] = { text = h, enabled = false }
        else
            rows[i] = h
        end
    end
    return rows
end
local function openList(descs: { { text: string, enabled: boolean? } },
        on_select: (number) -> ())
    if not okUI then
        vise.log("brians-marina: the menu needs game_ui.luau from VISE's scripts/lib")
        return false
    end
    -- v0.3.19 diagnostic: every menu flows through here, so log WHICH menu is opening (its row
    -- words identify it) and WHICH row index the player actually picks. A mis-routed selection -
    -- Active boat showing the buy list - becomes visible in vise.log as the open rows + the picked
    -- row. Temporary; removed once the routing is confirmed.
    local preview = {}
    for i, d in ipairs(descs) do preview[#preview + 1] = tostring(d.text) end
    local previewText = table.concat(preview, " | ")
    if #previewText > 220 then previewText = string.sub(previewText, 1, 217) .. "..." end
    say(string.format("menu: open (%d rows): %s", #descs, previewText))
    local function traced(index: number)
        local words = descs[index] and tostring(descs[index].text) or "?"
        say(string.format("menu: picked row %d (%s)", index, words))
        on_select(index)
    end
    local rows = gameRows(descs)
    if rows == nil then
        -- No served text in this build: fall back to plain words, which need the missing
        -- VISE::_SET_TEXT_LABEL - the failure will be logged by GameUI.menu.
        rows = descs
    end
    local ok, err = GameUI.menu(rows, { on_select = traced })
    if not ok then say("menu: " .. tostring(err)) end
    return ok
end

-- ---------- menus ----------
local function tryBuy(boat)
    if isOwned(boat.model) then
        notice(string.format("You already have a %s - Brian keeps one of each hull.", boat.name), 5)
        return
    end
    if #fleet >= MAX_FLEET then
        notice("Your fleet is full (" .. MAX_FLEET .. "/" .. MAX_FLEET .. ").", 4)
        return
    end
    local cash = getMoney()
    if not cash then
        notice("Brian could not check your account.", 4)
        return
    end
    if cash < boat.price then
        notice(string.format("The %s costs %s. You have %s.", boat.name,
            moneyText(boat.price), moneyText(cash)), 5)
        return
    end
    if not spend(boat.price) then
        notice("Brian could not charge your account.", 4)
        return
    end
    table.insert(fleet, { model = boat.model, price = boat.price, state = "s" })
    if not saveFleet() then
        table.remove(fleet)  -- undo the record...
        credit(boat.price)   -- ...and refund what Brian charged
        notice("Brian charged you but could not keep the record - refunded.", 6)
        return
    end
    say(string.format("bought the %s for %d", boat.name, boat.price))
    notice(string.format("Bought the %s for %s. It is stored at the marina - recall it from My fleet to bring her out.",
        boat.name, moneyText(boat.price)), 6)
end

local function openBuyMenu(page)
    page = page or 1
    -- Only hulls Brian does not already have in your fleet: one ownership per model, and a sold
    -- boat walks back onto this list. Pagination runs on this filtered list, not the raw catalog.
    local list = {}
    for _, b in ipairs(CATALOG) do
        if not isOwned(b.model) then table.insert(list, b) end
    end
    local descs = {}
    if #list == 0 then
        table.insert(descs, { text = "You own every boat Brian has - sell one to buy it again." })
        openList(descs, function() end)
        return
    end
    local first = (page - 1) * PAGE_SIZE + 1
    local last = math.min(first + PAGE_SIZE - 1, #list)
    for i = first, last do
        local b = list[i]
        table.insert(descs, { text = string.format("%s - %s", b.name, moneyText(b.price)) })
    end
    table.insert(descs, { text = "Previous page", enabled = page > 1 })
    table.insert(descs, { text = "Next page", enabled = last < #list })
    local boatRows = last - first + 1 -- the nav rows sit right after the boat rows
    openList(descs, function(index: number)
        if index <= boatRows then
            local boat = list[first + index - 1]
            openList({
                { text = string.format("Buy the %s for %s", boat.name, moneyText(boat.price)) },
                { text = "Back" },
            }, function(choice: number)
                if choice == 1 then tryBuy(boat) else openBuyMenu(page) end
            end)
        elseif index == boatRows + 1 and page > 1 then
            openBuyMenu(page - 1)
        elseif index == boatRows + 2 and last < #list then
            openBuyMenu(page + 1)
        end
    end)
end

local function openFleetMenu()
    reconcileFleet() -- keep the shown states truthful (a destroyed boat goes back to storage)
    local descs = {}
    for i, b in ipairs(fleet) do
        local c = catalogFor(b.model)
        local name = c and c.name or ("Boat " .. i)
        local state = "stored at the marina"
        if b.state == "a" then state = "out on the water" end
        table.insert(descs, { text = string.format("%s - %s - %s", name, moneyText(b.price), state) })
    end
    if #descs == 0 then
        table.insert(descs, { text = "No boats yet - buy one from Brian!" })
    end
    openList(descs, function(index: number)
        local b = fleet[index]
        if not b then
            notice("Brian takes good care of empty docks. See you at the buy menu!", 4)
            return
        end
        local c = catalogFor(b.model)
        local name = c and c.name or ("Boat " .. index)
        local out = b.state == "a"
        local actionText
        if out then
            actionText = string.format("Store the %s - put her away", name)
        else
            actionText = string.format("Recall the %s - bring her out", name)
        end
        openList({
            { text = actionText },
            { text = "Back" },
        }, function(choice: number)
            if choice == 1 then
                if out then storeBoat(index) else startRecall(index) end
            else
                openFleetMenu()
            end
        end)
    end)
end

-- ---------- sell (M4: Brian buys a stored boat back for 45% of what it cost) ----------
local function trySell(index)
    local b = fleet[index]
    if not b then return end
    if deleteJob and deleteJob.rec == b then
        notice("Brian is still putting her away - give her a moment.", 4)
        return
    end
    if b.state == "a" then
        notice("That boat is out on the water - store it first and Brian will buy her back.", 5)
        return
    end
    local c = catalogFor(b.model)
    local name = c and c.name or ("Boat " .. index)
    local cash = resaleOf(b.price)
    -- Drop the record and persist BEFORE paying, so a storage failure never costs the player
    -- the boat or the money (mirrors tryBuy's rollback).
    local removed = table.remove(fleet, index)
    if not saveFleet() then
        table.insert(fleet, index, removed)
        notice("Brian could not keep the record - the sale did not go through.", 5)
        say(string.format("sell: storage failed for the %s - sale aborted", name))
        return
    end
    credit(cash)
    say(string.format("sold the %s for %d (paid %d)", name, cash, b.price))
    notice(string.format("Sold the %s for %s. Thanks for the business!", name, moneyText(cash)), 6)
end

local function openSellMenu()
    reconcileFleet() -- truthful states first (a destroyed boat becomes sellable storage)
    local sellable = {}
    for i, b in ipairs(fleet) do
        if b.state ~= "a" and not (deleteJob and deleteJob.rec == b) then
            table.insert(sellable, i)
        end
    end
    local descs = {}
    for _, i in ipairs(sellable) do
        local b = fleet[i]
        local c = catalogFor(b.model)
        local name = c and c.name or ("Boat " .. i)
        table.insert(descs, { text = string.format("%s - %s", name, moneyText(resaleOf(b.price))) })
    end
    if #descs == 0 then
        table.insert(descs, { text = "No stored boats to sell - store one from My fleet." })
    end
    openList(descs, function(index: number)
        if index > #sellable then return end -- the empty-fleet message: nothing to sell
        local fi = sellable[index]
        local b = fleet[fi]
        if not b then openSellMenu() return end
        local c = catalogFor(b.model)
        local name = c and c.name or ("Boat " .. fi)
        openList({
            { text = string.format("Sell the %s for %s?", name, moneyText(resaleOf(b.price))) },
            { text = "Back" },
        }, function(choice: number)
            if choice == 1 then trySell(fi) else openSellMenu() end
        end)
    end)
end

-- ---------- respray shop (61 colours from the original's palette; free, like the original) ----------
local PAINT_PAGE = 10 -- colours per page (the list menu holds 12 rows: + prev + next)
local openPaintShop -- forward: menus bounce back here when the boat is gone
local openColorMenu -- forward: openPaintKindMenu opens the colour list
local openPaintKindMenu -- forward: openFinishMenu's Back bounces here

local function tryPaint(index, swatch)
    local b = fleet[index]
    if not b then return end
    if finishJob then
        notice("Brian is still verifying a finish job - one paint job at a time.", 4)
        return
    end
    local c = catalogFor(b.model)
    local name = c and c.name or ("Boat " .. index)
    b.paint = swatch
    if not saveFleet() then
        b.paint = nil
        notice("Brian could not keep the record - the respray was not saved.", 5)
        return
    end
    if b.state == "a" and b.veh and entityExists(b.veh) then
        -- live: fit now, the tick verifies over the next seconds and tells us how it went
        startPaint(b.veh, swatch, name, true)
        notice(string.format("Brian is laying the %s on her...", PAINT_NAMES[swatch]), 3)
    else
        say(string.format("respray: the %s will wear %s (swatch %d) when recalled", name, PAINT_NAMES[swatch], swatch))
        notice(string.format("Saved - the %s will wear %s the next time she is recalled.", name, PAINT_NAMES[swatch]), 5)
    end
end

-- Put a finish (gloss / metallic / matte metallic) on a boat. The type swap can strip the paired
-- colour, so a live boat runs the full job: swap, re-fit the colour she is wearing, verify, and
-- roll back if the colour does not come back. Stored boats just keep the record for recall.
local function tryFinish(index, finishIdx)
    local b = fleet[index]
    if not b then return end
    if paintJob or finishJob then
        notice("Brian is still verifying a paint job - one at a time.", 4)
        return
    end
    local c = catalogFor(b.model)
    local name = c and c.name or ("Boat " .. index)
    if b.state == "a" and b.veh and entityExists(b.veh) then
        local _, layers = finishWorn(b.veh)
        if layers == 0 then
            notice("That hull has no finish layer fitted - nothing to change on her.", 5)
            say(string.format("finish: the %s has no type items fitted - record left alone", name))
            return
        end
        local prev = b.finish
        b.finish = finishIdx
        if not saveFleet() then
            b.finish = prev
            notice("Brian could not keep the record - the finish was not saved.", 5)
            return
        end
        local target = captureColorTarget(b.veh)
        if startFinish(b.veh, name, finishIdx, target, b, prev) then
            notice(string.format("Brian is laying the %s finish on her...", FINISH_NAMES[finishIdx]), 3)
        end
    else
        local prev = b.finish
        b.finish = finishIdx
        if not saveFleet() then
            b.finish = prev
            notice("Brian could not keep the record - the finish was not saved.", 5)
            return
        end
        say(string.format("finish: the %s will wear %s finish when recalled", name, FINISH_NAMES[finishIdx]))
        notice(string.format("Saved - the %s will wear %s finish the next time she is recalled.", name, FINISH_NAMES[finishIdx]), 5)
    end
end

local function openFinishMenu(index)
    local b = fleet[index]
    if not b then openPaintShop() return end
    local c = catalogFor(b.model)
    local name = c and c.name or ("Boat " .. index)
    local worn = nil
    if b.state == "a" and b.veh and entityExists(b.veh) then
        worn = finishWorn(b.veh)
    end
    local cur = b.finish or worn
    local descs = {}
    for t = 1, 3 do
        local mark = ""
        if cur == t then mark = " (current)" end
        table.insert(descs, { text = FINISH_NAMES[t] .. mark })
    end
    table.insert(descs, { text = string.format("Finish for the %s", name) })
    table.insert(descs, { text = "Back" })
    openList(descs, function(sel: number)
        if sel <= 3 then
            openList({
                { text = string.format("Put %s finish on the %s?", FINISH_NAMES[sel], name) },
                { text = "Back" },
            }, function(choice: number)
                if choice == 1 then tryFinish(index, sel) else openFinishMenu(index) end
            end)
        else
            openPaintKindMenu(index)
        end
    end)
end

openColorMenu = function(index, page)
    page = page or 1
    local b = fleet[index]
    if not b then openPaintShop() return end
    local c = catalogFor(b.model)
    local name = c and c.name or ("Boat " .. index)
    local descs = {}
    local first = (page - 1) * PAINT_PAGE + 1
    local last = math.min(first + PAINT_PAGE - 1, #PAINT_SWATCHES)
    for i = first, last do
        local mark = ""
        if b.paint == i then mark = " (current)" end
        table.insert(descs, { text = PAINT_NAMES[i] .. mark })
    end
    table.insert(descs, { text = "Previous page", enabled = page > 1 })
    table.insert(descs, { text = "Next page", enabled = last < #PAINT_SWATCHES })
    local colorRows = last - first + 1 -- the nav rows sit right after the colour rows
    openList(descs, function(sel: number)
        if sel <= colorRows then
            local ci = first + sel - 1
            openList({
                { text = string.format("Respray the %s in %s?", name, PAINT_NAMES[ci]) },
                { text = "Back" },
            }, function(choice: number)
                if choice == 1 then tryPaint(index, ci) else openColorMenu(index, page) end
            end)
        elseif sel == colorRows + 1 and page > 1 then
            openColorMenu(index, page - 1)
        elseif sel == colorRows + 2 and last < #PAINT_SWATCHES then
            openColorMenu(index, page + 1)
        end
    end)
end

-- After picking a boat: colour or finish? Each opens its own list. The rows also show what the
-- boat is wearing now - the record for colour, and for finish the record or (on a live boat with
-- no record yet) what her type slots are actually wearing.
openPaintKindMenu = function(index)
    local b = fleet[index]
    if not b then openPaintShop() return end
    local colorLabel = "stock paint"
    if b.paint then colorLabel = PAINT_NAMES[b.paint] end
    local finishLabel = "not set"
    if b.finish then
        finishLabel = FINISH_NAMES[b.finish]
    elseif b.state == "a" and b.veh and entityExists(b.veh) then
        local worn = finishWorn(b.veh)
        if worn then finishLabel = FINISH_NAMES[worn] end
    end
    openList({
        { text = string.format("Colour - %s", colorLabel) },
        { text = string.format("Finish - %s", finishLabel) },
        { text = "Back" },
    }, function(sel: number)
        if sel == 1 then
            openColorMenu(index, 1)
        elseif sel == 2 then
            openFinishMenu(index)
        else
            openPaintShop()
        end
    end)
end

openPaintShop = function()
    reconcileFleet() -- truthful states first
    local descs = {}
    for i, b in ipairs(fleet) do
        local c = catalogFor(b.model)
        local name = c and c.name or ("Boat " .. i)
        local state = "stored at the marina"
        if b.state == "a" then state = "out on the water" end
        local cur = "stock paint"
        if b.paint then cur = PAINT_NAMES[b.paint] end
        table.insert(descs, { text = string.format("%s - %s - %s", name, state, cur) })
    end
    if #descs == 0 then
        table.insert(descs, { text = "No boats yet - buy one from Brian first!" })
    end
    openList(descs, function(index: number)
        if index > #fleet then
            notice("Buy a boat first, then Brian will paint her.", 4)
            return
        end
        openPaintKindMenu(index)
    end)
end

local function openResprayMenu()
    openList({
        { text = "Paint a boat" },
        { text = "Scan appearance" },
    }, function(index: number)
        if index == 1 then
            openPaintShop()
        elseif index == 2 then
            startScan()
        end
    end)
end

-- The Active boat services menu lives below openRoot; forward-declared so the root menu can open it.
local openActiveBoatMenu

local function openRoot()
    say("menu: opened at the hoist")
    local descs = {
        { text = "Buy a boat" },
        { text = string.format("My fleet (%d/%d)", #fleet, MAX_FLEET) },
        { text = "Sell a boat" },
        { text = "Respray" },
        { text = "Active boat" },
        { text = "About" },
    }
    openList(descs, function(index: number)
        if index == 1 then
            openBuyMenu(1)
        elseif index == 2 then
            openFleetMenu()
        elseif index == 3 then
            openSellMenu()
        elseif index == 4 then
            openResprayMenu()
        elseif index == 5 then
            openActiveBoatMenu()
        elseif index == 6 then
            notice("Linux remake v" .. VERSION .. ". Buy, recall, store, sell, respray, repair and refuel are all in. " ..
                "Recall a boat from My fleet and she lands at your saved water spot. Original mod (c) sjackp.", 9)
        else
            notice(descs[index].text .. " is not in this milestone yet.", 4)
        end
    end)
end

-- ---------- services: repair & refuel (under one Active boat section, priced) ----------
-- Both aim at the one hull that is out on the water. This build reports vehicle health as
-- normalized [0.0..1.0] floats (VISE's own vehicle_helpers.luau reads them this way). Each
-- action keeps its own function + confirmation: the price is shown before any money moves,
-- and both charge through spend() with a refund if the work does not take (tryBuy's pattern).
-- Hull vitals: body + engine health (normalized 0-1) and the true fuel fraction. The old
-- GET_VEHICLE_PETROL_TANK_HEALTH returns the tank's damage/health, not its fuel level - a
-- half-empty but undamaged tank reads 100% (field log 2026-12-23: "already full" with a
-- visibly half-empty tank). _GET_VEHICLE_PETROL_CAPACITY_AND_LEVEL sums every CFuelTank
-- entry on CVehicleECS_C12; level/capacity is the real 0-1 fuel fraction.
local function readHullHealth(veh)
    local body = call("VEHICLE::GET_VEHICLE_BODY_HEALTH", "h->f32", veh)
    local engine = call("VEHICLE::GET_VEHICLE_ENGINE_HEALTH", "h->f32", veh)
    local petrol = nil
    local capBuf = buffer.create(4)
    local lvlBuf = buffer.create(4)
    local ok = pcall(vise.native.call,
        "VEHICLE::_GET_VEHICLE_PETROL_CAPACITY_AND_LEVEL", "h,buf,buf->", veh, capBuf, lvlBuf)
    if ok then
        local cap = buffer.readf32(capBuf, 0)
        local lvl = buffer.readf32(lvlBuf, 0)
        if type(cap) == "number" and type(lvl) == "number" and cap > 0.0 then
            local frac = lvl / cap
            if frac < 0.0 then frac = 0.0 elseif frac > 1.0 then frac = 1.0 end
            petrol = frac
        end
    end
    return body, engine, petrol
end
-- Permanent deformation (the collision-damage layer the health getters miss). The v0.3.10
-- diagnostic read 0 on a pristine hull; a wall crash is what bends it. Returns nil on error.
local function readDeformation(veh)
    local ok, v = pcall(vise.native.call, "VEHICLE::_GET_VEHICLE_PERMANENT_DEFORMATION", "h->f32", veh)
    if ok and type(v) == "number" then return v end
    return nil
end
-- Broken door/panel state (script doors 0..5: FL, FR, RL, RR, Bonnet, Boot). The engine cover
-- is door 4; a wall crash can flag it broken while health AND permanent deformation both read
-- clean (v0.3.13 field log: "cover was damaged, bodywork was ok, couldn't repair"). Returns the
-- list of broken door indices (possibly empty).
local function readBrokenDoors(veh)
    local broken = {}
    for d = 0, 5 do
        local ok, isB = pcall(vise.native.call, "VEHICLE::_IS_VEHICLE_DOOR_BROKEN", "h,i32->b", veh, d)
        if ok and isB then broken[#broken + 1] = d end
    end
    return broken
end
-- Bodywork status for the menu: "ok" when the hull is clean, the raw deformation value when it
-- is bent, "bent" when a door/panel is flagged broken but deformation reads 0 (the cover case).
local function bodyworkText(deform, brokenDoors)
    if type(deform) == "number" and deform > 0.005 then
        return string.format("%.2f", deform)
    end
    if brokenDoors and #brokenDoors > 0 then
        return "bent"
    end
    return "ok"
end
-- Part-layer probe: the engine cover's visual damage is invisible to health, permanent
-- deformation AND broken-doors (v0.3.14 log: doors[] deform 0 yet the cover stayed bent), so it
-- must live in the part-damage system. Probe it - broken-off part count, body/engine damage
-- levels, engine part-group relative damage total. Each call is pcall'd on its own; a wrong
-- signature guess shows up as "?" in the log rather than crashing, and the values tell us which
-- signal actually tracks the cover so the indicator + gate can use it next round.
local function readPartProbes(veh)
    local d = {}
    local okBP, brokenOff = pcall(vise.native.call, "VEHICLE::GET_VEHICLE_NUM_OF_BROKEN_OFF_PARTS", "h->i32", veh)
    d[#d + 1] = "brk=" .. (okBP and tostring(brokenOff) or "?")
    local okEL, engLvl = pcall(vise.native.call, "VEHICLE::_GET_VEHICLE_ENGINE_DAMAGE_LEVEL", "h->f32", veh)
    d[#d + 1] = "eLvl=" .. (okEL and tostring(engLvl) or "?")
    local okBL, bodyLvl = pcall(vise.native.call, "VEHICLE::_GET_VEHICLE_BODY_DAMAGE_LEVEL", "h->f32", veh)
    d[#d + 1] = "bLvl=" .. (okBL and tostring(bodyLvl) or "?")
    local okPG, pgTot = pcall(vise.native.call, "VEHICLE::_GET_VEHICLE_PART_RELATIVE_DAMAGE_TOTAL", "h,u32->f32", veh, 0xC647B0E0)
    d[#d + 1] = "ePg=" .. (okPG and tostring(pgTot) or "?")
    return table.concat(d, " ")
end
-- Per-part damage experiment (v0.3.18): the cover's visual damage reads 0 through every
-- GROUP-level signal (health, deformation, door state, part-group damage totals), so this probes
-- the per-part layer the group getters never touch:
--   * _ARE_ALL_VEHICLE_PARTS_INTACT_IN_GROUP - does a group report a not-intact part even when
--     its damage total reads 0? (a boolean detector the totals can't give)
--   * _GET_VEHICLE_PART_RAW_DAMAGE over part indices 0..15 - which individual part carries damage?
-- It then fires the per-part setters (group + individual damage/state reset, signatures guessed)
-- and re-reads, so ONE field test shows whether any per-part signal sees or mends the cover.
-- Every call is pcall'd on its own; a wrong guess logs ERR/? rather than crashing.
local function partDamageExperiment(veh)
    local GROUPS = { { "body", 0x7570E9F7 }, { "engine", 0xC647B0E0 }, { "petrol", 0x1A5B72CC } }
    local SET_GROUPS = { { "body", 0x7570E9F7 }, { "engine", 0xC647B0E0 } } -- cover is bodywork, not fuel
    local function intact()
        local out = {}
        for _, g in ipairs(GROUPS) do
            local ok, v = pcall(vise.native.call, "VEHICLE::_ARE_ALL_VEHICLE_PARTS_INTACT_IN_GROUP", "h,u32->b", veh, g[2])
            out[#out + 1] = g[1] .. "=" .. (ok and tostring(v) or "?")
        end
        return table.concat(out, " ")
    end
    local function sweep()
        local nz, errs, damaged = {}, 0, {}
        for i = 0, 15 do
            local ok, raw = pcall(vise.native.call, "VEHICLE::_GET_VEHICLE_PART_RAW_DAMAGE", "h,i32->f32", veh, i)
            if ok and type(raw) == "number" then
                if raw > 0.0005 then
                    nz[#nz + 1] = string.format("p%d=%.3f", i, raw)
                    damaged[#damaged + 1] = i
                end
            else
                errs = errs + 1
            end
        end
        return table.concat(nz, " "), errs, damaged
    end
    local beforeIntact = intact()
    local beforeRaw, beforeErrs, damaged = sweep()
    local repairs = {}
    for _, g in ipairs(SET_GROUPS) do
        local okD = pcall(vise.native.call, "VEHICLE::_SET_VEHICLE_PART_GROUP_DAMAGE", "h,u32,f32->", veh, g[2], 0.0)
        local okS = pcall(vise.native.call, "VEHICLE::_SET_VEHICLE_PART_GROUP_DAMAGE_STATE", "h,u32,f32->", veh, g[2], 0.0)
        repairs[#repairs + 1] = string.format("G%s:d=%s,s=%s", g[1], tostring(okD), tostring(okS))
    end
    for _, i in ipairs(damaged) do
        local okD = pcall(vise.native.call, "VEHICLE::_SET_VEHICLE_PART_DAMAGE", "h,i32,f32->", veh, i, 0.0)
        local okS = pcall(vise.native.call, "VEHICLE::_SET_VEHICLE_PART_DAMAGE_STATE", "h,i32,f32->", veh, i, 0.0)
        repairs[#repairs + 1] = string.format("P%d:d=%s,s=%s", i, tostring(okD), tostring(okS))
    end
    local afterIntact = intact()
    local afterRaw = sweep()
    return string.format("intact0[%s] raw0[%s]%s repairs[%s] intact1[%s] raw1[%s]",
        beforeIntact, beforeRaw, beforeErrs > 0 and (" errs=" .. beforeErrs) or "",
        table.concat(repairs, " "), afterIntact, afterRaw)
end
local function hullPct(v)
    if type(v) ~= "number" then return "??" end
    local p = math.floor(v * 100.0 + 0.5)
    if p < 0 then p = 0 elseif p > 100 then p = 100 end
    return tostring(p) .. "%"
end
-- Bodywork status for the Active boat menu: "ok" when the deformation layer is clean, the raw
-- value when it is bent (scale still unknown - the telemetry logs calibrate it), "??" on error.
local function deformText(v)
    if type(v) ~= "number" then return "??" end
    if v < 0.005 then return "ok" end
    return string.format("%.2f", v)
end
-- The one boat out on the water (the marina keeps only one), or nil.
local function outBoatIndex()
    for i, b in ipairs(fleet) do
        if b.state == "a" and b.veh and entityExists(b.veh) then
            return i
        end
    end
    return nil
end
-- The out hull behind a fleet index, or nil (with an honest toast) when she is gone.
local function outBoatFor(index)
    local b = fleet[index]
    if not b then return nil end
    if b.state ~= "a" or not b.veh or not entityExists(b.veh) then
        notice("That hull is not out on the water anymore - recall her from My fleet first.", 5)
        return nil
    end
    local c = catalogFor(b.model)
    return b, b.veh, c and c.name or ("Boat " .. index)
end
-- Total fuel capacity + current level of a hull, summed over her tanks. The C++ SDK calls
-- this native with two float out-params and no return value ("4 cells"), so the marshalling
-- mirrors the proven ground-Z probe: two 4-byte buffers. Returns capacity, level, or nil +
-- a reason; implausible numbers are rejected rather than priced.
local function probeFuelCapacity(veh)
    local capBuf = buffer.create(4)
    local lvlBuf = buffer.create(4)
    local ok, err = pcall(vise.native.call,
        "VEHICLE::_GET_VEHICLE_PETROL_CAPACITY_AND_LEVEL", "h,buf,buf->", veh, capBuf, lvlBuf)
    if not ok then return nil, tostring(err) end
    local capacity = buffer.readf32(capBuf, 0)
    local level = buffer.readf32(lvlBuf, 0)
    if type(capacity) ~= "number" or type(level) ~= "number" then
        return nil, "non-numeric (" .. tostring(capacity) .. ", " .. tostring(level) .. ")"
    end
    if not (capacity > 0.0) or capacity > 100000.0 or level < 0.0 or level > capacity + 0.5 then
        return nil, string.format("implausible (capacity=%s level=%s)", tostring(capacity), tostring(level))
    end
    return capacity, level
end
local function capacityToGallons(units)
    if CAPACITY_IS_LITERS then return units / FUEL_LITERS_PER_GALLON end
    return units
end
-- What a fill-up costs right now: the gallons she is short × the Key Lento pump price.
-- Returns price, detail text, and the probe's raw numbers for the log; falls back to the
-- flat full-tank fee while the probe cannot be trusted. fuelFrac is the 0-1 fuel fraction
-- from readHullHealth (nil when the probe failed there too).
local function refuelQuote(veh, fuelFrac)
    local cap, lvl, err = probeFuelCapacity(veh)
    if cap then
        local gallons = capacityToGallons(cap - lvl)
        if gallons < 0.0 then gallons = 0.0 end
        return math.floor(gallons * FUEL_PRICE_PER_GALLON + 0.5),
            string.format("%.1f gal at $%.2f/gal", gallons, FUEL_PRICE_PER_GALLON), cap, lvl, nil
    end
    return math.floor((1.0 - (fuelFrac or 0.0)) * FULL_TANK_FEE + 0.5),
        "flat full-tank fee", nil, nil, tostring(err)
end
-- Repair price: the worse of body/engine shortfall × purchase price × REPAIR_RATE.
local function repairQuote(b, body, engine)
    local damage = math.max(1.0 - (body or 1.0), 1.0 - (engine or 1.0))
    return damage, math.floor(damage * (b.price or 0) * REPAIR_RATE + 0.5)
end
-- Service verification jobs (field log 2026-12-22/23): the health/fuel setters land through
-- the game's ECS queue, not in the same frame - a read-back taken right after the setters
-- still showed the old damage, and the hull mended itself seconds later. So a service charges,
-- fires the setters, and a tick job re-reads for a while before declaring success; only a
-- hull that never improved gets its money back.
local repairJob = nil -- { veh, name, price, damage0, wait }
local refuelJob = nil -- { veh, name, price, wait }
local SERVICE_VERIFY_TIMEOUT = 15.0

local function tryRepair(index)
    local b, veh, name = outBoatFor(index)
    if not b then return end
    if repairJob then
        notice("Brian is still mending her - one repair at a time.", 4)
        return
    end
    local body0, engine0 = readHullHealth(veh)
    local deform0 = readDeformation(veh)
    local doors0 = readBrokenDoors(veh)
    local damage0, price = repairQuote(b, body0, engine0)
    -- The detectors CANNOT see cover (collision) damage: health, permanent deformation and
    -- broken-doors all read clean on a visibly bent hull (v0.3.15 session - the gate refused the
    -- job, so the comprehensive mend never even fired). The gate therefore defers to the player:
    -- any repair request proceeds; no detectable health damage = a flat-fee bodywork service.
    local bodyworkOnly = damage0 < 0.005
    if bodyworkOnly then price = BODYWORK_REPAIR_FEE end
    local cash = getMoney()
    if not cash then
        notice("Brian could not check your account.", 4)
        return
    end
    if cash < price then
        notice(string.format("The repair costs %s. You have %s.", moneyText(price), moneyText(cash)), 5)
        return
    end
    if not spend(price) then
        notice("Brian could not charge your account.", 4)
        return
    end
    -- v0.3.18: run the per-part experiment on the untouched broken cover BEFORE the mend touches
    -- anything, so its before/after reads bracket the experiment's own repair (the mend is proven
    -- a no-op for the cover, but a clean baseline costs nothing).
    local partExp = partDamageExperiment(veh)
    say("repair: part experiment | " .. partExp)
    call("VEHICLE::SET_VEHICLE_FIXED", "h->", veh)
    local okReset, errReset = pcall(vise.native.call, "ENTITY::_RESET_ENTITY_DAMAGE_STATE", "h->", veh)
    -- comprehensive damage clear: the part-layer repair (SET_VEHICLE_FIXED + the setters below)
    -- never touched the cover, so also fire _SET_CLEAR_VEHICLE_DAMAGE (signature a guess, logged).
    local okClear, errClear = pcall(vise.native.call, "VEHICLE::_SET_CLEAR_VEHICLE_DAMAGE", "h->", veh)
    local okDoors, errDoors = pcall(vise.native.call, "VEHICLE::_FORCE_VEHICLE_DOORS_CLOSED", "h->", veh)
    -- zero the deformation layer: scale 0 should snap bent panels back.
    local okScale, errScale = pcall(vise.native.call, "VEHICLE::_SET_VEHICLE_DEFORMATION_SCALE", "h,f32->", veh, 0.0)
    -- repair the broken panels/doors directly (the cover is door 4); the part-index signature
    -- is a guess, pcall-wrapped and logged so a wrong guess shows up as ERR, not a crash.
    local doorRepairs = {}
    for _, d in ipairs(doors0) do
        local okR, errR = pcall(vise.native.call, "VEHICLE::_REPAIR_VEHICLE_PART", "h,i32->", veh, d)
        doorRepairs[#doorRepairs + 1] = string.format("%d:%s", d, okR and "ok" or ("ERR(" .. tostring(errR) .. ")"))
    end
    call("VEHICLE::SET_VEHICLE_BODY_HEALTH", "h,f32->", veh, 1.0)
    call("VEHICLE::SET_VEHICLE_ENGINE_HEALTH", "h,f32->", veh, 1.0)
    local diag = {}
    local okDef, defVal = pcall(vise.native.call, "VEHICLE::_GET_VEHICLE_PERMANENT_DEFORMATION", "h->f32", veh)
    diag[#diag + 1] = okDef and string.format("deform=%s", tostring(defVal)) or ("deform=ERR(" .. tostring(defVal) .. ")")
    local doorsAfter = readBrokenDoors(veh)
    diag[#diag + 1] = string.format("doors0=[%s] doors_after=[%s]", table.concat(doors0, ","), table.concat(doorsAfter, ","))
    local okPgB, bodyPg = pcall(vise.native.call, "VEHICLE::_GET_VEHICLE_PART_GROUP_DAMAGE", "h,u32->f32", veh, 0x7570E9F7)
    local okPgE, engPg = pcall(vise.native.call, "VEHICLE::_GET_VEHICLE_PART_GROUP_DAMAGE", "h,u32->f32", veh, 0xC647B0E0)
    diag[#diag + 1] = okPgB and string.format("body_pg=%s", tostring(bodyPg)) or "body_pg=ERR"
    diag[#diag + 1] = okPgE and string.format("eng_pg=%s", tostring(engPg)) or "eng_pg=ERR"
    diag[#diag + 1] = "probes " .. readPartProbes(veh)
    say(string.format("repair: the %s (hull %s) body %s engine %s deform0=%s doors0=[%s]%s - mend fired, verifying, charged %d | clear=%s doors=%s reset=%s scale=%s parts=[%s] | %s",
        name, hullTag(veh), hullPct(body0), hullPct(engine0), tostring(deform0), table.concat(doors0, ","),
        bodyworkOnly and " (bodywork-only)" or "", price,
        tostring(okClear), tostring(okDoors), tostring(okReset), tostring(okScale), table.concat(doorRepairs, " "), table.concat(diag, " ")))
    repairJob = { veh = veh, name = name, price = price, damage0 = damage0, deform0 = deform0, doors0 = doors0, bodyworkOnly = bodyworkOnly, wait = 0.0 }
    notice(string.format("Brian is mending the %s - %s.", name, moneyText(price)), 4)
    openActiveBoatMenu() -- the job's toast brings the verdict a few seconds later
end

local function openRepairConfirm(index)
    local b, veh, name = outBoatFor(index)
    if not b then return end
    local body, engine = readHullHealth(veh)
    local damage, price = repairQuote(b, body, engine)
    -- gate defers to the player (the detectors cannot see cover damage - see tryRepair):
    -- no detectable health damage = a flat-fee bodywork service.
    local bodyworkOnly = damage < 0.005
    if bodyworkOnly then price = BODYWORK_REPAIR_FEE end
    openList({
        { text = string.format("Repair the %s for %s?", name, moneyText(price)) },
        { text = "Back" },
    }, function(choice: number)
        if choice == 1 then tryRepair(index) else openActiveBoatMenu() end
    end)
end

local function tryRefuel(index)
    local b, veh, name = outBoatFor(index)
    if not b then return end
    if refuelJob then
        notice("Brian is still filling her - one fill-up at a time.", 4)
        return
    end
    local _, _, petrol0 = readHullHealth(veh)
    if (petrol0 or 0.0) > 0.995 then
        notice(string.format("The %s is already full.", name), 4)
        return
    end
    local price, detail, cap, lvl, probeErr = refuelQuote(veh, petrol0)
    if price <= 0 then
        notice(string.format("The %s is already full.", name), 4)
        return
    end
    if cap then
        say(string.format("refuel probe: the %s (hull %s) capacity=%s level=%s frac=%s - quoting %s (%s)",
            name, hullTag(veh), tostring(cap), tostring(lvl), hullPct(petrol0), moneyText(price), detail))
    else
        say(string.format("refuel: the %s (hull %s) capacity probe failed (%s) - flat fee %s",
            name, hullTag(veh), tostring(probeErr), moneyText(price)))
    end
    local cash = getMoney()
    if not cash then
        notice("Brian could not check your account.", 4)
        return
    end
    if cash < price then
        notice(string.format("A fill-up costs %s (%s). You have %s.",
            moneyText(price), detail, moneyText(cash)), 5)
        return
    end
    if not spend(price) then
        notice("Brian could not charge your account.", 4)
        return
    end
    call("VEHICLE::_SET_PETROL_LEVEL_FRACTION", "h,f32->", veh, 1.0)
    say(string.format("refuel: the %s (hull %s) tank %s - fill fired, verifying, charged %d (%s)",
        name, hullTag(veh), hullPct(petrol0), price, detail))
    refuelJob = { veh = veh, name = name, price = price, wait = 0.0 }
    notice(string.format("Brian is filling the %s up - %s.", name, moneyText(price)), 4)
    openActiveBoatMenu() -- the job's toast brings the verdict a few seconds later
end

local function openRefuelConfirm(index)
    local b, veh, name = outBoatFor(index)
    if not b then return end
    local _, _, petrol = readHullHealth(veh)
    if (petrol or 0.0) > 0.995 then
        notice(string.format("The %s is already full.", name), 4)
        return
    end
    local price, detail = refuelQuote(veh, petrol)
    if price <= 0 then
        notice(string.format("The %s is already full.", name), 4)
        return
    end
    openList({
        { text = string.format("Refuel the %s - %s for %s?", name, detail, moneyText(price)) },
        { text = "Back" },
    }, function(choice: number)
        if choice == 1 then tryRefuel(index) else openActiveBoatMenu() end
    end)
end

-- Re-read the hull while the mend settles; the verdict (and any refund) comes from here.
local function tickRepairJob(dt)
    local j = repairJob
    if not j then return end
    j.wait += dt
    if not entityExists(j.veh) then
        credit(j.price)
        say(string.format("repair: the %s is gone mid-mend - refund of %d issued", j.name, j.price))
        notice("The hull slipped away mid-mend - Brian refunded you.", 5)
        repairJob = nil
        return
    end
    local body, engine = readHullHealth(j.veh)
    local damage = math.max(1.0 - (body or 1.0), 1.0 - (engine or 1.0))
    -- bodywork-only: the cover's damage AND its mend are both invisible to every detector, so
    -- there is no improvement to measure - the comprehensive repair ran (it is fired synchronously
    -- above), the boat is here, so charge and be done (v0.3.15: the old improvement check would
    -- never fire for a cover-only job and always refunded, while the mend never even got to run).
    if j.bodyworkOnly then
        say(string.format("repair: the %s (hull %s) bodywork serviced after %.1fs, charged %d",
            j.name, hullTag(j.veh), j.wait, j.price))
        notice(string.format("The %s's bodywork is done - Brian charged %s.", j.name, moneyText(j.price)), 5)
        repairJob = nil
        return
    end
    local deform = readDeformation(j.veh)
    local doorsNow = readBrokenDoors(j.veh)
    -- a mend counts when the health damage fell OR the deformation layer fell OR a broken panel
    -- was cleared (bodywork-only jobs never move the health number or the deformation value).
    local healthBetter = damage < j.damage0 - 0.01
    local deformBetter = j.deform0 ~= nil and deform ~= nil and deform < j.deform0 - 0.005
    local doorsBetter = #doorsNow < #(j.doors0 or {})
    if healthBetter or deformBetter or doorsBetter then
        say(string.format("repair: the %s (hull %s) mended - damage %s -> %s, deform %s -> %s, doors [%s] -> [%s] after %.1fs, charged %d",
            j.name, hullTag(j.veh), hullPct(j.damage0), hullPct(damage),
            tostring(j.deform0), tostring(deform), table.concat(j.doors0 or {}, ","), table.concat(doorsNow, ","), j.wait, j.price))
        notice(string.format("The %s is mended - Brian charged %s.", j.name, moneyText(j.price)), 5)
        repairJob = nil
        return
    end
    if j.wait >= SERVICE_VERIFY_TIMEOUT then
        credit(j.price)
        say(string.format("repair: the %s never mended (damage still %s, deform still %s, doors still [%s] after %.0fs) - refund of %d issued",
            j.name, hullPct(damage), tostring(deform), table.concat(doorsNow, ","), j.wait, j.price))
        notice("Brian's tools slipped - she did not mend, and you were not charged.", 6)
        repairJob = nil
    end
end

-- Re-read the tank while the fill settles; success = the tank actually reached full.
local function tickRefuelJob(dt)
    local j = refuelJob
    if not j then return end
    j.wait += dt
    if not entityExists(j.veh) then
        credit(j.price)
        say(string.format("refuel: the %s is gone mid-fill - refund of %d issued", j.name, j.price))
        notice("The hull slipped away mid-fill - Brian refunded you.", 5)
        refuelJob = nil
        return
    end
    local _, _, petrol = readHullHealth(j.veh)
    if (petrol or 0.0) > 0.995 then
        say(string.format("refuel: the %s (hull %s) tank full after %.1fs, charged %d",
            j.name, hullTag(j.veh), j.wait, j.price))
        notice(string.format("The %s is filled up - Brian charged %s.", j.name, moneyText(j.price)), 5)
        refuelJob = nil
        return
    end
    if j.wait >= SERVICE_VERIFY_TIMEOUT then
        credit(j.price)
        say(string.format("refuel: the %s never filled (tank still %s after %.0fs) - refund of %d issued",
            j.name, hullPct(petrol), j.wait, j.price))
        notice("The pump slipped - she did not fill up, and you were not charged.", 6)
        refuelJob = nil
    end
end

-- One section for the hull that is out: her live numbers, then the two services as clean
-- options (the boat name and the price stay out of the option labels).
openActiveBoatMenu = function()
    reconcileFleet() -- truthful states first
    local index = outBoatIndex()
    if not index then
        openList({ { text = "No boat is out on the water - recall one from My fleet first." } },
            function() end)
        return
    end
    local b = fleet[index]
    local c = catalogFor(b.model)
    local name = c and c.name or ("Boat " .. index)
    local body, engine, petrol = readHullHealth(b.veh)
    local deform = readDeformation(b.veh)
    local doors = readBrokenDoors(b.veh)
    openList({
        { text = string.format("The %s - bodywork %s - engine %s - hull %s - tank %s",
            name, bodyworkText(deform, doors), hullPct(engine), hullPct(body), hullPct(petrol)) },
        { text = "Repair" },
        { text = "Refuel" },
        { text = "Back" },
    }, function(sel: number)
        if sel == 1 then
            openActiveBoatMenu() -- re-read the live numbers
        elseif sel == 2 then
            openRepairConfirm(index)
        elseif sel == 3 then
            openRefuelConfirm(index)
        else
            openRoot()
        end
    end)
end

-- ---------- telemetry logger (calibration data for the service prices) ----------
-- While a boat is out, log her tank %, body/engine % and the distance she has covered every
-- TELEMETRY_EVERY seconds. A few field sessions then give the real fuel burn and the damage
-- a crash does, so FUEL_PRICE_PER_GALLON / REPAIR_RATE can be tuned from play. This build
-- has no odometer native, so the distance is walked from position samples; a recall (a new
-- hull tag) starts a fresh walk.
local telemetry = nil -- { tag, dist, x, y, z, t }
local function tickTelemetry(dt)
    if not LOG_TELEMETRY then return end
    local index = outBoatIndex()
    if not index then
        telemetry = nil
        return
    end
    local b = fleet[index]
    local veh = b.veh
    local tag = hullTag(veh)
    if not telemetry or telemetry.tag ~= tag then
        telemetry = { tag = tag, dist = 0.0, x = nil, y = nil, z = nil, t = 0.0 }
    end
    telemetry.t += dt
    if telemetry.t < TELEMETRY_EVERY then return end
    telemetry.t = 0.0
    local okc, x, y, z = pcall(vise.native.call, "ENTITY::GET_ENTITY_COORDS", "h,b->v3", veh, true)
    if okc and x then
        if telemetry.x then
            local dx, dy, dz = x - telemetry.x, y - telemetry.y, z - telemetry.z
            telemetry.dist += math.sqrt(dx * dx + dy * dy + dz * dz)
        end
        telemetry.x, telemetry.y, telemetry.z = x, y, z
    end
    local body, engine, petrol = readHullHealth(veh)
    local deform = readDeformation(veh)
    local doors = readBrokenDoors(veh)
    local c = catalogFor(b.model)
    say(string.format("telemetry: the %s (hull %s) tank %s body %s engine %s deform %s doors[%s] parts[%s] dist %.0fm",
        c and c.name or "boat", tag, hullPct(petrol), hullPct(body), hullPct(engine), deformText(deform), table.concat(doors, ","), readPartProbes(veh), telemetry.dist))
end

-- ---------- prompt + tick ----------
local prompt = nil
local dbgT = 0.0
local reconcileT = 0.0
local function dropPrompt()
    if prompt then
        pcall(function() prompt:remove() end)
        say("prompt: removed (left the area)")
    end
    prompt = nil
end

local toldCash = false
loadFleet()
say("v" .. VERSION .. " loaded (store that actually stores + water-aware recall + respray + finishes + repair & refuel). GameUI " ..
    (okUI and "found" or "NOT found (blip/menu need scripts/lib/game_ui.luau)"))

vise.on_tick(function(_dt: number)
    for _ = 1, 8 do
        local line = table.remove(queue, 1)
        if not line then break end
        vise.log(line)
    end
    if not ENABLED then return end
    if okUI then GameUI.update() end
    if not blipDone then makeBlip() end
    if not toldCash then
        toldCash = true
        local w = readBalance(WALLET_PATHSET)
        local b = readBalance(BANK_PATHSET)
        say(string.format("cash: wallet=%s bank=%s", tostring(w), tostring(b)))
    end
    tickSpawning(_dt)
    tickPaint(_dt)
    tickFinishJob(_dt)
    tickDelete(_dt)
    tickScan()
    tickTelemetry(_dt)
    tickRepairJob(_dt)
    tickRefuelJob(_dt)
    -- Every ~2 s, return any boat whose hull is gone (destroyed while out) to storage.
    reconcileT += _dt
    if reconcileT >= 2.0 then
        reconcileT = 0.0
        reconcileFleet()
    end

    local x, y, plyz = myPos()
    if not x then return end
    local dx, dy = x - MARINA_X, y - MARINA_Y
    local dist = math.sqrt(dx * dx + dy * dy)
    -- dbg: position/prompt state every 2 s, so a missing prompt is diagnosable from the log
    dbgT += _dt
    if dbgT >= 2.0 then
        dbgT = 0.0
        say(string.format("dbg: pos=(%.1f, %.1f, %.1f) dist_to_hoist=%.1fm prompt=%s blip=%s",
            x, y, plyz, dist, tostring(prompt ~= nil), tostring(blipDone)))
    end
    if dist <= PROMPT_RANGE then
        if not prompt and okUI then
            local pz = groundZAt(PROMPT_X, PROMPT_Y, RAMP_FALLBACK_Z)
            local h, err = GameUI.prompt_at(PROMPT_X, PROMPT_Y, pz,
                "Brian's Boatworks", openRoot)
            if h then
                prompt = h
                say(string.format("prompt: shown at the boat ramp (z=%.2f)", pz))
            else
                say("prompt: " .. tostring(err))
            end
        end
    else
        dropPrompt()
    end
end)

-- ---------- mod unload: tidy up ----------
-- Mission-entity boats are deliberately left in the world (the player may be aboard one), and
-- the fleet is saved on every change; persist once more as a safety net and drop the prompt +
-- map blip so nothing is orphaned when the mod unloads.
pcall(vise.on_unload, function()
    dropPrompt()
    if blipId ~= nil and okUI then
        pcall(GameUI.remove_blip, blipId)
    end
    saveFleet()
end)