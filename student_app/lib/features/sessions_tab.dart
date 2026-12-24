import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:study_finder_shared/study_finder_shared.dart';
import 'package:intl/intl.dart';
import '../core/providers.dart';
import '../core/theme.dart';
import '../core/notification_service.dart';
import 'meeting_screen.dart';
import 'in_app_notification.dart';

class SessionsTab extends ConsumerStatefulWidget {
  const SessionsTab({super.key});

  @override
  ConsumerState<SessionsTab> createState() => _SessionsTabState();
}

class _AlarmInfo {
  final DateTime date;
  final Timer timer;
  _AlarmInfo({required this.date, required this.timer});
}

class _SessionsTabState extends ConsumerState<SessionsTab> {
  // Live updates instead of re-downloading every session every 15 seconds.
  late final Stream<List<SessionModel>> _sessionsStream = ref.read(sessionRepositoryProvider).getSessionsStream();
  StreamSubscription<List<SessionModel>>? _alarmSub;
  Timer? _clockTimer;
  final Map<String, _AlarmInfo> _scheduledSessionAlarms = {};

  @override
  void initState() {
    super.initState();
    // Separate subscription for reminders (don't share one stream with the UI).
    _alarmSub = ref.read(sessionRepositoryProvider).getSessionsStream().listen(
      (list) => _scheduleSessionAlarms(_visible(list), ref.read(currentUserIdProvider)),
      onError: (Object e) => debugPrint('Session alarm listener error: $e'),
    );
    // Re-render once a minute so "Join" buttons unlock on time.
    _clockTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _alarmSub?.cancel();
    _clockTimer?.cancel();
    for (final alarm in _scheduledSessionAlarms.values) {
      alarm.timer.cancel();
    }
    super.dispose();
  }

  /// Hide sessions that ended more than 24 hours ago.
  List<SessionModel> _visible(List<SessionModel> list) {
    final now = DateTime.now();
    return list.where((s) => now.isBefore(s.date.add(const Duration(hours: 24)))).toList();
  }

  void _scheduleSessionAlarms(List<SessionModel> sessions, String currentUserId) {
    final now = DateTime.now();
    final activeSessionIds = <String>{};

    for (final session in sessions) {
      if (!session.participants.contains(currentUserId)) continue;
      activeSessionIds.add(session.id);

      final existing = _scheduledSessionAlarms[session.id];
      if (existing != null && existing.date == session.date) continue;
      existing?.timer.cancel();
      _scheduledSessionAlarms.remove(session.id);

      // Remind 5 minutes before the session starts.
      final alarmTime = session.date.subtract(const Duration(minutes: 5));
      if (alarmTime.isAfter(now)) {
        final timer = Timer(alarmTime.difference(now), () {
          if (mounted) {
            _triggerSessionStartNotification(session, minutesBefore: 5);
            setState(() {});
          }
        });
        _scheduledSessionAlarms[session.id] = _AlarmInfo(date: session.date, timer: timer);
      } else if (session.date.isAfter(now)) {
        final remainingMinutes = session.date.difference(now).inMinutes;
        final timer = Timer(const Duration(milliseconds: 500), () {
          if (mounted) _triggerSessionStartNotification(session, minutesBefore: remainingMinutes);
        });
        _scheduledSessionAlarms[session.id] = _AlarmInfo(date: session.date, timer: timer);
      }
    }

    final removedIds = _scheduledSessionAlarms.keys.where((id) => !activeSessionIds.contains(id)).toList();
    for (final id in removedIds) {
      _scheduledSessionAlarms.remove(id)?.timer.cancel();
    }
  }

  void _triggerSessionStartNotification(SessionModel session, {int minutesBefore = 0}) {
    final bodyText = minutesBefore > 0
        ? '"${session.title}" starts in $minutesBefore minute${minutesBefore == 1 ? '' : 's'}. Tap to get ready.'
        : '"${session.title}" has started. Tap to join.';

    NotificationService.showNotification(id: session.id.hashCode, title: 'Study session reminder', body: bodyText);
    if (mounted) {
      InAppNotificationManager.show(
        context: context,
        title: 'Study session reminder',
        body: bodyText,
        icon: Icons.event_available_rounded,
        onTap: () => _onJoinMeetingPressed(context, session),
      );
    }
  }

