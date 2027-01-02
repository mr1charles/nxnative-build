-- Moves: how a power looks. move_list.lua (made by mkmoves.py from research/out) says per hero and power: the body clip,
-- the path of both hands, the effects, and the shape of what flies. heroes.lua does the damage.
-- hero -> 4 moves; hands are {right, forward, up} in metres from the hips.
local M = {}
local list = require("move_list")
local unpack = table.unpack

local function me() return N.PLAYER_PED_ID() end
local function F(v) return v + 0.0 end
local function I(v) return math.max(0, math.min(255, math.floor(v))) end
local WHITE = {255, 255, 255}

-- ---- drawing: everything is spheres, flat ribbons and lights, made new every frame ----
local blobs = 0  -- soft balls left this frame
local function ball(x, y, z, r, c, alpha)
  N.DRAW_MARKER(28, F(x), F(y), F(z), 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, F(r), F(r), F(r), I(c[1]), I(c[2]), I(c[3]), I(alpha), false, false, 2, false, nil, nil, false)
end
-- One ball of the game is a flat disc of one colour: three in one another fade out to the edge.
local function sphere(x, y, z, r, c, alpha)
  if r < 0.14 or blobs <= 0 then return ball(x, y, z, r, c, r < 0.14 and alpha or alpha * 0.5) end
  if r > 0.7 then return ball(x, y, z, r, c, alpha * 0.2) end  -- layers that big look like a target
  blobs = blobs - 1
  ball(x, y, z, r, c, alpha * 0.16)
  ball(x, y, z, r * 0.68, c, alpha * 0.28)
  ball(x, y, z, r * 0.38, c, alpha * 0.55)
end
local function light(x, y, z, c, range) N.DRAW_LIGHT_WITH_RANGE(F(x), F(y), F(z), I(c[1]), I(c[2]), I(c[3]), F(range), 6.0) end
local room = 0  -- triangles left this frame: a phone stays cool
local eye = {0.0, 0.0, 0.0}  -- the camera, once a frame
local CAM = native.exists("GET_FINAL_RENDERED_CAM_COORD") and "GET_FINAL_RENDERED_CAM_COORD" or "GET_GAMEPLAY_CAM_COORD"
local function near_eye(p) return (p[1] - eye[1]) ^ 2 + (p[2] - eye[2]) ^ 2 + (p[3] - eye[3]) ^ 2 < 1.4 end  -- would fill the screen
-- This game's DRAW_POLY draws the third corner at the height of the second, and only the side where the corners run
-- counter-clockwise. So: cut each triangle level with its middle corner, and turn both halves to the camera.
local function poly(a, b, c, k, alpha)
  N.DRAW_POLY(F(a[1]), F(a[2]), F(a[3]), F(b[1]), F(b[2]), F(b[3]), F(c[1]), F(c[2]), F(b[3]), I(k[1]), I(k[2]), I(k[3]), I(alpha))
end
local function tri(a, b, c, k, alpha)
  if room <= 0 or near_eye(a) or near_eye(b) or near_eye(c) then return end
  room = room - 1
  if a[3] < b[3] then a, b = b, a end
  if b[3] < c[3] then b, c = c, b end
  if a[3] < b[3] then a, b = b, a end  -- a is the highest, c the lowest
  local ux, uy, uz, vx, vy, vz = b[1] - a[1], b[2] - a[2], b[3] - a[3], c[1] - a[1], c[2] - a[2], c[3] - a[3]
  local s = vz < -1e-4 and uz / vz or 1.0
  local m = {a[1] + vx * s, a[2] + vy * s, b[3]}
  local left = (uy * vz - uz * vy) * (eye[1] - a[1]) + (uz * vx - ux * vz) * (eye[2] - a[2]) + (ux * vy - uy * vx) * (eye[3] - a[3]) > 0
  if not left then b, m = m, b end
  if s > 0.002 then poly(a, b, m, k, alpha) end
  if s < 0.998 then poly(c, m, b, k, alpha) end
end
local function unit(x, y, z)
  local d = math.sqrt(x * x + y * y + z * z)
  if d < 1e-6 then return 0.0, 0.0, 1.0 end
  return x / d, y / d, z / d
end
local function cross(ax, ay, az, bx, by, bz) return ay * bz - az * by, az * bx - ax * bz, ax * by - ay * bx end
-- A strip from a to b that always faces the camera; w0 and w1 are its widths at the ends.
local function ribbon(a, b, w0, w1, c, alpha)
  local sx, sy, sz = unit(cross(b[1] - a[1], b[2] - a[2], b[3] - a[3], eye[1] - a[1], eye[2] - a[2], eye[3] - a[3]))
  local p = {a[1] + sx * w0, a[2] + sy * w0, a[3] + sz * w0}
  local q = {a[1] - sx * w0, a[2] - sy * w0, a[3] - sz * w0}
  local r = {b[1] + sx * w1, b[2] + sy * w1, b[3] + sz * w1}
  tri(p, q, r, c, alpha)
  if w1 > 0.001 then tri(q, {b[1] - sx * w1, b[2] - sy * w1, b[3] - sz * w1}, r, c, alpha) end
