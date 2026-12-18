import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> acceptProcessing(WidgetTester tester) async {
  await tester.pumpAndSettle();
  final confirm = find.byKey(const Key('confirm-processing'));
  expect(confirm, findsOneWidget);
  await tester.tap(confirm);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}
