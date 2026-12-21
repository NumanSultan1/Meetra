import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:study_finder_shared/study_finder_shared.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../core/providers.dart';
import '../core/theme.dart';

/// Join requests for every group the signed-in user owns.
class GroupRequestsScreen extends ConsumerStatefulWidget {
  const GroupRequestsScreen({super.key});

  @override
  ConsumerState<GroupRequestsScreen> createState() => _GroupRequestsScreenState();
}

class _GroupRequestsScreenState extends ConsumerState<GroupRequestsScreen> {
  // Created once (it used to be rebuilt on every setState, flashing a spinner).
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _stream = FirebaseFirestore.instance
      .collection('groups')
      .where('createdBy', isEqualTo: ref.read(currentUserIdProvider))
      .snapshots();

  final Set<String> _busy = {};

  Future<void> _decide(String groupId, String userId, {required bool approve}) async {
    final key = '${groupId}_$userId';
    setState(() => _busy.add(key));
    try {
      final repo = ref.read(groupRepositoryProvider);
      if (approve) {
        await repo.approveJoin(groupId, userId);
      } else {
        await repo.rejectJoin(groupId, userId);
      }
      if (mounted) {
        showMeetraSnack(
          context,
          approve ? 'Approved! They can now chat with the group.' : 'Request declined.',
          type: approve ? SnackType.success : SnackType.info,
        );
      }
    } catch (e) {
      if (mounted) showMeetraSnack(context, 'Could not update request: $e', type: SnackType.error);
    } finally {
      if (mounted) setState(() => _busy.remove(key));
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return AuroraBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: const Text('Join requests')),
        body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _stream,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const EmptyState(
                icon: Icons.cloud_off_rounded,
                title: "Couldn't load requests",
                message: 'Check your connection and try again.',
              );
            }
            if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
              return const SkeletonList(count: 3);
            }

            final groups = (snapshot.data?.docs ?? [])
                .map((d) => GroupModel.fromMap(d.data(), d.id))
                .where((g) => g.pendingMembers.isNotEmpty)
                .toList();

            if (groups.isEmpty) {
              return const EmptyState(
                icon: Icons.mark_email_read_rounded,
                title: "You're all caught up",
                message: 'New requests to join your groups will show up here.',
              );
            }

            return ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              itemCount: groups.length,
              itemBuilder: (context, idx) {
                final group = groups[idx];
                return FadeSlideIn.staggered(
                  key: ValueKey(group.id),
                  index: idx,
                  child: GlassCard(
                    margin: const EdgeInsets.only(bottom: 14),
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const GlowIconBadge(icon: Icons.hub_rounded, size: 40),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(group.name, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                                  Text('${group.pendingMembers.length} waiting · ${group.subject}',
                                      style: text.bodySmall?.copyWith(color: AppTheme.textMuted)),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        ...group.pendingMembers.map((uid) => _PendingMemberRow(
                              key: ValueKey('${group.id}_$uid'),
                              userId: uid,
                              busy: _busy.contains('${group.id}_$uid'),
                              onApprove: () => _decide(group.id, uid, approve: true),
                              onReject: () => _decide(group.id, uid, approve: false),
                            )),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _PendingMemberRow extends ConsumerStatefulWidget {
  final String userId;
  final bool busy;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  const _PendingMemberRow({
    super.key,
    required this.userId,
    required this.busy,
    required this.onApprove,
    required this.onReject,
  });

  @override
  ConsumerState<_PendingMemberRow> createState() => _PendingMemberRowState();
}

class _PendingMemberRowState extends ConsumerState<_PendingMemberRow> {
  late final Future<UserModel> _user = ref.read(userRepositoryProvider).getUser(widget.userId);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<UserModel>(
      future: _user,
      builder: (context, snap) {
        final user = snap.data;
        final name = user?.name ?? (snap.hasError ? 'Unknown student' : 'Loading…');
        final details = [user?.university ?? '', user?.semester ?? ''].where((s) => s.isNotEmpty).join(' · ');
        return Container(
          margin: const EdgeInsets.only(top: 8),
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              MeetraAvatar(name: name, imageUrl: user?.profileImage, radius: 20),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: const TextStyle(fontWeight: FontWeight.w700), overflow: TextOverflow.ellipsis),
                    if (details.isNotEmpty)
                      Text(details,
                          style: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
                          overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              if (widget.busy)
                const Padding(padding: EdgeInsets.all(8), child: MeetraLoader(size: 24))
              else ...[
                IconButton.filledTonal(
                  tooltip: 'Approve',
                  style: IconButton.styleFrom(backgroundColor: AppTheme.success.withValues(alpha: 0.2)),
                  onPressed: widget.onApprove,
                  icon: const Icon(Icons.check_rounded, color: AppTheme.success),
                ),
                const SizedBox(width: 4),
                IconButton.filledTonal(
                  tooltip: 'Decline',
                  style: IconButton.styleFrom(backgroundColor: AppTheme.danger.withValues(alpha: 0.2)),
                  onPressed: widget.onReject,
                  icon: const Icon(Icons.close_rounded, color: AppTheme.danger),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
