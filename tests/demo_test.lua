-- Demo, languages, cards and the other controllers.
local realInit = QuickApp.onInit
local t = require("flua-test").new()
function QuickApp:onInit()
  NL.discover = function(_, done) setTimeout(function() done({}) end, 1000) end
  realInit(self)
  local function view(id, prop) if prop == "visible" then return self.active[self:slot(id)] == id end return self.view[self:slot(id) .. "." .. prop] end
  for k, row in pairs(NL.texts) do for _, l in ipairs(NL.LANGS) do if not row[l[1]] then t:expect(false, "missing " .. l[1] .. " " .. k) end end end
  for _, c in ipairs(NL.CHILDREN) do t:expect(NL.texts["d_" .. c.key], "name for " .. c.key) end
  for _, a in pairs(NL.STATES) do if not NL.texts["a_" .. a] then t:expect(false, "text for state " .. a) end end
  for _, r in pairs(NL.REASON) do if r ~= "normal" and not NL.texts["r_" .. r] then t:expect(false, "text for reason " .. r) end end
  t:assert_eq(#NL.decode64(NL.ICON), 2633, "icon decodes")
  t:assert_eq(NL.decode64(NL.ICON):sub(2, 4), "PNG", "icon is a PNG")
  setTimeout(function()
    t:assert_eq(self.page, "nogateway", "no gateway page")
    t:expect(view("btnSearch", "visible") and view("btnDemo", "visible") and not view("btnConnect", "visible"), "search again or demo")
    for _, l in ipairs(NL.LANGS) do self:uiLanguage({ values = { l[1] } }) end
    self:uiLanguage({ values = { "da" } })
    t:expect(view("hero", "text"):find("Ingen gateway fundet", 1, true), "danish")
    self:uiDemo()
    setTimeout(function()
      t:assert_eq({ self.page, self.online, self.unit.model.name }, { "main", true, "Comfort" }, "demo runs")
      for _, tab in ipairs({ "tabTrend", "tabCare", "tabSetup", "tabHome" }) do for _, l in ipairs(NL.LANGS) do NL.lang = l[1] self:uiTab({ elementName = tab }) end end
      NL.lang = "da"
      self:uiTab({ elementName = "tabHome" })
      t:expect(view("tabHome", "value") == "true" and view("tabCare", "value") == "false", "only the open tab is marked")
      t:expect(view("level_2", "value") == "true" and view("level_3", "value") == "false", "only the chosen level is marked")
      t:assert_eq({ view("tabHome", "text"), view("level_2", "text") }, { NL.t("tab_home"), NL.t("step", 2) }, "button text does not change")
      for _, g in ipairs({ "humidity", "co2", "temp" }) do t:expect(#NL.art.graph(self.history, g) > 1500, "graph " .. g) end
      local m = {} -- three days, one change per 15 s
      local keep, clock = self.history, os.time
      self.history, self.demo, self.historySaved = {}, true, nil
      local now = clock()
      os.time = function(x) return x and clock(x) or now end
      for _ = 1, 3 * 5760 do now = now + 15 self:sample({ extract = 21, supply = 20, outside = 5, humidity = 40 }) end
      t:expect(#self.history > 190 and #self.history < 215, "history stays small: " .. #self.history)
      t:expect(now - self.history[1][1] > 23.5 * 3600, "and covers a day")
      self.history = {} self:sample({ extract = 21, supply = 20, outside = 5 })
      t:expect(NL.art.graph(self.history, "temp"):find("21%2C0", 1, true), "graph from the first measurement")
      self:sample({}) now = now + 60 self:sample({ extract = 21, supply = 20, outside = 5, exhaust = 8 }) -- the first point has no exhaust, as in history from older versions
      local four = NL.art.graph(self.history, "temp")
      for _, k in ipairs({ "extract", "supply", "outdoor", "exhaust" }) do t:expect(four:find(NL.t(k), 1, true), "graph shows " .. k) end
      for _, minutes in ipairs({ 1, 3, 10, 24, 50, 119, 121, 200, 400, 800, 1200, 1439 }) do -- at every age the lines fill the card
        local list = {}
        for i = minutes, 0, -1 do list[#list + 1] = { now - i * 60, 21, 20, 5, 40, 600 } end
        local svg = NL.art.graph(list, "temp"):gsub("%%(%x%x)", function(c) return string.char(tonumber(c, 16)) end)
        local x, times = tonumber(svg:match('d="M([%d.]+) [%d.]+L')), 0
        for _ in svg:gmatch(">%d%d:%d%d<") do times = times + 1 end
        if minutes >= 10 and (x < 61 or x > 64) then t:expect(false, "line starts at " .. tostring(x) .. " after " .. minutes .. " min") end
        if times > 7 or (minutes >= 10 and times < 2) then t:expect(false, times .. " times on the axis after " .. minutes .. " min") end
      end
      os.time, self.history = clock, keep
      self:uiPress({ elementName = "big" }) -- home page: boost row
      t:assert_eq(self.active.big, "btnBoost", "shared row shows the right control")
      self.link.closed = false
      NL.art.graph({}, "temp") NL.art.graph({ { os.time(), 20, 20, 20, false, false } }, "temp")
      local hero = view("hero", "text")
      t:expect(#hero < 12000 and not hero:find("[#&\n]"), "card is small and escaped")
      setTimeout(function()
        t:assert_eq({ self.unit.state.level, self.boost and self.boost.back }, { 4, 2 }, "demo boost")
        self:uiBoost()
        setTimeout(function()
          t:assert_eq({ self.unit.state.level, self.boost }, { 2, nil }, "demo boost stopped")
          -- other controllers: same facts, other addresses
          local function unit(variant, controller, data, set)
            local m = NL.modelFor({ gateway = 1141, controller = controller or 2763306, variant = variant })
            local function rd(src) return function(_, l, cb) local o = {} for i, a in ipairs(l) do o[i] = src[a] or 0 end cb(o) end end
            local u = NL.Unit.new({ readData = rd(data), readSettings = rd(set) }, m, {}, { change = function() end })
            u:readAll()
            return u.state, m, u
          end
          local s, m = unit(2, nil, { [37] = 1900, [38] = 0, [34] = 400, [33] = 2100, [51] = 4000, [101] = 30, [85] = 6 }, { [135] = 3, [136] = 2100, [153] = 1 })
          t:assert_eq({ m.key, s.supply, s.outside, s.exhaust, s.extract, s.level, s.target, s.filterTotal, s.mode }, { "CTS602 Light", 19.0, 0.0, 4.0, 21.0, 3, 21.0, 30, nil }, "CTS602 Light, 0.00 outside is a temperature")
          s, m = unit(1, 72270, { [28] = 190, [27] = -50, [30] = 20, [29] = 210, [31] = 400, [110] = 12, [79] = 2, [80] = 4 }, { [69] = 2, [37] = 210 })
          t:assert_eq({ m.key, s.supply, s.outside, s.extract, s.level, s.filterDays }, { "CTS400", 19.0, -5.0, 21.0, 2, 12 }, "CTS400 in tenths")
          t:assert_eq({ s.alarms[1].code, s.alarms[2].code, NL.alarmText(m, 18) }, { 49, 18, "Føler T2 afbrudt" }, "CTS400 alarm bits")
          s, m = unit(44, nil, { [34] = 1000, [41] = 2150, [42] = 5210, [43] = 4800 }, { [138] = 3, [139] = 1, [190] = 5000 })
          t:assert_eq({ m.name, s.extract, s.tankTop, s.tankTarget }, { "Compact P", 21.5, 52.1, 50.0 }, "Compact P: other extract sensor, hot water")
          t:assert_eq(NL.modelFor({ gateway = 1040, controller = 1, variant = 1 }), nil, "unknown unit is refused")
          self:uiLeave()
          t:assert_eq({ self.page, next(self.childDevices), self.demo }, { "search", nil, nil }, "demo left without traces")
          page.result(t, 14) t:finish()
        end, 6000)
      end, 6000)
    end, 3000)
  end, 2000)
end
