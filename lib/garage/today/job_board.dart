import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_tone.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/action_menu.dart';
import '../../core/widgets/app_snack.dart';
import '../../features/shell/nav_config.dart';
import '../../features/shell/navigation.dart';
import '../data/garage_data.dart';
import '../data/job_board_store.dart';
import '../job_cards/job_card_detail_screen.dart';
import '../job_cards/job_card_form.dart';
import '../widgets/garage_widgets.dart';
import 'estimate_sheet.dart';

/// The next step for a job in each stage, worded as what the person is
/// doing (`NEXT` in `MobileJobBoard.tsx`). Estimate Ready has two: parts to
/// order, or straight to Ready For Pickup for a job that needs none.
const _next = <JobStage, List<(JobStage, String, bool)>>{
  JobStage.received: [(JobStage.inProgress, 'Move to Bay', true)],
  JobStage.inProgress: [(JobStage.estimateReady, 'Estimate Ready', true)],
  JobStage.estimateReady: [
    (JobStage.waitingParts, 'Parts Needed', false),
    (JobStage.ready, 'Ready for Pickup', true),
  ],
  JobStage.waitingParts: [(JobStage.ready, 'Ready for Pickup', true)],
  JobStage.ready: [(JobStage.delivered, 'Mark Delivered', true)],
  JobStage.delivered: [],
};

/// The Job Board on phones (`MobileJobBoard.tsx`): one stage at a time.
/// Stage tabs with counts on top, that stage's jobs below, and on each job
/// the next step as a button. Any other allowed move, including going
/// back, is in a sheet that shows the whole flow. Every move can be undone
/// from the toast.
class MobileJobBoard extends ConsumerStatefulWidget {
  const MobileJobBoard({super.key});

  @override
  ConsumerState<MobileJobBoard> createState() => _MobileJobBoardState();
}

class _MobileJobBoardState extends ConsumerState<MobileJobBoard> {
  late JobStage _stage;
  JobStage? _bumped;
  final _tabKeys = {for (final s in JobStage.values) s: GlobalKey()};

  @override
  void initState() {
    super.initState();
    // Open on the first stage with work in it, so the board never greets
    // you with an empty list.
    final board = ref.read(jobBoardStore);
    _stage = JobStage.values.firstWhere(
      (s) => s != JobStage.delivered && board[s]!.isNotEmpty,
      orElse: () => JobStage.received,
    );
  }

  void _select(JobStage s) {
    setState(() => _stage = s);
    // Keep the picked tab in view in the scrolling strip.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _tabKeys[s]!.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          alignment: 0.5,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  Future<void> _move(WorkshopJob job, JobStage to) async {
    final undo = ref.read(jobBoardStore.notifier).move(job, to);
    if (undo == null) return;
    setState(() => _bumped = to);
    Future.delayed(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => _bumped = null);
    });
    // A job that lands in Estimate Ready opens Send Estimate (the web's
    // KanbanBoard does the same after a drop or a move button). The move's
    // Undo waits until it closes; a sent estimate has its own message.
    if (to == JobStage.estimateReady) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      final sent = await openSendEstimate(context, ref, job);
      if (sent || !mounted) return;
    }
    showUndoSnack(
      context,
      '${job.jobNo} moved to ${to.title}\n'
      '${job.vehicle} · ${formatPlate(job.plate)}',
      onUndo: undo,
    );
  }

  @override
  Widget build(BuildContext context) {
    final board = ref.watch(jobBoardStore);
    final jobs = board[_stage]!;
    // A move the server refused (the board is already back as it has it).
    ref.listen(jobBoardError, (_, message) {
      if (message == null) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 0, 12),
          child: Row(
            children: [
              Text(
                'JOB BOARD',
                style: AppText.xs.copyWith(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.1,
                  color: Tone.muted,
                ),
              ),
              const Spacer(),
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () =>
                    openDestination(context, ref, AppDestination.jobCards),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  child: Text(
                    'All Job Cards',
                    style: AppText.xs.copyWith(
                      fontWeight: FontWeight.w600,
                      color: Tone.accent,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        // Stage tabs: the whole flow at a glance, with how many jobs sit in
        // each stage.
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: const Color(0xFFE9EBF0),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                for (final s in JobStage.values)
                  _StageTab(
                    key: _tabKeys[s],
                    stage: s,
                    count: board[s]!.length,
                    selected: s == _stage,
                    bumped: s == _bumped,
                    onTap: () => _select(s),
                  ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 10, 2, 12),
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: _stage.title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: AppColors.gray700,
                  ),
                ),
                TextSpan(text: ' · ${_stage.hint}'),
              ],
            ),
            style: AppText.xs.copyWith(color: AppColors.gray500),
          ),
        ),
        if (jobs.isEmpty)
          _EmptyStage(_stage)
        else
          for (final job in jobs) ...[
            _JobTile(
              key: ValueKey(job.id),
              job: job,
              stage: _stage,
              onMove: (to) => _move(job, to),
            ),
            const SizedBox(height: 12),
          ],
      ],
    );
  }
}

