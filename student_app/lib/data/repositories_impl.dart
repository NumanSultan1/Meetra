import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:study_finder_shared/study_finder_shared.dart';
import '../domain/repositories.dart';

// ==========================================
// FIREBASE REPOSITORIES
// ==========================================

/// Turns Firebase Auth error codes into messages a student can act on.
String friendlyAuthError(Object error) {
  if (error is FirebaseAuthException) {
    switch (error.code) {
      case 'invalid-email':
        return 'That email address does not look right.';
      case 'user-disabled':
        return 'This account has been disabled.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
      case 'INVALID_LOGIN_CREDENTIALS':
        return 'Email or password is incorrect.';
      case 'email-already-in-use':
        return 'An account already exists for this email.';
      case 'weak-password':
        return 'Please choose a stronger password (at least 6 characters).';
      case 'too-many-requests':
        return 'Too many attempts. Please wait a moment and try again.';
      case 'network-request-failed':
        return 'No internet connection. Please check your network.';
      default:
        return error.message ?? 'Authentication failed (${error.code}).';
    }
  }
  return error.toString().replaceFirst('Exception: ', '');
}

UserModel _basicUserFromFirebase(User u, {String? fallbackName}) => UserModel(
      id: u.uid,
      name: u.displayName ?? fallbackName ?? '',
      email: u.email ?? '',
      university: '',
      semester: '',
      subjects: const [],
      profileImage: u.photoURL ?? '',
      studyGoals: '',
      availability: '',
    );

class FirebaseAuthRepository implements AuthRepository {
  final _auth = FirebaseAuth.instance;
  final _firestore = FirebaseFirestore.instance;

  @override
  Stream<UserModel?> get onAuthStateChanged {
    return _auth.authStateChanges().asyncMap((firebaseUser) async {
      if (firebaseUser == null) return null;
      try {
        final doc = await _firestore.collection('users').doc(firebaseUser.uid).get();
        if (!doc.exists) return _basicUserFromFirebase(firebaseUser);
        // Enforce admin suspension (temporary bans expire on their own).
        if (isSuspensionActive(doc.data())) {
          await _auth.signOut();
          return null;
        }
        return UserModel.fromMap(doc.data()!, firebaseUser.uid);
      } catch (_) {
        // A transient Firestore error must not log the user out of the UI.
        return _basicUserFromFirebase(firebaseUser);
      }
    });
  }

  @override
  UserModel? get currentUser {
    final u = _auth.currentUser;
    if (u == null) return null;
    return _basicUserFromFirebase(u);
  }

  @override
  Future<UserModel> login(String email, String password) async {
    try {
      final cred = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final user = cred.user!;
      final doc = await _firestore.collection('users').doc(user.uid).get();

      if (doc.exists && isSuspensionActive(doc.data())) {
        await _auth.signOut();
        throw Exception('Your account has been suspended. Please contact support.');
      }

      if (doc.exists) return UserModel.fromMap(doc.data()!, user.uid);
      return _basicUserFromFirebase(user, fallbackName: email.split('@').first);
    } on FirebaseAuthException catch (e) {
      throw Exception(friendlyAuthError(e));
    }
  }

  @override
  Future<UserModel> register(String email, String password, String name) async {
    try {
      final cred = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      await cred.user!.updateDisplayName(name.trim());
      final user = UserModel(
        id: cred.user!.uid,
        name: name.trim(),
        email: email.trim(),
        university: '',
        semester: '',
        subjects: const [],
        profileImage: '',
        studyGoals: '',
        availability: '',
      );
      await _firestore.collection('users').doc(user.id).set(user.toMap());
      return user;
    } on FirebaseAuthException catch (e) {
      throw Exception(friendlyAuthError(e));
    }
  }

  @override
  Future<void> logout() => _auth.signOut();

  @override
  Future<void> sendPasswordResetEmail(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim());
    } on FirebaseAuthException catch (e) {
      throw Exception(friendlyAuthError(e));
    }
  }

  @override
  Future<void> verifyEmail() async => _auth.currentUser?.sendEmailVerification();
}

class FirebaseUserRepository implements UserRepository {
  final _firestore = FirebaseFirestore.instance;

