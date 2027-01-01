-- nl_nabto.lua — packet format of the Nilan gateway's local UDP protocol (Micro Nabto). Pure functions, no network.
NL = NL or {}
local P = {}
NL.nabto = P
local CONNECT, DATA = 0x83, 0x16
P.PORT = 5570

function P.discovery(id) return "\0\0\0\1" .. ("\0"):rep(8) .. (id or "*") .. "\0" end
-- returns the gateway id, e.g. 123456789012.remote.lscontrol.dk
function P.parseDiscovery(d)
  if type(d) ~= "string" or #d < 21 or d:sub(1, 4) ~= "\0\x80\0\1" then return end
  local id = d:sub(20):match("^[%w%.%-_]+")
  if id and id:find("remote.lscontrol.dk", 1, true) then return id end
end

local function sum(s) local n = 0 for i = 1, #s do n = n + s:byte(i) end return n & 0xffff end
local function packet(cid, sid, kind, seq, payload, check)
  local p = string.pack(">I4I4BBBBI2I2", cid, sid, kind, 2, 0, 0, seq, 16 + #payload + (check and 2 or 0)) .. payload
  return check and p .. string.pack(">I2", sum(p)) or p
end
function P.connect(cid, email)
  local ipx = "\x35\0\0\x11" .. ("\0"):rep(12) .. "\xA0"
  return packet(cid, 0, CONNECT, 0, ipx .. "\x3F\0" .. string.pack(">I2", 5 + #email) .. "\1" .. email)
end
local function command(cid, sid, seq, c) return packet(cid, sid, DATA, seq, "\x36\0" .. string.pack(">I2", #c + 9) .. "\0\x0A" .. c .. "\2", true) end
function P.ping(cid, sid, seq) return command(cid, sid, seq, "\0\0\0\x11ping") end
function P.readData(cid, sid, seq, list)
  local o = { "\0\0\0\x2D", string.pack(">I2", #list) }
  for _, a in ipairs(list) do o[#o + 1] = string.pack(">BI4", 0, a) end
  return command(cid, sid, seq, table.concat(o) .. "\1")
end
function P.readSettings(cid, sid, seq, list)
  local o = { "\0\0\0\x2A", string.pack(">I2", #list) }
  for _, a in ipairs(list) do o[#o + 1] = string.pack(">BI2", 0, a) end
  return command(cid, sid, seq, table.concat(o) .. "\1")
end
function P.write(cid, sid, seq, address, value) return command(cid, sid, seq, "\0\0\0\x2B\0\1\0" .. string.pack(">I4I2", address, value & 0xffff) .. "\1") end

-- The gateway first sends a receipt (payload type 0x34, without checksum) and then the answer (type 0x36). Only the answer is of interest.
-- { kind="connect", code=0x0001|0x8004|0x8009, sid } or { kind="data", seq, body }; nil = not for us or damaged
function P.parse(d, cid)
  if type(d) ~= "string" or #d < 24 or string.unpack(">I4", d) ~= cid then return end
  local kind = d:byte(9)
  if kind == CONNECT then
    return { kind = "connect", code = (string.unpack(">I2", d, 23)), sid = #d >= 28 and string.unpack(">I4", d, 25) or nil }
  elseif kind == DATA and d:byte(17) == 0x36 then
    local len = string.unpack(">I2", d, 19)
    if len < 8 or #d ~= 16 + len or string.unpack(">I2", d, #d - 1) ~= sum(d:sub(1, -3)) then return end
    return { kind = "data", seq = (string.unpack(">I2", d, 13)), body = d:sub(23, 14 + len) }
  end
end
-- The body ends with padding, so only the announced number of values is read.
local function values(body, count, at)
  if #body < at + 1 + 2 * count or string.unpack(">I2", body, at) ~= count then return end
  local o = {}
  for i = 1, count do o[i] = string.unpack(">i2", body, at + 2 * i) end
  return o
end
function P.dataValues(body, count) return values(body, count, 1) end
function P.settingValues(body, count) if body:byte(1) == 0 then return values(body, count, 2) end end
-- true = accepted, false = refused
function P.writeResult(body) return body:byte(1) == 0 end
-- The rest of this answer contains the owner's e-mail address: it is never stored or logged.
function P.identity(body)
  if #body < 24 or body:sub(1, 4) ~= "pong" then return end
  local a = { string.unpack(">I4I4I4I4I4", body, 5) }
  return { gateway = a[2], controller = a[4], variant = a[5] }
end
