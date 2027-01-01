-- nl_api.lua — PUBLIC API. Every method here can be called from scenes and other QuickApps with fibaro.call(id, "method", ...).
NL = NL or {}

-- Shared result path: message in the UI, log line, "result" for subscribers.
function QuickApp:result(name, ok, e, detail)
  local text = ok and NL.t("ok") or NL.t(e or "e_silent", detail)
  self:say(text, not ok)
  if ok then self:debug(name, "ok") else self:warning(name .. ":", text) end
  self:notify("result", { command = name, ok = ok == true, error = not ok and (e or "e_silent") or nil, text = text })
  self:render()
end
function QuickApp:change(name, setting, value)
  if not self.online then return self:result(name, false, "e_offline") end
  self:say(NL.t("working"))
  self.unit:set(setting, value, function(ok, e)
    if setting == "target" and not self.tempTimer then self.pending = nil end -- unless someone is already tapping again
    self:result(name, ok, e)
  end)
end
local function int(v, lo, hi) v = math.tointeger(tonumber(v)) if v and v >= lo and v <= hi then return v end end

-- setLevel(1-4). 0 stops the ventilation.
function QuickApp:setLevel(n)
  local v = int(n, 0, 4)
  if not v then return self:result("setLevel", false, "e_value", n) end
  self:endBoost()
  self:change("setLevel", "level", v)
end
-- setTemperature(21.5): 5-30 degrees in steps of 0.5
function QuickApp:setTemperature(t)
  local v = tonumber(t)
  if not v or v < 5 or v > 30 then self.pending = nil return self:result("setTemperature", false, "e_value", t) end
  self:change("setTemperature", "target", math.floor(v * 2 + 0.5) / 2)
end
-- setMode("auto"|"heat"|"cool")
function QuickApp:setMode(m)
  if not NL.MODES[m] then return self:result("setMode", false, "e_value", m) end
  self:change("setMode", "mode", NL.MODES[m])
end
-- setReheat(true|false): the heating element after the heat exchanger
function QuickApp:setReheat(on) self:change("setReheat", "reheat", (on == true or on == "true" or tonumber(on) == 1) and 1 or 0) end
-- setFilterInterval(30|90|180|360)
function QuickApp:setFilterInterval(days)
  for i, d in ipairs(NL.FILTER) do if d == tostring(math.tointeger(tonumber(days)) or days) then return self:change("setFilterInterval", "filterType", i) end end
  self:result("setFilterInterval", false, "e_value", days)
end
-- resetFilter(): only after the filter has been changed. Clears the filter alarm and starts a new period.
function QuickApp:resetFilter()
  if not self.online then return self:result("resetFilter", false, "e_offline") end
  self:say(NL.t("working"))
  self.unit:clear(nil, function(ok, e) self:result("resetFilter", ok, e) end)
end
-- clearAlarm(code)
function QuickApp:clearAlarm(code)
  local c = int(code, 1, 99)
  if not c then return self:result("clearAlarm", false, "e_value", code) end
  if not self.online then return self:result("clearAlarm", false, "e_offline") end
  self:say(NL.t("working"))
  self.unit:clear(c, function(ok, e) self:result("clearAlarm", ok, e) end)
end
-- boost(minutes): highest level for a while, then back to the level before. Survives a restart.
function QuickApp:boostLeft() return self.boost and math.max(1, math.ceil((self.boost["until"] - os.time()) / 60)) or 0 end
function QuickApp:startBoost(minutes)
  local m = int(minutes or self.boostMinutes, 1, 1440)
  if not m then return self:result("startBoost", false, "e_value", minutes) end
  if not self.online then return self:result("startBoost", false, "e_offline") end
  local back = self.boost and self.boost.back or math.tointeger(self.unit.state.level or 2) or 2
  self:say(NL.t("working"))
  self.unit:set("level", 4, function(ok, e)
    if ok then
      self.boost = { ["until"] = os.time() + m * 60, back = back }
      self:internalStorageSet("boost", self.boost)
      self:publish()
      self:emit("boost_started")
      self:updateChildren()
    end
    self:result("startBoost", ok, e)
  end)
end
function QuickApp:stopBoost()
  if not self.boost then return end
  self:setLevel(self.boost.back)