  /// Fields a student is allowed to edit on their own profile.
  static Map<String, dynamic> _editableFields(UserModel user) => {
        'id': user.id,
        'name': user.name,
        'email': user.email,
        'university': user.university,
        'semester': user.semester,
        'subjects': user.subjects,
        'profileImage': user.profileImage,
        'studyGoals': user.studyGoals,
        'availability': user.availability,
      };

  @override
  Future<UserModel> getUser(String id) async {
    final doc = await _firestore.collection('users').doc(id).get();
    if (!doc.exists) throw Exception('User not found');
    return UserModel.fromMap(doc.data()!, id);
  }

  @override
  Future<void> updateUser(UserModel user) =>
      // merge: keeps fields this model doesn't know about and never
      // overwrites moderation fields (which the rules would reject anyway).
      _firestore.collection('users').doc(user.id).set(_editableFields(user), SetOptions(merge: true));

  @override
  Future<void> updateUserFields(String userId, Map<String, dynamic> fields) =>
      _firestore.collection('users').doc(userId).set(fields, SetOptions(merge: true));

  @override
  Future<List<UserModel>> searchUsers({String? query, String? semester, String? subject}) async {
    Query<Map<String, dynamic>> q = _firestore.collection('users');
    if (semester?.isNotEmpty == true) q = q.where('semester', isEqualTo: semester);
    final snap = await q.limit(100).get();
    final selfId = FirebaseAuth.instance.currentUser?.uid;
    Iterable<UserModel> results = snap.docs
        .map((d) => UserModel.fromMap(d.data(), d.id))
        .where((u) => u.id != selfId && u.suspended != true);
    final needle = query?.trim().toLowerCase() ?? '';
    if (needle.isNotEmpty) {
      results = results.where((u) =>
          u.name.toLowerCase().contains(needle) || u.university.toLowerCase().contains(needle));
    }
    final subjectNeedle = subject?.trim().toLowerCase() ?? '';
    if (subjectNeedle.isNotEmpty) {
      results = results.where((u) => u.subjects.any((s) => s.toLowerCase().contains(subjectNeedle)));
    }
    return results.toList();
  }

  @override
  Future<List<UserModel>> getMatchingPartners(UserModel user) async {
    final snap = await _firestore.collection('users').limit(100).get();
    final list = snap.docs
        .map((d) => UserModel.fromMap(d.data(), d.id))
        .where((u) => u.id != user.id && u.suspended != true)
        .toList();
    final mine = user.subjects.map((s) => s.toLowerCase()).toSet();
    int score(UserModel u) {
      var s = u.subjects.map((x) => x.toLowerCase()).toSet().intersection(mine).length * 3;
      if (user.semester.isNotEmpty && u.semester == user.semester) s += 2;
      if (user.university.isNotEmpty && u.university.toLowerCase() == user.university.toLowerCase()) s += 1;
      return s;
    }

    list.sort((a, b) => score(b).compareTo(score(a)));
    return list;
  }
}

/// Splits [ids] into chunks of 30 (Firestore's `whereIn` limit).
Future<List<UserModel>> _fetchUsersByIds(FirebaseFirestore db, List<String> ids) async {
  final unique = ids.toSet().where((id) => id.isNotEmpty).toList();
  final result = <UserModel>[];
  for (var i = 0; i < unique.length; i += 30) {
    final chunk = unique.sublist(i, i + 30 > unique.length ? unique.length : i + 30);
    final snap = await db.collection('users').where(FieldPath.documentId, whereIn: chunk).get();
    result.addAll(snap.docs.map((d) => UserModel.fromMap(d.data(), d.id)));
  }
  return result;
}

class FirebaseGroupRepository implements GroupRepository {
  final _firestore = FirebaseFirestore.instance;

  @override
  Future<GroupModel> createGroup(GroupModel group) async {
    final ref = _firestore.collection('groups').doc();
    final newGroup = group.copyWith(id: ref.id);
    await ref.set(newGroup.toMap());
    return newGroup;
  }

  @override
  Stream<List<GroupModel>> getGroupsStream() {
    return _firestore.collection('groups').snapshots().map((snap) {
      final groups = snap.docs.map((d) => GroupModel.fromMap(d.data(), d.id)).toList();
      groups.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      return groups;
    });
  }

