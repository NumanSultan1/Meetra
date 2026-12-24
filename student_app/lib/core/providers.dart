import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:study_finder_shared/study_finder_shared.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../domain/repositories.dart';
import '../data/repositories_impl.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) => FirebaseAuthRepository());
final userRepositoryProvider = Provider<UserRepository>((ref) => FirebaseUserRepository());
final groupRepositoryProvider = Provider<GroupRepository>((ref) => FirebaseGroupRepository());
final sessionRepositoryProvider = Provider<SessionRepository>((ref) => FirebaseSessionRepository());
final chatRepositoryProvider = Provider<ChatRepository>((ref) => FirebaseChatRepository());
final noteRepositoryProvider = Provider<NoteRepository>((ref) => FirebaseNoteRepository());
final reportRepositoryProvider = Provider<ReportRepository>((ref) => FirebaseReportRepository());

/// Auth state stream (null when signed out).
final authStateProvider = StreamProvider<UserModel?>((ref) {
  return ref.watch(authRepositoryProvider).onAuthStateChanged;
});

/// Live copy of the signed-in user's profile document, so edits (name, photo,
/// subjects) show up everywhere immediately. Signs the user out if an admin
/// suspends the account while the app is open.
final currentUserStreamProvider = StreamProvider<UserModel?>((ref) {
  final authUser = ref.watch(authStateProvider).valueOrNull;
  if (authUser == null) return Stream.value(null);

  return FirebaseFirestore.instance
      .collection('users')
      .doc(authUser.id)
      .snapshots()
      .map((doc) {
    final data = doc.data();
    if (data == null) return authUser;
    if (isSuspensionActive(data)) {
      FirebaseAuth.instance.signOut();
      return null;
    }
    return UserModel.fromMap(data, authUser.id);
  });
});

final currentUserProvider = Provider<UserModel?>((ref) {
  return ref.watch(currentUserStreamProvider).valueOrNull ?? ref.watch(authStateProvider).valueOrNull;
});

/// The signed-in user's id, or an empty string.
final currentUserIdProvider = Provider<String>((ref) {
  return ref.watch(currentUserProvider)?.id ?? FirebaseAuth.instance.currentUser?.uid ?? '';
});

/// Selected chat partner / group provider
final currentChatRecipientProvider = StateProvider<String?>((ref) => null);
