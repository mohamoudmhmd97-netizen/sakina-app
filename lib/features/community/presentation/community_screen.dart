// lib/features/community/presentation/community_screen.dart
//
// ✅ كل المنطق الأصلي محفوظ 100%
// ✅ إضافة: زر البحث بالهاتف في شريط الأدوات (بجانب زر كود الدعوة)
// ✅ الزران معاً: [🔑 كود الدعوة] + [📱 البحث بالهاتف]

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:timeago/timeago.dart' as timeago;

import 'package:sakina_app/features/community/community_constants.dart';
import 'package:sakina_app/features/community/presentation/direct_chat_screen.dart';
import 'package:sakina_app/features/community/presentation/free_find_friends_screen.dart';        // ✅ مضاف
import 'package:sakina_app/features/community/presentation/group_chat_screen.dart';
import 'package:sakina_app/features/community/presentation/members_screen.dart';
import 'package:sakina_app/features/account/presentation/login_screen.dart';
import 'package:sakina_app/features/community/services/community_service.dart';
import 'package:sakina_app/features/community/presentation/widgets/shared_widgets.dart';

User? _tryGetCommunityUser() {
  try {
    return FirebaseAuth.instance.currentUser;
  } catch (_) {
    return null;
  }
}

class CommunityScreen extends StatefulWidget {
  const CommunityScreen({super.key});
  @override
  State<CommunityScreen> createState() => _CSState();
}

