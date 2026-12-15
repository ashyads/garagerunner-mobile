import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'garage_data.dart';

typedef Board = Map<JobStage, List<WorkshopJob>>;

/// The Job Board on Today: jobs by stage, moved one step at a time. In
/// memory, like the dashboard's sample data.
class JobBoardStore extends Notifier<Board> {
  @override
  Board build() => {
    for (final e in ref.watch(garageDataProvider).jobs.entries)
      e.key: List.unmodifiable(e.value),
  };

  JobStage? stageOf(String jobId) {
    for (final e in state.entries) {
      if (e.value.any((j) => j.id == jobId)) return e.key;
    }
    return null;
  }

  /// Puts [job] at the top of [to]. Returns a callback that puts it back
  /// where it was (the toast's Undo), or null when the move isn't allowed.
  void Function()? move(WorkshopJob job, JobStage to) {
    final from = stageOf(job.id);
    if (from == null || !from.canMoveTo(to)) return null;
    final at = state[from]!.indexWhere((j) => j.id == job.id);
    state = {
      ...state,
      from: [...state[from]!.where((j) => j.id != job.id)],
      to: [
        job.copyWith(inStage: 'Just now'),
        ...state[to]!.where((j) => j.id != job.id),
      ],
    };
    return () {
      final now = stageOf(job.id);
      if (now == null) return;
      final back = [...state[from]!.where((j) => j.id != job.id)];
      back.insert(at.clamp(0, back.length), job);
      state = {
        ...state,
        now: [...state[now]!.where((j) => j.id != job.id)],
        from: back,
      };
    };
  }

  /// Sets the card's short note, e.g. "Estimate ₹4,200 sent on WhatsApp".
  void setNote(String jobId, String note) {
    final stage = stageOf(jobId);
    if (stage == null) return;
    state = {
      ...state,
      stage: [
        for (final j in state[stage]!)
          j.id == jobId ? j.copyWith(note: note) : j,
      ],
    };
  }

  WorkshopJob? find(String idOrNo) {
    for (final list in state.values) {
      for (final j in list) {
        if (j.id == idOrNo || j.jobNo == idOrNo) return j;
      }
    }
    return null;
  }

  /// Writes an edited job back, moving it to [stage] (at the top) when that
  /// changed. Edits may jump stages, as on the web's Edit Job Card.
  void save(WorkshopJob job, JobStage stage) {
    final from = stageOf(job.id);
    if (from == null) return;
    if (from == stage) {
      state = {
        ...state,
        from: [for (final j in state[from]!) j.id == job.id ? job : j],
      };
      return;
    }
    state = {
      ...state,
      from: [...state[from]!.where((j) => j.id != job.id)],
      stage: [job.copyWith(inStage: 'Just now'), ...state[stage]!],
    };
  }
}

final jobBoardStore = NotifierProvider<JobBoardStore, Board>(JobBoardStore.new);
