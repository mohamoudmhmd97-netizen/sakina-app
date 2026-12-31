// lib/features/quran/presentation/quran_reading_screen.dart
//
// نسخة مطوّرة من شاشة قراءة القرآن — التحسينات الجديدة:
//  • تلوين آيات التجويد (بيانات حقيقية من alquran.cloud وليس تخمينًا)
//    مع مفتاح شرح الألوان.
//  • تفسير كل آية (التفسير الميسر) في ورقة سفلية.
//  • ثلاثة أوضاع قراءة: فاتح / سيبيا / ليلي.
//  • تمرير تلقائي للآية الجارية أثناء الاستماع.
//  • تصميم أفخم للبسملة وعلامة نهاية الآية.
//  • كل الميزات القديمة محفوظة: مرجعيات، مشاركة، نسخ، تنزيل صوتي، حجم الخط.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/gestures.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sakina_app/core/database/database_helper.dart';
import 'package:sakina_app/features/quran/data/quran_repository.dart';
import 'package:sakina_app/features/quran/data/quran_content_service.dart';
import 'package:sakina_app/core/audio/audio_player_service.dart';
import 'package:sakina_app/features/quran/presentation/widgets/audio_player_sheet.dart';
import 'package:sakina_app/features/quran/utils/tajweed_parser.dart';

enum ReadingTheme { light, sepia, night }

class _ThemeColors {
  final Color bg, card, textPrimary, textMuted, divider, emerald, emeraldDark, emeraldLight;
  const _ThemeColors({
    required this.bg,
    required this.card,
    required this.textPrimary,
    required this.textMuted,
    required this.divider,
    required this.emerald,
    required this.emeraldDark,
    required this.emeraldLight,
  });
}

const _themes = {
  ReadingTheme.light: _ThemeColors(
    bg: Color(0xFFFAFAF8), card: Colors.white,
    textPrimary: Color(0xFF1A1A1A), textMuted: Color(0xFF6B6B6B),
    divider: Color(0xFFEEEEEE),
    emerald: Color(0xFF1D9E75), emeraldDark: Color(0xFF0F6E56),
    emeraldLight: Color(0xFFE1F5EE),
  ),
  ReadingTheme.sepia: _ThemeColors(
    bg: Color(0xFFF3EAD3), card: Color(0xFFF9F2E1),
    textPrimary: Color(0xFF3A2E1E), textMuted: Color(0xFF8A7A5C),
    divider: Color(0xFFE3D6B8),
    emerald: Color(0xFF7A6A2E), emeraldDark: Color(0xFF5C4E1F),
    emeraldLight: Color(0xFFE8DDBB),
  ),
  ReadingTheme.night: _ThemeColors(
    bg: Color(0xFF121212), card: Color(0xFF1C1C1C),
    textPrimary: Color(0xFFEDEDED), textMuted: Color(0xFF9A9A9A),
    divider: Color(0xFF2A2A2A),
    emerald: Color(0xFF32C79A), emeraldDark: Color(0xFF52E0B4),
    emeraldLight: Color(0xFF1E332C),
  ),
};

class QuranReadingScreen extends StatefulWidget {
  final int surahNumber;
  final String surahName;

  const QuranReadingScreen({
    super.key,
    required this.surahNumber,
    required this.surahName,
  });

  @override
  State<QuranReadingScreen> createState() => _QuranReadingScreenState();
}

class _QuranReadingScreenState extends State<QuranReadingScreen> {
  final QuranRepository _repository = QuranRepository();
  final QuranContentService _content = QuranContentService.instance;
  final _audio = AudioPlayerService.instance;
  final _scrollController = ScrollController();

  List<Map<String, dynamic>> _ayahs = [];
  final Map<int, GlobalKey> _ayahKeys = {};

  bool _loading = true;
  bool _isDownloaded = false;
  bool _isDownloading = false;
  double _downloadProgress = 0.0;
  int? _selectedAyah;
  double _fontSize = 24;
  Set<int> _bookmarkedAyahs = {};

  ReadingTheme _theme = ReadingTheme.light;
  bool _tajweedEnabled = false;
  bool _loadingTajweed = false;
  Map<int, String> _tajweedText = {};

