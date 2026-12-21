# Reference checks

Run these checks in a disposable checkout. A result from a different commit does not verify this revision. Use the README in each independent package for prerequisites.

## Local build

```sh
git submodule update --init external/cake_wallet
flutter pub get --enforce-lockfile
flutter gen-l10n
dart run flutter_gen:flutter_gen_command
dart run build_runner build
flutter test
```

## Device acceptance

* Use isolated application identifiers. Never install a reference build over a real wallet.
* Include an iPhone SE. Check lock and resume, larger type, VoiceOver and interruption during each step.
* Recover an independently known synthetic identity from enough shares. Refuse an incomplete set and cancel without saving.
* Use two physical devices. Complete the symbol comparison on both, repeat with cancellation, interrupt discovery and reconnect. Verify the receipt after reopening the receiving app.
* Run `python3 tool/regtest.py` from the independent SDK following `tool/verify.py`. Use three separate test participants for a 2-of-3 ceremony. Exercise a rejected payment, a restart during signing and a successful test payment.
* Confirm the same identifier on all devices after reconciliation. Check for duplicate reservations and preserve outstanding reservations across a rollback.

Record revision, platform, outcome and unresolved failures. Leave secrets, device identifiers, wallet labels and private logs out of reports.
