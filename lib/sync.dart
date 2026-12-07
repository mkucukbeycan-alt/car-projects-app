// What happened to a group of Firestore writes (audit RSK-02).
//
// Firestore applies a write to this device's copy at once and confirms it
// only when the server has it, which offline can take hours. The app
// therefore waits a short while and then carries on, but keeps listening,
// so a rejection that comes later is still reported.
import 'dart:async';

/// What happened to a group of writes (audit RSK-02).
enum SyncState {
  /// The server has them.
  confirmed,

  /// Saved on this device; Firestore sends them when there is signal. A
  /// later rejection is reported through the store's error message.
  pending,

  /// Rejected; nothing of the group was saved.
  failed,
}

/// Waits for [writes] at most [wait]. Returns [SyncState.confirmed] when the
/// server confirmed in time, [SyncState.failed] with the error when it
/// rejected in time, and [SyncState.pending] otherwise; a rejection after
/// that is passed to [onLateError] instead of being lost.
Future<(SyncState, Object?)> settle(
  Future<void> writes, {
  Duration wait = const Duration(seconds: 4),
  required void Function(Object error) onLateError,
}) async {
  final done = Completer<(SyncState, Object?)>();
  writes.then(
    (_) {
      if (!done.isCompleted) done.complete((SyncState.confirmed, null));
    },
    onError: (Object e) {
      if (!done.isCompleted) {
        done.complete((SyncState.failed, e));
      } else {
        onLateError(e); // only reached after [wait] gave up waiting
      }
    },
  );
  final timer = Timer(wait, () {
    if (!done.isCompleted) done.complete((SyncState.pending, null));
  });
  final r = await done.future;
  timer.cancel();
  return r;
}
