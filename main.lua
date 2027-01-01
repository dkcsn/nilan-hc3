--%%name:Nilan
--%%type:com.fibaro.deviceController
--%%manufacturer:Nilan
--%%model:HC3 integration
--%%description:Nilan ventilation on HC3 through the local Nilan gateway: guided setup, dashboard, child devices and an API for scenes and QuickApps
--%%uid:d2a20177-0925-4728-99c5-d2f6d9c9889d
--%%var:email=""
--%%var:gateway=""
--%%useUiView:false
--%%file:src/nl_nabto.lua,nl_nabto
--%%file:src/nl_link.lua,nl_link
--%%file:src/nl_discovery.lua,nl_discovery
--%%file:src/nl_models.lua,nl_models
--%%file:src/nl_i18n.lua,nl_i18n
--%%file:src/nl_unit.lua,nl_unit
--%%file:src/nl_history.lua,nl_history
--%%file:src/nl_demo.lua,nl_demo
--%%file:src/nl_logo.lua,nl_logo
--%%file:src/nl_art.lua,nl_art
--%%file:src/nl_children.lua,nl_children
--%%file:src/nl_api.lua,nl_api
--%%file:src/nl_onboarding.lua,nl_onboarding
--%%file:src/nl_view.lua,nl_view
--%%file:src/nl_ui.lua,nl_ui
--%%u:{label="hero",text="Nilan"}
--%%u:{{switch="tabHome",text="Control",value="false",visible=false,onReleased="uiTab"},{switch="tabTrend",text="Graph",value="false",visible=false,onReleased="uiTab"},{switch="tabCare",text="Filter",value="false",visible=false,onReleased="uiTab"},{switch="tabSetup",text="Settings",value="false",visible=false,onReleased="uiTab"}}
--%%u:{label="card",text=" ",visible=false}
--%%u:{{switch="b1",text="1",value="false",visible=false,onReleased="uiPress"},{switch="b2",text="2",value="false",visible=false,onReleased="uiPress"},{switch="b3",text="3",value="false",visible=false,onReleased="uiPress"},{switch="b4",text="4",value="false",visible=false,onReleased="uiPress"}}
--%%u:{select="sel1",text="Choose",visible=false,onToggled="uiPress",options={}}
--%%u:{button="big",text="OK",visible=false,onReleased="uiPress"}
--%%u:{{button="r1",text="-",visible=false,onReleased="uiPress"},{button="r2",text="+",visible=false,onReleased="uiPress"}}
--%%u:{select="sel2",text="Choose",visible=false,onToggled="uiPress",options={}}
--%%u:{select="sel3",text="Choose",visible=false,onToggled="uiPress",options={}}
--%%u:{multi="multi",text="Devices",visible=false,onToggled="uiPress",options={}}
--%%u:{button="last",text="Change gateway",visible=false,onReleased="uiPress"}
--%%u:{label="msg",text=" ",visible=false}
--%%u:{label="info",text=" ",visible=false}

-- main.lua — start-up and wiring. The work is done in the nl_* files.
NL.VERSION = "1.0.3"
local POLL = 15 -- seconds. The gateway forgets a connection after about 20 s of silence, so this also keeps it open.

local function defaults() local w = {} for _, c in ipairs(NL.CHILDREN) do if c.on then w[c.key] = true end end return w end
function QuickApp:onInit()
  math.randomseed(os.time() + self.id)
  self.page, self.tab, self.graph, self.found, self.emails = "search", "home", "temp", {}, {}
  NL.lang = NL.langFrom(self:internalStorageGet("lang") or (api.get("/settings/info") or {}).defaultLanguage)
  self.subs = self:internalStorageGet("subs") or {}
  self.seen = self:internalStorageGet("seen") or {}
  self.wanted = self:internalStorageGet("wanted") or defaults()
  self.events = self:internalStorageGet("events") ~= false
  self.boostMinutes = math.tointeger(tonumber(self:internalStorageGet("boostMinutes"))) or 30
  local b = self:internalStorageGet("boost")
  if type(b) == "table" and b["until"] then self.boost = { ["until"] = b["until"], back = math.tointeger(b.back) or 2 } end
  self:loadHistory()
  self:loadChildren()
  self:installIcon()
  local conf = self:internalStorageGet("gateway")
  if type(conf) == "table" and conf.ip and conf.email then self:openGateway(conf)
  elseif self:internalStorageGet("demo") then self:startDemo()
  else self:search() end
end

function QuickApp:disconnect()
  if self.link then self.link:close() self.link = nil end
  if self.poller then clearInterval(self.poller) self.poller = nil end
  if self.tempTimer then clearTimeout(self.tempTimer) self.tempTimer = nil end
  self.searching, self.unit, self.online, self.pending, self.confirm = nil, nil, false, nil, nil
end

