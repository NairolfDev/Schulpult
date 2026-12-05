import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:units/core/api/school_search_client.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/theme/app_theme.dart';
import 'package:units/core/widgets/common.dart';
import 'package:units/l10n/l10n.dart';
import 'package:units/state/app_scope.dart';

/// Search the public WebUntis school directory.
class SchoolSearchScreen extends StatefulWidget {
  const SchoolSearchScreen({super.key, this.client});

  /// Injected for tests.
  final SchoolSearchClient? client;

  @override
  State<SchoolSearchScreen> createState() => _SchoolSearchScreenState();
}

enum _SearchState { idle, loading, results, tooMany, unavailable }

class _SchoolSearchScreenState extends State<SchoolSearchScreen> {
  late final SchoolSearchClient _client = widget.client ?? SchoolSearchClient();
  final TextEditingController _query = TextEditingController();
  Timer? _debounce;
  _SearchState _state = _SearchState.idle;
  List<SchoolSearchResult> _results = const [];
  int _requestId = 0;

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    if (widget.client == null) _client.close();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    if (value.trim().length < 3) {
      setState(() {
        _state = _SearchState.idle;
        _results = const [];
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () => _search(value));
  }

  Future<void> _search(String value) async {
    final id = ++_requestId;
    setState(() => _state = _SearchState.loading);
    try {
      final results = await _client.search(value);
      if (!mounted || id != _requestId) return;
      setState(() {
        _results = results;
        _state = _SearchState.results;
      });
    } on SchoolSearchTooManyResults {
      if (!mounted || id != _requestId) return;
      setState(() => _state = _SearchState.tooMany);
    } catch (_) {
      if (!mounted || id != _requestId) return;
      setState(() => _state = _SearchState.unavailable);
    }
  }

  void _pick(SchoolSearchResult school) {
    AppScope.read(context).selectDraftSchool(school);
    context.go('/login');
  }

  void _manual() {
    AppScope.read(context).selectDraftSchool(null);
    context.go('/login?manual=1');
  }

  void _back() {
    final controller = AppScope.read(context);
    if (controller.isAddingProfile) {
      controller.cancelAddProfile();
    } else {
      context.go('/welcome');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final theme = Theme.of(context);

    Widget body;
    switch (_state) {
      case _SearchState.idle:
        body = EmptyState(
          icon: Icons.school_outlined,
          title: l10n.schoolSearchTitle,
          message: l10n.schoolSearchMinChars,
        );
      case _SearchState.loading:
        body = Column(
          children: [
            for (var i = 0; i < 4; i++)
              const Padding(
                padding: EdgeInsets.only(bottom: 10),
                child: SkeletonBox(height: 64, radius: 16),
              ),
          ],
        );
      case _SearchState.tooMany:
        body = EmptyState(
          icon: Icons.filter_alt_outlined,
          title: l10n.schoolSearchTooMany,
        );
      case _SearchState.unavailable:
        body = EmptyState(
          icon: Icons.cloud_off_outlined,
          title: l10n.schoolSearchUnavailable,
          action: FilledButton.tonal(
            onPressed: _manual,
            child: Text(l10n.schoolSearchManualTitle),
          ),
        );
      case _SearchState.results:
        body = _results.isEmpty
            ? EmptyState(icon: Icons.search_off, title: l10n.schoolSearchNoResults)
            : Column(
                children: [
                  for (final school in _results)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: SectionCard(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        onTap: () => _pick(school),
                        child: Row(
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: colors.accent.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(Icons.school, color: colors.accent),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    school.displayName,
                                    style: theme.textTheme.titleSmall,
                                  ),
                                  if (school.address.isNotEmpty)
                                    Text(
                                      school.address,
                                      style: theme.textTheme.bodySmall,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  Text(
                                    school.server,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: colors.textTertiary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Icon(Icons.chevron_right, color: colors.textTertiary),
                          ],
                        ),
                      ),
                    ),
                ],
              );
    }

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: l10n.commonBack,
          icon: const Icon(Icons.arrow_back),
          onPressed: _back,
        ),
        title: Text(l10n.schoolSearchTitle),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              children: [
                TextField(
                  controller: _query,
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  onChanged: _onChanged,
                  onSubmitted: (v) {
                    _debounce?.cancel();
                    if (v.trim().length >= 3) unawaited(_search(v));
                  },
                  decoration: InputDecoration(
                    hintText: l10n.schoolSearchHint,
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _query.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: l10n.commonClose,
                            icon: const Icon(Icons.close),
                            onPressed: () {
                              _query.clear();
                              _onChanged('');
                            },
                          ),
                  ),
                ),
                const SizedBox(height: 16),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  child: KeyedSubtree(key: ValueKey(_state), child: body),
                ),
                const SizedBox(height: 8),
                Center(
                  child: TextButton.icon(
                    onPressed: _manual,
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: Text(l10n.schoolSearchManual),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
