import 'dart:async';
import 'dart:ui' show ImageFilter;
import 'package:flutter/material.dart';
import '../core/theme.dart';

/// Glass banner that drops in from the top while the app is open.
///
/// Each banner owns its own overlay entry and removes only that entry. The old
/// version shared one `_currentOverlay` field, so a banner finishing its exit
/// animation could remove the *next* banner and leak its own entry.
class InAppNotificationManager {
  static _BannerHandle? _current;

  static void show({
    required BuildContext context,
    required String title,
    required String body,
    required VoidCallback onTap,
    IconData icon = Icons.chat_bubble_rounded,
  }) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;

    // Slide the previous banner away; it cleans itself up when done.
    _current?.dismiss();

    final handle = _BannerHandle();
    final key = GlobalKey<_NotificationBannerState>();
    late final OverlayEntry entry;

    void remove() {
      handle.timer?.cancel();
      if (entry.mounted) entry.remove();
      if (identical(_current, handle)) _current = null;
    }

    entry = OverlayEntry(
      builder: (_) => _NotificationBanner(
        key: key,
        title: title,
        body: body,
        icon: icon,
        onTap: () async {
          await handle.dismiss();
          onTap();
        },
        onDismissed: remove,
      ),
    );

    handle
      ..key = key
      ..removeNow = remove
      ..timer = Timer(const Duration(seconds: 4), () => handle.dismiss());

    _current = handle;
    overlay.insert(entry);
  }
}

class _BannerHandle {
  GlobalKey<_NotificationBannerState>? key;
  VoidCallback? removeNow;
  Timer? timer;

  Future<void> dismiss() async {
    timer?.cancel();
    final state = key?.currentState;
    if (state != null) {
      await state.dismiss();
    } else {
      removeNow?.call();
    }
  }
}

class _NotificationBanner extends StatefulWidget {
  final String title;
  final String body;
  final IconData icon;
  final VoidCallback onTap;
  final VoidCallback onDismissed;

  const _NotificationBanner({
    super.key,
    required this.title,
    required this.body,
    required this.icon,
    required this.onTap,
    required this.onDismissed,
  });

  @override
  State<_NotificationBanner> createState() => _NotificationBannerState();
}

class _NotificationBannerState extends State<_NotificationBanner> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
    reverseDuration: const Duration(milliseconds: 240),
  );
  late final Animation<Offset> _slide = Tween<Offset>(begin: const Offset(0, -1.4), end: Offset.zero)
      .animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutBack, reverseCurve: Curves.easeIn));
  late final Animation<double> _fade = CurvedAnimation(parent: _controller, curve: const Interval(0, 0.6));
  Future<void>? _dismissing;

  @override
  void initState() {
    super.initState();
    _controller.forward();
  }

  /// Safe to call more than once: later calls wait for the same exit.
  Future<void> dismiss() => _dismissing ??= _runDismiss();

  Future<void> _runDismiss() async {
    if (mounted) {
      try {
        await _controller.reverse().orCancel;
      } on TickerCanceled {
        // Widget went away mid-animation; just clean up.
      }
    }
    widget.onDismissed();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: SlideTransition(
          position: _slide,
          child: FadeTransition(
            opacity: _fade,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
              child: Material(
                type: MaterialType.transparency,
                child: GestureDetector(
                  onTap: widget.onTap,
                  onVerticalDragEnd: (details) {
                    if ((details.primaryVelocity ?? 0) < -150) dismiss();
                  },
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(22),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
                          decoration: BoxDecoration(
                            color: AppTheme.inkSoft.withValues(alpha: 0.78),
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
                            boxShadow: [
                              BoxShadow(
                                color: AppTheme.primaryBlue.withValues(alpha: 0.28),
                                blurRadius: 24,
                                offset: const Offset(0, 8),
                              ),
                            ],
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 38,
                                height: 38,
                                decoration: const BoxDecoration(
                                  gradient: AppTheme.brandGradient,
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(widget.icon, color: Colors.white, size: 18),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      widget.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: AppTheme.textPrimary,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 14,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      widget.body,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(color: AppTheme.textMuted, fontSize: 12.5),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: 'Dismiss',
                                icon: const Icon(Icons.close_rounded, color: AppTheme.textMuted, size: 18),
                                onPressed: dismiss,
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
          ),
        ),
      ),
    );
  }
}
