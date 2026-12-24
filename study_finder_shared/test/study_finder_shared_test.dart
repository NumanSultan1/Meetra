import 'package:flutter_test/flutter_test.dart';
import 'package:study_finder_shared/study_finder_shared.dart';

/// Mimics a Firestore `Timestamp` without depending on cloud_firestore.
class _FakeTimestamp {
  _FakeTimestamp(this.value);
  final DateTime value;
  DateTime toDate() => value;
}

void main() {
  group('parseDateTimeValue', () {
    test('reads ISO strings, DateTime, millis and Timestamp-like objects', () {
      final date = DateTime.utc(2026, 12, 21, 10, 30);
      expect(parseDateTimeValue(date.toIso8601String()), date);
      expect(parseDateTimeValue(date), date);
      expect(parseDateTimeValue(date.millisecondsSinceEpoch)!.toUtc(), date);
      expect(parseDateTimeValue(_FakeTimestamp(date)), date);
    });

    test('returns null for unknown values', () {
      expect(parseDateTimeValue(null), isNull);
      expect(parseDateTimeValue('not a date'), isNull);
      expect(parseDateTimeValue(const Object()), isNull);
    });
  });

  group('UserModel', () {
    test('does not crash on warnings stored as maps by the admin app', () {
      final user = UserModel.fromMap({
        'name': 'Ayesha',
        'warnings': [
          {'reason': 'Spam', 'date': '2026-12-01'},
          'Old style warning',
        ],
      }, 'u1');
      expect(user.warnings, ['Spam', 'Old style warning']);
      expect(user.subjects, isEmpty);
    });
  });

  group('MessageModel', () {
    test('uses the Firestore timestamp instead of "now"', () {
      final sent = DateTime.utc(2026, 1, 2, 3, 4);
      final m = MessageModel.fromMap({
        'senderId': 'a',
        'receiverId': 'a_b',
        'message': 'hi',
        'timestamp': _FakeTimestamp(sent),
      }, 'm1');
      expect(m.timestamp, sent);
    });
  });

  group('NoteModel', () {
    test('accepts Timestamp-like uploadedAt values', () {
      final at = DateTime.utc(2026, 5, 5);
      final n = NoteModel.fromMap({'uploadedAt': _FakeTimestamp(at)}, 'n1');
      expect(n.uploadedAt, at);
    });
  });

  group('isSuspensionActive', () {
    final now = DateTime(2026, 12, 21);
    test('permanent suspension stays active', () {
      expect(isSuspensionActive({'suspended': true}, now: now), isTrue);
    });
    test('temporary suspension expires', () {
      expect(
        isSuspensionActive({
          'suspended': true,
          'suspendedUntil': now.subtract(const Duration(hours: 1)).toIso8601String(),
        }, now: now),
        isFalse,
      );
      expect(
        isSuspensionActive({
          'suspended': true,
          'suspendedUntil': now.add(const Duration(days: 1)).toIso8601String(),
        }, now: now),
        isTrue,
      );
    });
    test('not suspended', () {
      expect(isSuspensionActive({'suspended': false}, now: now), isFalse);
      expect(isSuspensionActive(null, now: now), isFalse);
    });
  });

  test('directChatRoomId is order independent', () {
    expect(directChatRoomId('b', 'a'), 'a_b');
    expect(directChatRoomId('a', 'b'), 'a_b');
  });
}
