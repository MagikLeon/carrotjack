import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../theme/endfield_theme.dart';

/// Shared YHMX real-time phase countdown badge used in the top bar and inside
/// full-screen modals (Settlement, Witch Shop, Interaction).
class PhaseCountdownChip extends StatefulWidget {
  const PhaseCountdownChip({
    super.key,
    required this.deadline,
    this.scale = 1.0,
    this.suffix = '',
  });

  final DateTime deadline;
  final double scale;

  /// Optional text appended after `{seconds}s` (e.g. ' 后自动进入商店').
  final String suffix;

  @override
  State<PhaseCountdownChip> createState() => _PhaseCountdownChipState();
}

class _PhaseCountdownChipState extends State<PhaseCountdownChip> {
  Timer? _ticker;
  int _remainingSeconds = 0;

  @override
  void initState() {
    super.initState();
    _recompute();
    _ticker = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (!mounted) return;
      final next = _calcRemaining();
      if (next != _remainingSeconds) {
        setState(() => _remainingSeconds = next);
      }
    });
  }

  @override
  void didUpdateWidget(covariant PhaseCountdownChip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.deadline != widget.deadline) {
      _recompute();
    }
  }

  int _calcRemaining() {
    final diffMs = widget.deadline.difference(DateTime.now()).inMilliseconds;
    if (diffMs <= 0) return 0;
    return (diffMs / 1000).ceil();
  }

  void _recompute() {
    _remainingSeconds = _calcRemaining();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.scale;
    final urgent = _remainingSeconds <= 5;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 6 * s, vertical: 3 * s),
      decoration: BoxDecoration(
        color: urgent ? EndfieldColors.magenta : EndfieldColors.dialDark,
        border: Border.all(
          color: urgent ? EndfieldColors.ink : EndfieldColors.yellow,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.timer_outlined,
            size: 11 * s,
            color: urgent ? Colors.white : EndfieldColors.yellow,
          ),
          SizedBox(width: 3 * s),
          Text(
            '${_remainingSeconds}s${widget.suffix}',
            style: TextStyle(
              fontSize: 10 * s,
              fontWeight: FontWeight.w900,
              color: urgent ? Colors.white : EndfieldColors.yellow,
            ),
          ),
        ],
      ),
    );
  }
}
