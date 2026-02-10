# NSW Trains Menu Bar

Minimal macOS menu bar app that polls Transport for NSW every minute and shows upcoming departures.

## Features

- Menu bar app (no dock window UI)
- Configurable route (origin + destination)
- Configurable urgency threshold (`minutes to station`)
- Status bar modes:
  - colored emoji only
  - colored emoji + next departure time
- API key setup directly from menu via `Set API Key…`
- Signed + notarized `.app` build script

## API

Uses TfNSW Trip Planner APIs:

- `stop_finder` to resolve stop IDs
- `trip` to fetch departure options

You need a TfNSW API key.

## Run (development)

```bash
swift run NSWTrainsMenuBar
```

Then open the menu bar icon and use:

- `Set API Key…`
- `Set Origin…`
- `Set Destination…`
- `Set Minutes To Station…`
- `Show Time In Menubar`

## Configuration storage

Saved to:

`~/Library/Application Support/NSWTrainsMenuBar/config.json`

Example:

```json
{
  "apiKey": "YOUR_TFNSW_API_KEY",
  "origin": "Town Hall Station",
  "destination": "Hurstville Station",
  "showTimeInStatusBar": true,
  "minutesToStation": 15
}
```

Environment variables (if set) override file values:

- `TFNSW_API_KEY` / `TFSNW_API_KEY`
- `NSW_TRAINS_ORIGIN`
- `NSW_TRAINS_DESTINATION`
- `NSW_TRAINS_STATUS_SHOW_TIME`
- `NSW_TRAINS_MINUTES_TO_STATION`

## Build a signed/notarized app

```bash
./scripts/build-app.sh
```

Output:

- App bundle: `/tmp/nsw-trains-menubar-build/NSWTrainsMenuBar.app`
- Notary zip: `~/Desktop/NSWTrainsMenuBar-dist/NSWTrainsMenuBar-<version>-<build>.zip`

Prereqs:

- macOS + Xcode CLI tools
- Developer ID Application cert in Keychain
- `notarytool` keychain profile (default: `laminar-notary`)

## Tests

```bash
swift test
```
