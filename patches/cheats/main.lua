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
local effects  -- the Chaos Mod effects (lib/chaos_effects.lua), loaded when one is first asked for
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
  money = function(amount)
    amount = math.max(1, math.min(tonumber(amount) or 1000000, 1000000000))
    local who = ({PLAYER_ZERO = 0, PLAYER_ONE = 1, PLAYER_TWO = 2})
    local model = N.GET_ENTITY_MODEL(me()) & 0xFFFFFFFF
    for name, i in pairs(who) do
      if joaat(name) & 0xFFFFFFFF == model then
        local stat, cash = joaat("SP" .. i .. "_TOTAL_CASH"), native.ref()
        if not Nb.STAT_GET_INT(stat, cash, -1) then break end
        N.STAT_SET_INT(stat, math.min(cash:int() + math.floor(amount), 2000000000), true)
        notify("+$" .. math.floor(amount))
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
  weather = function(name)
    local known = name and ({SUNNY = "EXTRASUNNY", CLEAR = "EXTRASUNNY", CLOUDY = "CLOUDS", RAIN = "RAIN", THUNDER = "THUNDER",
      STORM = "THUNDER", FOG = "FOGGY", SNOW = "XMAS"})[name:upper()]
    if known then N.SET_WEATHER_TYPE_NOW_PERSIST(known) return end
    weather = weather % #weathers + 1
    N.SET_WEATHER_TYPE_NOW_PERSIST(weathers[weather])
  end,
  time = function(hour)
    hour = tonumber(hour)
    N.SET_CLOCK_TIME(hour and math.floor(hour) % 24 or (N.GET_CLOCK_HOURS() + 6) % 24, 0, 0)
  end,
}

--- what the assistant can do besides (menu.cpp, OpenAsk): "name ARG ARG" ---

local function number(v, default, low, high) return math.floor(math.max(low, math.min(tonumber(v) or default, high))) end
local function load_model(...)
  for _, name in ipairs({...}) do
    local h = joaat(name)
    if Nb.IS_MODEL_IN_CDIMAGE(h) then
      N.REQUEST_MODEL(h)
      local t0 = game.time()
      while not Nb.HAS_MODEL_LOADED(h) do
        if game.time() - t0 > 5000 then notify("Could not load it, try again") return end
        wait(0)
      end
      return h
    end
  end
  notify("Not in this game")
end

local kinds = {MAN = {"A_M_Y_DOWNTOWN_01", "A_M_M_SKATER_01", "A_M_Y_HIPPY_01"}, WOMAN = {"A_F_Y_HIPSTER_01", "A_F_Y_BEACH_01", "A_F_M_SKIDROW_01"},
  COP = {"S_M_Y_COP_01"}, SOLDIER = {"S_M_Y_MARINE_01", "S_M_Y_SWAT_01"}, GANG = {"G_M_Y_BALLASOUT_01", "G_M_Y_BALLAORIG_01"},
  BUSINESS = {"A_M_Y_BUSINESS_01"}, CLOWN = {"S_M_Y_CLOWN_01"}, ZOMBIE = {"U_M_Y_ZOMBIE_01"}, ALIEN = {"S_M_M_MOVALIEN_01"},
  DOG = {"A_C_CHOP"}, CAT = {"A_C_CAT_01"}, MONKEY = {"A_C_CHIMP"}, COUGAR = {"A_C_MTLION"}, COW = {"A_C_COW"}, DEER = {"A_C_DEER"}, PIG = {"A_C_PIG"}}
