-- nl_art.lua — the cards. Each is one SVG in a label, sent as a utf8 data URI (the pattern that renders on HC3 with useUiView=false).
NL = NL or {}
local A = {}
NL.art = A
local ESC = { ['"'] = "%22", ["!"] = "%21", ["#"] = "%23", ["$"] = "%24", ["%"] = "%25", ["&"] = "%26", ["'"] = "%27", [","] = "%2C", ["="] = "%3D", ["?"] = "%3F", ["@"] = "%40", ["\n"] = "", ["\r"] = "" }
local function img(svg) return '<img alt="Nilan" style="width:100%;max-width:640px;height:auto;" src="data:image/svg+xml;utf8,' .. svg:gsub(".", ESC) .. '">' end
local function esc(s) return (tostring(s or ""):gsub("[&<>\"']", { ["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;", ['"'] = "&quot;", ["'"] = "&apos;" })) end
local WHITE, GREY, LINE, RED = "#f8fafc", "#a3b1c6", "#334155", "#e11d2a"
-- text that shrinks to stay inside o.w
local function txt(x, y, size, color, s, o)
  o = o or {}
  s = tostring(s or "")
  local n = utf8.len(s) or #s
  if o.w and n * size * 0.56 > o.w then size = math.max(10, o.w / (n * 0.56)) end
  return string.format('<text x="%g" y="%g" font-size="%.1f" fill="%s" font-weight="%s" text-anchor="%s">%s</text>', x, y, size, color, o.b and "700" or "400", o.a or "start", esc(s))
end
local function rect(x, y, w, h, r, fill, extra) return string.format('<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" rx="%g" fill="%s"%s/>', x, y, w, h, r, fill, extra and " " .. extra or "") end
local function frame(h, body, defs)
  return '<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" viewBox="0 0 640 ' .. h .. '" width="640" height="' .. h .. '" font-family="Helvetica, Arial, sans-serif"><defs><linearGradient id="g" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#1e293b"/><stop offset="1" stop-color="#0b1220"/></linearGradient>' .. (defs or "") .. "</defs>" .. rect(0, 0, 640, h, 22, "url(#g)") .. body .. "</svg>"
end
local function mark(x, y, r) -- the round mark from the logo
  return string.format('<circle cx="%d" cy="%d" r="%d" fill="%s"/><path d="M%g %gV%gM%g %gH%g" stroke="#fff" stroke-width="%g"/>', x, y, r, RED, x - r * 0.28, y - r, y + r, x - r, y, x + r, r * 0.28)
end
local COLOR = { heat = "#fb923c", heatwater = "#fb923c", central = "#fb923c", water = "#fb923c", legionella = "#fb923c", cool = "#38bdf8", coolwater = "#38bdf8", defrost = "#7dd3fc", frost = "#7dd3fc", alarm = "#f87171", offline = "#f87171", off = "#94a3b8", stop = "#94a3b8", stopped = "#94a3b8", standby = "#94a3b8" }
local STOPS = { { -5, 96, 165, 250 }, { 8, 56, 189, 248 }, { 17, 45, 212, 191 }, { 21, 251, 191, 36 }, { 26, 251, 113, 60 } }
function A.temp(t) -- colour of a temperature, blended between the stops
  if not t then return "#64748b" end
  local a = STOPS[1]
  if t <= a[1] then t = a[1] end
  for i = 2, #STOPS do
    local b = STOPS[i]
    if t <= b[1] or i == #STOPS then
      local f = math.max(0, math.min(1, (t - a[1]) / (b[1] - a[1])))
      return string.format("#%02x%02x%02x", math.floor(a[2] + (b[2] - a[2]) * f), math.floor(a[3] + (b[3] - a[3]) * f), math.floor(a[4] + (b[4] - a[4]) * f))
    end
    a = b
  end
end
local function flow(id, x1, x2, c1, c2) return string.format('<linearGradient id="%s" gradientUnits="userSpaceOnUse" x1="%d" y1="0" x2="%d" y2="0"><stop offset=".3" stop-color="%s"/><stop offset=".7" stop-color="%s"/></linearGradient>', id, x1, x2, c1, c2) end
local function pipe(d, id, level)
  local run = level and level > 0 and string.format('<animate attributeName="stroke-dashoffset" from="44" to="0" dur="%.1fs" repeatCount="indefinite"/>', ({ 2.6, 1.8, 1.2, 0.8 })[level] or 1.8) or ""
  return string.format('<path d="%s" fill="none" stroke="url(#%s)" stroke-width="16" stroke-linecap="round"/><path d="%s" fill="none" stroke="#fff" stroke-opacity="%s" stroke-width="3" stroke-linecap="round" stroke-dasharray="14 30">%s</path>', d, id, d, run ~= "" and ".75" or "0", run)
end

-- o: { name, sub, warn, boost, pending target, demo, offline }
function A.hero(s, o)
  local t, num = NL.t, NL.num
  local act = o.offline and "offline" or s.activity or "vent"
  local c = (o.warn == true or o.offline) and "#f87171" or COLOR[act] or "#2dd4bf"
  local level = not o.offline and (s.levelSupply or s.level) or 0
  local b = mark(48, 42, 21) .. txt(82, 37, 22, WHITE, o.name, { b = true, w = 300 }) .. txt(82, 60, 16, o.warn == "amber" and "#fbbf24" or o.warn and "#fca5a5" or GREY, o.sub, { w = o.demo and 310 or 390 })
  local label = t("a_" .. act)
  local w = math.min(220, 34 + (utf8.len(label) or 10) * 8.4)
  b = b .. rect(612 - w, 26, w, 30, 15, c, 'fill-opacity=".18"') .. string.format('<circle cx="%.1f" cy="41" r="4.5" fill="%s"/>', 628 - w, c) .. txt(638 - w, 46, 15, c, label, { b = true, w = w - 36 })
  if o.demo then b = b .. rect(612 - w - 66, 28, 58, 26, 13, "#fbbf24") .. txt(612 - w - 37, 46, 13, "#1e293b", "DEMO", { b = true, a = "middle" }) end
  b = b .. pipe("M600 136H420C375 136 265 226 220 226H40", "x", level) .. pipe("M40 136H220C265 136 375 226 420 226H600", "s", level)
  local function port(x, y, a, key, v) -- value and name beside each other, above or below the pipe
    local value = v and num(v) .. "°" or "–"
    return txt(x, y, 27, WHITE, value, { b = true, a = a }) .. txt(a == "end" and x - 96 or x + 96, y, 16, GREY, t(key), { a = a, w = 100 })
  end
  b = b .. port(32, 118, "start", "outdoor", s.outside) .. port(608, 118, "end", "extract", s.extract) .. port(32, 264, "start", "exhaust", s.exhaust) .. port(608, 264, "end", "supply", s.supply)
  b = b .. '<path d="M320 111L390 181L320 251L250 181Z" fill="#0f172a" stroke="' .. c .. '" stroke-width="3" stroke-linejoin="round"/>'
  if s.efficiency then b = b .. txt(320, 191, 31, WHITE, math.floor(s.efficiency + 0.5) .. "%", { b = true, a = "middle" }) .. txt(320, 276, 14, GREY, t("recovery"), { a = "middle", w = 190 })
  else b = b .. '<path d="M298 181H342M330 169L342 181L330 193" fill="none" stroke="#94a3b8" stroke-width="5" stroke-linecap="round" stroke-linejoin="round"/>' .. (s.bypass and txt(320, 276, 14, GREY, t("bypass_open"), { a = "middle", w = 190 }) or "") end
  -- outside and inside
  b = b .. '<path d="M66 192h34a11 11 0 0 0 0-22a17 17 0 0 0-32-5a14 14 0 0 0-2 27Z" fill="#475569"/><path d="M548 180L570 161L592 180V197H576V185H564V197H548Z" fill="#475569"/>'
  local tiles = {}
  local target = o.pending or s.target
  local actual = not o.offline and s.levelSupply or s.level
  tiles[1] = { s.level and (actual ~= s.level and math.floor(actual) .. "/" or "") .. math.floor(s.level) or "–", t("level"), bars = actual }
  tiles[2] = { target and num(target) .. "°" or "–", t("wanted"), hot = o.pending }
  tiles[3] = { s.humidity and math.floor(s.humidity + 0.5) .. "%" or "–", t("humidity") }
  if s.co2 then tiles[4] = { math.floor(s.co2), "CO₂ · " .. t(s.co2 < 800 and "air_good" or s.co2 < 1200 and "air_ok" or "air_bad"), dot = s.co2 < 800 and "#4ade80" or s.co2 < 1200 and "#fbbf24" or "#f87171" }
  elseif s.tankTop then tiles[4] = { num(s.tankTop) .. "°", t("d_tank") }
  else tiles[4] = { s.room and num(s.room) .. "°" or "–", t("room") } end
  tiles[5] = s.filter and { "!", t("filter"), dot = "#fbbf24" } or { s.filterDays and math.floor(s.filterDays) or "OK", t("filter") .. (s.filterDays and " · " .. t("days") or "") }
  for i, x in ipairs(tiles) do
    local px = 28 + (i - 1) * 118.5
    b = b .. rect(px, 294, 110, 66, 14, "#fff", 'fill-opacity=".07"') .. txt(px + 55, 323, 23, x.hot and "#fbbf24" or x.dot or WHITE, x[1], { b = true, a = "middle", w = 96 }) .. txt(px + 55, 348, 13, GREY, x[2], { a = "middle", w = 100 })
    if x.bars then for k = 1, 4 do b = b .. rect(px + 74 + k * 6, 323 - 4 * k, 4, 4 * k, 1.5, k <= x.bars and "#2dd4bf" or "#475569") end end
  end
  return img(frame(378, b, flow("s", 40, 600, A.temp(s.outside), A.temp(s.supply)) .. flow("x", 40, 600, A.temp(s.exhaust), A.temp(s.extract))))
end

-- onboarding: 1 find, 2 e-mail, 3 ready
function A.steps(step, title, sub, busy, bad)
  local t = NL.t
  local b = '<path d="M0 22a22 22 0 0 1 22-22H618a22 22 0 0 1 22 22V108H0Z" fill="#eef2f7"/><image x="155" y="12" width="330" height="84" xlink:href="data:image/png;base64,' .. NL.LOGO .. '"/>'
  for i, k in ipairs({ "step_find", "step_email", "step_done" }) do
    local x, on = 110 + (i - 1) * 210, i <= step
    local c = i == step and bad and "#fbbf24" or RED
    if i < 3 then b = b .. rect(x + 26, 147, 158, 4, 2, i < step and RED or LINE) end
    b = b .. string.format('<circle cx="%d" cy="149" r="20" fill="%s"/>', x, on and c or LINE) .. txt(x, 156, 19, on and "#fff" or GREY, i < step and "✓" or i == step and bad and "!" or i, { b = true, a = "middle" }) .. txt(x, 191, 15, on and "#e2e8f0" or "#7c8ba1", t(k), { a = "middle" })
    if i == step and busy then b = b .. string.format('<circle cx="%d" cy="149" r="26" fill="none" stroke="%s" stroke-width="3" stroke-linecap="round" stroke-dasharray="50 114"><animateTransform attributeName="transform" type="rotate" from="0 %d 149" to="360 %d 149" dur="1.2s" repeatCount="indefinite"/></circle>', x, RED, x, x) end
  end
  b = b .. txt(320, 242, 31, WHITE, title, { b = true, a = "middle", w = 580 }) .. txt(320, 272, 18, GREY, sub, { a = "middle", w = 590 })
  return img(frame(298, b))
end

function A.care(s, model)
  local t = NL.t
  local days, total = s.filterDays, s.filterTotal
  local guard = s.filterType == 0
  local pct = s.filter and 0 or days and total and math.min(1, days / total) or 1
  local c = s.filter and "#fbbf24" or pct < 0.15 and "#fbbf24" or "#4ade80"
  local b = txt(32, 50, 25, WHITE, t("filter"), { b = true }) .. txt(608, 50, 18, s.filter and "#fbbf24" or GREY, t(s.filter and "filter_now" or guard and "filter_guard" or days and "filter_left" or "no_alarms", days and math.floor(days)), { a = "end", w = 420 })
    .. rect(32, 70, 576, 14, 7, LINE) .. rect(32, 70, math.max(14, 576 * pct), 14, 7, c)
  b = b .. txt(32, 134, 25, WHITE, t("alarms"), { b = true })
  local list = s.alarms or {}
  if #list == 0 then b = b .. '<circle cx="43" cy="167" r="11" fill="#4ade80" fill-opacity=".2"/><path d="M38 167l4 4l7-8" fill="none" stroke="#4ade80" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"/>' .. txt(64, 173, 18, GREY, t("no_alarms")) end
  for i, a in ipairs(list) do
    if i > 3 then break end
    local y = 138 + i * 34
    local col = a.kind == "alarm" and "#f87171" or a.kind == "filter" and "#fbbf24" or "#94a3b8"
    b = b .. string.format('<circle cx="43" cy="%d" r="12" fill="%s"/>', y - 6, col) .. txt(43, y, 15, "#0b1220", "!", { b = true, a = "middle" }) .. txt(66, y, 18, WHITE, NL.alarmText(model, a.code), { w = 470 }) .. txt(608, y, 15, GREY, a.code, { a = "end" })
  end
  local h = 168 + 34 * math.max(1, math.min(3, #list))
  if model.filterChoice then b = b .. rect(32, h - 2, 576, 2, 1, LINE) .. txt(320, h + 30, 18, GREY, t("filter_every") .. " (" .. t("days") .. "):", { a = "middle" }) h = h + 44 end -- heading for the buttons below the card
  return img(frame(h, b))
end

-- what: "temp" | "humidity" | "co2". h: list of { time, extract, supply, outdoor, humidity, co2, exhaust }
function A.graph(h, what)
  local t, num = NL.t, NL.num
  local series = what == "humidity" and { { 5, "humidity", "#38bdf8" } } or what == "co2" and { { 6, "co2", "#a78bfa" } } or { { 2, "extract", "#fbbf24" }, { 3, "supply", "#2dd4bf" }, { 4, "outdoor", "#60a5fa" }, { 7, "exhaust", "#f472b6" } }
  local unit = what == "humidity" and "%" or what == "co2" and " ppm" or "°"
  local b = txt(32, 46, 22, WHITE, t(what == "humidity" and "humidity" or what == "co2" and "co2" or "temperatures"), { b = true }) .. ""
  local lo, hi, n
  for _, p in ipairs(h) do for _, s in ipairs(series) do local v = tonumber(p[s[1]]) if v then lo, hi, n = math.min(lo or v, v), math.max(hi or v, v), (n or 0) + 1 end end end
  if not n then return img(frame(110, b .. txt(32, 82, 18, GREY, t("graph_wait"), { w = 560 }))) end
  -- the time axis starts at the first measurement, so the lines always fill the card
  local now, first = os.time(), nil
  for _, p in ipairs(h) do for _, s in ipairs(series) do if tonumber(p[s[1]]) then first = math.min(first or p[1], p[1]) end end end
  local span = math.max(600, math.min(86400, now - first)) -- seconds
  b = b .. txt(608, 46, 15, GREY, span < 7200 and t("last_min", math.floor(span / 60 + 0.5)) or t("last", math.floor(span / 3600 + 0.5)), { a = "end" })
  local step
  for _, k in ipairs({ 1, 2, 5, 10, 20, 50, 100, 200, 500, 1000 }) do if (hi - lo) / k <= 4 then step = k break end end
  step = step or 1000
  lo, hi = math.floor(lo / step) * step, math.ceil(hi / step) * step
  if hi == lo then hi = lo + step end
  local X0, X1, Y0, Y1 = 62, 520, 84, 282
  local function px(at) return X1 - (now - at) / span * (X1 - X0) end
  local function py(v) return Y1 - (v - lo) / (hi - lo) * (Y1 - Y0) end
  for v = lo, hi, step do b = b .. string.format('<path d="M%d %.1fH%d" stroke="%s" stroke-width="1"/>', X0, py(v), X1, LINE) .. txt(X0 - 10, py(v) + 5, 13, GREY, math.floor(v), { a = "end" }) end
  local every = 360 -- minutes between the times below the graph: at most six of them
  for _, k in ipairs({ 2, 5, 10, 15, 30, 60, 120, 180 }) do if span / 60 / k <= 6 then every = k break end end
  local jump = math.min(every, 30) * 60
  local d = os.date("*t", now)
  for at = now - (d.min * 60 + d.sec) % jump, now - span, -jump do
    local m = os.date("*t", at)
    if (m.hour * 60 + m.min) % every == 0 and px(at) > X0 + 12 and px(at) < X1 - 12 then b = b .. txt(px(at), 306, 13, GREY, string.format("%02d:%02d", m.hour, m.min), { a = "middle" }) end
  end
  local ends = {}
  for _, s in ipairs(series) do
    local path, pen, last = {}, false, nil
    for _, p in ipairs(h) do
      local v = tonumber(p[s[1]])
      if v then
        if pen and p[1] - last[1] > 1900 then pen = false end -- a gap in the samples stays a gap
        path[#path + 1] = string.format("%s%.1f %.1f", pen and "L" or "M", px(p[1]), py(v))
        pen, last = true, { p[1], v }
      end
    end
    if last then
      b = b .. string.format('<path d="%s" fill="none" stroke="%s" stroke-width="3" stroke-linejoin="round" stroke-linecap="round"/><circle cx="%.1f" cy="%.1f" r="4.5" fill="%s"/>', table.concat(path), s[3], px(last[1]), py(last[2]), s[3])
      ends[#ends + 1] = { y = py(last[2]), v = last[2], s = s }
    end
  end
  table.sort(ends, function(p, q) return p.y < q.y end)
  for i = 2, #ends do ends[i].y = math.max(ends[i].y, ends[i - 1].y + 38) end
  local over = #ends > 0 and ends[#ends].y - (Y1 - 8) or 0
  if over > 0 then ends[#ends].y = Y1 - 8 for i = #ends - 1, 1, -1 do ends[i].y = math.min(ends[i].y, ends[i + 1].y - 38) end end
  for _, e in ipairs(ends) do b = b .. txt(534, e.y + 3, 18, WHITE, num(e.v, what == "temp" and 1 or 0) .. unit, { b = true, w = 92 }) .. txt(534, e.y + 19, 13, e.s[3], t(e.s[2]), { w = 92 }) end
  return img(frame(330, b))
end
