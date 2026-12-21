import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:study_finder_shared/study_finder_shared.dart';
import '../core/providers.dart';
import '../core/theme.dart';
import 'profile_screen.dart';
import 'chat_screen.dart';

const _semesters = [
  'Semester 1', 'Semester 2', 'Semester 3', 'Semester 4',
  'Semester 5', 'Semester 6', 'Semester 7', 'Semester 8',
];

// ==========================================
// STUDY PARTNER MATCHING
// ==========================================
class PartnerMatchingTab extends ConsumerStatefulWidget {
  const PartnerMatchingTab({super.key});
  @override
  ConsumerState<PartnerMatchingTab> createState() => _PartnerMatchingTabState();
}

class _PartnerMatchingTabState extends ConsumerState<PartnerMatchingTab> {
  final _searchController = TextEditingController();
  Timer? _debounce;
  String _selectedSemester = '';
  String _selectedSubject = '';
  List<UserModel> _partners = [];
  bool _isLoading = true;
  String? _error;

  StreamSubscription? _chatsSubscription;
  Map<String, Map<String, dynamic>> _chatMetadata = {};

  String get _currentUserId => ref.read(currentUserIdProvider);

  @override
  void initState() {
    super.initState();
    _loadPartners();
    _listenToChats();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    _chatsSubscription?.cancel();
    super.dispose();
  }

  void _listenToChats() {
    final uid = _currentUserId;
    if (uid.isEmpty) return;

    _chatsSubscription = FirebaseFirestore.instance
        .collection('chats')
        .where('participants', arrayContains: uid)
        .snapshots()
        .listen((snapshot) {
      final temp = <String, Map<String, dynamic>>{};
      for (final doc in snapshot.docs) {
        temp[doc.id] = doc.data();
      }
      if (!mounted) return;
      setState(() {
        _chatMetadata = temp;
        _sortPartners();
      });
    }, onError: (Object e) => debugPrint('Chat metadata listener error: $e'));
  }

  /// Most recent conversations first (no setState here; callers wrap it).
  void _sortPartners() {
    final uid = _currentUserId;
    if (uid.isEmpty) return;
    DateTime? lastAt(UserModel u) =>
        parseDateTimeValue(_chatMetadata[directChatRoomId(uid, u.id)]?['lastMessageTimestamp']);
    // Stable sort: keep match order for people you haven't chatted with.
    final indexed = _partners.asMap().entries.toList();
    indexed.sort((a, b) {
      final ta = lastAt(a.value);
      final tb = lastAt(b.value);
      if (ta == null && tb == null) return a.key.compareTo(b.key);
      if (ta == null) return 1;
      if (tb == null) return -1;
      return tb.compareTo(ta);
    });
    _partners = indexed.map((e) => e.value).toList();
  }

  bool get _hasFilters =>
      _searchController.text.trim().isNotEmpty || _selectedSemester.isNotEmpty || _selectedSubject.isNotEmpty;

  Future<void> _loadPartners() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final userRepo = ref.read(userRepositoryProvider);
      List<UserModel> result;
      if (_hasFilters) {
        result = await userRepo.searchUsers(
          query: _searchController.text.trim(),
          semester: _selectedSemester.isEmpty ? null : _selectedSemester,
          subject: _selectedSubject.isEmpty ? null : _selectedSubject,
        );
      } else {
        final me = ref.read(currentUserProvider);
        UserModel? full;
        if (me != null) {
          try {
            full = await userRepo.getUser(me.id);
          } catch (_) {
            full = me;
          }
        }
        result = full != null ? await userRepo.getMatchingPartners(full) : await userRepo.searchUsers();
      }
      if (!mounted) return;
      setState(() {
        _partners = result;
        _sortPartners();
      });
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not load partners. Pull down to try again.');
      debugPrint('Partner load failed: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _onSearchChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), _loadPartners);
  }

