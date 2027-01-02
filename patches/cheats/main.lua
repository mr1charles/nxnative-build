-- Cheats: does what the app's Cheats panel asks for. The panel puts names in require("menu").cheats
-- (menu.cpp, Cheat()); "name on" / "name off" switch a toggle. Toggles are off again after a restart.
local box = require("menu")
local function me() return N.PLAYER_PED_ID() end
local function player() return N.PLAYER_ID() end

local function notify(text)
  N.BEGIN_TEXT_COMMAND_THEFEED_POST("STRING")
  N.ADD_TEXT_COMPONENT_SUBSTRING_PLAYER_NAME(text)
  N.END_TEXT_COMMAND_THEFEED_POST_TICKER(false, false)
end
local function car()
  local p = me()
  return Nb.IS_PED_IN_ANY_VEHICLE(p, false) and N.GET_VEHICLE_PED_IS_IN(p, false) or nil
end

local weapons = {"KNIFE", "NIGHTSTICK", "HAMMER", "BAT", "CROWBAR", "GOLFCLUB", "PISTOL", "COMBATPISTOL",
  "APPISTOL", "PISTOL50", "STUNGUN", "MICROSMG", "SMG", "ASSAULTSMG", "MG", "COMBATMG", "ASSAULTRIFLE",
  "CARBINERIFLE", "ADVANCEDRIFLE", "SPECIALCARBINE", "BULLPUPRIFLE", "PUMPSHOTGUN", "SAWNOFFSHOTGUN",
  "ASSAULTSHOTGUN", "BULLPUPSHOTGUN", "SNIPERRIFLE", "HEAVYSNIPER", "GRENADELAUNCHER", "RPG", "MINIGUN",
  "GRENADE", "STICKYBOMB", "SMOKEGRENADE", "BZGAS", "MOLOTOV", "PETROLCAN", "FIREEXTINGUISHER"}

local on = {}
local undo = {  -- what switching a toggle off has to put back
  god = function() N.SET_PLAYER_INVINCIBLE(player(), false) end,
  ammo = function() N.SET_PED_INFINITE_AMMO_CLIP(me(), false) end,
  never_wanted = function() N.SET_MAX_WANTED_LEVEL(5) end,
  fast_run = function() N.SET_RUN_SPRINT_MULTIPLIER_FOR_PLAYER(player(), 1.0) end,
  slow_mo = function() N.SET_TIME_SCALE(1.0) end,
}
local god_car  -- the one vehicle made invincible
local function free_car()
  if god_car and Nb.DOES_ENTITY_EXIST(god_car) then N.SET_ENTITY_INVINCIBLE(god_car, false) end
  god_car = nil
end
undo.car_god = free_car

local function spawn(name)
  local h = joaat(name)
  if not (Nb.IS_MODEL_IN_CDIMAGE(h) and Nb.IS_MODEL_A_VEHICLE(h)) then notify("Not in this game") return end
  N.REQUEST_MODEL(h)
  local t0 = game.time()
  while not Nb.HAS_MODEL_LOADED(h) do
    if game.time() - t0 > 5000 then notify("Could not load it, try again") return end
    wait(0)
  end
  local p = me()
  local x, y, z = Nv.GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS(car() or p, 0.0, 7.0, 0.5)
  local v = N.CREATE_VEHICLE(h, x, y, z, Nf.GET_ENTITY_HEADING(p), false, false)
  N.SET_MODEL_AS_NO_LONGER_NEEDED(h)
  if v == 0 then notify("No room for it here") return end
  N.SET_VEHICLE_ON_GROUND_PROPERLY(v)
  N.SET_PED_INTO_VEHICLE(p, v, -1)
  N.SET_VEHICLE_AS_NO_LONGER_NEEDED(native.ref(v))  -- the game may clean it up once it is left behind
end

