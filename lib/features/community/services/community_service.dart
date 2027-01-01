// lib/features/community/services/community_service.dart
//
// ✅ كل الدوال الأصلية محفوظة 100%
// ✅ إضافة: searchUserByPhone — البحث عن مستخدم برقم هاتفه
// ✅ إضافة: sendFriendRequest — إرسال طلب إضافة
// ✅ إضافة: acceptFriendRequest — قبول الطلب وفتح محادثة
// ✅ إضافة: searchMessages — بحث نصي في رسائل أي محادثة

import 'dart:io';
import 'dart:math';

import 'package:sakina_app/core/utils/phone_utils.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';

class CS {
  CS._();
  static FirebaseFirestore get _db => FirebaseFirestore.instance;
  static FirebaseStorage get _st => FirebaseStorage.instance;
  static User get me => FirebaseAuth.instance.currentUser!;

  // ═══════════════════════════════════════════
  //  GROUPS — محفوظ كما هو
  // ═══════════════════════════════════════════

  static Future<void> createGroup({
    required String name,
    required String desc,
    required String cat,
    required String emoji,
  }) async {
    final code = _code();
    await _db.collection('groups').add({
      'name':           name,
      'description':    desc,
      'category':       cat,
      'iconEmoji':      emoji,
      'createdBy':      me.uid,
      'createdAt':      FieldValue.serverTimestamp(),
      'members':        [me.uid],
      'admins':         [me.uid],
      'membersCount':   1,
      'membersNames':   {me.uid: me.displayName ?? 'مجهول'},
      'lastMessage':    'تم إنشاء المجموعة 🎉',
      'lastMessageAt':  FieldValue.serverTimestamp(),
      'inviteCode':     code,
      'pinnedMessage':  null,
      'announcement':   '',
      'messageCount':   0,
    });
  }

  /// الانضمام بكود — يُعيد null لو الكود خاطئ
  static Future<String?> joinByCode(String raw) async {
    final code = raw.trim().toUpperCase();
    if (code.isEmpty) return null;

    final q = await _db
        .collection('groups')
        .where('inviteCode', isEqualTo: code)
        .limit(1)
        .get();

    if (q.docs.isEmpty) return null;

    final doc     = q.docs.first;
    final members = List<String>.from(doc['members'] ?? []);
    if (!members.contains(me.uid)) {
      await doc.reference.update({
        'members':                FieldValue.arrayUnion([me.uid]),
        'membersCount':           FieldValue.increment(1),
        'membersNames.${me.uid}': me.displayName ?? 'مجهول',
      });
    }
    return doc.id;
  }

  // --- إضافة عضو برقم الهاتف (دالة أصلية محفوظة) ---
  static Future<void> addMemberByPhone(
      String groupId, String phoneNumber) async {
    final userSnap = await _db
        .collection('users')
        .where('phoneNumber', isEqualTo: phoneNumber.trim())
        .limit(1)
        .get();

    if (userSnap.docs.isEmpty) {
      throw 'هذا الرقم غير مسجل في التطبيق';
    }

    final newUser = userSnap.docs.first;
    final newUid  = newUser.id;
    final newName = newUser.data()['name'] ?? 'مستخدم';

    final groupDoc = await _db.collection('groups').doc(groupId).get();
    final members  = List<String>.from(groupDoc.data()?['members'] ?? []);

    if (members.contains(newUid)) {
      throw 'هذا المستخدم عضو بالفعل في المجموعة';
    }

    await _db.collection('groups').doc(groupId).update({
      'members':                FieldValue.arrayUnion([newUid]),
      'membersCount':           FieldValue.increment(1),
      'membersNames.$newUid':   newName,
    });
  }

  static Future<void> joinGroup(String gid) async {
    await _db.collection('groups').doc(gid).update({
      'members':                FieldValue.arrayUnion([me.uid]),
      'membersCount':           FieldValue.increment(1),
      'membersNames.${me.uid}': me.displayName ?? 'مجهول',
    });
  }

  static Future<void> leaveGroup(String gid) async {
    await _db.collection('groups').doc(gid).update({
      'members':                FieldValue.arrayRemove([me.uid]),
      'admins':                 FieldValue.arrayRemove([me.uid]),
      'membersCount':           FieldValue.increment(-1),
      'membersNames.${me.uid}': FieldValue.delete(),
    });
  }

