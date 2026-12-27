## Nock 3.16.0 (2026-12-27)

A food bar for the food and water in your bags, and the Wing Clip cue only when the target is in Wing Clip range.

### New

- Food bar. A row of square tiles above the mount button with the food and water in your bags. Click a tile to eat or drink it, without opening your bags. Each tile shows how many you carry and updates when your bags change. Food comes first, then water (water tiles have a blue edge). Only food and drink your level can use is shown. It hides when you carry none. Drag it with /nock unlock, turn it off with /nock food off or in Options > Hunter tools > Food bar. /nock food lists what it shows.

### Fixed

- Wing Clip cue only in range. The Wing Clip button pulsed in the dead zone too, before the target was close enough to clip. Now the button lights up and pulses only while the target is inside Wing Clip's melee range, and the range check reads Wing Clip's own range first. /nock range debug prints the live readings in chat.

