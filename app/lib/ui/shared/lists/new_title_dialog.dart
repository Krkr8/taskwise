import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../tasks/labels.dart';
import 'list_labels.dart';

/// A new title from [showNewTitleDialog]: its name and how many seasons of
/// how many episodes it starts with (a film: one season, its parts as the
/// episodes). A blank episode count is null: asked for later.
typedef NewTitle = ({String title, int seasons, int? episodes});

/// Asks for the name of a new series, anime or film, with its number of
/// seasons and episodes in each (a film: its number of parts). Null when
/// cancelled.
Future<NewTitle?> showNewTitleDialog(BuildContext context, ListType type) =>
    showDialog<NewTitle>(
      context: context,
      builder: (_) => _NewTitleDialog(type: type),
    );

class _NewTitleDialog extends StatefulWidget {
  const _NewTitleDialog({required this.type});

  final ListType type;

  @override
  State<_NewTitleDialog> createState() => _NewTitleDialogState();
}

class _NewTitleDialogState extends State<_NewTitleDialog> {
  final _name = TextEditingController();
  final _seasons = TextEditingController(text: '1');
  final _episodes = TextEditingController();
  final _parts = TextEditingController(text: '1');

  bool get _film => widget.type == ListType.films;

  @override
  void dispose() {
    _name.dispose();
    _seasons.dispose();
    _episodes.dispose();
    _parts.dispose();
    super.dispose();
  }

  /// A whole number from 1 to [max]; null when blank; -1 when wrong.
  static int? _count(TextEditingController field, int max) {
    final text = field.text.trim();
    if (text.isEmpty) return null;
    final n = int.tryParse(text);
    return n != null && n > 0 && n <= max ? n : -1;
  }

  NewTitle? get _result {
    final name = _name.text.trim();
    if (name.isEmpty) return null;
    if (_film) {
      final parts = _count(_parts, 100);
      if (parts == -1) return null;
      return (title: name, seasons: 1, episodes: parts ?? 1);
    }
    final seasons = _count(_seasons, 100);
    final episodes = _count(_episodes, 2000);
    if (seasons == -1 || episodes == -1) return null;
    return (title: name, seasons: seasons ?? 0, episodes: episodes);
  }

  void _save() {
    final result = _result;
    if (result != null) Navigator.of(context).pop(result);
  }

  Widget _number(Key key, TextEditingController controller, String label) =>
      Padding(
        padding: const EdgeInsets.only(top: 12),
        child: TextField(
          key: key,
          controller: controller,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(labelText: label),
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _save(),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(switch (widget.type) {
        ListType.anime => l10n.listsNewAnime,
        ListType.series => l10n.listsNewSeries,
        _ => l10n.listsNewFilm,
      }),
      content: SingleChildScrollView(
        // As wide as the screen allows, so no label is cut short.
        child: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                key: const ValueKey('title-name'),
                controller: _name,
                autofocus: true,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: l10n.listsName,
                  prefixIcon: Icon(listTypeIcon(widget.type)),
                ),
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _save(),
              ),
              if (_film)
                _number(
                  const ValueKey('title-parts'),
                  _parts,
                  l10n.listsPartsCount,
                )
              else ...[
                _number(
                  const ValueKey('title-seasons'),
                  _seasons,
                  l10n.listsSeasons,
                ),
                _number(
                  const ValueKey('title-episodes'),
                  _episodes,
                  l10n.listsEpisodesPerSeason,
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: _result == null ? null : _save,
          child: Text(l10n.save),
        ),
      ],
    );
  }
}