end
M.sphere, M.light, M.ribbon = sphere, light, ribbon

-- A place and a direction: P(r, f, u) is a point `r` to its right, `f` ahead, `u` above, in units of `size`.
local function frame(x, y, z, dx, dy, dz, size)
  local fx, fy, fz = unit(dx, dy, dz)
  local rx, ry, rz
  if math.abs(fz) > 0.98 then rx, ry, rz = 1.0, 0.0, 0.0 else rx, ry, rz = unit(cross(fx, fy, fz, 0.0, 0.0, 1.0)) end
  local ux, uy, uz = cross(rx, ry, rz, fx, fy, fz)
  return function(r, f, u)
    r, f, u = r * size, f * size, u * size
    return {x + rx * r + fx * f + ux * u, y + ry * r + fy * f + uy * u, z + rz * r + fz * f + uz * u}
  end
end
local function dot(p, r, c, alpha) sphere(p[1], p[2], p[3], r, c, alpha) end
local function loop(P, n, r, w, c, alpha, turn, flat)  -- a circle: flat on the ground, or facing ahead
  local o, e = P(0, 0, 0), P(1, 0, 0)
  w = w / math.max(1e-3, math.sqrt((e[1] - o[1]) ^ 2 + (e[2] - o[2]) ^ 2 + (e[3] - o[3]) ^ 2))
  local p, q
  for i = 0, n do
    local a = i * math.pi * 2 / n + (turn or 0)
    local x, y = math.cos(a), math.sin(a)
    local p1 = flat and P(x * (r + w), y * (r + w), 0) or P(x * (r + w), 0, y * (r + w))
    local q1 = flat and P(x * (r - w), y * (r - w), 0) or P(x * (r - w), 0, y * (r - w))
    if p then tri(p, q, p1, c, alpha) tri(q, q1, p1, c, alpha) end
    p, q = p1, q1
  end
end
local function star(P, n, r, w, c, alpha, turn)  -- a polygon with its corners joined two steps apart
  for i = 0, n - 1 do
    local a, b = i * math.pi * 2 / n + turn, (i + (n > 4 and 2 or 1)) * math.pi * 2 / n + turn
    ribbon(P(math.cos(a) * r, 0, math.sin(a) * r), P(math.cos(b) * r, 0, math.sin(b) * r), w, w, c, alpha)
  end
end
local function zigzag(a, b, n, wild, w, c)
  local last = a
  for i = 1, n do
    local s = i / n
    local k = i == n and 0 or wild
    local p = {}
    for j = 1, 3 do p[j] = a[j] + (b[j] - a[j]) * s + (math.random() - 0.5) * k end
    ribbon(last, p, w, w, i % 2 == 0 and WHITE or c, 220)
    last = p
  end
end
local function yellow(c, s)
  if c[1] < 150 then return c end  -- black, blue and green fire stay what they are
  return {c[1] + (255 - c[1]) * s, c[2] + (230 - c[2]) * s * 0.8, c[3] * (1 - s * 0.5)}
end

-- shape(P, size, color, second color, t in ms, flat): one drawing, about `size` metres across
local shapes = {}
function shapes.orb(P, s, c, c2, t)
  dot(P(0, 0, 0), s * (0.5 + 0.04 * math.sin(t / 30)), c, 120)
  dot(P(0, 0, 0), s * 0.28, c2, 230)
end
function shapes.ring(P, s, c, c2, t, flat) loop(P, 20, 0.5, s * 0.02, c, 190, t / 300, flat) loop(P, 16, 0.42, s * 0.012, c2, 200, 0, flat) end
function shapes.spiral(P, s, c, c2, t)
  for k = 0, 1 do  -- two threads around each other
    local last
    for i = 0, 9 do
      local a = t / 90 + i * 0.75 + k * math.pi
      local p = P(math.cos(a) * 0.36, i / 9 - 0.5, math.sin(a) * 0.36)
      if last then ribbon(last, p, s * 0.035, s * 0.035, k == 0 and c or c2, 120 + i * 12) end
      last = p
    end
  end
end
function shapes.sparks(P, s, c)
  for _ = 1, 4 do
    local a, b = math.random() * 6.28, math.random() * 6.28
    zigzag(P(0, 0, 0), P(math.cos(a) * 0.7, math.sin(b) * 0.7, math.sin(a) * 0.7), 3, s * 0.35, s * 0.018, c)
  end
