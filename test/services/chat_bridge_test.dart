import 'package:flutter_test/flutter_test.dart';

import 'package:bbzcloud_mobil/presentation/widgets/chat_webview.dart';
import 'package:bbzcloud_mobil/services/chat_bridge.dart';
import 'package:bbzcloud_mobil/services/push_service.dart';

void main() {
  group('isChatPageUrl', () {
    test('nur der Chat über https', () {
      expect(
        isChatPageUrl('https://chat.bbz-rd-eck.com/?bridge=mobile'),
        isTrue,
      );
      expect(isChatPageUrl('https://chat.bbz-rd-eck.com/channel/5'), isTrue);
      expect(isChatPageUrl('https://CHAT.bbz-rd-eck.com/'), isTrue);
    });

    test('lehnt alles andere ab', () {
      expect(isChatPageUrl('http://chat.bbz-rd-eck.com/'), isFalse);
      expect(
        isChatPageUrl('https://evil.example/chat.bbz-rd-eck.com'),
        isFalse,
      );
      expect(
        isChatPageUrl('https://chat.bbz-rd-eck.com.evil.example/'),
        isFalse,
      );
      expect(isChatPageUrl('https://moodle.bbz-rd-eck.de/'), isFalse);
      expect(isChatPageUrl('about:blank'), isFalse);
      expect(isChatPageUrl(null), isFalse);
    });
  });

  group('isSafeChatPath', () {
    test('Pfade im Chat', () {
      expect(isSafeChatPath('/'), isTrue);
      expect(isSafeChatPath('/channel/123'), isTrue);
      expect(isSafeChatPath('/conversation/9?msg=4'), isTrue);
    });

    test('keine fremden Adressen', () {
      expect(isSafeChatPath('//evil.example/x'), isFalse);
      expect(isSafeChatPath('https://evil.example'), isFalse);
      expect(isSafeChatPath('javascript:alert(1)'), isFalse);
      expect(isSafeChatPath(r'/\evil.example'), isFalse);
      expect(isSafeChatPath(''), isFalse);
    });
  });

  test('redactToken verrät nur Anfang und Länge', () {
    final token = 'abcd${'x' * 150}';
    final r = redactToken(token);
    expect(r, 'abcd… (len=154)');
    expect(r.contains('xxxx'), isFalse);
    expect(redactToken('short'), '(len=5)');
  });
}
