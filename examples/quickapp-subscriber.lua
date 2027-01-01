--%%name:Nilan listener
--%%type:com.fibaro.genericDevice
-- QuickApp: gets told about everything the unit does. Change the device ID.
local NILAN = 123
function QuickApp:onInit() fibaro.call(NILAN, "subscribe", self.id, "onNilan") end
function QuickApp:onNilan(event, text)
  local data = json.decode(text)
  if event == "alarm" then for _, a in ipairs(data.alarms) do self:warning("alarm", a.code, a.text) end
  elseif event == "state" then self:debug("extract", data.extract, "outdoor", data.outdoor, "recovery", data.efficiency) end
end
