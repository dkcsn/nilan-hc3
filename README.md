<p align="center"><img src="assets/logo.png" width="330" alt="Nilan"></p>

# Nilan for Fibaro HC3

A QuickApp that brings Nilan ventilation units to Fibaro Home Center 3 (and Yubii Home) through the local Nilan gateway: guided setup, a graphical dashboard, six languages, child devices, and an API for scenes and other QuickApps. No cloud, no extra hardware and no proxy server.

<p align="center">
  <img src="docs/screenshots/3-control.png" width="30%" alt="Dashboard with air flow, heat recovery and controls">
  <img src="docs/screenshots/4-graph.png" width="30%" alt="Temperature graph">
  <img src="docs/screenshots/5-filter.png" width="30%" alt="Filter and alarms">
</p>

## Features

- **Guided setup.** The gateway is found by itself. Choose your e-mail from a list and press Connect. The model is detected automatically.
- **Dashboard.** All four air temperatures, heat recovery, humidity, CO₂, fan level, target temperature and filter status in one card.
- **Control.** Fan level, target temperature, auto/heating/cooling, and the heating element. Every change is read back from the unit before it is reported as done.
- **Boost.** Highest level for 15 minutes to 4 hours, then back to the level before, also after a restart.
- **Honest about automatics.** When the unit overrules the chosen level, for example because the air is dry, the card says so.
- **Graph.** All four air temperatures, humidity and CO₂ for up to 24 hours, from the first measurement.
- **Filter and alarms.** Days left, reminder interval, reset after a filter change, and alarm texts in plain language.
- **Languages.** English, Danish, Swedish, Norwegian, German and Polish.
- **Automation.** Child devices, scene events, and an [API](docs/API.md).
- **Demo mode.** Try everything without a unit.

## Installation

You need a Home Center 3 and a Nilan gateway on the same network, already set up in the Nilan app.

1. Download `Nilan-HC3-v1.0.4.fqa` from [Releases](../../releases/latest).
2. In the HC3 web interface, open **Settings → Devices → Add device → Other device → Upload file** and choose the file.
3. Open the new *Nilan* device. It searches for the gateway by itself, first with a broadcast and then through the devices HC3 knows on the network (ARP).
4. Choose the e-mail address you use in the Nilan app and press **Connect**. The list contains the addresses of your HC3 users. If yours is missing, enter it in the QuickApp variable `email` and save. Capital letters matter.

No gateway? Press **Try the demo**.

<p align="center">
  <img src="docs/screenshots/1-search.png" width="30%" alt="Step 1: looking for the gateway">
  <img src="docs/screenshots/2-email.png" width="30%" alt="Step 2: choose the e-mail">
  <img src="docs/screenshots/6-settings.png" width="30%" alt="Settings">
</p>

<p align="center">
  <img src="docs/screenshots/7-boost.png" width="30%" alt="Boost">
  <img src="docs/screenshots/8-danish.png" width="30%" alt="Filter change in Danish">
</p>

*Screenshots show demo mode in the flua emulator. Details may look slightly different on HC3.*

## Child devices

Choose which ones you want under **Setup**. Only what your unit has is offered.

| Device | Type | Value |
|---|---|---|
| Fan level | `multilevelSwitch` | 25, 50, 75 or 99 for level 1-4. Off means level 1, so an "all off" scene does not stop the ventilation |
| Target temperature | `hvacSystemHeat` | 5-30 °C. Works in climate zones |
| Extract, supply, outdoor, exhaust air | `temperatureSensor` | °C |
| Room temperature, hot water | `temperatureSensor` | °C, when the sensor is fitted |
| Humidity | `humiditySensor` | % |
| CO2 | `multilevelSensor` | ppm |
| Heat recovery, days to filter change | `multilevelSensor` | %, days |
| Change filter | `binarySensor` | True when the filter is due |
| Alarm | `binarySensor` | True when the unit reports a fault |

## Scenes and other QuickApps

```lua
fibaro.call(123, "setLevel", 3)          -- 123 = ID of the Nilan device
fibaro.call(123, "startBoost", 30)       -- level 4 for 30 minutes
fibaro.call(123, "setTemperature", 21.5)
```

Scenes can be triggered by `Nilan_filter`, `Nilan_alarm`, `Nilan_alarm_cleared`, `Nilan_offline`, `Nilan_online`, `Nilan_boost_started` and `Nilan_boost_ended`. The full list is in **[docs/API.md](docs/API.md)**, with ready-made scripts in **[examples/](examples/)**.

