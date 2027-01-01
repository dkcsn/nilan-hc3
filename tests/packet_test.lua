-- Packets recorded from a real gateway (session ids replaced), so the simulated gateway cannot hide a wrong assumption.
local t = require("flua-test").new()
local P = NL.nabto
local function bin(h) return (h:gsub("%x%x", function(x) return string.char(tonumber(x, 16)) end)) end
local function sealed(h) local d = bin(h) local n = 0 for i = 1, #d do n = n + d:byte(i) end return d .. string.pack(">I2", n & 0xffff) end
function QuickApp:onInit()
  local cid, sid = 0x01020304, 0x05060708
  local ids = "0102030405060708"
  t:assert_eq(P.parse(bin(ids .. "16020001038500183400000800000003"), cid), nil, "receipt is not an answer")
  local a = P.parse(sealed(ids .. "160200010385001e3600000e000a" .. "0000010002" .. "01"), cid)
  t:assert_eq({ a.seq, P.settingValues(a.body, 1)[1] }, { 901, 2 }, "setting: fan level 2")
  a = P.parse(sealed(ids .. "160200010386002036000010000a" .. "00020846047a" .. "0202"), cid)
  t:assert_eq(P.dataValues(a.body, 2), { 2118, 1146 }, "data: 21.18 and 11.46 degrees")
  t:assert_eq(P.dataValues(a.body, 3), nil, "answer to another question is not used")
  t:assert_eq(P.parse(bin(ids .. "160200010386002036000010000a00020846047a02020000"), cid), nil, "damaged packet")
  t:assert_eq(P.parse(sealed(ids .. "160200010386002036000010000a00020846047a0202"), 99), nil, "someone else's packet")
  a = P.parse(sealed(ids .. "160200010387001a3600000a000a" .. "6301"), cid)
  t:assert_eq(P.writeResult(a.body), false, "refused write")
  local function hex(s) return (s:gsub(".", function(c) return string.format("%02x", c:byte()) end)) end
  t:assert_eq(hex(P.connect(cid, "a@b.cd")), "0102030400000000830200000000002c35000011000000000000000000000000a03f00000b016140622e6364", "connect packet")
  t:assert_eq(hex(P.ping(cid, 5, 7)), "0102030400000005160200000007002136000011000a0000001170696e67020261", "ping packet")
  t:finish()
end