class _CSState extends State<CommunityScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabs;
  final _user = _tryGetCommunityUser();

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    timeago.setLocaleMessages('ar', timeago.ArMessages());
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CC.bg,
      appBar: AppBar(
        backgroundColor: CC.white,
        elevation: 0,
        centerTitle: false,
        title: const Text(
          'المجتمع',
          style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: CC.emeraldDark),
        ),
        actions: [
          // ✅ زر البحث عن أصدقاء بالهاتف (جديد)
          IconButton(
            icon: const Icon(Icons.person_search_outlined, color: CC.emerald),
            tooltip: 'البحث بالهاتف',
            onPressed: _user != null
                ? () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const FreeFindFriendsScreen()),
                    )
                : null,
          ),
          // ✅ زر الانضمام بكود (محفوظ كما هو)
          IconButton(
            icon: const Icon(Icons.vpn_key_outlined, color: CC.emerald),
            tooltip: 'الانضمام بكود',
            onPressed: _user != null ? () => _joinDialog() : null,
          ),
          // زر إنشاء مجموعة (محفوظ كما هو)
          IconButton(
            icon: const Icon(Icons.group_add_outlined, color: CC.emerald),
            tooltip: 'إنشاء مجموعة',
            onPressed: _user != null ? () => _createSheet() : null,
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          indicatorColor: CC.emerald,
          labelColor: CC.emeraldDark,
          unselectedLabelColor: CC.textMuted,
          indicatorWeight: 2.5,
          labelStyle: const TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w700,
              fontSize: 13),
          tabs: const [Tab(text: 'المجموعات'), Tab(text: 'الخاص')],
        ),
      ),
      body: _user == null
          ? _notLoggedIn()
          : TabBarView(
              controller: _tabs,
              children: [
                _GroupsTab(user: _user!),
                _DMTab(user: _user!),
              ],
            ),
    );
  }

  Widget _notLoggedIn() => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.groups_outlined, size: 56, color: CC.emerald),
            const SizedBox(height: 12),
            const Text(
              'المجتمع يحتاج حسابًا',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontFamily: 'Cairo', fontSize: 18, color: CC.emeraldDark,
                  fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            const Text(
              'يمكنك استخدام القرآن والأذكار وبقية الميزات المحلية دون تسجيل دخول. سجّل الدخول فقط للمحادثات والمجموعات.',
              textAlign: TextAlign.center,
              style: TextStyle(fontFamily: 'Cairo', color: CC.textMuted),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const LoginScreen()),
              ),
              icon: const Icon(Icons.login),
              label: const Text('تسجيل الدخول للمجتمع',
                  style: TextStyle(fontFamily: 'Cairo')),
              style: FilledButton.styleFrom(backgroundColor: CC.emerald),
            ),
          ]),
        ),
      );

  // ═══════════════════════════════════════════
  //  الانضمام بكود دعوة — محفوظ كما هو
  // ═══════════════════════════════════════════
  void _joinDialog() {
    final ctrl   = TextEditingController();
    bool loading = false;

    showDialog(
      context: context,
      barrierDismissible: !loading,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text(
            'الانضمام بكود دعوة',
            textDirection: TextDirection.rtl,
            style: TextStyle(
                fontFamily: 'Cairo', fontWeight: FontWeight.bold),
          ),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text(
              'أدخل الكود المكوّن من 8 أحرف',
              textDirection: TextDirection.rtl,
              style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 13,
                  color: CC.textMuted),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: ctrl,
              textCapitalization: TextCapitalization.characters,
              textAlign: TextAlign.center,
              maxLength: 8,
              style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 6),
              onChanged: (v) => ctrl.value = ctrl.value.copyWith(
                  text: v.toUpperCase(),
                  selection:
                      TextSelection.collapsed(offset: v.length)),
              decoration: InputDecoration(
                counterText: '',
                hintText: 'AB3XY7KL',
                hintStyle: const TextStyle(
                    color: CC.textMuted,
                    letterSpacing: 4,
                    fontWeight: FontWeight.normal,
                    fontSize: 20),
                filled: true,
                fillColor: CC.bg,
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12)),
                focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(
                        color: CC.emerald, width: 1.5)),
              ),
            ),
          ]),
          actions: [
            TextButton(
              onPressed:
                  loading ? null : () => Navigator.pop(ctx),
              child: const Text('إلغاء',
                  style: TextStyle(
                      fontFamily: 'Cairo', color: CC.textMuted)),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: CC.emerald,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10))),
              onPressed: loading
                  ? null
                  : () async {
                      final code = ctrl.text.trim();
                      if (code.length < 6) {
                        snackErr(ctx, 'الكود قصير جداً');
                        return;
                      }
                      set(() => loading = true);
                      try {
                        final gid = await CS.joinByCode(code);
                        if (!ctx.mounted) return;
                        Navigator.pop(ctx);
                        if (gid == null) {
                          snackErr(context,
                              '❌ الكود غير صحيح أو منتهي الصلاحية');
                        } else {
                          snackOk(context,
                              '✅ تم الانضمام للمجموعة بنجاح');
                        }
                      } catch (e) {
                        set(() => loading = false);
                        if (ctx.mounted) snackErr(ctx, 'خطأ: $e');
                      }
                    },
              child: loading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          color: Colors.white, strokeWidth: 2))
                  : const Text('انضم',
                      style: TextStyle(
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════
  //  إنشاء مجموعة — محفوظ كما هو
  // ═══════════════════════════════════════════
  void _createSheet() {
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    String cat   = 'قرآن';
    String emoji = '📖';
    bool   busy  = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: CC.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Padding(
          padding: EdgeInsets.fromLTRB(
              20, 16, 20, MediaQuery.of(ctx).viewInsets.bottom + 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              CC.dragHandle(),
              const SizedBox(height: 16),
              const Center(
                child: Text(
                  'مجموعة جديدة',
                  style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: CC.textPrimary),
                ),
              ),
              const SizedBox(height: 20),

              // أيقونة
              Center(
                child: GestureDetector(
                  onTap: () =>
                      _emojiPicker(ctx, (e) => set(() => emoji = e)),
                  child: Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                        color: CC.emeraldLight,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                            color: CC.emerald.withOpacity(.3))),
                    child: Center(
                        child: Text(emoji,
                            style:
                                const TextStyle(fontSize: 36))),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              const Center(
                child: Text(
                  'اضغط لتغيير الأيقونة',
                  style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 11,
                      color: CC.textMuted),
                ),
              ),
              const SizedBox(height: 18),

              // الاسم
              TextField(
                  controller: nameCtrl,
                  textDirection: TextDirection.rtl,
                  decoration:
                      CC.field('اسم المجموعة *', Icons.group_outlined)),
              const SizedBox(height: 12),

              // الوصف
              TextField(
                  controller: descCtrl,
                  textDirection: TextDirection.rtl,
                  maxLines: 2,
                  decoration: CC.field(
                      'وصف مختصر (اختياري)', Icons.info_outline)),
              const SizedBox(height: 12),

              // الفئة
              Directionality(
                textDirection: TextDirection.rtl,
                child: DropdownButtonFormField<String>(
                  value: cat,
                  decoration:
                      CC.field('الفئة', Icons.category_outlined),
                  items: CC.categories
                      .map((c) => DropdownMenuItem(
                          value: c,
                          child: Text(c,
                              style: const TextStyle(
                                  fontFamily: 'Cairo'))))
                      .toList(),
                  onChanged: (v) => set(() {
                    cat   = v!;
                    emoji = CC.categoryEmoji(v);
                  }),
                ),
              ),
              const SizedBox(height: 20),

              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                      backgroundColor: CC.emerald,
                      padding:
                          const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12))),
                  onPressed: busy
                      ? null
                      : () async {
                          if (nameCtrl.text.trim().isEmpty) {
                            snackErr(ctx, 'أدخل اسم المجموعة');
                            return;
                          }
                          set(() => busy = true);
                          try {
                            await CS.createGroup(
                                name: nameCtrl.text.trim(),
                                desc: descCtrl.text.trim(),
                                cat:  cat,
                                emoji: emoji);
                            if (ctx.mounted) Navigator.pop(ctx);
                          } catch (e) {
                            set(() => busy = false);
                            if (ctx.mounted)
                              snackErr(ctx, 'خطأ: $e');
                          }
                        },
                  child: busy
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                              color: Colors.white, strokeWidth: 2))
                      : const Text(
                          'إنشاء المجموعة',
                          style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 15,
                              fontWeight: FontWeight.bold),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _emojiPicker(BuildContext ctx, void Function(String) onPick) {
    showDialog(
      context: ctx,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14)),
        title: const Text('اختر أيقونة',
            textDirection: TextDirection.rtl,
            style: TextStyle(fontFamily: 'Cairo')),
        content: Wrap(
          spacing: 12,
          runSpacing: 12,
          children: CC.quickEmojis
              .map((e) => GestureDetector(
                    onTap: () {
                      onPick(e);
                      Navigator.pop(ctx);
                    },
                    child: Text(e,
                        style: const TextStyle(fontSize: 32)),
                  ))
              .toList(),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════
//  تاب المجموعات — محفوظ كما هو
// ═══════════════════════════════════════════
class _GroupsTab extends StatelessWidget {
  final User user;
  const _GroupsTab({required this.user});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('groups')
          .where('members', arrayContains: user.uid)
          .snapshots(),
      builder: (ctx, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: 5,
              itemBuilder: (_, __) => const SkeletonCard());
        }
        if (snap.hasError) {
          return Center(
              child: Text('خطأ: ${snap.error}',
                  style: const TextStyle(
                      fontFamily: 'Cairo', color: CC.textMuted)));
        }
        if (!snap.hasData || snap.data!.docs.isEmpty) return _empty();
        final docs = [...snap.data!.docs];
        docs.sort((a, b) {
          final aTime = (a.data() as Map<String, dynamic>)['lastMessageAt'];
          final bTime = (b.data() as Map<String, dynamic>)['lastMessageAt'];
          if (aTime is! Timestamp) return 1;
          if (bTime is! Timestamp) return -1;
          return bTime.compareTo(aTime);
        });

        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: docs.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (ctx, i) {
            final doc     = docs[i];
            final d       = doc.data() as Map<String, dynamic>;
            final members = List<String>.from(d['members'] ?? []);
            final admins  = List<String>.from(d['admins']  ?? []);
            return _GroupCard(
              gid:      doc.id,
              data:     d,
              isMember: members.contains(user.uid),
              isAdmin:  admins.contains(user.uid),
              user:     user,
            );
          },
        );
      },
    );
  }

  Widget _empty() =>
      const Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('🕌', style: TextStyle(fontSize: 64)),
        SizedBox(height: 12),
        Text('لا توجد مجموعات بعد',
            style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: CC.textPrimary)),
        SizedBox(height: 6),
        Text('أنشئ أول مجموعة 👆',
            style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 13,
                color: CC.textMuted)),
      ]));
}

