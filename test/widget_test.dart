import 'dart:io';
import 'package:fieldlog/main.dart';
import 'package:fieldlog/storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('photos stay pending when only the text was acknowledged', () {
    final row = {
      'id': 'a',
      'photo': [1, 2, 3],
    };
    expect(acknowledged(row, {'id': 'a'}), isFalse);
    expect(acknowledged(row, {'id': 'b', 'photoSaved': true}), isFalse);
    expect(acknowledged(row, {'id': 'a', 'photoSaved': true}), isTrue);
    expect(acknowledged({'id': 'a'}, {'id': 'a'}), isTrue);
  });
  test(
    'lost acknowledgement keeps only the outstanding ID for retry',
    () async {
      final rows = <Visit>[
        {'id': 'a'},
        {'id': 'b'},
      ];
      final marked = <String>[];
      final attempts = <Object?>[];
      Future<void> run() => flush(
        rows.where((v) => !marked.contains(v['id'])).toList(),
        (row) async {
          attempts.add(row['id']);
          if (attempts.length == 2) throw const SocketException('Disconnected');
        },
        (id) async {
          marked.add(id);
        },
      );
      await expectLater(run(), throwsA(isA<SocketException>()));
      expect(marked, ['a']);
      await run();
      expect(attempts, ['a', 'b', 'b']);
      expect(marked, ['a', 'b']);
    },
  );
  testWidgets('requires shop and outcome and trims the saved shop', (
    tester,
  ) async {
    final saved = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: LogVisit(
          save: (a, b, c, photo) async {
            expect(photo, isNull);
            saved.addAll([a, b, c]);
          },
        ),
      ),
    );
    await tester.ensureVisible(find.text('Save visit'));
    await tester.tap(find.text('Save visit'));
    await tester.pump();
    expect(find.text('Choose an outcome'), findsOneWidget);
    expect(saved, isEmpty);
    await tester.enterText(find.byType(TextFormField).first, ' Corner shop ');
    await tester.ensureVisible(find.text('Closed'));
    await tester.tap(find.text('Closed'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Save visit'));
    await tester.tap(find.text('Save visit'));
    await tester.pumpAndSettle();
    expect(saved, ['Corner shop', 'Closed', '']);
  });
}
