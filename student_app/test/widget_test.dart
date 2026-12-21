import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:student_app/core/file_actions.dart';
import 'package:student_app/core/theme.dart';

// The full app needs Firebase, so these tests cover logic and widgets that
// work without it.
void main() {
  group('file safety helpers', () {
    test('only this app\'s Cloudinary files are trusted', () {
      expect(isTrustedMediaUrl('https://res.cloudinary.com/dbysov7of/raw/upload/v1/notes/a.pdf'), isTrue);
      expect(isTrustedMediaUrl('http://res.cloudinary.com/dbysov7of/raw/upload/v1/notes/a.pdf'), isFalse);
      expect(isTrustedMediaUrl('https://res.cloudinary.com/someone-else/raw/upload/a.pdf'), isFalse);
      expect(isTrustedMediaUrl('https://evil.example.com/dbysov7of/a.pdf'), isFalse);
      expect(isTrustedMediaUrl('not a url'), isFalse);
    });

    test('file names cannot escape the download folder', () {
      expect(sanitizeFileName('../../etc/passwd'), isNot(contains('/')));
      expect(sanitizeFileName('../../etc/passwd'), isNot(contains('..')));
      expect(sanitizeFileName(''), 'file');
      expect(sanitizeFileName('Lecture 3.pdf'), 'Lecture 3.pdf');
    });

    test('extension detection', () {
      expect(extFromUrl('https://x.com/a/b/file.pdf', ''), 'pdf');
      expect(extFromUrl('https://x.com/a/b/file#ext=docx', ''), 'docx');
      expect(extFromUrl('https://x.com/a/b/file', 'Notes.PPTX'), 'pptx');
      expect(extFromUrl('https://x.com/a/b/file', 'Notes'), 'bin');
    });

    test('installable files are blocked', () {
      expect(blockedFileExtensions, containsAll(['apk', 'exe', 'sh']));
      expect(blockedFileExtensions.contains('pdf'), isFalse);
    });
  });

  test('avatar initials', () {
    expect(MeetraAvatar.initialsOf('Syed Numan Shah'), 'SS');
    expect(MeetraAvatar.initialsOf('ayesha'), 'A');
    expect(MeetraAvatar.initialsOf(''), '?');
  });

  testWidgets('gradient button reacts to taps and shows a loader', (tester) async {
    var taps = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(child: GradientButton(label: 'Go', onPressed: () => taps++)),
      ),
    ));
    await tester.tap(find.text('Go'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(taps, 1);

    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: Center(child: GradientButton(label: 'Go', onPressed: null, isLoading: true)),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(MeetraLoader), findsOneWidget);
  });

  testWidgets('splash logo animation paints at every stage', (tester) async {
    for (final p in [0.0, 0.3, 0.6, 0.9, 1.0]) {
      await tester.pumpWidget(MaterialApp(home: Center(child: MeetraLogoMark(size: 120, progress: p))));
      expect(tester.takeException(), isNull);
    }
  });
}
