-- nl_demo.lua — a simulated unit behind the same interface as the real connection, so everything can be tried without hardware.
NL = NL or {}
NL.demo = {}
function NL.demo.link(on)
  local start = os.time()
  local D = { [46] = 2240, [41] = -4000, [52] = 4310, [53] = 612, [65] = 0, [68] = 0, [71] = 0, [86] = 7, [102] = 41, [117] = 9100, [187] = 0, [189] = 0, [190] = 1, [245] = 1 }
  local S = { [138] = 3, [139] = 2, [140] = 2150, [159] = 2, [281] = 1 }
  local M = { data = D, settings = S, log = {} }
  local function wave(period, size) return math.sin((os.time() - start) / period * 2 * math.pi) * size end
  local function tick()
    local level = S[139]
    local extract, outside = 2230 + wave(3600, 25), 430 + wave(5400, 60)
    local eff = level == 0 and 0 or 0.95 - 0.02 * level
    D[34], D[39], D[38] = extract, outside, outside + (extract - outside) * eff
    D[35] = outside + (extract - outside) * (1 - eff) + 180
    D[99], D[100] = level, level
    D[53] = 760 - 70 * level + wave(900, 30)
    D[86] = level == 0 and 0 or S[138] == 2 and 8 or 7
  end
  local L = { sim = M }
  local function later(f) setTimeout(function() if not L.closed then f() end end, 120) end
  local function read(t) return function(_, list, cb) later(function() tick() local o = {} for i, a in ipairs(list) do o[i] = math.floor(t[a] or 0) end cb(o) end) end end
  L.readData, L.readSettings = read(D), read(S)
  function L:write(a, v, cb) later(function()
    M.log[#M.log + 1] = { a, v }
    if a == 71 then D[65] = 0 if v == 19 then D[102] = tonumber(NL.FILTER[S[159]]) or 70 end else S[a] = v if a == 159 then D[102] = tonumber(NL.FILTER[v]) or 70 end end
    cb(true)
  end) end
  function L:start() later(function() on.up({ gateway = 1141, controller = 2763306, variant = 13 }) end) end
  function L:close() L.closed = true end
  return L
end
-- A believable day for the graph
function NL.demo.history()
  local o, now = {}, os.time()
  for i = 143, 0, -1 do
    local t = now - i * 600
    local h = (t % 86400) / 3600
    local out = 4 + 4 * math.sin((h - 9) / 24 * 2 * math.pi)
    local home = (h > 6 and h < 8.5 or h > 16 and h < 22.5) and 1 or 0
    local wobble = math.sin(i / 3) * 0.1
    o[#o + 1] = { t, 21.8 + home * 0.6 + wobble, out + (21.8 - out) * 0.9 + wobble, out, 39 + home * 6 + 2 * math.sin(i / 9), 520 + home * 260 + 40 * math.sin(i / 5), out + (21.8 - out) * 0.12 + 1.5 + wobble }
  end
  return o
end