  @override
  Widget build(BuildContext context) {
    final uid = ref.watch(currentUserIdProvider);
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _searchController,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Search by name or university',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _searchController.text.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () {
                            _searchController.clear();
                            _loadPartners();
                          },
                        ),
                ),
                onChanged: (v) {
                  setState(() {}); // toggles the clear button
                  _onSearchChanged(v);
                },
              ),
            ),
            const SizedBox(width: 10),
            GlassIconButton(
              icon: Icons.tune_rounded,
              size: 52,
              tooltip: 'Filters',
              color: (_selectedSemester.isNotEmpty || _selectedSubject.isNotEmpty) ? AppTheme.secondaryTeal : null,
              onPressed: _showFilterBottomSheet,
            ),
          ],
        ),
      ),
      if (_selectedSemester.isNotEmpty || _selectedSubject.isNotEmpty)
        SizedBox(
          height: 40,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              if (_selectedSemester.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: InputChip(
                    label: Text(_selectedSemester),
                    onDeleted: () {
                      setState(() => _selectedSemester = '');
                      _loadPartners();
                    },
                  ),
                ),
              if (_selectedSubject.isNotEmpty)
                InputChip(
                  label: Text(_selectedSubject),
                  onDeleted: () {
                    setState(() => _selectedSubject = '');
                    _loadPartners();
                  },
                ),
            ],
          ),
        ),
      Expanded(
        child: AnimatedSwitcher(
          duration: AppTheme.medium,
          child: _isLoading
              ? const SkeletonList(key: ValueKey('loading'))
              : _error != null
                  ? EmptyState(
                      key: const ValueKey('error'),
                      icon: Icons.cloud_off_rounded,
                      title: 'Something went wrong',
                      message: _error,
                      action: TextButton.icon(
                        onPressed: _loadPartners,
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('Try again'),
                      ),
                    )
                  : _partners.isEmpty
                      ? EmptyState(
                          key: const ValueKey('empty'),
                          icon: Icons.person_search_rounded,
                          title: _hasFilters ? 'No matches' : 'No students yet',
                          message: _hasFilters
                              ? 'Try a different name, subject or semester.'
                              : 'Invite classmates to Meetra to start matching.',
                        )
                      : RefreshIndicator(
                          key: const ValueKey('list'),
                          color: AppTheme.secondaryTeal,
                          onRefresh: _loadPartners,
                          child: ListView.builder(
                            physics: const AlwaysScrollableScrollPhysics(),
                            itemCount: _partners.length,
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                            itemBuilder: (context, idx) {
                              final partner = _partners[idx];
                              final meta = _chatMetadata[directChatRoomId(uid, partner.id)];
                              final unread = (meta?['unread_$uid'] as num?)?.toInt() ?? 0;
                              return FadeSlideIn.staggered(
                                key: ValueKey(partner.id),
                                index: idx,
                                child: _PartnerCard(
                                  partner: partner,
                                  unreadCount: unread,
                                  lastMessage: meta?['lastMessage'] as String?,
                                  sharedSubjects: _sharedSubjects(partner),
                                ),
                              );
                            },
                          ),
                        ),
        ),
      ),
    ]);
  }

  int _sharedSubjects(UserModel partner) {
    final mine = (ref.read(currentUserProvider)?.subjects ?? const <String>[]).map((s) => s.toLowerCase()).toSet();
    return partner.subjects.where((s) => mine.contains(s.toLowerCase())).length;
  }

  void _showFilterBottomSheet() {
    final subjectCtrl = TextEditingController(text: _selectedSubject);
    var semester = _selectedSemester;
    showGlassSheet<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Filter study partners', style: Theme.of(ctx).textTheme.titleLarge),
            const SizedBox(height: 18),
            const Text('Semester', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final s in _semesters)
                  ChoiceChip(
                    label: Text(s.replaceFirst('Semester ', 'Sem ')),
                    selected: semester == s,
                    selectedColor: AppTheme.primaryBlue.withValues(alpha: 0.35),
                    onSelected: (v) => setSheet(() => semester = v ? s : ''),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            TextField(
              controller: subjectCtrl,
              decoration: const InputDecoration(
                labelText: 'Subject',
                hintText: 'e.g. Chemistry',
                prefixIcon: Icon(Icons.menu_book_rounded),
              ),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      setState(() {
                        _selectedSemester = '';
                        _selectedSubject = '';
                      });
                      _loadPartners();
                    },
                    child: const Text('Clear'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: GradientButton(
                    label: 'Apply filters',
                    height: 52,
                    onPressed: () {
                      Navigator.pop(ctx);
                      setState(() {
                        _selectedSemester = semester;
                        _selectedSubject = subjectCtrl.text.trim();
                      });
                      _loadPartners();
                    },
                  ),
                ),
              ],
            ),
          ]),
        ),
      ),
    ).whenComplete(subjectCtrl.dispose);
  }
}