  // خط المصحف — أضف الخط الفعلي (مثل Amiri Quran أو UthmanicHafs) في
  // pubspec.yaml للحصول على رسم عثماني حقيقي؛ Cairo هو احتياطي مؤقت.
  static const _quranFont = 'AmiriQuran';
  static const _quranFontFallback = 'Cairo';

  _ThemeColors get _c => _themes[_theme]!;

  int? _lastAutoScrolledAyah;

  @override
  void initState() {
    super.initState();
    _loadAll();
    _audio.addListener(_onAudioUpdate);
  }

  @override
  void dispose() {
    _audio.removeListener(_onAudioUpdate);
    _scrollController.dispose();
    super.dispose();
  }

  void _onAudioUpdate() {
    if (!mounted) return;
    setState(() {});
    _maybeAutoScroll();
  }

  void _maybeAutoScroll() {
    if (_audio.currentSurah != widget.surahNumber) return;
    final ayah = _audio.currentAyah;
    if (ayah == null || ayah == _lastAutoScrolledAyah) return;
    if (!(_audio.isPlaying || _audio.isLoading)) return;
    final key = _ayahKeys[ayah];
    final ctx = key?.currentContext;
    if (ctx == null) return;
    _lastAutoScrolledAyah = ayah;
    Scrollable.ensureVisible(
      ctx,
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeInOut,
      alignment: 0.35,
    );
  }

  Future<void> _loadAll() async {
    await Future.wait([
      _loadAyahs(),
      _loadFontSize(),
      _loadBookmarks(),
      _loadPrefs(),
    ]);
    await _checkAudioStatus();
  }

  Future<void> _loadAyahs() async {
    final db = await DatabaseHelper.instance.database;
    final rows = await db.query(
      'quran',
      where: 'surah_number = ?',
      whereArgs: [widget.surahNumber],
      orderBy: 'ayah_number ASC',
    );
    setState(() {
      _ayahs = rows;
      for (final a in rows) {
        _ayahKeys[a['ayah_number'] as int] = GlobalKey();
      }
      _loading = false;
    });

    // حفظ آخر سورة مقروءة
    await DatabaseHelper.instance.saveReadingProgress(widget.surahNumber, 1);
  }

