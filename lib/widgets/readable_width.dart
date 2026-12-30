// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'package:material_ui/material_ui.dart';

/// The widest the notes list, a note's sheet and the other screens' content
/// get. On a tablet, in landscape or on a desktop window, lines of text
/// longer than this are hard to follow, so the content stays this wide in
/// the middle and the batik fills the sides.
const double readableWidth = 720;

/// How much room to leave on each side of content in a space [width] wide,
/// so that the content is at most [readableWidth] wide: nothing on a phone.
double readableSide(double width, {double max = readableWidth}) =>
    width > max ? (width - max) / 2 : 0;

/// Puts the floating button at the end of the content's column rather than
/// at the screen's edge, so on a wide screen it stays by the notes.
class ReadableEndFloatFabLocation extends StandardFabLocation
    with FabEndOffsetX, FabFloatOffsetY {
  const ReadableEndFloatFabLocation();

  @override
  double getOffsetX(
    ScaffoldPrelayoutGeometry scaffoldGeometry,
    double adjustment,
  ) {
    final x = super.getOffsetX(scaffoldGeometry, adjustment);
    final side = readableSide(scaffoldGeometry.scaffoldSize.width);
    return switch (scaffoldGeometry.textDirection) {
      TextDirection.ltr => x - side,
      TextDirection.rtl => x + side,
    };
  }

  @override
  String toString() => 'ReadableEndFloatFabLocation';
}