class _PartnerCard extends StatelessWidget {
  final UserModel partner;
  final int unreadCount;
  final String? lastMessage;
  final int sharedSubjects;

  const _PartnerCard({
    required this.partner,
    required this.unreadCount,
    required this.lastMessage,
    required this.sharedSubjects,
  });

  void _openChat(BuildContext context) => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ChatScreen(receiverId: partner.id, receiverName: partner.name, isGroup: false),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final subtitle = [partner.university, partner.semester].where((s) => s.isNotEmpty).join(' · ');
    return GlassCard(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => ProfileScreen(user: partner, isOwnProfile: false)),
      ),
      child: Row(children: [
        Hero(
          tag: 'avatar_${partner.id}',
          child: MeetraAvatar(name: partner.name, imageUrl: partner.profileImage, radius: 28, ring: sharedSubjects > 0),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              partner.name.isEmpty ? 'Student' : partner.name,
              style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            if (subtitle.isNotEmpty)
              Text(subtitle,
                  style: text.bodySmall?.copyWith(color: AppTheme.textMuted),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, children: [
              if (sharedSubjects > 0)
                TagChip(
                  label: '$sharedSubjects shared',
                  color: AppTheme.success,
                  icon: Icons.bolt_rounded,
                ),
              ...partner.subjects.take(2).map((s) => TagChip(label: s, color: AppTheme.secondaryTeal)),
            ]),
            if (lastMessage != null && lastMessage!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                lastMessage!.startsWith('[') ? 'Shared an attachment' : lastMessage!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: text.bodySmall?.copyWith(
                  color: unreadCount > 0 ? Colors.white : AppTheme.textMuted,
                  fontWeight: unreadCount > 0 ? FontWeight.w700 : FontWeight.w400,
                ),
              ),
            ],
          ]),
        ),
        const SizedBox(width: 8),
        GlassIconButton(
          icon: Icons.chat_bubble_outline_rounded,
          tooltip: 'Message',
          color: AppTheme.secondaryTeal,
          badge: CountBadge(count: unreadCount),
          onPressed: () => _openChat(context),
        ),
      ]),
    );
  }
}

// ==========================================
// STUDY GROUPS
// ==========================================
class GroupsTab extends ConsumerStatefulWidget {
  const GroupsTab({super.key});
  @override
  ConsumerState<GroupsTab> createState() => _GroupsTabState();
}

class _GroupsTabState extends ConsumerState<GroupsTab> {
  // Created once: rebuilding the stream on every build made the list flicker.
  late final Stream<List<GroupModel>> _groupsStream = ref.read(groupRepositoryProvider).getGroupsStream();
  String _filter = 'all'; // all | mine

  Future<void> _run(Future<void> Function() action, {required String success, SnackType type = SnackType.success}) async {
    try {
      await action();
      if (mounted) showMeetraSnack(context, success, type: type);
    } catch (e) {
      if (mounted) showMeetraSnack(context, 'Something went wrong: ${e.toString().replaceFirst('Exception: ', '')}', type: SnackType.error);
    }
  }

  Future<void> _requestJoin(GroupModel group) {
    final uid = ref.read(currentUserIdProvider);
    return _run(
      () => ref.read(groupRepositoryProvider).requestJoin(group.id, uid),
      success: 'Request sent! The group owner will review it.',
    );
  }

  Future<void> _cancelRequest(GroupModel group) {
    final uid = ref.read(currentUserIdProvider);
    return _run(
      () => ref.read(groupRepositoryProvider).cancelJoinRequest(group.id, uid),
      success: 'Join request cancelled.',
      type: SnackType.info,
    );
  }

