import 'package:url_launcher/url_launcher.dart';
// lib/features/community/presentation/widgets/message_bubble.dart
//
// ✅ تعديل الرسالة (نص، خلال 15 دقيقة)
// ✅ نجمة الرسالة
// ✅ إعادة التوجيه (Forward)
// ✅ وصولات القراءة (للمحادثات الخاصة)
// ✅ الاستطلاعات مدمجة
// ✅ رسائل الإعلان بتصميم خاص
// ✅ عرض "تم التعديل"
// ✅ قائمة سياق غنية

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sakina_app/features/community/community_constants.dart';
import 'package:sakina_app/features/community/services/community_service.dart';
import 'package:sakina_app/features/community/presentation/widgets/poll_widget.dart';
import 'package:sakina_app/features/community/presentation/widgets/shared_widgets.dart';

class MsgBubble extends StatelessWidget {
  final String    id;
  final String    colPath;     // 'groups/gid/messages' أو 'direct_chats/cid/messages'
  final Map<String, dynamic> data;
  final bool      isMe;
  final bool      isAdmin;
  final bool      isDM;
  final String?   otherUid;   // مطلوب في المحادثات الخاصة لعرض علامة القراءة
  final void Function(Map<String, dynamic>) onReply;
  final void Function(Map<String, dynamic>)? onForward;

  const MsgBubble({
    super.key,
    required this.id,
    required this.colPath,
    required this.data,
    required this.isMe,
    required this.isAdmin,
    required this.onReply,
    this.isDM      = false,
    this.otherUid,
    this.onForward,
  });

  // ─── Getters ──────────────────────────────────────────────────────────
  bool   get _deleted   => data['isDeleted'] == true;
  bool   get _edited    => data['isEdited']  == true;
  bool   get _starred   => (List<String>.from(data['starredBy'] ?? [])).contains(CS.me.uid);
  String get _type      => (data['type'] ?? 'text') as String;
  bool   get _isAnnouncement => _type == 'announcement' || data['isAnnouncement'] == true;

  bool get _seenByOther {
    if (!isDM || otherUid == null) return false;
    return CS.isReadByOther(data, otherUid!);
  }

