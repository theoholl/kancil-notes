// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kancil/main.dart';
import 'package:kancil/models/block.dart';
import 'package:kancil/models/note.dart';
import 'package:kancil/storage/note_store.dart';
import 'package:material_ui/material_ui.dart';

import 'support/memory_note_store.dart';

const _statusBar = 40.0;

MemoryNoteStore storeWithNotes(int count) {
  final store = MemoryNoteStore();
  for (var i = 0; i < count; i++) {
    store.files['n$i'] = encodeNote(
      Note(
        id: 'n$i',
        title: 'Note $i',
        blocks: [TextBlock(text: 'Text of note $i')],
        created: DateTime(2026, 12, 1 + i),
      ),
    );
  }
  return store;
}

/// A phone with a status bar along its top.
void phone(WidgetTester tester, {Brightness brightness = Brightness.light}) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(400, 800);
  tester.view.padding = const FakeViewPadding(top: _statusBar);
  tester.view.viewPadding = const FakeViewPadding(top: _statusBar);
  tester.platformDispatcher.platformBrightnessTestValue = brightness;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
}

/// The style that the screen asks for under the status bar, as Flutter
/// works it out when it sends it to Android.
SystemUiOverlayStyle? statusBarStyle(WidgetTester tester) {
  final layer = tester.binding.renderViews.first.debugLayer!;
  return layer.find<SystemUiOverlayStyle>(const Offset(200, _statusBar / 2));
}

void main() {
  testWidgets('the status bar has dark icons on the light home screen', (
    tester,
  ) async {
    phone(tester);
    await tester.pumpWidget(KancilApp(store: storeWithNotes(3)));
    await tester.pumpAndSettle();
    expect(statusBarStyle(tester)?.statusBarIconBrightness, Brightness.dark);
    expect(statusBarStyle(tester)?.statusBarColor, Colors.transparent);
  });

  testWidgets('and light icons in dark mode', (tester) async {
    phone(tester, brightness: Brightness.dark);
    await tester.pumpWidget(KancilApp(store: storeWithNotes(3)));
    await tester.pumpAndSettle();
    expect(statusBarStyle(tester)?.statusBarIconBrightness, Brightness.light);
  });

  testWidgets('an open note keeps dark icons under its see-through bar', (
    tester,
  ) async {
    phone(tester);
    await tester.pumpWidget(KancilApp(store: storeWithNotes(3)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Note 2'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Note options'), findsOneWidget);
    expect(statusBarStyle(tester)?.statusBarIconBrightness, Brightness.dark);
  });

  testWidgets('the empty list has dark icons too', (tester) async {
    phone(tester);
    await tester.pumpWidget(KancilApp(store: MemoryNoteStore()));
    await tester.pumpAndSettle();
    expect(statusBarStyle(tester)?.statusBarIconBrightness, Brightness.dark);
    // The to-do card still starts below the status bar.
    expect(tester.getTopLeft(find.text('To do')).dy, greaterThan(_statusBar));
  });

  testWidgets('notes scroll up under a see-through status bar', (tester) async {
    phone(tester);
    await tester.pumpWidget(KancilApp(store: storeWithNotes(12)));
    await tester.pumpAndSettle();

    final scrim = find.byKey(const Key('status-bar-scrim'));
    expect(scrim, findsOneWidget);
    expect(tester.getRect(scrim), const Rect.fromLTWH(0, 0, 400, _statusBar));

    // At first the greeting sits below the status bar, as it always did.
    final greeting = find.text('Kancil');
    expect(tester.getTopLeft(greeting).dy, greaterThan(_statusBar));

    // Scrolled, the list runs on up behind the status bar instead of
    // stopping short of it.
    final before = tester.getTopLeft(greeting).dy;
    await tester.drag(find.byType(ListView), Offset(0, -before));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byType(ListView)).dy, 0);
    expect(tester.getTopLeft(greeting).dy, lessThan(_statusBar));
    expect(tester.getBottomLeft(greeting).dy, greaterThan(0));
  });
}