  Future<void> _leaveGroup(GroupModel group) async {
    final confirmed = await _confirm(
      title: 'Leave ${group.name}?',
      message: "You'll need to request to join again later.",
      action: 'Leave',
    );
    if (confirmed != true) return;
    final uid = ref.read(currentUserIdProvider);
    await _run(() => ref.read(groupRepositoryProvider).leaveGroup(group.id, uid),
        success: 'You left ${group.name}.', type: SnackType.info);
  }

  Future<void> _deleteGroup(GroupModel group) async {
    final confirmed = await _confirm(
      title: 'Delete ${group.name}?',
      message: 'This permanently removes the group for every member.',
      action: 'Delete',
    );
    if (confirmed != true) return;
    await _run(() => ref.read(groupRepositoryProvider).deleteGroup(group.id),
        success: 'Group deleted.', type: SnackType.warning);
  }

  Future<bool?> _confirm({required String title, required String message, required String action}) {
    return showDialog<bool>(
      context: context,
      builder: (dCtx) => PremiumDialog(
        title: title,
        icon: Icons.warning_amber_rounded,
        content: Text(message, textAlign: TextAlign.center, style: const TextStyle(color: AppTheme.textMuted)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dCtx, false), child: const Text('Cancel')),
          const SizedBox(width: 8),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.danger),
            onPressed: () => Navigator.pop(dCtx, true),
            child: Text(action),
          ),
        ],
      ),
    );
  }

  void _showGroupOptions(GroupModel group) {
    final uid = ref.read(currentUserIdProvider);
    final isOwner = group.createdBy == uid;
    final isMember = group.members.contains(uid);
    if (!isOwner && !isMember) return;

    showGlassSheet<void>(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(group.name, style: Theme.of(ctx).textTheme.titleLarge, maxLines: 1, overflow: TextOverflow.ellipsis),
            Text('${group.subject} · ${group.semester}', style: const TextStyle(color: AppTheme.textMuted)),
            const SizedBox(height: 16),
            if (isMember)
              ListTile(
                leading: const Icon(Icons.forum_rounded, color: AppTheme.secondaryTeal),
                title: const Text('Open group chat'),
                onTap: () {
                  Navigator.pop(ctx);
                  _openChat(group);
                },
              ),
            if (isMember && !isOwner)
              ListTile(
                leading: const Icon(Icons.logout_rounded, color: AppTheme.warning),
                title: const Text('Leave group'),
                onTap: () {
                  Navigator.pop(ctx);
                  _leaveGroup(group);
                },
              ),
            if (isOwner)
              ListTile(
                leading: const Icon(Icons.delete_outline_rounded, color: AppTheme.danger),
                title: const Text('Delete group'),
                subtitle: const Text('Only you, the owner, can do this'),
                onTap: () {
                  Navigator.pop(ctx);
                  _deleteGroup(group);
                },
              ),
          ],
        ),
      ),
    );
  }

  void _openChat(GroupModel group) => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => ChatScreen(receiverId: group.id, receiverName: group.name, isGroup: true)),
      );

  @override
  Widget build(BuildContext context) {
    final uid = ref.watch(currentUserIdProvider);

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_groups',
        onPressed: _showCreateGroupDialog,
        icon: const Icon(Icons.add_rounded),
        label: const Text('New group', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: StreamBuilder<List<GroupModel>>(
        stream: _groupsStream,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
            return const SkeletonList();
          }
          if (snapshot.hasError) {
            return const EmptyState(
              icon: Icons.cloud_off_rounded,
              title: "Couldn't load groups",
              message: 'Check your connection and try again.',
            );
          }
          final all = snapshot.data ?? [];
          final groups = _filter == 'mine'
              ? all.where((g) => g.members.contains(uid) || g.createdBy == uid).toList()
              : all;

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'all', label: Text('Discover'), icon: Icon(Icons.explore_rounded)),
                    ButtonSegment(value: 'mine', label: Text('My groups'), icon: Icon(Icons.star_rounded)),
                  ],
                  selected: {_filter},
                  showSelectedIcon: false,
                  onSelectionChanged: (s) => setState(() => _filter = s.first),
                ),
              ),
              Expanded(
                child: groups.isEmpty
                    ? EmptyState(
                        icon: Icons.hub_rounded,
                        title: _filter == 'mine' ? "You haven't joined a group" : 'No study groups yet',
                        message: 'Create one and invite classmates to learn together.',
                      )
                    : ListView.builder(
                        itemCount: groups.length,
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                        itemBuilder: (context, idx) {
                          final group = groups[idx];
                          return FadeSlideIn.staggered(
                            key: ValueKey(group.id),
                            index: idx,
                            child: _GroupCard(
                              group: group,
                              currentUserId: uid,
                              onLongPress: () => _showGroupOptions(group),
                              onOpenChat: () => _openChat(group),
                              onRequestJoin: () => _requestJoin(group),
                              onCancelRequest: () => _cancelRequest(group),
                              onLeave: () => _leaveGroup(group),
                              onApprove: (memberId) => _run(
                                () => ref.read(groupRepositoryProvider).approveJoin(group.id, memberId),
                                success: 'Member approved.',
                              ),
                              onReject: (memberId) => _run(
                                () => ref.read(groupRepositoryProvider).rejectJoin(group.id, memberId),
                                success: 'Request declined.',
                                type: SnackType.info,
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showCreateGroupDialog() {
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final subCtrl = TextEditingController();
    final mySemester = ref.read(currentUserProvider)?.semester ?? '';
    String chosenSemester = _semesters.contains(mySemester) ? mySemester : _semesters.first;
    bool saving = false;

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setInner) => PremiumDialog(
          title: 'Create study group',
          icon: Icons.groups_rounded,
          content: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: nameCtrl,
                maxLength: 50,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Group name', counterText: ''),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: subCtrl,
                maxLength: 50,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Subject (e.g. Chemistry)', counterText: ''),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: descCtrl,
                maxLines: 2,
                maxLength: 200,
                decoration: const InputDecoration(labelText: 'Description (optional)'),
              ),
              const SizedBox(height: 4),
              DropdownButtonFormField<String>(
                initialValue: chosenSemester,
                decoration: const InputDecoration(labelText: 'Semester'),
                items: _semesters.map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
                onChanged: (val) {
                  if (val != null) setInner(() => chosenSemester = val);
                },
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
                      final name = nameCtrl.text.trim();
                      final sub = subCtrl.text.trim();
                      if (name.isEmpty || sub.isEmpty) {
                        showMeetraSnack(context, 'Please enter a group name and subject.', type: SnackType.warning);
                        return;
                      }
                      final uid = ref.read(currentUserIdProvider);
                      setInner(() => saving = true);
                      try {
                        await ref.read(groupRepositoryProvider).createGroup(GroupModel(
                              id: '',
                              name: name,
                              description: descCtrl.text.trim(),
                              subject: sub,
                              semester: chosenSemester,
                              createdBy: uid,
                              members: [uid],
                            ));
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) showMeetraSnack(context, '$name created!', type: SnackType.success);
                      } catch (e) {
                        if (ctx.mounted) setInner(() => saving = false);
                        if (mounted) showMeetraSnack(context, 'Could not create group: $e', type: SnackType.error);
                      }
                    },
              child: saving ? const MeetraLoader.small() : const Text('Create'),
            ),
          ],
        ),
      ),
    ).whenComplete(() {
      nameCtrl.dispose();
      descCtrl.dispose();
      subCtrl.dispose();
    });
  }
}