  static Future<void> deleteGroup(String gid) async {
    final ref = _db.collection('groups').doc(gid);
    for (final sub in ['messages', 'typing']) {
      WriteBatch b = _db.batch();
      int n = 0;
      final snap = await ref.collection(sub).get();
      for (final d in snap.docs) {
        b.delete(d.reference);
        if (++n == 400) {
          await b.commit();
          b = _db.batch();
          n = 0;
        }
      }
      if (n > 0) await b.commit();
    }
    await ref.delete();
  }

  static Future<void> updateGroup(
      String gid, String name, String desc, String emoji) async {
    await _db.collection('groups').doc(gid).update({
      'name': name,
      'description': desc,
      'iconEmoji': emoji,
    });
  }

  static Future<void> setAnnouncement(String gid, String text) async {
    await _db.collection('groups').doc(gid).update({'announcement': text.trim()});
  }

  static Future<String> refreshInviteCode(String gid) async {
    final code = _code();
    await _db.collection('groups').doc(gid).update({'inviteCode': code});
    return code;
  }

  static Future<void> removeMember(String gid, String uid) async {
    await _db.collection('groups').doc(gid).update({
      'members':           FieldValue.arrayRemove([uid]),
      'admins':            FieldValue.arrayRemove([uid]),
      'membersCount':      FieldValue.increment(-1),
      'membersNames.$uid': FieldValue.delete(),
    });
  }

  static Future<void> promoteAdmin(String gid, String uid) async =>
      _db.collection('groups').doc(gid).update(
          {'admins': FieldValue.arrayUnion([uid])});

  static Future<void> demoteAdmin(String gid, String uid) async =>
      _db.collection('groups').doc(gid).update(
          {'admins': FieldValue.arrayRemove([uid])});

  static Future<void> pinMessage(
      String gid, Map<String, dynamic>? msgSnapshot) async {
    await _db
        .collection('groups')
        .doc(gid)
        .update({'pinnedMessage': msgSnapshot});
  }

  static Future<void> sendGroupMsg({
    required String gid,
    required String text,
    String?  imageUrl,
    String?  videoUrl,
    String?  voiceUrl,
    int?     voiceDuration,
    Map<String, dynamic>? replyTo,
    bool     isAnnouncement = false,
  }) async {
    final b      = _db.batch();
    final msgRef = _db.collection('groups/$gid/messages').doc();
    final body   = imageUrl  != null ? '📷 صورة'
        : videoUrl  != null ? '🎬 فيديو'
        : voiceUrl  != null ? '🎤 رسالة صوتية'
        : isAnnouncement    ? '📢 $text'
        : text;

    b.set(msgRef, {
      'text':           body,
      'rawText':        text,
      'senderId':       me.uid,
      'senderName':     me.displayName ?? 'مجهول',
      'sentAt':         FieldValue.serverTimestamp(),
      'type':           imageUrl     != null ? 'image'
          : videoUrl   != null ? 'video'
          : voiceUrl   != null ? 'voice'
          : isAnnouncement     ? 'announcement'
          : 'text',
      'isDeleted':      false,
      'isEdited':       false,
      'reactions':      <String, dynamic>{},
      'starredBy':      <String>[],
      if (imageUrl   != null) 'imageUrl':       imageUrl,
      if (videoUrl   != null) 'videoUrl':       videoUrl,
      if (voiceUrl   != null) 'voiceUrl':       voiceUrl,
      if (voiceDuration != null) 'voiceDuration': voiceDuration,
      if (replyTo    != null) 'replyTo':        replyTo,
      if (isAnnouncement)     'isAnnouncement': true,
    });

    b.update(_db.collection('groups').doc(gid), {
      'lastMessage':   body,
      'lastMessageAt': FieldValue.serverTimestamp(),
      'messageCount':  FieldValue.increment(1),
    });

    await b.commit();
  }

  static Future<void> editMessage(
      String colPath, String msgId, String newText) async {
    await _db.doc('$colPath/$msgId').update({
      'rawText':  newText.trim(),
      'text':     newText.trim(),
      'isEdited': true,
      'editedAt': FieldValue.serverTimestamp(),
    });
  }

  static Future<void> softDelete(String colPath, String msgId) async =>
      _db.doc('$colPath/$msgId').update({
        'isDeleted': true,
        'text':      '',
        'rawText':   '',
        'imageUrl':  FieldValue.delete(),
        'videoUrl':  FieldValue.delete(),
        'voiceUrl':  FieldValue.delete(),
      });

