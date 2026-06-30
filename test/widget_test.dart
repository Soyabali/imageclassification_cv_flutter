// Basic smoke test: the app boots into the weather-themed splash screen.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:image_classification/main.dart';

void main() {
  testWidgets('App boots and shows the splash branding', (tester) async {
    await tester.pumpWidget(const WeatherVisionApp());

    // The splash screen shows the app name and a loading indicator.
    expect(find.text('WeatherVision'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsWidgets);
  });
}
