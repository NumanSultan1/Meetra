import 'package:study_finder_shared/study_finder_shared.dart';

abstract class AuthRepository {
  Stream<UserModel?> get onAuthStateChanged;
  UserModel? get currentUser;
  Future<UserModel> login(String email, String password);
  Future<UserModel> register(String email, String password, String name);
  Future<void> logout();
  Future<void> sendPasswordResetEmail(String email);
  Future<void> verifyEmail();
}

abstract class UserRepository {
  Future<UserModel> getUser(String id);

  /// Saves the editable profile fields of [user]. Moderation fields
  /// (suspended, warnings, role…) are never written from the client.
  Future<void> updateUser(UserModel user);

  /// Updates only the given fields (e.g. `{'profileImage': url}`).
  Future<void> updateUserFields(String userId, Map<String, dynamic> fields);
  Future<List<UserModel>> searchUsers({String? query, String? semester, String? subject});
  Future<List<UserModel>> getMatchingPartners(UserModel user);
}

abstract class GroupRepository {
  Future<GroupModel> createGroup(GroupModel group);
  Future<List<GroupModel>> getGroups({String? subject});
  Stream<List<GroupModel>> getGroupsStream();
  Future<GroupModel> getGroupById(String id);
  Future<void> joinGroup(String groupId, String userId);
  Future<void> leaveGroup(String groupId, String userId);
  Future<List<UserModel>> getGroupMembers(String groupId);
  Future<void> requestJoin(String groupId, String userId);
  Future<void> cancelJoinRequest(String groupId, String userId);
  Future<void> approveJoin(String groupId, String userId);
  Future<void> rejectJoin(String groupId, String userId);
  Future<void> deleteGroup(String groupId);
}

abstract class SessionRepository {
  Future<SessionModel> createSession(SessionModel session);
  Future<List<SessionModel>> getSessions({String? subject});
  Stream<List<SessionModel>> getSessionsStream();
  Future<void> joinSession(String sessionId, String userId);
  Future<List<UserModel>> getSessionParticipants(String sessionId);
}

abstract class ChatRepository {
  Stream<List<MessageModel>> getMessages(String chatRoomId);
  Future<void> sendMessage(MessageModel message);
  Future<void> deleteMessage(String chatRoomId, String messageId);
  Future<void> deleteMessageForMe(String chatRoomId, String messageId, String userId);
}

abstract class NoteRepository {
  Future<NoteModel> uploadNote(NoteModel note);
  Future<List<NoteModel>> getNotes({String? subject, String? semester, String? query});
  Future<void> deleteNote(String noteId);
}

abstract class ReportRepository {
  Future<void> submitReport(ReportModel report);
}
