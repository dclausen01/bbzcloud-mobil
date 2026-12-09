import 'package:flutter_test/flutter_test.dart';

import 'package:bbzcloud_mobil/services/chat_bridge.dart';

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
}
