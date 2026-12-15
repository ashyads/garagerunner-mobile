import 'package:flutter/material.dart';

/// How long a snack bar with Undo stays up. The countdown shows it.
const undoSnackDuration = Duration(seconds: 4);

/// A message with Undo and a countdown ring: it closes on its own when the
/// count runs out, or as soon as Undo is tapped. (Flutter keeps a snack bar
/// with a [SnackBarAction] up until it is closed by hand, so Undo is a
/// button in the content here instead.)
void showUndoSnack(
  BuildContext context,
  String message, {
  required VoidCallback onUndo,
  Duration duration = undoSnackDuration,
}) {
  final messenger = ScaffoldMessenger.of(context);
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        duration: duration,
        persist: false,
        padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
        content: Row(
          children: [
            Expanded(child: Text(message)),
            const SizedBox(width: 8),
            _Countdown(duration: duration),
            TextButton(
              onPressed: () {
                messenger.hideCurrentSnackBar(
                  reason: SnackBarClosedReason.action,
                );
                onUndo();
              },
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFF93C5FD),
                textStyle: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: const Text('Undo'),
            ),
          ],
        ),
      ),
    );
}

/// The seconds left, inside a ring that empties as they run out.
class _Countdown extends StatefulWidget {
  const _Countdown({required this.duration});

  final Duration duration;

  @override
  State<_Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<_Countdown>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: widget.duration)
    ..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (context, _) {
      final total = widget.duration.inMilliseconds / 1000;
      final left = (total * (1 - _c.value)).ceil().clamp(1, total.ceil());
      return SizedBox(
        width: 26,
        height: 26,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned.fill(
              child: CircularProgressIndicator(
                value: 1 - _c.value,
                strokeWidth: 2.2,
                color: const Color(0xFF93C5FD),
                backgroundColor: Colors.white.withValues(alpha: 0.18),
              ),
            ),
            Text(
              '$left',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w700,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      );
    },
  );
}