  static Future<void> toggleReaction(
      String colPath, String msgId, String emoji) async {
    final ref  = _db.doc('$colPath/$msgId');
    final snap = await ref.get();
    final list = List<String>.from(
        ((snap.data()?['reactions'] as Map<String, dynamic>? ?? {})[emoji] ?? []));
    if (list.contains(me.uid)) {
      await ref.update({'reactions.$emoji': FieldValue.arrayRemove([me.uid])});
    } else {
      await ref.update({'reactions.$emoji': FieldValue.arrayUnion([me.uid])});
    }
  }

  static Future<void> toggleStar(String colPath, String msgId) async {
    final ref  = _db.doc('$colPath/$msgId');
    final snap = await ref.get();
    final list = List<String>.from(snap.data()?['starredBy'] ?? []);
    if (list.contains(me.uid)) {
      await ref.update({'starredBy': FieldValue.arrayRemove([me.uid])});
    } else {
      await ref.update({'starredBy': FieldValue.arrayUnion([me.uid])});
    }
  }

  static Future<void> forwardToGroup({
    required String targetGid,
    required Map<String, dynamic> originalData,
  }) async {
    await sendGroupMsg(
      gid:      targetGid,
      text:     originalData['rawText'] ?? originalData['text'] ?? '',
      imageUrl: originalData['imageUrl'] as String?,
      videoUrl: originalData['videoUrl'] as String?,
    );
  }

  static Future<void> forwardToDM({
    required String chatId,
    required String otherUid,
    required Map<String, dynamic> originalData,
  }) async {
    await sendDM(
      chatId:   chatId,
      otherUid: otherUid,
      text:     originalData['rawText'] ?? originalData['text'] ?? '',
      imageUrl: originalData['imageUrl'] as String?,
      videoUrl: originalData['videoUrl'] as String?,
    );
  }

  static Future<void> createPoll({
    required String gid,
    required String question,
    required List<String> options,
    bool multiChoice = false,
  }) async {
    final b      = _db.batch();
    final msgRef = _db.collection('groups/$gid/messages').doc();

    final pollOptions = <String, dynamic>{};
    for (int i = 0; i < options.length; i++) {
      pollOptions['$i'] = {'text': options[i], 'votes': <String>[]};
    }

    b.set(msgRef, {
      'text':         '📊 $question',
      'rawText':      question,
      'senderId':     me.uid,
      'senderName':   me.displayName ?? 'مجهول',
      'sentAt':       FieldValue.serverTimestamp(),
      'type':         'poll',
      'isDeleted':    false,
      'isEdited':     false,
      'reactions':    <String, dynamic>{},
      'starredBy':    <String>[],
      'pollQuestion': question,
      'pollOptions':  pollOptions,
      'pollClosed':   false,
      'pollMulti':    multiChoice,
    });

    b.update(_db.collection('groups').doc(gid), {
      'lastMessage':   '📊 استطلاع رأي',
      'lastMessageAt': FieldValue.serverTimestamp(),
      'messageCount':  FieldValue.increment(1),
    });

    await b.commit();
  }

  static Future<void> votePoll({
    required String gid,
    required String msgId,
    required int optionIndex,
    bool multiChoice = false,
  }) async {
    final ref  = _db.collection('groups/$gid/messages').doc(msgId);
    final snap = await ref.get();
    final opts = Map<String, dynamic>.from(snap.data()?['pollOptions'] ?? {});

    final Map<String, dynamic> updates = {};

    if (!multiChoice) {
      for (final key in opts.keys) {
        final votes = List<String>.from(
            (opts[key] as Map<String, dynamic>)['votes'] ?? []);
        if (votes.contains(me.uid)) {
          updates['pollOptions.$key.votes'] =
              FieldValue.arrayRemove([me.uid]);
        }
      }
    }

    final currentVotes = List<String>.from(
        (opts['$optionIndex'] as Map<String, dynamic>?)?['votes'] ?? []);
    if (currentVotes.contains(me.uid)) {
      updates['pollOptions.$optionIndex.votes'] =
          FieldValue.arrayRemove([me.uid]);
    } else {
      updates['pollOptions.$optionIndex.votes'] =
          FieldValue.arrayUnion([me.uid]);
    }

    await ref.update(updates);
  }

