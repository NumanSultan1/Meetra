import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:study_finder_shared/study_finder_shared.dart';
import '../core/theme.dart';
import '../core/providers.dart';
import '../core/notification_service.dart';
import 'matching_and_groups.dart';
import 'sessions_tab.dart';
import 'notes_sharing.dart';
import 'profile_screen.dart';
import 'call_screen.dart';
import 'chat_screen.dart';
import 'in_app_notification.dart';
import 'group_requests_screen.dart';
import 'ai_study_assistant_screen.dart';

class HomeScreen extends ConsumerStatefulWidget {
  final UserModel currentUser;

  const HomeScreen({super.key, required this.currentUser});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _NavItem {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final String title;
  const _NavItem(this.icon, this.activeIcon, this.label, this.title);
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  int _currentIndex = 0;

  static const _items = [
    _NavItem(Icons.people_outline_rounded, Icons.people_rounded, 'Partners', 'Find partners'),
    _NavItem(Icons.hub_outlined, Icons.hub_rounded, 'Groups', 'Study groups'),
    _NavItem(Icons.event_outlined, Icons.event_rounded, 'Sessions', 'Sessions'),
    _NavItem(Icons.folder_open_outlined, Icons.folder_rounded, 'Notes', 'Shared notes'),
    _NavItem(Icons.auto_awesome_outlined, Icons.auto_awesome, 'AI', 'AI assistant'),
  ];

  late final List<Widget> _tabs;

  StreamSubscription? _incomingCallSub;
  StreamSubscription? _incomingMessagesSub;
  StreamSubscription? _groupRequestsSub;
  int _pendingRequestsCount = 0;
  Set<String> _notifiedRequests = {};
  bool _isRequestsInitialLoad = true;
  bool _isCallDialogShowing = false;
  String? _activeCallId;
  late final DateTime _appStartTime;

  @override
  void initState() {
    super.initState();
    _appStartTime = DateTime.now();
    _tabs = const [
      PartnerMatchingTab(),
      GroupsTab(),
      SessionsTab(),
      NotesSharingTab(),
      AIStudyAssistantScreen(),
    ];
    _listenToIncomingCalls();
    _listenToIncomingMessages();
    _listenToGroupRequests();
  }

  @override
  void dispose() {
    _incomingCallSub?.cancel();
    _incomingMessagesSub?.cancel();
    _groupRequestsSub?.cancel();
    super.dispose();
  }

  void _listenToIncomingCalls() {
    _incomingCallSub = FirebaseFirestore.instance
        .collection('calls')
        .where('receiverId', isEqualTo: widget.currentUser.id)
        .where('status', isEqualTo: 'ringing')
        .snapshots()
        .listen((snapshot) {
      if (snapshot.docs.isEmpty) return;
      final doc = snapshot.docs.first;
      final data = doc.data();
      final callId = doc.id;

      if (_activeCallId == callId) return; // same call, already handled

      // Ignore stale "ringing" docs left behind by a crashed caller.
      final startedAt = parseDateTimeValue(data['timestamp']);
      if (startedAt != null && DateTime.now().difference(startedAt) > const Duration(minutes: 1)) return;

      if (!_isCallDialogShowing && mounted) {
        _activeCallId = callId;
        final callerName = data['callerName'] ?? 'Student';
        final isVideo = data['isVideo'] == true;
        NotificationService.showNotification(
          id: callId.hashCode,
          title: isVideo ? 'Incoming video call' : 'Incoming voice call',
          body: '$callerName is calling you…',
        );
        _showIncomingCallOverlay(callId, data);
      }
    }, onError: (Object e) => debugPrint('Incoming call listener error: $e'));
  }

  void _listenToIncomingMessages() {
    _incomingMessagesSub = FirebaseFirestore.instance
        .collection('chats')
        .where('participants', arrayContains: widget.currentUser.id)
        .snapshots()
        .listen((snapshot) {
      for (final change in snapshot.docChanges) {
        if (change.type != DocumentChangeType.added && change.type != DocumentChangeType.modified) continue;
        final doc = change.doc;
        final data = doc.data();
        if (data == null) continue;

        final lastSender = data['lastMessageSenderId'] as String?;
        final lastMessage = data['lastMessage'] as String?;
        if (lastSender == null || lastMessage == null) continue;
        if (lastSender == widget.currentUser.id) continue;

        // Firestore Timestamp → DateTime (the old code called a method that
        // does not exist, so message notifications never fired).
        final timestamp = parseDateTimeValue(data['lastMessageTimestamp']);
        if (timestamp == null || timestamp.isBefore(_appStartTime)) continue;

        // Don't notify for the chat that is open right now.
        if (ChatScreen.activeChatRoomId == doc.id) continue;

        final isGroup = data['isGroup'] == true || !doc.id.contains('_');
        _notifyMessage(doc.id, lastSender, lastMessage, isGroup: isGroup);
      }
    }, onError: (Object e) => debugPrint('Message listener error: $e'));
  }

  static String _previewFor(String messageText) {
    final cleanMsg = messageText.toUpperCase().trim();
    if (cleanMsg.startsWith('[IMAGE]')) return '📷 Photo';
    if (cleanMsg.startsWith('[FILE]')) return '📄 File';
    if (cleanMsg.startsWith('[VIDEO]')) return '🎥 Video';
    if (cleanMsg.startsWith('[AUDIO]')) return '🎵 Voice note';
    return messageText;
  }

  Future<void> _notifyMessage(String chatRoomId, String senderId, String messageText, {required bool isGroup}) async {
    try {
      final senderUser = await ref.read(userRepositoryProvider).getUser(senderId);
      final displayMessage = _previewFor(messageText);

      String title = senderUser.name;
      String receiverId = senderUser.id;
      String receiverName = senderUser.name;
      if (isGroup) {
        try {
          final group = await ref.read(groupRepositoryProvider).getGroupById(chatRoomId);
          title = '${senderUser.name} · ${group.name}';
          receiverId = group.id;
          receiverName = group.name;
        } catch (_) {
          receiverId = chatRoomId;
          receiverName = 'Group chat';
        }
      }

      NotificationService.showNotification(id: chatRoomId.hashCode, title: title, body: displayMessage);

      if (mounted) {
        InAppNotificationManager.show(
          context: context,
          title: title,
          body: displayMessage,
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ChatScreen(receiverId: receiverId, receiverName: receiverName, isGroup: isGroup),
              ),
            );
          },
        );
      }
    } catch (e) {
      debugPrint('Could not show message notification: $e');
    }
  }

  void _listenToGroupRequests() {
    _groupRequestsSub = FirebaseFirestore.instance
        .collection('groups')
        .where('createdBy', isEqualTo: widget.currentUser.id)
        .snapshots()
        .listen((snapshot) {
      int count = 0;
      final newNotified = <String>{};

      for (final doc in snapshot.docs) {
        final data = doc.data();
        final groupName = data['name'] ?? 'Group';
        final pending = parseStringList(data['pendingMembers']);
        count += pending.length;

        for (final uid in pending) {
          final reqKey = '${doc.id}_$uid';
          newNotified.add(reqKey);
          // Notify for new keys only, and never on the first snapshot.
          if (!_isRequestsInitialLoad && !_notifiedRequests.contains(reqKey) && mounted) {
            _notifyNewRequest(groupName);
          }
        }
      }

      if (mounted) {
        setState(() {
          _pendingRequestsCount = count;
          _notifiedRequests = newNotified;
          _isRequestsInitialLoad = false;
        });
      }
    }, onError: (Object e) => debugPrint('Group request listener error: $e'));
  }

  void _notifyNewRequest(String groupName) {
    NotificationService.showNotification(
      id: groupName.hashCode,
      title: 'New join request',
      body: 'Someone wants to join $groupName',
    );
    if (mounted) {
      InAppNotificationManager.show(
        context: context,
        title: 'New join request',
        body: 'Someone wants to join $groupName',
        icon: Icons.group_add_rounded,
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const GroupRequestsScreen())),
      );
    }
  }

  void _showIncomingCallOverlay(String callId, Map<String, dynamic> data) {
    setState(() => _isCallDialogShowing = true);

    void reset() {
      if (mounted) {
        setState(() {
          _isCallDialogShowing = false;
          _activeCallId = null;
        });
      }
    }

    showGeneralDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierColor: AppTheme.ink.withValues(alpha: 0.7),
      transitionDuration: AppTheme.medium,
      pageBuilder: (context, _, _) => IncomingCallDialog(callId: callId, data: data),
      transitionBuilder: (context, animation, _, child) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween(begin: 0.9, end: 1.0).animate(CurvedAnimation(parent: animation, curve: Curves.easeOutBack)),
          child: child,
        ),
      ),
    ).then((_) => reset(), onError: (_) => reset());
  }

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider) ?? widget.currentUser;
    final firstName = user.name.trim().split(RegExp(r'\s+')).first;
    final item = _items[_currentIndex];
    final text = Theme.of(context).textTheme;

    return AuroraBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          toolbarHeight: 72,
          titleSpacing: 20,
          title: AnimatedSwitcher(
            duration: AppTheme.medium,
            transitionBuilder: (child, anim) => FadeTransition(
              opacity: anim,
              child: SlideTransition(
                position: Tween(begin: const Offset(0, 0.3), end: Offset.zero).animate(anim),
                child: child,
              ),
            ),
            child: Column(
              key: ValueKey(_currentIndex),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  firstName.isEmpty ? _greeting() : '${_greeting()}, $firstName',
                  style: text.bodySmall?.copyWith(color: AppTheme.textMuted),
                ),
                Text(item.title, style: text.headlineSmall),
              ],
            ),
          ),
          actions: [
            GlassIconButton(
              icon: _pendingRequestsCount > 0 ? Icons.notifications_active_rounded : Icons.notifications_none_rounded,
              color: _pendingRequestsCount > 0 ? AppTheme.warning : null,
              tooltip: 'Join requests',
              badge: CountBadge(count: _pendingRequestsCount),
              onPressed: () =>
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const GroupRequestsScreen())),
            ),
            const SizedBox(width: 10),
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: PressableScale(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => ProfileScreen(user: user, isOwnProfile: true)),
                ),
                child: Hero(
                  tag: 'avatar_${user.id}',
                  child: MeetraAvatar(name: user.name, imageUrl: user.profileImage, radius: 20, ring: true),
                ),
              ),
            ),
          ],
        ),
        body: Stack(
          children: [
            for (var i = 0; i < _tabs.length; i++) _AnimatedTab(active: i == _currentIndex, child: _tabs[i]),
          ],
        ),
        bottomNavigationBar: _GlassNavBar(
          items: _items,
          currentIndex: _currentIndex,
          onTap: (idx) {
            if (idx != _currentIndex) setState(() => _currentIndex = idx);
          },
        ),
      ),
    );
  }
}

