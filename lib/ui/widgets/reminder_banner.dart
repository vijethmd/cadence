import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/notifications/reminder.dart';
import '../../state/providers.dart';
import '../theme.dart';

/// Shows reminders that fire while the app is open as a card sliding down
/// from the top, so they are not missed when system notifications are off.
class ReminderBannerHost extends ConsumerStatefulWidget {
  const ReminderBannerHost({super.key});

  @override
  ConsumerState<ReminderBannerHost> createState() => _ReminderBannerHostState();
}

class _ReminderBannerHostState extends ConsumerState<ReminderBannerHost> {
  StreamSubscription<Reminder>? _sub;
  Reminder? _current;
  Timer? _hide;

  @override
  void initState() {
    super.initState();
    _sub = ref.read(reminderSinkProvider).fired.listen((r) {
      _hide?.cancel();
      setState(() => _current = r);
      _hide = Timer(const Duration(seconds: 8), _dismiss);
    });
  }

  void _dismiss() {
    _hide?.cancel();
    if (mounted) setState(() => _current = null);
  }

  @override
  void dispose() {
    _sub?.cancel();
    _hide?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final r = _current;
    return SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: AnimatedSwitcher(
          duration: Motion.medium,
          switchInCurve: Curves.easeOutBack,
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween(
                begin: const Offset(0, -0.6),
                end: Offset.zero,
              ).animate(animation),
              child: child,
            ),
          ),
          child: r == null
              ? const SizedBox.shrink()
              : Padding(
                  key: ValueKey('${r.key}${r.when}'),
                  padding: const EdgeInsets.all(12),
                  child: Semantics(
                    liveRegion: true,
                    child: Material(
                      color: p.raised,
                      elevation: 10,
                      shadowColor: Colors.black.withValues(alpha: 0.3),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(color: p.border),
                      ),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 420),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
                          child: Row(
                            children: [
                              Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: p.accent.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Icon(
                                  Icons.notifications_active_outlined,
                                  color: p.accent,
                                  size: 19,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      r.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: context.text.titleSmall,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      r.body,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: context.text.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              // No tooltip: this sits above the navigator,
                              // where there is no Overlay to host one.
                              Semantics(
                                label: 'Dismiss',
                                child: IconButton(
                                  icon: const Icon(Icons.close, size: 16),
                                  onPressed: _dismiss,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}
