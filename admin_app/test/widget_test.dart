import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:admin_app/core/theme.dart';

// The full app needs Firebase, so these tests cover the shared UI pieces
// that work without it.
void main() {
  test('initials are built from first and last name', () {
    expect(MeetraAvatar.initialsOf('Syed Numan Shah'), 'SS');
    expect(MeetraAvatar.initialsOf('numan'), 'N');
    expect(MeetraAvatar.initialsOf('   '), '?');
  });

  testWidgets('loader and logo render', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: Column(children: [MeetraLoader(), MeetraLogoMark(size: 64)]),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(MeetraLoader), findsOneWidget);
    expect(find.byType(MeetraLogoMark), findsOneWidget);
  });
}
