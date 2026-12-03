---
name: pos-ipad-order
description: Use when editing the POS Harmoni iPad SwiftUI client, login/session refresh, tier catalogue, multi-order tabs, payment and printing, reports, settings, device-address validation, Xcode build or iPad tests.
---

# POS iPad Order

## Role

Native SwiftUI iPad checkout client. It talks only to the gateway at
`http://<host>:<port>/api/v1/**`; no direct database access.

Pair with `pos-platform` for backend contracts.

## Key areas

```text
ipad-order/
├── ipad_orderApp.swift / ContentView.swift
├── App/                 # AppSession, L10n, AppLanguage, Theme
├── ViewModels/          # Login, OrderForm, Orders, CustomerPicker, reports
├── Views/               # login, order pager/form, orders, reports, settings, dialogs
├── Models/              # API envelopes, menu, order, customer, report, cart
├── Networking/          # APIClient, ConfigManager, TokenManager, JsonCache, MenuRepository
├── Printing/            # PrinterManager, ESC/POS, Unicode/page renderers
└── Utilities/
```

Tests: `ipad-orderTests/`, `ipad-orderUITests/`. Root `.ipa` files are build artifacts, not source.

## Build and test

```bash
xcodebuild -project ipad-order.xcodeproj -scheme ipad-order \
  -configuration Debug -sdk iphonesimulator \
  -destination 'generic/platform=iPad Simulator' build

xcodebuild test -project ipad-order.xcodeproj -scheme ipad-order \
  -destination 'platform=iPad Simulator,name=<installed simulator>'
```

## Invariants

- Gateway-only; no direct service/database access.
- Only `QUICK_ORDER` device mode enters the order shell; other modes go to unsupported-mode.
- Each order tab has its own cart/customer/discount/remark/service type/idempotency key.
- Any order-affecting edit rotates the idempotency key.
- Payment ids: `1` cash, `2` QR, `3` card.
- Refresh only on 401. A 403 is a permission error, not sign-out.
- Menu paging is keyset/cursor-based (`beforeId`), not offset-based.
- Reports rely on backend scope; do not send arbitrary store ids.

## Workflows

### Change checkout or order tabs

1. Inspect `OrderFormViewModel`, `ContentView`, and draft persistence.
2. Preserve per-tab state and per-tab idempotency key behavior.
3. Verify customer, discount, remark, and service-type edits invalidate pending keys.
4. Test single-SKU, multi-SKU, and multi-tab flows.

### Change API calls or auth

1. Update `APIClient`/`ConfigManager`/`TokenManager`, not ad hoc URL construction.
2. Preserve single-flight refresh and 401-only refresh.
3. Check gateway path and response envelope (`RestAPIResponse.data`).
4. Update the README contract table.

### Change printing/payment

1. Keep payment id mapping stable.
2. Test cash/change validation and receipt/settlement print paths.
3. Treat network/Bluetooth printer failures as recoverable.
4. Do not block the main thread unnecessarily.

## Pitfalls

- Tokens and drafts are in `UserDefaults`, not Keychain.
- Plain HTTP is enabled through `Info.plist`; do not assume production TLS.
- Device address is validated against menu configuration after login.
- Do not edit checked-in `.ipa` artifacts.
- Do not clear a cart or sign out on a 403.
- Do not add offset pagination for the product list.

## Verification

- Build for simulator.
- Run unit/UI tests on an installed iPad simulator.
- Login, validate device mode, browse catalogue, create multiple tabs, confirm/pay/print.
- Verify 401 refresh and 403 permission behavior.
- Check order draft restore after restart/sign-out.