end
function shapes.flames(P, s, c, _, t)
  local n = s > 1.3 and 14 or 9
  local wide = math.min(s * 0.09, 0.16)
  local tall = math.min(0.42, 0.9 / s)
  for i = 0, n - 1 do  -- tongues: broad and bright below, a point above
    local h = (t / 420 + i / n) % 1
    local a, r = i * 2.4, 0.36 * math.sqrt((i + 1) / n) * (1 - h * 0.4)
    local x, y, u = math.cos(a) * r, math.sin(a) * r, h * 0.6 - 0.3
    local lean = math.sin(t / 70 + i * 2) * 0.05
    local p, top = P(x + lean, y, u + tall * 0.4 * (1.1 - h)), P(x * 0.8 - lean, y * 0.8, u + tall * (1.1 - h))
    ribbon(P(x, y, u), p, wide * 0.5 * (1.1 - h), wide * (1.1 - h), c, 130 * (1 - h) + 20)  -- swells, then runs out
    ribbon(p, top, wide * (1.1 - h), 0, yellow(c, 0.8 * (1 - h)), 150 * (1 - h) + 20)
  end
  dot(P(0, 0, -0.1), s * 0.4, c, 60)
end
function shapes.smoke(P, s, c, _, t)
  for i = 0, 6 do
    local h = (t / 1200 + i / 7) % 1
    dot(P(math.sin(i * 2.4) * (0.2 + h * 0.4), math.cos(i * 2.4) * (0.2 + h * 0.4), h * 0.8 - 0.3), s * (0.18 + h * 0.25), c, 90 * (1 - h) + 8)
  end
end
local function flock(n, draw)
  return function(P, s, c, c2, t)
    for i = 0, n - 1 do
      local a, h = t / 280 + i * 2.4, ((t / 900 + i / n) % 1) - 0.5
      draw(P, s, math.cos(a) * 0.5, math.sin(a) * 0.5, h, a, i % 3 == 0 and c2 or c)
    end
  end
end
shapes.petals = flock(9, function(P, s, r, f, u, a, c) ribbon(P(r, f, u), P(r + math.cos(a) * 0.12, f, u + math.sin(a) * 0.12), s * 0.05, 0, c, 230) end)
shapes.feathers = flock(8, function(P, s, r, f, u, a, c) ribbon(P(r, f, u), P(r + math.cos(a) * 0.1, f, u + 0.24), s * 0.035, 0, c, 220) end)
shapes.cards = flock(6, function(P, s, r, f, u, _, c) ribbon(P(r, f, u), P(r, f, u + 0.2), s * 0.07, s * 0.07, c, 230) end)
shapes.drops = flock(9, function(P, s, r, f, u, _, c) dot(P(r, f, u), s * 0.06, c, 180) end)
function shapes.disc(P, s, c, c2, t, flat)  -- a mandala
  loop(P, 14, 0.5, s * 0.025, c, 220, t / 400, flat)
  if flat then loop(P, 8, 0.33, s * 0.02, c2, 200, -t / 300, true) return end
  star(P, 4, 0.5, s * 0.016, c, 220, t / 500)
  star(P, 4, 0.5, s * 0.016, c2, 200, -t / 500)
end
function shapes.cross(P, s, c, c2)
  ribbon(P(-0.5, 0, -0.5), P(0.5, 0, 0.5), s * 0.05, s * 0.02, c, 220)
  ribbon(P(0.5, 0, -0.5), P(-0.5, 0, 0.5), s * 0.05, s * 0.02, c2, 220)
end
function shapes.blade(P, s, c, c2)
  ribbon(P(0, 0, 0), P(0, 1, 0), s * 0.05, 0, c, 230)
  ribbon(P(0, 0.02, 0), P(0, 0.9, 0), s * 0.015, 0, c2, 255)
  ribbon(P(-0.1, 0, 0), P(0.1, 0, 0), s * 0.02, s * 0.02, c, 230)
end
function shapes.star(P, s, c, c2, t) star(P, 5, 0.5, s * 0.035, c, 230, t / 200 + math.pi / 2) dot(P(0, 0, 0), s * 0.12, c2, 220) end
function shapes.aura(P, s, c, c2, t)
  for i = 0, 11 do  -- tongues that run up around the body; nothing in front of the hero
    local a, h = i * 2.4, (t / 350 + i / 12) % 1
    local r = 0.34 * (1 - h * 0.5)
    ribbon(P(math.cos(a) * r, math.sin(a) * r, h - 0.6), P(math.cos(a) * r * 0.8, math.sin(a) * r * 0.8, h - 0.25), s * 0.03, 0, i % 3 == 0 and c2 or c, 190 * (1 - h) + 30)
  end
end
function shapes.arc(P, s, c, c2, t)  -- the track of a swing, from left to right
  local head, last = math.min(1, t / 220)
  for i = 0, 10 do
    local k = i / 10 * head
    local a = math.pi * (1.08 - 1.16 * k)
    local p = P(math.cos(a) * 0.6, math.sin(a) * 0.6, 0.25 - 0.5 * k)
    if last then  -- a little too long, so that no gap opens in the bend
      local q = {p[1] + (p[1] - last[1]) * 0.12, p[2] + (p[2] - last[2]) * 0.12, p[3] + (p[3] - last[3]) * 0.12}
      ribbon(last, q, s * 0.05 * (i - 1) / 10, s * 0.05 * i / 10, i > 7 and c2 or c, 40 + 14 * i)
    end
    last = p
  end
