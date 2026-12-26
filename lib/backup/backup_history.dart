// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'package:shared_preferences/shared_preferences.dart';

/// When the last backup was saved, and where.
class LastBackup {
  const LastBackup({required this.at, this.place});

  final DateTime at;
  final String? place;

  static const _atKey = 'kancil.backup.lastAt';
  static const _placeKey = 'kancil.backup.lastPlace';

  /// The last backup saved on this phone, or null if there is none.
  static Future<LastBackup?> read() async {
    final prefs = await SharedPreferences.getInstance();
    final at = DateTime.tryParse(prefs.getString(_atKey) ?? '');
    if (at == null) return null;
    return LastBackup(at: at.toLocal(), place: prefs.getString(_placeKey));
  }

  Future<void> write() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_atKey, at.toUtc().toIso8601String());
    if (place == null) {
      await prefs.remove(_placeKey);
    } else {
      await prefs.setString(_placeKey, place!);
    }
  }
}