  Future<void> _onJoinMeetingPressed(BuildContext context, SessionModel session) async {
    try {
      final doc = await FirebaseFirestore.instance.collection('meetings').doc(session.id).get();
      if (doc.data()?['isTerminated'] == true) {
        if (context.mounted) {
          showMeetraSnack(context, 'The host has ended this meeting.', type: SnackType.warning);
        }
        return;
      }
    } catch (e) {
      debugPrint('Error checking meeting status: $e');
    }

    if (context.mounted) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => MeetingScreen(session: session)));
    }
  }

  Future<void> _joinSession(SessionModel session) async {
    final currentUserId = ref.read(currentUserIdProvider);
    if (session.participants.contains(currentUserId)) {
      showMeetraSnack(context, 'You are already registered for this session.');
      return;
    }
    try {
      await ref.read(sessionRepositoryProvider).joinSession(session.id, currentUserId);
      if (mounted) showMeetraSnack(context, "You're in! We'll remind you 5 minutes before.", type: SnackType.success);
    } catch (e) {
      if (mounted) showMeetraSnack(context, 'Could not join: $e', type: SnackType.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentUserId = ref.watch(currentUserIdProvider);

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_sessions',
        onPressed: _showScheduleSessionDialog,
        icon: const Icon(Icons.event_available_rounded),
        label: const Text('Schedule', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: StreamBuilder<List<SessionModel>>(
        stream: _sessionsStream,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
            return const SkeletonList();
          }
          if (snapshot.hasError) {
            return const EmptyState(
              icon: Icons.cloud_off_rounded,
              title: "Couldn't load sessions",
              message: 'Check your connection and try again.',
            );
          }
          final sessions = _visible(snapshot.data ?? []);
          if (sessions.isEmpty) {
            return const EmptyState(
              icon: Icons.event_note_rounded,
              title: 'No sessions scheduled',
              message: 'Plan a study session and invite others to join you live.',
            );
          }
          return ListView.builder(
            itemCount: sessions.length,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
            itemBuilder: (context, idx) {
              final session = sessions[idx];
              return FadeSlideIn.staggered(
                key: ValueKey(session.id),
                index: idx,
                child: _SessionCard(
                  session: session,
                  isParticipant: session.participants.contains(currentUserId),
                  isHost: session.createdBy == currentUserId,
                  onJoinSession: () => _joinSession(session),
                  onJoinMeeting: () => _onJoinMeetingPressed(context, session),
                ),
              );
            },
          );
        },
      ),
    );
  }

  void _showScheduleSessionDialog() {
    final titleCtrl = TextEditingController();
    final subCtrl = TextEditingController();
    final now = DateTime.now();
    DateTime selectedDateTime = DateTime(now.year, now.month, now.day, now.hour + 1);
    bool saving = false;

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => PremiumDialog(
          title: 'Schedule a session',
          icon: Icons.event_rounded,
          content: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: titleCtrl,
                maxLength: 50,
                decoration: const InputDecoration(labelText: 'Session title', counterText: ''),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: subCtrl,
                maxLength: 50,
                decoration: const InputDecoration(labelText: 'Subject (e.g. Physics)', counterText: ''),
              ),
              const SizedBox(height: 16),
              GlassCard(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                borderRadius: 16,
                onTap: () async {
                  final date = await showDatePicker(
                    context: ctx,
                    initialDate: selectedDateTime,
                    firstDate: DateTime(now.year, now.month, now.day),
                    lastDate: now.add(const Duration(days: 90)),
                  );
                  if (date == null || !ctx.mounted) return;
                  final time = await showTimePicker(
                    context: ctx,
                    initialTime: TimeOfDay.fromDateTime(selectedDateTime),
                  );
                  if (time == null) return;
                  setDialogState(() {
                    selectedDateTime = DateTime(date.year, date.month, date.day, time.hour, time.minute);
                  });
                },
                child: Row(
                  children: [
                    const Icon(Icons.calendar_month_rounded, color: AppTheme.secondaryTeal),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        DateFormat('EEE, MMM d · h:mm a').format(selectedDateTime),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    const Icon(Icons.edit_rounded, size: 18, color: AppTheme.textMuted),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            const SizedBox(width: 8),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      final title = titleCtrl.text.trim();
                      final sub = subCtrl.text.trim();
                      if (title.isEmpty || sub.isEmpty) {
                        showMeetraSnack(context, 'Please enter a title and subject.', type: SnackType.warning);
                        return;
                      }
                      if (selectedDateTime.isBefore(DateTime.now())) {
                        showMeetraSnack(context, 'Please pick a time in the future.', type: SnackType.warning);
                        return;
                      }
                      final currentUserId = ref.read(currentUserIdProvider);
                      setDialogState(() => saving = true);
                      try {
                        await ref.read(sessionRepositoryProvider).createSession(SessionModel(
                              id: '',
                              title: title,
                              subject: sub,
                              date: selectedDateTime,
                              createdBy: currentUserId,
                              participants: [currentUserId],
                            ));
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) showMeetraSnack(context, 'Session scheduled!', type: SnackType.success);
                      } catch (e) {
                        if (ctx.mounted) setDialogState(() => saving = false);
                        if (mounted) showMeetraSnack(context, 'Could not schedule: $e', type: SnackType.error);
                      }
                    },
              child: saving ? const MeetraLoader.small() : const Text('Schedule'),
            ),
          ],
        ),
      ),
    ).whenComplete(() {
      titleCtrl.dispose();
      subCtrl.dispose();
    });
  }
}

