import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:duo_connect/screens/setup_required_screen.dart';

void main() {
  testWidgets('Unconfigured app starts without Firebase and explains setup', (
    tester,
  ) async {
    await tester.pumpWidget(const SetupRequiredApp());
    await tester.pumpAndSettle();
    expect(find.text('DuoConnect'), findsOneWidget);
    expect(find.text('Your private space is almost ready'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Setup message fits a small phone at large text size', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(const SetupRequiredApp());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
