import 'package:firebase_auth/firebase_auth.dart';
// lib/features/community/presentation/free_find_friends_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sakina_app/app/theme/app_colors.dart';
import 'package:sakina_app/features/community/community_constants.dart';
import 'package:sakina_app/features/community/presentation/direct_chat_screen.dart';
import 'package:sakina_app/features/community/services/community_service.dart';
import 'package:sakina_app/features/community/services/user_identity_service.dart';

class FreeFindFriendsScreen extends StatefulWidget {
  const FreeFindFriendsScreen({super.key});

  @override
  State<FreeFindFriendsScreen> createState() => _FreeFindFriendsScreenState();
}

class _FreeFindFriendsScreenState extends State<FreeFindFriendsScreen> {
  final _searchCtrl = TextEditingController();
  final _handleCtrl = TextEditingController();

  String? _myHandle;
  bool _savingHandle = false;
  bool _searching = false;
  UserSearchResult? _result;
  String? _error;

  @override
  void initState() {
    super.initState();
    _initProfile();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _handleCtrl.dispose();
    super.dispose();
  }

  Future<void> _initProfile() async {
    try {
      await UserIdentityService.instance.ensureUserProfile();
      final handle = await UserIdentityService.instance.getMyHandle();
      if (!mounted) return;
      setState(() => _myHandle = handle);
    } catch (_) {
      // صامت في حال عدم تسجيل الدخول بعد.
    }
  }

  Future<void> _claimHandle() async {
    final raw = _handleCtrl.text.trim();
    if (raw.isEmpty) return;

    setState(() {
      _savingHandle = true;
      _error = null;
    });
    try {
      final saved = await UserIdentityService.instance.claimHandle(raw);
      if (!mounted) return;
      setState(() {
        _myHandle = saved;
        _handleCtrl.clear();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم حجز معرّفك بنجاح: $saved')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _savingHandle = false);
    }
  }

  Future<void> _runSearch() async {
    final query = _searchCtrl.text.trim();
    if (query.isEmpty) return;

    final type = UserIdentityService.detectQueryType(query);
    if (type == IdentityQueryType.invalid) {
      setState(() {
        _result = null;
        _error = 'أدخل @معرّف صحيح أو بريداً إلكترونياً أو رقم هاتف.';
      });
      return;
    }

    setState(() {
      _searching = true;
      _error = null;
      _result = null;
    });

    try {
      final user = await UserIdentityService.instance.searchUser(query);
      if (!mounted) return;
      setState(() {
        _result = user;
        if (user == null) {
          _error = 'لم يتم العثور على مستخدم بهذا المعرّف أو البريد.';
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'تعذر البحث الآن: $e');
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _startChat(UserSearchResult user) async {
    try {
      final currentUser = FirebaseAuth.instance.currentUser;
      if (currentUser == null) return;
      final chatId = await CS.getOrCreateDM(user.uid, user.name);
      if (!mounted) return;
      await CC.push(
        context,
        DirectChatScreen(
          chatId: chatId,
          otherUid: user.uid,
          otherName: user.name,
          currentUser: currentUser,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر فتح المحادثة: $e')),
      );
    }
  }

  Future<void> _sendRequest(UserSearchResult user) async {
    try {
      await CS.sendFriendRequest(user.uid);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم إرسال طلب الصداقة بنجاح')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('إضافة صديق (مجاناً بدون SMS)')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: AppColors.heroGradient,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'معرّفك المجاني (@handle)',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _myHandle == null
                      ? 'احجز رمزاً تعريفياً فريداً ليضيفك أصدقاؤك مجاناً بدلاً من رسائل SMS.'
                      : 'شارك معرّفك مع أصدقائك ليصلوا لك مباشرة:',
                  style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                ),
                const SizedBox(height: 12),
                if (_myHandle != null)
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _myHandle!,
                          style: const TextStyle(
                            color: AppColors.golden,
                            fontWeight: FontWeight.bold,
                            fontSize: 19,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'نسخ',
                        icon: const Icon(Icons.copy, color: Colors.white),
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: _myHandle!));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('تم نسخ المعرّف')),
                          );
                        },
                      ),
                    ],
                  ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _handleCtrl,
                        style: const TextStyle(color: Colors.white),
                        decoration: InputDecoration(
                          hintText: 'مثال: ahmed_99',
                          hintStyle: const TextStyle(color: Colors.white54),
                          prefixText: '@',
                          prefixStyle: const TextStyle(color: AppColors.golden),
                          filled: true,
                          fillColor: Colors.white.withOpacity(0.14),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: _savingHandle ? null : _claimHandle,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.golden,
                        foregroundColor: AppColors.emeraldDeep,
                      ),
                      child: _savingHandle
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('حفظ'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'ابحث عن صديق',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchCtrl,
                  onSubmitted: (_) => _runSearch(),
                  decoration: const InputDecoration(
                    hintText: '@handle أو name@email.com',
                    prefixIcon: Icon(Icons.alternate_email),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                onPressed: _searching ? null : _runSearch,
                child: _searching
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('بحث'),
              ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: const TextStyle(color: AppColors.danger, fontSize: 13),
            ),
          ],
          if (_result != null) ...[
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        backgroundColor: AppColors.emeraldLight,
                        child: Text(
                          _result!.name.isNotEmpty ? _result!.name[0] : '؟',
                          style: const TextStyle(
                            color: AppColors.emeraldDark,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      title: Text(
                        _result!.name,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: Text(
                        _result!.phone.isNotEmpty
                            ? _result!.phone
                            : _result!.email,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () => _startChat(_result!),
                            icon: const Icon(Icons.chat_bubble_outline),
                            label: const Text('محادثة مباشرة'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _sendRequest(_result!),
                            icon: const Icon(Icons.person_add_outlined),
                            label: const Text('طلب صداقة'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