local weathers, weather = {"EXTRASUNNY", "CLOUDS", "RAIN", "THUNDER", "FOGGY", "XMAS"}, 0
local actions = {
  heal = function()
    local p = me()
    N.SET_ENTITY_HEALTH(p, N.GET_ENTITY_MAX_HEALTH(p))
    N.SET_PED_ARMOUR(p, 100)
  end,
  weapons = function()
    for _, n in ipairs(weapons) do
      local h = joaat("WEAPON_" .. n)
      if Nb.IS_WEAPON_VALID(h) then N.GIVE_WEAPON_TO_PED(me(), h, 9999, false, false) end
    end
    N.GIVE_WEAPON_TO_PED(me(), joaat("GADGET_PARACHUTE"), 1, false, false)
    notify("All weapons")
  end,
  money = function()
    local who = ({PLAYER_ZERO = 0, PLAYER_ONE = 1, PLAYER_TWO = 2})
    local model = N.GET_ENTITY_MODEL(me()) & 0xFFFFFFFF
    for name, i in pairs(who) do
      if joaat(name) & 0xFFFFFFFF == model then
        local stat, cash = joaat("SP" .. i .. "_TOTAL_CASH"), native.ref()
        if not Nb.STAT_GET_INT(stat, cash, -1) then break end
        N.STAT_SET_INT(stat, math.min(cash:int() + 1000000, 2000000000), true)
        notify("+$1,000,000")
        return
      end
    end
    notify("Only for Michael, Franklin and Trevor")
  end,
  wanted_up = function()
    N.SET_PLAYER_WANTED_LEVEL(player(), math.min(5, N.GET_PLAYER_WANTED_LEVEL(player()) + 1), false)
    N.SET_PLAYER_WANTED_LEVEL_NOW(player(), false)
  end,
  wanted_clear = function() N.CLEAR_PLAYER_WANTED_LEVEL(player()) end,
  fix_car = function()
    local v = car()
    if not v then notify("Get in a vehicle first") return end
    N.SET_VEHICLE_FIXED(v)
    N.SET_VEHICLE_DIRT_LEVEL(v, 0.0)
    N.SET_VEHICLE_ON_GROUND_PROPERLY(v)
  end,
  marker = function()
    local blip = N.GET_FIRST_BLIP_INFO_ID(8)
    if not Nb.DOES_BLIP_EXIST(blip) then notify("Put a marker on the map first") return end
    local x, y = Nv.GET_BLIP_INFO_ID_COORD(blip)
    local target, ground = car() or me(), native.ref()
    local ox, oy, oz = Nv.GET_ENTITY_COORDS(target, true)
    for _, h in ipairs({1000.0, 800.0, 600.0, 400.0, 200.0, 100.0, 50.0, 25.0}) do
      N.SET_ENTITY_COORDS_NO_OFFSET(target, x, y, h, false, false, false)
      N.REQUEST_COLLISION_AT_COORD(x, y, h)
      wait(100)
      if Nb.GET_GROUND_Z_FOR_3D_COORD(x, y, h, ground) then
        N.SET_ENTITY_COORDS_NO_OFFSET(target, x, y, ground:float() + 1.0, false, false, false)
        return
      end
    end
    N.SET_ENTITY_COORDS_NO_OFFSET(target, ox, oy, oz, false, false, false)  -- not left falling from the sky
    notify("No ground found there")
  end,
  weather = function()
    weather = weather % #weathers + 1
    N.SET_WEATHER_TYPE_NOW_PERSIST(weathers[weather])
  end,
  time = function() N.SET_CLOCK_TIME((N.GET_CLOCK_HOURS() + 6) % 24, 0, 0) end,
}

local function do_cheat(c)
  local name, state = c:match("^(%S+) (%S+)$")
  if state == "on" then on[name] = true
  elseif state == "off" then on[name] = nil if undo[name] then undo[name]() end
  elseif name == "spawn" then spawn(state)
  elseif actions[c] then actions[c]() end
end

local function apply()
  local p, pl, v = me(), player(), car()
  if on.god then N.SET_PLAYER_INVINCIBLE(pl, true) end
  if on.ammo then N.SET_PED_INFINITE_AMMO_CLIP(p, true) end
  if on.never_wanted then N.CLEAR_PLAYER_WANTED_LEVEL(pl) N.SET_MAX_WANTED_LEVEL(0) end
  if on.fast_run then N.SET_RUN_SPRINT_MULTIPLIER_FOR_PLAYER(pl, 1.49) end
  if on.super_jump then N.SET_SUPER_JUMP_THIS_FRAME(pl) end
  if on.boom then N.SET_EXPLOSIVE_AMMO_THIS_FRAME(pl) end
  if on.slow_mo then N.SET_TIME_SCALE(0.4) end
  if on.car_god then
    if v ~= god_car then free_car() end
    if v then god_car = v N.SET_ENTITY_INVINCIBLE(v, true) end
  end
end

local last_error = -10000
local function guarded(f, ...)
  local ok, err = pcall(f, ...)
  if not ok and game.time() - last_error > 5000 then
    last_error = game.time()
    log("cheat failed: " .. tostring(err))
    notify("That cheat did not work")
  end
end
function tick()
  box.cheats = box.cheats or {}
  while #box.cheats > 0 do guarded(do_cheat, table.remove(box.cheats, 1)) end
  guarded(apply)
end
