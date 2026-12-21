import 'dart:async';
import 'dart:ui';
import 'dart:io';

import 'package:applock/applock.dart';
import 'package:cupcake/utils/biometric_secret.dart';
import 'package:cupcake/views/guardian_scanner.dart';
import 'package:guardian_transfer/guardian_transfer.dart';
import 'package:cupcake/l10n/app_localizations.dart';
import 'package:cupcake/panic_handler.dart';
import 'package:cupcake/themes/base_theme.dart';
import 'package:cupcake/utils/config.dart';
import 'package:cupcake/utils/filesystem.dart';
import 'package:cupcake/utils/secure_storage.dart';
import 'package:cupcake/utils/serial_pump.dart';
import 'package:cupcake/views/home_screen.dart';
import 'package:cupcake/views/initial_setup_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

Future<void> appInit() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeBaseStoragePath();
  if (await CupcakeConfig.instance.initialSetupComplete() == false) {
    // Only the names of what is cleared are kept: the values are the PIN's
    // verifier and password material, never to be written in the config.
    final oldSecureStorage = await secureStorage.readAll();
    final date = DateTime.now().toIso8601String();
    CupcakeConfig.instance.oldSecureStorage[date] = {
      for (final key in oldSecureStorage.keys) key: "",
    };
    CupcakeConfig.instance.save();
    await secureStorage.deleteAll();
    await BiometricSecret.deleteAll();
  }
  await _protectStoredPin();
}

/// Earlier versions wrote secrets where they did not belong: values of the
/// secure storage in the config file's history, and the PIN for biometric
/// unlock as a plain secure-storage entry. Both are removed; the PIN moves
/// to an item only Face ID or Touch ID can read.
Future<void> _protectStoredPin() async {
  final history = CupcakeConfig.instance.oldSecureStorage;
  var scrubbed = false;
  for (final date in history.keys.toList()) {
    final entry = history[date];
    if (entry is Map && entry.values.any((final value) => value != "")) {
      history[date] = {for (final key in entry.keys) "$key": ""};
      scrubbed = true;
    }
  }
  if (scrubbed) CupcakeConfig.instance.save();
  final stored = await secureStorage.readAll();
  for (final MapEntry(:key, :value) in stored.entries) {
    if (!key.startsWith("UI.")) continue;
    var moved = false;
    try {
      moved = await BiometricSecret.store(key.substring(3), value);
    } catch (_) {}
    await secureStorage.delete(key: key);
    if (!moved && CupcakeConfig.instance.biometricEnabled) {
      CupcakeConfig.instance.biometricEnabled = false;
      CupcakeConfig.instance.save();
    }
  }
}

const List<String> ignoredErrors = [];

Future<void> enableErrorHandling() async {
  FlutterError.onError = (final FlutterErrorDetails errorDetails) {
    if (ignoredErrors.any((final e) => errorDetails.exception.toString().contains(e))) {
      return;
    }
    catchFatalError(errorDetails.exception, errorDetails.stack);
  };
  PlatformDispatcher.instance.onError = (final Object error, final StackTrace stackTrace) {
    if (ignoredErrors.any((final e) => error.toString().contains(e))) {
      return true;
    }
    catchFatalError(error, stackTrace);
    return true;
  };
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kDebugMode) {
    unawaited(enableErrorHandling());
  }
  await AppLock.instance.registerAppStart(BaseTheme.darkBaseTheme, $main);
}

Future<void> $main() async {
  await appInit();
  final initialSetupComplete = await CupcakeConfig.instance.initialSetupComplete();
  runApp(MyApp(initialSetupComplete: initialSetupComplete));
}

const _links = MethodChannel('cupcake.guardian.links');

/// Platforms with a native `cupcake.guardian.links` inbox (AppDelegate.swift,
/// MainActivity.kt).
final _guardianLinks = Platform.isIOS || Platform.isAndroid;

class MyApp extends StatefulWidget {
  const MyApp({super.key, required this.initialSetupComplete});
  final bool initialSetupComplete;

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> with WidgetsBindingObserver {
  final _navigator = GlobalKey<NavigatorState>();
  // One pass at a time; a 'ready' or resume during a pass, or a pass that took
  // a link, runs another pass so every queued link is opened in turn.
  late final _guardianPump = SerialPump(_guardianPass);
  bool _activeSetupChecked = false;

  @override
  void initState() {
    super.initState();
    if (!_guardianLinks) return;
    WidgetsBinding.instance.addObserver(this);
    _links.setMethodCallHandler((final call) async {
      if (call.method == 'ready') unawaited(_guardianPump.request());
    });
    WidgetsBinding.instance.addPostFrameCallback((final _) {
      unawaited(_guardianPump.request());
    });
  }

  @override
  void didChangeAppLifecycleState(final AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_guardianPump.request());
    }
  }

  /// Opens the next queued Guardian link, or else offers a pending custody
  /// setup once. Returns true when it took a link, so the pump looks again.
  Future<bool> _guardianPass() async {
    if (!mounted) return false;
    final navigator = _navigator.currentState;
    if (navigator == null || !navigator.mounted) return false;
    String? link;
    try {
      link = await _links.invokeMethod<String>('take');
      if (link != null) {
        if (await GuardianTransfer.available &&
            mounted &&
            navigator.mounted &&
            await GuardianTransfer.authorizeIn(navigator.context)) {
          await GuardianSetupPage.openLink(navigator, scanGuardian, link);
        }
        return true;
      }

      if (_activeSetupChecked || !await GuardianTransfer.available) return false;
      final active = await GuardianTransfer.channel.invokeMapMethod<String, Object?>('activeSetup');
      // Checked only once the native store answered: a transient error above
      // leaves the offer for the next resume.
      _activeSetupChecked = true;
      if (active == null || !mounted || !navigator.mounted) return false;
      if (!await GuardianTransfer.authorizeIn(navigator.context) ||
          !mounted ||
          !navigator.mounted) {
        return false;
      }
      if (active['choose'] == true) {
        await navigator.push<void>(
          MaterialPageRoute(
            builder: (final _) => const GuardianCustodyPage(scan: scanGuardian),
          ),
        );
      } else if (active['reply'] is String) {
        await navigator.push<void>(
          MaterialPageRoute(
            builder: (final _) => GuardianSetupPage(
              scan: scanGuardian,
              pendingReply: active['reply'] as String,
              waiting: active['waiting'] == true,
            ),
          ),
        );
      }
      return false;
    } on MissingPluginException {
      // Guardian is optional and may not be registered on this platform.
      return link != null;
    } on PlatformException {
      // Protected storage may be unavailable while the app is resuming.
      return link != null;
    } finally {
      if (link != null) {
        try {
          await _links.invokeMethod<void>('finish');
        } on MissingPluginException {
          // No native link inbox on this build.
        } on PlatformException {
          // The app may be transitioning between foreground states.
        }
      }
    }
  }

  @override
  void dispose() {
    if (_guardianLinks) {
      WidgetsBinding.instance.removeObserver(this);
      _links.setMethodCallHandler(null);
    }
    super.dispose();
  }

  @override
  Widget build(final BuildContext context) {
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      navigatorKey: _navigator,
      title: 'Cupcake',
      themeMode: ThemeMode.dark,
      darkTheme: BaseTheme.darkBaseTheme,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        guardianLocalizationsDelegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [
        Locale('en'), // English
        Locale('pl'), // Polish
      ],
      home: widget.initialSetupComplete
          ? HomeScreen(
              openLastWallet: true,
            )
          : InitialSetupScreen(),
    );
  }
}
