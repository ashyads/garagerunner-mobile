import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/api/api_config.dart';
import 'garage_api.dart';
import 'garage_data.dart';
import 'garage_stores.dart';
import 'jobs_api.dart';

typedef Board = Map<JobStage, List<WorkshopJob>>;

/// The Job Board on Today: jobs by stage, moved one step at a time. From
/// the server when there is one (moves are sent there too), else the
/// sample data, in memory.
class JobBoardStore extends Notifier<Board> {
  GarageApi? get _api => ref.read(garageApiProvider);

  @override
  Board build() {
    if (ref.watch(garageApiProvider) != null) {
      Future.microtask(reload);
      return {for (final s in JobStage.values) s: const <WorkshopJob>[]};
    }
    return {
      for (final e in ref.watch(garageDataProvider).jobs.entries)
        e.key: List.unmodifiable(e.value),
    };
  }

  /// Loads the board from the server again.
  Future<void> reload() async {
    final api = _api;
    if (api == null) return;
    try {
      state = await api.get(GarageEndpoints.jobBoard, boardFromApi);
    } on ApiException catch (e) {
      ref.read(jobBoardError.notifier).say(e.message);
    }
  }

  void _send(String jobNo, JobStage to) =>
      sendJobMove(ref, jobNo, to, board: this);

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
    _send(job.id, to);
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
      _send(job.id, from);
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
    // An edit may jump stages, so it's saved as a status, not a move.
    _api
        ?.patch(GarageEndpoints.jobCard(job.id), {'status': stage.id}, (j) => j)
        .then(
          (_) => ref.read(jobCardsStore.notifier).reload(),
          onError: (Object e) {
            ref.read(jobBoardError.notifier).say('$e');
            reload();
          },
        );
  }
}

/// Sends a job's stage change to the server, when there is one. Today's
/// numbers and the Job Cards list follow; the board too when the move came
/// from elsewhere. When the server refuses it, says why and shows both as
/// the server has them.
void sendJobMove(
  Ref ref,
  String jobNo,
  JobStage to, {
  JobBoardStore? board,
  JobCardsStore? cards,
}) {
  final api = ref.read(garageApiProvider);
  if (api == null) return;
  // The store that sent it passes itself: a store can't read itself.
  JobBoardStore boardOf() => board ?? ref.read(jobBoardStore.notifier);
  JobCardsStore cardsOf() => cards ?? ref.read(jobCardsStore.notifier);
  api
      .post(GarageEndpoints.jobCardMove(jobNo), {'to': to.id}, (j) => j)
      .then(
        (_) {
          ref.invalidate(todayNumbersProvider);
          cardsOf().reload();
          if (boardOf().stageOf(jobNo) != to) boardOf().reload();
        },
        onError: (Object e) {
          ref.read(jobBoardError.notifier).say('$e');
          boardOf().reload();
          cardsOf().reload();
        },
      );
}

final jobBoardStore = NotifierProvider<JobBoardStore, Board>(JobBoardStore.new);

/// The last thing the server refused on the board (a move, or loading it),
/// for the board to show as a message.
class JobBoardError extends Notifier<String?> {
  @override
  String? build() => null;

  void say(String message) {
    // Through null, so the same message twice still shows twice.
    state = null;
    state = message;
  }
}

final jobBoardError = NotifierProvider<JobBoardError, String?>(
  JobBoardError.new,
);
