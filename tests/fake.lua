-- A gateway in memory: replaces net.UDPSocket. Behaves like the real one: receipt first, few sessions, sessions forgotten after 20 s.
local F = { ip = "192.0.2.10", id = "123456789012.remote.lscontrol.dk", email = "Owner@example.com", sessions = {}, max = 5, writes = {}, slow = 0.02, log = {}, arp = {}, controller = 2763306, variant = 13 }
F.data = { [34] = 2119, [35] = 1147, [38] = 2030, [39] = 594, [41] = -4000, [46] = 2498, [52] = 3676, [53] = 478, [65] = 19, [86] = 7, [99] = 2, [100] = 2, [102] = 90, [190] = 1, [245] = 2 }
F.set = { [138] = 3, [139] = 2, [140] = 2200, [159] = 2, [281] = 1 }
local function sum(s) local n = 0 for i = 1, #s do n = n + s:byte(i) end return n & 0xffff end
local function reply(cid, sid, seq, body)
  local p = string.pack(">I4I4BBBBI2I2", cid, sid, 0x16, 2, 0, 0, seq, 16 + 6 + #body + 2) .. "\x36\0" .. string.pack(">I2", 6 + #body + 2) .. "\0\x0A" .. body
  return p .. string.pack(">I2", sum(p))
end
local function receipt(cid, sid, seq) return string.pack(">I4I4BBBBI2I2", cid, sid, 0x16, 2, 0, 1, seq, 24) .. "\x34\0\0\8\0\0\0\3" end
local function live() local n = 0 for c, s in pairs(F.sessions) do if os.time() - s.at > 20 then F.sessions[c] = nil else n = n + 1 end end return n end
function F.handle(d, out) -- out(bytes, delay)
  if d:sub(1, 4) == "\0\0\0\1" then out("\0\x80\0\1" .. ("\0"):rep(15) .. F.id .. "\0" .. ("\0"):rep(60), F.slow) return end
  local cid, sid = string.unpack(">I4I4", d)
  local kind, seq = d:byte(9), (string.unpack(">I2", d, 13))
  if kind == 0x83 then
    local mail = d:sub(17 + 17 + 5)
    F.log[#F.log + 1] = "connect"
    local function answer(code, s) out(string.pack(">I4I4BBBBI2I2I4I2I2I4", cid, 0, 0x83, 2, 0, 0, seq, 28, 0, 0, code, s or 0), F.slow) end
    if mail ~= F.email then return answer(0x8004) end
    if live() >= F.max then return answer(0x8009) end
    F.nextSid = (F.nextSid or 7000) + 1
    F.sessions[cid] = { sid = F.nextSid, at = os.time() }
    return answer(1, F.nextSid)
  end
  live()
  local s = F.sessions[cid]
  if not s or s.sid ~= sid then return end
  s.at = os.time()
  assert(string.unpack(">I2", d, #d - 1) == sum(d:sub(1, -3)), "checksum")
  local c = d:sub(23)
  local op, body = c:byte(4)
  if c:sub(5, 8) == "ping" then body = "pong" .. string.pack(">I4I4I4I4I4", 0, 1141, 0, F.controller, F.variant) .. F.email
  elseif op == 0x2D or op == 0x2A then
    local n, o = string.unpack(">I2", c, 5), {}
    for i = 1, n do local a = op == 0x2D and string.unpack(">I4", c, 7 + (i - 1) * 5 + 1) or string.unpack(">I2", c, 7 + (i - 1) * 3 + 1) o[i] = string.pack(">i2", (op == 0x2D and F.data or F.set)[a] or 0) end
    body = (op == 0x2A and "\0" or "") .. string.pack(">I2", n) .. table.concat(o) .. "\1\2\3"
  elseif op == 0x2B then
    local a, v = string.unpack(">I4I2", c, 8)
    F.writes[#F.writes + 1] = { a, v }
    if F.refuse then body = "\x63\1" F.refuse = F.refuse > 1 and F.refuse - 1 or nil
    else
      body = "\0\1"
      if a == 71 then F.data[65] = 0 F.data[102] = 90 elseif not F.ignore then F.set[a] = v end
    end
  end
  if F.drop and F.drop > 0 then F.drop = F.drop - 1 return end
  out(receipt(cid, sid, seq), F.slow)
  out(reply(cid, sid, seq, body), F.late or F.slow * 2)
end
function F.install()
  net.UDPSocket = function()
    local s, inbox, waiting = {}, {}, nil
    local function push(d) if s.closed then return end if waiting then local w = waiting waiting = nil w.success(d, F.ip, 5570) else inbox[#inbox + 1] = d end end
    function s:sendTo(d, ip, port, cb)
      F.sent = (F.sent or 0) + 1
      setTimeout(function() cb.success(#d) end, 1)
      local hit = ip == F.ip or (ip == "255.255.255.255" and F.broadcast ~= false)
      if hit and not F.silent then F.handle(d, function(r, delay) setTimeout(function() push(r) end, delay * 1000) end) end
    end
    function s:receive(cb)
      if #inbox > 0 then return setTimeout(function() cb.success(table.remove(inbox, 1), F.ip, 5570) end, 1) end
      waiting = cb
      setTimeout(function() if waiting == cb then waiting = nil if not s.closed then cb.error("timeout") end end end, 5000)
    end
    function s:close() s.closed = true end
    return s
  end
  local get, post = api.get, api.post
  api.get = function(p, ...) if p == "/users" then return { { id = 2, email = "Owner@example.com" }, { id = 3, email = "" }, { id = 4, email = "other@example.com" } }, 200 end return get(p, ...) end
  api.post = function(p, ...) if p == "/networkDiscovery/arp" then return F.arp, 200 end return post(p, ...) end
end
return F
