import 'dart:async';
import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:units/core/models/grades.dart';
import 'package:units/core/services/grade_calculator.dart';
import 'package:units/core/theme/app_theme.dart';
import 'package:units/core/widgets/common.dart';
import 'package:units/features/grades/grade_entry_editor.dart';
import 'package:units/features/grades/grade_prompt_sheet.dart';
import 'package:units/features/grades/grade_widgets.dart';
import 'package:units/features/eduvidual/materials_ui.dart';
import 'package:units/l10n/l10n.dart';
import 'package:units/state/app_controller.dart';
import 'package:units/state/app_scope.dart';

/// Grade book: subject averages, all entries and self-assessment statistics.
class GradesScreen extends StatelessWidget {
  const GradesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final l10n = context.l10n;
    final book = controller.gradeBook;
    final overall = GradeCalculator.overallAverage(book);
    final graded = book.entries.where((e) => e.hasResult).length;
    // Desktop: the add button sits in the header, next to the content.
    final wide = context.windowSize == WindowSize.expanded;

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        floatingActionButton: wide
            ? null
            : FloatingActionButton.extended(
                onPressed: () => showGradeEntryEditor(context),
                icon: const Icon(Icons.add),
                label: Text(l10n.gradesAdd),
              ),
        body: Column(
          children: [
            ContentWidth(
              child: PageHeader(
                title: l10n.gradesTitle,
                subtitle: overall == null
                    ? l10n.gradesCount(graded)
                    : '${l10n.gradesOverall} ${gradeText(context, overall)} · ${l10n.gradesCount(graded)}',
                actions: [
                  if (wide)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 4),
                      child: FilledButton.tonalIcon(
                        onPressed: () => showGradeEntryEditor(context),
                        icon: const Icon(Icons.add),
                        label: Text(l10n.gradesAdd),
                      ),
                    ),
                  IconButton(
                    tooltip: l10n.gradesKey,
                    icon: const Icon(Icons.tune),
                    onPressed: () async {
                      final key = await showGradeKeyDialog(
                        context,
                        book.gradeKey,
                      );
                      if (key != null) {
                        await controller.updateGradeBook(
                          controller.gradeBook.copyWith(gradeKey: key),
                        );
                      }
                    },
                  ),
                ],
              ),
            ),
            ContentWidth(
              child: TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                tabs: [
                  Tab(text: l10n.gradesTabOverview),
                  Tab(text: l10n.gradesTabEntries),
                  Tab(text: l10n.gradesTabStats),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: TabBarView(
                children: [
                  _OverviewTab(controller: controller),
                  _EntriesTab(controller: controller),
                  _StatsTab(controller: controller),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Overview
// -----------------------------------------------------------------------------

class _OverviewTab extends StatelessWidget {
  const _OverviewTab({required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final book = controller.gradeBook;
    final averages = GradeCalculator.allSubjectAverages(
      book,
    )..sort((a, b) => _name(a).toLowerCase().compareTo(_name(b).toLowerCase()));
    final prompts = controller.gradePrompts;
    final width = MediaQuery.sizeOf(context).width;
    final columns = width >= 1100 ? 3 : (width >= 700 ? 2 : 1);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
      children: [
        ContentWidth(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (prompts.isNotEmpty) ...[
                SectionCard(
                  color: colors.accent.withValues(alpha: 0.08),
                  borderColor: colors.accent.withValues(alpha: 0.4),
                  child: ActionRow(
                    leading: Icon(Icons.quiz_outlined, color: colors.accent),
                    text: Text(l10n.homeGradePrompts(prompts.length)),
                    action: FilledButton(
                      onPressed: () =>
                          unawaited(showGradePromptSheet(context, prompts)),
                      child: Text(l10n.homeGradePromptsAction),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (averages.isEmpty)
                EmptyState(
                  icon: Icons.school_outlined,
                  title: l10n.gradesNoGrades,
                  message: l10n.gradesNoGradesHint,
                  action: FilledButton.icon(
                    onPressed: () => showGradeEntryEditor(context),
                    icon: const Icon(Icons.add),
                    label: Text(l10n.gradesAdd),
                  ),
                )
              else
                LayoutBuilder(
                  builder: (context, constraints) {
                    const gap = 12.0;
                    final itemWidth =
                        (constraints.maxWidth - gap * (columns - 1)) / columns;
                    return Wrap(
                      spacing: gap,
                      runSpacing: gap,
                      children: [
                        for (final average in averages)
                          SizedBox(
                            width: itemWidth,
                            child: _SubjectCard(average: average, book: book),
                          ),
                      ],
                    );
                  },
                ),
            ],
          ),
        ),
      ],
    );
  }

  static String _name(SubjectAverage a) =>
      a.subjectLongName.isNotEmpty ? a.subjectLongName : a.subject;
}

class _SubjectCard extends StatelessWidget {
  const _SubjectCard({required this.average, required this.book});

  final SubjectAverage average;
  final GradeBook book;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = context.colors;
    final name = average.subjectLongName.isNotEmpty
        ? average.subjectLongName
        : average.subject;
    final categories = average.categoryAverages.entries.toList()
      ..sort((a, b) => a.key.index.compareTo(b.key.index));
    return SectionCard(
      padding: const EdgeInsets.all(14),
      onTap: () => showSubjectGradesSheet(context, average.subject),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              GradeBadge(grade: average.average, size: 48),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: theme.textTheme.titleMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      [
                        if (average.subjectLongName.isNotEmpty) average.subject,
                        l10n.gradesCount(average.gradedCount),
                        if (average.pendingCount > 0)
                          l10n.gradesPendingCount(average.pendingCount),
                      ].join(' · '),
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              if (average.roundedGrade != null)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${average.roundedGrade}',
                      style: tabularStyle(
                        TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
                    Text(
                      l10n.gradesGrade,
                      style: TextStyle(
                        fontSize: 11,
                        color: colors.textTertiary,
                      ),
                    ),
                  ],
                ),
            ],
          ),
          if (categories.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final c in categories)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surfaceNested,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: gradeColor(c.value),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            '${categoryLabel(l10n, c.key)} ${gradeText(context, double.parse(c.value.toStringAsFixed(2)))}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: colors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Details for one subject: averages, calculator, weights and entries.
Future<void> showSubjectGradesSheet(BuildContext context, String subject) {
  return showAdaptiveSheet<void>(
    context: context,
    maxWidth: 640,
    builder: (context) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      builder: (context, scroll) =>
          _SubjectSheet(subject: subject, scrollController: scroll),
    ),
  );
}

class _SubjectSheet extends StatelessWidget {
  const _SubjectSheet({required this.subject, required this.scrollController});

  final String subject;
  final ScrollController scrollController;

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final book = controller.gradeBook;
    final average = GradeCalculator.subjectAverage(book, subject);
    final entries = book.entries.where((e) => e.subject == subject).toList();
    final name = average.subjectLongName.isNotEmpty
        ? average.subjectLongName
        : subject;

    return ListView(
      controller: scrollController,
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      children: [
        Row(
          children: [
            GradeBadge(grade: average.average, size: 56),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: theme.textTheme.titleLarge),
                  Text(
                    [
                      subject,
                      l10n.gradesCount(average.gradedCount),
                    ].join(' · '),
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: l10n.gradesAdd,
              icon: const Icon(Icons.add_circle_outline),
              onPressed: () => showGradeEntryEditor(context, subject: subject),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _RequiredGradeCard(subject: subject),
        const SizedBox(height: 12),
        _WeightsCard(subject: subject),
        SubjectMaterialsSection(controller: controller, subject: subject),
        const SizedBox(height: 16),
        Text(l10n.gradesEntriesIn(name), style: theme.textTheme.titleSmall),
        const SizedBox(height: 6),
        for (final entry in entries)
          _EntryTile(entry: entry, showSubject: false),
      ],
    );
  }
}

class _RequiredGradeCard extends StatefulWidget {
  const _RequiredGradeCard({required this.subject});

  final String subject;

  @override
  State<_RequiredGradeCard> createState() => _RequiredGradeCardState();
}

class _RequiredGradeCardState extends State<_RequiredGradeCard> {
  GradeCategory _category = GradeCategory.schoolwork;

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final l10n = context.l10n;
    final colors = context.colors;
    final book = controller.gradeBook;
    final average = GradeCalculator.subjectAverage(book, widget.subject);
    final target =
        book.targetGrades[widget.subject] ??
        (average.roundedGrade ?? 2).clamp(1, 4);
    final hasData = average.average != null;
    final result = hasData
        ? GradeCalculator.requiredGrade(
            book,
            widget.subject,
            target: target,
            category: _category,
          )
        : null;

    String text;
    Color color;
    if (result == null) {
      text = l10n.gradesNeedNoData;
      color = colors.textSecondary;
    } else if (result.alreadySafe) {
      text = l10n.gradesNeedSafe;
      color = colors.signalSuccess;
    } else if (result.unreachable) {
      text = l10n.gradesNeedUnreachable;
      color = colors.signalDanger;
    } else {
      text = l10n.gradesNeedResult(
        gradeText(
          context,
          double.parse(result.requiredGrade!.toStringAsFixed(1)),
        ),
        percentText(context, result.requiredPercent ?? 0),
      );
      color = gradeColor(result.requiredGrade!);
    }

    return SectionCard(
      title: l10n.gradesWhatDoINeed,
      icon: Icons.calculate_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.gradesTarget,
            style: TextStyle(fontSize: 12, color: colors.textSecondary),
          ),
          const SizedBox(height: 6),
          SegmentedButton<int>(
            showSelectedIcon: false,
            segments: [
              for (var g = 1; g <= 4; g++)
                ButtonSegment(value: g, label: Text('$g')),
            ],
            selected: {target},
            onSelectionChanged: (s) => controller.updateGradeBook(
              book.copyWith(
                targetGrades: {...book.targetGrades, widget.subject: s.first},
              ),
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<GradeCategory>(
            initialValue: _category,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: l10n.gradesNextIn,
              isDense: true,
            ),
            items: [
              for (final c in GradeCategory.values)
                DropdownMenuItem(value: c, child: Text(categoryLabel(l10n, c))),
            ],
            onChanged: (c) => setState(() => _category = c ?? _category),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                if (result != null &&
                    !result.alreadySafe &&
                    !result.unreachable) ...[
                  GradeBadge(
                    grade: double.parse(
                      result.requiredGrade!.toStringAsFixed(1),
                    ),
                    size: 40,
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Text(
                    text,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: colors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _WeightsCard extends StatelessWidget {
  const _WeightsCard({required this.subject});

  final String subject;

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final l10n = context.l10n;
    final colors = context.colors;
    final book = controller.gradeBook;
    final weights = book.weightsFor(subject);
    final custom = book.subjectWeights.containsKey(subject);
    final total = GradeCategory.values.fold<double>(
      0,
      (s, c) => s + weights.of(c),
    );

    void set(GradeCategory category, double value) {
      controller.updateGradeBook(
        book.copyWith(
          subjectWeights: {
            ...book.subjectWeights,
            subject: weights.copyWithWeight(category, value),
          },
        ),
      );
    }

    return SectionCard(
      padding: EdgeInsets.zero,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          leading: const Icon(Icons.balance_outlined),
          title: Text(l10n.gradesWeights),
          subtitle: Text(
            custom ? l10n.gradesWeightsHint : l10n.gradesWeightsDefault,
          ),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          children: [
            for (final c in GradeCategory.values)
              Row(
                children: [
                  SizedBox(
                    width: 110,
                    child: Text(
                      categoryLabel(l10n, c),
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                  Expanded(
                    child: Slider(
                      value: weights.of(c).clamp(0, 100).toDouble(),
                      max: 100,
                      divisions: 20,
                      label: '${weights.of(c).round()}',
                      onChanged: (v) => set(c, v),
                    ),
                  ),
                  SizedBox(
                    width: context.scaled(48),
                    child: Text(
                      total > 0
                          ? '${(weights.of(c) / total * 100).round()} %'
                          : '–',
                      textAlign: TextAlign.end,
                      style: tabularStyle(
                        TextStyle(fontSize: 12, color: colors.textSecondary),
                      ),
                    ),
                  ),
                ],
              ),
            if (custom)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => controller.updateGradeBook(
                    book.copyWith(
                      subjectWeights: {...book.subjectWeights}..remove(subject),
                    ),
                  ),
                  child: Text(l10n.gradesWeightsReset),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Entries
// -----------------------------------------------------------------------------

class _EntriesTab extends StatelessWidget {
  const _EntriesTab({required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final entries = controller.gradeBook.entries;
    if (entries.isEmpty) {
      return EmptyState(
        icon: Icons.list_alt_outlined,
        title: l10n.gradesNoGrades,
        message: l10n.gradesNoGradesHint,
      );
    }
    final month = DateFormat.yMMMM(context.localeTag);
    final children = <Widget>[];
    String? lastHeader;
    for (final entry in entries) {
      final header = month.format(entry.date);
      if (header != lastHeader) {
        lastHeader = header;
        children.add(
          Padding(
            padding: EdgeInsets.fromLTRB(4, children.isEmpty ? 0 : 16, 4, 6),
            child: Text(header, style: Theme.of(context).textTheme.titleSmall),
          ),
        );
      }
      children.add(_EntryTile(entry: entry));
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
      children: [
        ContentWidth(
          maxWidth: 760,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ],
    );
  }
}

class _EntryTile extends StatelessWidget {
  const _EntryTile({required this.entry, this.showSubject = true});

  final GradeEntry entry;
  final bool showSubject;

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final l10n = context.l10n;
    final colors = context.colors;
    final theme = Theme.of(context);
    final key = controller.gradeBook.keyFor(entry.subject);
    final result = entry.resultGrade(key);
    final skipped = entry.status == GradeEntryStatus.skipped;
    final subject = entry.subjectLongName.isNotEmpty
        ? entry.subjectLongName
        : entry.subject;
    final source = switch (entry.source) {
      'webuntis' => l10n.gradesSourceWebUntis,
      'exam' => l10n.gradesSourceExam,
      _ => null,
    };

    return Opacity(
      opacity: skipped ? 0.55 : 1,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: SectionCard(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          onTap: () => showGradeEntryEditor(context, entry: entry),
          child: Row(
            children: [
              GradeBadge(grade: result, size: 42),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.title.isNotEmpty
                          ? entry.title
                          : categoryLabel(l10n, entry.category),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall,
                    ),
                    Text(
                      [
                        if (showSubject) subject,
                        categoryLabel(l10n, entry.category),
                        Dates.of(context).medium(entry.date),
                        ?source,
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                    if (entry.hasEstimate || entry.actualPercent != null)
                      Text(
                        [
                          if (entry.actualPercent != null)
                            '${percentText(context, entry.actualPercent!)} %',
                          if (entry.hasEstimate)
                            '${l10n.gradesEstimate}: ${gradeValueText(context, entry.estimateGrade, entry.estimatePercent)}',
                        ].join(' · '),
                        style: TextStyle(
                          fontSize: 12,
                          color: colors.textTertiary,
                        ),
                      ),
                  ],
                ),
              ),
              if (entry.status != GradeEntryStatus.done)
                Pill(
                  label: statusLabel(l10n, entry.status),
                  color: skipped ? colors.textTertiary : colors.accent,
                  dense: true,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Statistics
// -----------------------------------------------------------------------------

class _StatsTab extends StatelessWidget {
  const _StatsTab({required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final book = controller.gradeBook;
    final stats = GradeCalculator.selfAssessment(book);
    final results = [
      for (final e in book.entries)
        if (e.status != GradeEntryStatus.skipped &&
            e.resultGrade(book.keyFor(e.subject)) != null)
          (e.date, e.resultGrade(book.keyFor(e.subject))!, e),
    ]..sort((a, b) => a.$1.compareTo(b.$1));

    final categories = GradeCalculator.categoryAverages(book);
    final wide = MediaQuery.sizeOf(context).width >= 900;

    final cards = <Widget>[
      if (stats.isEmpty)
        SectionCard(
          child: EmptyState(
            icon: Icons.insights_outlined,
            title: l10n.gradesStatsEmpty,
            message: l10n.gradesStatsEmptyHint,
            compact: true,
          ),
        )
      else ...[
        _SummaryCard(stats: stats),
        _DeviationCard(stats: stats),
        _PerSubjectCard(stats: stats, controller: controller),
        _RecentCard(stats: stats, book: book),
        if (stats.pairs.length >= 2) _ScatterCard(stats: stats),
      ],
      if (results.length >= 2) _TrendCard(results: results),
      if (categories.length >= 2) _CategoryCard(averages: categories),
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
      children: [
        ContentWidth(
          child: wide
              ? Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (final card in cards)
                      LayoutBuilder(
                        builder: (context, c) => SizedBox(
                          width: math.min(c.maxWidth, 540),
                          child: card,
                        ),
                      ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final card in cards) ...[
                      card,
                      const SizedBox(height: 12),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.stats});

  final SelfAssessmentStats stats;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final theme = Theme.of(context);
    final bias = stats.meanError;
    final biasValue = gradeText(
      context,
      double.parse(bias.abs().toStringAsFixed(1)),
    );
    final biasText = bias.abs() < 0.15
        ? l10n.gradesStatsSpotOn
        : bias > 0
        ? l10n.gradesStatsPessimistic(biasValue)
        : l10n.gradesStatsOptimistic(biasValue);

    Widget tile(String value, String label) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: tabularStyle(
              TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
                color: colors.textPrimary,
              ),
            ),
          ),
          Text(label, style: theme.textTheme.bodySmall),
        ],
      ),
    );

    return SectionCard(
      title: l10n.gradesStatsAccuracy,
      icon: Icons.track_changes_outlined,
      trailing: Text(
        l10n.gradesStatsPairs(stats.pairs.length),
        style: theme.textTheme.bodySmall,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              tile(
                '${stats.accuracyScore.round()} %',
                l10n.gradesStatsAccuracy,
              ),
              tile(
                '${(stats.hitRate * 100).round()} %',
                l10n.gradesStatsHitRate,
              ),
              tile(
                gradeText(
                  context,
                  double.parse(stats.meanAbsoluteError.toStringAsFixed(2)),
                ),
                l10n.gradesStatsMeanError,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(l10n.gradesStatsAccuracyHint, style: theme.textTheme.bodySmall),
          const SizedBox(height: 8),
          Text(
            biasText,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// Diverging colors for "estimate minus result": optimistic ← gray → pessimistic.
(Color, Color) _divergingPair(AppColors colors) => colors.isDark
    ? (const Color(0xFFEA580C), const Color(0xFF3B82F6))
    : (const Color(0xFFEA580C), const Color(0xFF2563EB));

class _DeviationCard extends StatelessWidget {
  const _DeviationCard({required this.stats});

  final SelfAssessmentStats stats;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final theme = Theme.of(context);
    final (optimistic, pessimistic) = _divergingPair(colors);
    // Buckets −3..+3 (estimate − result, rounded).
    final counts = List<int>.filled(7, 0);
    for (final (estimate, actual, _) in stats.pairs) {
      final bucket = (estimate - actual).round().clamp(-3, 3);
      counts[bucket + 3]++;
    }
    final maxCount = counts.reduce(math.max);
    final labelStyle = TextStyle(fontSize: 11, color: colors.textSecondary);

    String bucketLabel(int i) {
      final v = i - 3;
      if (v == 0) return '0';
      final sign = v > 0 ? '+' : '−';
      return '$sign${v.abs()}${v.abs() == 3 ? '+' : ''}';
    }

    return SectionCard(
      title: l10n.gradesStatsDeviation,
      icon: Icons.bar_chart_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.gradesStatsDeviationHint, style: theme.textTheme.bodySmall),
          const SizedBox(height: 12),
          SizedBox(
            height: 170,
            child: BarChart(
              BarChartData(
                maxY: (maxCount + 1).toDouble(),
                alignment: BarChartAlignment.spaceAround,
                borderData: FlBorderData(show: false),
                gridData: FlGridData(
                  drawVerticalLine: false,
                  horizontalInterval: math.max(
                    1,
                    (maxCount / 4).ceilToDouble(),
                  ),
                  getDrawingHorizontalLine: (_) =>
                      FlLine(color: colors.border, strokeWidth: 1),
                ),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(),
                  rightTitles: const AxisTitles(),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 24,
                      interval: math.max(1, (maxCount / 4).ceilToDouble()),
                      getTitlesWidget: (value, meta) => SideTitleWidget(
                        meta: meta,
                        child: Text(
                          value.toInt().toString(),
                          style: labelStyle,
                        ),
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 22,
                      getTitlesWidget: (value, meta) => SideTitleWidget(
                        meta: meta,
                        child: Text(
                          bucketLabel(value.toInt()),
                          style: labelStyle,
                        ),
                      ),
                    ),
                  ),
                ),
                barTouchData: BarTouchData(
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipColor: (_) => colors.textPrimary,
                    getTooltipItem: (group, groupIndex, rod, rodIndex) =>
                        BarTooltipItem(
                          '${bucketLabel(group.x)}: ${l10n.gradesStatsExams(rod.toY.toInt())}',
                          TextStyle(
                            color: colors.surface,
                            fontWeight: FontWeight.w600,
                            fontSize: 12,
                          ),
                        ),
                  ),
                ),
                barGroups: [
                  for (var i = 0; i < counts.length; i++)
                    BarChartGroupData(
                      x: i,
                      barRods: [
                        BarChartRodData(
                          toY: counts[i].toDouble(),
                          width: 22,
                          color: i < 3
                              ? optimistic
                              : (i > 3 ? pessimistic : colors.textTertiary),
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(4),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              _LegendKey(
                color: optimistic,
                label: l10n.gradesStatsTooOptimistic,
              ),
              const Spacer(),
              _LegendKey(
                color: pessimistic,
                label: l10n.gradesStatsTooPessimistic,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LegendKey extends StatelessWidget {
  const _LegendKey({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(fontSize: 12, color: context.colors.textSecondary),
        ),
      ],
    );
  }
}

class _PerSubjectCard extends StatelessWidget {
  const _PerSubjectCard({required this.stats, required this.controller});

  final SelfAssessmentStats stats;
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final names = knownSubjects(controller);
    final rows = stats.perSubjectMeanAbsoluteError.entries.toList()
      ..sort((a, b) => a.value.compareTo(b.value));
    return SectionCard(
      title: l10n.gradesStatsPerSubject,
      icon: Icons.leaderboard_outlined,
      child: Column(
        children: [
          for (final row in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  SizedBox(
                    width: 120,
                    child: Text(
                      (names[row.key] ?? '').isNotEmpty
                          ? names[row.key]!
                          : row.key,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, color: colors.textPrimary),
                    ),
                  ),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, c) {
                        // Accuracy share: 0 grades off = full bar, 2+ off = empty.
                        final share = (1 - row.value / 2).clamp(0.04, 1.0);
                        return Align(
                          alignment: Alignment.centerLeft,
                          child: Container(
                            width: c.maxWidth * share,
                            height: 10,
                            decoration: BoxDecoration(
                              color: colors.accent,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 84,
                    child: Text(
                      l10n.gradesStatsAvgOff(_oneDecimal(context, row.value)),
                      textAlign: TextAlign.end,
                      style: tabularStyle(
                        TextStyle(fontSize: 12, color: colors.textSecondary),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _RecentCard extends StatelessWidget {
  const _RecentCard({required this.stats, required this.book});

  final SelfAssessmentStats stats;
  final GradeBook book;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final recent = stats.pairs.reversed.take(8);
    return SectionCard(
      title: l10n.gradesStatsRecent,
      icon: Icons.history,
      child: Column(
        children: [
          for (final (estimate, actual, entry) in recent)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${entry.subject} · ${entry.title.isNotEmpty ? entry.title : categoryLabel(l10n, entry.category)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                  GradeBadge(grade: estimate, size: 28),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Icon(
                      Icons.arrow_forward,
                      size: 14,
                      color: colors.textTertiary,
                    ),
                  ),
                  GradeBadge(grade: actual, size: 28),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _TrendCard extends StatelessWidget {
  const _TrendCard({required this.results});

  final List<(DateTime, double, GradeEntry)> results;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final first = results.first.$1;
    double xOf(DateTime d) => d.difference(first).inHours / 24;
    // Grade 1 is best → plot 6 − grade so better grades are higher.
    final spots = [for (final r in results) FlSpot(xOf(r.$1), 6 - r.$2)];
    final maxX = math.max(1.0, spots.last.x);
    final labelStyle = TextStyle(fontSize: 11, color: colors.textSecondary);
    final dateFormat = DateFormat.MMMd(context.localeTag);

    return SectionCard(
      title: l10n.gradesStatsTrend,
      icon: Icons.show_chart,
      child: SizedBox(
        height: 190,
        child: LineChart(
          LineChartData(
            minX: 0,
            maxX: maxX,
            minY: 0.6,
            maxY: 5.4,
            borderData: FlBorderData(show: false),
            gridData: FlGridData(
              drawVerticalLine: false,
              horizontalInterval: 1,
              getDrawingHorizontalLine: (_) =>
                  FlLine(color: colors.border, strokeWidth: 1),
            ),
            titlesData: FlTitlesData(
              topTitles: const AxisTitles(),
              rightTitles: const AxisTitles(),
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 22,
                  interval: 1,
                  getTitlesWidget: (value, meta) {
                    if (value < 1 ||
                        value > 5 ||
                        value != value.roundToDouble()) {
                      return const SizedBox.shrink();
                    }
                    return SideTitleWidget(
                      meta: meta,
                      child: Text('${(6 - value).toInt()}', style: labelStyle),
                    );
                  },
                ),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 24,
                  interval: math.max(1, maxX / 3),
                  getTitlesWidget: (value, meta) => SideTitleWidget(
                    meta: meta,
                    child: Text(
                      dateFormat.format(
                        first.add(Duration(hours: (value * 24).round())),
                      ),
                      style: labelStyle,
                    ),
                  ),
                ),
              ),
            ),
            lineTouchData: LineTouchData(
              touchTooltipData: LineTouchTooltipData(
                getTooltipColor: (_) => colors.textPrimary,
                getTooltipItems: (spots) => [
                  for (final s in spots)
                    LineTooltipItem(
                      '${results[s.spotIndex].$3.subject} · ${gradeText(context, results[s.spotIndex].$2)}\n'
                      '${Dates.of(context).medium(results[s.spotIndex].$1)}',
                      TextStyle(
                        color: colors.surface,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
            ),
            lineBarsData: [
              LineChartBarData(
                spots: spots,
                color: colors.accent,
                barWidth: 2,
                isCurved: false,
                dotData: FlDotData(
                  getDotPainter: (spot, _, _, _) => FlDotCirclePainter(
                    radius: 4,
                    color: colors.accent,
                    strokeColor: colors.surface,
                    strokeWidth: 2,
                  ),
                ),
                belowBarData: BarAreaData(show: false),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Always one decimal ("1,0", "1,5"), so the per-subject column lines up.
String _oneDecimal(BuildContext context, double value) {
  final fixed = value.toStringAsFixed(1);
  return context.localeTag.startsWith('de')
      ? fixed.replaceAll('.', ',')
      : fixed;
}

/// Estimate (x) vs. result (y); dots on the diagonal were estimated exactly.
/// Repeated pairs grow the dot instead of hiding each other.
class _ScatterCard extends StatelessWidget {
  const _ScatterCard({required this.stats});

  final SelfAssessmentStats stats;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final labelStyle = TextStyle(fontSize: 11, color: colors.textSecondary);
    final counts = <(double, double), int>{};
    for (final (estimate, actual, _) in stats.pairs) {
      final key = ((estimate * 4).round() / 4, (actual * 4).round() / 4);
      counts[key] = (counts[key] ?? 0) + 1;
    }
    final points = counts.entries.toList();
    final dots = [for (final p in points) FlSpot(p.key.$1, p.key.$2)];

    Widget axisLabel(double value, TitleMeta meta) {
      if (value < 1 || value > 5 || value != value.roundToDouble()) {
        return const SizedBox.shrink();
      }
      return SideTitleWidget(meta: meta, child: Text('${value.toInt()}', style: labelStyle));
    }

    return SectionCard(
      title: l10n.gradesStatsScatter,
      icon: Icons.scatter_plot_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.gradesStatsScatterHint,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.textSecondary),
          ),
          const SizedBox(height: 12),
          AspectRatio(
            aspectRatio: 1.5,
            child: Semantics(
              label: '${l10n.gradesStatsScatter}: ${stats.pairs.length}',
              child: LineChart(
                LineChartData(
                  minX: 0.6,
                  maxX: 5.4,
                  minY: 0.6,
                  maxY: 5.4,
                  borderData: FlBorderData(show: false),
                  gridData: FlGridData(
                    horizontalInterval: 1,
                    verticalInterval: 1,
                    getDrawingHorizontalLine: (_) => FlLine(color: colors.border, strokeWidth: 1),
                    getDrawingVerticalLine: (_) => FlLine(color: colors.border, strokeWidth: 1),
                  ),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(),
                    rightTitles: const AxisTitles(),
                    leftTitles: AxisTitles(
                      axisNameWidget: Text(l10n.gradesResult, style: labelStyle),
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 22,
                        interval: 1,
                        getTitlesWidget: axisLabel,
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      axisNameWidget: Text(l10n.gradesEstimate, style: labelStyle),
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 22,
                        interval: 1,
                        getTitlesWidget: axisLabel,
                      ),
                    ),
                  ),
                  lineTouchData: LineTouchData(
                    touchSpotThreshold: 16,
                    touchTooltipData: LineTouchTooltipData(
                      getTooltipColor: (_) => colors.textPrimary,
                      getTooltipItems: (spots) => [
                        for (final s in spots)
                          if (s.barIndex == 1)
                            LineTooltipItem(
                              '${l10n.gradesEstimate} ${gradeText(context, s.x)} → ${gradeText(context, s.y)}'
                              '${points[s.spotIndex].value > 1 ? ' ×${points[s.spotIndex].value}' : ''}',
                              TextStyle(color: colors.surface, fontSize: 12, fontWeight: FontWeight.w600),
                            )
                          else
                            null,
                      ],
                    ),
                  ),
                  lineBarsData: [
                    LineChartBarData(
                      spots: const [FlSpot(1, 1), FlSpot(5, 5)],
                      color: colors.textTertiary,
                      barWidth: 1.5,
                      dashArray: const [4, 4],
                      dotData: const FlDotData(show: false),
                    ),
                    LineChartBarData(
                      spots: dots,
                      barWidth: 0,
                      color: Colors.transparent,
                      dotData: FlDotData(
                        getDotPainter: (spot, _, _, index) => FlDotCirclePainter(
                          radius: 4.0 + 2.0 * math.min(points[index].value - 1, 4),
                          color: colors.accent.withValues(alpha: 0.85),
                          strokeColor: colors.surface,
                          strokeWidth: 2,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({required this.averages});

  final List<(GradeCategory, double, int)> averages;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final theme = Theme.of(context);
    return SectionCard(
      title: l10n.gradesCategoryAverages,
      icon: Icons.category_outlined,
      child: Column(
        children: [
          for (final (category, average, count) in averages)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Icon(categoryIcon(category), size: 18, color: colors.textSecondary),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 3,
                    child: Text(
                      '${categoryLabel(l10n, category)} ($count)',
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                  Expanded(
                    flex: 4,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        // Grade 1 fills the bar, grade 5 leaves a sliver.
                        value: ((5.5 - average) / 4.5).clamp(0.05, 1.0),
                        minHeight: 8,
                        backgroundColor: colors.border,
                        color: gradeColor(average),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 40,
                    child: Text(
                      gradeText(context, average),
                      textAlign: TextAlign.end,
                      style: theme.textTheme.titleSmall,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