end
function shapes.web(P, s, c)
  for i = 0, 7 do local a = i * math.pi / 4 ribbon(P(0, 0, 0), P(math.cos(a) * 0.5, 0, math.sin(a) * 0.5), s * 0.008, s * 0.008, c, 220) end
  loop(P, 8, 0.25, s * 0.008, c, 200) loop(P, 8, 0.45, s * 0.008, c, 200)
end
function shapes.rune(P, s, c, c2, t, flat)
  loop(P, 14, 0.5, s * 0.02, c, 220, 0, flat) loop(P, 14, 0.4, s * 0.01, c2, 200, 0, flat)
  if not flat then star(P, 3, 0.4, s * 0.016, c, 220, t / 700) star(P, 3, 0.4, s * 0.016, c, 220, t / 700 + math.pi) end
end
function shapes.crystals(P, s, c, c2)
  for i = 0, 7 do
    local a, h = i * 2.4, 0.3 + (i % 3) * 0.15
    ribbon(P(math.cos(a) * 0.12, math.sin(a) * 0.12, -0.2), P(math.cos(a) * 0.5, math.sin(a) * 0.5, h), s * 0.07, 0, i % 2 == 0 and c or c2, 190)
  end
end
-- what only flies
function shapes.fist(P, s, c, c2)  -- the pressure of a blow: a ring ahead and the lines of its way
  loop(P, 12, 0.36, s * 0.035, c, 200)
  dot(P(0, 0.1, 0), s * 0.2, c2, 220)
  for i = 0, 5 do
    local a = i * math.pi / 3
    ribbon(P(math.cos(a) * 0.3, 0, math.sin(a) * 0.3), P(math.cos(a) * 0.12, -0.9, math.sin(a) * 0.12), s * 0.035, 0, c, 170)
  end
end
function shapes.hand(P, s, c, c2)
  dot(P(0, 0, 0), s * 0.25, c, 180)
  for i = 0, 3 do ribbon(P(-0.18 + i * 0.12, 0, 0.15), P(-0.24 + i * 0.16, 0.04, 0.6), s * 0.05, s * 0.03, c, 210) end
  ribbon(P(0.2, 0, 0), P(0.42, 0.04, 0.24), s * 0.05, s * 0.03, c2, 210)
end
function shapes.arrow(P, s, c, c2)
  ribbon(P(0, -0.6, 0), P(0, 0.45, 0), s * 0.02, s * 0.02, c2, 240)
  ribbon(P(0, 0.4, 0), P(0, 0.65, 0), s * 0.08, 0, c, 240)
  ribbon(P(0, -0.62, 0), P(0, -0.42, 0), s * 0.07, s * 0.02, c, 220)
end
function shapes.trident(P, s, c, c2)
  ribbon(P(0, -0.8, 0), P(0, 0.7, 0), s * 0.025, 0.01, c, 240)
  ribbon(P(-0.16, 0.25, 0), P(0.16, 0.25, 0), s * 0.025, s * 0.025, c, 240)
  for i = -1, 1, 2 do ribbon(P(i * 0.16, 0.25, 0), P(i * 0.16, 0.6, 0), s * 0.03, 0, c2, 240) end
end
function shapes.hammer(P, s, c, c2, t)
  local a = t / 60  -- it turns as it flies
  local function Q(f, u) return P(0, f * math.cos(a) - u * math.sin(a), f * math.sin(a) + u * math.cos(a)) end
  ribbon(Q(-0.5, 0), Q(0.2, 0), s * 0.03, s * 0.03, c2, 240)
  ribbon(Q(0.3, -0.25), Q(0.3, 0.25), s * 0.13, s * 0.13, c, 240)
end
function shapes.shield(P, s, c, c2, t, flat)
  for i = 1, 3 do loop(P, 14, 0.17 * i, s * 0.05, i % 2 == 0 and c2 or c, 220, t / 100, flat ~= false) end  -- thrown it lies flat, held it stands
  dot(P(0, 0, 0), s * 0.1, c2, 240)
