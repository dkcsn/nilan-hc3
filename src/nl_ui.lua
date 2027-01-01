-- nl_ui.lua — draws the pages and handles buttons. Only changed values are sent to HC3.
NL = NL or {}
local PAGES = {
  search = { "language", "btnDemo" },
  nogateway = { "language", "btnSearch", "btnDemo" },
  email = { "language", "email", "btnConnect", "btnSearch", "btnDemo" },
  connecting = { "btnBack" },
  tabs = { "tabHome", "tabTrend", "tabCare", "tabSetup" },
  home = { "level1", "level2", "level3", "level4", "btnBoost", "tempDown", "tempUp", "mode" },
  trend = { "graph" },
  care = { "interval", "btnFilter", "btnClear" },
  setup = { "language", "devices", "boostLen", "btnReheat", "btnEvents", "btnLeave", "info" }
}
-- Hiding an element on HC3 leaves the empty frame around its row. build.sh therefore names the frames "row_<first element>", and render() hides those too.
-- Pages share a few rows ("slots") to keep the layout short. Control -> slot; what is not listed has its own row.
local SLOT = { level1 = "b1", level2 = "b2", level3 = "b3", level4 = "b4", mode = "sel1", graph = "sel1", interval = "sel1", email = "sel1", boostLen = "sel2", gateway = "sel3", devices = "multi",
  btnConnect = "big", btnBoost = "big", btnFilter = "big", btnBack = "big", btnSearch = "r1", tempDown = "r1", btnReheat = "r1", btnClear = "r1", btnDemo = "r2", tempUp = "r2", btnEvents = "r2", btnLeave = "last" }
local ROWS = { "tabHome", "tabTrend", "tabCare", "tabSetup", "card", "b1", "b2", "b3", "b4", "sel1", "big", "r1", "r2", "sel2", "sel3", "multi", "last", "info" }
local FRAME = { tabTrend = "tabHome", tabCare = "tabHome", tabSetup = "tabHome", b2 = "b1", b3 = "b1", b4 = "b1", r2 = "r1" }
function QuickApp:slot(id) if id == "language" then return self.page == "main" and "sel1" or "sel2" end return SLOT[id] or id end
local BOOST = { "15", "30", "60", "120", "240" }

local function same(a, b)
  if type(a) ~= "table" or type(b) ~= "table" then return a == b end
  return json.encode(a) == json.encode(b)
end
function QuickApp:put(id, prop, v)
  self.view = self.view or {}
  id = self:slot(id)
  local k = id .. "." .. prop
  if self.view[k] ~= nil and same(self.view[k], v) then return end
  self.view[k] = v
  self:updateView(id, prop, v)
end
-- The chosen button gets another colour; its text and size stay the same. HC3 shows "color" as the button's background.
-- This tone is readable with the dark text of the light theme and the light text of the dark theme.
local CHOSEN = "#0f8a7e"
function QuickApp:mark(id, on) self:put(id, "color", on and CHOSEN or "") end
function QuickApp:say(text, bad)
  local function line(v)
    self:put("msg", "text", v == "" and " " or v)
    self:put("msg", "visible", v ~= "")
    self:put("row_msg", "visible", v ~= "")
  end
  line((bad and text ~= "" and "⚠️ " or "") .. text)
  if self.sayTimer then clearTimeout(self.sayTimer) self.sayTimer = nil end
  if text ~= "" and not bad and self.page == "main" then self.sayTimer = setTimeout(function() self.sayTimer = nil line("") end, 8000) end
end
local function opts(list) local o = {} for i, v in ipairs(list) do o[i] = { type = "option", text = v[2], value = v[1] } end return json.util.InitArray(o) end
function QuickApp:select(id, label, options, value)
  self:put(id, "text", label)
  self:put(id, "options", options)
  self:put(id, "selectedItem", tostring(value or ""))
end

