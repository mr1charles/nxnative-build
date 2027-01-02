-- Gait: how a hero runs, jumps and flies. gait_list.lua (made by mkmoves.py from research/out/gait_*.jsonl) says it per hero.
local G = {}
local list = require("gait_list")
local M = require("moves")
local function me() return N.PLAYER_PED_ID() end
local function F(v) return v + 0.0 end
local RUN = {"move_m@generic", "sprint"}   -- in every version of the game: what Michael, Franklin and Trevor run with
local NORMAL = {mps = 7, rate = 1, arms = "pump", trail = "none", body = "none", steps = "none", color = {255, 255, 255}, color2 = {255, 255, 255}}
local WHITE = {255, 255, 255}

local now, running, speed, yaw, last_t = nil, false, 0.0, 0.0, 0
local past, puffs, jump = {}, {}, nil
-- How a hero hangs in the air: arms ahead, flat with the arms along the body, hovering, upright.
local AIR = {ahead = {"swimming@swim", "dive_sprint"}, flat = {"swimming@swim", "dive_glide"}, hover = {"swimming@base", "dive_idle"},
  up = {"amb@world_human_stand_impatient@male@no_sign@base", "base"}}
local pose, posed_at = nil, 0

function G.pick(key)
  now, past, puffs, jump = list[key], {}, {}, nil
  N.REQUEST_ANIM_DICT(RUN[1])
  if now and now.fly then for _, c in pairs(AIR) do N.REQUEST_ANIM_DICT(c[1]) end end
end
function G.fly() return now and now.fly end
local function stop_run()
  if not running then return end
  running = false
  N.SET_ENTITY_ROTATION(me(), 0.0, 0.0, F(yaw), 2, true)
  N.STOP_ANIM_TASK(me(), RUN[1], RUN[2], -4.0)
end
function G.drop() stop_run() now, past, puffs, jump, speed = nil, {}, {}, nil, 0.0 end
function G.running() return running end
function G.list() return list end

local function control(c) return Nb.IS_CONTROL_PRESSED(0, c) or Nb.IS_DISABLED_CONTROL_PRESSED(0, c) end

-- The ground (or the water, for whoever is fast enough to run on it) under a point.
local function ground(x, y, z, water)
  local at = native.ref(0.0)
  local g = Nb.GET_GROUND_Z_FOR_3D_COORD(F(x), F(y), F(z), at) and at:float() or nil
  if water and Nb.GET_WATER_HEIGHT(F(x), F(y), F(z), at) then
    local w = at:float()
    if not g or w > g then return w end
  end
  return g
end

