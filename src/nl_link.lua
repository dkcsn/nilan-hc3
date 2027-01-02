-- nl_link.lua — the UDP connection: session, one request at a time, retries and reconnect.
-- Facts measured on a real gateway: it has only a few sessions, frees them after about 20 s of silence, and lets a session continue after a restart.
NL = NL or {}
local P = NL.nabto
local L = {}
L.__index = L
NL.Link = L
local ANSWER, TRIES = 3000, 3

-- on = { up(identity), down(why), resume(session), log(level, text) }
function L.new(conf, on)
  return setmetatable({ ip = conf.ip, port = conf.port or P.PORT, email = conf.email, id = conf.id, saved = conf.session, on = on, queue = {}, seq = math.random(1000, 30000), fails = 0, gen = 0 }, L)
end
function L:log(level, text) if self.on.log then self.on.log(level, text) end end
function L:open()
  self.gen = self.gen + 1
  if self.sock then pcall(function() self.sock:close() end) end
  self.sock = net.UDPSocket({ timeout = 5000 })
  self.reading = false
end
function L:read()
  if self.reading or self.closed or not self.sock then return end
  self.reading = true
  local gen = self.gen
  local function again() if gen == self.gen then self.reading = false if self.wait then self:read() end end end
  self.sock:receive({
    success = function(d) if gen ~= self.gen then return end self:receive(d) again() end,
    error = function() again() end -- timeout; the request has its own timer
  })
end
function L:receive(d)
  local m = P.parse(d, self.cid)
  local w = self.wait
  if not m or not w or m.kind ~= w.kind or (m.kind == "data" and m.seq ~= w.seq) then return end -- late or foreign packet
  w.accept(m)
end
-- Sends one packet and waits; cb(result) or cb(nil, "timeout")
function L:exchange(kind, build, parse, cb, tries)
  tries = tries or TRIES
  self.seq = self.seq % 60000 + 1
  local w = { kind = kind, seq = self.seq }
  local function finish(...) if self.wait == w then clearTimeout(w.timer) self.wait = nil cb(...) end end
  w.accept = function(m) local r = parse(m) if r ~= nil then finish(r) end end
  w.timer = setTimeout(function()
    if self.wait ~= w then return end
    self.wait = nil
    if tries > 1 then self:exchange(kind, build, parse, cb, tries - 1) else cb(nil, "timeout") end
  end, ANSWER)
  self.wait = w
  self.sock:sendTo(build(w.seq), self.ip, self.port, { success = function() if self.wait == w then self:read() end end, error = function(e) finish(nil, "send") self:log("warning", "UDP: " .. tostring(e)) end })
end

-- Session --------------------------------------------------------------------
function L:start()
  self.closed = false
  self:open()
  local s = self.saved
  self.saved = nil
  if type(s) == "table" and s.ip == self.ip and s.email == self.email and os.time() - (s.at or 0) < 15 then -- restart: keep the session instead of using up another
    self.cid, self.sid = math.tointeger(s.cid), math.tointeger(s.sid)
    if self.cid and self.sid then return self:identify(function() self:connect() end, 1) end
  end
  self:connect()
end
function L:close()
  self.closed, self.ready, self.wait, self.queue = true, false, nil, {}
  self.gen = self.gen + 1
  if self.timer then clearTimeout(self.timer) self.timer = nil end
  if self.sock then pcall(function() self.sock:close() end) self.sock = nil end
end
function L:connect(email)
  if self.closed then return end
  email = email or self.email
  self.cid, self.sid = self.cid or math.random(1, 0xfffffffe), 0
  self:exchange("connect", function() return P.connect(self.cid, email) end, function(m) return m end, function(m)
    if self.closed then return end
    if not m then return self:lost("e_silent") end
    if m.code == 1 and m.sid then
      self.sid, self.email = m.sid, email
      return self:identify(function() self:lost("e_silent") end)
    elseif m.code == 0x8009 then return self:lost("e_busy")
    elseif m.code == 0x8004 then
      if email ~= email:lower() then return self:connect(email:lower()) end -- the address is case sensitive
      return self:lost("e_email")
    end
    self:log("warning", string.format("gateway refused the connection, code %04X", m.code))
    self:lost("e_refused")
  end, 2)
end
function L:identify(fail, tries)
  self:exchange("data", function(seq) return P.ping(self.cid, self.sid, seq) end, function(m) return P.identity(m.body) end, function(id)
    if self.closed then return end
    if not id then return fail() end
    self.ready, self.fails = true, 0
    self:touch()
    self.on.up(id)
    self:next()
  end, tries or 2)
end
function L:touch()
  local now = os.time()
  if now - (self.touched or 0) >= 5 then self.touched = now self.on.resume({ ip = self.ip, email = self.email, cid = self.cid, sid = self.sid, at = now }) end
end
-- Waits long enough for the gateway to free old sessions; a wrong address is not retried
function L:lost(why)
  local q = self.queue
  self.ready, self.queue, self.cid = false, {}, nil
  self.fails = self.fails + 1
  for _, r in ipairs(q) do r.cb(nil, why) end
  if self.closed then return end
  local wait = why ~= "e_email" and math.min(300, 20 * self.fails) or nil
  if wait then self.timer = setTimeout(function() self.timer = nil if not self.closed then self:open() self:connect() end end, wait * 1000) end -- planned first: nothing in down() can stop the next attempt
  self.on.down(why, wait, self.fails)
end

-- Requests -------------------------------------------------------------------
function L:request(build, parse, cb, first)
  if not self.ready then return cb(nil, "e_offline") end
  local r = { build = build, parse = parse, cb = cb }
  if first then table.insert(self.queue, 1, r) else self.queue[#self.queue + 1] = r end
  self:next()
end
function L:next()
  if self.wait or not self.ready then return end
  local r = table.remove(self.queue, 1)
  if not r then return end
  self:exchange("data", function(seq) return r.build(self.cid, self.sid, seq) end, function(m) return r.parse(m.body) end, function(res, e)
    if res == nil then r.cb(nil, "e_silent") return self:lost("e_silent") end
    self:touch()
    r.cb(res)
    self:next()
  end)
end
function L:readData(list, cb) self:request(function(c, s, q) return P.readData(c, s, q, list) end, function(b) return P.dataValues(b, #list) end, cb) end
function L:readSettings(list, cb) self:request(function(c, s, q) return P.readSettings(c, s, q, list) end, function(b) return P.settingValues(b, #list) end, cb) end
function L:write(address, value, cb) self:request(function(c, s, q) return P.write(c, s, q, address, value) end, P.writeResult, cb, true) end
