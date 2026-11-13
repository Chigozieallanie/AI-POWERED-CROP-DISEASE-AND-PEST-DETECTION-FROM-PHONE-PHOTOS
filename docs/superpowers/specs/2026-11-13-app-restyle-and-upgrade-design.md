# App restyle and paid-tier screens

Date: 13 November 2026

## Why

Joel compared popular plant apps (Plant Identifier, Dr. Plant and others). He wants Crop Check to look like them and to guide users to upgrade in the same way. The backend already has the paid tier: phone sign-in, plans, mobile money upgrade requests, farmer records, scan sync and reports. The app has no screens for it, and no connection to the backend.

## Decisions already made

- **Who pays:** organisations (NGOs, co-ops, agro-dealers). Their workers get the paid tools. Farmers never meet a paywall, and scanning stays free and offline.
- **Style:** copy the look of the reference apps. This covers soft mint backgrounds, deep green buttons, large bold left-aligned titles, big rounded cards, tool tiles with an icon in a coloured circle, a floating pill bottom bar with a raised round scan button in the middle, an upgrade card on Home and Settings, and a Free vs paid comparison table with check marks.
- **Not copied:** auto-renewing trials, weekly prices, trick toggles, ads, locking a scan behind a paywall, and their images, logos and names. Our art is Material icons and simple shapes, not their photos.
- **Payment:** mobile money with a transaction ID, which staff approve in the admin site. This is how the backend already works.

## Screens

1. **Theme and shell:** a new colour scheme and component styles in one theme file. Home, History, Library and Help sit in a floating pill bar. A raised round scan button in the middle opens the crop choice.
2. **Home:** a large title ("Crop Check") and a location line. Three tool tiles: Check cassava, Check maize, Nearby help. Below them the upgrade card, which becomes a "Farmer records" card for paid workers. Then recent checks.
3. **Settings:** the upgrade card at the top, then the existing settings in one rounded group with circle icons and chevrons, plus a "Sign in as a worker" or "Signed in as …" row.
4. **Plans:** a dark green header ("Upgrade for your organisation"), a feature list with check icons, plan cards in UGX from `/app/v1/plans` with a Free card, a Free / Starter / Business comparison table, and one button: "Sign in to upgrade", or "Request upgrade" once signed in.
5. **Sign in:** enter a phone number, then the 6-digit code (`/auth/request-code`, `/auth/verify`). The token is kept on the phone.
6. **Pay:** shows the plan, the amount and the mobile money number to send to. Fields for the transaction ID and paying phone. Sends `/upgrade-requests`, then shows the request status list (pending, approved or rejected).
7. **Farmers (paid):** a stats banner (farmers, scans this month), a search box, the farmer list, an add-farmer form and the farmer detail with its scans. A result can be saved to a farmer, which syncs it with its `client_id`.

## Constraints

- Offline first: scanning, results, advice and help work with no network. Only the paid screens need the server. They show a clear "No connection" state.
- Server address: `--dart-define=API_URL=...`. Paid screens are hidden while it is empty.
- The mobile money number comes from `--dart-define=MOMO_NUMBER=...`. While it is empty, the Pay screen says payment details come from staff.
- Every backend error code (`plan_required`, `invalid_code`, `rate_limited` and the rest) is shown as a plain sentence.
- Keep the existing 22 app tests green. Add widget and unit tests for the API client, sign-in state, plans and pay flow, using a fake HTTP client.

## Approaches

1. **Restyle through the theme plus a few shared widgets, then add the new screens (chosen).** Most screens change through one theme file. It is low risk.
2. Rewrite every screen by hand to match each reference screen. This takes more time and risks breaking working flows.
3. Use a UI kit package. It adds a dependency and does not match the references more closely.

## Left to the builder

The exact colour values, spacing, the new `http` dependency and its version, the token store (`shared_preferences`), and the file layout under `lib/` (`data/api_client.dart`, `screens/paid/...`).