// ─── بطاقة مجموعة — محفوظة كما هي ───────────────────
class _GroupCard extends StatelessWidget {
  final String gid;
  final Map<String, dynamic> data;
  final bool isMember, isAdmin;
  final User user;

  const _GroupCard({
    required this.gid,
    required this.data,
    required this.isMember,
    required this.isAdmin,
    required this.user,
  });

  @override
  Widget build(BuildContext context) {
    final lastAt = (data['lastMessageAt'] as Timestamp?)?.toDate();

    return Material(
      color: CC.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) => GroupChatScreen(
                    groupId:     gid,
                    groupName:   data['name'] ?? '',
                    currentUser: user))),
        onLongPress:
            isMember || isAdmin ? () => _menu(context) : null,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: CC.divider)),
          child: Row(children: [
            // أيقونة
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                  color: CC.emeraldLight,
                  borderRadius: BorderRadius.circular(14)),
              child: Center(
                  child: Text(data['iconEmoji'] ?? '💬',
                      style: const TextStyle(fontSize: 26))),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                          lastAt != null
                              ? timeago.format(lastAt, locale: 'ar')
                              : '',
                          style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 10,
                              color: CC.textMuted)),
                      Flexible(
                        child: Text(
                          data['name'] ?? '',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: CC.textPrimary),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    data['lastMessage'] ?? '',
                    textAlign: TextAlign.end,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        color: CC.textMuted),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _badge(context),
                      Row(children: [
                        const Icon(Icons.people_outline,
                            size: 12, color: CC.textMuted),
                        const SizedBox(width: 3),
                        Text('${data['membersCount'] ?? 0}',
                            style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 11,
                                color: CC.textMuted)),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                              color: CC.goldLight,
                              borderRadius:
                                  BorderRadius.circular(8)),
                          child: Text(
                            data['category'] ?? '',
                            style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 10,
                                color: CC.gold,
                                fontWeight: FontWeight.w600),
                          ),
                        ),
                      ]),
                    ],
                  ),
                ],
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _badge(BuildContext ctx) {
    if (isAdmin) return _pill('مشرف ⭐', CC.goldLight, CC.gold);
    if (isMember) return _pill('عضو', CC.emeraldLight, CC.emeraldDark);
    return GestureDetector(
        onTap: () => _join(ctx),
        child: _pill('+ انضم', CC.emerald, Colors.white));
  }

  Widget _pill(String t, Color bg, Color fg) => Container(
        padding:
            const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(
            color: bg, borderRadius: BorderRadius.circular(20)),
        child: Text(t,
            style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 11,
                color: fg,
                fontWeight: FontWeight.w600)),
      );

  Future<void> _join(BuildContext ctx) async {
    try {
      await CS.joinGroup(gid);
      if (ctx.mounted) snackOk(ctx, 'تم الانضمام ✓');
    } catch (_) {
      if (ctx.mounted) snackErr(ctx, 'تعذّر الانضمام');
    }
  }

  void _menu(BuildContext ctx) {
    showModalBottomSheet(
      context: ctx,
      backgroundColor: CC.white,
      shape: const RoundedRectangleBorder(
          borderRadius:
              BorderRadius.vertical(top: Radius.circular(20))),
      builder: (bCtx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(height: 12),
          CC.dragHandle(),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(
                horizontal: 20, vertical: 6),
            child: Text(data['name'] ?? '',
                style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 16,
                    fontWeight: FontWeight.bold)),
          ),
          const Divider(height: 1),

          if (isAdmin) ...[
            _menuItem(bCtx, Icons.edit_outlined, CC.emerald,
                'تعديل المجموعة', () => _editSheet(ctx)),
            _menuItem(bCtx, Icons.people_outline, CC.emerald,
                'الأعضاء', () => _openMembers(ctx)),
            _menuItem(bCtx, Icons.share_outlined, CC.emerald,
                'مشاركة كود الدعوة', () => _share()),
            _menuItem(bCtx, Icons.delete_outline, CC.red,
                'حذف المجموعة', () => _delete(ctx)),
          ] else ...[
            _menuItem(bCtx, Icons.people_outline, CC.emerald,
                'الأعضاء', () => _openMembers(ctx)),
            _menuItem(bCtx, Icons.share_outlined, CC.emerald,
                'مشاركة كود الدعوة', () => _share()),
            _menuItem(bCtx, Icons.exit_to_app_rounded, CC.orange,
                'مغادرة المجموعة', () => _leave(ctx)),
          ],
          const SizedBox(height: 12),
        ]),
      ),
    );
  }

  Widget _menuItem(BuildContext bCtx, IconData icon, Color color,
          String label, VoidCallback fn) =>
      ListTile(
        leading: Container(
          width: 36,
          height: 36,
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
          Navigator.pop(bCtx);
          fn();
        },
      );

  Future<void> _leave(BuildContext ctx) async {
    final ok = await confirm(ctx,
        title:  'مغادرة المجموعة',
        body:   'هل تريد مغادرة "${data['name']}"؟',
        action: 'مغادرة',
        color:  CC.orange);
    if (!ok) return;
    try {
      await CS.leaveGroup(gid);
      if (ctx.mounted) snackOk(ctx, 'تم المغادرة');
    } catch (_) {
      if (ctx.mounted) snackErr(ctx, 'تعذّرت المغادرة');
    }
  }

  Future<void> _delete(BuildContext ctx) async {
    final ok = await confirm(ctx,
        title:  'حذف المجموعة',
        body:   'سيُحذف كل شيء نهائياً. هل أنت متأكد؟',
        action: 'حذف');
    if (!ok) return;
    try {
      await CS.deleteGroup(gid);
      if (ctx.mounted) snackOk(ctx, 'تم حذف المجموعة');
    } catch (_) {
      if (ctx.mounted) snackErr(ctx, 'تعذّر الحذف');
    }
  }

  Future<void> _share() async {
    final code = data['inviteCode'] ?? '----';
    await Share.share(
      '📖 انضم لمجموعة "${data['name']}" في تطبيق سكينة\nكود الدعوة: $code',
    );
  }

  void _openMembers(BuildContext ctx) => Navigator.push(
      ctx,
      MaterialPageRoute(
          builder: (_) => MembersScreen(
              groupId:     gid,
              groupName:   data['name'] ?? '',
              currentUser: user,
              isAdmin:     isAdmin)));

  void _editSheet(BuildContext ctx) {
    final nameCtrl =
        TextEditingController(text: data['name'] ?? '');
    final descCtrl =
        TextEditingController(text: data['description'] ?? '');
    String emoji = data['iconEmoji'] ?? '💬';
    bool   busy  = false;

    showModalBottomSheet(
      context: ctx,
      isScrollControlled: true,
      backgroundColor: CC.white,
      shape: const RoundedRectangleBorder(
          borderRadius:
              BorderRadius.vertical(top: Radius.circular(20))),
      builder: (sCtx) => StatefulBuilder(
        builder: (sCtx, set) => Padding(
          padding: EdgeInsets.fromLTRB(20, 16, 20,
              MediaQuery.of(sCtx).viewInsets.bottom + 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              CC.dragHandle(),
              const SizedBox(height: 16),
              const Center(
                child: Text('تعديل المجموعة',
                    style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 17,
                        fontWeight: FontWeight.bold)),
              ),
              const SizedBox(height: 16),
              Center(
                child: GestureDetector(
                  onTap: () {
                    showDialog(
                      context: sCtx,
                      builder: (_) => AlertDialog(
                        shape: RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius.circular(14)),
                        title: const Text('اختر أيقونة',
                            textDirection: TextDirection.rtl,
                            style:
                                TextStyle(fontFamily: 'Cairo')),
                        content: Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          children: CC.quickEmojis
                              .map((e) => GestureDetector(
                                    onTap: () {
                                      set(() => emoji = e);
                                      Navigator.pop(sCtx);
                                    },
                                    child: Text(e,
                                        style: const TextStyle(
                                            fontSize: 32)),
                                  ))
                              .toList(),
                        ),
                      ),
                    );
                  },
                  child: Container(
                    width: 66,
                    height: 66,
                    decoration: BoxDecoration(
                        color: CC.emeraldLight,
                        borderRadius: BorderRadius.circular(18)),
                    child: Center(
                        child: Text(emoji,
                            style: const TextStyle(fontSize: 34))),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                  controller: nameCtrl,
                  textDirection: TextDirection.rtl,
                  decoration:
                      CC.field('اسم المجموعة', Icons.group_outlined)),
              const SizedBox(height: 12),
              TextField(
                  controller: descCtrl,
                  textDirection: TextDirection.rtl,
                  maxLines: 2,
                  decoration:
                      CC.field('الوصف', Icons.info_outline)),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                      backgroundColor: CC.emerald,
                      padding: const EdgeInsets.symmetric(
                          vertical: 13),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12))),
                  onPressed: busy
                      ? null
                      : () async {
                          if (nameCtrl.text.trim().isEmpty) return;
                          set(() => busy = true);
                          try {
                            await CS.updateGroup(
                                gid,
                                nameCtrl.text.trim(),
                                descCtrl.text.trim(),
                                emoji);
                            if (sCtx.mounted) Navigator.pop(sCtx);
                          } catch (_) {
                            set(() => busy = false);
                            if (sCtx.mounted)
                              snackErr(sCtx, 'تعذّر الحفظ');
                          }
                        },
                  child: busy
                      ? const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(
                              color: Colors.white, strokeWidth: 2))
                      : const Text('حفظ',
                          style: TextStyle(
                              fontFamily: 'Cairo',
                              fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════
//  تاب الرسائل الخاصة — محفوظ كما هو
// ═══════════════════════════════════════════
class _DMTab extends StatelessWidget {
  final User user;
  const _DMTab({required this.user});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('direct_chats')
          .where('participants', arrayContains: user.uid)
          .orderBy('lastMessageAt', descending: true)
          .snapshots(),
      builder: (ctx, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: 4,
              itemBuilder: (_, __) => const SkeletonCard());
        }
        if (!snap.hasData || snap.data!.docs.isEmpty) return _empty();

        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: snap.data!.docs.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (ctx, i) {
            final doc     = snap.data!.docs[i];
            final d       = doc.data() as Map<String, dynamic>;
            final otherUid = (d['participants'] as List)
                .firstWhere((u) => u != user.uid,
                    orElse: () => '')
                .toString();
            final names =
                d['participantsNames'] as Map<String, dynamic>? ?? {};
            final unread =
                (d['unreadCount'] as Map<String, dynamic>?)?[user.uid] ??
                    0;
            return _DMCard(
              chatId:    doc.id,
              otherName: names[otherUid]?.toString() ?? 'مجهول',
              otherUid:  otherUid,
              lastMsg:   d['lastMessage']?.toString() ?? '',
              lastAt:    (d['lastMessageAt'] as Timestamp?)?.toDate(),
              user:      user,
              unread:    unread is int ? unread : 0,
            );
          },
        );
      },
    );
  }

  Widget _empty() => Center(
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      Icon(Icons.chat_bubble_outline_rounded,
          size: 72, color: CC.emerald.withOpacity(.25)),
      const SizedBox(height: 12),
      const Text(
        'لا توجد محادثات بعد',
        style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 17,
            fontWeight: FontWeight.w600,
            color: CC.textPrimary),
      ),
    ]),
  );
}