  @override
  Future<List<GroupModel>> getGroups({String? subject}) async {
    Query<Map<String, dynamic>> q = _firestore.collection('groups');
    if (subject?.isNotEmpty == true) q = q.where('subject', isEqualTo: subject);
    final snap = await q.get();
    return snap.docs.map((d) => GroupModel.fromMap(d.data(), d.id)).toList();
  }

  @override
  Future<GroupModel> getGroupById(String id) async {
    final doc = await _firestore.collection('groups').doc(id).get();
    if (!doc.exists) throw Exception('Group not found');
    return GroupModel.fromMap(doc.data()!, id);
  }

  @override
  Future<void> requestJoin(String groupId, String userId) =>
      _firestore.collection('groups').doc(groupId).update({
        'pendingMembers': FieldValue.arrayUnion([userId]),
      });

  @override
  Future<void> cancelJoinRequest(String groupId, String userId) =>
      _firestore.collection('groups').doc(groupId).update({
        'pendingMembers': FieldValue.arrayRemove([userId]),
      });

  @override
  Future<void> approveJoin(String groupId, String userId) =>
      _firestore.collection('groups').doc(groupId).update({
        'members': FieldValue.arrayUnion([userId]),
        'pendingMembers': FieldValue.arrayRemove([userId]),
      });

  @override
  Future<void> rejectJoin(String groupId, String userId) =>
      _firestore.collection('groups').doc(groupId).update({
        'pendingMembers': FieldValue.arrayRemove([userId]),
      });

  @override
  Future<void> joinGroup(String groupId, String userId) =>
      _firestore.collection('groups').doc(groupId).update({
        'members': FieldValue.arrayUnion([userId]),
      });

  @override
  Future<void> leaveGroup(String groupId, String userId) =>
      _firestore.collection('groups').doc(groupId).update({
        'members': FieldValue.arrayRemove([userId]),
      });

  @override
  Future<List<UserModel>> getGroupMembers(String groupId) async {
    final grp = await getGroupById(groupId);
    if (grp.members.isEmpty) return [];
    return _fetchUsersByIds(_firestore, grp.members);
  }

  @override
  Future<void> deleteGroup(String groupId) => _firestore.collection('groups').doc(groupId).delete();
}

class FirebaseSessionRepository implements SessionRepository {
  final _firestore = FirebaseFirestore.instance;

  @override
  Stream<List<SessionModel>> getSessionsStream() {
    return _firestore.collection('sessions').snapshots().map((snap) {
      final sessions = snap.docs.map((d) => SessionModel.fromMap(d.data(), d.id)).toList();
      sessions.sort((a, b) => a.date.compareTo(b.date));
      return sessions;
    });
  }

  @override
  Future<SessionModel> createSession(SessionModel session) async {
    final ref = _firestore.collection('sessions').doc();
    final newSession = session.copyWith(id: ref.id);
    await ref.set(newSession.toMap());
    return newSession;
  }

  @override
  Future<List<SessionModel>> getSessions({String? subject}) async {
    Query<Map<String, dynamic>> q = _firestore.collection('sessions');
    if (subject?.isNotEmpty == true) q = q.where('subject', isEqualTo: subject);
    final snap = await q.get();
    final sessions = snap.docs.map((d) => SessionModel.fromMap(d.data(), d.id)).toList();
    sessions.sort((a, b) => a.date.compareTo(b.date));
    return sessions;
  }

  @override
  Future<void> joinSession(String sessionId, String userId) =>
      _firestore.collection('sessions').doc(sessionId).update({
        'participants': FieldValue.arrayUnion([userId]),
      });

  @override
  Future<List<UserModel>> getSessionParticipants(String sessionId) async {
    final doc = await _firestore.collection('sessions').doc(sessionId).get();
    final data = doc.data();
    if (data == null) return [];
    final sess = SessionModel.fromMap(data, sessionId);
    if (sess.participants.isEmpty) return [];
    return _fetchUsersByIds(_firestore, sess.participants);
  }
}

class FirebaseChatRepository implements ChatRepository {
  final _firestore = FirebaseFirestore.instance;