end
function QuickApp:endBoost()
  if not self.boost then return end
  self.boost = nil
  self:internalStorageSet("boost", {})
  self:publish()
  self:emit("boost_ended")
end
function QuickApp:checkBoost()
  local b = self.boost
  if not b or not self.online then return end
  if (self.unit.state.level or 4) ~= 4 then self:endBoost() -- someone chose another level on the wall panel
  elseif os.time() >= b["until"] then self:stopBoost() end
end
function QuickApp:refreshStatus()
  if self.online then self.unit:readAll(function(ok, e) if not ok and e ~= "e_busycmd" then self:say(NL.t(e), true) end end) end
end

-- State for others -----------------------------------------------------------
function QuickApp:snapshot()
  local o = self.unit and self.unit:snapshot() or {}
  o.version, o.demo, o.connected = NL.VERSION, self.demo == true, self.online == true
  o.boost, o.boostUntil = self.boost ~= nil, self.boost and self.boost["until"] or nil
  return o
end
-- Variable "state" (JSON). Written when something changed: at once for commands, alarms and connection, otherwise at most once a minute.
function QuickApp:publish()
  local s = self:snapshot()
  local key = table.concat({ tostring(s.connected), tostring(s.level), tostring(s.levelActual), tostring(s.mode), tostring(s.target), tostring(s.reheat), tostring(s.activity), tostring(s.boost), tostring(s.filterChange), json.encode(s.alarms or {}) }, "|")
  local text = json.encode(s)
  if text == self.published or (key == self.publishedKey and os.time() - (self.publishedAt or 0) < 60) then return end
  self.published, self.publishedKey, self.publishedAt = text, key, os.time()
  self:setVariable("state", text)
  self:notify("state", s)
end
-- getState(myId, "myMethod"): calls back myMethod(json)
function QuickApp:getState(id, method) if tonumber(id) and type(method) == "string" then fibaro.call(tonumber(id), method, json.encode(self:snapshot())) end end
-- subscribe(myId, "myMethod"): from now on myMethod(event, json) is called on every event. Survives restarts.
function QuickApp:subscribe(id, method)
  id = math.tointeger(tonumber(id))
  if not id or id == self.id or type(method) ~= "string" or not method:match("^[%a_][%w_]*$") then return self:warning("subscribe: needs a device id and a method name") end
  self.subs[tostring(id)] = method
  self:internalStorageSet("subs", self.subs)
  fibaro.call(id, method, "state", json.encode(self:snapshot()))
end
function QuickApp:unsubscribe(id)
  self.subs[tostring(math.tointeger(tonumber(id)) or id)] = nil
  self:internalStorageSet("subs", self.subs)
end
function QuickApp:notify(event, data)
  if not next(self.subs or {}) then return end
  local text, gone = json.encode(data), {}
  for id, method in pairs(self.subs) do if api.get("/devices/" .. id) then fibaro.call(tonumber(id), method, event, text) else gone[#gone + 1] = id end end
  for _, id in ipairs(gone) do self:unsubscribe(id) end
end

-- Scene events ---------------------------------------------------------------
NL.EVENTS = { filter = "Nilan: time to change the filter", alarm = "Nilan: a new alarm", alarm_cleared = "Nilan: no alarms any more", offline = "Nilan: no contact with the gateway", online = "Nilan: contact restored", boost_started = "Nilan: boost started", boost_ended = "Nilan: boost ended" }
function QuickApp:ensureEvents()
  for name, text in pairs(NL.EVENTS) do
    if not api.get("/customEvents/Nilan_" .. name) then api.post("/customEvents", { name = "Nilan_" .. name, userDescription = text }) end
  end
end
function QuickApp:emit(name)
  self:debug("event:", name)
  if self.events and not self.demo then fibaro.emitCustomEvent("Nilan_" .. name) end
  self:notify(name, self:snapshot())
end
-- Filter and alarm events fire once per occurrence; what was already reported is remembered across restarts.
function QuickApp:track(s)
  local seen = self.seen
  local function edge(key, now, on, off)
    if (seen[key] == true) == now then return end
    seen[key] = now
    self:internalStorageSet("seen", seen)
    if now then self:emit(on) elseif off then self:emit(off) end
  end
  edge("filter", s.filter == true, "filter")
  edge("problem", s.problem == true, "alarm", "alarm_cleared")
end