  @override
  Widget build(BuildContext context) {
    // ── رسالة إعلان مميزة ──
    if (_isAnnouncement && !_deleted) {
      return _AnnouncementBubble(text: data['rawText'] ?? data['text'] ?? '');
    }

    final text      = (data['text']      as String?) ?? '';
    final name      = (data['senderName'] as String?) ?? '';
    final imageUrl  = data['imageUrl']  as String?;
    final videoUrl  = data['videoUrl']  as String?;
    final replyTo   = data['replyTo']   as Map<String, dynamic>?;
    final reactions = (data['reactions'] as Map<String, dynamic>?) ?? {};
    final ts        = (data['sentAt']   as Timestamp?)?.toDate();
    final timeStr   = ts != null
        ? '${ts.hour.toString().padLeft(2, '0')}:${ts.minute.toString().padLeft(2, '0')}'
        : '';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Align(
        alignment: isMe ? Alignment.centerLeft : Alignment.centerRight,
        child: GestureDetector(
          onLongPress: _deleted ? null : () => _menu(context, reactions),
          child: ConstrainedBox(
            constraints: BoxConstraints(
                maxWidth: MediaQuery.of(context).size.width * .78),
            child: Column(
              crossAxisAlignment:
                  isMe ? CrossAxisAlignment.start : CrossAxisAlignment.end,
              children: [
                if (replyTo != null) _replyQuote(replyTo),
                _bubble(context, text, name, imageUrl, videoUrl, timeStr),
                if (reactions.isNotEmpty) _reactions(context, reactions),
                // ── علامات القراءة في المحادثات الخاصة ──
                if (isDM && isMe && !_deleted)
                  Padding(
                    padding: const EdgeInsets.only(top: 2, left: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _seenByOther
                              ? Icons.done_all_rounded
                              : Icons.done_rounded,
                          size: 14,
                          color: _seenByOther ? CC.emerald : CC.textMuted,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _bubble(BuildContext ctx, String text, String name,
      String? imageUrl, String? videoUrl, String timeStr) {
    return Container(
      padding: EdgeInsets.only(
        left:   12,
        right:  12,
        top:    8,
        bottom: (imageUrl != null || videoUrl != null || _type == 'poll') ? 4 : 8,
      ),
      decoration: BoxDecoration(
        color: _deleted
            ? Colors.grey.shade100
            : (isMe ? CC.emerald : CC.white),
        borderRadius: BorderRadius.only(
          topLeft:     const Radius.circular(18),
          topRight:    const Radius.circular(18),
          bottomLeft:  Radius.circular(isMe ? 2 : 18),
          bottomRight: Radius.circular(isMe ? 18 : 2),
        ),
        border: (!isMe && !_deleted) ? Border.all(color: CC.divider) : null,
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 4,
              offset: const Offset(0, 2))
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          // اسم المُرسِل
          if (!isMe && !_deleted && name.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Text(name,
                  style: TextStyle(
                    fontFamily: 'Cairo', fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: CC.nameColor(name),
                  )),
            ),

          // المحتوى
          if (_deleted)
            const Text('🚫 تم حذف هذه الرسالة',
                style: TextStyle(
                    fontFamily: 'Cairo', fontSize: 13,
                    color: Colors.grey, fontStyle: FontStyle.italic))
          else if (_type == 'poll')
            PollWidget(
              msgId:   id,
              gid:     colPath.split('/')[1],
              data:    data,
              isAdmin: isAdmin,
            )
          else if (imageUrl != null)
            _networkImage(imageUrl)
          else if (videoUrl != null)
            _videoThumb(ctx, videoUrl)
          else
            Text(
              text,
              textDirection: TextDirection.rtl,
              style: TextStyle(
                fontFamily: 'Cairo', fontSize: 15, height: 1.45,
                color: isMe ? Colors.white : CC.textPrimary,
              ),
            ),

          const SizedBox(height: 3),

          // تذييل (وقت + نجمة + "تم التعديل")
          if (!(_type == 'poll'))
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_starred)
                  Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: Icon(Icons.star_rounded,
                        size: 12,
                        color: isMe
                            ? Colors.white.withOpacity(.7)
                            : CC.gold),
                  ),
                if (_edited && !_deleted)
                  Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: Text(
                      'معدّل',
                      style: TextStyle(
                          fontFamily: 'Cairo', fontSize: 9,
                          fontStyle: FontStyle.italic,
                          color: isMe
                              ? Colors.white.withOpacity(.6)
                              : CC.textMuted),
                    ),
                  ),
                Text(
                  timeStr,
                  style: TextStyle(
                      fontFamily: 'Cairo', fontSize: 10,
                      color: isMe
                          ? Colors.white.withOpacity(.65)
                          : CC.textMuted),
                ),
              ],
            ),
        ],
      ),
    );
  }

  // ── الصورة ────────────────────────────────────────────────────────────
  Widget _networkImage(String url) {
    return GestureDetector(
      onTap: () {
        // عرض الصورة كاملة عند الضغط
        // يمكن استبدالها بـ photo_view package
      },
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Image.network(
          url, width: 220, fit: BoxFit.cover,
          loadingBuilder: (_, child, p) => p == null
              ? child
              : Container(
                  width: 220, height: 160, color: CC.divider,
                  child: const Center(
                      child: CircularProgressIndicator(
                          color: CC.emerald, strokeWidth: 2))),
          errorBuilder: (_, __, ___) => Container(
              width: 220, height: 100, color: CC.divider,
              child: const Center(
                  child: Icon(Icons.broken_image_outlined,
                      color: CC.textMuted, size: 36))),
        ),
      ),
    );
  }

