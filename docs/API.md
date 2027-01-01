# API

Call the methods from scenes and QuickApps:

```lua
fibaro.call(ID, "method", ...)
```

`ID` is shown at the bottom of the **Settings** tab.

## Methods

| Method | Argument | Notes |
|---|---|---|
| `setLevel` | 1-4 | Fan level. `0` stops the ventilation. Ends a boost |
| `startBoost` | minutes | Level 4, then back to the level before. 1-1440, optional: the time chosen under Settings |
| `stopBoost` | | Back to the level before the boost |
| `setTemperature` | 5-30 | Target temperature in steps of 0.5 |
| `setMode` | `auto`, `heat`, `cool` | Not on all models |
| `setReheat` | `true`, `false` | The heating element |
| `setFilterInterval` | 30, 90, 180, 360 | Days. CTS602 only |
| `resetFilter` | | Starts a new filter period. **Only after changing the filter: it cannot be undone** |
| `clearAlarm` | code | Clears one alarm. CTS602 only. It comes back if the fault is still there |
| `refreshStatus` | | Reads everything again |
| `getState` | ID, method | Calls your method once with the state as JSON |
| `subscribe`, `unsubscribe` | ID, method | See [Events](#events) |

A change counts as done when the unit has accepted it and the new value has been read back.

## State

The QuickApp variable `state` always holds the current state as JSON:

```json
{
  "version": "1.0.1", "connected": true, "demo": false,
  "model": "Comfort", "controller": "CTS602", "activity": "heat",
  "level": 4, "levelActual": 2, "reason": "dry", "boost": true, "boostUntil": 1798812000,
  "mode": "auto", "target": 21.5, "reheat": true,
  "outdoor": 4.3, "supply": 20.7, "extract": 22.3, "exhaust": 7.7, "room": 22.4,
  "humidity": 43, "co2": 620, "efficiency": 91,
  "filterDays": 41, "filterChange": false, "problem": false,
  "alarms": [{ "code": 19, "kind": "filter", "text": "Change the filter" }]
}
```

Fields the unit does not have are left out. It is written at once after commands, alarms and connection changes, and otherwise at most once a minute.

| Field | Values |
|---|---|
| `activity` | `off`, `shift`, `stop`, `start`, `standby`, `stopped`, `vent`, `bypass`, `heat`, `cool`, `water`, `legionella`, `coolwater`, `central`, `defrost`, `frost`, `service`, `alarm`, `heatwater` |
| `level`, `levelActual` | The chosen level, and the level the fans really run at |
| `reason` | What controls the fans: `normal`, `dry`, `humid`, `co2`, `coldroom`, `coldout` |
| `kind` | `filter`, `alarm` (a fault) or `info` |

Hot water units also have `tankTop`, `tankBottom` and `tankTarget`.

## Events

### For QuickApps

```lua
fibaro.call(ID, "subscribe", self.id, "onNilan")

function QuickApp:onNilan(event, text)
  local data = json.decode(text)
end
```

| Event | Data |
|---|---|
| `state` | The full state, when it is written |
| `filter`, `alarm`, `alarm_cleared`, `offline`, `online`, `boost_started`, `boost_ended` | The full state |
| `result` | `command`, `ok`, `error`, `text`: the outcome of a command |

Subscriptions survive restarts. Stop with `fibaro.call(ID, "unsubscribe", self.id)`.

### For scenes

Custom events: `Nilan_filter`, `Nilan_alarm`, `Nilan_alarm_cleared`, `Nilan_offline`, `Nilan_online`, `Nilan_boost_started`, `Nilan_boost_ended`. They can be switched off under **Settings**, and are not sent in demo mode.
