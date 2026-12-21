# Daybreak

Daybreak is an open-source daily dashboard with a compact Inbox and a mixed-source Feed. This starter provides a responsive browser demo, a native SwiftUI iPhone app, and a Worker API backed by fictional fixtures.

## Run the demo

Use Node 22 or later.

```sh
npm ci
npm test
npm run dev
```

Run `npm run dev:docs` to preview documentation. Both clients browse Inbox, calendar, weather and a mixed Feed. Open a sample thread, edit a suggested reply, archive or move sample mail, or save an article. Demo edits stay in browser or device storage and can be reset from Inbox settings. The bundled example episode uses an original synthesized audio track, with an expandable player, seek and speed controls. The iOS player also has a local queue and system playback controls.

## Run on iOS

Install Xcode and XcodeGen, then run `xcodegen generate` from `ios/` and open `Daybreak.xcodeproj`. Select a simulator and Run. The app works with bundled fixtures by default. To use the hosted fixture API, set the Xcode scheme environment variable `DAYBREAK_API_BASE_URL` to its HTTPS origin.

## Architecture

- `worker/` contains the HTTP API, read connector and suggestion actor interfaces, and fictional implementations.
- `public/demo/` and `public/docs/` deploy as separate public Workers.
- `ios/` contains the SwiftUI app and reproducible project specification.

The first private integration can implement the connector interface behind an authenticated service. Keep provider credentials, real account records, and site-specific adapters outside the public demo. Connectors and actors should declare their capabilities. Return only the actions the account supports and keep external writes distinct from suggestion generation.

Before connecting a real mailbox, decide who can approve a suggested reply and what happens if nobody does. The [Augmentary Systems approval review](https://augmentary.systems/approvals) covers that decision. The demo keeps replies on your device.

## CI and deployment

Pushes and pull requests run the API tests, Worker packaging and an unsigned iOS simulator build. The manual Workers workflow requires deployment credentials stored in repository secrets. For a local authenticated deploy, use `npm run deploy:demo` and `npm run deploy:docs`. Confirm that the chosen account and Worker names belong to your own deployment.

MIT licensed.
