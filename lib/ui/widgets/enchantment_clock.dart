import 'package:material_ui/material_ui.dart';

/// Shared demand-driven ambient clock for all enchanted card faces.
/// Only runs its single 12-second repeating Ticker (supporting seamless integer
/// harmonics such as 4-second card effects) while at least one enchanted card
/// is mounted, so screens with only plain cards incur zero frame overhead.
class EnchantmentClockController {
  EnchantmentClockController(this._controller, {this.pinnedPhase});

  final AnimationController _controller;
  final double? pinnedPhase;
  int _listeners = 0;

  Listenable get listenable => _controller;

  double get value => pinnedPhase ?? _controller.value;

  void attach() {
    if (pinnedPhase != null) return;
    _listeners++;
    if (_listeners == 1 && !_controller.isAnimating) {
      _controller.repeat();
    }
  }

  void detach() {
    if (pinnedPhase != null) return;
    if (_listeners > 0) _listeners--;
    if (_listeners == 0 && _controller.isAnimating) {
      _controller.stop();
    }
  }
}

class EnchantmentClockScope extends StatefulWidget {
  const EnchantmentClockScope({
    super.key,
    required this.child,
    this.pinnedPhase,
  });

  final Widget child;

  /// Optional fixed phase (0.0..1.0) for deterministic keyframe screenshots.
  final double? pinnedPhase;

  static EnchantmentClockController? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<_EnchantmentClockInherited>()
        ?.controller;
  }

  @override
  State<EnchantmentClockScope> createState() => _EnchantmentClockScopeState();
}

class _EnchantmentClockScopeState extends State<EnchantmentClockScope>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animController;
  late EnchantmentClockController _clock;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 12000),
      value: widget.pinnedPhase ?? 0.0,
    );
    _clock = EnchantmentClockController(
      _animController,
      pinnedPhase: widget.pinnedPhase,
    );
  }

  @override
  void didUpdateWidget(covariant EnchantmentClockScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.pinnedPhase != oldWidget.pinnedPhase) {
      _clock = EnchantmentClockController(
        _animController,
        pinnedPhase: widget.pinnedPhase,
      );
      if (widget.pinnedPhase != null) {
        _animController.stop();
        _animController.value = widget.pinnedPhase!;
      }
    }
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _EnchantmentClockInherited(
      controller: _clock,
      child: widget.child,
    );
  }
}

class _EnchantmentClockInherited extends InheritedWidget {
  const _EnchantmentClockInherited({
    required this.controller,
    required super.child,
  });

  final EnchantmentClockController controller;

  @override
  bool updateShouldNotify(covariant _EnchantmentClockInherited oldWidget) =>
      oldWidget.controller != controller;
}