-- One line that says what matters most right now
function QuickApp:headline()
  local t, s = NL.t, self.unit.state
  if not self.online then return t(self.why or "e_silent"), true end
  for _, a in ipairs(s.alarms or {}) do if a.kind == "alarm" then return NL.alarmText(self.unit.model, a.code), true end end
  if s.reason and s.reason ~= "normal" and s.levelSupply and s.level and s.levelSupply ~= s.level then return t("r_" .. s.reason), "amber" end -- the unit overrules the chosen level
  if self.boost then return t("boost_on", self:boostLeft()) end
  if s.filter then return t("filter_now"), "amber" end
  local parts = {}
  if s.mode then parts[1] = t("mode") .. ": " .. t("m_" .. s.mode) end
  if s.room then parts[#parts + 1] = t("room") .. " " .. NL.num(s.room) .. "°" end
  return #parts > 0 and table.concat(parts, " · ") or self.unit.model.key
end

function QuickApp:render()
  local t, show = NL.t, {}
  local function add(p) for _, id in ipairs(PAGES[p]) do show[id] = true end end
  if self.page == "main" and self.unit then add("tabs") add(self.tab) else add(PAGES[self.page] and self.page or "search") end
  if show.language then self:select("language", "🌐 " .. t("language"), opts(NL.LANGS), NL.lang) end
  if show.btnDemo then self:put("btnDemo", "text", "▶️ " .. t("demo")) end
  if show.btnSearch then self:put("btnSearch", "text", "🔍 " .. t("again")) end
  if self.page == "search" then self:put("hero", "text", NL.art.steps(1, t("searching"), t("searching_sub"), true))
  elseif self.page == "nogateway" then self:put("hero", "text", NL.art.steps(1, t("notfound"), t("notfound_sub"), false, true))
  elseif self.page == "email" then
    self:put("hero", "text", NL.art.steps(2, t("found"), t("found_sub"), false, self.bad ~= nil))
    if #self.emails == 0 then show.email, show.btnConnect = nil, nil
    else self:select("email", "✉️ " .. t("pick_email"), json.util.InitArray(self.emails), self.email) end
    self:put("btnConnect", "text", "🔗 " .. t("connect"))
    if #self.found > 1 then
      show.gateway = true
      local o = {}
      for i, g in ipairs(self.found) do o[i] = { g.id, g.ip .. " (" .. g.id:match("^[^%.]+") .. ")" } end
      self:select("gateway", "📡 " .. t("gateway"), opts(o), self.gateway and self.gateway.id)
    end
  elseif self.page == "connecting" then
    self:put("hero", "text", NL.art.steps(3, t("connecting"), t("connecting_sub"), true, self.bad ~= nil))
    self:put("btnBack", "text", "◀ " .. t("back"))
  elseif self.unit then self:renderMain(show, t) end
  self.active = {} -- slot -> the control it is right now
  for id, on in pairs(show) do if on then self.active[self:slot(id)] = id end end
  local frames = {}
  for _, row in ipairs(ROWS) do
    local on = self.active[row] ~= nil
    self:put(row, "visible", on)
    frames[FRAME[row] or row] = frames[FRAME[row] or row] or on
  end
  for first, on in pairs(frames) do self:put("row_" .. first, "visible", on) end
end

function QuickApp:renderMain(show, t)
  local s, m = self.unit.state, self.unit.model
  local sub, warn = self:headline()
  self:put("hero", "text", NL.art.hero(s, { name = "Nilan " .. m.name, sub = sub, warn = warn, pending = self.pending, demo = self.demo, offline = not self.online }))
  for _, p in ipairs({ { "tabHome", "home" }, { "tabTrend", "trend" }, { "tabCare", "care" }, { "tabSetup", "setup" } }) do self:put(p[1], "text", t("tab_" .. p[2])) self:mark(p[1], self.tab == p[2]) end
  if self.tab == "home" then
    for i = 1, 4 do self:put("level" .. i, "text", t("step", i)) self:mark("level" .. i, s.level == i and not self.boost) end
    self:put("btnBoost", "text", "💨 " .. (self.boost and t("boost_stop", self:boostLeft()) or t("boost", self.boostMinutes)))
    self:put("tempDown", "text", "➖ " .. t("target"))
    self:put("tempUp", "text", "➕ " .. t("target"))
    if s.mode then
      local o = {}
      for i, k in ipairs({ "auto", "heat", "cool" }) do o[i] = { k, t("mode") .. ": " .. t("m_" .. k) } end
      self:select("mode", "⚙️ " .. t("mode"), opts(o), s.mode)
    else show.mode = nil end
  elseif self.tab == "trend" then
    show.card = true
    self:put("card", "text", NL.art.graph(self.history, self.graph))
    local o = { { "temp", t("graph") .. ": " .. t("temperatures") }, { "humidity", t("graph") .. ": " .. t("humidity") } }
    if s.co2 then o[3] = { "co2", t("graph") .. ": " .. t("co2") } end
    self:select("graph", "📈 " .. t("graph"), opts(o), self.graph)
  elseif self.tab == "care" then
    show.card = true
    self:put("card", "text", NL.art.care(s, m))
    if m.filterChoice then
      local o = {}
      for i, d in ipairs(NL.FILTER) do o[i] = { d, t("filter_every") .. " " .. d .. " " .. t("days") } end
      self:select("interval", "📅 " .. t("filter_every"), opts(o), NL.FILTER[s.filterType] or "")
    else show.interval = nil end
    self:put("btnFilter", "text", "✅ " .. t(self.confirm == "filter" and "confirm" or "filter_done"))
    self:put("btnClear", "text", "🔕 " .. t(self.confirm == "clear" and "confirm" or "clear_alarm"))
    show.btnClear = s.problem and not m.alarmBits
  else
    local o, sel = {}, {}
    for i, c in ipairs(self:childChoices()) do o[i] = { c.key, t("d_" .. c.key) } if self.wanted[c.key] then sel[#sel + 1] = c.key end end
    self:put("devices", "text", "📱 " .. t("devices"))
    self:put("devices", "options", opts(o))
    self:put("devices", "selectedItems", json.util.InitArray(sel))
    local b = {}
    for i, k in ipairs(BOOST) do b[i] = { k, t("boost_len") .. ": " .. k .. " " .. t("minutes") } end
    self:select("boostLen", "💨 " .. t("boost_len"), opts(b), self.boostMinutes)
    if s.reheat == nil then show.btnReheat = nil else self:put("btnReheat", "text", "♨️ " .. t(s.reheat and "reheat_on" or "reheat_off")) end
    self:put("btnEvents", "text", "⚡ " .. t(self.events and "ev_on" or "ev_off"))
    self:put("btnLeave", "text", "🚪 " .. t(self.confirm == "leave" and "confirm" or self.demo and "demo_exit" or "disconnect"))
    self:put("info", "text", t("api_info") .. " " .. self.id .. " · v" .. NL.VERSION)
  end
end

-- Callbacks ------------------------------------------------------------------
local function one(e) local v = e.values and e.values[1] if type(v) == "table" then v = v[1] end return v end
local function many(e) -- HC3 sends a list or a comma separated string, depending on client
  local v, out = e.values or {}, {}
  if type(v[1]) == "table" then v = v[1] end
  for _, x in ipairs(v) do for p in tostring(x):gmatch("[^,]+") do out[#out + 1] = p end end
  return out
end
-- First tap asks, second tap within 6 seconds does it
function QuickApp:twoTaps(what, fn)
  if self.confirm ~= what then
    self.confirm = what
    setTimeout(function() if self.confirm == what then self.confirm = nil self:render() end end, 6000)
    return self:render()
  end
  self.confirm = nil
  fn()
end
-- All shared rows end here: find the control the row is showing and call its handler
local HANDLER = { language = "uiLanguage", email = "uiEmail", gateway = "uiGateway", mode = "uiMode", graph = "uiGraph", interval = "uiInterval", boostLen = "uiBoostLen", devices = "uiDevices", level1 = "uiLevel", level2 = "uiLevel", level3 = "uiLevel", level4 = "uiLevel", btnBoost = "uiBoost", tempDown = "uiTemp", tempUp = "uiTemp",
  btnConnect = "uiConnect", btnBack = "uiBack", btnSearch = "uiSearch", btnDemo = "uiDemo", btnFilter = "uiFilter", btnClear = "uiClear", btnReheat = "uiReheat", btnEvents = "uiEvents", btnLeave = "uiLeave" }
function QuickApp:uiPress(e)
  local id = (self.active or {})[e.elementName]
  if id and HANDLER[id] then self[HANDLER[id]](self, { elementName = id, values = e.values }) end
end
function QuickApp:uiLanguage(e)
  NL.lang = NL.langFrom(one(e))
  self:internalStorageSet("lang", NL.lang)
  self:say(self.page == "email" and NL.t(self.bad or "email_hint") or self.page == "nogateway" and NL.t("notfound_hint") or "", self.page == "email" and self.bad ~= nil)
  self:render()
end
function QuickApp:uiTab(e) self.tab = ({ tabHome = "home", tabTrend = "trend", tabCare = "care", tabSetup = "setup" })[e.elementName] or "home" self.confirm = nil self:render() end
function QuickApp:uiLevel(e) self:setLevel(tostring(e.elementName):match("%d")) end
function QuickApp:uiBoost() if self.boost then self:stopBoost() else self:startBoost() end end
-- Several quick taps become one command
function QuickApp:uiTemp(e)
  if not self.online then return self:result("setTemperature", false, "e_offline") end
  local now = self.pending or self.unit.state.target
  if not now then return end
  self.pending = math.max(5, math.min(30, now + (e.elementName == "tempUp" and 0.5 or -0.5)))
  if self.tempTimer then clearTimeout(self.tempTimer) end
  self.tempTimer = setTimeout(function() self.tempTimer = nil if self.pending then self:setTemperature(self.pending) end end, 1500)
  self:render()
end
function QuickApp:uiMode(e) self:setMode(one(e)) end
function QuickApp:uiGraph(e) self.graph = one(e) self:render() end
function QuickApp:uiInterval(e) self:setFilterInterval(one(e)) end
function QuickApp:uiFilter() self:twoTaps("filter", function() self:resetFilter() end) end
function QuickApp:uiClear() self:twoTaps("clear", function() for _, a in ipairs(self.unit.state.alarms or {}) do if a.kind == "alarm" then return self:clearAlarm(a.code) end end self:render() end) end
function QuickApp:uiReheat() self:setReheat(not self.unit.state.reheat) end
function QuickApp:uiBoostLen(e) self.boostMinutes = math.tointeger(tonumber(one(e))) or 30 self:internalStorageSet("boostMinutes", self.boostMinutes) self:render() end
function QuickApp:uiDevices(e)
  self.wanted = {}
  for _, k in ipairs(many(e)) do self.wanted[k] = true end
  if not self.demo then self:internalStorageSet("wanted", self.wanted) end
  self:syncChildren()
  self:render()
end
function QuickApp:uiEvents()
  self.events = not self.events
  self:internalStorageSet("events", self.events)
  if self.events then self:ensureEvents() end
  self:render()
end
function QuickApp:uiLeave()
  if self.demo then return self:leaveDemo() end
  self:twoTaps("leave", function() self:forget() end)
end
