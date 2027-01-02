-- The whole QuickApp against the gateway in tests/fake.lua: onboarding, values, writes and every way a connection can fail.
local F = dofile("tests/fake.lua")
local t = require("flua-test").new()
local realInit = QuickApp.onInit
local function wait(cond, what, next_, n)
  n = n or 0
  if cond() then t:expect(true, what) return next_() end
  if n > 900 then t:expect(false, what .. " (timeout)") return t:finish() end
  setTimeout(function() wait(cond, what, next_, n + 1) end, 1000)
end
local function after(s, f) setTimeout(f, s * 1000) end
function QuickApp:onInit()
  F.install()
  F.broadcast = false
  F.arp = { { ip = "192.0.2.77", mac = "aa:bb:cc:00:00:01" }, { ip = F.ip, mac = "F8:F0:05:00:00:02" }, { ip = F.ip } }
  local events = {}
  local emit = QuickApp.emit
  QuickApp.emit = function(s, n) events[n] = (events[n] or 0) + 1 return emit(s, n) end
  local function view(id, prop) if prop == "visible" then return self.active[self:slot(id)] == id end return self.view[self:slot(id) .. "." .. prop] end
  realInit(self)
  t:assert_eq(self.page, "search", "searches by itself")
  wait(function() return self.page == "email" end, "found through the device list when broadcast is silent", function()
    t:assert_eq(self.gateway.ip, F.ip, "gateway address")
    t:assert_eq(#self.emails, 2, "two addresses, capital letters kept")
    self:uiEmail({ values = { "other@example.com" } })
    self:uiConnect()
    wait(function() return self.page == "email" and self.bad == "e_email" end, "wrong e-mail explained", function()
      t:assert_eq(self:internalStorageGet("gateway"), nil, "nothing saved yet")
      self:uiEmail({ values = { "Owner@example.com" } })
      self:uiConnect()
      wait(function() return self.page == "main" and self.online end, "connected", function()
        local s = self.unit.state
        t:assert_eq(self.unit.model.name, "Comfort", "model read from the gateway")
        t:assert_eq({ s.extract, s.exhaust, s.supply, s.outside }, { 21.19, 11.47, 20.3, 5.94 }, "extract and exhaust the right way round")
        t:assert_eq(math.floor(s.efficiency * 10), 941, "heat recovery as in Home Assistant")
        t:assert_eq({ s.filter, s.problem, s.room, s.co2 }, { true, false, 24.98, 478 }, "filter alarm is not a fault")
        t:assert_eq(events.filter, 1, "filter event once")
        local n = 0 for _ in pairs(self.childMap) do n = n + 1 end
        t:assert_eq(n, 8, "child devices")
        local function child(k) return self.childDevices[self.childMap[k]] end
        t:assert_eq({ child("fan").properties.value, child("extract").properties.value, child("filter").properties.value, child("climate").properties.heatingThermostatSetpoint }, { 50, 21.2, true, 22.0 }, "child values")
        t:assert_eq({ math.type(child("fan").properties.value), type(self.childDevices[self.childMap.problem].properties.value) }, { "integer", "boolean" }, "types HC3 accepts")
        t:expect(not json.encode(self:snapshot()):find("example.com", 1, true), "no e-mail in the public state")
        t:assert_eq(self:internalStorageGet("gateway").email, "Owner@example.com", "saved after success")
        local seqs = self.link.seq
        child("fan"):setValue(70)
        wait(function() return self.unit.state.level == 3 end, "fan child writes level 3", function()
          t:assert_eq(F.writes, { { 139, 3 } }, "exactly one write")
          t:expect(self.link.seq > seqs, "new sequence numbers")
          child("fan"):turnOff()
          wait(function() return F.set[139] == 1 end, "off means lowest level", function()
            self:uiTemp({ elementName = "tempUp" }) self:uiTemp({ elementName = "tempUp" }) self:uiTemp({ elementName = "tempUp" })
            t:assert_eq(self.pending, 23.5, "pending target shown")
            wait(function() return self.unit.state.target == 23.5 end, "three taps, one write", function()
              local c = 0 for _, w in ipairs(F.writes) do if w[1] == 140 then c = c + 1 end end
              t:assert_eq({ c, self.pending }, { 1, nil }, "one temperature write")
              F.refuse = 1
              self:setMode("heat")
              wait(function() return self.unit.state.mode == "heat" end, "one refusal is retried", function()
                F.refuse = 5
                self:setLevel(4)
                wait(function() return view("msg", "text"):find("did not accept", 1, true) end, "lasting refusal reported", function()
                  F.refuse, F.ignore = nil, true
                  self:setLevel(4)
                  wait(function() return not view("msg", "text"):find("Sending", 1, true) end, "answered", function()
                    t:expect(view("msg", "text"):find("did not accept", 1, true), "accepted but not changed is reported")
                    F.ignore = nil
                    self:setLevel(9) self:setTemperature(50) self:setMode("x") self:setFilterInterval(45)
                    t:expect(view("msg", "text"):find("45", 1, true), "bad values refused")
                    self:setLevel(2)
                    wait(function() return self.unit.state.level == 2 end, "level 2", function()
                      self:startBoost(10)
                      wait(function() return self.unit.state.level == 4 and self.boost end, "boost", function()
                        t:assert_eq(json.decode(self:getVariable("state")).boost, true, "boost is published at once")
                        wait(function() return self.unit.state.level == 2 and not self.boost end, "back to level 2 after the boost", function()
                          t:assert_eq({ events.boost_started, events.boost_ended }, { 1, 1 }, "boost events")
                          self:startBoost(60)
                          wait(function() return self.boost ~= nil end, "boost again", function()
                            after(5, function() F.set[139] = 1 end)
                            wait(function() return not self.boost end, "wall panel ends the boost", function()
                              t:assert_eq(F.set[139], 1, "and keeps the chosen level")
                              self:uiTab({ elementName = "tabCare" })
                              self:uiFilter()
                              t:assert_eq(F.data[65], 19, "first tap only asks")
                              self:uiFilter()
                              wait(function() return self.unit.state.filter == false end, "filter reset", function()
                                t:assert_eq(F.writes[#F.writes], { 71, 19 }, "writes the filter alarm code")
                                F.data[65], F.data[68] = 27, 100
                                wait(function() return self.unit.state.problem end, "sensor fault", function()
                                  t:assert_eq({ events.alarm, NL.alarmText(self.unit.model, 27), NL.alarmText(self.unit.model, 56), NL.alarmText(self.unit.model, 87) }, { 1, "Sensor T1 short-circuited", "Sensor T15 disconnected", "Alarm 87" }, "alarm texts")
                                  F.data[65], F.data[68] = 0, 0
                                  -- lost packets, late answers, silence
                                  local connects = #F.log
                                  F.drop = 2
                                  after(40, function()
                                    t:assert_eq({ self.online, #F.log }, { true, connects }, "two lost packets do not break the session")
                                    F.late = 3.5
                                    after(60, function()
                                      F.late = nil
                                      t:expect(self.unit.state.extract == 21.19 and self.unit.state.level == 1, "late answers never end up in the wrong place")
                                      wait(function() return self.online and self.link.fails == 0 end, "recovers from slow answers", function()
                                        events = {}
                                        F.silent = true
                                        wait(function() return view("msg", "text"):find("does not answer", 1, true) end, "one short drop is shown", function()
                                        F.silent = false
                                        wait(function() return self.online and self.link.fails == 0 end, "connects again by itself", function()
                                        after(2, function()
                                        t:assert_eq({ view("msg", "text"):find("does not answer", 1, true), events.offline }, {}, "the warning is gone after a short drop")
                                        F.silent = true
                                        wait(function() return events.offline == 1 end, "offline event", function()
                                          t:assert_eq({ self.online, child("extract").properties.dead }, { false, true }, "children marked dead")
                                          self:setLevel(3)
                                          t:expect(view("msg", "text"):find("Not connected", 1, true), "command refused while offline")
                                          F.silent, F.ip = false, "192.0.2.44"
                                          F.arp[2].ip, F.arp[3].ip = F.ip, F.ip
                                          wait(function() return self.online end, "finds the gateway at its new address", function()
                                            t:assert_eq({ self:internalStorageGet("gateway").ip, child("extract").properties.dead }, { F.ip, false }, "address saved")
                                            after(1, function()
                                              t:assert_eq(events.online, 1, "online event")
                                              -- restart: the session continues instead of using up another one
                                              local before = #F.log
                                              self.link:close()
                                              self:openGateway(self:internalStorageGet("gateway"))
                                              wait(function() return self.online end, "restart", function()
                                                t:assert_eq(#F.log, before, "session resumed")
                                                -- full gateway
                                                self.link:close()
                                                F.sessions = {}
                                                for i = 1, 5 do F.sessions[i] = { sid = i, at = os.time() + 30 } end
                                                self:internalStorageSet("session", {}, true)
                                                self:openGateway(self:internalStorageGet("gateway"))
                                                after(3, function()
                                                  t:expect(view("msg", "text"):find("busy", 1, true), "busy is not called a wrong e-mail")
                                                  wait(function() return self.online end, "connects when there is room", function()
                                                    self.subs = { [tostring(self.id + 900)] = "a", [tostring(self.id + 901)] = "b" }
                                                    self:notify("x", {})
                                                    t:assert_eq(next(self.subs), nil, "subscribers that are gone are dropped")
                                                    self:uiTab({ elementName = "tabSetup" })
                                                    self:uiDevices({ values = { "fan,supply" } })
                                                    t:expect(self.childMap.supply and self.childMap.fan and not self.childMap.co2, "device selection")
                                                    local fan = self.childMap.fan
                                                    self:uiLeave() self:uiLeave()
                                                    t:assert_eq(self.page, "search", "change gateway")
                                                    self:startDemo()
                                                    wait(function() return self.online end, "demo", function()
                                                      self:leaveDemo()
                                                      t:assert_eq(self.childMap.fan, fan, "leaving the demo keeps the real devices")
                                                      t:finish()
                                                    end)
                                                    end) end) end)
                                                  end)
                                                end)
                                              end)
                                            end)
                                          end)
                                        end)
                                      end)
                                    end)
                                  end)
                                end)
                              end)
                            end)
                          end)
                        end)
                      end)
                    end)
                  end)
                end)
              end)
            end)
          end)
        end)
      end)
    end)
  end)
end