class _GroupCard extends StatelessWidget {
  final GroupModel group;
  final String currentUserId;
  final VoidCallback onLongPress;
  final VoidCallback onOpenChat;
  final VoidCallback onRequestJoin;
  final VoidCallback onCancelRequest;
  final VoidCallback onLeave;
  final ValueChanged<String> onApprove;
  final ValueChanged<String> onReject;

  const _GroupCard({
    required this.group,
    required this.currentUserId,
    required this.onLongPress,
    required this.onOpenChat,
    required this.onRequestJoin,
    required this.onCancelRequest,
    required this.onLeave,
    required this.onApprove,
    required this.onReject,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final isMember = group.members.contains(currentUserId);
    final isOwner = group.createdBy == currentUserId;
    final hasPendingRequest = group.pendingMembers.contains(currentUserId);

    return GlassCard(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      onTap: isMember ? onOpenChat : null,
      onLongPress: onLongPress,
      glow: isOwner,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 46,
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              gradient: isMember ? AppTheme.brandGradient : null,
              color: isMember ? null : Colors.white.withValues(alpha: 0.08),
            ),
            child: Text(
              MeetraAvatar.initialsOf(group.name),
              style: const TextStyle(fontWeight: FontWeight.w800, color: Colors.white),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(group.name,
                  style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
              const SizedBox(height: 4),
              Wrap(spacing: 6, runSpacing: 4, children: [
                TagChip(label: group.subject, color: AppTheme.secondaryTeal),
                if (group.semester.isNotEmpty) TagChip(label: group.semester, color: AppTheme.primaryBlue),
                if (isOwner) const TagChip(label: 'Owner', color: AppTheme.warning, icon: Icons.star_rounded),
              ]),
            ]),
          ),
        ]),
        if (group.description.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(group.description, style: text.bodyMedium?.copyWith(color: AppTheme.textMuted)),
        ],
        if (isOwner && group.pendingMembers.isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTheme.warning.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppTheme.warning.withValues(alpha: 0.3)),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${group.pendingMembers.length} pending request(s)',
                  style: const TextStyle(fontWeight: FontWeight.w800, color: AppTheme.warning)),
              const SizedBox(height: 6),
              ...group.pendingMembers.map((uid) => _PendingMemberTile(
                    userId: uid,
                    onApprove: () => onApprove(uid),
                    onReject: () => onReject(uid),
                  )),
            ]),
          ),
        ],
        const SizedBox(height: 12),
        Row(children: [
          const Icon(Icons.people_alt_rounded, size: 16, color: AppTheme.textMuted),
          const SizedBox(width: 6),
          Text('${group.members.length} member${group.members.length == 1 ? '' : 's'}',
              style: text.bodySmall?.copyWith(fontWeight: FontWeight.w700)),
          const Spacer(),
          AnimatedSwitcher(
            duration: AppTheme.medium,
            transitionBuilder: (child, anim) => ScaleTransition(scale: anim, child: child),
            child: isMember
                ? Row(
                    key: const ValueKey('member'),
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!isOwner) TextButton(onPressed: onLeave, child: const Text('Leave')),
                      FilledButton.icon(
                        onPressed: onOpenChat,
                        icon: const Icon(Icons.forum_rounded, size: 18),
                        label: const Text('Chat'),
                      ),
                    ],
                  )
                : hasPendingRequest
                    ? OutlinedButton.icon(
                        key: const ValueKey('pending'),
                        onPressed: onCancelRequest,
                        icon: const Icon(Icons.hourglass_top_rounded, size: 18, color: AppTheme.warning),
                        label: const Text('Requested · Cancel'),
                      )
                    : FilledButton.icon(
                        key: const ValueKey('join'),
                        onPressed: onRequestJoin,
                        icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                        label: const Text('Request to join'),
                      ),
          ),
        ]),
      ]),
    );
  }
}

