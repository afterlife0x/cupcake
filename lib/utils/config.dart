import 'dart:convert';
import 'dart:io';

import 'package:cupcake/coins/abstract/wallet_info.dart';
import 'package:cupcake/coins/list.dart';
import 'package:cupcake/utils/filesystem.dart';
import 'package:flutter/foundation.dart';
// import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

class CupcakeConfig {
  CupcakeConfig({
    required this.lastWallet,
    required this.walletMigrationLevel,
    required this.msForQrCode,
    required this.maxFragmentLength,
    required this.walletSort,
    required this.biometricEnabled,
    required this.debug,
    required this.oldSecureStorage,
    required this.didFoundInsecureBiometric,
    required this.canUseInsecureBiometric,
    this.multisigNetwork = false,
  });

  factory CupcakeConfig.fromJson(final Map<String, dynamic> json) {
    return CupcakeConfig(
      lastWallet: CoinWalletInfo.fromJson(json['lastWallet']),
      walletMigrationLevel: json['walletMigrationLevel'] ?? 0,
      msForQrCode: json['msForQrCode'] ?? 1000 ~/ 3.5,
      maxFragmentLength: json['maxFragmentLength'] ?? 130,
      walletSort: json['walletSort'] ?? 0,
      biometricEnabled: json['biometricEnabled'] ?? false,
      debug: json['debug'] ?? false,
      oldSecureStorage: json['oldSecureStorage'] ?? {},
      didFoundInsecureBiometric: json['didFoundInsecureBiometric'] ?? false,
      canUseInsecureBiometric: json['canUseInsecureBiometric'] ?? false,
      multisigNetwork: json['multisigNetwork'] ?? false,
    );
  }
  CoinWalletInfo? lastWallet;
  Future<bool> initialSetupComplete() async {
    for (final coin in walletCoins) {
      final toAdd = await coin.coinWallets;
      if (toAdd.isNotEmpty) {
        return true;
      }
    }
    return false;
  }

  int walletMigrationLevel;
  int msForQrCode;
  int maxFragmentLength;
  int walletSort;
  bool biometricEnabled;
  bool debug;
  Map<String, dynamic> oldSecureStorage;
  bool didFoundInsecureBiometric;
  bool canUseInsecureBiometric;

  /// Lets multisig, and only multisig, reach a Monero node: it needs one to
  /// see a group's funds and build payments. Off by default, so Cupcake
  /// stays offline unless the user chooses otherwise.
  bool multisigNetwork;

  Map<String, dynamic> toJson() {
    return {
      'lastWallet': lastWallet,
      'walletMigrationLevel': walletMigrationLevel,
      'msForQrCode': msForQrCode,
      'maxFragmentLength': maxFragmentLength,
      'walletSort': walletSort,
      'biometricEnabled': biometricEnabled,
      'oldSecureStorage': oldSecureStorage,
      'debug': debug,
      'didFoundInsecureBiometric': didFoundInsecureBiometric,
      'canUseInsecureBiometric': canUseInsecureBiometric,
      'multisigNetwork': multisigNetwork,
    };
  }

  void save() {
    File(configPath).writeAsStringSync(json.encode(toJson()));
  }

  static final configPath = p.join(baseStoragePath, "config.json");
  static final instance = (() {
    try {
      return CupcakeConfig.fromJson(
        json.decode(
          File(configPath).readAsStringSync(),
        ),
      );
    } catch (e) {
      if (kDebugMode) {
        print("failed getting wallet config: $e");
        print("don't worry tho - I'll create config with defaults");
      }
      return CupcakeConfig.fromJson({});
    }
  })();
}