class _StageTab extends StatelessWidget {
  const _StageTab({
    super.key,
    required this.stage,
    required this.count,
    required this.selected,
    required this.bumped,
    required this.onTap,
  });

  final JobStage stage;
  final int count;
  final bool selected;
  final bool bumped;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final st = StageStyle.of(stage);
    final lit = selected || count > 0;
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: Material(
        color: selected ? Colors.white : Colors.transparent,
        elevation: selected ? 1 : 0,
        shadowColor: Tone.navy.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Container(
            height: 40,
            padding: const EdgeInsets.only(left: 12, right: 8),
            child: Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: st.bar,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  stage.title,
                  style: AppText.sm.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: selected
                        ? const Color(0xFF1F2340)
                        : AppColors.gray500,
                  ),
                ),
                const SizedBox(width: 8),
                AnimatedScale(
                  scale: bumped ? 1.25 : 1,
                  duration: const Duration(milliseconds: 300),
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 22),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: lit ? st.soft : const Color(0xB3E5E7EB),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      '$count',
                      textAlign: TextAlign.center,
                      style: AppText.xs.copyWith(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: lit ? st.text : AppColors.gray400,
                        fontFeatures: tabular,
                      ),
                    ),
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

class _EmptyStage extends StatelessWidget {
  const _EmptyStage(this.stage);

  final JobStage stage;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.gray200, width: 2),
      ),
      child: Column(
        children: [
          const Icon(LucideIcons.inbox, size: 20, color: AppColors.gray300),
          const SizedBox(height: 6),
          Text(
            'No jobs in ${stage.title}',
            style: AppText.sm.copyWith(
              fontWeight: FontWeight.w500,
              color: AppColors.gray500,
            ),
          ),
        ],
      ),
    );
  }
}

/// One job (`JobCardContent` plus the mobile next-step buttons). Read top
/// to bottom: which vehicle, what is being done, who is on it.
class _JobTile extends ConsumerWidget {
  const _JobTile({
    super.key,
    required this.job,
    required this.stage,
    required this.onMove,
  });

  final WorkshopJob job;
  final JobStage stage;
  final ValueChanged<JobStage> onMove;

  void _openJob(BuildContext context, WidgetRef ref) =>
      openJobCard(context, job.id);

  void _editJob(BuildContext context) =>
      openJobCardForm(context, boardJob: job, boardStage: stage);

  void _menu(BuildContext context, WidgetRef ref) {
    showActionMenu(
      context,
      title: job.jobNo,
      subtitle: '${job.vehicle} · ${formatPlate(job.plate)}',
      actions: [
        for (final s in JobStage.values)
          if (stage.canMoveTo(s))
            MenuAction(
              'Move to ${s.title}',
              LucideIcons.arrowRight,
              () => onMove(s),
              hint: s.hint,
            ),
        MenuAction(
          'Edit Job Card',
          LucideIcons.squarePen,
          () => _editJob(context),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final next = _next[stage]!;
    return DecoratedBox(
      decoration: raisedSurface(),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _openJob(context, ref),
          splashColor: Tone.wash,
          highlightColor: Tone.wash,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    NumberPlate(job.plate),
                    const SizedBox(width: 8),
                    Text(
                      job.jobNo,
                      style: AppText.xs.copyWith(
                        color: Tone.faint,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const Spacer(),
                    InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => _menu(context, ref),
                      child: const Padding(
                        padding: EdgeInsets.all(4),
                        child: Icon(
                          LucideIcons.ellipsis,
                          size: 18,
                          color: Tone.muted,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        job.vehicle,
                        style: AppText.sm.copyWith(
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF1F2340),
                        ),
                      ),
                    ),
                    if (job.urgent) const _UrgentTag(),
                  ],
                ),
                Text(
                  job.customer,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.xs.copyWith(color: AppColors.gray500),
                ),
                const SizedBox(height: 10),
                Text(
                  job.service,
                  style: AppText.sm.copyWith(
                    fontSize: 13,
                    color: AppColors.gray700,
                  ),
                ),
                if (job.note case final note?) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFFBEB),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: 1),
                          child: Icon(
                            LucideIcons.circleAlert,
                            size: 14,
                            color: Color(0xFFB45309),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            note,
                            style: AppText.xs.copyWith(
                              fontWeight: FontWeight.w500,
                              color: const Color(0xFFB45309),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Container(height: 1, color: const Color(0xFFF3F4F6)),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: ManagerChip(name: job.manager)),
                    const Icon(
                      LucideIcons.clock,
                      size: 12,
                      color: AppColors.gray500,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      job.inStage,
                      style: AppText.xs.copyWith(
                        fontSize: 11.5,
                        color: AppColors.gray500,
                        fontFeatures: tabular,
                      ),
                    ),
                    const SizedBox(width: 4),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    for (final (to, label, primary) in next) ...[
                      Expanded(
                        child: _StepButton(
                          label: label,
                          primary: primary,
                          onTap: () => onMove(to),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    if (stage == JobStage.delivered) ...[
                      const Expanded(child: _ClosedOut()),
                      const SizedBox(width: 8),
                    ],
                    _MoveButton(
                      onTap: () => _showMoveSheet(context, job, stage, onMove),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _UrgentTag extends StatelessWidget {
  const _UrgentTag();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF1F2),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0x26E11D48)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(LucideIcons.flame, size: 12, color: Color(0xFFE11D48)),
          const SizedBox(width: 2),
          Text(
            'Urgent',
            style: AppText.xs.copyWith(
              fontSize: 10.5,
              height: 1,
              fontWeight: FontWeight.w600,
              color: const Color(0xFFE11D48),
            ),
          ),
        ],
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.label,
    required this.primary,
    required this.onTap,
  });

  final String label;
  final bool primary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = primary ? Colors.white : AppColors.gray700;
    return Material(
      color: primary ? AppColors.primary : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: primary
            ? BorderSide.none
            : const BorderSide(color: AppColors.gray200),
      ),
      elevation: primary ? 3 : 0,
      shadowColor: AppColors.primary.withValues(alpha: 0.5),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: SizedBox(
          height: 40,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.sm.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: fg,
                  ),
                ),
              ),
              if (primary) ...[
                const SizedBox(width: 6),
                Icon(LucideIcons.arrowRight, size: 16, color: fg),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ClosedOut extends StatelessWidget {
  const _ClosedOut();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 40,
      child: Row(
        children: [
          const Icon(
            LucideIcons.circleCheck,
            size: 16,
            color: AppColors.emerald600,
          ),
          const SizedBox(width: 6),
          Text(
            'Closed Out',
            style: AppText.sm.copyWith(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.emerald600,
            ),
          ),
        ],
      ),
    );
  }
}

class _MoveButton extends StatelessWidget {
  const _MoveButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Move to another stage',
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: AppColors.gray200),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: const SizedBox(
            width: 40,
            height: 40,
            child: Icon(
              LucideIcons.arrowLeftRight,
              size: 16,
              color: AppColors.gray500,
            ),
          ),
        ),
      ),
    );
  }
}

