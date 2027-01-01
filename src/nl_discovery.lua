-- nl_discovery.lua — finds Nilan gateways on the network: broadcast first, then the ARP list of HC3.
NL = NL or {}
local P = NL.nabto
-- done({ { id, ip }, ... }). Broadcast first; if the address of the sender is unknown or nothing answers, HC3's list of network devices is asked one by one.
function NL.discover(wantedId, done, log)
  local found, order, over = {}, {}, false
  local function add(id, ip) if not found[id] then found[id] = { id = id, ip = ip } order[#order + 1] = found[id] elseif ip then found[id].ip = ip end end
  local function listen(sock, hit) -- keeps reading until closed
    local function go() sock:receive({ success = function(d, ip) local id = P.parseDiscovery(d) if id then hit(id, type(ip) == "string" and ip:match("^%d+%.%d+%.%d+%.%d+$") or nil) end if not sock.done then go() end end, error = function() if not sock.done then setTimeout(function() if not sock.done then go() end end, 50) end end }) end
    go()
  end
  local function finish() if over then return end over = true done(order) end
  local function complete() if #order == 0 then return false end for _, g in ipairs(order) do if not g.ip then return false end end return true end
  local function scan()
    if log then log("debug", "no complete answer to the broadcast, asking the devices HC3 knows (ARP)") end
    local list = api.post("/networkDiscovery/arp", {})
    local ips, seen = {}, {}
    for _, x in ipairs(type(list) == "table" and list or {}) do
      local ip = tostring(x.ip or "")
      if ip:match("^%d+%.%d+%.%d+%.%d+$") and not seen[ip] then
        seen[ip] = true
        local who = (tostring(x.vendor or "") .. " " .. tostring(x.mac or "")):lower()
        ips[#ips + 1] = { ip = ip, rank = (who:find("f8:f0:05", 1, true) or who:find("nilan", 1, true)) and 0 or 1 }
      end
    end
    table.sort(ips, function(a, b) if a.rank ~= b.rank then return a.rank < b.rank end return a.ip < b.ip end)
    local i, pending, left = 0, 0, #ips
    if left == 0 then return finish() end
    local function one()
      i = i + 1
      local c = ips[i]
      if not c or over then return end
      local s, settled = net.UDPSocket({ timeout = 700 }), false
      local function settle()
        if settled then return end
        settled, s.done, left = true, true, left - 1
        pcall(function() s:close() end)
        if complete() or left == 0 then finish() else one() end
      end
      s:sendTo(P.discovery(wantedId), c.ip, P.PORT, { success = function() s:receive({ success = function(d) local id = P.parseDiscovery(d) if id then add(id, c.ip) if log then log("debug", "gateway found through ARP") end end settle() end, error = settle }) end, error = settle })
      setTimeout(settle, 1500)
    end
    for _ = 1, 6 do one() end
  end
  local b = net.UDPSocket({ broadcast = true, timeout = 1500 })
  local function shout() if not b.done then b:sendTo(P.discovery(wantedId), "255.255.255.255", P.PORT, { success = function() end, error = function(e) if log then log("warning", "broadcast: " .. tostring(e)) end end }) end end
  shout()
  listen(b, add)
  setTimeout(shout, 700)
  setTimeout(function() b.done = true pcall(function() b:close() end) if complete() then if log then log("debug", "gateway found by broadcast") end finish() else scan() end end, 2000)
end