class _DMCard extends StatelessWidget {
  final String chatId, otherName, otherUid, lastMsg;
  final DateTime? lastAt;
  final User user;
  final int unread;

  const _DMCard({
    required this.chatId,
    required this.otherName,
    required this.otherUid,
    required this.lastMsg,
    required this.lastAt,
    required this.user,
    required this.unread,
  });

  @override
  Widget build(BuildContext context) {
    final hasUnread = unread > 0;
    return Material(
      color: CC.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) => DirectChatScreen(
                    chatId:      chatId,
                    otherName:   otherName,
                    otherUid:    otherUid,
                    currentUser: user))),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
                color: hasUnread
                    ? CC.emerald.withOpacity(.35)
                    : CC.divider),
          ),
          child: Row(children: [
            Stack(children: [
              Avatar(name: otherName, r: 24),
              if (hasUnread)
                Positioned(
                  top: 0,
                  left: 0,
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    constraints: const BoxConstraints(
                        minWidth: 18, minHeight: 18),
                    decoration: const BoxDecoration(
                        color: CC.emerald, shape: BoxShape.circle),
                    child: Text(
                      '$unread',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          fontSize: 9,
                          color: Colors.white,
                          fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
            ]),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                          lastAt != null
                              ? timeago.format(lastAt!, locale: 'ar')
                              : '',
                          style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 10,
                              color: CC.textMuted)),
                      Text(otherName,
                          style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: hasUnread
                                  ? CC.emeraldDark
                                  : CC.textPrimary)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    lastMsg,
                    textDirection: TextDirection.rtl,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 13,
                        color: hasUnread
                            ? CC.textPrimary
                            : CC.textMuted,
                        fontWeight: hasUnread
                            ? FontWeight.w600
                            : FontWeight.normal),
                  ),
                ],
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
