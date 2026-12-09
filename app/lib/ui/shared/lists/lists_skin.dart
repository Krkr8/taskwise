import 'package:flutter/material.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../theme/tokens.dart';

/// What a list card on the Lists tab shows.
typedef ListCardData = ({
  TaskList list,
  String typeLabel,
  IconData icon,
  String countLabel,
  VoidCallback onTap,
});

/// What a row in a list shows. [leading] and [trailing] are ready-made
/// controls (a check box, the +1 button); the skin places them.
typedef ItemRowData = ({
  ListItem item,
  String subtitle,
  Widget? leading,
  Widget? trailing,
  Widget? rating,
  VoidCallback onTap,
});

/// The parts of the Lists screens a design styles its own way. The screens
/// themselves (`lists_home_page.dart` and the others) are shared by every
/// design; each design's shell puts its skin in a [ListsSkinScope].
abstract class ListsSkin {
  const ListsSkin();

  /// The big title at the top of the Lists tab.
  Widget pageTitle(BuildContext context, String text);

  Widget listCard(BuildContext context, ListCardData data);

  /// One number in the stats strip.
  Widget statTile(
    BuildContext context, {
    required String label,
    required String value,
  });

  Widget sectionHeader(BuildContext context, String text);

  Widget emptyState(
    BuildContext context, {
    required IconData icon,
    required String text,
  });

  Widget itemRow(BuildContext context, ItemRowData data);

  /// The card around a group of controls on an item's page.
  Widget panel(BuildContext context, {required Widget child});

  /// Width of a list card in the grid on wide screens.
  double get cardExtent => 360;
}

/// Gives the Lists screens below it a [ListsSkin].
class ListsSkinScope extends InheritedWidget {
  const ListsSkinScope({super.key, required this.skin, required super.child});

  final ListsSkin skin;

  static ListsSkin of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ListsSkinScope>()?.skin ??
      const DefaultListsSkin();

  @override
  bool updateShouldNotify(ListsSkinScope oldWidget) => oldWidget.skin != skin;
}

/// Opens [page] keeping the current skin (a pushed route isn't below the
/// shell that set it).
Future<T?> pushListsPage<T>(BuildContext context, Widget page) {
  final skin = ListsSkinScope.of(context);
  return Navigator.of(context).push<T>(
    MaterialPageRoute(
      builder: (_) => ListsSkinScope(skin: skin, child: page),
    ),
  );
}

/// Plain Material, from the theme: what a design without its own skin gets.
class DefaultListsSkin extends ListsSkin {
  const DefaultListsSkin();

  @override
  Widget pageTitle(BuildContext context, String text) =>
      Text(text, style: Theme.of(context).textTheme.headlineMedium);

  @override
  Widget listCard(BuildContext context, ListCardData data) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: data.onTap,
        child: Padding(
          padding: const EdgeInsets.all(Spacing.lg),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: Color(data.list.colorValue),
                foregroundColor: Colors.white,
                child: Icon(data.icon),
              ),
              const SizedBox(width: Spacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      data.list.name,
                      style: Theme.of(context).textTheme.titleMedium,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      '${data.typeLabel} · ${data.countLabel}',
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget statTile(
    BuildContext context, {
    required String label,
    required String value,
  }) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Spacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(value, style: theme.textTheme.headlineSmall),
            Text(
              label,
              style: theme.textTheme.bodySmall,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget sectionHeader(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.fromLTRB(0, Spacing.lg, 0, Spacing.sm),
    child: Text(text, style: Theme.of(context).textTheme.titleSmall),
  );

  @override
  Widget emptyState(
    BuildContext context, {
    required IconData icon,
    required String text,
  }) => Padding(
    padding: const EdgeInsets.all(Spacing.xl),
    child: Column(
      children: [
        Icon(icon, size: 48, color: Theme.of(context).colorScheme.outline),
        const SizedBox(height: Spacing.md),
        Text(text, textAlign: TextAlign.center),
      ],
    ),
  );

  @override
  Widget itemRow(BuildContext context, ItemRowData data) => ListTile(
    leading: data.leading,
    title: Text(data.item.title, overflow: TextOverflow.ellipsis),
    subtitle: data.subtitle.isEmpty && data.rating == null
        ? null
        : Row(
            children: [
              if (data.subtitle.isNotEmpty)
                Flexible(
                  child: Text(data.subtitle, overflow: TextOverflow.ellipsis),
                ),
              if (data.subtitle.isNotEmpty && data.rating != null)
                const SizedBox(width: Spacing.sm),
              ?data.rating,
            ],
          ),
    trailing: data.trailing,
    onTap: data.onTap,
  );

  @override
  Widget panel(BuildContext context, {required Widget child}) => Card(
    child: Padding(padding: const EdgeInsets.all(Spacing.md), child: child),
  );
}