  // ── الفيديو (معاينة) ──────────────────────────────────────────────────
  Widget _videoThumb(BuildContext ctx, String url) {
    return GestureDetector(
      onTap: () async { final u = Uri.tryParse(url); if (u != null) await launchUrl(u, mode: LaunchMode.externalApplication); },
      child: Stack(alignment: Alignment.center, children: [
        Container(
            width: 220, height: 140,
            decoration: BoxDecoration(
                color: Colors.black,
                borderRadius: BorderRadius.circular(10))),
        const Icon(Icons.play_circle_fill_rounded,
            color: Colors.white, size: 52),
        Positioned(
          bottom: 6, right: 6,
          child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                  color: Colors.black45,
                  borderRadius: BorderRadius.circular(6)),
              child: const Text('فيديو',
                  style: TextStyle(
                      fontFamily: 'Cairo',
                      color: Colors.white, fontSize: 10))),
        ),
      ]),
    );
  }

  // ── اقتباس الرد ──────────────────────────────────────────────────────
  Widget _replyQuote(Map<String, dynamic> r) {
    return Container(
      margin: const EdgeInsets.only(bottom: 3),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: CC.emeraldLight,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
        border: const Border(left: BorderSide(color: CC.emerald, width: 3)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Text(r['senderName'] ?? '',
            style: const TextStyle(
                fontFamily: 'Cairo', fontSize: 11,
                fontWeight: FontWeight.bold, color: CC.emeraldDark)),
        Text(r['text'] ?? '',
            maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(
                fontFamily: 'Cairo', fontSize: 12, color: CC.textMuted)),
      ]),
    );
  }

  // ── تفاعلات ──────────────────────────────────────────────────────────
  Widget _reactions(BuildContext ctx, Map<String, dynamic> rx) {
    final Map<String, int> counts = {};
    final Set<String>      mine   = {};
    rx.forEach((emoji, uids) {
      final list = (uids as List).cast<String>();
      counts[emoji] = list.length;
      if (list.contains(CS.me.uid)) mine.add(emoji);
    });
    counts.removeWhere((_, v) => v == 0);
    if (counts.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Wrap(
        spacing: 4, runSpacing: 4,
        children: counts.entries.map((e) {
          final isMine = mine.contains(e.key);
          return GestureDetector(
            onTap: () => CS.toggleReaction(colPath, id, e.key),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding:
                  const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: isMine ? CC.emeraldLight : Colors.grey.shade100,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                    color: isMine
                        ? CC.emerald.withOpacity(.5)
                        : CC.divider),
              ),
              child: Text('${e.key} ${e.value}',
                  style: const TextStyle(fontSize: 13)),
            ),
          );
        }).toList(),
      ),
    );
  }

  // ═══════════════════════════════════════════
  //  CONTEXT MENU
  // ═══════════════════════════════════════════
  void _menu(BuildContext ctx, Map<String, dynamic> reactions) {
    const emojis = ['❤️', '👍', '😂', '😢', '🤲', '💯', '🔥', '👏'];

    showModalBottomSheet(
      context: ctx,
      backgroundColor: CC.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(height: 12),
          CC.dragHandle(),
          const SizedBox(height: 12),

          // ── تفاعلات سريعة ──────────────────────
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: emojis.map((e) {
                final already =
                    (reactions[e] as List? ?? []).contains(CS.me.uid);
                return GestureDetector(
                  onTap: () {
                    Navigator.pop(ctx);
                    CS.toggleReaction(colPath, id, e);
                  },
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 5),
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color:   already ? CC.emeraldLight : CC.bg,
                      borderRadius: BorderRadius.circular(12),
                      border:  Border.all(
                          color: already ? CC.emerald : CC.divider),
                    ),
                    child: Text(e,
                        style: const TextStyle(fontSize: 26)),
                  ),
                );
              }).toList(),
            ),
          ),

          const Divider(height: 20),

          // ── ردّ ──────────────────────────────────
          _tile(ctx, Icons.reply_rounded, CC.emerald, 'ردّ على الرسالة', () {
            onReply({
              'text':       data['rawText'] ?? data['text'],
              'senderName': data['senderName'],
            });
          }),

          // ── نسخ ─────────────────────────────────
          if (_type == 'text' || _type == 'announcement')
            _tile(ctx, Icons.copy_rounded, CC.textMuted, 'نسخ النص', () {
              Clipboard.setData(
                  ClipboardData(text: data['rawText'] ?? data['text'] ?? ''));
              snackOk(ctx, 'تم النسخ ✓');
            }),

          // ── تعديل ────────────────────────────────
          if (isMe && CS.canEdit(data))
            _tile(ctx, Icons.edit_outlined, CC.emeraldDark, 'تعديل الرسالة',
                () => _editDialog(ctx)),

          // ── نجمة ─────────────────────────────────
          _tile(
            ctx,
            _starred ? Icons.star_rounded : Icons.star_outline_rounded,
            CC.gold,
            _starred ? 'إلغاء النجمة' : 'نجّم الرسالة',
            () => CS.toggleStar(colPath, id),
          ),

          // ── إعادة توجيه ──────────────────────────
          if (onForward != null)
            _tile(ctx, Icons.forward_rounded, CC.emeraldDark,
                'إعادة توجيه', () => onForward!(data)),

          // ── تثبيت (مشرف مجموعة فقط) ─────────────
          if (isAdmin && !isDM)
            _tile(ctx, Icons.push_pin_outlined, CC.textMuted, 'تثبيت الرسالة',
                () {
              final gid = colPath.split('/')[1];
              CS.pinMessage(gid, {
                'id':         id,
                'text':       data['rawText'] ?? data['text'],
                'senderName': data['senderName'],
              });
              snackOk(ctx, 'تم تثبيت الرسالة 📌');
            }),

          // ── حذف ──────────────────────────────────
          if (isMe || isAdmin)
            _tile(ctx, Icons.delete_outline, CC.red, 'حذف الرسالة', () async {
              try {
                await CS.softDelete(colPath, id);
              } catch (_) {
                if (ctx.mounted) snackErr(ctx, 'تعذّر الحذف');
              }
            }),

          const SizedBox(height: 8),
        ]),
      ),
    );
  }

  // ── نافذة التعديل ────────────────────────────────────────────────────
  void _editDialog(BuildContext ctx) {
    final ctrl = TextEditingController(
        text: data['rawText'] ?? data['text'] ?? '');

    showDialog(
      context: ctx,
      builder: (c) => AlertDialog(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16)),
        title: const Text('تعديل الرسالة',
            textDirection: TextDirection.rtl,
            style: TextStyle(
                fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
        content: TextField(
          controller: ctrl,
          textDirection: TextDirection.rtl,
          maxLines: 5, minLines: 1,
          autofocus: true,
          decoration: InputDecoration(
            hintText: 'نص الرسالة...',
            hintStyle: const TextStyle(
                fontFamily: 'Cairo', color: CC.textMuted),
            filled: true, fillColor: CC.bg,
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12)),
            focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide:
                    const BorderSide(color: CC.emerald, width: 1.5)),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('إلغاء',
                style: TextStyle(
                    fontFamily: 'Cairo', color: CC.textMuted)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: CC.emerald,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8))),
            onPressed: () async {
              final newText = ctrl.text.trim();
              if (newText.isEmpty) return;
              Navigator.pop(c);
              try {
                await CS.editMessage(colPath, id, newText);
              } catch (_) {
                if (ctx.mounted) snackErr(ctx, 'تعذّر التعديل');
              }
            },
            child: const Text('حفظ',
                style: TextStyle(
                    fontFamily: 'Cairo', color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Widget _tile(BuildContext ctx, IconData icon, Color color, String label,
      VoidCallback fn) {
    return ListTile(
      leading: Container(
        width: 36, height: 36,
        decoration: BoxDecoration(
            color: color.withOpacity(.1),
            borderRadius: BorderRadius.circular(10)),
        child: Icon(icon, color: color, size: 20),
      ),
      title: Text(label,
          style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: color)),
      onTap: () {
        Navigator.pop(ctx);
        fn();
      },
    );
  }
}

// ═══════════════════════════════════════════
//  رسالة إعلان
// ═══════════════════════════════════════════
class _AnnouncementBubble extends StatelessWidget {
  final String text;
  const _AnnouncementBubble({required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 16),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: CC.goldLight,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: CC.gold.withOpacity(.4)),
        ),
        child: Row(
          textDirection: TextDirection.rtl,
          children: [
            const Text('📢', style: TextStyle(fontSize: 18)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                textDirection: TextDirection.rtl,
                style: const TextStyle(
                  fontFamily: 'Cairo', fontSize: 13,
                  fontWeight: FontWeight.w600, color: CC.gold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}