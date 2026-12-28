// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/inline_styles.dart';
import '../readable_width.dart';
import 'styled_text_controller.dart';

/// Bold, italic, link and bullet buttons for the text block being edited. When the
/// cursor is in a link, the bar also shows its address, which opens it,
/// and a button to remove it.
class FormattingBar extends StatelessWidget {
  const FormattingBar({
    super.key,
    required this.controller,
    required this.onEditLink,
    required this.onOpenLink,
  });

  final StyledTextController controller;

  /// Adds a link to the selection, or changes the link the cursor is in.
  final VoidCallback onEditLink;
  final ValueChanged<String> onOpenLink;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget button({
      required Key key,
      required IconData icon,
      required String tooltip,
      required bool on,
      required VoidCallback onPressed,
    }) => IconButton(
      key: key,
      tooltip: tooltip,
      icon: Icon(icon),
      isSelected: on,
      style: IconButton.styleFrom(
        backgroundColor: on ? theme.colorScheme.secondaryContainer : null,
        foregroundColor: on
            ? theme.colorScheme.onSecondaryContainer
            : theme.colorScheme.onSurfaceVariant,
      ),
      onPressed: onPressed,
    );
    Widget style(String style, IconData icon, String tooltip) => button(
      key: Key('format-$style'),
      icon: icon,
      tooltip: tooltip,
      on: controller.isActive(style),
      onPressed: () => controller.toggle(style),
    );

