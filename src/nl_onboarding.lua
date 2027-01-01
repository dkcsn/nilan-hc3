-- nl_onboarding.lua — find the gateway -> choose the e-mail -> ready. Nothing to type unless the address is unknown to HC3.
NL = NL or {}
local function trim(s) return (tostring(s or ""):gsub("^[ \t\r\n]+", ""):gsub("[ \t\r\n]+$", "")) end

-- Addresses already known to this HC3, plus the "email" variable. Capital letters are kept: the gateway is case sensitive.
function QuickApp:emailOptions()
  local out, seen = {}, {}
  local function add(e)
    e = trim(e)
    if e:match("^[^ @]+@[^ @]+%.[^ @]+$") and not seen[e] then seen[e] = true out[#out + 1] = { type = "option", text = e, value = e } end
  end
  add(self:getVariable("email"))
  for _, u in ipairs(api.get("/users") or {}) do add(u.email) end
  return out
end
function QuickApp:search()
  self:disconnect()
  self.page, self.found, self.bad = "search", {}, nil
  self:say("")
  self:render()
  local turn = {}
  self.searching = turn
  local manual = trim(self:getVariable("gateway"))
  if manual:match("^%d+%.%d+%.%d+%.%d+$") then -- typed by hand: no search needed
    self.found = { { id = manual, ip = manual } }
    return setTimeout(function() if self.searching == turn then self:showEmail() end end, 300)
  end
  NL.discover(nil, function(list)
    if self.searching ~= turn then return end
    for _, g in ipairs(list) do if g.ip then self.found[#self.found + 1] = g end end
    if #self.found > 0 then return self:showEmail() end
    self.page = "nogateway"
    self:say(NL.t("notfound_hint"))
    self:render()
  end, function(level, m) self[level](self, m) end)
end
function QuickApp:showEmail(err)
  self.searching = nil
  self.page, self.bad = "email", err
  self.emails = self:emailOptions()
  local known = false
  for _, o in ipairs(self.emails) do known = known or o.value == self.email end
  if not known then self.email = self.emails[1] and self.emails[1].value or nil end
  local ok = false
  for _, g in ipairs(self.found) do ok = ok or g.id == (self.gateway or {}).id end
  if not ok then self.gateway = self.found[1] end
  self:say(NL.t(err or "email_hint"), err ~= nil)
  self:render()
end
function QuickApp:uiEmail(e) self.email = e.values[1] self:render() end
function QuickApp:uiGateway(e) for _, g in ipairs(self.found) do if g.id == e.values[1] then self.gateway = g end end self:render() end
function QuickApp:uiSearch() self:search() end
function QuickApp:uiConnect()
  if self.page ~= "email" then return end
  if not self.email or not self.gateway then return self:say(NL.t("email_hint"), true) end
  self:openGateway({ ip = self.gateway.ip, id = self.gateway.id, email = self.email }, true)
end
function QuickApp:uiBack() -- stop waiting for a gateway that does not answer
  self:disconnect()
  if #(self.found or {}) == 0 then self:search() else self:showEmail() end
end
