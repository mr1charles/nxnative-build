-- Heroes: powers for the player. hero_list.lua (heroes.txt) says who has which; here is what each power does.
-- No wait() here: a power is a job, a function called every frame until it returns true.
local M = require("moves")
local H = {}
local list = {}
local function key_of(name) return (name:upper():gsub("[^A-Z0-9]", "")) end
for line in require("hero_list"):gmatch("[^\n]+") do
  local f = {}
  for part in (line .. ";"):gmatch("([^;]*);") do f[#f + 1] = part end
  local name = f[2]:match("^[^/]+")
  local hero = {name = name, color = {}, has = {}, powers = {}}
  for c in f[3]:gmatch("%d+") do hero.color[#hero.color + 1] = tonumber(c) end
  for p in f[4]:gmatch("%a+") do hero.has[p] = true end
  for i = 5, 8 do
    local label, kind, rest = f[i]:match("^([^=]+)=(%a+)(.*)$")
    local r, g, b = rest:match("@(%d+),(%d+),(%d+)")
    hero.powers[i - 4] = {label = label, kind = kind, arg = rest:match("^:([%w_]+)"),
      color = r and {tonumber(r), tonumber(g), tonumber(b)} or hero.color}
  end
  list[key_of(name)] = hero
end
H.list = list

local function me() return N.PLAYER_PED_ID() end
local function player() return N.PLAYER_ID() end
local notify, spawn = function() end, function() end
-- what the powers draw themselves; the hero's own shapes are in moves.lua
function H.setup(n, s) notify, spawn = n, s end

local hero, flying, rise_until, guard, landed_at, regen_at = nil, false, 0, false, nil, 0
local jobs, later, frozen, clones = {}, {}, {}, {}
local ready = {}  -- power number -> when it can be used again

local function job(f) jobs[#jobs + 1] = {f = f, t0 = game.time()} end
-- Runs `f` after `ms`, or when the hero is switched off; the same key again moves the time.
local function after(name, ms, f) later[name] = {at = game.time() + ms, f = f} end

local function position() return Nv.GET_ENTITY_COORDS(me(), true) end
local function camera()
  local pitch, _, yaw = Nv.GET_GAMEPLAY_CAM_ROT(2)
  local p, y = math.rad(pitch), math.rad(yaw)
  return -math.sin(y) * math.cos(p), math.cos(y) * math.cos(p), math.sin(p), math.cos(y), math.sin(y), yaw
end
-- What the camera looks at, at most `range` metres away.
local function aim(range)
  local cx, cy, cz = Nv.GET_GAMEPLAY_CAM_COORD()
  local fx, fy, fz = camera()
  local x, y, z = position()
  local near = math.sqrt((cx - x) ^ 2 + (cy - y) ^ 2 + (cz - z) ^ 2)  -- not what stands between camera and player
  local far = near + range
  cx, cy, cz, far = cx + fx * near, cy + fy * near, cz + fz * near, range
  local tx, ty, tz = cx + fx * far, cy + fy * far, cz + fz * far
  local ray = N.START_EXPENSIVE_SYNCHRONOUS_SHAPE_TEST_LOS_PROBE(cx, cy, cz, tx, ty, tz, -1, me(), 7)
  local hit, at, normal, entity = native.ref(0), native.ref(0.0, 0.0, 0.0), native.ref(0.0, 0.0, 0.0), native.ref(0)
  if N.GET_SHAPE_TEST_RESULT(ray, hit, at, normal, entity) == 2 and hit:bool() then
    local hx, hy, hz = at:vec()
    return hx, hy, hz, true
  end
  return tx, ty, tz, false
end

local function sphere(x, y, z, r, c, alpha)
  N.DRAW_MARKER(28, x, y, z, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, r, r, r, c[1], c[2], c[3], alpha, false, false, 2, false, nil, nil, false)
end
local function light(x, y, z, c, range) N.DRAW_LIGHT_WITH_RANGE(x, y, z, c[1], c[2], c[3], range, 6.0) end
local function line(x0, y0, z0, x1, y1, z1, c, w) M.ribbon({x0, y0, z0}, {x1, y1, z1}, w or 0.03, w or 0.03, c, 230) end
local function boom(x, y, z, kind, scale) N.ADD_EXPLOSION(x, y, z, kind or 0, scale or 1.0, true, false, 0.3) end

-- f(entity, is_ped, x, y, z) for everyone and every vehicle nearer than `radius`, but not the player and the clones.
local function near(x, y, z, radius, f)
  local p, own = me(), {}
  for _, c in ipairs(clones) do own[c] = true end
  local function look(e, is_ped)
    if e == p or own[e] or not Nb.DOES_ENTITY_EXIST(e) then return end
    local ex, ey, ez = Nv.GET_ENTITY_COORDS(e, true)
    if (ex - x) ^ 2 + (ey - y) ^ 2 + (ez - z) ^ 2 < radius * radius then f(e, is_ped, ex, ey, ez) end
  end
  for _, e in ipairs(world.peds()) do look(e, true) end
  for _, e in ipairs(world.vehicles()) do look(e, false) end
end
local function push(e, is_ped, vx, vy, vz, damage)
  if is_ped then
    N.SET_PED_TO_RAGDOLL(e, 2500, 3500, 0, false, false, false)
    if damage then N.APPLY_DAMAGE_TO_PED(e, damage, true) end
  end
  N.APPLY_FORCE_TO_ENTITY(e, 1, vx + 0.0, vy + 0.0, vz + 0.0, 0.0, 0.0, 0.0, 0, false, true, true, false, true)
end
-- Away from a point (force > 0) or to it (force < 0).
local function shove(x, y, z, radius, force, up, damage)
  near(x, y, z, radius, function(e, is_ped, ex, ey, ez)
    local dx, dy = ex - x, ey - y
    local d = math.max(0.5, math.sqrt(dx * dx + dy * dy))
    push(e, is_ped, dx / d * force, dy / d * force, up, damage)
  end)
end
local function freeze(radius, ms)
  local x, y, z = position()
  local till = game.time() + ms
  near(x, y, z, radius, function(e)
    if not frozen[e] then N.FREEZE_ENTITY_POSITION(e, true) end
    frozen[e] = till
  end)
end
local function unfreeze(all)
  local t = game.time()
  for e, till in pairs(frozen) do
    if all or t >= till then
      if Nb.DOES_ENTITY_EXIST(e) then N.FREEZE_ENTITY_POSITION(e, false) end
      frozen[e] = nil
    end
  end
end
-- Something thrown where the camera looks: touch(x, y, z) every 50 ms, land(x, y, z) at the end.
-- `n` is the number of the power: it leaves from the hand, mouth, eyes... of that move.
local function throw(n, speed, range, spread, size, c, land, touch, extra)
  local x, y, z = M.muzzle(n)
  local tx, ty, tz = aim(range)
  tx, ty, tz = tx + (math.random() - 0.5) * spread, ty + (math.random() - 0.5) * spread, tz + (math.random() - 0.5) * spread * 0.5
  local dx, dy, dz = tx - x, ty - y, tz - z
  local d = math.max(0.1, math.sqrt(dx * dx + dy * dy + dz * dz))
  local touched = 0
  job(function(t)
    local s = math.min(1.0, (t / 1000 * speed + 1.5) / d)
    local px, py, pz = x + dx * s, y + dy * s, z + dz * s
    M.shot(n, t, px, py, pz, dx / d, dy / d, dz / d, size, c)
    light(px, py, pz, c, 4.0 + size * 10)
    if extra then extra(px, py, pz) end
    if touch and t - touched >= 50 then touched = t touch(px, py, pz, dx / d, dy / d) end
    if s >= 1.0 then
      if land then land(px, py, pz) end
      return true
    end
  end)
end

local function stop_flying()
  if not flying then return end
  flying = false
  local p = me()
  N.SET_ENTITY_HAS_GRAVITY(p, true)
  N.CLEAR_PED_TASKS(p)
end
local function wheel_in(x, y, z)  -- the player is pulled to a point
  stop_flying()
  job(function(t)
    local px, py, pz = position()
    local dx, dy, dz = x - px, y - py, z + 1.5 - pz
    local d = math.sqrt(dx * dx + dy * dy + dz * dz)
    if d < 3.0 or t > 2500 then return true end
    N.SET_ENTITY_VELOCITY(me(), dx / d * 38.0, dy / d * 38.0, dz / d * 38.0 + 4.0)
  end)
end

-- kind = {how long until it can be used again in ms, function(color, arg)}
local kinds = {
  fly = {300, function()
    if flying then stop_flying() return end
    local p = me()
    flying, rise_until = true, game.time() + 700
    N.SET_ENTITY_HAS_GRAVITY(p, false)
    N.CLEAR_PED_TASKS(p)
    N.TASK_SKY_DIVE(p)
  end},
  beam = {300, function(c, _, n)
    local last = -100
    job(function(t)
      local x, y, z = position()
      local tx, ty, tz, hit = aim(120.0)
      local mx, my, mz = M.muzzle(n)
      M.beam(n, t, mx, my, mz, tx, ty, tz, 0.12, c)
      if t - last >= 100 then
        last = t
        near(tx, ty, tz, 2.5, function(e, is_ped)
          push(e, is_ped, (tx - x) * 0.05, (ty - y) * 0.05, 1.0, 40)
          if is_ped then N.START_ENTITY_FIRE(e) end
        end)
      end
      if t > 900 then
        if hit then boom(tx, ty, tz, 0, 0.5) end
        return true
      end
    end)
  end},
  blast = {2200, function(c, _, n)
    local last = 0
    job(function(t)
      local x, y, z = position()
      if t < 600 then  -- charging
        light(x, y, z, c, 12.0)
        return
      end
      local tx, ty, tz = aim(70.0)
      local mx, my, mz = M.muzzle(n)
      M.beam(n, t - 600, mx, my, mz, tx, ty, tz, 0.6, c)
      if t - last >= 250 then
        last = t
        boom(tx, ty, tz, 4, 1.0)
        shove(tx, ty, tz, 8.0, 25.0, 8.0, 100)
      end
      return t > 1900
    end)
  end},
  ball = {500, function(c, _, n)
    throw(n, 55.0, 120.0, 0.0, 1.0, c,
      function(x, y, z) boom(x, y, z, 4, 1.0) shove(x, y, z, 7.0, 25.0, 8.0) end)
  end},
  volley = {900, function(c, _, n)
    for i = 0, 9 do
      local thrown = false
      job(function(t)
        if not thrown and t >= i * 70 then
          thrown = true
          throw(n, 80.0, 90.0, 5.0, 0.45, c, function(x, y, z)
            if i % 3 == 0 then boom(x, y, z, 0, 0.3) end
            near(x, y, z, 2.5, function(e, is_ped) push(e, is_ped, 0.0, 0.0, 4.0, 60) end)
          end)
        end
        return thrown
      end)
    end
  end},
  nova = {3000, function(c, _, n)
    local x, y, z = position()
    local ring = 0
    job(function(t)
      local r = math.min(16.0, t / 40)
      sphere(x, y, z, r, c, 50)
      M.ring(n, t, x, y, z, r, 1.6, c)
      light(x, y, z, c, r + 5.0)
      if t >= ring * 200 and ring < 3 then
        ring = ring + 1
        for i = 0, 4 do
          local a = i * math.pi * 2 / 5 + ring
          boom(x + math.cos(a) * ring * 5.0, y + math.sin(a) * ring * 5.0, z, 4, 1.0)
        end
        shove(x, y, z, ring * 6.0, 30.0, 12.0, 150)
      end
      return t > 800
    end)
  end},
  wave = {800, function(c, _, n)
    local x, y, z = position()
    shove(x, y, z, 20.0, 45.0, 14.0, 20)
    N.SHAKE_GAMEPLAY_CAM("SMALL_EXPLOSION_SHAKE", 0.3)
    job(function(t) sphere(x, y, z, 1.0 + t / 20, c, 40) M.ring(n, t, x, y, z, 1.0 + t / 20, 1.1, c) return t > 400 end)
  end},
  pull = {800, function(c, _, n)
    local x, y, z = position()
    local mx, my, mz = M.muzzle(n)
    near(x, y, z, 35.0, function(_, _, ex, ey, ez) job(function(t) line(mx, my, mz, ex, ey, ez, c) return t > 300 end) end)
    shove(x, y, z, 35.0, -28.0, 5.0)
  end},
  slam = {1500, function(c, _, n)
    stop_flying()
    N.SET_ENTITY_VELOCITY(me(), 0.0, 0.0, 14.0)
    job(function(t)
      if t < 500 then return end
      local p = me()
      if t < 3000 and Nf.GET_ENTITY_HEIGHT_ABOVE_GROUND(p) > 1.6 then N.SET_ENTITY_VELOCITY(p, 0.0, 0.0, -45.0) return end
      local x, y, z = position()
      N.SHAKE_GAMEPLAY_CAM("SMALL_EXPLOSION_SHAKE", 0.6)
      for i = 0, 5 do
        local a = i * math.pi / 3
        boom(x + math.cos(a) * 5.0, y + math.sin(a) * 5.0, z, 0, 1.0)
      end
      shove(x, y, z, 14.0, 25.0, 15.0, 150)
      job(function(s) M.ring(n, s, x, y, z - 0.6, 1.0 + s / 30, 1.3, c) return s > 450 end)
      return true
    end)
  end},
  dash = {600, function(c, _, n)
    local fx, fy, fz = camera()
    if not flying then fz = math.max(0.0, math.min(fz, 0.3)) end
    local last = -100
    job(function(t)
      local x, y, z = position()
      N.SET_ENTITY_VELOCITY(me(), fx * 50.0, fy * 50.0, fz * 50.0)
      M.shot(n, t, x + fx * 0.6, y + fy * 0.6, z + 0.2, fx, fy, fz, 0.9, c)
      for i = -1, 1 do line(x, y, z + i * 0.45, x - fx * (8.0 - i * i * 3), y - fy * (8.0 - i * i * 3), z + i * 0.45 - fz * 8.0, c, 0.08) end
      light(x, y, z, c, 10.0)
      if t - last >= 80 then
        last = t
        near(x + fx * 2.0, y + fy * 2.0, z, 3.5, function(e, is_ped) push(e, is_ped, fx * 35.0, fy * 35.0, 10.0, 120) end)
      end
      return t > 550
    end)
  end},
  blink = {500, function(c, _, n)
    local x, y, z = position()
    local fx, fy = camera()
    local tx, ty, tz, hit = aim(60.0)
    if hit then tx, ty = tx - fx * 1.0, ty - fy * 1.0 end
    N.SET_ENTITY_COORDS_NO_OFFSET(me(), tx, ty, tz + 1.0, false, false, false)
    job(function(t)
      sphere(x, y, z, 1.2 - t / 400, c, 110)
      M.ring(n, t, x, y, z, 0.3 + t / 400, 0.5, c, 5)
      M.ring(n, t, tx, ty, tz, 1.3 - t / 400, 0.5, c, 5)
      light(tx, ty, tz, c, 8.0)
      return t > 400
    end)
  end},
  bolt = {700, function(c, _, n)
    local tx, ty, tz = aim(120.0)
    N.FORCE_LIGHTNING_FLASH()
    boom(tx, ty, tz, 4, 1.0)
    shove(tx, ty, tz, 9.0, 12.0, 8.0, 150)
    job(function(t)
      local x, y, z = tx, ty, tz
      for i = 1, 10 do  -- a new jagged line every frame
        local nx, ny, nz = tx + (math.random() - 0.5) * 5.0, ty + (math.random() - 0.5) * 5.0, tz + i * 6.0
        line(x, y, z, nx, ny, nz, c, 0.14)
        line(x + 0.1, y, z, nx + 0.1, ny, nz, {255, 255, 255})
        x, y, z = nx, ny, nz
      end
      M.ring(n, t, tx, ty, tz, 1.0 + t / 60, 0.8, c, 5)
      light(tx, ty, tz + 1.0, c, 25.0)
      return t > 400
    end)
  end},
  ice = {1000, function(c, _, n)
    freeze(18.0, 6000)
    local x, y, z = position()
    job(function(t)
      if t < 500 then M.ring(n, t, x, y, z - 0.4, t / 28 + 0.5, 1.4, c, 10) end
      for e in pairs(frozen) do
        if Nb.DOES_ENTITY_EXIST(e) then
          local ex, ey, ez = Nv.GET_ENTITY_COORDS(e, true)
          light(ex, ey, ez, c, 3.0)
        end
      end
      return t > 6000
    end)
  end},
  fire = {900, function(c, _, n)
    local x, y, z = position()
    local fx, fy = camera()
    for i = 1, 4 do N.ADD_EXPLOSION(x + fx * i * 4.0, y + fy * i * 4.0, z, 3, 1.0, true, false, 0.0) end
    near(x + fx * 9.0, y + fy * 9.0, z, 10.0, function(e, is_ped) if is_ped then N.START_ENTITY_FIRE(e) end end)
    job(function(t)
      local s = t / 500 * 16.0
      for i = 0, 2 do M.shot(n, t + i * 90, x + fx * s * (1 - i * 0.25), y + fy * s * (1 - i * 0.25), z + 0.3, fx, fy, 0.0, 1.4 + s / 8, c) end
      return t > 500
    end)
  end},
  heal = {1000, function(c, _, n)
    local p = me()
    N.SET_ENTITY_HEALTH(p, N.GET_ENTITY_MAX_HEALTH(p))
    N.SET_PED_ARMOUR(p, 100)
    job(function(t) local x, y, z = position() M.ring(n, t, x, y, z - 0.8 + t / 500, 0.9, 0.5, c, 5) light(x, y, z, c, 6.0) return t > 900 end)
  end},
  slow = {1000, function()
    N.SET_TIME_SCALE(0.35)
    after("slow", 6000, function() N.SET_TIME_SCALE(1.0) end)
  end},
  freeze = {1000, function(c, _, n)
    freeze(70.0, 5000)
    local x, y, z = position()
    job(function(t) sphere(x, y, z, 1.0 + t / 15, c, 40) M.ring(n, t, x, y, z, 1.0 + t / 15, 1.5, c) return t > 500 end)
  end},
  clones = {1500, function()
    local p = me()
    for _ = 1, 3 - #clones do
      local x, y, z = Nv.GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS(p, (#clones - 1) * 1.8, -1.5, 0.0)
      local c = N.CLONE_PED(p, Nf.GET_ENTITY_HEADING(p), false, false)
      if c == 0 then break end
      clones[#clones + 1] = c
      N.SET_ENTITY_COORDS_NO_OFFSET(c, x, y, z, false, false, false)
      N.GIVE_WEAPON_TO_PED(c, joaat("WEAPON_PISTOL"), 9999, false, true)
      N.SET_PED_AS_GROUP_MEMBER(c, N.GET_PLAYER_GROUP(player()))
      N.SET_PED_NEVER_LEAVES_GROUP(c, true)
      N.SET_PED_RELATIONSHIP_GROUP_HASH(c, N.GET_PED_RELATIONSHIP_GROUP_HASH(p))
      N.SET_PED_COMBAT_ATTRIBUTES(c, 46, true)
    end
    after("clones", 40000, function()
      for _, c in ipairs(clones) do if Nb.DOES_ENTITY_EXIST(c) then N.DELETE_PED(native.ref(c)) end end
      clones = {}
    end)
  end},
  invis = {500, function()
    local p, pl = me(), player()
    N.SET_ENTITY_ALPHA(p, 50, false)
    N.SET_EVERYONE_IGNORE_PLAYER(pl, true)
    after("invis", 12000, function()
      N.RESET_ENTITY_ALPHA(p)
      N.SET_EVERYONE_IGNORE_PLAYER(pl, false)
    end)
  end},
  lift = {2500, function(c)
    local x, y, z = position()
    local held = {}
    near(x, y, z, 22.0, function(e, is_ped)
      if #held >= 16 then return end
      held[#held + 1] = e
      if is_ped then N.SET_PED_TO_RAGDOLL(e, 4000, 5000, 0, false, false, false) end
    end)
    job(function(t)
      local fx, fy = camera()
      for _, e in ipairs(held) do
        if Nb.DOES_ENTITY_EXIST(e) then
          local ex, ey, ez = Nv.GET_ENTITY_COORDS(e, true)
          light(ex, ey, ez, c, 3.0)
          if t > 2000 then N.SET_ENTITY_VELOCITY(e, fx * 45.0, fy * 45.0, 8.0)  -- thrown where the camera looks
          else N.SET_ENTITY_VELOCITY(e, 0.0, 0.0, ez < z + 6.0 and 5.0 or 0.2) end
        end
      end
      return t > 2000
    end)
  end},
  rush = {900, function(c, _, n)
    local last = -100
    job(function(t)
      local x, y, z = position()
      local fx, fy, _, rx, ry = camera()
      for _ = 1, 4 do
        local side, up, far = (math.random() - 0.5) * 2.0, math.random() * 1.2 - 0.2, 1.0 + math.random() * 2.0
        M.shot(n, t, x + fx * far + rx * side, y + fy * far + ry * side, z + up, fx, fy, 0.0, 0.55, c)
      end
      if t - last >= 120 then
        last = t
        near(x + fx * 2.5, y + fy * 2.5, z, 3.5, function(e, is_ped)
          push(e, is_ped, fx * (t > 850 and 50.0 or 6.0), fy * (t > 850 and 50.0 or 6.0), t > 850 and 15.0 or 1.0, 35)
        end)
      end
      return t > 1000
    end)
  end},
  slash = {500, function(c, _, n)
    local _, _, _, rx, ry = camera()
    local white = {255, 255, 255}
    throw(n, 60.0, 70.0, 0.0, 0.7, c, function(x, y, z) boom(x, y, z, 0, 0.5) end,
    function(x, y, z, dx, dy) near(x, y, z, 3.5, function(e, is_ped) push(e, is_ped, dx * 20.0, dy * 20.0, 6.0, 120) end) end,
    function(x, y, z)
      for i = -6, 6 do  -- a crescent, thin at its ends
        local a, b = i * 0.4, (i + 1) * 0.4
        local p, q = {x + rx * a, y + ry * a, z + 1.2 - a * a * 0.3}, {x + rx * b, y + ry * b, z + 1.2 - b * b * 0.3}
        M.ribbon(p, q, 0.28 - math.abs(i) * 0.04, 0.28 - math.min(6, math.abs(i + 1)) * 0.04, c, 190)
        M.ribbon(p, q, 0.05, 0.05, white, 240)
      end
    end)
  end},
  meteor = {5000, function(c, _, n)
    local tx, ty, tz = aim(120.0)
    for i = 0, 7 do
      local ox, oy = (math.random() - 0.5) * 30.0, (math.random() - 0.5) * 30.0
      if i == 7 then ox, oy = 0.0, 0.0 end  -- the big one comes last
      local r = i == 7 and 3.5 or 1.0
      job(function(t)
        local s = (t - i * 300) / 900
        if s < 0 then return end
        if s < 1 then
          sphere(tx + ox, ty + oy, tz + (1 - s) * 70.0, r, c, 170)
          M.shot(n, t, tx + ox, ty + oy, tz + (1 - s) * 70.0, 0.0, 0.0, -1.0, r * 2, c)
          light(tx + ox, ty + oy, tz + (1 - s) * 70.0, c, 20.0)
          return
        end
        boom(tx + ox, ty + oy, tz, i == 7 and 5 or 4, 1.0)
        shove(tx + ox, ty + oy, tz, r * 6.0, 30.0, 12.0, 150)
        return true
      end)
    end
  end},
  grapple = {500, function(c, _, n)
    local tx, ty, tz = aim(110.0)
    wheel_in(tx, ty, tz)
    job(function(t)
      local x, y, z = position()
      local mx, my, mz = M.muzzle(n)
      line(mx, my, mz, tx, ty, tz, c, 0.025)
      M.shot(n, t, tx, ty, tz, (tx - mx) / 100, (ty - my) / 100, (tz - mz) / 100, 0.6, c)
      return t > 2500 or (tx - x) ^ 2 + (ty - y) ^ 2 + (tz - z) ^ 2 < 16.0
    end)
  end},
  rage = {1000, function()
    hero.rage_until = game.time() + 15000
    local x, y, z = position()
    shove(x, y, z, 8.0, 20.0, 8.0)
    N.SHAKE_GAMEPLAY_CAM("SMALL_EXPLOSION_SHAKE", 0.3)
  end},
  shield = {1000, function(c, _, n)
    hero.shield_until = game.time() + 10000
    job(function(t)
      local x, y, z = position()
      local fx, fy = camera()
      sphere(x, y, z, 1.5, c, 35)
      M.shot(n, t, x + fx * 1.2, y + fy * 1.2, z + 0.3, fx, fy, 0.0, 1.5, c)
      return t > 10000
    end)
  end},
  gun = {300, function(_, name) N.GIVE_WEAPON_TO_PED(me(), joaat("WEAPON_" .. name), 9999, false, true) end},
  tornado = {3000, function(c, _, n)
    local tx, ty, tz = aim(50.0)
    local last = -100
    job(function(t)
      for i = 0, 15 do
        local a, h = t / 90 + i * 0.9, i * 0.9
        sphere(tx + math.cos(a) * (0.8 + h * 0.3), ty + math.sin(a) * (0.8 + h * 0.3), tz + h, 0.3, c, 110)
        if i % 3 == 0 then M.shot(n, t + i * 70, tx + math.cos(a + 2) * (1.0 + h * 0.3), ty + math.sin(a + 2) * (1.0 + h * 0.3), tz + h, -math.sin(a), math.cos(a), 0.2, 1.0, c) end
      end
      if t - last >= 100 then
        last = t
        near(tx, ty, tz + 4.0, 15.0, function(e, is_ped, ex, ey, ez)
          local dx, dy = tx - ex, ty - ey
          local d = math.max(1.0, math.sqrt(dx * dx + dy * dy))
          if is_ped then N.SET_PED_TO_RAGDOLL(e, 1500, 2500, 0, false, false, false) end
          N.SET_ENTITY_VELOCITY(e, dx / d * 5.0 - dy / d * 13.0, dy / d * 5.0 + dx / d * 13.0, ez < tz + 10.0 and 7.0 or 0.0)
        end)
      end
      return t > 4000
    end)
  end},
  car = {2000, function(_, name) spawn(name) end},
  drain = {900, function(c, _, n)
    local x, y, z = position()
    local mx, my, mz = M.muzzle(n)
    near(x, y, z, 12.0, function(e, is_ped, ex, ey, ez)
      if not is_ped then return end
      push(e, true, 0.0, 0.0, 1.0, 120)
      job(function(t) line(mx, my, mz, ex, ey, ez, c, 0.06) return t > 500 end)
    end)
    local p = me()
    N.SET_ENTITY_HEALTH(p, N.GET_ENTITY_MAX_HEALTH(p))
  end},
  crush = {1200, function(c, _, n)
    local tx, ty, tz = aim(60.0)
    near(tx, ty, tz, 12.0, function(e, is_ped) push(e, is_ped, 0.0, 0.0, 14.0) end)
    local down = false
    job(function(t)
      sphere(tx, ty, tz, 12.0 - t / 100, c, 35)
      M.ring(n, t, tx, ty, tz, math.max(1.0, 11.0 - t / 80), 1.8, c, 6)
      if t < 700 then return end
      if not down then
        down = true
        near(tx, ty, tz, 18.0, function(e, is_ped) push(e, is_ped, 0.0, 0.0, -60.0, 200) end)
        boom(tx, ty, tz, 0, 1.0)
      end
      return t > 1000
    end)
  end},
}
H.kinds = kinds

function H.off()
  if not hero then return end
  stop_flying()
  M.stop()
  M.land()
  M.drop()
  for _, l in pairs(later) do l.f() end
  unfreeze(true)
  jobs, later, ready = {}, {}, {}
  local p = me()
  N.SET_ENTITY_PROOFS(p, false, false, false, false, false, false, false, false)
  N.SET_PED_CAN_RAGDOLL(p, true)
  N.SET_RUN_SPRINT_MULTIPLIER_FOR_PLAYER(player(), 1.0)
  if guard then N.SET_ENTITY_INVINCIBLE(p, false) end
  hero, guard, landed_at = nil, false, nil
end
function H.set(name)
  name = key_of(name or "")
  if name == "OFF" then H.off() notify("Hero off") return end
  if not list[name] then notify("I do not know that hero") return end
  H.off()
  hero = list[name]
  hero.rage_until, hero.shield_until = 0, 0
  M.pick(name)
  local labels = {}
  for _, p in ipairs(hero.powers) do labels[#labels + 1] = p.label end
  notify("You are " .. hero.name .. ": " .. table.concat(labels, ", "))
end
function H.use(name, number)
  if hero ~= list[key_of(name or "")] then H.set(name) end
  local power, t = hero and hero.powers[tonumber(number) or 0], game.time()
  if not power or t < (ready[power] or 0) or Nb.IS_ENTITY_DEAD(me()) then return end
  if Nb.IS_PED_IN_ANY_VEHICLE(me(), false) then notify("Get out of the vehicle first") return end
  number = tonumber(number)
  local cool, go = kinds[power.kind][1], kinds[power.kind][2]
  ready[power] = t + cool
  if power.kind == "fly" and flying then go() return end  -- landing has no pose
  local _, _, _, _, _, yaw = camera()
  local hit = M.start(number, power.kind, yaw, flying)
  if power.kind == "blast" then hit = 0 end  -- it charges by itself
  ready[power] = t + cool + hit
  job(function(s)  -- the power goes off when the move gets there
    if s < hit then return end
    go(power.color, power.arg, number)
    return true
  end)
end

local function control(c) return Nb.IS_CONTROL_PRESSED(0, c) or Nb.IS_DISABLED_CONTROL_PRESSED(0, c) end
local function axis(c) return Nf.GET_DISABLED_CONTROL_NORMAL(0, c) end
local function fly(p)
  local fx, fy, fz, rx, ry, yaw = camera()
  local forward, side = -axis(31), axis(30)
  local speed = control(21) and 75.0 or 30.0
  local vz = fz * forward * speed
  if control(22) or game.time() < rise_until then vz = vz + 15.0 end
  if control(36) then vz = vz - 15.0 end
  N.SET_ENTITY_VELOCITY(p, (fx * forward + rx * side) * speed, (fy * forward + ry * side) * speed, vz)
  N.SET_ENTITY_HEADING(p, yaw)
  if vz < 0 and Nf.GET_ENTITY_HEIGHT_ABOVE_GROUND(p) < 1.5 then stop_flying() end
end
local punched = 0
local function passive(p, t)
  local has, rage, shield = hero.has, t < hero.rage_until, t < hero.shield_until
  -- bullets, fire, explosions (always: the hero's own), collisions (falls), melee
  local safe = has.tough or rage or shield
  N.SET_ENTITY_PROOFS(p, safe or false, true, true, true, safe or false, false, false, false)
  N.SET_PED_CAN_RAGDOLL(p, false)
  if rage then
    local x, y, z = position()
    sphere(x, y, z, 1.2, hero.color, 60)
    light(x, y, z, hero.color, 8.0)
  end
  if (has.regen or rage) and t >= regen_at then
    regen_at = t + 500
    N.SET_ENTITY_HEALTH(p, math.min(N.GET_ENTITY_HEALTH(p) + 10, N.GET_ENTITY_MAX_HEALTH(p)))
  end
  -- A fall kills on impact, before a script could heal: invincible in the air and shortly after.
  if Nb.IS_ENTITY_IN_AIR(p) or Nb.IS_PED_FALLING(p) or flying then
    guard, landed_at = true, nil
    N.SET_ENTITY_INVINCIBLE(p, true)
  elseif guard then
    landed_at = landed_at or t
    if t - landed_at > 500 then guard = false N.SET_ENTITY_INVINCIBLE(p, false) end
  end
  if flying then return end
  if has.jump or rage then N.SET_SUPER_JUMP_THIS_FRAME(player()) end
  if has.speed or rage then
    N.SET_RUN_SPRINT_MULTIPLIER_FOR_PLAYER(player(), 1.49)
    if control(21) and not Nb.IS_ENTITY_IN_AIR(p) then
      local vx, vy, vz = Nv.GET_ENTITY_VELOCITY(p)
      local s = math.sqrt(vx * vx + vy * vy)
      if s > 4.0 and s < 28.0 then N.SET_ENTITY_VELOCITY(p, vx * (s + 2.0) / s, vy * (s + 2.0) / s, vz) end
    end
  end
  if (has.strong or rage) and t >= punched and Nb.IS_PED_IN_MELEE_COMBAT(p) then  -- who was just hit flies off
    punched = t + 60
    local x, y, z = position()
    near(x, y, z, 4.0, function(e, is_ped, ex, ey)
      if not is_ped or not Nb.HAS_ENTITY_BEEN_DAMAGED_BY_ENTITY(e, p, true) then return end
      local d = math.max(0.1, math.sqrt((ex - x) ^ 2 + (ey - y) ^ 2))
      push(e, true, (ex - x) / d * 55.0, (ey - y) / d * 55.0, 20.0, 100)
      N.CLEAR_ENTITY_LAST_DAMAGE_ENTITY(e)
    end)
  end
end

function H.update()
  if not hero then return end
  local p, t = me(), game.time()
  if Nb.IS_ENTITY_DEAD(p) then stop_flying() M.stop() jobs = {} return end
  if flying and Nb.IS_PED_IN_ANY_VEHICLE(p, false) then stop_flying() end
  passive(p, t)
  if flying then fly(p) end
  M.update(flying)
  local now = jobs
  jobs = {}  -- a job may start others
  for _, j in ipairs(now) do if not j.f(t - j.t0) then jobs[#jobs + 1] = j end end
  for name, l in pairs(later) do if t >= l.at then later[name] = nil l.f() end end
  unfreeze(false)
end
return H
