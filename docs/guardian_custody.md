# Guardian custody

Needs iOS 17+ with Secure Enclave or Android 12+ with a hardware Keystore. It has
not run on a physical Android phone yet, and the details below describe iOS. For
Android, see `packages/guardian_transfer/docs/android.md` in the Cake Wallet checkout.

Cupcake can keep one Guardian share for a Cake Wallet user. It never
reconstructs a wallet and never derives wallet keys: it stores one encrypted
share and returns it to the owner on request. It takes shares of formats 1 and 2.
Older versions of Cupcake refuse format 2.

The protocol, the vault and the custodian screens live in the
`guardian_transfer` package of Cake Wallet
(`external/cake_wallet/packages/guardian_transfer`). The design and security
model are described in Cake Wallet's `docs/guardians.md`.

## What this app adds

- `ios/Runner/AppDelegate.swift`: a small inbox for `cupcake-guardian://import/`
  links received through UIScene, so links that arrive before Flutter is ready
  are not lost. Up to 8 pending links of at most 2200 bytes are kept.
- `ios/Runner/Info.plist`: the `cupcake-guardian` URL scheme. Flutter's own deep
  link routing is disabled because links are handled by the inbox. It also
  declares `NSLocalNetworkUsageDescription` and the `_cake-nearby` Bonjour
  service for Receive nearby.
- `android/app/src/main/`: the same links, with an intent filter in
  `AndroidManifest.xml` and the same inbox in `MainActivity.kt`.
- `lib/main.dart`: processes those links and, after device authentication,
  resumes a pending setup when the app returns to the foreground.
- “Offline Guardians” on the home screen and on the initial setup screen, so a
  custodian can hold Guardians without creating a wallet.
- `guardianLocalizationsDelegate` for the package strings. They are
  translated to English, Spanish, French and German; Polish and other
  languages show them in English.

## Receive nearby

On the custody page, **Receive nearby** receives a Guardian from a Cake Wallet
held next to the phone: both users touch the phones together, compare five
symbols and confirm, and Cupcake saves the Guardian after device owner
authentication. It runs the same custody packets over an encrypted, verified
session of the `cake_nearby` engine (`external/cake_wallet/packages/cake_nearby`).
The flow, diagrams and threat model are in Cake Wallet's
`docs/guardian_nearby.md`. iOS asks for local network permission the first
time.

## Security notes

- Opening the custody vault requires device owner authentication. The
  authorization is kept for short app switches during a setup and ends after
  five minutes in the background. On a phone without a passcode the system
  cannot ask, and Cupcake says that a passcode is needed.
- Every use of a custody key requires user presence in the Secure Enclave.
  Within an authorized session, the authentication already evaluated
  satisfies it, so saving, returning or showing a Guardian does not ask
  again at each step. The native side ends the session with the Dart one,
  and after ten minutes at most.
- A recovery request carries no identity. Return a Guardian only after
  recognizing its owner; the app asks you to compare a code with them.

## Building

The [pinned submodule](../external/cake_wallet) supplies `packages/guardian_transfer`. Keep it on the revision recorded by this branch. See the [build guide](../README.md) and [device checks](community/TESTING.md).