/// Keeps every tab alive (like IndexedStack) but animates the active one in.
class _AnimatedTab extends StatefulWidget {
  final bool active;
  final Widget child;
  const _AnimatedTab({required this.active, required this.child});

  @override
  State<_AnimatedTab> createState() => _AnimatedTabState();
}

class _AnimatedTabState extends State<_AnimatedTab> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: AppTheme.medium);

  @override
  void initState() {
    super.initState();
    if (widget.active) _c.value = 1;
  }

  @override
  void didUpdateWidget(covariant _AnimatedTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final curved = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);
    return Offstage(
      offstage: !widget.active,
      child: TickerMode(
        enabled: widget.active,
        child: FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween(begin: const Offset(0, 0.025), end: Offset.zero).animate(curved),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// Floating frosted navigation bar with a sliding gradient indicator.
class _GlassNavBar extends StatelessWidget {
  final List<_NavItem> items;
  final int currentIndex;
  final ValueChanged<int> onTap;

  const _GlassNavBar({required this.items, required this.currentIndex, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
        child: GlassCard(
          padding: const EdgeInsets.all(6),
          borderRadius: 28,
          blur: 20,
          child: SizedBox(
            height: 60,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final w = constraints.maxWidth / items.length;
                return Stack(
                  children: [
                    AnimatedPositioned(
                      duration: AppTheme.medium,
                      curve: Curves.easeOutBack,
                      left: w * currentIndex,
                      top: 0,
                      bottom: 0,
                      width: w,
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        decoration: BoxDecoration(
                          gradient: AppTheme.brandGradient,
                          borderRadius: BorderRadius.circular(22),
                          boxShadow: [
                            BoxShadow(
                              color: AppTheme.primaryBlue.withValues(alpha: 0.5),
                              blurRadius: 18,
                              spreadRadius: -4,
                            ),
                          ],
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        for (var i = 0; i < items.length; i++)
                          Expanded(
                            child: Semantics(
                              selected: i == currentIndex,
                              button: true,
                              label: items[i].label,
                              child: PressableScale(
                                pressedScale: 0.88,
                                onTap: () => onTap(i),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    AnimatedScale(
                                      scale: i == currentIndex ? 1.12 : 1,
                                      duration: AppTheme.medium,
                                      curve: Curves.easeOutBack,
                                      child: Icon(
                                        i == currentIndex ? items[i].activeIcon : items[i].icon,
                                        color: i == currentIndex ? Colors.white : AppTheme.textMuted,
                                        size: 24,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    AnimatedDefaultTextStyle(
                                      duration: AppTheme.fast,
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: i == currentIndex ? FontWeight.w800 : FontWeight.w500,
                                        color: i == currentIndex ? Colors.white : AppTheme.textMuted,
                                      ),
                                      child: Text(items[i].label, maxLines: 1),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class IncomingCallDialog extends StatefulWidget {
  final String callId;
  final Map<String, dynamic> data;

  const IncomingCallDialog({super.key, required this.callId, required this.data});

  @override
  State<IncomingCallDialog> createState() => _IncomingCallDialogState();
}

class _IncomingCallDialogState extends State<IncomingCallDialog> {
  StreamSubscription? _callSub;
  late final AudioPlayer _audioPlayer;
  Timer? _ringingTimeoutTimer;
  bool _actionTaken = false;

  @override
  void initState() {
    super.initState();
    _audioPlayer = AudioPlayer();

    // Auto-timeout after 45 seconds to prevent stale ringing dialogs if offline or events are missed
    _ringingTimeoutTimer = Timer(const Duration(seconds: 45), () {
      if (mounted) {
        _declineCall();
      }
    });
    
    // Set audio context to force output to speaker or appropriate channels (fixes routing volume issues)
    try {
      final playerContext = AudioContext(
        android: const AudioContextAndroid(
          contentType: AndroidContentType.speech,
          usageType: AndroidUsageType.voiceCommunication,
          audioFocus: AndroidAudioFocus.gainTransientMayDuck,
        ),
        iOS: AudioContextIOS(
          category: AVAudioSessionCategory.playAndRecord,
          options: const {
            AVAudioSessionOptions.defaultToSpeaker,
            AVAudioSessionOptions.mixWithOthers,
          },
        ),
      );
      _audioPlayer.setAudioContext(playerContext);
    } catch (_) {}

    // Play ringing sound on loop (using our bundled royalty-free asset)
    _audioPlayer.setReleaseMode(ReleaseMode.loop);
    try {
      _audioPlayer.play(AssetSource('sounds/ringtone.mp3'));
    } catch (_) {}

    // Listen to call doc changes
    _callSub = FirebaseFirestore.instance
        .collection('calls')
        .doc(widget.callId)
        .snapshots()
        .listen((snapshot) {
      if (_actionTaken) return;
      if (!snapshot.exists) {
        if (mounted) {
          _actionTaken = true;
          _callSub?.cancel();
          Navigator.of(context).pop();
        }
        return;
      }
      final status = snapshot.data()?['status'];
      if (status != 'ringing') {
        if (mounted) {
          _actionTaken = true;
          _callSub?.cancel();
          Navigator.of(context).pop();
        }
      }
    });
  }

  @override
  void dispose() {
    _callSub?.cancel();
    _ringingTimeoutTimer?.cancel();
    _audioPlayer.stop();
    _audioPlayer.dispose();
    super.dispose();
  }

  Future<void> _declineCall() async {
    if (_actionTaken) return;
    _actionTaken = true;
    await _callSub?.cancel();
    try {
      await FirebaseFirestore.instance.collection('calls').doc(widget.callId).update({'status': 'rejected'});
    } catch (e) {
      debugPrint('Could not decline call: $e');
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _acceptCall() async {
    if (_actionTaken) return;
    _actionTaken = true;
    await _callSub?.cancel();

    try {
      await FirebaseFirestore.instance.collection('calls').doc(widget.callId).update({'status': 'connected'});
    } catch (e) {
      debugPrint('Could not accept call: $e');
      if (mounted) {
        showMeetraSnack(context, 'This call is no longer available.', type: SnackType.warning);
        Navigator.of(context).pop();
      }
      return;
    }

    if (!mounted) return;
    // Capture the navigator before popping: this dialog's context is gone
    // once it is removed.
    final navigator = Navigator.of(context);
    navigator.pop();
    navigator.push(
      MaterialPageRoute(
        builder: (context) => CallScreen(
          receiverName: widget.data['callerName'] ?? 'Student',
          receiverId: widget.data['callerId'] ?? '',
          isVideo: widget.data['isVideo'] == true,
          callId: widget.callId,
          isReceiver: true,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isVideo = widget.data['isVideo'] == true;
    final String callerName = (widget.data['callerName'] as String?) ?? 'Unknown';
    final text = Theme.of(context).textTheme;

    return PopScope(
      canPop: false, // Prevent back button dismissal
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Material(
            type: MaterialType.transparency,
            child: GlassCard(
              borderRadius: 32,
              blur: 26,
              tint: AppTheme.surface,
              padding: const EdgeInsets.fromLTRB(24, 30, 24, 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TagChip(
                    label: isVideo ? 'INCOMING VIDEO CALL' : 'INCOMING VOICE CALL',
                    icon: isVideo ? Icons.videocam_rounded : Icons.call_rounded,
                  ),
                  const SizedBox(height: 18),
                  PulseRings(
                    size: 170,
                    child: MeetraAvatar(name: callerName, radius: 46, ring: true),
                  ),
                  const SizedBox(height: 14),
                  Text(callerName, style: text.headlineSmall, textAlign: TextAlign.center),
                  const SizedBox(height: 6),
                  Text('is calling you…', style: text.bodyMedium?.copyWith(color: AppTheme.textMuted)),
                  const SizedBox(height: 30),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _CallActionButton(
                        icon: Icons.call_end_rounded,
                        label: 'Decline',
                        gradient: const LinearGradient(colors: [Color(0xFFFB7185), Color(0xFFE11D48)]),
                        onTap: _declineCall,
                      ),
                      _CallActionButton(
                        icon: isVideo ? Icons.videocam_rounded : Icons.call_rounded,
                        label: 'Accept',
                        gradient: const LinearGradient(colors: [Color(0xFF34D399), Color(0xFF059669)]),
                        onTap: _acceptCall,
                        wiggle: true,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CallActionButton extends StatefulWidget {
  final IconData icon;
  final String label;
  final Gradient gradient;
  final VoidCallback onTap;
  final bool wiggle;

  const _CallActionButton({
    required this.icon,
    required this.label,
    required this.gradient,
    required this.onTap,
    this.wiggle = false,
  });

  @override
  State<_CallActionButton> createState() => _CallActionButtonState();
}

class _CallActionButtonState extends State<_CallActionButton> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1200));

  @override
  void initState() {
    super.initState();
    if (widget.wiggle) _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        AnimatedBuilder(
          animation: _c,
          builder: (context, child) {
            // Short wiggle at the start of every cycle, then rest.
            final t = _c.value;
            final angle = t < 0.3 ? 0.18 * math.sin(t / 0.3 * math.pi * 4) : 0.0;
            return Transform.rotate(angle: angle, child: child);
          },
          child: PressableScale(
            onTap: widget.onTap,
            pressedScale: 0.88,
            child: Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: widget.gradient,
                boxShadow: [
                  BoxShadow(color: widget.gradient.colors.first.withValues(alpha: 0.5), blurRadius: 22),
                ],
              ),
              child: Icon(widget.icon, color: Colors.white, size: 30),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(widget.label, style: const TextStyle(color: AppTheme.textMuted, fontWeight: FontWeight.w600)),
      ],
    );
  }
}
