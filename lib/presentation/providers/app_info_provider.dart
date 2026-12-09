/// BBZ Cloud Mobile - App-Version aus dem Build
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// Version und Build-Nummer, wie sie in `pubspec.yaml` stehen.
final appInfoProvider = FutureProvider<PackageInfo>((ref) {
  return PackageInfo.fromPlatform();
});

/// "2.0.0 (50)" oder "" solange unbekannt.
final appVersionLabelProvider = Provider<String>((ref) {
  return ref
      .watch(appInfoProvider)
      .maybeWhen(
        data: (i) => i.buildNumber.isEmpty
            ? i.version
            : '${i.version} (${i.buildNumber})',
        orElse: () => '',
      );
});
