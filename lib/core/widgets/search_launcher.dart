import 'package:material_ui/material_ui.dart';
import 'package:units/l10n/l10n.dart';

/// Provided by the app shell: opens the global search. Page headers show a
/// search button whenever one is present.
class SearchLauncher extends InheritedWidget {
  const SearchLauncher({super.key, required this.onOpen, required super.child});

  final VoidCallback onOpen;

  static SearchLauncher? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SearchLauncher>();

  @override
  bool updateShouldNotify(SearchLauncher oldWidget) => oldWidget.onOpen != onOpen;
}

/// Magnifier button that opens the global search (hidden without launcher).
class SearchIconButton extends StatelessWidget {
  const SearchIconButton({super.key});

  @override
  Widget build(BuildContext context) {
    final launcher = SearchLauncher.maybeOf(context);
    if (launcher == null) return const SizedBox.shrink();
    return IconButton(
      tooltip: '${context.l10n.searchTitle} (Ctrl+K)',
      onPressed: launcher.onOpen,
      icon: const Icon(Icons.search_rounded),
    );
  }
}