/// One pending join request with approve / reject buttons.
class _PendingMemberTile extends ConsumerStatefulWidget {
  final String userId;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  const _PendingMemberTile({required this.userId, required this.onApprove, required this.onReject});

  @override
  ConsumerState<_PendingMemberTile> createState() => _PendingMemberTileState();
}

class _PendingMemberTileState extends ConsumerState<_PendingMemberTile> {
  // Fetched once instead of on every rebuild.
  late final Future<UserModel> _user = ref.read(userRepositoryProvider).getUser(widget.userId);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<UserModel>(
      future: _user,
      builder: (ctx, snap) {
        final name = snap.data?.name ?? (snap.hasError ? 'Unknown student' : 'Loading…');
        return Row(children: [
          MeetraAvatar(name: name, imageUrl: snap.data?.profileImage, radius: 14),
          const SizedBox(width: 8),
          Expanded(child: Text(name, style: const TextStyle(fontSize: 13), overflow: TextOverflow.ellipsis)),
          IconButton(
            icon: const Icon(Icons.check_circle_rounded, color: AppTheme.success),
            onPressed: widget.onApprove,
            tooltip: 'Approve',
          ),
          IconButton(
            icon: const Icon(Icons.cancel_rounded, color: AppTheme.danger),
            onPressed: widget.onReject,
            tooltip: 'Reject',
          ),
        ]);
      },
    );
  }
}
