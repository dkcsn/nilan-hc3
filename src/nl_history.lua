-- nl_history.lua — measurements for the graph: every minute for the last hour, every 10 minutes for 24 hours. Kept across restarts.
-- One point is { time, extract, supply, outdoor, humidity, co2, exhaust }. Points from before 1.0.4 have no exhaust.
local DAY, FINE, STEP = 86400, 3600, 600
function QuickApp:loadHistory()
  local h = self:internalStorageGet("history")
  self.history = {}
  for _, p in ipairs(type(h) == "table" and h or {}) do if type(p) == "table" and tonumber(p[1]) and os.time() - p[1] < DAY then self.history[#self.history + 1] = p end end
end
function QuickApp:sample(s)
  local h, now = self.history, os.time()
  if #h > 0 and now - h[#h][1] < 55 then return end
  local function r(v) return v and NL.round(v, 1) or false end -- false keeps the position in the list
  h[#h + 1] = { now, r(s.extract), r(s.supply), r(s.outside), r(s.humidity), r(s.co2), r(s.exhaust) }
  local keep = {}
  for _, p in ipairs(h) do
    local age, last = now - p[1], keep[#keep]
    if age < DAY and (age < FINE or not last or p[1] - last[1] >= STEP - 30) then keep[#keep + 1] = p end
  end
  self.history = keep
  if not self.demo and now - (self.historySaved or 0) >= 110 then self.historySaved = now self:internalStorageSet("history", keep, true) end
end
