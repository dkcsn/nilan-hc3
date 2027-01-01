-- nl_unit.lua — one ventilation unit: reads values and settings, derives what people want to know, and writes settings with a check afterwards.
NL = NL or {}
local U = {}
U.__index = U
NL.Unit = U
local BATCH = 20
NL.STATES = { [0] = "off", "shift", "stop", "start", "standby", "stopped", "vent", "heat", "cool", "water", "legionella", "coolwater", "central", "defrost", "frost", "service", "alarm", "heatwater" }
NL.FILTER_ALARM = 19

local function names(map) local o = {} for n, a in pairs(map) do o[#o + 1] = { name = n, address = a[1], div = a[2] or 1 } end table.sort(o, function(a, b) return a.address < b.address end) return o end
local function round(v, d) -- whole numbers stay integers: HC3 ignores 50.0 for a dimmer
  if d == 0 then return math.floor(v + 0.5) end
  local m = 10 ^ (d or 1)
  return math.floor(v * m + 0.5) / m
end
local function scale(raw, div) if div == 1 then return raw end return raw / div end
NL.round = round

-- on = { change(unit, previousSnapshot), log(level, text) }
function U.new(link, model, id, on)
  return setmetatable({ link = link, model = model, id = id, on = on, data = names(model.data), sets = names(model.settings), v = {}, s = {}, state = {} }, U)
end
local function batches(list, read, into, done)
  local i = 1
  local function go()
    if i > #list then return done(true) end
    local part, addr = {}, {}
    for k = i, math.min(#list, i + BATCH - 1) do part[#part + 1] = list[k] addr[#addr + 1] = list[k].address end
    i = i + BATCH
    read(addr, function(r, e)
      if not r then return done(nil, e) end
      for k, p in ipairs(part) do into[p.name] = scale(r[k], p.div) end
      go()
    end)
  end
  go()
end
function U:readAll(cb)
  if self.reading then if cb then cb(nil, "e_busycmd") end return end
  self.reading = true
  local v, s = {}, {}
  batches(self.data, function(a, f) self.link:readData(a, f) end, v, function(ok, e)
    if not ok then self.reading = false if cb then cb(nil, e) end return end
    batches(self.sets, function(a, f) self.link:readSettings(a, f) end, s, function(ok2, e2)
      self.reading = false
      if not ok2 then if cb then cb(nil, e2) end return end
      self.v, self.s, self.at = v, s, os.time()
      self:derive()
      if cb then cb(true) end
    end)
  end)
end
-- A sensor that is not fitted reports about -40 or exactly 0.00. The air sensors are always there, and 0.00 is a real outdoor temperature.
local function air(v) if v and v > -39 and v < 100 then return v end end
local function temp(v) if v ~= 0 then return air(v) end end

function U:alarms()
  local v, m, out = self.v, self.model, {}
  if m.alarmBits then
    for _, x in ipairs({ { v.alarm1, 48 }, { v.alarm2, 16 }, { v.alarm3, 0 } }) do
      local bits = math.tointeger(x[1] or 0) or 0
      for b = 0, 15 do if bits & (1 << b) ~= 0 then out[#out + 1] = { code = x[2] + b, kind = (x[2] + b == 1) and "filter" or "alarm" } end end
    end
  else
    for _, k in ipairs({ "alarm1", "alarm2", "alarm3" }) do
      local c = math.tointeger(v[k] or 0) or 0
      if c ~= 0 then c = c & 0x7f out[#out + 1] = { code = c, kind = c == NL.FILTER_ALARM and "filter" or c >= 100 and "info" or "alarm" } end
    end
  end
  return out
end
function U:derive()
  local v, s, m, o = self.v, self.s, self.model, {}
  o.supply, o.outside, o.exhaust, o.extract = air(v.supply), air(v.outside), air(v.exhaust), air(v.extract)
  o.room = temp(v.external) or temp(v.panel) -- only when a room sensor is fitted
  o.humidity = v.humidity and v.humidity > 0 and v.humidity <= 100 and v.humidity or nil
  o.co2 = v.co2 and v.hasCo2 ~= 0 and v.co2 > 0 and v.co2 or nil
  o.tankTop, o.tankBottom = temp(v.tankTop), temp(v.tankBottom)
  o.levelSupply, o.levelExtract = v.levelSupply, v.levelExtract
  o.dutySupply, o.dutyExtract = v.dutySupply, v.dutyExtract
  o.level, o.target, o.reheat, o.filterType, o.tankTarget = s.level, s.target, s.reheat and s.reheat == 1 or nil, s.filterType, s.tankTarget
  if s.reheat and s.reheat ~= 1 then o.reheat = false end
  o.mode = s.mode and NL.MODE_NAMES[s.mode] or nil
  o.bypass = v.bypass and v.bypass ~= 0
  o.activity = m.alarmBits and ((v.defrost or 0) ~= 0 and "defrost" or s.level == 0 and "off" or "vent") or NL.STATES[v.state] or "vent"
  if o.activity == "vent" and o.bypass then o.activity = "bypass" end
  o.reason = v.reason and NL.REASON[v.reason] or nil
  -- Share of the heat in the extract air that is handed to the supply air. Meaningless at small differences or with the bypass open.
  if o.supply and o.outside and o.extract and o.extract - o.outside >= 4 and not o.bypass then o.efficiency = math.max(0, math.min(100, (o.supply - o.outside) / (o.extract - o.outside) * 100)) end
  o.filterDays = v.filterDays and math.max(0, v.filterDays) or nil
  o.filterTotal = o.filterType and tonumber(NL.FILTER[o.filterType]) or nil
  o.alarms = self:alarms()
  o.filter, o.problem = (v.filterDays or 1) <= 0, false
  for _, a in ipairs(o.alarms) do if a.kind == "filter" then o.filter = true elseif a.kind == "alarm" then o.problem = true end end
  local prev = self.state
  self.state = o
  self.on.change(self, prev)
end

-- Writes, reads back and compares: cb(true) only when the unit really has the new value
function U:set(name, value, cb)
  local a = self.model.settings[name]
  if not a then return cb(false, "e_unsupported") end
  local raw = math.floor(value * (a[2] or 1) + 0.5)
  local function attempt(left)
    self.link:write(a[1], raw, function(ok, e)
      if ok == nil then return cb(false, e or "e_silent") end
      if not ok then
        if left > 0 then return setTimeout(function() attempt(left - 1) end, 2000) end
        return cb(false, "e_rejected")
      end
      self.link:readSettings({ a[1] }, function(r)
        if not r then return cb(false, "e_silent") end
        if r[1] ~= raw then return cb(false, "e_rejected") end
        self.s[name] = scale(raw, a[2] or 1)
        self:derive()
        setTimeout(function() self:readAll() end, 3000) -- the fans need a moment
        cb(true)
      end)
    end)
  end
  attempt(1)
end
-- code: alarm to clear; nil = the filter alarm, which also restarts the filter period
function U:clear(code, cb)
  local r = self.model.filterReset
  if code and self.model.alarmBits then return cb(false, "e_unsupported") end
  self.link:write(r[1], code or r[2], function(ok, e)
    if not ok then return cb(false, ok == nil and (e or "e_silent") or "e_rejected") end
    setTimeout(function() self:readAll() end, 3000)
    cb(true)
  end)
end

function U:snapshot()
  local o, r = self.state, function(v) return v and round(v, 1) or nil end
  local list = {}
  for i, a in ipairs(o.alarms or {}) do list[i] = { code = a.code, kind = a.kind, text = NL.alarmText(self.model, a.code) } end
  return { model = self.model.name, controller = self.model.key, activity = o.activity, level = o.level, levelActual = o.levelSupply, reason = o.reason, mode = o.mode, target = r(o.target), reheat = o.reheat, supply = r(o.supply), extract = r(o.extract), outdoor = r(o.outside), exhaust = r(o.exhaust), room = r(o.room),
    humidity = o.humidity and round(o.humidity, 0), co2 = o.co2, efficiency = o.efficiency and round(o.efficiency, 0), bypass = o.bypass or nil, tankTop = r(o.tankTop), tankBottom = r(o.tankBottom), tankTarget = o.tankTarget, filterDays = o.filterDays, filterChange = o.filter == true, problem = o.problem == true, alarms = json.util.InitArray(list) }
end
