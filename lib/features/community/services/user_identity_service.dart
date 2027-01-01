// lib/features/community/services/user_identity_service.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:sakina_app/core/utils/phone_utils.dart';
import 'package:sakina_app/features/community/services/community_service.dart';

enum IdentityQueryType { handle, email, phone, invalid }

class UserIdentityService {
  UserIdentityService._();
  static final UserIdentityService instance = UserIdentityService._();

  static FirebaseFirestore get _db => FirebaseFirestore.instance;
  static final RegExp _handlePattern = RegExp(r'^[a-z0-9_]{3,20}$');
  static final RegExp _emailPattern =
      RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

  /// ينظّف المعرّف مثل "@Ahmed_99" -> "ahmed_99".
  static String normalizeHandle(String raw) {
    var cleaned = raw.trim().toLowerCase();
    if (cleaned.startsWith('@')) {
      cleaned = cleaned.substring(1);
    }
    return cleaned;
  }

  static bool isValidHandle(String raw) =>
      _handlePattern.hasMatch(normalizeHandle(raw));

  static IdentityQueryType detectQueryType(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return IdentityQueryType.invalid;
    if (_emailPattern.hasMatch(trimmed.toLowerCase())) {
      return IdentityQueryType.email;
    }
    if (trimmed.startsWith('@')) {
      return isValidHandle(trimmed)
          ? IdentityQueryType.handle
          : IdentityQueryType.invalid;
    }
    if (PhoneUtils.isValidPhone(trimmed)) {
      return IdentityQueryType.phone;
    }
    if (isValidHandle(trimmed)) {
      return IdentityQueryType.handle;
    }
    return IdentityQueryType.invalid;
  }

  User? get _currentUser {
    try {
      return FirebaseAuth.instance.currentUser;
    } catch (_) {
      return null;
    }
  }

  /// يتأكد من وجود ملف المستخدم في users/{uid} بالبريد الإلكتروني مجاناً بدون SMS.
  Future<void> ensureUserProfile({String? displayName}) async {
    final user = _currentUser;
    if (user == null) return;

    final ref = _db.collection('users').doc(user.uid);
    final email = (user.email ?? '').trim().toLowerCase();
    final name = (displayName ?? user.displayName ?? 'مستخدم سكينة').trim();

    await ref.set({
      'name': name,
      if (email.isNotEmpty) 'email': email,
      if (user.photoURL != null && user.photoURL!.isNotEmpty)
        'photoUrl': user.photoURL,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<String?> getMyHandle() async {
    final user = _currentUser;
    if (user == null) return null;
    final snap = await _db.collection('users').doc(user.uid).get();
    final handle = snap.data()?['handle']?.toString();
    if (handle == null || handle.isEmpty) return null;
    return '@$handle';
  }

  /// يحجز @handle فريد بشكل ذري عبر Transaction بحيث لا يتكرر بين شخصين أبداً.
  Future<String> claimHandle(String rawHandle) async {
    final user = _currentUser;
    if (user == null) {
      throw 'سجّل الدخول أولاً بالبريد الإلكتروني لحجز معرّفك.';
    }

    final handle = normalizeHandle(rawHandle);
    if (!isValidHandle(handle)) {
      throw 'المعرّف يجب أن يكون من 3 إلى 20 حرفاً (أحرف إنجليزية صغيرة، أرقام، أو _).';
    }

    final userRef = _db.collection('users').doc(user.uid);
    final handleRef = _db.collection('usernames').doc(handle);

    await _db.runTransaction((tx) async {
      final existingUser = await tx.get(userRef);
      final oldHandle = existingUser.data()?['handle']?.toString();

      final existingHandle = await tx.get(handleRef);
      if (existingHandle.exists && existingHandle.data()?['uid'] != user.uid) {
        throw 'هذا المعرّف (@$handle) محجوز لشخص آخر، جرّب اسماً آخر.';
      }

      if (oldHandle != null && oldHandle.isNotEmpty && oldHandle != handle) {
        tx.delete(_db.collection('usernames').doc(oldHandle));
      }

      final email = (user.email ?? '').trim().toLowerCase();
      tx.set(handleRef, {
        'uid': user.uid,
        'createdAt': FieldValue.serverTimestamp(),
      });
      tx.set(
        userRef,
        {
          'handle': handle,
          'name': (user.displayName ?? 'مستخدم سكينة').trim(),
          if (email.isNotEmpty) 'email': email,
          'updatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
    });

    return '@$handle';
  }

  /// بحث ذكي موحد: @handle أو بريد إلكتروني أو رقم هاتف محفوظ.
  Future<UserSearchResult?> searchUser(String rawQuery) async {
    final trimmed = rawQuery.trim();
    final type = detectQueryType(trimmed);

    switch (type) {
      case IdentityQueryType.handle:
        return _searchByHandle(normalizeHandle(trimmed));
      case IdentityQueryType.email:
        return _searchByEmail(trimmed.toLowerCase());
      case IdentityQueryType.phone:
        return CS.searchUserByPhone(trimmed);
      case IdentityQueryType.invalid:
        return null;
    }
  }

  Future<UserSearchResult?> _searchByHandle(String handle) async {
    final handleDoc = await _db.collection('usernames').doc(handle).get();
    if (!handleDoc.exists) return null;

    final uid = handleDoc.data()?['uid']?.toString();
    if (uid == null || uid.isEmpty) return null;

    final userDoc = await _db.collection('users').doc(uid).get();
    final data = userDoc.data() ?? {};
    return UserSearchResult(
      uid: uid,
      name: data['name']?.toString() ?? '@$handle',
      email: data['email']?.toString() ?? '',
      photoUrl: data['photoUrl']?.toString() ?? '',
      phone: '@$handle',
    );
  }

  Future<UserSearchResult?> _searchByEmail(String email) async {
    final snap = await _db
        .collection('users')
        .where('email', isEqualTo: email)
        .limit(1)
        .get();
    if (snap.docs.isEmpty) return null;

    final doc = snap.docs.first;
    final data = doc.data();
    final handle = data['handle']?.toString();
    return UserSearchResult(
      uid: doc.id,
      name: data['name']?.toString() ?? 'مستخدم سكينة',
      email: data['email']?.toString() ?? email,
      photoUrl: data['photoUrl']?.toString() ?? '',
      phone: (handle != null && handle.isNotEmpty)
          ? '@$handle'
          : (data['phoneNumber']?.toString() ?? ''),
    );
  }
}