## Supported units

Units with a Nilan gateway (also sold as Lscontrol/Genvex Connect gateway) and one of these controllers:

| Controller | Status |
|---|---|
| CTS602 with HMI350T, model Comfort | **Tested** on HC3 firmware 5.222.51. Values compared with Home Assistant on the same unit |
| CTS602, other models (Compact P, VP 18, Combi, VPL and more) | Registers known, not tested |
| CTS602 Light | Registers known, not tested |
| CTS400 | Registers known, not tested |

Tested on the real unit: discovery, connection, all readings, fan level, target temperature, boost, and continuing after a restart. Mode, filter reset, filter interval, heating element and clearing alarms are only tested against a simulated gateway.

If you have another model, please [tell how it went](../../issues).

## Good to know

- The gateway only has room for a few connections. The Nilan app, Home Assistant and this QuickApp can be used at the same time, but the gateway may answer "busy" for a while. The QuickApp then waits and tries again.
- The gateway closes silent connections after about 20 seconds, so the unit is read every 15 seconds.
- Heat recovery is calculated from the temperatures. It is not shown when the difference between inside and outside is below 4 °C or the bypass is open.
- Resetting the filter only makes sense after the filter has been changed.

## Troubleshooting

| Problem | Solution |
|---|---|
| Cards appear as HTML text | In the device's **Advanced** tab, switch off *Use the new views in mobile application* |
| No gateway found | Check that it is on the same network as HC3, or enter its IP address in the variable `gateway` and search again |
| "The gateway does not know this e-mail" | Use exactly the address from the Nilan app, including capital letters |
| "The gateway is busy" | Wait a minute, or close the Nilan app |
| The unit runs at another level than chosen | The unit's own humidity, CO₂ or temperature control decides. The card shows why |

When you report a problem, include the model, HC3 firmware and log lines. Remove e-mail addresses.

## Privacy and security

- Communication stays on your own network.
- The e-mail address is the only key to the gateway. It is kept in the QuickApp's hidden internal storage, and is never logged or included in the public `state`. HC3 backups may contain it.
- The protocol is not encrypted. Anyone on your network can see the traffic.

## Development

Requires [flua](https://github.com/jangabrielsson/flua), an offline QuickApp emulator.

```bash
flua --api local --ui 8090 main.lua   # run it and open http://127.0.0.1:8090
tests/run.sh                          # run the tests
./build.sh                            # test and package the .fqa
```

| File | Responsibility |
|---|---|
| `main.lua` | Start-up, UI rows, wiring |
| `src/nl_nabto.lua` | Packet format |
| `src/nl_discovery.lua` | Finds the gateway: broadcast, then the ARP list of HC3 |
| `src/nl_link.lua` | UDP connection, retries, reconnect |
| `src/nl_models.lua` | Where each value lives, per controller |
| `src/nl_unit.lua` | Reading, derived values, writing with a check |
| `src/nl_onboarding.lua` | Setup guide |
| `src/nl_view.lua` | Sends pages to HC3 in the right order |
| `src/nl_ui.lua`, `src/nl_art.lua`, `src/nl_logo.lua` | Pages, SVG cards, logo |
| `src/nl_history.lua` | Measurements for the graph |
| `src/nl_i18n.lua` | Translations |
| `src/nl_children.lua`, `src/nl_api.lua` | Child devices, public API |
| `src/nl_demo.lua` | Simulated unit |

To add a language, add a column in `src/nl_i18n.lua`. Corrections to the existing translations are welcome.

## Credits

The register facts come from Nilan's Modbus documentation and from the Home Assistant community: [genvexconnect](https://github.com/superrob/genvexconnect) and [genvexnabto](https://github.com/superrob/genvexnabto) by superrob, [nilan_connect](https://github.com/HairingX/nilan_connect) by HairingX, and [ha_nilan_connect](https://github.com/Heufneutje/ha_nilan_connect) by Heufneutje. The code in this repository is written from scratch.

## License

[PolyForm Noncommercial 1.0.0](LICENSE.md): free for noncommercial use. The Nilan logo is not covered by this license.

This is an independent project. It is not affiliated with or endorsed by Nilan A/S or Fibaro. Nilan and the Nilan logo are trademarks of Nilan A/S.
