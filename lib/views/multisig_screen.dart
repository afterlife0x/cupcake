import 'package:cake_multisig/multisig_app.dart';
import 'package:cupcake/coins/abstract/coin.dart';
import 'package:cupcake/l10n/app_localizations.dart';
import 'package:cupcake/utils/config.dart';
import 'package:cupcake/views/widgets/settings/boolean_config_element.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:guardian_transfer/guardian_transfer.dart'
    show GuardianTransfer, cupcakeNearbyBrand, guardianStrings;
import 'package:local_auth/local_auth.dart';
import 'package:path_provider/path_provider.dart';

Future<bool> _authorize(final BuildContext context, final String reason) async {
  if (defaultTargetPlatform != TargetPlatform.android) {
    return GuardianTransfer.authorizeIn(context, reason: reason);
  }
  try {
    return await LocalAuthentication().authenticate(localizedReason: reason);
  } on PlatformException {
    // No screen lock, or the system cannot authenticate right now. Say so,
    // as the iOS path does when the phone has no passcode; a cancelled
    // prompt returns false without an exception.
    if (context.mounted) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(content: Text(guardianStrings(context).couldNotCompleteAction)));
    }
    return false;
  } on Exception {
    return false;
  }
}

/// The multisig section (beta) on Cupcake's support directory.
///
/// Cupcake is an offline signer, but a group needs a node to see its funds
/// and to build payments. Multisig, and only multisig, may reach one, and
/// only once the user turns on [CupcakeConfig.multisigNetwork]; every request
/// checks it again. Opening the section and signing a payment both need
/// Cupcake's own authentication, as Guardians do.
class MultisigScreen extends StatefulWidget {
  const MultisigScreen({super.key});

  static Future<void> open(final BuildContext context) async {
    final reason = AppLocalizations.of(context)!.multisig_auth_reason;
    if (!await _authorize(context, reason) || !context.mounted) return;
    await Navigator.of(context)
        .push<void>(MaterialPageRoute(builder: (final _) => const MultisigScreen()));
  }

  @override
  State<MultisigScreen> createState() => _MultisigScreenState();
}

/// Connection setting for multisig: the switch on the first screen and in
/// Settings.
class MultisigNetworkSwitch extends StatefulWidget {
  const MultisigNetworkSwitch({super.key, this.onChanged});

  final VoidCallback? onChanged;

  @override
  State<MultisigNetworkSwitch> createState() => _MultisigNetworkSwitchState();
}

class _MultisigNetworkSwitchState extends State<MultisigNetworkSwitch> {
  @override
  Widget build(final BuildContext context) {
    final L = AppLocalizations.of(context)!;
    return BooleanConfigElement(
      title: L.multisig_network_title,
      subtitleEnabled: L.multisig_network_enabled,
      subtitleDisabled: L.multisig_network_disabled,
      value: CupcakeConfig.instance.multisigNetwork,
      onChange: (final bool value) {
        setState(() {
          CupcakeConfig.instance.multisigNetwork = value;
          CupcakeConfig.instance.save();
        });
        widget.onChanged?.call();
      },
    );
  }
}

Future<MultisigStore>? _multisigStore;

/// Cupcake's one multisig store, kept for the life of the app as in Cake
/// Wallet: it holds the open groups, so leaving the section and coming back
/// never opens a second instance of a group's wallet while the first one
/// may still be syncing or saving.
Future<MultisigStore> _cupcakeMultisigStore() =>
    _multisigStore ??= getApplicationSupportDirectory().then(
      (final directory) => MultisigStore(
        directory,
        authorize: (final context) =>
            _authorize(context, Coin.L.multisig_auth_reason),
        nearbyBrand: cupcakeNearbyBrand,
        checkConnection: () async {
          if (!CupcakeConfig.instance.multisigNetwork) {
            throw MultisigNodeUnavailable(Coin.L.multisig_network_off);
          }
        },
      ),
    );

class _MultisigScreenState extends State<MultisigScreen> {
  final Future<MultisigStore> _store = _cupcakeMultisigStore();

  @override
  Widget build(final BuildContext context) =>
      Theme(data: _multisigTheme(Theme.of(context)), child: Builder(builder: _section));

  /// Cupcake's own screens give body text a muted color and leave the
  /// secondary container unset. The multisig pages are plain Material, and
  /// would show their text faint and their notices light on light: they get
  /// readable defaults here, which reach every page they open.
  static ThemeData _multisigTheme(final ThemeData base) {
    final colors = base.colorScheme;
    return base.copyWith(
      textTheme: base.textTheme.copyWith(
        bodyMedium: base.textTheme.bodyMedium?.copyWith(color: colors.onSurface),
      ),
      colorScheme: colors.copyWith(
        secondaryContainer: colors.surfaceContainerHighest,
        onSecondaryContainer: colors.onSurface,
      ),
    );
  }

  Widget _section(final BuildContext context) {
    final L = AppLocalizations.of(context)!;
    if (!CupcakeConfig.instance.multisigNetwork) {
      return Scaffold(
        appBar: AppBar(title: Text(L.multisig)),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(L.multisig_network_intro),
            const SizedBox(height: 16),
            MultisigNetworkSwitch(onChanged: () => setState(() {})),
          ],
        ),
      );
    }
    return FutureBuilder<MultisigStore>(
      future: _store,
      builder: (final context, final store) => store.data == null
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          // Test networks only in debug builds.
          : MultisigHomePage(store: store.data!, testNetworks: kDebugMode),
    );
  }
}
