# City Stacker for iPhone

A small Swift app around the game in `next/`. It plays offline, needs iOS 16 or later and has no third-party code.

- **The game has one copy.** Each build copies `next/index.html` and its font into the app, so gameplay changes reach the app with the next build.
- `CityStacker/bridge.js` runs before the game and backs its saves, vibration, copy and share with the iPhone's own.
- `CityStacker/SaveStore.swift` keeps the save in a file that phone backups include. The game reads its save from that file on every load, so the web view's own storage isn't used.
- The game knows it is in the app from `window.CITY_APP`. Elements with class `web` or `app` show only on that side.

## Checks

`.github/workflows/ios-check.yml` runs the game on an iPhone simulator and builds the App Store version for every change to `ios/` or `next/`.

## Sending a build to TestFlight

Run **Send to TestFlight** from the Actions tab. It uploads a build and never submits it for review. Raise `MARKETING_VERSION` in the project for each App Store release. The build number goes up by itself.

It needs these repository secrets (Settings > Secrets and variables > Actions). Never put them in the code or a chat.

| Secret | Where it comes from |
| --- | --- |
| `APPLE_TEAM_ID` | developer.apple.com > Account > Membership details |
| `ASC_KEY_ID` | App Store Connect > Users and Access > Integrations > App Store Connect API, a team key with the Admin role |
| `ASC_ISSUER_ID` | Same page, above the list of keys |
| `ASC_KEY` | The full text of the `.p8` file for that key. Apple lets you download it once |

The app also needs a bundle ID, `com.masonhol.citystacker`, and an app record in App Store Connect before the first upload. The bundle ID can't change after that.

## Store listing

`store/listing.md` holds the text, `store/screenshots/` the pictures and `store/icon.svg` the icon's source.