/// Every stage as a short timeline: where the job is, where it can go from
/// here, and what's out of reach (`MoveSheet`).
void _showMoveSheet(
  BuildContext context,
  WorkshopJob job,
  JobStage from,
  ValueChanged<JobStage> onMove,
) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    barrierColor: Tone.navy.withValues(alpha: 0.45),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheet) => Padding(
      padding: EdgeInsets.only(bottom: 16 + MediaQuery.paddingOf(sheet).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 10, bottom: 6),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Tone.hairline,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Move ${job.jobNo}',
                  style: AppText.base.copyWith(
                    fontWeight: FontWeight.w600,
                    color: AppColors.gray900,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${job.vehicle} · ${formatPlate(job.plate)} · ${job.customer}',
                  style: AppText.xs.copyWith(color: AppColors.gray500),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Column(
              children: [
                for (final (i, s) in JobStage.values.indexed)
                  _MoveRow(
                    stage: s,
                    here: s == from,
                    ok: from.canMoveTo(s),
                    last: i == JobStage.values.length - 1,
                    onTap: () {
                      Navigator.of(sheet).pop();
                      onMove(s);
                    },
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
            child: Text(
              'Jobs move one stage at a time, except Estimate Ready ↔ '
              'Ready for Pickup.',
              style: AppText.xs.copyWith(
                fontSize: 11,
                color: AppColors.gray400,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _MoveRow extends StatelessWidget {
  const _MoveRow({
    required this.stage,
    required this.here,
    required this.ok,
    required this.last,
    required this.onTap,
  });

  final JobStage stage;
  final bool here;
  final bool ok;
  final bool last;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final st = StageStyle.of(stage);
    final lit = ok || here;
    return Stack(
      children: [
        if (!last)
          Positioned(
            left: 23,
            top: 36,
            bottom: -16,
            child: Container(width: 1, color: AppColors.gray200),
          ),
        Material(
          color: here ? AppColors.gray50 : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: ok ? onTap : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              child: Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: here ? st.bar : Colors.white,
                      border: here
                          ? null
                          : Border.all(
                              color: ok ? AppColors.gray300 : AppColors.gray200,
                              width: 2,
                            ),
                    ),
                    child: here
                        ? const Icon(
                            LucideIcons.check,
                            size: 14,
                            color: Colors.white,
                          )
                        : Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: ok ? st.bar : AppColors.gray200,
                            ),
                          ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          stage.title,
                          style: AppText.sm.copyWith(
                            fontWeight: FontWeight.w600,
                            color: lit ? AppColors.gray900 : AppColors.gray400,
                          ),
                        ),
                        Text(
                          stage.hint,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.xs.copyWith(
                            color: lit ? AppColors.gray500 : AppColors.gray300,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (here)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(color: AppColors.gray200),
                      ),
                      child: Text(
                        'Now',
                        style: AppText.xs.copyWith(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.gray500,
                        ),
                      ),
                    )
                  else if (ok)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Move',
                            style: AppText.xs.copyWith(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: AppColors.primary,
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(
                            LucideIcons.arrowRight,
                            size: 12,
                            color: AppColors.primary,
                          ),
                        ],
                      ),
                    )
                  else
                    const Icon(
                      LucideIcons.lock,
                      size: 14,
                      color: AppColors.gray300,
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
