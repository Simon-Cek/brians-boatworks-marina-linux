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
--
-- Two VISE-build quirks this script works around (both with patterns proven by other mods):
-- * this VISE has no VISE::_SET_TEXT_LABEL (the profile lacks hooks.text_labels), so the
--   game's list menu cannot show our own words directly. Words go in through
--   vise.gameui.text_set under our own joaat hashes instead, and the menu rows are those
--   hashes - the game looks the words up when it draws the list (bank-heist/vicehustling).
-- * vise.gameui.save_get/save_set are "unavailable" in this build, so the fleet lives in
--   vise.storage (the mod's own key-value store) instead - which is where the original mod
--   kept boat data too (files under %LOCALAPPDATA%, not the save file).

local VERSION = "0.1.0"
local ENABLED = true

local okUI, GameUI = pcall(require, "game_ui")

-- Brian's Boat Works and Marina, KY_41: the hoist both the lift and the sling placements use
-- (coordinates from the original mod's source).
local MARINA_X, MARINA_Y, MARINA_Z = -2545.92, -5793.084, 2.2545
local PROMPT_RANGE = 40.0      -- meters from the hoist at which the hint appears
-- The prompt sits on the dock boards beside the hoist, at a spot the player physically
-- stands on (not over the water slip the hoist lifts boats out of), at dock height.
-- This VISE build cannot give the prompt words (the profile lacks hooks.interaction_text),
-- so it shows as a bare button marker; the hint below says what it is.
local PROMPT_X, PROMPT_Y, PROMPT_Z = -2542.9, -5793.6, 2.6
local DOCK_SPRITE = 0x7d52716d -- BLIP_LOCATION_DOCK, the original's marina blip sprite

local MAX_FLEET = 5            -- the original's maxVessels
local PAGE_SIZE = 10           -- boats per catalog page (menu holds 12 rows: + prev + next)
-- Brian buys a boat back for 45% of what it cost (the original's resale rate, src/Resale.h).
local RESALE_PERCENT = 45
local function resaleOf(price)
    return math.floor(price * RESALE_PERCENT / 100)
end

-- Last-resort recall spot only (used if the player ped can't be read): the water slip just west
-- of the hoist. Normally a recall drops the hull right next to the player (see getRecallSpot),
-- because the game only streams vehicles in near the player - a distant spot never materialises.
local RECALL_X, RECALL_Y, RECALL_Z = -2549.0, -5792.5, 1.0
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
local function hint(text, secs)
    if okUI then GameUI.hint("BRIAN'S BOATWORKS", text, secs or 4) end
end
local function moneyText(n)
    if type(n) ~= "number" then return "$???" end
    local s = string.format("%d", math.floor(n))
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    if out:sub(1, 1) == "," then out = out:sub(2) end
    return "$" .. out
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
    local coords = { x = MARINA_X, y = MARINA_Y, z = MARINA_Z }
    local id, err = GameUI.map.blip(coords, { sprite = DOCK_SPRITE, text = "Brian's Boatworks" })
    if not id then
        say("dock-sprite blip failed (" .. tostring(err) .. "), trying a plain one")
        id, err = GameUI.map.blip(coords, { text = "Brian's Boatworks" })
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
local fleet = {} -- fleet[i] = { model = "0x..", price = n, state = "s"|"a" }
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
            table.insert(fleet, { model = b.model, price = b.price, state = st })
        end
    end
    say(string.format("fleet: %d boat(s) loaded from mod storage", #fleet))
end
local function saveFleet()
    local boats = {}
    for _, b in ipairs(fleet) do
        table.insert(boats, { model = b.model, price = b.price, state = b.state })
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

-- ---------- M3: where a recalled boat lands ----------
-- Right next to the player. The game only streams vehicles in near the player, so a distant
-- spawn (the marina slip, or a saved spot across town) never materialises - leonida's showroom
-- works because its spot is where the player stands. So the hull is dropped a few metres in
-- front of them, on whatever solid ground they are standing on. To put a boat "somewhere",
-- stand there and recall it.
local function getRecallSpot()
    local ped = me()
    if ped then
        local ok, x, y, z = pcall(vise.native.call,
            "ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", "h,v3->v3", ped, 4.0, 0.0, 1.0)
        if ok and x then
            return x, y, z, "right next to you"
        end
    end
    local x, y, z = myPos()
    if x then
        return x, y, z + 1.0, "where you stand"
    end
    return RECALL_X, RECALL_Y, RECALL_Z, "the marina slip"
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
-- leonida's delete chain: mission-entity, then DELETE_VEHICLE / DELETE_ENTITY (buffer, zeroed
-- on success), then the deferred delete as a last resort.
local function deleteEntity(h)
    if not handleValid(h) then return true, nil end
    call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", h, true, true)
    local kind, kerr = call("ENTITY::GET_ENTITY_TYPE", "h->i32", h)
    local function try(name)
        local b = handleBuf(h)
        if not pcall(vise.native.call, name, "buf->", b) then return false end
        if buffer.tostring(b) == string.rep("\0", 16) then
            say("delete: " .. name .. " - gone")
            return true
        end
        return false
    end
    if kerr == nil and kind == 2 and try("VEHICLE::DELETE_VEHICLE") then return true, nil end
    if try("ENTITY::DELETE_ENTITY") then return true, nil end
    local ok, err = pcall(vise.native.call, "ENTITY::_DELETE_ENTITY_DEFERRED", "h->", h)
    say("delete: deferred, type " .. tostring(kind))
    return ok, err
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
                c and c.name or "boat", tostring(b.veh)))
            b.state = "s"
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
        hint("Brian couldn't bring the " .. spawning.name .. " out: " .. why .. ".", 6)
        spawning = nil
    end
end

local function startRecall(index)
    if spawning then
        hint("Brian is still bringing out your last boat - one at a time.", 4)
        return
    end
    local b = fleet[index]
    if not b then return end
    if b.state == "a" and entityExists(b.veh) then
        hint("That boat is already out on the water.", 4)
        return
    end
    local c = catalogFor(b.model)
    local name = c and c.name or "boat"
    local sx, sy, sz, spotName = getRecallSpot()
    -- Maybe it never went away (e.g. after a restart): re-link it instead of spawning a twin.
    local existing = findHull(b.model, sx, sy, sz, FIND_RADIUS)
    if existing then
        b.state = "a"
        b.veh = existing
        saveFleet()
        hint(string.format("The %s was already out - I've tied her up again.", name), 4)
        say("recall: re-linked the " .. name .. " (hull " .. existing .. ")")
        return
    end
    -- Remember what is already out so the find phase adopts only the boat we are about to make.
    local known = {}
    for _, h in nearbyVehicles() do known[h] = true end
    spawning = { idx = index, model = b.model, name = name, sx = sx, sy = sy, sz = sz,
        phase = "load", wait = 0.0, known = known }
    hint(string.format("Brian is bringing out the %s...", name), 4)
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
            local b = fleet[s.idx]
            if b then
                b.state = "a"
                b.veh = hull
                saveFleet()
            end
            local okc, hx, hy, hz = pcall(vise.native.call, "ENTITY::GET_ENTITY_COORDS", "h,b->v3", hull, true)
            local posStr = "n/a"
            if okc and hx then posStr = string.format("%.1f, %.1f, %.1f", hx, hy, hz) end
            say(string.format("recall: the %s is out (hull %s) at (%s) inWater=%s",
                s.name, hull, posStr, tostring(inWater(hull))))
            hint(string.format("The %s is right next to you.", s.name), 5)
            spawning = nil
        end
    end
end

local function storeBoat(index)
    local b = fleet[index]
    if not b then return end
    local c = catalogFor(b.model)
    local name = c and c.name or "boat"
    if b.state ~= "a" or not b.veh or not entityExists(b.veh) then
        b.state = "s"
        b.veh = nil
        saveFleet()
        hint(string.format("The %s is already at the marina.", name), 4)
        return
    end
    -- Don't yank a boat out from under the player.
    local drv, derr = call("VEHICLE::GET_DRIVER_OF_VEHICLE", "h->h", b.veh)
    local ped = me()
    if derr == nil and drv ~= nil and ped ~= nil and drv == ped then
        hint("Step out of the boat first, then Brian will store it.", 4)
        return
    end
    local hull = b.veh
    local ok, err = deleteEntity(hull)
    b.state = "s"
    b.veh = nil
    saveFleet()
    hint(string.format("Brian stored the %s.", name), 4)
    say(string.format("store: the %s (hull %s) delete ok=%s %s", name, hull, tostring(ok), tostring(err)))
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
    local rows = gameRows(descs)
    if rows == nil then
        -- No served text in this build: fall back to plain words, which need the missing
        -- VISE::_SET_TEXT_LABEL - the failure will be logged by GameUI.menu.
        rows = descs
    end
    local ok, err = GameUI.menu(rows, { on_select = on_select })
    if not ok then say("menu: " .. tostring(err)) end
    return ok
end

-- ---------- menus ----------
local function tryBuy(boat)
    if #fleet >= MAX_FLEET then
        hint("Your fleet is full (" .. MAX_FLEET .. "/" .. MAX_FLEET .. ").", 4)
        return
    end
    local cash = getMoney()
    if not cash then
        hint("Brian could not check your account.", 4)
        return
    end
    if cash < boat.price then
        hint(string.format("The %s costs %s. You have %s.", boat.name,
            moneyText(boat.price), moneyText(cash)), 5)
        return
    end
    if not spend(boat.price) then
        hint("Brian could not charge your account.", 4)
        return
    end
    table.insert(fleet, { model = boat.model, price = boat.price, state = "s" })
    if not saveFleet() then
        table.remove(fleet)  -- undo the record...
        credit(boat.price)   -- ...and refund what Brian charged
        hint("Brian charged you but could not keep the record - refunded.", 6)
        return
    end
    say(string.format("bought the %s for %d", boat.name, boat.price))
    hint(string.format("Bought the %s for %s. It is stored at the marina - recall it from My fleet to bring her out.",
        boat.name, moneyText(boat.price)), 6)
end

local function openBuyMenu(page)
    page = page or 1
    local descs = {}
    local first = (page - 1) * PAGE_SIZE + 1
    local last = math.min(first + PAGE_SIZE - 1, #CATALOG)
    for i = first, last do
        local b = CATALOG[i]
        table.insert(descs, { text = string.format("%s - %s", b.name, moneyText(b.price)) })
    end
    table.insert(descs, { text = "Previous page", enabled = page > 1 })
    table.insert(descs, { text = "Next page", enabled = last < #CATALOG })
    local boatRows = last - first + 1 -- the nav rows sit right after the boat rows
    openList(descs, function(index: number)
        if index <= boatRows then
            local boat = CATALOG[first + index - 1]
            openList({
                { text = string.format("Buy the %s for %s", boat.name, moneyText(boat.price)) },
                { text = "Back" },
            }, function(choice: number)
                if choice == 1 then tryBuy(boat) else openBuyMenu(page) end
            end)
        elseif index == boatRows + 1 and page > 1 then
            openBuyMenu(page - 1)
        elseif index == boatRows + 2 and last < #CATALOG then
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
            hint("Brian takes good care of empty docks. See you at the buy menu!", 4)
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
    if b.state == "a" then
        hint("That boat is out on the water - store it first and Brian will buy her back.", 5)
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
        hint("Brian could not keep the record - the sale did not go through.", 5)
        say(string.format("sell: storage failed for the %s - sale aborted", name))
        return
    end
    credit(cash)
    say(string.format("sold the %s for %d (paid %d)", name, cash, b.price))
    hint(string.format("Sold the %s for %s. Thanks for the business!", name, moneyText(cash)), 6)
end

local function openSellMenu()
    reconcileFleet() -- truthful states first (a destroyed boat becomes sellable storage)
    local sellable = {}
    for i, b in ipairs(fleet) do
        if b.state ~= "a" then table.insert(sellable, i) end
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

local function openRoot()
    say("menu: opened at the hoist")
    local descs = {
        { text = "Buy a boat" },
        { text = string.format("My fleet (%d/%d)", #fleet, MAX_FLEET) },
        { text = "Sell a boat" },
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
            hint("Linux remake v" .. VERSION .. ". Buy, recall, store and sell are all in. Recall a " ..
                "boat from My fleet and she appears right next to you. Original mod (c) sjackp.", 9)
        else
            hint(descs[index].text .. " is not in this milestone yet.", 4)
        end
    end)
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
say("v" .. VERSION .. " loaded (M4: sell + polish). GameUI " ..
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
    -- Every ~2 s, return any boat whose hull is gone (destroyed while out) to storage.
    reconcileT += _dt
    if reconcileT >= 2.0 then
        reconcileT = 0.0
        reconcileFleet()
    end

    local x, y = myPos()
    if not x then return end
    local dx, dy = x - MARINA_X, y - MARINA_Y
    local dist = math.sqrt(dx * dx + dy * dy)
    -- dbg: position/prompt state every 2 s, so a missing prompt is diagnosable from the log
    dbgT += _dt
    if dbgT >= 2.0 then
        dbgT = 0.0
        say(string.format("dbg: pos=(%.1f, %.1f) dist_to_hoist=%.1fm prompt=%s blip=%s",
            x, y, dist, tostring(prompt ~= nil), tostring(blipDone)))
    end
    if dist <= PROMPT_RANGE then
        if not prompt and okUI then
            local h, err = GameUI.prompt_at(PROMPT_X, PROMPT_Y, PROMPT_Z,
                "Brian's Boatworks", openRoot)
            if h then
                prompt = h
                say("prompt: shown on the dock")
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