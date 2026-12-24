# BetteriHome 1.2.0 (4)

- The app opens directly to Home with a new icon and the BetteriHome name.
- Check monitors and backups above the Pi board. Choose Temperature, Processor, Memory, or Disk on the board or in the list to see the last day’s chart, average, low and peak.
- Open Pi health and alerts below the chart. Ad blocking, service rooms, containers, devices and service management remain on Home.

- Settings can replace a saved away key without removing the gateway. Cancel discards the replacement credentials and keeps the saved key. The saved secret stays hidden.
- The client maps a rejected-key response (HTTP 403) to a distinct error. Showing that state on screen, including a 403 from the gateway probe, is a follow-up; the app can still show offline or mailbox data.
- Away from home can call https://pistats.thestreetfam.com. The Pi's existing tunnel reaches a small gate at 127.0.0.1 port 8448. The gate accepts that public name and allows only the app's paths, including the chart fallback. Pi Keeper deploys the gate. See `docs/away-tunnel.md`.

# 1.1.0 (3)

- House follows the control-center design, with larger readings and plain-English explanations.
- One system tab bar keeps the last row in reach. iPad uses a sidebar.
- Ad blocker opens the same overview from House and its tab. Pause, block, and allow still ask first.
- The Pi uses rings and day charts. Room pages share status rows and explanations; alerts form a timeline.
- Settings keeps the app password on this phone. There are no analytics or tracking SDKs.

# 1.0.0 (2)

The first sideload. One app for the house, in plain English.

- The app is dark only. There is no light look and no appearance switch.
- This build's Home is the porch card and the meters. Each part of the house opens from its own card. Aurora, chosen on 2026-10-24, retires that card and those bars. See `docs/project-context.md`.
- The iPad keeps a sidebar. Ad blocker and Pi health open as a list beside the page. Large text wraps.
- Motion stays calm, and it turns off when Reduce Motion is on.
- Ad blocker writes are still only three, and each one asks first: a timed pause that turns itself back on, block one name, allow one name.
- Pi health is a reading only. Nothing on that side can be changed.
- This build does not talk to the Pi. GitHub Actions builds the unsigned `StreetPi-unsigned.ipa` on the standard macOS runner.
