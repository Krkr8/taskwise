import 'package:flutter/material.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../tasks/labels.dart';
import '../theme/tokens.dart';
import 'list_labels.dart';

typedef ListEditorResult = ({String name, ListType type, int colorValue});

/// Asks for a list's name, type and colour. With [list] it edits that list
/// (its type can't change once it has items, so the type chips are hidden).
Future<ListEditorResult?> showListEditor(
  BuildContext context, {
  TaskList? list,
}) => showDialog<ListEditorResult>(
  context: context,
  builder: (_) => _ListEditor(list: list),
);

class _ListEditor extends StatefulWidget {
  const _ListEditor({this.list});

  final TaskList? list;

  @override
  State<_ListEditor> createState() => _ListEditorState();
}

class _ListEditorState extends State<_ListEditor> {
  late final _name = TextEditingController(text: widget.list?.name ?? '');
  late ListType _type = widget.list?.type ?? ListType.series;
  late int _color = widget.list?.colorValue ?? categoryPalette[4];

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    Navigator.of(context).pop((name: name, type: _type, colorValue: _color));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(widget.list == null ? l10n.listsAdd : l10n.listsEdit),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _name,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: l10n.listsName),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _save(),
            ),
            if (widget.list == null) ...[
              const SizedBox(height: Spacing.lg),
              Text(
                l10n.listsType,
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: Spacing.sm),
              Wrap(
                spacing: Spacing.sm,
                runSpacing: Spacing.sm,
                children: [
                  for (final type in ListType.values)
                    ChoiceChip(
                      avatar: Icon(listTypeIcon(type), size: 18),
                      label: Text(l10n.listTypeName(type)),
                      selected: _type == type,
                      onSelected: (_) => setState(() => _type = type),
                    ),
                ],
              ),
            ],
            const SizedBox(height: Spacing.lg),
            Wrap(
              spacing: Spacing.sm,
              runSpacing: Spacing.sm,
              children: [
                for (final color in categoryPalette)
                  Semantics(
                    button: true,
                    selected: color == _color,
                    child: InkResponse(
                      onTap: () => setState(() => _color = color),
                      child: CircleAvatar(
                        radius: 16,
                        backgroundColor: Color(color),
                        child: color == _color
                            ? const Icon(
                                Icons.check,
                                size: 18,
                                color: Colors.white,
                              )
                            : null,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: _name.text.trim().isEmpty ? null : _save,
          child: Text(l10n.save),
        ),
      ],
    );
  }
}