local function run(p, r, dt)
  local x, y, z = Nv.GET_ENTITY_COORDS(p, true)
  local side, ahead = Nf.GET_DISABLED_CONTROL_NORMAL(0, 30), -Nf.GET_DISABLED_CONTROL_NORMAL(0, 31)
  local push = math.sqrt(side * side + ahead * ahead)
  local wants = push > 0.3 and control(21)
  if not wants and speed < 9 then stop_run() speed = 0.0 return end
  if not running then
    if not wants or Nb.IS_ENTITY_IN_AIR(p) or Nb.IS_PED_JUMPING(p) or not Nb.HAS_ANIM_DICT_LOADED(RUN[1]) then return end
    local vx, vy = Nv.GET_ENTITY_VELOCITY(p)
    speed, yaw, running = math.max(5.0, math.sqrt(vx * vx + vy * vy)), Nf.GET_ENTITY_HEADING(p), true
    N.TASK_PLAY_ANIM(p, RUN[1], RUN[2], 8.0, -4.0, -1, 1, 0.0, false, false, false)
  end
  if push > 0.3 then  -- turn to where the stick points, wider at high speed
    local _, _, cam = Nv.GET_GAMEPLAY_CAM_ROT(2)
    local goal = cam - math.deg(math.atan(side, ahead))
    local off = (goal - yaw + 180) % 360 - 180
    local most = (speed > 30 and 200 or 420) * dt
    yaw = (yaw + math.max(-most, math.min(most, off))) % 360
  end
  if wants then speed = math.min(r.mps, speed + (r.mps * 0.9 + 6) * dt) else speed = speed - math.max(25, r.mps * 1.8) * dt end
  local a = math.rad(yaw)
  local fx, fy = -math.sin(a), math.cos(a)
  local fast = r.mps >= 45
  local look = math.max(0.6, speed * 0.05)
  local here, there = ground(x, y, z + 1.0, fast), ground(x + fx * look, y + fy * look, z + 2.5, fast)
  local vz = select(3, Nv.GET_ENTITY_VELOCITY(p))
  if not here or z - here > 4.0 then  -- a cliff: fall like anybody else
    stop_run()
    return
  end
  if there and math.abs(there - here) < look * 1.6 then vz = (there + 1.0 - z) / look * speed else vz = (here + 1.0 - z) * 8 end
  N.SET_ENTITY_ROTATION(p, F(-math.min(24, speed * 0.4)), 0.0, F(yaw), 2, true)  -- the faster, the further he leans
  N.SET_ENTITY_VELOCITY(p, F(fx * speed), F(fy * speed), F(math.max(-40, math.min(40, vz))))
  N.SET_ENTITY_ANIM_SPEED(p, RUN[1], RUN[2], F(math.min(r.rate, 0.9 + speed / 20)))
  if r.arms == "back" then M.hands({-0.3, -0.5, 0.4}, {0.3, -0.5, 0.4})
  elseif r.arms == "one" then M.hands(nil, {-0.12, 0.22, 0.0})
  elseif r.arms == "down" then M.hands({-0.3, 0.02, -0.12}, {0.3, 0.02, -0.12}) end
end

local function leap(p, j, t)
  if not j or (j.up <= 1.5 and j.style == "normal") then return end
  if not jump then
    if Nb.IS_PED_JUMPING(p) and Nb.IS_ENTITY_IN_AIR(p) then  -- the game's own take-off, then the hero's height
      local vx, vy = Nv.GET_ENTITY_VELOCITY(p)
      local up = math.sqrt(19.6 * j.up)
      local a = math.rad(Nf.GET_ENTITY_HEADING(p))
      local on = j.style == "leap" and math.min(28, up * 0.9) or 0
      N.SET_ENTITY_VELOCITY(p, F(vx - math.sin(a) * on), F(vy + math.cos(a) * on), F(up))
      local x, y, z = Nv.GET_ENTITY_COORDS(p, true)
      jump = {t = t, x = x, y = y, z = z - 0.95, yaw = Nf.GET_ENTITY_HEADING(p), air = up / 9.8 * 2000}
    end
  elseif t - jump.t > 250 and not Nb.IS_ENTITY_IN_AIR(p) then
    if j.style == "flip" then N.SET_ENTITY_ROTATION(p, 0.0, 0.0, F(jump.yaw), 2, true) end
    jump = nil
  elseif j.style == "flip" then  -- one turn head over heels, done well before the feet are needed
    local s = math.min(1, (t - jump.t) / (jump.air * 0.75))
    N.SET_ENTITY_ROTATION(p, F(-360 * s * s * (3 - 2 * s)), 0.0, F(jump.yaw), 2, true)
  elseif j.style == "float" then
    local vx, vy, vz = Nv.GET_ENTITY_VELOCITY(p)
    if vz < -3.5 then N.SET_ENTITY_VELOCITY(p, F(vx), F(vy), -3.5) end
  elseif j.style == "burst" and t - jump.t < 350 then
    M.draw("ring", jump.x, jump.y, jump.z + 0.1, 0.0, 1.0, 0.0, 1.0 + (t - jump.t) / 70, now.run.color, WHITE, t, true)
  end
end