  @override
  Stream<List<MessageModel>> getMessages(String chatRoomId) {
    final currentUserId = FirebaseAuth.instance.currentUser?.uid ?? '';
    return _firestore
        .collection('chats')
        .doc(chatRoomId)
        .collection('messages')
        .orderBy('timestamp', descending: false)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => MessageModel.fromMap(d.data(), d.id))
            .where((m) => !m.deletedFor.contains(currentUserId))
            .toList());
  }

  @override
  Future<void> sendMessage(MessageModel message) async {
    final chatRoomId = message.receiverId;
    final messagesRef = _firestore.collection('chats').doc(chatRoomId).collection('messages').doc();

    final batch = _firestore.batch();

    // 1. The message itself (server timestamp keeps ordering consistent).
    final map = message.copyWith(id: messagesRef.id).toMap();
    map['timestamp'] = FieldValue.serverTimestamp();
    batch.set(messagesRef, map);

    // 2. Chat room metadata for inbox ordering, unread badges and notifications.
    final chatRoomRef = _firestore.collection('chats').doc(chatRoomId);
    final isGroup = !chatRoomId.contains('_');
    final Map<String, dynamic> updateData = {
      'lastMessage': message.message,
      'lastMessageTimestamp': FieldValue.serverTimestamp(),
      'lastMessageSenderId': message.senderId,
    };

    if (!isGroup) {
      final participants = chatRoomId.split('_');
      final otherUserId = participants.firstWhere((id) => id != message.senderId, orElse: () => '');
      updateData['participants'] = participants;
      updateData['isGroup'] = false;
      if (otherUserId.isNotEmpty) {
        updateData['unread_$otherUserId'] = FieldValue.increment(1);
      }
    } else {
      updateData['participants'] = FieldValue.arrayUnion([message.senderId]);
      updateData['isGroup'] = true;
    }

    batch.set(chatRoomRef, updateData, SetOptions(merge: true));
    await batch.commit();
  }

  @override
  Future<void> deleteMessage(String chatRoomId, String messageId) =>
      _firestore.collection('chats').doc(chatRoomId).collection('messages').doc(messageId).delete();

  @override
  Future<void> deleteMessageForMe(String chatRoomId, String messageId, String userId) =>
      _firestore.collection('chats').doc(chatRoomId).collection('messages').doc(messageId).update({
        'deletedFor': FieldValue.arrayUnion([userId]),
      });
}

class FirebaseNoteRepository implements NoteRepository {
  final _firestore = FirebaseFirestore.instance;

  @override
  Future<NoteModel> uploadNote(NoteModel note) async {
    final ref = _firestore.collection('notes').doc();
    final newNote = note.copyWith(id: ref.id, uploadedAt: note.uploadedAt ?? DateTime.now());
    await ref.set(newNote.toMap());
    return newNote;
  }

  @override
  Future<List<NoteModel>> getNotes({String? subject, String? semester, String? query}) async {
    Query<Map<String, dynamic>> q = _firestore.collection('notes');
    if (subject?.isNotEmpty == true) q = q.where('subject', isEqualTo: subject);
    if (semester?.isNotEmpty == true) q = q.where('semester', isEqualTo: semester);
    final snap = await q.get();
    Iterable<NoteModel> results = snap.docs.map((d) => NoteModel.fromMap(d.data(), d.id));
    final needle = query?.trim().toLowerCase() ?? '';
    if (needle.isNotEmpty) {
      results = results.where((n) =>
          n.title.toLowerCase().contains(needle) ||
          n.subject.toLowerCase().contains(needle) ||
          n.teacher.toLowerCase().contains(needle));
    }
    final list = results.toList()
      ..sort((a, b) => (b.uploadedAt ?? DateTime(0)).compareTo(a.uploadedAt ?? DateTime(0)));
    return list;
  }

  @override
  Future<void> deleteNote(String noteId) => _firestore.collection('notes').doc(noteId).delete();
}

class FirebaseReportRepository implements ReportRepository {
  final _firestore = FirebaseFirestore.instance;

  @override
  Future<void> submitReport(ReportModel report) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) throw Exception('Please sign in again to send a report.');
    final ref = _firestore.collection('reports').doc();
    // reportedBy lets admins follow up and is required by the security rules.
    await ref.set(report.copyWith(id: ref.id, reportedBy: uid, status: 'pending').toMap());
  }
}