end
function shapes.card(P, s, c, c2, t) local a = t / 50 ribbon(P(-0.3 * math.cos(a), 0, -0.3 * math.sin(a)), P(0.3 * math.cos(a), 0, 0.3 * math.sin(a)), s * 0.2, s * 0.2, c, 230) dot(P(0, 0, 0), s * 0.07, c2, 220) end
function shapes.knife(P, s, c, c2) ribbon(P(0, 0, 0), P(0, 0.55, 0), s * 0.06, 0, c, 240) ribbon(P(0, -0.3, 0), P(0, 0, 0), s * 0.03, s * 0.03, c2, 240) end
function shapes.feather(P, s, c, c2) ribbon(P(0, -0.5, 0), P(0, 0.1, 0), s * 0.02, s * 0.1, c, 230) ribbon(P(0, 0.1, 0), P(0, 0.5, 0), s * 0.1, 0, c2, 230) end
function shapes.crystal(P, s, c, c2) ribbon(P(0, -0.35, 0), P(0, 0, 0), 0, s * 0.14, c, 210) ribbon(P(0, 0, 0), P(0, 0.7, 0), s * 0.14, 0, c2, 220) end
function shapes.dragon(P, s, c, c2, t)
  dot(P(0, 0, 0), s * 0.34, c, 210)
  for i = -1, 1, 2 do
    ribbon(P(i * 0.16, -0.1, 0.2), P(i * 0.34, -0.55, 0.6), s * 0.06, 0, c2, 230)   -- horns
    dot(P(i * 0.14, 0.24, 0.14), s * 0.06, WHITE, 255)
    ribbon(P(0, 0.2, i * 0.1), P(0, 0.75, i * 0.22), s * 0.12, 0, c, 220)           -- jaws
  end
  for i = 1, 8 do dot(P(math.sin(t / 90 - i * 0.7) * 0.3, -i * 0.42, math.cos(t / 90 - i * 0.7) * 0.3), s * (0.3 - i * 0.025), i % 2 == 0 and c or c2, 190 - i * 12) end
end
shapes.thin = function(P, s, c, c2) ribbon(P(0, -0.8, 0), P(0, 0.4, 0), 0, s * 0.06, c, 220) dot(P(0, 0.4, 0), s * 0.1, c2, 240) end
shapes.twin = shapes.thin
shapes.thick, shapes.water, shapes.sand = shapes.orb, shapes.drops, shapes.smoke
shapes.flame, shapes.lightning, shapes.shadow = shapes.flames, shapes.sparks, shapes.smoke
shapes.light = function(P, s, c, c2, t) shapes.orb(P, s * 0.7, c, c2, t) star(P, 4, 0.7, s * 0.02, c2, 200, t / 300) end
shapes.none = function() end
M.shapes = shapes

local function draw(name, x, y, z, dx, dy, dz, size, c, c2, t, flat) shapes[name](frame(x, y, z, dx, dy, dz, size), size, c, c2 or WHITE, t, flat) end
M.draw = draw

-- ---- the move that is playing ----
local play = nil           -- {move, clip, t0, yaw, ...}
local flight = nil         -- the hands while flying: the last pose of the `fly` move, along the flight
local wanted = {}
local now_list = nil

-- Body clip: the first one that this game has and that is loaded.
local function clip_of(m)
  for _, c in ipairs(m.clips) do
    local dict, name = c[1], c[2]
    if not c.gone and Nb.HAS_ANIM_DICT_LOADED(dict) then
      if Nf.GET_ANIM_DURATION(dict, name) > 0.0 then return dict, name end
      c.gone = true
      log("move clip missing: " .. dict .. " " .. name)
    end
  end
end
function M.drop()
  for dict in pairs(wanted) do N.REMOVE_ANIM_DICT(dict) end
  wanted, now_list = {}, nil
end
-- Loads what a hero needs. Nothing waits for it: a power used before it is there plays without the body clip.
function M.pick(key)
  M.drop()
  now_list = list[key]
  if not now_list then return end
  for _, m in ipairs(now_list) do
    for _, c in ipairs(m.clips) do
      if not c.gone then
        if Nb.DOES_ANIM_DICT_EXIST(c[1]) then
          if not wanted[c[1]] then wanted[c[1]] = true N.REQUEST_ANIM_DICT(c[1]) end
        else
          c.gone = true
          log("move clip missing: " .. c[1])
        end
      end
    end
    for _, p in ipairs(m.ptfx) do if not p.gone then N.REQUEST_NAMED_PTFX_ASSET(p[1]) end end
  end
end

local function body()  -- hips, and the directions of the body
  local x, y, z = Nv.GET_ENTITY_COORDS(me(), true)
  local a = math.rad(play and play.now_yaw or Nf.GET_ENTITY_HEADING(me()))
  return x, y, z, math.cos(a), math.sin(a), -math.sin(a), math.cos(a)
end
-- From the hips to the world. Lying in the air, the head is ahead and the chest is down.
local function place(h, lying)
  local x, y, z, rx, ry, fx, fy = body()
  if lying then return x + rx * h[1] + fx * h[3], y + ry * h[1] + fy * h[3], z - h[2] end
  return x + rx * h[1] + fx * h[2], y + ry * h[1] + fy * h[2], z + h[3]
