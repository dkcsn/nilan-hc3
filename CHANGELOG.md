# Changelog

## 1.0.5 - 2027-01-02

- Fixed: after one short drop the warning "The gateway does not answer. Trying again in 20 seconds." stayed on the page, although the connection was back and the values were updated

## 1.0.4 - 2027-01-01

- Fixed: the graph and several settings never appeared on the HC3 web page unless their tab was already open when the page was loaded. The web page never shows a row that was hidden at that time, so rows are now always there and only their contents change. Checked on a real HC3
- The graph also shows the exhaust temperature. That line starts when this version is installed
- Graph type, filter interval and boost time are chosen with buttons, where the chosen one is filled

## 1.0.3 - 2027-01-01

- Fixed: on the HC3 web page, a shared row could show the contents of the page before, such as a missing graph or "Clear alarm" instead of "Temperature". HC3 does not update hidden elements, so rows are now opened before their contents are sent
- The open tab and the chosen fan level are now filled when chosen, drawn by HC3 itself. The colour used in the version before was not shown on the web page
- Shorter tab names, so they are not cut off

## 1.0.2 - 2027-01-01

- The graph starts at the first measurement, so the lines always fill the card. Before, a new graph was squeezed into the right edge
- Measurements are saved every 2 minutes instead of 5, so a restart loses less

## 1.0.1 - 2027-01-01

- The open tab and the chosen fan level are shown with a colour instead of a dot, so buttons keep the same size

## 1.0.0 - 2027-01-01

First release.

- Automatic discovery of the gateway and guided setup
- Dashboard with air flow, heat recovery, 24-hour graph, filter status and alarms
- Fan level, target temperature, mode, heating element and boost
- English, Danish, Swedish, Norwegian, German and Polish
- Child devices, scene events and an API for other QuickApps
- Demo mode
