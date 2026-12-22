-- Brian's Boatworks & Marina - Linux remake, v0.2.1 (M2: catalog + buying + fleet)
-- The original mod (c) 2026 sjackp is Windows-only (DLL + ViceHook + NMVI UI); this is an
-- independent Linux implementation for PengVIn + VISE. The boat catalog, prices, 45% resale
-- rate and fleet-of-5 economy are inspired by the original; see PLAN.md for the roadmap.
--
-- M1 (done): map blip at the marina, interaction prompt at the hoist, menu.
-- M2 (this build): the 28-boat catalog, buying with cash, fleet of up to 5.
-- M3: recall/store (spawning).  M4: selling at 45%.
--
-- Two VISE-build quirks this script works around (both with patterns proven by other mods):
-- * this VISE has no VISE::_SET_TEXT_LABEL (the profile lacks hooks.text_labels), so the
--   game's list menu cannot show our own words directly. Words go in through
--   vise.gameui.text_set under our own joaat hashes instead, and the menu rows are those
--   hashes - the game looks the words up when it draws the list (bank-heist/vicehustling).
-- * vise.gameui.save_get/save_set are "unavailable" in this build, so the fleet lives in
--   vise.storage (the mod's own key-value store) instead - which is where the original mod
--   kept boat data too (files under %LOCALAPPDATA%, not the save file).

local VERSION = "0.2.5-m2"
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
    hint(string.format("Bought the %s for %s. It is stored at the marina - recalling it arrives in M3.",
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
    local descs = {}
    for i, b in ipairs(fleet) do
        local c = catalogFor(b.model)
        local name = c and c.name or ("Boat " .. i)
        local state = "stored"
        if b.state == "a" then state = "out on the water" end
        table.insert(descs, { text = string.format("%s - %s - %s", name, moneyText(b.price), state) })
    end
    if #descs == 0 then
        table.insert(descs, { text = "No boats yet - buy one from Brian!" })
    end
    openList(descs, function(index: number)
        local b = fleet[index]
        if b then
            local c = catalogFor(b.model)
            hint(string.format("The %s is waiting at the marina. Recalling it arrives in M3.",
                c and c.name or "boat"), 4)
        else
            hint("Brian takes good care of empty docks. See you at the buy menu!", 4)
        end
    end)
end

local function openRoot()
    say("menu: opened at the hoist")
    local descs = {
        { text = "Buy a boat" },
        { text = string.format("My fleet (%d/%d)", #fleet, MAX_FLEET) },
        { text = "Recall a boat (M3, soon)" },
        { text = "Store a boat (M3, soon)" },
        { text = "Sell a boat (M4, soon)" },
        { text = "About" },
    }
    openList(descs, function(index: number)
        if index == 1 then
            openBuyMenu(1)
        elseif index == 2 then
            openFleetMenu()
        elseif index == 6 then
            hint("Linux remake v" .. VERSION .. ". Catalog and buying are in; recall, store and " ..
                "the sale arrive in M3-M4. Original mod (c) sjackp.", 8)
        else
            hint(descs[index].text .. " is not in this milestone yet.", 4)
        end
    end)
end

-- ---------- prompt + tick ----------
local prompt = nil
local dbgT = 0.0
local function dropPrompt()
    if prompt then
        pcall(function() prompt:remove() end)
        say("prompt: removed (left the area)")
    end
    prompt = nil
end

local toldCash = false
loadFleet()
say("v" .. VERSION .. " loaded (M2: catalog + buying + fleet). GameUI " ..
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