-- nl_children.lua — child devices, so rooms, the climate panel and block scenes can use the unit like any other device.
NL = NL or {}
class "NLFan"(QuickAppChild)
function NLFan:__init(d) QuickAppChild.__init(self, d) end
function NLFan:setValue(v) -- 0-99 % to level 1-4. "All off" scenes must not stop the ventilation of a house, so 0 is the lowest level.
  v = tonumber(type(v) == "table" and v.value or v) or 0
  self.parent:setLevel(math.max(1, math.min(4, math.ceil(v / 25))))
end
function NLFan:turnOn() local p = self.parent if ((p.unit and p.unit.state.level) or 0) < 2 then p:setLevel(2) end end
function NLFan:turnOff() self.parent:setLevel(1) end
class "NLClimate"(QuickAppChild)
function NLClimate:__init(d) QuickAppChild.__init(self, d) end
function NLClimate:setHeatingThermostatSetpoint(v) self.parent:setTemperature(type(v) == "table" and v.value or v) end
function NLClimate:setThermostatMode() self:updateProperty("thermostatMode", "Heat") end -- the unit has one target temperature; heating/cooling is chosen in the main device
class "NLSensor"(QuickAppChild)
function NLSensor:__init(d) QuickAppChild.__init(self, d) end

local T, H, M, B = "com.fibaro.temperatureSensor", "com.fibaro.humiditySensor", "com.fibaro.multilevelSensor", "com.fibaro.binarySensor"
-- value(state) returns nil when the unit does not have it; on = selected from the start
NL.CHILDREN = {
  { key = "fan", type = "com.fibaro.multilevelSwitch", on = true, whole = true, value = function(s) return s.level and math.min(99, math.floor(s.level) * 25) end },
  { key = "climate", type = "com.fibaro.hvacSystemHeat", on = true, value = function(s) return s.target end },
  { key = "extract", type = T, on = true, value = function(s) return s.extract end },
  { key = "supply", type = T, value = function(s) return s.supply end },
  { key = "outdoor", type = T, on = true, value = function(s) return s.outside end },
  { key = "exhaust", type = T, value = function(s) return s.exhaust end },
  { key = "room", type = T, value = function(s) return s.room end },
  { key = "humidity", type = H, on = true, unit = "%", whole = true, value = function(s) return s.humidity end },
  { key = "co2", type = M, on = true, unit = "ppm", whole = true, value = function(s) return s.co2 end },
  { key = "efficiency", type = M, unit = "%", whole = true, value = function(s) return s.efficiency end },
  { key = "filterdays", type = M, unit = "d", whole = true, value = function(s) return s.filterDays end },
  { key = "tank", type = T, value = function(s) return s.tankTop end },
  { key = "filter", type = B, on = true, value = function(s) return s.filter == true end },
  { key = "problem", type = B, on = true, value = function(s) return s.problem == true end }
}
function QuickApp:loadChildren()
  self:initChildDevices({ ["com.fibaro.multilevelSwitch"] = NLFan, ["com.fibaro.hvacSystemHeat"] = NLClimate, [T] = NLSensor, [H] = NLSensor, [M] = NLSensor, [B] = NLSensor })
  self:useMap("children")
end
-- { key = deviceId }. The demo has its own map, so leaving it never touches devices of a real unit.
function QuickApp:useMap(name)
  self.mapName = name
  self.childMap = self:internalStorageGet(name) or {}
  for k, id in pairs(self.childMap) do if not self.childDevices[id] then self.childMap[k] = nil end end -- removed by hand in HC3
end
-- Only what this unit has can be chosen
function QuickApp:childChoices()
  local o = {}
  for _, c in ipairs(NL.CHILDREN) do if c.value(self.unit.state) ~= nil or self.childMap[c.key] or (c.key == "efficiency" and self.unit.state.supply) then o[#o + 1] = c end end
  return o
end
function QuickApp:syncChildren()
  local changed = false
  for _, c in ipairs(NL.CHILDREN) do
    local id, have = self.childMap[c.key], c.value(self.unit.state) ~= nil
    if self.wanted[c.key] and not id and have then
      local props = { value = 0 }
      if c.type == B then props.value = false end
      if c.unit then props.unit = c.unit end
      if c.type == T then props.unit = "C" end
      if c.key == "climate" then props = { thermostatMode = "Heat", supportedThermostatModes = { "Heat" }, heatingThermostatSetpoint = self.unit.state.target, heatingThermostatSetpointStep = { C = 0.5, F = 1 }, heatingThermostatSetpointCapabilitiesMin = 5, heatingThermostatSetpointCapabilitiesMax = 30, unit = "C" } end
      local ok, child = pcall(function() return self:createChildDevice({ name = "Nilan " .. NL.t("d_" .. c.key), type = c.type, initialProperties = props }, c.key == "fan" and NLFan or c.key == "climate" and NLClimate or NLSensor) end)
      if ok and child then self.childMap[c.key] = child.id changed = true else self:warning("child device:", tostring(child)) end
    elseif not self.wanted[c.key] and id then
      pcall(function() self:removeChildDevice(id) end)
      self.childMap[c.key] = nil
      changed = true
    end
  end
  if changed then self:internalStorageSet(self.mapName, self.childMap) end
  self:updateChildren()
end
function QuickApp:dropChildren()
  for _, id in pairs(self.childMap) do pcall(function() self:removeChildDevice(id) end) end
  self.childMap = {}
  self:internalStorageSet(self.mapName, self.childMap)
end
function QuickApp:updateChildren()
  local s, off = self.unit and self.unit.state or {}, self.online ~= true
  for _, c in ipairs(NL.CHILDREN) do
    local d = self.childMap[c.key] and self.childDevices[self.childMap[c.key]]
    if d then
      local function put(p, v) if v ~= nil and d.properties[p] ~= v then d:updateProperty(p, v) end end
      if (d.properties.dead == true) ~= off then d:updateProperty("dead", off) end
      if not off then
        local v = c.value(s)
        if type(v) == "number" then v = NL.round(v, c.whole and 0 or 1) end
        if c.key == "climate" then put("heatingThermostatSetpoint", v) else put("value", v) end
        if c.key == "fan" then put("log", self.boost and NL.t("boost_on", self:boostLeft()) or NL.t("a_" .. (s.activity or "vent"))) end
        if c.key == "problem" then
          local text = {}
          for _, a in ipairs(s.alarms or {}) do if a.kind == "alarm" then text[#text + 1] = NL.alarmText(self.unit.model, a.code) end end
          put("log", table.concat(text, ", "))
        end
      end
    end
  end
end