    // Tapping the bar must not count as tapping outside the text field.
    return TextFieldTapRegion(
      child: Material(
        color: theme.colorScheme.surfaceContainer,
        child: SafeArea(
          top: false,
          // On a wide screen the buttons line up with the note's sheet.
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: readableWidth),
              child: SizedBox(
                height: 48,
                child: ListenableBuilder(
                  listenable: controller,
                  builder: (context, _) {
                    final link = controller.link;
                    return Row(
                      children: [
                        const SizedBox(width: 12),
                        style(InlineStyle.bold, Icons.format_bold, 'Bold'),
                        style(
                          InlineStyle.italic,
                          Icons.format_italic,
                          'Italic',
                        ),
                        button(
                          key: const Key('format-link'),
                          icon: Icons.link,
                          tooltip: link == null ? 'Add link' : 'Edit link',
                          on: link != null,
                          onPressed: onEditLink,
                        ),
                        button(
                          key: const Key('format-bullets'),
                          icon: Icons.format_list_bulleted,
                          tooltip: 'Bulleted list',
                          on: controller.isBulletLine,
                          onPressed: controller.toggleBullets,
                        ),
                        if (link != null) ...[
                          const SizedBox(width: 4),
                          Expanded(
                            child: Tooltip(
                              message: 'Open link',
                              child: TextButton.icon(
                                key: const Key('open-link'),
                                onPressed: () => onOpenLink(link.url),
                                icon: const Icon(Icons.open_in_new, size: 18),
                                label: Text(
                                  displayUrl(link.url),
                                  overflow: TextOverflow.ellipsis,
                                ),
                                style: TextButton.styleFrom(
                                  alignment: Alignment.centerLeft,
                                ),
                              ),
                            ),
                          ),
                          IconButton(
                            key: const Key('remove-link'),
                            tooltip: 'Remove link',
                            icon: const Icon(Icons.link_off),
                            color: theme.colorScheme.onSurfaceVariant,
                            onPressed: () =>
                                controller.removeLink(link.start, link.end),
                          ),
                          const SizedBox(width: 4),
                        ],
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A link's address without `https://` and `www.`, for showing.
String displayUrl(String url) => url
    .replaceFirst(RegExp(r'^https?://'), '')
    .replaceFirst(RegExp(r'^www\.'), '')
    .replaceFirst(RegExp(r'/$'), '');

/// Turns what was typed as an address into a full one: `example.com`
/// becomes `https://example.com`, and `ana@example.com` an email link.
/// Returns null when nothing was typed.
String? normalizeUrl(String input) {
  final url = input.trim();
  if (url.isEmpty) return null;
  if (RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*://').hasMatch(url) ||
      RegExp(r'^(mailto|tel):', caseSensitive: false).hasMatch(url)) {
    return url;
  }
  if (RegExp(r'^[^\s@/:]+@[^\s@/:]+\.[^\s@/:]+$').hasMatch(url)) {
    return 'mailto:$url';
  }
  return 'https://$url';
}

/// Whether Kancil will open [url]: a web address with a host, or an email
/// or phone link. Anything else (such as `javascript:` in a note file from
/// elsewhere) is shown but not opened.
bool isOpenableUrl(String url) {
  if (RegExp(r'\s').hasMatch(url)) return false;
  final uri = Uri.tryParse(url);
  if (uri == null) return false;
  switch (uri.scheme.toLowerCase()) {
    case 'http' || 'https':
      return uri.host == 'localhost' ||
          RegExp(r'^[^.]+(\.[^.]+)+$').hasMatch(uri.host);
    case 'mailto' || 'tel':
      return uri.path.isNotEmpty;
    default:
      return false;
  }
}

/// Shows a sheet that asks for a link's address and, when [askLabel] is
/// set, the text to show for it. [url] is the address so far, when editing
/// a link. A new link starts with a web address from the clipboard.
Future<({String url, String? label})?> showLinkSheet(
  BuildContext context, {
  String? url,
  bool askLabel = false,
}) async {
  var start = url;
  if (start == null) {
    try {
      final clip = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
      if (clip != null && RegExp(r'^https?://\S+$').hasMatch(clip.trim())) {
        start = clip.trim();
      }
    } on Exception {
      // No clipboard here; start empty.
    }
  }
  if (!context.mounted) return null;
  return showModalBottomSheet<({String url, String? label})>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) =>
        _LinkSheet(url: start, editing: url != null, askLabel: askLabel),
  );
}

class _LinkSheet extends StatefulWidget {
  const _LinkSheet({
    required this.url,
    required this.editing,
    required this.askLabel,
  });

  final String? url;
  final bool editing;
  final bool askLabel;

  @override
  State<_LinkSheet> createState() => _LinkSheetState();
}

class _LinkSheetState extends State<_LinkSheet> {
  late final _url = TextEditingController(text: widget.url ?? '');
  final _label = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    _url.addListener(() => setState(() => _error = null));
    _label.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _url.dispose();
    _label.dispose();
    super.dispose();
  }

  void _save() {
    final url = normalizeUrl(_url.text);
    if (url == null) return;
    if (!isOpenableUrl(url)) {
      setState(() => _error = 'Enter a web address, like example.com');
      return;
    }
    final label = _label.text.trim();
    Navigator.pop(context, (
      url: url,
      label: widget.askLabel ? (label.isEmpty ? displayUrl(url) : label) : null,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final canSave = _url.text.trim().isNotEmpty;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        0,
        24,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.editing ? 'Edit link' : 'Add link',
            style: theme.textTheme.titleLarge,
          ),
          const SizedBox(height: 16),
          TextField(
            key: const Key('link-url'),
            controller: _url,
            autofocus: true,
            keyboardType: TextInputType.url,
            autocorrect: false,
            textInputAction: widget.askLabel
                ? TextInputAction.next
                : TextInputAction.done,
            decoration: InputDecoration(
              labelText: 'Web address',
              hintText: 'example.com',
              prefixIcon: const Icon(Icons.link),
              border: const OutlineInputBorder(),
              errorText: _error,
            ),
            // Keep focus here when the address is refused.
            onEditingComplete: widget.askLabel ? null : _save,
          ),
          if (widget.askLabel) ...[
            const SizedBox(height: 12),
            TextField(
              key: const Key('link-label'),
              controller: _label,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.done,
              decoration: const InputDecoration(
                labelText: 'Text to show (optional)',
                border: OutlineInputBorder(),
              ),
              onEditingComplete: _save,
            ),
          ],
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              const SizedBox(width: 8),
              FilledButton(
                key: const Key('link-save'),
                onPressed: canSave ? _save : null,
                child: const Text('Save'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