  Future<void> _loadFontSize() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() => _fontSize = prefs.getDouble('quran_font_size') ?? 24);
  }

  Future<void> _loadPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final themeIndex = prefs.getInt('quran_reading_theme') ?? 0;
    final tajweed = prefs.getBool('quran_tajweed_enabled') ?? false;
    setState(() {
      _theme = ReadingTheme.values[themeIndex.clamp(0, ReadingTheme.values.length - 1)];
      _tajweedEnabled = tajweed;
    });
    if (_tajweedEnabled) _loadTajweed();
  }

  Future<void> _loadBookmarks() async {
    final bms = await DatabaseHelper.instance.getBookmarks();
    setState(() {
      _bookmarkedAyahs = bms
          .where((b) => b['surah_number'] == widget.surahNumber)
          .map((b) => b['ayah_number'] as int)
          .toSet();
    });
  }

  Future<void> _checkAudioStatus() async {
    final downloaded = await _repository.isSurahDownloaded(widget.surahNumber);
    setState(() => _isDownloaded = downloaded);
  }

  Future<void> _startDownload() async {
    setState(() {
      _isDownloading = true;
      _downloadProgress = 0.0;
    });
    final success = await _repository.downloadSurah(
      widget.surahNumber,
      (p) => setState(() => _downloadProgress = p),
    );
    setState(() => _isDownloading = false);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(
        success ? 'تم تحميل السورة بنجاح' : 'حدث خطأ أثناء التحميل',
        style: const TextStyle(fontFamily: 'Cairo'),
      ),
      backgroundColor: success ? _c.emerald : Colors.redAccent,
    ));
    if (success) _checkAudioStatus();
  }

  void _openAudioSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AudioPlayerSheet(
        surahNumber: widget.surahNumber,
        surahName: widget.surahName,
        ayahs: _ayahs,
      ),
    );
  }

  Future<void> _toggleBookmark(int ayahNum, String text) async {
    final db = DatabaseHelper.instance;
    if (_bookmarkedAyahs.contains(ayahNum)) {
      await db.removeBookmark(widget.surahNumber, ayahNum);
      setState(() => _bookmarkedAyahs.remove(ayahNum));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('تمت إزالة العلامة', style: TextStyle(fontFamily: 'Cairo')),
            duration: Duration(seconds: 1)));
      }
    } else {
      await db.addBookmark(
        surahNumber: widget.surahNumber,
        ayahNumber: ayahNum,
        surahName: widget.surahName,
        ayahText: text,
      );
      setState(() => _bookmarkedAyahs.add(ayahNum));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: const Text('تمت إضافة العلامة ✓', style: TextStyle(fontFamily: 'Cairo')),
            backgroundColor: _c.emerald,
            duration: const Duration(seconds: 1)));
      }
    }
  }

  // ─────────────────────────── تجويد ───────────────────────────

  Future<void> _loadTajweed() async {
    if (_tajweedText.isNotEmpty) return;
    setState(() => _loadingTajweed = true);
    final map = await _content.getTajweedText(widget.surahNumber);
    if (!mounted) return;
    setState(() {
      _tajweedText = map;
      _loadingTajweed = false;
    });
    if (map.isEmpty && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('تعذّر جلب بيانات التجويد — تحقق من الاتصال بالإنترنت',
            style: TextStyle(fontFamily: 'Cairo')),
      ));
    }
  }

  Future<void> _toggleTajweed() async {
    final newVal = !_tajweedEnabled;
    setState(() => _tajweedEnabled = newVal);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('quran_tajweed_enabled', newVal);
    if (newVal) await _loadTajweed();
  }

  void _showTajweedLegend() {
    showModalBottomSheet(
      context: context,
      backgroundColor: _c.card,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (_) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                    color: _c.divider, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 16),
            Text('دليل ألوان التجويد',
                style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: _c.textPrimary)),
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: TajweedParser.rules.map((r) {
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: r.color.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: r.color.withOpacity(0.4)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 10, height: 10,
                        decoration: BoxDecoration(color: r.color, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 6),
                      Text(r.labelAr,
                          style: TextStyle(
                              fontFamily: 'Cairo', fontSize: 12, color: _c.textPrimary)),
                    ],
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }

  // ─────────────────────────── تفسير ───────────────────────────

  void _showTafsirSheet(int ayahNumber, String ayahText) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: _c.card,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (_) => DraggableScrollableSheet(
        initialChildSize: 0.55,
        minChildSize: 0.3,
        maxChildSize: 0.9,
        expand: false,
        builder: (ctx, scrollCtl) => FutureBuilder<String?>(
          future: _content.getTafsir(widget.surahNumber, ayahNumber),
          builder: (ctx, snap) {
            return ListView(
              controller: scrollCtl,
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
              children: [
                Center(
                  child: Container(
                    width: 36, height: 4,
                    decoration: BoxDecoration(
                        color: _c.divider, borderRadius: BorderRadius.circular(2)),
                  ),
                ),
                const SizedBox(height: 16),
                Text('تفسير الآية ${_toAr(ayahNumber)} — ${widget.surahName}',
                    style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: _c.emeraldDark)),
                const SizedBox(height: 4),
                Text('التفسير الميسر',
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: _c.textMuted)),
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: _c.emeraldLight,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    ayahText,
                    textAlign: TextAlign.center,
                    textDirection: TextDirection.rtl,
                    style: TextStyle(
                        fontFamily: _quranFont,
                        fontFamilyFallback: const [_quranFontFallback],
                        fontSize: 19, height: 1.9, color: _c.emeraldDark),
                  ),
                ),
                const SizedBox(height: 18),
                if (snap.connectionState == ConnectionState.waiting)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 30),
                    child: Center(
                        child: CircularProgressIndicator(color: _c.emerald)),
                  )
                else if (!snap.hasData || snap.data == null || snap.data!.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Text(
                      'تعذّر تحميل التفسير، تحقق من اتصالك بالإنترنت وحاول مرة أخرى.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontFamily: 'Cairo', color: _c.textMuted),
                    ),
                  )
                else
                  Text(
                    snap.data!,
                    textDirection: TextDirection.rtl,
                    textAlign: TextAlign.justify,
                    style: TextStyle(
                        fontFamily: 'Cairo', fontSize: 15.5, height: 1.9, color: _c.textPrimary),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  // ─────────────────────────── أدوات نصية ───────────────────────────

  String _toAr(int n) {
    const e = '0123456789';
    const a = '٠١٢٣٤٥٦٧٨٩';
    return n.toString().split('').map((c) => a[e.indexOf(c)]).join();
  }

  List<InlineSpan> _buildSpans() {
    final spans = <InlineSpan>[];

    for (final ayah in _ayahs) {
      final num = ayah['ayah_number'] as int;
      final text = (ayah['text'] as String? ?? '').trim();

      final isSelected = _selectedAyah == num;
      final isPlaying = _audio.currentSurah == widget.surahNumber &&
          _audio.currentAyah == num &&
          (_audio.isPlaying || _audio.isLoading);
      final isBookmarked = _bookmarkedAyahs.contains(num);

      Color? bgColor;
      Color fgColor = _c.textPrimary;
      if (isPlaying) {
        bgColor = _theme == ReadingTheme.night
            ? const Color(0xFF3A2E12)
            : const Color(0xFFFAEEDA);
        fgColor = _theme == ReadingTheme.night
            ? const Color(0xFFFFCE85)
            : const Color(0xFF633806);
      }
      if (isSelected) {
        bgColor = _c.emeraldLight;
        fgColor = _c.emeraldDark;
      }

      final tajweedRaw = _tajweedEnabled ? _tajweedText[num] : null;
      if (tajweedRaw != null && !isPlaying && !isSelected) {
        // نعرض ألوان التجويد فقط عندما لا تكون الآية محددة/قيد التشغيل
        // حتى لا يتعارض لون الخلفية مع لون التجويد.
        spans.addAll(TajweedParser.parse(
          '$tajweedRaw ',
          fontSize: _fontSize,
          baseColor: _c.textPrimary,
          fontFamily: _quranFont,
          onRuleTap: (key, label) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text(label, style: const TextStyle(fontFamily: 'Cairo')),
              duration: const Duration(seconds: 1),
            ));
          },
        ));
      } else {
        spans.add(TextSpan(
          text: '$text ',
          style: TextStyle(
            fontFamily: _quranFont,
            fontFamilyFallback: const [_quranFontFallback],
            fontSize: _fontSize,
            height: 2.4,
            color: fgColor,
            backgroundColor: bgColor,
          ),
          recognizer: TapGestureRecognizer()
            ..onTap = () => setState(() => _selectedAyah = _selectedAyah == num ? null : num),
        ));
      }

      // علامة نهاية الآية — إطار مزدوج بنمط زخرفي بسيط
      spans.add(WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: Container(
          key: _ayahKeys[num],
          margin: const EdgeInsets.symmetric(horizontal: 5),
          child: GestureDetector(
            onTap: () {
              _audio.playAyah(surah: widget.surahNumber, ayah: num, allAyahs: _ayahs);
              _openAudioSheet();
            },
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isPlaying
                        ? const Color(0xFFFAC775)
                        : _c.emeraldLight,
                    border: Border.all(
                      color: isPlaying ? const Color(0xFFBA7517) : _c.emerald,
                      width: 1.1,
                    ),
                  ),
                  child: Center(
                    child: Text(
                      _toAr(num),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: isPlaying ? const Color(0xFF633806) : _c.emeraldDark,
                        height: 1,
                      ),
                    ),
                  ),
                ),
                if (isBookmarked)
                  Positioned(
                    top: -3, right: -1,
                    child: Icon(Icons.star_rounded, size: 13, color: const Color(0xFFBA7517)),
                  ),
              ],
            ),
          ),
        ),
      ));

      spans.add(const TextSpan(text: ' '));
    }

    return spans;
  }

  // ─────────────────────────── شريط تحديد آية ───────────────────────────

  Widget _buildSelectionBar() {
    if (_selectedAyah == null) return const SizedBox.shrink();
    final ayah = _ayahs.firstWhere(
      (a) => a['ayah_number'] == _selectedAyah,
      orElse: () => {},
    );
    final text = ayah['text'] as String? ?? '';
    final isBookmarked = _bookmarkedAyahs.contains(_selectedAyah);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: _c.emeraldLight,
        border: Border(top: BorderSide(color: _c.emerald, width: 1.5)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            Text(
              'الآية ${_toAr(_selectedAyah!)}',
              style: TextStyle(
                  fontFamily: 'Cairo', fontSize: 13, color: _c.emeraldDark, fontWeight: FontWeight.w600),
            ),
            const SizedBox(width: 10),
            _chip(Icons.copy_outlined, 'نسخ', () {
              Clipboard.setData(ClipboardData(text: text));
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                content: Text('تم نسخ الآية', style: TextStyle(fontFamily: 'Cairo')),
                duration: Duration(seconds: 1),
              ));
            }),
            const SizedBox(width: 8),
            _chip(Icons.share_outlined, 'مشاركة', () {
              Share.share(
                '﴿ $text ﴾\n'
                '— سورة ${widget.surahName} آية $_selectedAyah\n\n'
                'من تطبيق سكينة 📖',
              );
            }),
            const SizedBox(width: 8),
            _chip(
              isBookmarked ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
              isBookmarked ? 'إزالة' : 'علامة',
              () => _toggleBookmark(_selectedAyah!, text),
            ),
            const SizedBox(width: 8),
            _chip(Icons.menu_book_outlined, 'تفسير', () => _showTafsirSheet(_selectedAyah!, text)),
            const SizedBox(width: 8),
            _chip(Icons.headphones_outlined, 'استماع', () {
              _audio.playAyah(surah: widget.surahNumber, ayah: _selectedAyah!, allAyahs: _ayahs);
              _openAudioSheet();
            }),
          ],
        ),
      ),
    );
  }

  Widget _chip(IconData icon, String label, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: _c.card,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: _c.emerald.withOpacity(0.3)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: _c.emeraldDark),
            const SizedBox(width: 4),
            Text(label, style: TextStyle(fontFamily: 'Cairo', fontSize: 12, color: _c.emeraldDark)),
          ],
        ),
      ),
    );
  }

  // ─────────────────────────── الشريط السفلي ───────────────────────────

  Widget _buildBottomBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: _c.card,
        border: Border(top: BorderSide(color: _c.divider)),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _toolBtn(Icons.play_circle_outline_rounded, 'استماع', _openAudioSheet),
            _toolBtn(Icons.bookmark_border_rounded, 'المرجعيات', _showBookmarks),
            _toolBtn(
              _tajweedEnabled ? Icons.palette_rounded : Icons.palette_outlined,
              'التجويد',
              _toggleTajweed,
              highlighted: _tajweedEnabled,
              badge: _loadingTajweed,
            ),
            _toolBtn(Icons.dark_mode_outlined, 'وضع القراءة', _showThemeSheet),
            _toolBtn(Icons.share_outlined, 'مشاركة', _shareSurah),
            _toolBtn(Icons.text_fields_rounded, 'الخط', _showFontSheet),
          ],
        ),
      ),
    );
  }

  Widget _toolBtn(
    IconData icon,
    String label,
    VoidCallback onTap, {
    bool highlighted = false,
    bool badge = false,
  }) {
    final color = highlighted ? _c.emerald : _c.textMuted;
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Icon(icon, color: color, size: 23),
                if (badge)
                  Positioned(
                    right: -2, top: -2,
                    child: SizedBox(
                      width: 9, height: 9,
                      child: CircularProgressIndicator(strokeWidth: 1.6, color: _c.emerald),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 3),
            Text(label, style: TextStyle(fontSize: 9.5, color: color, fontFamily: 'Cairo')),
          ],
        ),
      ),
    );
  }

  void _shareSurah() {
    Share.share(
      '📖 سورة ${widget.surahName}\n\n'
      'بِسۡمِ ٱللَّهِ ٱلرَّحۡمَٰنِ ٱلرَّحِيمِ\n\n'
      'شاركها من تطبيق سكينة',
    );
  }

  void _showBookmarks() {
    showModalBottomSheet(
      context: context,
      backgroundColor: _c.card,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (_) {
        final bms = _ayahs.where((a) => _bookmarkedAyahs.contains(a['ayah_number'])).toList();
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 36, height: 4,
                  decoration: BoxDecoration(color: _c.divider, borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: 16),
              Text('المرجعيات في هذه السورة',
                  style: TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.w600, color: _c.textPrimary)),
              const SizedBox(height: 12),
              if (bms.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text('لا توجد مرجعيات بعد — اضغط على آية لإضافتها',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontFamily: 'Cairo', color: _c.textMuted)),
                )
              else
                ...bms.map((a) => ListTile(
                      title: Text(
                        (a['text'] as String).length > 60
                            ? '${(a['text'] as String).substring(0, 60)}...'
                            : a['text'] as String,
                        textDirection: TextDirection.rtl,
                        style: TextStyle(fontFamily: 'Cairo', fontSize: 14, color: _c.textPrimary),
                      ),
                      subtitle: Text('الآية ${a['ayah_number']}',
                          style: TextStyle(fontFamily: 'Cairo', color: _c.emerald)),
                    )),
            ],
          ),
        );
      },
    );
  }

  void _showThemeSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: _c.card,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (_) => StatefulBuilder(
        builder: (ctx, setLocal) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 36, height: 4,
                  decoration: BoxDecoration(color: _c.divider, borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: 16),
              Text('وضع القراءة',
                  style: TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.w600, color: _c.textPrimary)),
              const SizedBox(height: 14),
              Row(
                children: [
                  _themeOption(ReadingTheme.light, 'فاتح', Colors.white, const Color(0xFF1A1A1A), setLocal),
                  const SizedBox(width: 10),
                  _themeOption(ReadingTheme.sepia, 'سيبيا', const Color(0xFFF3EAD3), const Color(0xFF3A2E1E), setLocal),
                  const SizedBox(width: 10),
                  _themeOption(ReadingTheme.night, 'ليلي', const Color(0xFF1C1C1C), const Color(0xFFEDEDED), setLocal),
                ],
              ),
              const SizedBox(height: 18),
              GestureDetector(
                onTap: _showTajweedLegend,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.info_outline_rounded, size: 15, color: _c.emerald),
                    const SizedBox(width: 6),
                    Text('عرض دليل ألوان التجويد',
                        style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, color: _c.emerald)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Expanded _themeOption(
    ReadingTheme theme, String label, Color bg, Color fg, void Function(void Function()) setLocal,
  ) {
    final selected = _theme == theme;
    return Expanded(
      child: GestureDetector(
        onTap: () async {
          setLocal(() {});
          setState(() => _theme = theme);
          final prefs = await SharedPreferences.getInstance();
          await prefs.setInt('quran_reading_theme', theme.index);
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: selected ? _c.emerald : _c.divider, width: selected ? 2 : 1),
          ),
          child: Column(
            children: [
              Text('ابج', style: TextStyle(fontFamily: 'Cairo', color: fg, fontSize: 16)),
              const SizedBox(height: 6),
              Text(label, style: TextStyle(fontFamily: 'Cairo', color: fg, fontSize: 11)),
            ],
          ),
        ),
      ),
    );
  }

  void _showFontSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: _c.card,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (_) => StatefulBuilder(
        builder: (ctx, setLocal) => Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36, height: 4,
                decoration: BoxDecoration(color: _c.divider, borderRadius: BorderRadius.circular(2)),
              ),
              const SizedBox(height: 20),
              Text('حجم الخط',
                  style: TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.w600, color: _c.textPrimary)),
              const SizedBox(height: 16),
              Row(
                children: [
                  Icon(Icons.text_fields, size: 16, color: _c.textMuted),
                  Expanded(
                    child: Slider(
                      value: _fontSize,
                      min: 18, max: 36, divisions: 9,
                      activeColor: _c.emerald,
                      onChanged: (v) {
                        setLocal(() {});
                        setState(() => _fontSize = v);
                      },
                    ),
                  ),
                  Icon(Icons.text_fields, size: 24, color: _c.textMuted),
                ],
              ),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: _c.bg, borderRadius: BorderRadius.circular(8)),
                child: Text(
                  'بِسۡمِ ٱللَّهِ ٱلرَّحۡمَٰنِ ٱلرَّحِيمِ',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontFamily: _quranFont,
                      fontFamilyFallback: const [_quranFontFallback],
                      fontSize: _fontSize, color: _c.textPrimary),
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () async {
                  final prefs = await SharedPreferences.getInstance();
                  await prefs.setDouble('quran_font_size', _fontSize);
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: _c.emerald,
                  minimumSize: const Size(double.infinity, 44),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                child: const Text('حفظ',
                    style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, color: Colors.white)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─────────────────────────── البناء ───────────────────────────

  @override
  Widget build(BuildContext context) {
    final showBismillah = widget.surahNumber != 9;

    return Scaffold(
      backgroundColor: _c.bg,
      appBar: AppBar(
        toolbarHeight: 68,
        backgroundColor: _c.card,
        elevation: 0,
        centerTitle: true,
        iconTheme: IconThemeData(color: _c.textPrimary),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, size: 18),
          onPressed: () {
            _audio.stop();
            Navigator.pop(context);
          },
        ),
        actions: [
          _isDownloading
              ? Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Center(
                    child: SizedBox(
                      width: 22, height: 22,
                      child: CircularProgressIndicator(
                          value: _downloadProgress, strokeWidth: 2.5, color: const Color(0xFFBA7517)),
                    ),
                  ),
                )
              : IconButton(
                  icon: Icon(
                    _isDownloaded ? Icons.cloud_done : Icons.cloud_download_outlined,
                    color: _isDownloaded ? _c.emerald : _c.textMuted,
                  ),
                  onPressed: _isDownloaded
                      ? () => ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                          content: Text('السورة محفوظة على جهازك', style: TextStyle(fontFamily: 'Cairo'))))
                      : _startDownload,
                ),
        ],
        title: Column(
          children: [
            Text(widget.surahName,
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: _c.emeraldDark, fontFamily: 'Cairo')),
            Text('سورة ${widget.surahNumber} • ${_ayahs.length} آية',
                style: TextStyle(fontSize: 12, color: _c.textMuted, fontFamily: 'Cairo')),
          ],
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(0.8),
          child: Container(height: 0.8, color: _c.divider),
        ),
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator(color: _c.emerald))
          : Column(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _selectedAyah = null),
                    child: SingleChildScrollView(
                      controller: _scrollController,
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
                      child: Column(
                        children: [
                          if (showBismillah)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 26),
                              child: Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 12),
                                decoration: BoxDecoration(
                                  border: Border(
                                    top: BorderSide(color: _c.emerald.withOpacity(0.4)),
                                    bottom: BorderSide(color: _c.emerald.withOpacity(0.4)),
                                  ),
                                ),
                                child: Column(
                                  children: [
                                    Text(
                                      'بِسۡمِ ٱللَّهِ ٱلرَّحۡمَٰنِ ٱلرَّحِيمِ',
                                      textAlign: TextAlign.center,
                                      textDirection: TextDirection.rtl,
                                      style: TextStyle(
                                        fontFamily: _quranFont,
                                        fontFamilyFallback: const [_quranFontFallback],
                                        fontSize: _fontSize + 4,
                                        fontWeight: FontWeight.w700,
                                        color: _c.emeraldDark,
                                        height: 1.8,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          Directionality(
                            textDirection: TextDirection.rtl,
                            child: RichText(
                              textAlign: TextAlign.justify,
                              textDirection: TextDirection.rtl,
                              text: TextSpan(children: _buildSpans()),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                _buildSelectionBar(),
                _buildBottomBar(),
              ],
            ),
    );
  }
}