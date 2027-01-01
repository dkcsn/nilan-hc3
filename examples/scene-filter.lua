-- Lua scene: push message when the filter must be changed. Change the user ID.
-- DECLARATIONS:
-- { operator = "all", conditions = { { type = "custom-event", property = "Nilan_filter", operator = "==", value = true, isTrigger = true } } }
-- ACTIONS:
local USER = 2
fibaro.alert("push", { USER }, "Time to change the ventilation filter")