  static Future<void> closePoll(String gid, String msgId) async {
    await _db
        .collection('groups/$gid/messages')
        .doc(msgId)
        .update({'pollClosed': true});
  }

  static Future<String> getOrCreateDM(
      String otherUid, String otherName) async {
    final ids    = [me.uid, otherUid]..sort();
    final chatId = ids.join('_');
    final ref    = _db.collection('direct_chats').doc(chatId);
    if (!(await ref.get()).exists) {
      await ref.set({
        'participants':      [me.uid, otherUid],
        'participantsNames': {
          me.uid:   me.displayName ?? 'مجهول',
          otherUid: otherName,
        },
        'lastMessage':   '',
        'lastMessageAt': FieldValue.serverTimestamp(),
        'unreadCount':   {me.uid: 0, otherUid: 0},
      });
    }
    return chatId;
  }

  static Future<void> sendDM({
    required String chatId,
    required String otherUid,
    required String text,
    String?  imageUrl,
    String?  videoUrl,
    Map<String, dynamic>? replyTo,
  }) async {
    final b      = _db.batch();
    final msgRef = _db.collection('direct_chats/$chatId/messages').doc();
    final body   = imageUrl != null
        ? '📷 صورة'
        : videoUrl != null
            ? '🎬 فيديو'
            : text;

    b.set(msgRef, {
      'text':       body,
      'rawText':    text,
      'senderId':   me.uid,
      'sentAt':     FieldValue.serverTimestamp(),
      'type':       imageUrl != null ? 'image' : videoUrl != null ? 'video' : 'text',
      if (imageUrl != null) 'imageUrl': imageUrl,
      if (videoUrl != null) 'videoUrl': videoUrl,
      if (replyTo  != null) 'replyTo':  replyTo,
    });

    b.set(
      _db.collection('direct_chats').doc(chatId),
      {
        'participants':          [me.uid, otherUid],
        'lastMessage':           body,
        'lastMessageAt':         FieldValue.serverTimestamp(),
        'unreadCount': {
          otherUid: FieldValue.increment(1),
        },
      },
      SetOptions(merge: true),
    );

    await b.commit();
  }

  static Future<void> markRead(String chatId) async =>
      _db.collection('direct_chats').doc(chatId)
          .update({'unreadCount.${me.uid}': 0});

  static Future<void> setTyping(String gid, bool isTyping) async {
    final ref = _db.collection('groups/$gid/typing').doc(me.uid);
    if (isTyping) {
      await ref.set({
        'name': me.displayName ?? 'مجهول',
        'at':   FieldValue.serverTimestamp(),
      });
    } else {
      await ref.delete();
    }
  }

  static Future<String> uploadFile(String path, String folder) async {
    final file = File(path);
    final ref  = _st.ref().child(
        '$folder/${DateTime.now().millisecondsSinceEpoch}');
    await ref.putFile(file);
    return await ref.getDownloadURL();
  }

  // ═══════════════════════════════════════════
  //  SEARCH — بحث في الرسائل (نصي)
  // ═══════════════════════════════════════════

  /// بحث نصي بسيط: يجلب آخر 300 رسالة ويفلترها محلياً
  /// (Firestore لا يدعم full-text search مدمجاً)
  static Future<List<QueryDocumentSnapshot>> searchMessages(
      String colPath, String query) async {
    if (query.trim().isEmpty) return [];

    final snap = await _db
        .collection(colPath)
        .orderBy('sentAt', descending: true)
        .limit(300)
        .get();

    final q = query.trim().toLowerCase();
    return snap.docs.where((doc) {
      final data = doc.data() as Map<String, dynamic>;
      final text = (data['rawText'] ?? data['text'] ?? '').toString().toLowerCase();
      return text.contains(q);
    }).toList();
  }

  // ═══════════════════════════════════════════
  //  PHONE SEARCH — البحث بالهاتف ✅ جديد
  // ═══════════════════════════════════════════

  /// نموذج بيانات المستخدم الذي يُعاد من البحث
  static Future<UserSearchResult?> searchUserByPhone(String phone) async {
    if (!PhoneUtils.isValidPhone(phone)) return null;
    final cleaned = PhoneUtils.normalizePhone(phone);

    final snap = await _db
        .collection('users')
        .where('phoneNumber', isEqualTo: cleaned)
        .limit(1)
        .get();

    if (snap.docs.isEmpty) return null;

    final doc  = snap.docs.first;
    final data = doc.data();
    return UserSearchResult(
      uid:      doc.id,
      name:     data['name']     ?? 'مستخدم',
      email:    data['email']    ?? '',
      photoUrl: data['photoUrl'] ?? '',
      phone:    data['phoneNumber'] ?? cleaned,
    );
  }

