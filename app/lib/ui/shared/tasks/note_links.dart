import 'package:flutter/material.dart';
import 'package:taskwise_shared/taskwise_shared.dart';
import 'package:url_launcher/url_launcher.dart';

import '../common/messages.dart';
import '../theme/tokens.dart';
import 'labels.dart';

/// The web links in a note, under its field, each opening in the browser.
/// Nothing while there are none.
class NoteLinks extends StatelessWidget {
  const NoteLinks({super.key, required this.notes});

  final TextEditingController notes;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: notes,
    builder: (context, _) => TextLinks(notes.text),
  );
}

/// The web links in [text], as buttons.
class TextLinks extends StatelessWidget {
  const TextLinks(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final links = findLinks(text);
    if (links.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: Spacing.sm),
      child: Wrap(
        spacing: Spacing.sm,
        runSpacing: Spacing.xs,
        children: [
          for (final link in links)
            ActionChip(
              avatar: const Icon(Icons.open_in_new, size: 16),
              tooltip: context.l10n.openLink,
              label: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 260),
                // An address reads from left to right, in Arabic too.
                child: Text(
                  linkLabel(link),
                  textDirection: TextDirection.ltr,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              onPressed: () => _open(context, link),
            ),
        ],
      ),
    );
  }

  static Future<void> _open(BuildContext context, Uri link) async {
    var opened = false;
    try {
      opened = await launchUrl(link, mode: LaunchMode.externalApplication);
    } on Exception {
      // No browser here.
    }
    if (!opened && context.mounted) {
      showMessage(context, context.l10n.linkFailed);
    }
  }
}
