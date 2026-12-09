import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bbzcloud_mobil/data/models/custom_app.dart';
import 'package:bbzcloud_mobil/data/models/launcher_app.dart';

void main() {
  group('secureUrl', () {
    test('stellt http auf https um', () {
      expect(secureUrl('http://example.com/a?b=1'), 'https://example.com/a?b=1');
      expect(secureUrl(' HTTP://Example.com '), 'https://Example.com');
    });

    test('lässt https und andere Adressen unverändert', () {
      expect(secureUrl('https://example.com'), 'https://example.com');
      expect(secureUrl('  https://example.com  '), 'https://example.com');
      expect(secureUrl('example.com'), 'example.com');
    });
  });

  test('eigene App aus 1.x mit http öffnet https', () {
    final app = LauncherApp.custom(CustomApp(
      id: 'c1',
      title: 'Alt',
      url: 'http://intranet.example.com',
      color: Colors.blue,
      icon: Icons.link,
      orderIndex: 0,
    ));
    expect(app.url, 'https://intranet.example.com');
  });
}