  /// إرسال طلب إضافة/دعوة لمستخدم عبر رقم هاتفه
  /// يُخزَّن الطلب في مجموعة friend_requests
  static Future<void> sendFriendRequest(String targetUid) async {
    // منع الإرسال لنفس المستخدم
    if (targetUid == me.uid) throw 'لا يمكنك إضافة نفسك';

    // التحقق إذا كان الطلب مرسَلاً مسبقاً
    final existing = await _db
        .collection('friend_requests')
        .where('from', isEqualTo: me.uid)
        .where('to',   isEqualTo: targetUid)
        .where('status', isEqualTo: 'pending')
        .limit(1)
        .get();

    if (existing.docs.isNotEmpty) {
      throw 'تم إرسال الطلب مسبقاً، انتظر موافقة المستخدم';
    }

    // التحقق إذا كانت محادثة موجودة بالفعل
    final ids    = [me.uid, targetUid]..sort();
    final chatId = ids.join('_');
    final chatDoc = await _db.collection('direct_chats').doc(chatId).get();
    if (chatDoc.exists) {
      throw 'أنتما على تواصل بالفعل! ابدأ المحادثة من تبويب "الخاص"';
    }

    await _db.collection('friend_requests').add({
      'from':       me.uid,
      'fromName':   me.displayName ?? 'مجهول',
      'to':         targetUid,
      'status':     'pending',
      'sentAt':     FieldValue.serverTimestamp(),
    });
  }

  /// قبول طلب إضافة — يفتح محادثة مباشرة بين الطرفين
  static Future<String> acceptFriendRequest(
      String requestId, String fromUid, String fromName) async {
    final chatId = await getOrCreateDM(fromUid, fromName);
    await _db.collection('friend_requests').doc(requestId).update({
      'status': 'accepted',
    });
    return chatId;
  }

  /// رفض طلب إضافة
  static Future<void> declineFriendRequest(String requestId) async {
    await _db.collection('friend_requests').doc(requestId).update({
      'status': 'declined',
    });
  }

  // ═══════════════════════════════════════════
  //  MESSAGE HELPERS — مساعدات الرسائل
  // ═══════════════════════════════════════════

  /// هل قرأ الطرف الآخر الرسالة؟ (للمحادثات الخاصة)
  /// يعتمد على حقل readBy أو unreadCount في بيانات الرسالة
  static bool isReadByOther(Map<String, dynamic> msgData, String otherUid) {
    // الطريقة 1: حقل readBy (قائمة بـ UIDs من قرأوا الرسالة)
    final readBy = List<String>.from(msgData['readBy'] ?? []);
    if (readBy.contains(otherUid)) return true;

    // الطريقة 2: حقل seenBy
    final seenBy = List<String>.from(msgData['seenBy'] ?? []);
    if (seenBy.contains(otherUid)) return true;

    return false;
  }

  /// هل يمكن تعديل الرسالة؟ (نص فقط + خلال 15 دقيقة)
  static bool canEdit(Map<String, dynamic> msgData) {
    // شرط 1: نوع الرسالة نص فقط
    final type = msgData['type'] as String? ?? 'text';
    if (type != 'text') return false;

    // شرط 2: لم تُحذف
    if (msgData['isDeleted'] == true) return false;

    // شرط 3: خلال 15 دقيقة من الإرسال
    final sentAt = (msgData['sentAt'] as Timestamp?)?.toDate();
    if (sentAt == null) return false;
    final diff = DateTime.now().difference(sentAt);
    return diff.inMinutes < 15;
  }

  // ── مساعد خاص ───────────────────────────────────────
  static String _code() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    return List.generate(
        6, (i) => chars[Random().nextInt(chars.length)]).join();
  }
}

/// نموذج عام لاستخدامه في الواجهة (public)
class UserSearchResult {
  final String uid;
  final String name;
  final String email;
  final String photoUrl;
  final String phone;

  const UserSearchResult({
    required this.uid,
    required this.name,
    required this.email,
    required this.photoUrl,
    required this.phone,
  });
}