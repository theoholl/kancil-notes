// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'package:material_ui/material_ui.dart';

/// Whether an Undo bar should stay up until it is closed, rather than go
/// away by itself after a few seconds.
///
/// With TalkBack, Switch Access or another accessibility service that
/// moves focus item by item, a few seconds is often not enough to reach the
/// Undo button. Flutter used to keep such bars up by itself, but no longer
/// does once `persist` is set, so Kancil asks here.
bool keepUndoBar(BuildContext context) =>
    MediaQuery.accessibleNavigationOf(context);

/// Shows [message] with an Undo button that calls [onUndo], in place of
/// any bar already showing. It goes away by itself after [duration],
/// unless [keepUndoBar] says a person needs time to reach Undo.
///
/// Pass [messenger] when [context] may be gone by the time the bar is
/// shown.
ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showUndoBar(
  BuildContext context,
  String message,
  VoidCallback onUndo, {
  Duration duration = const Duration(seconds: 5),
  ScaffoldMessengerState? messenger,
}) {
  final keep = keepUndoBar(context);
  messenger ??= ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  return messenger.showSnackBar(
    SnackBar(
      content: Text(message),
      persist: keep,
      showCloseIcon: keep,
      duration: duration,
      action: SnackBarAction(label: 'Undo', onPressed: onUndo),
    ),
  );
}
