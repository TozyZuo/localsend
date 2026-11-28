import 'dart:async';

import 'package:localsend_app/provider/favorites_provider.dart';
import 'package:localsend_app/provider/local_ip_provider.dart';
import 'package:localsend_app/provider/network/nearby_devices_provider.dart';
import 'package:localsend_app/provider/settings_provider.dart';
import 'package:refena_flutter/refena_flutter.dart';

/// Discovers devices in stages, cheapest first: multicast announcement and
/// favorite probes right away, http-based discovery on the subnets only when
/// nothing was confirmed within 1 second. An explicit refresh always scans
/// the subnets because discovery may have found only some devices.
class StartSmartScan extends AsyncGlobalAction {
  /// Maximum number of interfaces to scan.
  /// If there are more interfaces, the first ones will be used or the user needs to select one.
  static const maxInterfaces = 3;

  final bool forceSubnetScan;

  StartSmartScan({this.forceSubnetScan = false});

  @override
  Future<void> reduce() async {
    final favorites = ref.read(favoritesProvider);
    final settings = ref.read(settingsProvider);
    final networkInterfaces = ref.read(localIpProvider).localIps.take(maxInterfaces).toList();

    final nearbyDevices = ref.redux(nearbyDevicesProvider);
    await Future.wait<void>([
      nearbyDevices.dispatchAsync(
        StartStagedScan(
          favorites: favorites,
          interfaces: forceSubnetScan ? const [] : networkInterfaces,
          port: settings.port,
          https: settings.https,
          grace: const Duration(seconds: 1),
        ),
      ),
      if (forceSubnetScan)
        for (final ip in networkInterfaces)
          nearbyDevices.dispatchAsync(StartLegacyScan(port: settings.port, localIp: ip, https: settings.https)),
    ]);
  }
}

/// HTTP based discovery on a fixed set of subnets.
class StartLegacySubnetScan extends AsyncGlobalAction {
  final List<String> subnets;

  StartLegacySubnetScan({
    required this.subnets,
  });

  @override
  Future<void> reduce() async {
    final settings = ref.read(settingsProvider);
    final port = settings.port;
    final https = settings.https;

    // send announcement in parallel
    ref.redux(nearbyDevicesProvider).dispatch(StartMulticastScan());

    await Future.wait<void>([
      for (final subnet in subnets) ref.redux(nearbyDevicesProvider).dispatchAsync(StartLegacyScan(port: port, localIp: subnet, https: https)),
    ]);
  }
}
