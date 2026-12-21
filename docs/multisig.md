# Monero multisig in Cupcake

Development preview on iOS. Cupcake can act as one participant in a group. Use synthetic data, separate test identities and a disposable chain. Production and independent cryptographic review are pending.

## Reference implementation

* [The multisig screen](../lib/views/multisig_screen.dart) connects the shared store and screens to the Cupcake host.
* [The home screen](../lib/views/home_screen.dart) opens the flow on iOS.
* [Settings](../lib/views/settings.dart) provides the node connection preference. Verify the selected policy before attempting to synchronize or send.
* [The pinned Cake Wallet source](../external/cake_wallet) supplies the Dart and Rust SDK, Flutter adapter, iOS plugin and Nearby transport. See `docs/multisig.md` and `packages/cake_multisig/README.md` inside that checkout.

## Device checks

Check the complete membership, group identifier and threshold on every device. Verify that every signer reviews the destination, amount, fee and network independently. Explicitly decline a proposal and interrupt another. After reopening the app, reconcile any unfinished operation before retrying. Test with the node connection disabled and enabled. A successful nearby transfer alone says nothing about network submission.

Use a separate test installation to check local authentication, biometric changes, locking and backup recovery. Keep private test material and device identifiers out of reports. Record the pinned submodule commit with the [device results](community/TESTING.md).

## Building

```sh
git submodule update --init external/cake_wallet
git submodule status external/cake_wallet
flutter pub get
```

Follow the [Cupcake build instructions](../UPSTREAM.md) and install the Rust iOS targets required by the adapter. Keep the submodule on the recorded commit. A checkout of the latest branch can mix incompatible code, bridge bindings and native archives.