class _SessionCard extends StatelessWidget {
  final SessionModel session;
  final bool isParticipant;
  final bool isHost;
  final VoidCallback onJoinSession;
  final VoidCallback onJoinMeeting;

  const _SessionCard({
    required this.session,
    required this.isParticipant,
    required this.isHost,
    required this.onJoinSession,
    required this.onJoinMeeting,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final now = DateTime.now();
    // Joinable from 5 minutes before start until 24 hours after.
    final isLiveWindow = now.isAfter(session.date.subtract(const Duration(minutes: 5))) &&
        now.isBefore(session.date.add(const Duration(hours: 24)));
    final isLive = now.isAfter(session.date) && isLiveWindow;
    final until = session.date.difference(now);

    String countdown() {
      if (isLive) return 'Live now';
      if (until.inDays >= 1) return 'In ${until.inDays} day${until.inDays == 1 ? '' : 's'}';
      if (until.inHours >= 1) return 'In ${until.inHours} h ${until.inMinutes % 60} min';
      return 'In ${until.inMinutes.clamp(0, 59)} min';
    }

    return GlassCard(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      glow: isLive && isParticipant,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // Calendar tile
              Container(
                width: 56,
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  gradient: isLive ? AppTheme.warmGradient : AppTheme.brandGradient,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    Text(DateFormat('MMM').format(session.date).toUpperCase(),
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.white70)),
                    Text(DateFormat('d').format(session.date),
                        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Colors.white)),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(session.title,
                        style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 4),
                    Text(DateFormat('EEEE · h:mm a').format(session.date),
                        style: text.bodySmall?.copyWith(color: AppTheme.textMuted)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(spacing: 6, runSpacing: 6, children: [
            TagChip(label: session.subject, color: AppTheme.secondaryTeal),
            TagChip(
              label: countdown(),
              color: isLive ? AppTheme.accentNeon : AppTheme.primaryBlue,
              icon: isLive ? Icons.circle : Icons.schedule_rounded,
            ),
            if (isHost) const TagChip(label: 'Host', color: AppTheme.warning, icon: Icons.star_rounded),
          ]),
          const SizedBox(height: 12),
          Row(
            children: [
              const Icon(Icons.groups_rounded, size: 18, color: AppTheme.textMuted),
              const SizedBox(width: 6),
              Text('${session.participants.length} attending', style: text.bodySmall?.copyWith(fontWeight: FontWeight.w700)),
              const Spacer(),
              if (!isParticipant)
                FilledButton.icon(
                  onPressed: onJoinSession,
                  icon: const Icon(Icons.how_to_reg_rounded, size: 18),
                  label: const Text('Register'),
                )
              else if (isLiveWindow)
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: AppTheme.success, foregroundColor: AppTheme.ink),
                  onPressed: onJoinMeeting,
                  icon: const Icon(Icons.videocam_rounded, size: 18),
                  label: const Text('Join meeting'),
                )
              else
                const TagChip(label: 'Registered', color: AppTheme.success, icon: Icons.check_rounded),
            ],
          ),
        ],
      ),
    );
  }
}
