-- nl_models.lua — where each value lives in the gateway, per controller. { address, divider }.
-- CTS602 was checked on a Comfort with HMI350T against the unit, Nilan's Modbus document v23 and Home Assistant. CTS602 Light and CTS400 come from the
-- Home Assistant projects credited in the README and are untested here.
NL = NL or {}
local function set(s) local o = {} for n in s:gmatch("%d+") do o[tonumber(n)] = true end return o end
local EXTRACT_T3 = set "2 13 27 31"
local TANK = set "9 10 11 12 18 19 20 21 23 30 32 34 38 43 44 144 244"
local TANK_SET = set "9 10 11 12 13 18 19 20 21 23 30 31 32 34 38 43 44 144 244"
local REHEAT = set "2 3 4 9 10 11 12 13 18 19 20 21 23 26 27 30 31 33 34 35 36 38 39 40 41 43 44 45 144 244"
local NAMES = { [2] = "Comfort Light", [3] = "VPL 15", [4] = "VPL 15c", [9] = "Compact SU", [10] = "Compact S", [11] = "VP 18 Compact", [12] = "VP 18c Compact", [13] = "Comfort", [18] = "VP 18", [19] = "VP 18c", [20] = "VP 18ek", [21] = "VP 18cek", [23] = "VGU 250ek",
  [26] = "VPM 28 EC", [27] = "Comfort I", [30] = "Compact N", [31] = "Comfort N", [32] = "VP 18 M1", [33] = "Combi 300", [34] = "Compact U", [35] = "Combi 302", [36] = "Combi 302 T", [38] = "VGU 180ek", [39] = "VPM 1", [40] = "VPM 2", [41] = "VPM 3",
  [43] = "Compact P EK", [44] = "Compact P", [45] = "VPR", [144] = "Compact P AIR", [244] = "Compact P GEO" }

local function cts602(v)
  local m = { key = "CTS602", name = NAMES[v] or ("CTS602 (" .. v .. ")"), alarmCodes = true, filterReset = { 71, 19 }, filterChoice = true,
    data = { supply = { 38, 100 }, outside = { 39, 100 }, exhaust = { 35, 100 }, extract = { EXTRACT_T3[v] and 34 or 41, 100 }, panel = { 46, 100 }, external = { 41, 100 }, humidity = { 52, 100 }, co2 = { 53 },
      alarm1 = { 65 }, alarm2 = { 68 }, alarm3 = { 71 }, state = { 86 }, levelSupply = { 99 }, levelExtract = { 100 }, filterDays = { 102 }, unitEfficiency = { 117, 100 }, bypass = { 187 }, defrost = { 189 }, hasCo2 = { 190 }, reason = { 245 } },
    settings = { mode = { 138 }, level = { 139 }, target = { 140, 100 }, filterType = { 159 } } }
  if v == 23 then m.settings.mode = nil end -- no cooling, so no choice of mode
  if REHEAT[v] then m.settings.reheat = { 281 } end
  if TANK[v] then m.data.tankTop, m.data.tankBottom = { 42, 100 }, { 43, 100 } end
  if TANK_SET[v] and TANK[v] then m.settings.tankTarget = { 190, 100 } end
  return m
end
local function light()
  return { key = "CTS602 Light", name = "Comfort Light", alarmCodes = true, filterReset = { 67, 19 }, filterChoice = true,
    data = { supply = { 37, 100 }, outside = { 38, 100 }, exhaust = { 34, 100 }, extract = { 33, 100 }, humidity = { 51, 100 }, alarm1 = { 64 }, alarm2 = { 67 }, alarm3 = { 70 }, state = { 85 }, levelSupply = { 98 }, levelExtract = { 99 }, filterDays = { 101 }, bypass = { 129 } },
    settings = { level = { 135 }, target = { 136, 100 }, filterType = { 153 } } }
end
local function cts400()
  return { key = "CTS400", name = "CTS400", alarmBits = true, filterReset = { 51, 1 },
    data = { supply = { 28, 10 }, outside = { 27, 10 }, exhaust = { 30, 10 }, extract = { 29, 10 }, humidity = { 31, 10 }, co2 = { 47 }, dutySupply = { 25, 10 }, dutyExtract = { 24, 10 }, bypass = { 23 }, defrost = { 91 }, filterDays = { 110 }, alarm1 = { 79 }, alarm2 = { 80 }, alarm3 = { 82 } },
    settings = { level = { 69 }, target = { 37, 10 } } }
end
-- id comes from the gateway itself, so the user never has to choose a model
function NL.modelFor(id)
  if id.gateway ~= 1140 and id.gateway ~= 1141 then return end
  if id.controller == 72270 and id.variant == 1 then return cts400() end
  if id.controller == 2763306 then return id.variant == 2 and light() or cts602(id.variant) end
end
NL.MODES = { heat = 1, cool = 2, auto = 3 }
NL.MODE_NAMES = { [0] = "off", "heat", "cool", "auto", "service" }
NL.FILTER = { "30", "90", "180", "360" } -- value 1-4; 0 and 5 use the pressure guard
NL.REASON = { [1] = "normal", [2] = "dry", [3] = "humid", [4] = "co2", [5] = "coldroom", [6] = "coldout" }
