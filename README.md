# Shared Ledger

Shared Ledger helps a household, travel group, or group of friends split shared expenses. Members can enter equal or exact shares, see who owes whom, and record repayments after they occur.

[![Shared Ledger CI](https://github.com/yunusemrekayadev/shared-ledger/actions/workflows/ci.yml/badge.svg)](https://github.com/yunusemrekayadev/shared-ledger/actions/workflows/ci.yml)

## Screenshots

### Light theme

| Group overview | Activity | Balances and repayments |
| --- | --- | --- |
| <img src="docs/screenshots/overview.png" width="200" alt="Group overview with the plum total-spent card and recent activity"> | <img src="docs/screenshots/activity.png" width="200" alt="Activity list with category-tinted expense cards"> | <img src="docs/screenshots/balances.png" width="200" alt="Member balances with owed and receivable colors and suggested repayments"> |

| Add expense | Settings |
| --- | --- |
| <img src="docs/screenshots/expense.png" width="200" alt="Expense form with detail and split cards and a segmented split control"> | <img src="docs/screenshots/settings.png" width="200" alt="Settings with preferences and demo controls"> |

### Dark theme

| Group overview | Activity | Balances and repayments |
| --- | --- | --- |
| <img src="docs/screenshots/overview-dark.png" width="200" alt="Group overview with the plum total-spent card and recent activity in the dark theme"> | <img src="docs/screenshots/activity-dark.png" width="200" alt="Activity list with category-tinted expense cards in the dark theme"> | <img src="docs/screenshots/balances-dark.png" width="200" alt="Member balances with owed and receivable colors and suggested repayments in the dark theme"> |

| Add expense | Settings |
| --- | --- |
| <img src="docs/screenshots/expense-dark.png" width="200" alt="Expense form with detail and split cards and a segmented split control in the dark theme"> | <img src="docs/screenshots/settings-dark.png" width="200" alt="Settings with preferences and demo controls in the dark theme"> |

### Turkish

| Genel bakış | Harcama ekle | Hareketler (koyu) | Ayarlar (koyu) |
| --- | --- | --- | --- |
| <img src="docs/screenshots/overview-tr.png" width="200" alt="Turkish group overview"> | <img src="docs/screenshots/expense-tr.png" width="200" alt="Turkish expense form"> | <img src="docs/screenshots/activity-tr-dark.png" width="200" alt="Turkish activity in the dark theme"> | <img src="docs/screenshots/settings-tr-dark.png" width="200" alt="Turkish settings in the dark theme"> |

Every screen is also captured as `*-tr.png` and `*-tr-dark.png` in [`docs/screenshots`](docs/screenshots).

## Features

- Create a group of two to eight members and share its access code across devices.
- Split an expense equally among selected members, or enter individual amounts. Calculations use integer minor units in TRY, EUR, or USD. Equal splits distribute any remainder in member order.
- See balances as amounts owed or receivable. Suggestions pair debtors with creditors, and the ledger updates after a confirmed repayment.
- Review the last 50 entries, including the exact allocation on each expense. Group totals and balances cover the full ledger.
- Read the last synced ledger offline. A saved pending write can be retried after restarting the app with the original request key.
- Use English or Turkish with light, dark, or system appearance. The Material 3 layout supports narrow screens and uses semantic labels for navigation and status messages.

## Design and theming

The interface uses Material 3 with a plum and amethyst palette, a warm gold accent, mint for money a member will receive, and coral for money a member still owes. All tokens live in [`lib/core/theme.dart`](lib/core/theme.dart).

- `buildLedgerTheme(Brightness)` derives the color scheme from an amethyst seed (`#5B4596`) with tuned cool surfaces and styles cards, filled inputs, buttons, segmented buttons, checkboxes, bottom sheets, dialogs, the navigation bar, and snack bars in one place.
- The `LedgerPalette` theme extension holds the hero gradient, the gold accent, positive and negative balance colors, and a color for each expense category. Each token has a light and a dark value, and screens read it with `context.ledgerPalette`.
- The overview opens with a gradient card that shows the group, total spent, expense count, and members. Activity rows use category-tinted icons, balances are color-coded by direction, and the expense, group, and settings forms are grouped into titled section cards.
- Appearance follows the system by default and can be fixed to Light or Dark in **Settings**. English and Turkish strings live in `lib/l10n/app_en.arb` and `lib/l10n/app_tr.arb`. Run `flutter gen-l10n` after editing them.

## Stack and architecture

Flutter and Dart provide the mobile app. Riverpod injects the repository and device storage, and a notifier keeps the ledger snapshot and pending operation consistent across routes. go_router handles navigation. Dart models and a typed `Result` keep parsing, failures, and split calculations outside widgets.

The Node.js REST API uses the official MongoDB driver. MongoDB stores group state separately from the append-only activity, so activity growth does not enlarge the group document. The group update and activity insert commit in a single transaction. Flutter Secure Storage keeps the group key, last snapshot, and pending operation together. SharedPreferences stores only language and appearance.

```mermaid
flowchart LR
    Screens["Flutter screens / go_router"] --> Controller["Riverpod controller"]
    Controller --> Models["Domain models and split rules"]
    Controller --> Contracts["Repository and storage contracts"]
    Contracts --> Demo["Local demo repository"]
    Contracts --> HTTP["HTTP repository"]
    Contracts --> Store["Android Keystore / iOS Keychain"]
    HTTP --> API["Node.js REST API"]
    API --> Mongo["MongoDB replica set"]
```

```text
shared-ledger/
├── .github/workflows/ci.yml
├── android/ and ios/              Native Flutter runners
├── backend/
│   ├── compose.yml                 Local MongoDB replica set
│   ├── ledger.mjs                  Validation, indexes, and transactions
│   ├── ledger.test.mjs             API and MongoDB tests
│   ├── package.json
│   └── server.mjs                  REST and MongoDB driver configuration
├── docs/screenshots/
├── integration_test/              Android expense and repayment flow
├── lib/
│   ├── core/                      Dependency wiring and preferences
│   ├── features/ledger/
│   │   ├── data/                  Demo, REST, and secure persistence
│   │   ├── domain/                Contracts, models, and arithmetic
│   │   └── presentation/          Screens and Riverpod controller
│   ├── l10n/                      English and Turkish ARB files
│   └── main.dart
├── test/                          Flutter unit and widget tests
├── tool/                          Coverage gate and hosted Gradle configuration
└── pubspec.yaml
```

## MongoDB schema

| Collection | Fields and indexes |
| --- | --- |
| `groups` | `_id`, unique `accessHash`, `createHash`, name, currency, member names in stable order, running balances, revision, lifetime spending total, and expense count. |
| `entries` | `_id`, `groupId`, `revision`, `date`, entry `body`, `keyHash`, and `bodyHash`. Unique compound indexes on `(groupId, keyHash)` and `(groupId, revision)` make retries and activity ordering deterministic. |

Group creation and entry retries compare the canonical content with the content already saved for the key. On an entry write, the API checks the current balances, updates the group revision and totals, and appends the entry in the same transaction. A competing write retries against the latest group state. The API rejects a repayment if the debtor or creditor balance can no longer cover it. The read endpoint caps activity at the 50 latest entries and uses the captured group revision to return a consistent view.

The shared 256-bit access code acts as a bearer credential and is hashed on the server. A holder can view and edit that group. The current version supports one connected group per device and an immutable member list. It records repayments and leaves the payment itself to the group.

## Run the app

Use Flutter **3.47.7**. The Android runner uses the Android SDK. The iOS runner requires macOS, Xcode, and iOS 15 or newer. The default demo opens immediately with fictional data.

```bash
flutter pub get --enforce-lockfile
flutter run
```

### Run the MongoDB API locally

Install Node.js 24+ and Docker Compose v2. Copy `backend/.env.example` to `backend/.env`. Start the disposable replica set and initialize its primary.

```bash
docker compose -p shared-ledger -f backend/compose.yml up -d
docker compose -p shared-ledger -f backend/compose.yml exec -T mongo mongosh --quiet --eval "try { rs.status().ok } catch { rs.initiate({_id:'ledger-rs',members:[{_id:0,host:'127.0.0.1:27017'}]}).ok }"
npm --prefix backend ci
node --env-file=backend/.env backend/server.mjs
```

If initialization races the container startup, rerun the `mongosh` command when MongoDB is listening. The API creates its indexes on startup. The local database and API bind to loopback. On a hosted deployment, use an authenticated private MongoDB replica set or Atlas, keep the connection string in server secrets, and expose the API through HTTPS. Protect the public group creation endpoint with service-level rate limits before opening it to the internet.

From the repository root, connect the Android emulator to the local API. The app accepts loopback HTTP in debug mode and uses HTTPS for hosted endpoints.

```bash
flutter run --dart-define=LEDGER_MODE=mongo --dart-define=LEDGER_API_URL=http://10.0.2.2:8793/
```

### REST endpoints

| Endpoint | Request and behavior |
| --- | --- |
| `GET /health` | HTTP liveness. |
| `POST /groups` | Bearer access code and a JSON group name, currency, and member list. Creates the group or returns the existing group for the same request. |
| `GET /ledger` | Bearer access code. Returns balances, totals, and recent entries for one group. |
| `POST /entries` | Bearer access code, `Idempotency-Key`, and a JSON expense or repayment. Accepts integer minor units and returns the updated ledger. |

## Tests and GitHub Actions

```bash
flutter analyze
flutter test --coverage
dart run tool/check_coverage.dart
flutter test integration_test -d emulator-5554
npm --prefix backend test
# Run against the loopback replica set with backend/.env configured.
LEDGER_LIVE_TEST=1 node --env-file=backend/.env --test backend/ledger.test.mjs
```

The Flutter tests cover rounding, exact-share validation, repayment calculation, offline UI, secure-write failures, and recovery after an interrupted response. MongoDB tests cover group isolation, concurrent duplicate requests, and racing repayments. GitHub Actions enforces 60% Flutter line coverage, builds a downloadable demo APK, and runs the Android flow in demo and MongoDB modes. The `main`, `dev`, and `test` branches have matching GitHub Actions environments for preview records.

## Future work

- Individual member accounts, invitations, and access revocation.
- Paginated activity and CSV export.
- Expense corrections through reversal entries.

## License

MIT. See [LICENSE](LICENSE).