end
local function between(keys, t, side)
  local a = keys[1]
  for i = 2, #keys do
    local b = keys[i]
    if t < b[1] then
      local p, q = a[side], b[side]
      if not p or not q then return p or q or nil end
      local s = (t - a[1]) / (b[1] - a[1])
      s = s * s * (3 - 2 * s)
      return {p[1] + (q[1] - p[1]) * s, p[2] + (q[2] - p[2]) * s, p[3] + (q[3] - p[3]) * s}
    end
    a = b
  end
  return a[side] or nil
end
local LEFT, RIGHT, HEAD = 18905, 57005, 31086  -- bones
local function bone(id) return Nv.GET_PED_BONE_COORDS(me(), id, 0.0, 0.0, 0.0) end
-- The game tells where the hand bones are in the clip, not where SET_IK_TARGET brings them: remember that here.
local held = {}
local SHOULDER = {[3] = 45509, [4] = 40269}
local function reach(part, h, lying)
  held[part] = nil
  if not h then return end
  local x, y, z = place(h, lying)
  -- where he will be when this frame is drawn
  local vx, vy, vz = Nv.GET_ENTITY_VELOCITY(me())
  local dt = Nf.GET_FRAME_TIME()
  N.SET_IK_TARGET(me(), part, 0, -1, F(x + vx * dt), F(y + vy * dt), F(z + vz * dt), 0, 100, 250)
  local sx, sy, sz = bone(SHOULDER[part])
  local dx, dy, dz = x - sx, y - sy, z - sz
  local d = math.max(0.05, math.sqrt(dx * dx + dy * dy + dz * dz))
  local k = (math.min(d, 0.55) + 0.1) / d  -- an arm is 0.55 m long; the palm is 0.1 m past the wrist
  held[part] = {sx + dx * k, sy + dy * k, sz + dz * k}
end
local function hand(part) if held[part] then return table.unpack(held[part]) end return bone(part == 3 and LEFT or RIGHT) end
-- Where an effect starts, and which way it looks.
local function spot(at, size)
  local x, y, z, _, _, fx, fy = body()
  if at == "L" then x, y, z = hand(3)
  elseif at == "R" then x, y, z = hand(4)
  elseif at == "both" then
    local lx, ly, lz = hand(3)
    x, y, z = hand(4)
    x, y, z = (x + lx) / 2, (y + ly) / 2, (z + lz) / 2
  elseif at == "eyes" or at == "mouth" then
    x, y, z = bone(HEAD)
    x, y, z = x + fx * 0.12, y + fy * 0.12, z + (at == "eyes" and 0.07 or -0.02)
  elseif at == "chest" then x, y, z = x + fx * 0.18, y + fy * 0.18, z + 0.35
  elseif at == "feet" then z = z - 0.95
  elseif at == "above" then z = z + 1.0 + (size or 0.5) * 0.6
  elseif at == "front" then x, y, z = x + fx * 0.9, y + fy * 0.9, z + 0.3 end
  return x, y, z, fx, fy
end
M.spot = spot

local HOLD = {beam = 900, blast = 1350, lift = 2000, rush = 1000, dash = 550, drain = 500}  -- the pose lasts as long as the power
local STILL = {fly = true, slam = true, grapple = true, dash = true, car = true}            -- these move the body themselves

function M.stop()
  if not play then return end
  if play.dict then N.STOP_ANIM_TASK(me(), play.dict, play.name, -4.0) end
  play = nil
end
function M.land() flight = nil end
function M.move(number) return now_list and now_list[number] end