-- What stays behind a fast body: the places it was in the last moments, newest first.
local function bolt(n, side, up, wild, w, c, seed, t)
  local last
  local function jag(i) local k = math.sin(i * 12.9898 + seed * 78.2 + t // 60) * 43758.5 return (k - math.floor(k) - 0.5) * wild end
  for i = 1, n do
    local q = past[i]
    local s = (i - 1) / n
    local k = jag(i) * math.min(1, i / 3)
    local a = {q[1] + q[4] * (side + k), q[2] + q[5] * (side + k), q[3] + up + jag(i + 50) * 0.8}
    if last then  -- a kink between two places makes it a bolt and not a line
      local h = 0.35 + 0.3 * (jag(i + 9) / wild + 0.5)
      local u, v = jag(i + 20), jag(i + 70) * 0.9
      local m = {last[1] + (a[1] - last[1]) * h + q[4] * u, last[2] + (a[2] - last[2]) * h + q[5] * u, last[3] + (a[3] - last[3]) * h + v}
      M.ribbon(last, m, w * (1 - s), w * (1 - s), c, 235 * (1 - s) + 15)
      M.ribbon(m, a, w * (1 - s), w * (1 - s * 1.05), c, 235 * (1 - s) + 15)
    end
    last = a
  end
end
local function trail(p, r, t, quick, lying)
  local x, y, z = Nv.GET_ENTITY_COORDS(p, true)
  local a = math.rad(Nf.GET_ENTITY_HEADING(p))
  if quick then
    local q = past[1]
    if not q or (x - q[1]) ^ 2 + (y - q[2]) ^ 2 + (z - q[3]) ^ 2 > 0.8 then table.insert(past, 1, {x, y, z, math.cos(a), math.sin(a), t}) end
  end
  while #past > 0 and (t - past[#past][6] > 420 or #past > 14) do past[#past] = nil end
  local n, kind, c, c2 = #past, r.trail, r.color, r.color2 or WHITE
  if n >= 3 and kind ~= "none" then
    if r.blur then  -- the suit, smeared out behind him
      for i = -1, 1 do
        local last
        for k = 1, math.min(n, 7) do
          local q = past[k]
          local b = {q[1], q[2], q[3] + i * 0.42}
          if last then M.ribbon(last, b, 0.24, 0.24, r.blur, 105 * (1 - k / 8)) end
          last = b
        end
      end
    end
    if kind == "lightning" then
      n = math.min(n, 9)
      bolt(n, 0.0, 0.1, 0.5, 0.07, c, 1, t)          -- the glow, then thin bright bolts in it
      bolt(n, 0.0, 0.1, 0.5, 0.025, c2, 1, t)
      bolt(n, -0.25, -0.5, 0.7, 0.03, c, 2, t)
      bolt(n, 0.25, 0.5, 0.7, 0.03, c, 3, t)
      bolt(math.min(n, 6), 0.1, -0.8, 0.9, 0.02, c2, 4, t)
      M.light(x, y, z, c, 9.0)
    elseif kind == "streak" or kind == "blur" or kind == "wind" then
      local w, most = kind == "wind" and 0.03 or kind == "blur" and 0.2 or 0.09, kind == "blur" and 60 or kind == "wind" and 90 or 170
      for i = -2, 2 do
        local last
        for k = 1, n do
          local q = past[k]
          local b = {q[1] + q[4] * i * 0.11, q[2] + q[5] * i * 0.11, q[3] + (lying and 0 or i * 0.38)}
          if last then M.ribbon(last, b, w * (1 - k / n * 0.6), w * (1 - k / n * 0.6), i % 2 == 0 and c or c2, most * (1 - k / (n + 1))) end
          last = b
        end
      end
    else  -- flame, dust, ice, petals, shadow, sparkle: puffs that stay and fade
      local grow, alpha = ({dust = 0.5, shadow = 0.45, flame = 0.35})[kind] or 0.1, ({dust = 50, shadow = 130})[kind] or 170
      for k = 2, n do
        local q, s = past[k], k / n
        local low = kind == "dust" and -0.8 or math.sin(k * 2.4) * (lying and 0.15 or 0.6)
        M.sphere(q[1] + q[4] * math.sin(k * 5.1) * 0.3, q[2] + q[5] * math.sin(k * 5.1) * 0.3, q[3] + low, grow * (0.4 + s * 0.8), k % 2 == 0 and c or c2, alpha * (1 - s))
      end
    end
  end
  if not quick then return end
  if r.body == "sparks" then M.draw("sparks", x, y, z + 0.1, 0.0, 1.0, 0.0, 0.9, c, c2, t)
  elseif r.body == "aura" then M.sphere(x, y, z, 1.0, c, 45)
  elseif r.body == "flame" then M.draw("flames", x, y, z, 0.0, 1.0, 0.0, 1.3, c, c2, t)
  elseif r.body == "smoke" then for i = 1, 4 do M.sphere(x + math.sin(t / 200 + i * 2) * 0.35, y + math.cos(t / 170 + i * 3) * 0.35, z + i * 0.35 - 0.9, 0.4, c, 50) end end
  if r.steps and r.steps ~= "none" and not lying then
    if t - (puffs.at or 0) > 110 then
      puffs.at = t
      table.insert(puffs, 1, {x, y, z - 0.95, t})
      puffs[7] = nil
    end
  end
end
local STEP = {dust = {170, 160, 140}, fire = {255, 120, 20}, ice = {190, 235, 255}, water = {150, 200, 255}, cracks = {40, 36, 32}}
local function steps(r, t)
  for i = #puffs, 1, -1 do
    local q = puffs[i]
    local s = (t - q[4]) / 600
    if s >= 1 then table.remove(puffs, i) else M.sphere(q[1], q[2], q[3] + s * 0.3, 0.15 + s * 0.45, STEP[r.steps] or STEP.dust, 110 * (1 - s)) end
  end
end

-- The body in flight. A power plays on top of it with the arms only.
local function air(p, f, t, busy, vx, vy, vz)
  local quick = vx * vx + vy * vy > 36
  local ahead = f.lying and math.max(f.left and f.left[3] or 0, f.right and f.right[3] or 0) > 0.7
  local want = not f.lying and AIR.up or not quick and AIR.hover or ahead and AIR.ahead or AIR.flat
  if not busy and (want ~= pose or t - posed_at > 500) then
    posed_at = t
    if not Nb.HAS_ANIM_DICT_LOADED(want[1]) then N.REQUEST_ANIM_DICT(want[1])
    elseif want ~= pose or not Nb.IS_ENTITY_PLAYING_ANIM(p, want[1], want[2], 3) then
      pose = want
      N.TASK_PLAY_ANIM(p, want[1], want[2], 4.0, -4.0, -1, 1, 0.0, false, false, false)
    end
  end
  if want == AIR.up then  -- leans into the flight
    N.SET_ENTITY_ROTATION(p, F(-math.min(30, math.sqrt(vx * vx + vy * vy) * 0.6)), 0.0, Nf.GET_ENTITY_HEADING(p), 2, true)
  end
  return want ~= AIR.hover
end
-- Every frame. `busy`: a power plays its own pose. Returns true while it moves the body itself.
function G.update(flying, busy)
  local p, t = me(), game.time()
  local dt = math.max(0.0, math.min(0.1, (t - last_t) / 1000))
  last_t = t
  if not now then return false end
  local r = now.run or NORMAL
  if flying then
    stop_run()
    local f = now.fly
    local vx, vy, vz = Nv.GET_ENTITY_VELOCITY(p)
    local reaches = air(p, f or {lying = true}, t, busy, vx, vy, vz)
    if f then
      if not busy and reaches then M.hands(f.left, f.right, f.lying) end
      trail(p, {trail = f.trail, color = f.color, color2 = WHITE, body = "none"}, t, vx * vx + vy * vy + vz * vz > 100, true)
    end
    return false
  end
  if pose then
    if pose == AIR.up then N.SET_ENTITY_ROTATION(p, 0.0, 0.0, Nf.GET_ENTITY_HEADING(p), 2, true) end
    pose = nil
  end
  if busy then stop_run() speed = 0.0
  elseif r.mps > 7.5 then run(p, r, dt) end
  if not busy then leap(p, now.jump, t) end
  trail(p, r, t, running and speed > 8, false)
  steps(r, t)
  return running
end
return G
