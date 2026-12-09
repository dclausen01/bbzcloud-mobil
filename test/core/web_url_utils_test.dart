import 'package:flutter_test/flutter_test.dart';

import 'package:bbzcloud_mobil/core/utils/web_url_utils.dart';

void main() {
  const bbz = ['bbz-rd-eck.de', 'bbz-rd-eck.com'];

  test('Zugangsdaten nur über https auf eigenen Domains', () {
    expect(
      isTrustedLoginUrl('https://moodle.bbz-rd-eck.de/login', bbz),
      isTrue,
    );
    expect(isTrustedLoginUrl('https://bbz-rd-eck.de/', bbz), isTrue);
    expect(
      isTrustedLoginUrl('https://wiki.bbz-rd-eck.com/doku.php', bbz),
      isTrue,
    );
    expect(
      isTrustedLoginUrl('http://moodle.bbz-rd-eck.de/login', bbz),
      isFalse,
    );
    expect(isTrustedLoginUrl('https://evil-bbz-rd-eck.de/', bbz), isFalse);
    expect(isTrustedLoginUrl('https://bbz-rd-eck.de.evil.com/', bbz), isFalse);
    expect(
      isTrustedLoginUrl('https://login.microsoftonline.com/', bbz),
      isFalse,
    );
    expect(isTrustedLoginUrl(null, bbz), isFalse);
  });

  test('Konferenzlinks', () {
    expect(
      isConferenceJoinUrl(
        'https://bbb.bbz-rd-eck.de/bigbluebutton/api/join?meetingID=1',
      ),
      isTrue,
    );
    expect(
      isConferenceJoinUrl(
        'https://bbb.andere-schule.de/bigbluebutton/api/join?x',
      ),
      isTrue,
    );
    expect(isConferenceJoinUrl('https://meet.stashcat.com/abc'), isTrue);
    expect(isConferenceJoinUrl('https://bbb.bbz-rd-eck.de/rooms'), isFalse);
  });

  test('externe Schemata', () {
    expect(isExternalScheme('mailto:a@b.de'), isTrue);
    expect(isExternalScheme('msteams://x'), isTrue);
    expect(isExternalScheme('https://x.de'), isFalse);
    expect(isExternalScheme('blob:https://x.de/1'), isFalse);
    expect(
      intentFallbackUrl(
        'intent://x#Intent;scheme=a;S.browser_fallback_url=https%3A%2F%2Fx.de%2F;end',
      ),
      'https://x.de/',
    );
  });

  test('OnlyOffice', () {
    expect(isOnlyOfficeUrl('https://office.bbz-rd-eck.de/x'), isTrue);
    expect(isOnlyOfficeUrl('https://cloud.bbz-rd-eck.de/x'), isFalse);
  });
}
