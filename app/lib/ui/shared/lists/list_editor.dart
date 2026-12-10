import 'package:flutter/material.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../tasks/labels.dart';
import '../theme/tokens.dart';

typedef ListEditorResult = ({String name, int colorValue});

/// Asks for a Watch later list's name and colour. With [list] it edits that
/// list.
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
  late int _color = widget.list?.colorValue ?? categoryPalette[4];

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    Navigator.of(context).pop((name: name, colorValue: _color));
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
