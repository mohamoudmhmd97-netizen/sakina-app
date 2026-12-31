// lib/features/hadith/presentation/hadith_screen.dart
import 'package:flutter/material.dart';
import 'package:sakina_app/app/theme/app_colors.dart';
import 'package:sakina_app/features/hadith/data/hadith_model.dart';
import 'package:sakina_app/features/hadith/services/hadith_repository.dart';
import 'package:share_plus/share_plus.dart';

class HadithScreen extends StatefulWidget {
  const HadithScreen({super.key});

  @override
  State<HadithScreen> createState() => _HadithScreenState();
}

class _HadithScreenState extends State<HadithScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final _searchController = TextEditingController();

  List<Hadith> _hadiths = const [];
  List<GoodStory> _stories = const [];
  String _selectedCategory = 'الكل';
  bool _favoritesOnly = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    final results = await Future.wait([
      HadithRepository.instance.getAllHadiths(),
      HadithRepository.instance.getAllStories(),
    ]);
    if (!mounted) return;
    setState(() {
      _hadiths = results[0] as List<Hadith>;
      _stories = results[1] as List<GoodStory>;
      _loading = false;
    });
  }

  Future<void> _toggleFav(Hadith hadith) async {
    final favs = await HadithRepository.instance.toggleFavorite(hadith.id);
    if (!mounted) return;
    setState(() {
      _hadiths = _hadiths
          .map((h) => h.copyWith(isFavorite: favs.contains(h.id.toString())))
          .toList();
    });
  }

  List<Hadith> get _filteredHadiths {
    final q = _searchController.text.trim();
    return _hadiths.where((h) {
      if (_favoritesOnly && !h.isFavorite) return false;
      if (_selectedCategory != 'الكل' && h.category != _selectedCategory) {
        return false;
      }
      if (q.isEmpty) return true;
      return h.text.contains(q) ||
          h.narrator.contains(q) ||
          h.source.contains(q) ||
          h.actionTip.contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final categories = HadithRepository.instance.categoriesFrom(_hadiths);
    final daily = HadithRepository.instance.pickHadithOfTheDay(_hadiths);

    return Scaffold(
      appBar: AppBar(
        title: const Text('الأحاديث وقصص الخير'),
        actions: [
          IconButton(
            tooltip: 'المفضلة',
            icon: Icon(
              _favoritesOnly ? Icons.bookmark : Icons.bookmark_border,
              color: _favoritesOnly ? AppColors.gold : null,
            ),
            onPressed: () => setState(() => _favoritesOnly = !_favoritesOnly),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(icon: Icon(Icons.auto_stories_outlined), text: 'الأحاديث'),
            Tab(icon: Icon(Icons.menu_book_outlined), text: 'قصص الخير'),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabController,
              children: [
                _buildHadithsTab(categories, daily),
                _buildStoriesTab(),
              ],
            ),
    );
  }

  Widget _buildHadithsTab(List<String> categories, Hadith? daily) {
    final list = _filteredHadiths;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (daily != null && !_favoritesOnly && _searchController.text.isEmpty)
          _DailyHadithCard(hadith: daily),
        const SizedBox(height: 12),
        TextField(
          controller: _searchController,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: 'ابحث في نص الحديث أو الراوي أو المصدر...',
            prefixIcon: const Icon(Icons.search),
            filled: true,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 40,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: categories.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final cat = categories[index];
              return ChoiceChip(
                label: Text(cat),
                selected: cat == _selectedCategory,
                onSelected: (_) => setState(() => _selectedCategory = cat),
              );
            },
          ),
        ),
        const SizedBox(height: 12),
        if (list.isEmpty)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: Text('لا توجد أحاديث مطابقة')),
          )
        else
          ...list.map(
            (h) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _HadithCard(
                hadith: h,
                onToggleFav: () => _toggleFav(h),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildStoriesTab() {
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _stories.length,
      separatorBuilder: (_, __) => const SizedBox(height: 14),
      itemBuilder: (context, index) {
        final s = _stories[index];
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Chip(
                      label: Text(s.tag, style: const TextStyle(fontSize: 11)),
                      visualDensity: VisualDensity.compact,
                      backgroundColor: AppColors.emeraldLight,
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.share_outlined),
                      onPressed: () => Share.share('''${s.title}

${s.summary}

العبرة: ${s.lesson}
المصدر: ${s.source}'''),
                    ),
                  ],
                ),
                Text(
                  s.title,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  s.source,
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  s.summary,
                  style: const TextStyle(
                    fontFamily: 'Amiri',
                    fontSize: 19,
                    height: 1.75,
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.emeraldLight.withOpacity(0.65),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'العبرة وتطبيق اليوم',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: AppColors.emeraldDark,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(s.lesson, style: const TextStyle(fontSize: 13)),
                      const SizedBox(height: 4),
                      Text(
                        'خطوة اليوم: ${s.actionTip}',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _DailyHadithCard extends StatelessWidget {
  const _DailyHadithCard({required this.hadith});

  final Hadith hadith;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.emeraldDark, AppColors.emerald],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.wb_sunny, color: AppColors.golden, size: 18),
              SizedBox(width: 6),
              Text(
                'حديث وتطبيق اليوم',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            hadith.text,
            style: const TextStyle(
              fontFamily: 'Amiri',
              color: Colors.white,
              fontSize: 21,
              height: 1.7,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'التطبيق العملي: ${hadith.actionTip}',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _HadithCard extends StatelessWidget {
  const _HadithCard({
    required this.hadith,
    required this.onToggleFav,
  });

  final Hadith hadith;
  final VoidCallback onToggleFav;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              hadith.text,
              style: const TextStyle(
                fontFamily: 'Amiri',
                fontSize: 20,
                height: 1.7,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              '${hadith.narrator} • ${hadith.source} (${hadith.grade})',
              style: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 12,
              ),
            ),
            if (hadith.actionTip.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.emeraldLight.withOpacity(0.55),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'طبّق اليوم: ${hadith.actionTip}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppColors.emeraldDark,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 6),
            Row(
              children: [
                Chip(
                  label: Text(
                    hadith.category,
                    style: const TextStyle(fontSize: 11),
                  ),
                  visualDensity: VisualDensity.compact,
                ),
                const Spacer(),
                IconButton(
                  icon: Icon(
                    hadith.isFavorite ? Icons.bookmark : Icons.bookmark_border,
                    color: hadith.isFavorite ? AppColors.gold : null,
                  ),
                  onPressed: onToggleFav,
                ),
                IconButton(
                  icon: const Icon(Icons.share_outlined),
                  onPressed: () => Share.share('''${hadith.text}
— ${hadith.narrator}
${hadith.source} (${hadith.grade})
طبّق اليوم: ${hadith.actionTip}'''),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
