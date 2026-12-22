-- Brian's Boatworks & Marina - Linux remake, v0.1.0 (M1 skeleton)
-- The original mod (c) 2026 sjackp is Windows-only (DLL + ViceHook + NMVI UI); this is an
-- independent Linux implementation for PengVIn + VISE. The boat catalog, prices, 45% resale
-- rate and fleet-of-5 economy are inspired by the original; see PLAN.md for the roadmap.
--
-- M1 (this build): map blip at the marina, interaction prompt at the hoist, placeholder menu.
-- M2: boat catalog + buying + fleet persisted in your save.  M3: recall/store.  M4: selling.

local VERSION = "0.1.0-m1"

local okUI, GameUI = pcall(require, "game_ui")

-- Brian's Boat Works and Marina, KY_41: the hoist both the lift and the sling placements use
-- (coordinates from the original mod's source).
local MARINA_X, MARINA_Y, MARINA_Z = -2545.92, -5793.084, 2.2545
local PROMPT_RANGE = 35.0      -- meters from the hoist at which the prompt appears
local DOCK_SPRITE = 0x7d52716d -- BLIP_LOCATION_DOCK, the original's marina blip sprite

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

-- ---------- marina menu ----------
local function openMenu()
    say("menu: opened at the hoist")
    if not okUI then
        vise.log("brians-marina: the menu needs game_ui.luau from VISE's scripts/lib")
        return
    end
    local rows = {
        "Buy a boat    (M2, soon)",
        "My fleet      (M2, soon)",
        "Recall a boat (M3, soon)",
        "Store a boat  (M3, soon)",
        "Sell a boat   (M4, soon)",
        "About",
    }
    local ok, err = GameUI.menu(rows, {
        on_select = function(index: number)
            if index == #rows then
                GameUI.hint("BRIAN'S BOATWORKS",
                    "Linux remake v" .. VERSION ..
                    ". Catalog, fleet, recall and sale arrive in M2-M4. Original mod (c) sjackp.", 8)
            else
                GameUI.hint("BRIAN'S BOATWORKS", rows[index] .. " is not in this milestone yet.", 4)
            end
        end,
    })
    if not ok then say("menu: " .. tostring(err)) end
end

-- ---------- prompt + tick ----------
local prompt = nil
local function dropPrompt()
    if prompt then pcall(function() prompt:remove() end) end
    prompt = nil
end

say("v" .. VERSION .. " loaded (M1 skeleton). GameUI " ..
    (okUI and "found" or "NOT found (blip/menu need scripts/lib/game_ui.luau)"))

vise.on_tick(function(_dt: number)
    for _ = 1, 8 do
        local line = table.remove(queue, 1)
        if not line then break end
        vise.log(line)
    end
    if okUI then GameUI.update() end
    if not blipDone then makeBlip() end

    local x, y = myPos()
    if not x then return end
    local dx, dy = x - MARINA_X, y - MARINA_Y
    if dx * dx + dy * dy <= PROMPT_RANGE * PROMPT_RANGE then
        if not prompt and okUI then
            local h, err = GameUI.prompt_at(MARINA_X, MARINA_Y, MARINA_Z + 1.0,
                "Brian's Boatworks", openMenu)
            if h then prompt = h else say("prompt: " .. tostring(err)) end
        end
    else
        dropPrompt()
    end
end)