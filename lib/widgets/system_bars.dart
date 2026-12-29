// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'dart:ui' show ImageFilter;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// The status bar and navigation bar for a screen of this [brightness]:
/// see-through, with dark icons on a light screen and light icons on a dark
/// one.
///
/// Android picks the icons' colour from the app, not from what is drawn
/// behind them. Left to guess, Flutter takes a see-through title bar for a
/// dark one and gives it white icons, which can't be read on Kancil's
/// light paper.
SystemUiOverlayStyle systemBarsStyle(Brightness brightness) {
  final icons = brightness == Brightness.light
      ? Brightness.dark
      : Brightness.light;
  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: icons,
    // iOS names the bar's background instead of its icons.
    statusBarBrightness: brightness,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarDividerColor: Colors.transparent,
    systemNavigationBarIconBrightness: icons,
    systemNavigationBarContrastEnforced: false,
  );
}

/// Frosted paper behind the status bar, so what scrolls under it shows
/// through, softly, without getting in the way of the clock and icons.
/// It goes in a [Stack] that fills the screen.
class StatusBarScrim extends StatelessWidget {
  const StatusBarScrim({super.key});

  /// How much of the paper colour covers what scrolls underneath.
  static const opacity = 0.45;

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.paddingOf(context).top;
    final paper = Theme.of(context).colorScheme.surface;
    return Positioned(
      key: const Key('status-bar-scrim'),
      top: 0,
      left: 0,
      right: 0,
      height: height,
      // Always positioned, even with no status bar, so that it never sets
      // the size of the stack it sits in.
      child: height <= 0
          ? const SizedBox.shrink()
          : IgnorePointer(
              child: ClipRect(
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
                  child: ColoredBox(color: paper.withValues(alpha: opacity)),
                ),
              ),
            ),
    );
  }
}
