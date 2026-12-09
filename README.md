# WheelDash data field (Garmin)

A Connect IQ data field that shows electric unicycle telemetry inside any Garmin
activity, in 6 or 8 fields. It connects to the wheel over Bluetooth Low Energy itself,
like the standalone WheelDash app, or takes the wheel's data from a phone app.

<img src="screenshot/DataField.png" width="800">

8 fields on a fenix 7, 6 on a Venu 3 (Connect IQ simulator, sample values).

- **Wheels** (the "Wheel brand" setting of a profile): Gotway/Begode, Leaperkim/NOSFET,
  Kingsong, "Kingsong (old)", InMotion V11 (firmware 1.4) / V12 HS/HT/PRO, and InMotion
  V11Y / V12S / V13 / V14 / V9 / P6 (the InMotion types are experimental).
  `test/vector-overrides.json` lists what this data field deliberately does not decode.
- **Watches and bike computers:** the list in `manifest.xml`.
- **Settings:** through Garmin Connect, with three wheel profiles. The web settings
  (easyConfig) are disabled in this data field.

## What it shows

Each field shows one of: speed, voltage, current, temperature, PWM, battery %, trip
and total distance, battery use per km, the ride's minimum, maximum and average values
(speed, voltage, current, power, battery, temperature), the nearest vehicle's speed and
distance, the vehicle count and the radar's battery voltage from a Garmin Varia, the
time, or the GPS speed. Speed, PWM and temperature alarms vibrate the watch (or use
alternative audio alarms for a motorbike headset).

It also drives ENGO smart glasses and reads a Garmin Varia radar, with near and far
distance alarms.

## Data sources

"Data source" picks where the wheel's data comes from:

```mermaid
flowchart LR
  wheel["Electric unicycle"]
  subgraph watch["Garmin watch or bike computer"]
    df["WheelDash data field<br/>in any activity"]
  end
  subgraph phone["Phone"]
    gc["Garmin Connect app"]
    wl["WheelLife<br/>127.0.0.1:8686"]
    ew["EUC World<br/>127.0.0.1:8080 / 8281"]
  end
  engo["ENGO glasses"]
  varia["Garmin Varia radar"]

  wheel <-->|"Wheel (Bluetooth)"| df
  df <-->|"phone app source"| gc
  gc -->|HTTP| wl
  gc -->|HTTP| ew
  wl -.->|BLE| wheel
  ew -.->|BLE| wheel
  df -->|BLE| engo
  varia -->|"radar sensor paired with the watch"| df
```

| Source | How |
|---|---|
| Wheel (Bluetooth) | The data field connects to the wheel itself. |
| WheelLife phone app | Turn on WheelLife's Settings > Live data for displays and paste the key it shows (or the whole address) into "WheelLife key". The data field polls WheelLife's server on the phone (`http://127.0.0.1:8686/v1/telemetry`, the key in an `Authorization: Bearer` header). |
| EUC World phone app | The data field polls EUC World's web server API (port 8080), and its older interface (port 8281) when that one does not answer. |

With a phone app as the source, the data field never looks for a wheel; the ENGO glasses
and the Varia radar keep working. It shows "Waiting for" the app, and why, until the
first data arrives. Data older than 6 seconds counts as a lost connection. The alarms
the phone app raises are used: WheelLife's, and EUC World's on its older interface.

The phone sources only carry what the app sends: WheelLife sends speed, battery,
voltage, current, PWM, temperature, odometer and trip. A field the source does not
provide shows "--".

## Build and test

Build with the Connect IQ SDK. The jungle has no source path of its own, so build with
`monkey.jungle;test.jungle` (otherwise the optimizer's copies in `bin/optimized/` are
picked up as well).

```sh
tools/run-garmin-tests.sh [device]   # builds the (:test) functions, runs them headless (default fenix7)
# regenerate the decoder tests, from a WheelDash (app) checkout next to this one:
node ../WheelDash/tools/gen-vector-tests.mjs ../WheelDash_DF
```

`tools/run-garmin-tests.sh` runs the tests in the Connect IQ simulator inside a Docker
image with the SDK (`garmin-connectiq-dev` by default; `GARMIN_DEV_IMAGE` and
`GARMIN_DEV_DATA` override the image and the Connect IQ data folder).

The decoders mirror the WheelDash Amazfit app's, like the WheelDash app's. Its README
lists the limits of Connect IQ's Bluetooth and where the Garmin decoders still differ
from the Amazfit app.

## Licence

[GNU Affero General Public License v3.0](LICENCE).
