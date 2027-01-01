-- Lua scene: boost the ventilation for 30 minutes when the bathroom gets humid. Change the device IDs.
-- DECLARATIONS:
-- { operator = "all", conditions = { { type = "device", id = 45, property = "value", operator = ">", value = 70, isTrigger = true } } }
-- ACTIONS:
local NILAN = 123
fibaro.call(NILAN, "startBoost", 30)
