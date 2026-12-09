import 'package:flutter_test/flutter_test.dart';

import 'package:bbzcloud_mobil/core/utils/download_utils.dart';

void main() {
  group('sanitizeFilename', () {
    test('entfernt Pfadanteile', () {
      expect(sanitizeFilename('../../etc/passwd'), 'passwd');
      expect(sanitizeFilename(r'C:\Users\x\bericht.pdf'), 'bericht.pdf');
    });

    test('ersetzt reservierte und Steuerzeichen', () {
      expect(sanitizeFilename('a<b>c:d"e|f?g*.txt'), 'a_b_c_d_e_f_g_.txt');
      expect(sanitizeFilename('zeile\nzwei.txt'), 'zeile_zwei.txt');
    });

    test('keine versteckten Dateien, kein Punkt am Ende', () {
      expect(sanitizeFilename('.htaccess'), 'htaccess');
      expect(sanitizeFilename('..'), 'download');
      expect(sanitizeFilename('name. '), 'name');
    });

    test('leere Namen bekommen den Ersatz', () {
      expect(sanitizeFilename('', fallback: 'x'), 'x');
      expect(sanitizeFilename('   ', fallback: 'x'), 'x');
    });

    test('kürzt lange Namen und behält die Endung', () {
      final long = '${'a' * 300}.docx';
      final result = sanitizeFilename(long);
      expect(result.length, kMaxFilenameLength);
      expect(result.endsWith('.docx'), isTrue);
    });

    test('Umlaute bleiben erhalten', () {
      expect(sanitizeFilename('Übersicht März.pdf'), 'Übersicht März.pdf');
    });
  });

  group('filenameFromContentDisposition', () {
    test('filename* hat Vorrang', () {
      expect(
        filenameFromContentDisposition(
          "attachment; filename=\"fallback.pdf\"; filename*=UTF-8''%C3%9Cbersicht.pdf",
        ),
        'Übersicht.pdf',
      );
    });

    test('Anführungszeichen und schlichte Form', () {
      expect(
        filenameFromContentDisposition('attachment; filename="a b.pdf"'),
        'a b.pdf',
      );
      expect(
        filenameFromContentDisposition('attachment; filename=plan.xlsx'),
        'plan.xlsx',
      );
      expect(
        filenameFromContentDisposition('ATTACHMENT; FILENAME="Gross.PDF"'),
        'Gross.PDF',
      );
    });

    test('ohne Dateiname', () {
      expect(filenameFromContentDisposition('inline'), isNull);
      expect(filenameFromContentDisposition(null), isNull);
    });
  });

  group('filenameFromUrl', () {
    test('letzter Pfadteil mit Endung', () {
      expect(
        filenameFromUrl('https://x.de/files/Plan%202025.pdf?x=1'),
        'Plan 2025.pdf',
      );
    });

    test('Query-Parameter', () {
      expect(
        filenameFromUrl('https://x.de/download?id=5&filename=a.docx'),
        'a.docx',
      );
    });

    test('keine Endung, blob und data', () {
      expect(filenameFromUrl('https://x.de/file/12345'), isNull);
      expect(filenameFromUrl('blob:https://x.de/abc'), isNull);
      expect(filenameFromUrl('data:text/plain,hi'), isNull);
    });
  });

  group('resolveFilename', () {
    final now = DateTime.fromMillisecondsSinceEpoch(1000);

    test('Header vor Vorschlag vor URL', () {
      expect(
        resolveFilename(
          suggested: 'vorschlag.pdf',
          contentDisposition: 'attachment; filename="header.pdf"',
          url: 'https://x.de/url.pdf',
        ),
        'header.pdf',
      );
      expect(
        resolveFilename(suggested: 'vorschlag.pdf', url: 'https://x.de/u.pdf'),
        'vorschlag.pdf',
      );
      expect(
        resolveFilename(suggested: 'null', url: 'https://x.de/u.pdf'),
        'u.pdf',
      );
    });

    test('unbrauchbare Vorschläge von Android', () {
      expect(isUsefulSuggestedName('download.bin'), isFalse);
      expect(isUsefulSuggestedName('null'), isFalse);
      expect(isUsefulSuggestedName(''), isFalse);
      expect(isUsefulSuggestedName('a.pdf'), isTrue);
    });

    test('Endung aus dem MIME-Typ', () {
      expect(
        resolveFilename(
          url: 'https://x.de/file/42',
          mimeType: 'application/pdf; charset=binary',
          now: now,
        ),
        'download_1000.pdf',
      );
      expect(
        resolveFilename(suggested: 'bericht', mimeType: 'image/png'),
        'bericht.png',
      );
    });

    test('bereinigt das Ergebnis', () {
      expect(
        resolveFilename(contentDisposition: 'attachment; filename="../x.pdf"'),
        'x.pdf',
      );
    });
  });

  test('uniqueFilename zählt hoch', () {
    final existing = {'a.pdf', 'a (1).pdf', 'ohne'};
    expect(uniqueFilename('b.pdf', existing.contains), 'b.pdf');
    expect(uniqueFilename('a.pdf', existing.contains), 'a (2).pdf');
    expect(uniqueFilename('ohne', existing.contains), 'ohne (1)');
  });
}
