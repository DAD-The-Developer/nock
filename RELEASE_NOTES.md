## Nock 3.14.0 (2026-12-02)

The holo HUD: boat timers, a threat radar, a fight forecast, zone briefs and more, in a new holographic look.

### New

- Boat and zeppelin timers. Stand at a dock or zeppelin tower and a panel lists every ship that calls there. Press Sync when the ship docks and it counts down: Arrives in 2:41, or Docked, leaves in 0:34, with a ring that fills as the ship comes, amber in the last 45 seconds and green while it is docked. Forever does not let addons see ships, so each timer starts unsynced and syncs last for the session. Dock and tower pins on the maps. /nock boat
- Threat radar. A round radar of nearby units with a nameplate: hostile red, neutral amber, rare white, your pet green, your target locked. When a mob leaves your pet and turns to you, a big red warning, with seconds to contact when Nock can read the distance. /nock radar
- Fight forecast. In a fight, two bars show the target's health and yours, how long each lasts at the current pace, and a verdict with a green, amber or red badge: Winning, Close, or Losing: Feign Death or run. A red alert if you will not make it. /nock forecast
- Zone intel. Entering a new zone shows a one-screen brief: its levels on Nock's route, hunter trainer, pet trainer, stable master, ammo and pet food vendors, flight paths, rare beasts to tame and docks. It closes itself after 25 seconds or when a fight starts. /nock intel
- Rares seen. Every rare you target or see is logged with level, zone, spot and time, with a calm toast and a pin where you saw it. /nock rarelog
- Hostile player log. When you die, players who were on you are logged. If one shows up near you again, you get a warning with how many times and when. /nock hostiles
- Auto Shot clipping coach. A slim swing bar while you shoot, with a marker half a second before each shot: stand still and do not start a cast past it. After each shot it says Clipped 0.4 s (Aimed Shot) or Late: you moved, and keeps a session total. /nock swing
- Holo boot-up. On login a calm two-second start-up checks your ammo, pet, pet food, bag space and repairs, then says Ready to hunt. Click to skip, /nock boot off to turn it off.
- Session report. When you log out or quit, and with /nock report: time played, XP and XP per hour, kills, gold, deaths, rares seen and Auto Shot time lost. /nock report last shows the one from your last session.
- Holo look for alerts. Nock alerts use the holographic banner, and critical ones the red danger banner. /nock holo alerts to switch back to the plain toast.

### Improved

- Every new panel and readout has its own switch in Options > Tools and a /nock word, moves with /nock unlock, and fades in and out gently.