-- conf = { ip, id, email }. first = from the setup pages: remembered only when it works.
function QuickApp:openGateway(conf, first)
  self:disconnect()
  self.page, self.bad, self.conf = "connecting", nil, conf
  self:say("")
  self:render()
  local link
  link = NL.Link.new({ ip = conf.ip, email = conf.email, id = conf.id, session = not first and self:internalStorageGet("session") or nil }, {
    up = function(id)
      if self.link ~= link then return end
      conf.email = link.email
      self:onUp(id, first and function() self:internalStorageSet("gateway", conf, true) end)
      first = nil
    end,
    down = function(why, wait, fails) if self.link == link then self:onDown(why, wait, fails, first) end end,
    resume = function(s) self:internalStorageSet("session", s, true) end,
    log = function(level, m) self[level](self, m) end
  })
  self.link = link
  link:start()
end

function QuickApp:onUp(id, works)
  local model = NL.modelFor(id)
  if not model then
    self:disconnect()
    local what = table.concat({ id.gateway, id.controller, id.variant }, "/")
    self:warning("unsupported model", what)
    self.page = #self.found > 0 and "email" or "nogateway"
    self:render()
    return self:say(NL.t("e_model", what), true)
  end
  if works then works() end
  local link, back = self.link, self.unit ~= nil
  if not self.unit or self.unit.model.name ~= model.name then
    self.unit = NL.Unit.new(link, model, id, { change = function(u) if self.unit == u then self:onChange() end end })
  end
  self.unit.reading = false
  self.unit:readAll(function(ok)
    if not ok or self.link ~= link then return end
    if self.page ~= "main" then
      self.page = "main"
      self:say(NL.t("connected", "Nilan " .. model.name))
      self:syncChildren()
      if self.events and not self.demo then self:ensureEvents() end
      self:debug("connected:", model.name, "(" .. model.key .. ")")
    end
    if back and self.wasOffline then self:say("") self:emit("online") end
    self.wasOffline = nil
    self:onChange()
  end)
  if self.poller then clearInterval(self.poller) end
  self.poller = setInterval(function() if self.link and self.link.ready ~= false then self:refreshStatus() self:checkBoost() end end, POLL * 1000)
end

function QuickApp:onDown(why, wait, fails, first)
  local was = self.online
  self.online, self.why = false, why
  if self.poller then clearInterval(self.poller) self.poller = nil end
  if first and why == "e_email" then self:disconnect() return self:showEmail("e_email") end
  self.bad = why
  if was or fails == 1 then self:warning(NL.t(why)) end
  if self.unit and not self.wasOffline and fails >= 2 then self.wasOffline = true self:emit("offline") end -- a single lost answer is not an event
  self:say(NL.t(why) .. (wait and " " .. NL.t("e_retry", wait) or ""), true)
  if self.unit then self:updateChildren() self:publish() end
  self:render()
  if fails >= 3 and fails % 3 == 0 and self.conf and self.conf.id and self.conf.id:find("remote", 1, true) then -- new IP address from the router?
    local conf = self.conf
    NL.discover(conf.id, function(list)
      for _, g in ipairs(list) do
        if g.id == conf.id and g.ip and g.ip ~= conf.ip and self.conf == conf and self.link and not self.online then
          self:debug("the gateway has a new address")
          conf.ip, self.link.ip = g.ip, g.ip
          if not first then self:internalStorageSet("gateway", conf, true) end
        end
      end
    end)
  end
end

function QuickApp:onChange()
  if self.page ~= "main" then return end
  self.online = true
  local s = self.unit.state
  self:sample(s)
  self:track(s)
  self:updateChildren()
  local text = NL.t("a_" .. s.activity) .. (s.level and " · " .. math.floor(s.level) or "") .. (s.extract and " · " .. NL.num(s.extract) .. "°" or "")
  if self.properties.log ~= text then self:updateProperty("log", text) end
  self:publish()
  self:render()
end

function QuickApp:forget() -- child devices stay, so scenes keep working with the next gateway
  self:disconnect()
  self:internalStorageSet("gateway", {}, true)
  self:internalStorageSet("session", {}, true)
  self:search()
end
function QuickApp:uiDemo() self:startDemo() end
function QuickApp:startDemo()
  self:disconnect()
  self.demo, self.page, self.tab = true, "connecting", "home"
  self:internalStorageSet("demo", true)
  self.history = NL.demo.history()
  self:useMap("demoChildren")
  self:say("")
  local link
  link = NL.demo.link({ up = function(id) if self.link == link then self:onUp(id) end end })
  self.link = link
  link:start()
  self:render()
end
function QuickApp:leaveDemo()
  self:disconnect()
  self.demo, self.boost = nil, nil
  self:internalStorageSet("demo", false)
  self:internalStorageSet("boost", {})
  self:dropChildren()
  self:useMap("children")
  self.seen = {}
  self:internalStorageSet("seen", {})
  self.wanted = self:internalStorageGet("wanted") or defaults()
  self:loadHistory()
  self:search()
end