-- Starts the move; returns how long until the power goes off (ms).
function M.start(number, kind, yaw, flying)
  M.stop()
  local m = M.move(number)
  if not m then return 0 end
  local p = me()
  local dict, name = clip_of(m)
  play = {m = m, kind = kind, t0 = game.time(), yaw = yaw, now_yaw = yaw, dict = dict, name = name, lying = flying, done = {},
    len = math.max(m.len, m.hit + (HOLD[kind] or 0))}
  N.SET_ENTITY_HEADING(p, F(yaw))
  if kind ~= "gun" then N.SET_CURRENT_PED_WEAPON(p, joaat("WEAPON_UNARMED"), true) end  -- no rifle left in the hands
  if dict then
    -- 1 loop, 2 stay on the last frame, 16 upper body, 32 beside what the legs do
    local flag = (kind == "rush" and 1 or 2) + ((m.upper or flying) and 48 or 0)
    N.TASK_PLAY_ANIM(p, dict, name, 8.0, -4.0, -1, flag, F(m.from), false, false, false)
  end
  if m.hop > 0 and not flying and not STILL[kind] then
    local vx, vy = Nv.GET_ENTITY_VELOCITY(p)
    N.SET_ENTITY_VELOCITY(p, F(vx), F(vy), math.sqrt(19.6 * m.hop))
  end
  if kind == "fly" then flight = m.keys[#m.keys] end
  -- where the shot comes out: where the effects are
  for _, f in ipairs(m.fx) do
    if f.at ~= "feet" and f.at ~= "above" and f.at ~= "body" then play.from = f.at break end
  end
  return m.hit
end
-- The point a shot leaves from.
function M.muzzle(number)
  local m = M.move(number)
  if play and play.m == m and play.from then return spot(play.from) end
  local x, y, z = Nv.GET_ENTITY_COORDS(me(), true)
  return x, y, z + 0.6
end

local function ptfx(p)
  if p.gone or not Nb.HAS_NAMED_PTFX_ASSET_LOADED(p[1]) then return end
  for _, n in ipairs({"USE_PARTICLE_FX_ASSET", "USE_PARTICLE_FX_ASSET_NEXT_CALL", "SET_PTFX_ASSET_NEXT_CALL"}) do
    if native.exists(n) then N[n](p[1]) break end
  end
  local x, y, z = spot(p[3])
  local c = play.m.fx[1].color
  N.SET_PARTICLE_FX_NON_LOOPED_COLOUR(c[1] / 255, c[2] / 255, c[3] / 255)
  N.START_PARTICLE_FX_NON_LOOPED_AT_COORD(p[2], F(x), F(y), F(z), 0.0, 0.0, F(play.now_yaw), F(p[5]), false, false, false)
end

-- For gait.lua: both hands to places on the body, in this frame (nil: that hand stays with the clip).
function M.hands(left, right, lying) reach(3, left, lying) reach(4, right, lying) end
function M.busy() return play ~= nil end
function M.list() return list end
function M.update(flying)
  local cx, cy, cz = Nv[CAM]()
  eye, room, blobs = {cx, cy, cz}, 260, 36
  if not flying and not (play and play.kind == "fly") then flight = nil end
  held = {}
  if not play then
    if flight and not M.own_flight then reach(3, flight[2], true) reach(4, flight[3], true) end
    return
  end
  local m, p, t = play.m, me(), game.time() - play.t0
  if t > play.len then M.stop() return end
  if play.kind == "fly" and flying then play.lying = true end  -- took off
  if play.dict and not play.timed and t > 30 then
    play.timed = true
    if m.speed ~= 1 then N.SET_ENTITY_ANIM_SPEED(p, play.dict, play.name, F(m.speed)) end
  end
  if m.spin ~= 0 then
    local s = math.min(1, t / math.max(m.hit, 350))
    play.now_yaw = (play.yaw + 360 * m.spin * s) % 360
    if s < 1 or not play.turned then play.turned = s >= 1 N.SET_ENTITY_HEADING(p, F(play.now_yaw)) end
  elseif flying or STILL[play.kind] then play.now_yaw = Nf.GET_ENTITY_HEADING(p) end
  local kt, last = t, m.keys[#m.keys][1]
  if play.kind == "rush" and last > 0 then kt = t % last end  -- blow after blow
  reach(3, between(m.keys, kt, 2), play.lying)
  reach(4, between(m.keys, kt, 3), play.lying)
  for i, f in ipairs(m.fx) do
    if t >= f.from and t <= f.to then
      local x, y, z, fx, fy = spot(f.at, f.size)
      local grow = math.min(1, 0.3 + 0.7 * (t - f.from) / math.max(1, (f.to - f.from) * 0.6))
      local size = f.at == "body" and math.max(f.size, 1.0) or f.size * grow
      if f.shape == "blade" and (f.at == "L" or f.at == "R") then  -- a sword goes on from the arm
        local h = between(m.keys, kt, f.at == "L" and 2 or 3)
        if h then
          local sx, sy, sz = place({f.at == "L" and -0.18 or 0.18, 0, 0.2}, play.lying)
          draw("blade", x, y, z, x - sx, y - sy, z - sz, size, f.color, WHITE, t)
        else draw("blade", x, y, z, fx, fy, 0.4, size, f.color, WHITE, t) end
      else
        draw(f.shape, x, y, z, fx, fy, 0.0, size, f.color, m.shot.color2, t - f.from, f.at == "feet" or f.at == "above" or f.at == "body")
      end
      if i == 1 then light(x, y, z, f.color, 3.0 + size * 4) end
    end
  end
  for i, f in ipairs(m.ptfx) do if t >= f[4] and not play.done[i] then play.done[i] = true ptfx(f) end end
  if t >= m.hit and not play.shook then
    play.shook = true
    if m.shake > 0 then N.SHAKE_GAMEPLAY_CAM("SMALL_EXPLOSION_SHAKE", m.shake * 0.4) end
  end
end

-- ---- what flies or hits, in the hero's own shape ----
local RAY = {thin = 0.05, thick = 0.5, spiral = 0.1, lightning = 0.1, flame = 0.35, water = 0.4, twin = 0.05, light = 0.3}
-- A beam from a to b. `width` is what the power would use.
function M.beam(number, t, x0, y0, z0, x1, y1, z1, width, c)
  local m = M.move(number)
  local s = m and m.shot or {shape = "thick", size = 1, color2 = WHITE}
  local a, b = {x0, y0, z0}, {x1, y1, z1}
  local d = math.sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2 + (z1 - z0) ^ 2)
  local w, c2 = width * s.size, s.color2
  local P = frame(x0, y0, z0, x1 - x0, y1 - y0, z1 - z0, 1)
  if s.shape == "lightning" then
    for _ = 1, 3 do zigzag(a, b, math.max(4, math.min(12, d // 4)), 0.8 + w, 0.03 + w * 0.06, c) end
  elseif s.shape == "twin" then
    for i = -1, 1, 2 do ribbon(P(i * 0.035, 0, 0), b, 0.02 + w * 0.15, 0.03 + w * 0.2, c, 230) ribbon(P(i * 0.035, 0, 0), b, 0.01, 0.02, c2, 255) end
  else
    local swell = 1 + 0.12 * math.sin(t / 25)  -- it throbs
    local near = P(0, math.min(d * 0.4, 1.0 + w * 2), 0)  -- grows out of the hand to its full width
    for _, l in ipairs({{1.0, c, 60}, {0.72, c, 90}, {0.45, c, 150}, {0.2, c2, 245}}) do
      local v = w * l[1] * swell
      ribbon(a, near, math.min(v * 0.3, 0.08), v, l[2], l[3])
      ribbon(near, b, v, v, l[2], l[3])
    end
    if s.shape == "spiral" then  -- a second beam winds around it
      local last
      for i = 0, math.floor(math.min(40, d / 0.7)) do
        local k = P(math.cos(i * 0.9 - t / 40) * (w + 0.16), i * 0.7, math.sin(i * 0.9 - t / 40) * (w + 0.16))
        if last then ribbon(last, k, 0.05, 0.05, c2, 230) end
        last = k
      end
    elseif s.shape == "flame" or s.shape == "water" or s.shape == "sand" or s.shape == "shadow" then
      for i = 1, 14 do
        local f = (i / 14 + t / 500) % 1 * d
        dot(P(math.sin(i * 2.4 + t / 90) * w, f, math.cos(i * 2.4 + t / 90) * w), w * 0.9, i % 3 == 0 and c2 or (s.shape == "flame" and yellow(c, 0.5) or c), 120)
      end
    else
      for i = 1, 5 do dot(P(0, (i / 5 + t / 300) % 1 * d, 0), math.min(w * 1.25, 0.45), c, 90) end
    end
    if not RAY[s.shape] then  -- a fist, a dragon, a hand... at the head of it
      local h = math.min(1, t / 250)
      draw(s.shape, x0 + (x1 - x0) * h, y0 + (y1 - y0) * h, z0 + (z1 - z0) * h, x1 - x0, y1 - y0, z1 - z0, math.max(1.0, s.size * width * 3), c, c2, t)
    end
  end
  dot(a, math.min(w * 1.1, 0.35), c, 130)
  light(x0, y0, z0, c, 6.0)
  light(x1, y1, z1, c, 10.0)
end
-- Something in flight. `size` is what the power would use.
function M.shot(number, t, x, y, z, dx, dy, dz, size, c)
  local m = M.move(number)
  local s = m and m.shot or {shape = "orb", size = 1, color2 = WHITE}
  size = size * s.size
  local tail = math.min(size * 3, 4)
  ribbon({x - dx * tail, y - dy * tail, z - dz * tail}, {x, y, z}, 0, math.min(size * 0.18, 0.2), c, 110)
  draw(s.shape, x, y, z, dx, dy, dz, size, c, s.color2, t)
end
-- The same thing held up as a shield: it stands and leaves no track.
function M.guard(number, t, x, y, z, dx, dy, size, c)
  local m = M.move(number)
  local s = m and m.shot or {shape = "ring", size = 1, color2 = WHITE}
  draw(s.shape == "none" and "ring" or s.shape, x, y, z, dx, dy, 0.0, math.min(size * s.size, 1.9), c, s.color2, t, false)
end
local HEAVY = {web = true, disc = true, rune = true, ring = true, shield = true}
-- A ring of them, flying out from a point (radius > 0 grows from the caller).
function M.ring(number, t, x, y, z, radius, size, c, count)
  local m = M.move(number)
  local s = m and m.shot or {shape = "orb", size = 1, color2 = WHITE}
  if HEAVY[s.shape] then count = 5 end
  local P = frame(x, y, z, 0.0, 1.0, 0.0, 1)
  loop(P, 20, radius, 0.06 + size * 0.05, c, 180, 0, true)
  loop(P, 20, radius * 0.8, 0.03, s.color2, 140, 0, true)
  for i = 0, (count or 8) - 1 do
    local a = i * math.pi * 2 / (count or 8) + 0.3
    draw(s.shape, x + math.cos(a) * radius, y + math.sin(a) * radius, z + 0.3, math.cos(a), math.sin(a), 0.0, size * s.size, c, s.color2, t)
  end
end
return M