local people = {}  -- made here, oldest first: the game gets the oldest back past 30
local function make_people(kind, count, side)
  kind = (kind or "MAN"):upper()
  local models = kinds[kind] or kinds[kind:gsub("S$", "")]
  if not models then notify("I do not know that kind of person") return end
  local p = me()
  for i = 1, number(count, 1, 1, side == "friends" and 7 or 15) do
    local h = load_model(models[(i - 1) % #models + 1], models[1])
    if not h then return end
    local angle = (i * 40 - 20) * math.pi / 180  -- a ring of nine, then a wider one
    local far = 3.0 + (i - 1) // 9 * 2.5 + (side == "enemies" and 12.0 or 0.0)
    local x, y, z = Nv.GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS(p, math.sin(angle) * far, math.cos(angle) * far, 0.0)
    local animal = models[1]:sub(1, 4) == "A_C_"
    local ped = N.CREATE_PED(animal and 28 or 4, h, x, y, z, Nf.GET_ENTITY_HEADING(p) + 180.0, false, false)
    N.SET_MODEL_AS_NO_LONGER_NEEDED(h)
    if ped ~= 0 then
      people[#people + 1] = ped
      if side and not animal then
        N.GIVE_WEAPON_TO_PED(ped, joaat("WEAPON_CARBINERIFLE"), 9999, false, true)
        N.SET_PED_COMBAT_ATTRIBUTES(ped, 46, true)  -- fights, never flees
      end
      if side == "friends" then
        N.SET_PED_AS_GROUP_MEMBER(ped, N.GET_PLAYER_GROUP(player()))
        N.SET_PED_NEVER_LEAVES_GROUP(ped, true)
        N.SET_PED_RELATIONSHIP_GROUP_HASH(ped, N.GET_PED_RELATIONSHIP_GROUP_HASH(p))
      elseif side == "enemies" then
        N.TASK_COMBAT_PED(ped, p, 0, 16)
        N.SET_PED_KEEP_TASK(ped, true)
      end
    end
  end
  while #people > 30 do
    local old = table.remove(people, 1)
    if Nb.DOES_ENTITY_EXIST(old) then N.SET_PED_AS_NO_LONGER_NEEDED(native.ref(old)) end
  end
end

local function put(x, y, z)
  local e = car() or me()
  N.SET_ENTITY_COORDS_NO_OFFSET(e, x + 0.0, y + 0.0, z + 0.0, false, false, false)
  N.SET_ENTITY_VELOCITY(e, 0.0, 0.0, 0.0)
end

local platform = {}
local function build_platform(height)
  local h = load_model("prop_container_01a", "prop_container_01b", "prop_container_ld")
  if not h then return end
  local x, y, z = Nv.GET_ENTITY_COORDS(car() or me(), true)
  z = math.min(z + number(height, 150, 10, 1000), 1500.0)
  for _, o in ipairs(platform) do
    if Nb.DOES_ENTITY_EXIST(o) then N.DELETE_OBJECT(native.ref(o)) end
  end
  platform = {}
  for i = 0, 4 do  -- five shipping containers side by side: about 13 by 12 metres, flat on top
    local o = N.CREATE_OBJECT(h, x + (i - 2) * 2.6, y, z, false, false, false)
    if o ~= 0 then
      N.SET_ENTITY_ROTATION(o, 0.0, 0.0, 0.0, 2, true)
      N.FREEZE_ENTITY_POSITION(o, true)
      platform[#platform + 1] = o
    end
  end
  N.SET_MODEL_AS_NO_LONGER_NEEDED(h)
  if #platform < 5 then notify("Could not build it here") return end
  put(x, y, z + 4.5)  -- a container is 2.9 high
end

local places = {AIRPORT = {-1336.0, -3044.0}, PIER = {-1653.0, -948.0}, BEACH = {-1180.0, -1525.0}, CHILIAD = {501.0, 5604.0},
  MAZEBANK = {-75.0, -819.0, 327.0}, VINEWOOD = {711.0, 1198.0}, OBSERVATORY = {-411.0, 1173.0}, SANDY = {1747.0, 3273.0},
  PALETO = {-247.0, 6331.0}, DOWNTOWN = {195.0, -934.0}, CASINO = {925.0, 47.0}}
local function to_ground(x, y)
  local ground = native.ref()
  local ox, oy, oz = Nv.GET_ENTITY_COORDS(car() or me(), true)
  for _, h in ipairs({1000.0, 800.0, 600.0, 400.0, 200.0, 100.0, 50.0, 25.0}) do
    put(x, y, h)
    N.REQUEST_COLLISION_AT_COORD(x, y, h)
    wait(100)
    if Nb.GET_GROUND_Z_FOR_3D_COORD(x, y, h, ground) then put(x, y, ground:float() + 1.0) return end
  end
  put(ox, oy, oz)  -- not left falling from the sky
  notify("No ground found there")
end

local colors = {BLACK = {10, 10, 10}, WHITE = {255, 255, 255}, RED = {200, 0, 0}, BLUE = {0, 40, 200}, GREEN = {0, 140, 30},
  YELLOW = {255, 210, 0}, ORANGE = {255, 100, 0}, PINK = {255, 90, 180}, GOLD = {200, 150, 40}}

local heroes = require("heroes")
heroes.setup(notify, spawn)

local function stop_all()
  heroes.off()
  for name in pairs(on) do if undo[name] then undo[name]() end end
  on = {}
  if effects then effects.stop_all() end
end

local function run_effect(id, seconds)
  if not effects then effects = require("chaos_effects") end
  local status = effects.start(id)
  if status ~= "ok" then notify("That does not work here") return end
  local a = seconds and effects.is_active(id)
  if a and a.duration > 0 then
    a.duration = number(seconds, 20, 5, 600)
    a.ends = a.started + a.duration * 1000
  end
end

local asked = {
  weapon = function(name)
    name = (name or ""):upper()
    local h = joaat((name == "PARACHUTE" and "GADGET_" or "WEAPON_") .. name)
    if not Nb.IS_WEAPON_VALID(h) then notify("No such weapon") return end
    N.GIVE_WEAPON_TO_PED(me(), h, 9999, false, true)
  end,
  people = function(kind, n) make_people(kind, n) end,
  friends = function(kind, n) make_people(kind, n, "friends") end,
  enemies = function(kind, n) make_people(kind, n, "enemies") end,
  platform = build_platform,
  up = function(height)
    local x, y, z = Nv.GET_ENTITY_COORDS(car() or me(), true)
    N.GIVE_WEAPON_TO_PED(me(), joaat("GADGET_PARACHUTE"), 1, false, false)
    put(x, y, math.min(z + number(height, 300, 10, 1500), 2000.0))
  end,
  go = function(place)
    place = (place or ""):upper()
    if place == "MARKER" then actions.marker() return end
    local at = places[place]
    if not at then notify("I do not know that place. Put a marker on the map and say: go to my marker") return end
    if at[3] then
      N.REQUEST_COLLISION_AT_COORD(at[1], at[2], at[3])
      put(at[1], at[2], at[3])
    else
      to_ground(at[1], at[2])
    end
  end,
  color = function(name)
    local c, v = colors[(name or ""):upper()], car()
    if not v then notify("Get in a vehicle first") return end
    if not c then notify("I do not know that colour") return end
    N.SET_VEHICLE_CUSTOM_PRIMARY_COLOUR(v, c[1], c[2], c[3])
    N.SET_VEHICLE_CUSTOM_SECONDARY_COLOUR(v, c[1], c[2], c[3])
  end,
  wanted = function(stars)
    stars = number(stars, 1, 0, 5)
    if stars == 0 then N.CLEAR_PLAYER_WANTED_LEVEL(player()) return end
    N.SET_PLAYER_WANTED_LEVEL(player(), stars, false)
    N.SET_PLAYER_WANTED_LEVEL_NOW(player(), false)
  end,
  effect = run_effect,
  hero = function(name) heroes.set(name) end,
  power = function(name, number) heroes.use(name, number) end,
  stop = stop_all,
  money = function(n) actions.money(n) end,
  weather = function(name) actions.weather(name) end,
  time = function(hour) actions.time(hour) end,
}

-- Without the phone's AI: words looked for in the request ("text ..."), all that match are done.
-- {words (any of them), command}; "#" becomes the number in the request.
local words = {
  {{"stop everything", "stop it", "stop all", "back to normal"}, "stop"},
  {{"all weapons", "every weapon", "all guns", "every gun"}, "weapons"},
  {{"rocket", "rpg", "bazooka"}, "weapon RPG"}, {{"minigun"}, "weapon MINIGUN"}, {{"sniper"}, "weapon HEAVYSNIPER"},
  {{"shotgun"}, "weapon PUMPSHOTGUN"}, {{"pistol", "handgun"}, "weapon PISTOL"}, {{"rifle"}, "weapon CARBINERIFLE"},
  {{"grenade launcher"}, "weapon GRENADELAUNCHER"}, {{"grenades", "a grenade"}, "weapon GRENADE"}, {{"molotov"}, "weapon MOLOTOV"},
  {{"knife"}, "weapon KNIFE"}, {{"parachute"}, "weapon PARACHUTE"}, {{"sticky bomb"}, "weapon STICKYBOMB"},
  {{"platform", "high up", "in the sky"}, "platform #"},
  {{"bodyguard", "guards", "friends", "protect me"}, "friends SOLDIER #"},
  {{"enemies", "enemy", "attack me"}, "enemies GANG #"},
  {{"npc", "people", "persons", "a guy", "some guys"}, "people MAN #"}, {{"women", "woman", "girl"}, "people WOMAN #"},
  {{"zombie"}, "people ZOMBIE #"}, {{"clown"}, "people CLOWN #"}, {{"alien"}, "people ALIEN #"}, {{"soldier"}, "people SOLDIER #"},
  {{"spawn cop", "spawn police"}, "people COP #"}, {{"dog"}, "people DOG #"}, {{"cats", "a cat"}, "people CAT #"},
  {{"monkey", "chimp"}, "people MONKEY #"}, {{"cougar", "lion"}, "people COUGAR #"}, {{"cow"}, "people COW #"},
  {{"airport"}, "go AIRPORT"}, {{"pier"}, "go PIER"}, {{"beach"}, "go BEACH"}, {{"mountain", "chiliad"}, "go CHILIAD"},
  {{"maze bank", "tallest", "skyscraper"}, "go MAZEBANK"}, {{"marker", "waypoint"}, "go MARKER"}, {{"sandy shores"}, "go SANDY"},
  {{"paleto"}, "go PALETO"}, {{"vinewood"}, "go VINEWOOD"}, {{"downtown"}, "go DOWNTOWN"},
  {{"supercar", "fast car", "sports car", "a car"}, "spawn ADDER"}, {{"motorbike", "motorcycle"}, "spawn BATI"}, {{"tank"}, "spawn RHINO"},
  {{"helicopter", "chopper"}, "spawn BUZZARD"}, {{"jet", "plane"}, "spawn LAZER"}, {{"monster truck"}, "spawn MONSTER"}, {{"boat"}, "spawn JETMAX"},
  {{"fix", "repair"}, "fix_car"}, {{"heal", "health", "armour", "armor"}, "heal"}, {{"money", "cash", "rich"}, "money #"},
  {{"lose the cops", "lose the police", "no cops", "no police", "no wanted"}, "wanted 0"}, {{"wanted level", "stars"}, "wanted #"},
  {{"rain"}, "weather RAIN"}, {{"thunder", "storm"}, "weather THUNDER"}, {{"snow"}, "weather SNOW"}, {{"fog"}, "weather FOG"},
  {{"sunny", "clear weather", "sunshine"}, "weather SUNNY"}, {{"night"}, "time 23"}, {{"morning"}, "time 7"}, {{"daytime", "noon", "make it day"}, "time 12"},
  {{"invincible", "god mode", "cant die", "immortal"}, "god on"}, {{"infinite ammo", "unlimited ammo"}, "ammo on"},
  {{"super jump", "jump high"}, "super_jump on"}, {{"run fast", "super speed", "run faster"}, "fast_run on"}, {{"slow motion", "slow mo"}, "slow_mo on"},
  {{"explosive bullets", "explosive ammo"}, "boom on"},
  {{"meteor"}, "effect meteorrain"}, {{"airstrike", "air strike"}, "effect misc_airstrike"}, {{"earthquake"}, "effect misc_earthquake"},
  {{"firework"}, "effect misc_fireworks"}, {{"blackout", "lights out"}, "effect world_blackout"}, {{"gravity"}, "effect lowgravity"},
  {{"riot", "chaos"}, "effect peds_attackplayer"}, {{"explode", "blow up"}, "effect vehs_explode"}, {{"drunk"}, "effect player_drunk"},
}
local do_cheat
local function understand(text)
  text = " " .. text:lower():gsub("rainbow", "") .. " "
  local n = text:match("%f[%w](%d+)%f[%W]")
  for i, word in ipairs({"one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten"}) do
    if not n and text:find("%f[%w]" .. word .. "%f[%W]") then n = tostring(i) end
  end
  local done = 0
  for _, w in ipairs(words) do
    for _, phrase in ipairs(w[1]) do
      local at, last = text:find("%f[%w]" .. phrase)
      if at and not (phrase == "a car" and text:sub(last + 1, last + 1):match("%w")) then
        do_cheat((w[2]:gsub(" ?#", n and " " .. n or "")))
        text = text:sub(1, at - 1) .. "." .. text:sub(last + 1)  -- a word counts once: "monster truck" is no second car
        done = done + 1
        break
      end
    end
  end
  if done == 0 then notify("I did not understand that") end
end

function do_cheat(c)
  local name, rest = c:match("^(%S+) ?(.*)$")
  log("cheats: " .. c)
  if name == "text" then return understand(rest) end
  local first, second = rest:match("^(%S*) ?(%S*)")
  if first == "on" and not undo[name] and name ~= "super_jump" and name ~= "boom" then notify("I can not do that") return end
  if first == "" then first = nil end
  if second == "" then second = nil end
  if first == "on" then on[name] = true
  elseif first == "off" then on[name] = nil if undo[name] then undo[name]() end
  elseif name == "spawn" and first then spawn(first)
  elseif asked[name] then asked[name](first, second)
  elseif actions[name] then actions[name]()
  else notify("I can not do that") end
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
  guarded(heroes.update)
  guarded(apply)
  if effects then guarded(effects.update) end
end
function on_stop() heroes.off() end
