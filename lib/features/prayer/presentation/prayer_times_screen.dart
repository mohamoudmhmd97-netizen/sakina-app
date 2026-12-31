// lib/features/prayer/presentation/prayer_times_screen.dart
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sakina_app/app/theme/app_theme.dart';
import 'package:sakina_app/core/settings/settings_service.dart';
import 'package:sakina_app/core/notifications/notification_service.dart';

class PrayerTimesScreen extends StatefulWidget {
  const PrayerTimesScreen({super.key});

  @override
  State<PrayerTimesScreen> createState() => _PrayerTimesScreenState();
}

class _PrayerTimesScreenState extends State<PrayerTimesScreen>
    with SingleTickerProviderStateMixin {
  static const _emerald      = Color(0xFF1D9E75);
  static const _emeraldDark  = Color(0xFF0F6E56);
  static const _emeraldLight = Color(0xFFE1F5EE);
  static const _gold         = Color(0xFFBA7517);
  static const _textPrimary  = Color(0xFF1A1A1A);
  static const _textMuted    = Color(0xFF6B6B6B);

  bool   _isLoading    = false;
  String _cityName     = '';
  String _errorMessage = '';
  double? _latitude;
  double? _longitude;

  // أوقات الصلاة
  Map<String, String> _prayerTimes = {};
  String _nextPrayer     = '';
  String _nextPrayerTime = '';
  Duration _timeToNext   = Duration.zero;

  // الزاوية الحالية للبوصلة (درجات)
  double _qiblaAngle = 0.0;

  // مؤشر وقت الصلاة القادمة
  late AnimationController _pulseController;
  late Animation<double> _pulseAnim;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
    _pulseAnim = Tween<double>(begin: 0.95, end: 1.05).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
    _loadCachedTimes();
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  // تحميل البيانات المحفوظة مسبقاً
  Future<void> _loadCachedTimes() async {
    final prefs = await SharedPreferences.getInstance();
    final cached = prefs.getString('prayer_times_cache');
    final cachedCity = prefs.getString('prayer_times_city') ?? '';
    final cachedLat = prefs.getDouble('prayer_times_lat');
    final cachedLng = prefs.getDouble('prayer_times_lng');

    if (cached != null) {
      final data = json.decode(cached) as Map<String, dynamic>;
      setState(() {
        _prayerTimes = data.map((k, v) => MapEntry(k, v.toString()));
        _cityName    = cachedCity;
        _latitude    = cachedLat;
        _longitude   = cachedLng;
      });
      _calculateNextPrayer();
      if (cachedLat != null && cachedLng != null) {
        _calculateQibla(cachedLat, cachedLng);
      }
      final enabled = await SettingsService.isNotificationsEnabled();
      if (enabled && await NotificationService.instance.prayerNotificationsNeedRefresh()) {
        await NotificationService.instance.schedulePrayerNotifications(_prayerTimes);
      }
    }
  } // <-- تم إضافة القوس المغلق الناقص هنا (كان سبب انهيار الملف بالكامل)

  Future<void> _fetchPrayerTimes() async {
    setState(() { _isLoading = true; _errorMessage = ''; });

    try {
      // 1. طلب صلاحية الموقع
      final permission = await _requestLocationPermission();
      if (permission == null) {
        setState(() {
          _errorMessage = 'يرجى منح صلاحية الموقع لعرض مواقيت الصلاة';
          _isLoading    = false;
        });
        return;
      }

      // 2. جلب الإحداثيات
      final pos = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.medium);
      _latitude  = pos.latitude;
      _longitude = pos.longitude;

      // 3. استدعاء Aladhan API لأوقات الصلاة
      final now      = DateTime.now();
      final dateStr  = '${now.day}-${now.month}-${now.year}';
      final url = Uri.parse(
        'https://api.aladhan.com/v1/timings/$dateStr'
        '?latitude=$_latitude&longitude=$_longitude&method=5',
      );
      final res = await http.get(url);

      if (res.statusCode == 200) {
        final body = json.decode(res.body);
        final timings = body['data']['timings'] as Map<String, dynamic>;
        final meta    = body['data']['meta'];

        // استخراج الأوقات الخمسة فقط
        final times = {
          'الفجر':   timings['Fajr'].toString().substring(0, 5),
          'الشروق':  timings['Sunrise'].toString().substring(0, 5),
          'الظهر':   timings['Dhuhr'].toString().substring(0, 5),
          'العصر':   timings['Asr'].toString().substring(0, 5),
          'المغرب':  timings['Maghrib'].toString().substring(0, 5),
          'العشاء':  timings['Isha'].toString().substring(0, 5),
        };

        // 4. جلب اسم المدينة من الـ meta أو Reverse Geocoding
        final timezone = meta['timezone']?.toString() ?? '';
        final cityParts = timezone.split('/');
        String city = cityParts.length > 1 ? cityParts.last.replaceAll('_', ' ') : 'موقعك الحالي';

        // محاولة Reverse Geocoding للاسم العربي
        try {
          final geoUrl = Uri.parse(
            'https://nominatim.openstreetmap.org/reverse'
            '?lat=$_latitude&lon=$_longitude&format=json&accept-language=ar',
          );
          final geoRes = await http.get(geoUrl,
              headers: {'User-Agent': 'SakinaApp/1.0'});
          if (geoRes.statusCode == 200) {
            final geoData = json.decode(geoRes.body);
            final addr = geoData['address'] as Map<String, dynamic>? ?? {};
            city = addr['city']      ??
                   addr['town']      ??
                   addr['county']    ??
                   addr['state']     ??
                   city;
          }
        } catch (_) {}

        // 5. حفظ في SharedPreferences
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('prayer_times_cache', json.encode(times));
        await prefs.setString('prayer_times_city',  city);
        await prefs.setDouble('prayer_times_lat',   _latitude!);
        await prefs.setDouble('prayer_times_lng',   _longitude!);

        setState(() {
          _prayerTimes = times;
          _cityName    = city;
          _isLoading   = false;
        });

        _calculateNextPrayer();
        _calculateQibla(_latitude!, _longitude!);
        final enabled = await SettingsService.isNotificationsEnabled();
        if (enabled) {
          await NotificationService.instance.schedulePrayerNotifications(times);
        } else {
          await NotificationService.instance.cancelPrayerNotifications();
        }

      } else {
        setState(() {
          _errorMessage = 'فشل جلب المواقيت، تحقق من الاتصال';
          _isLoading    = false;
        });
      }
    } catch (e) {
      setState(() {
        _errorMessage = 'حدث خطأ: ${e.toString()}';
        _isLoading    = false;
      });
    }
  }

  Future<LocationPermission?> _requestLocationPermission() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return null;

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      return null;
    }
    return permission;
  }

  // حساب اتجاه القبلة بالدرجات من الشمال
  void _calculateQibla(double lat, double lng) {
    const double kaabaLat = 21.3891;
    const double kaabaLng = 39.8579;

    final latRad  = lat * math.pi / 180;
    final lngRad  = lng * math.pi / 180;
    final kLatRad = kaabaLat * math.pi / 180;
    final kLngRad = kaabaLng * math.pi / 180;

    final dLng = kLngRad - lngRad;
    final y    = math.sin(dLng) * math.cos(kLatRad);
    final x    = math.cos(latRad) * math.sin(kLatRad) -
                 math.sin(latRad) * math.cos(kLatRad) * math.cos(dLng);

    double angle = math.atan2(y, x) * 180 / math.pi;
    if (angle < 0) angle += 360;

    setState(() => _qiblaAngle = angle);
  }

  // تحديد الصلاة القادمة
  void _calculateNextPrayer() {
    final now   = TimeOfDay.now();
    final nowMin = now.hour * 60 + now.minute;

    // ترتيب الصلوات بدون الشروق
    const order = ['الفجر', 'الظهر', 'العصر', 'المغرب', 'العشاء'];

    for (final prayer in order) {
      final timeStr = _prayerTimes[prayer];
      if (timeStr == null) continue;
      final parts = timeStr.split(':');
      final pMin  = int.parse(parts[0]) * 60 + int.parse(parts[1]);
      if (pMin > nowMin) {
        setState(() {
          _nextPrayer     = prayer;
          _nextPrayerTime = timeStr;
          _timeToNext     = Duration(minutes: pMin - nowMin);
        });
        return;
      }
    }

    // إذا انتهت كل الصلوات → الفجر الغد
    final fajr = _prayerTimes['الفجر'] ?? '';
    if (fajr.isNotEmpty) {
      final parts = fajr.split(':');
      final pMin  = int.parse(parts[0]) * 60 + int.parse(parts[1]);
      setState(() {
        _nextPrayer     = 'الفجر';
        _nextPrayerTime = fajr;
        _timeToNext     = Duration(minutes: (24 * 60 - nowMin) + pMin);
      });
    }
  }

  // جدولة إشعارات الصلاة
  Future<void> _schedulePrayerNotifications(Map<String, String> times) async {
    final enabled = await SettingsService.isNotificationsEnabled();
    if (!enabled) return;
    await NotificationService.instance.schedulePrayerNotifications(times);
  }

  String _formatTimeToNext() {
    final h = _timeToNext.inHours;
    final m = _timeToNext.inMinutes.remainder(60);
    if (h > 0) return '$h ساعة و$m دقيقة';
    return '$m دقيقة';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF0E1412) : const Color(0xFFF5F7FA),
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            Expanded(
              child: _isLoading
                  ? _buildLoading()
                  : _errorMessage.isNotEmpty && _prayerTimes.isEmpty
                      ? _buildError()
                      : _buildContent(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
      decoration: BoxDecoration(
        color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF18221E) : Colors.white,
        border: Border(bottom: BorderSide(color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF26352F) : const Color(0xFFEEEEEE))),
      ),
      child: Row(
        children: [
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text('مواقيت الصلاة والقبلة',
                    style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: _textPrimary)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          // زر تحديث
          GestureDetector(
            onTap: _isLoading ? null : _fetchPrayerTimes,
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: _emeraldLight,
                borderRadius: BorderRadius.circular(10),
              ),
              child: _isLoading
                  ? const SizedBox(
                      width: 20, height: 20,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: _emerald),
                    )
                  : const Icon(Icons.my_location_rounded,
                      color: _emeraldDark, size: 20),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoading() {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(color: _emerald),
          SizedBox(height: 16),
          Text('جاري تحديد موقعك وجلب المواقيت...',
              style: TextStyle(
                  fontFamily: 'Cairo',
                  color: _textMuted,
                  fontSize: 14)),
        ],
      ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.location_off_rounded,
                size: 64, color: _textMuted),
            const SizedBox(height: 16),
            Text(_errorMessage,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 15,
                    color: _textMuted)),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _fetchPrayerTimes,
              icon: const Icon(Icons.refresh_rounded, color: Colors.white),
              label: const Text('إعادة المحاولة',
                  style: TextStyle(
                      fontFamily: 'Cairo',
                      fontWeight: FontWeight.bold,
                      color: Colors.white)),
              style: ElevatedButton.styleFrom(
                backgroundColor: _emerald,
                padding: const EdgeInsets.symmetric(
                    horizontal: 24, vertical: 12),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContent() {
    return RefreshIndicator(
      color: _emerald,
      onRefresh: _fetchPrayerTimes,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
        child: Column(
          children: [
            // بطاقة المدينة + الوقت القادم
            if (_cityName.isNotEmpty) _buildCityCard(),
            const SizedBox(height: 12),

            // بطاقة الصلاة القادمة
            if (_nextPrayer.isNotEmpty) _buildNextPrayerCard(),
            const SizedBox(height: 12),

            // قائمة أوقات الصلاة
            _buildPrayerList(),
            const SizedBox(height: 12),

            // بوصلة القبلة
            if (_latitude != null) _buildQiblaCard(),
            const SizedBox(height: 12),

            // تنبيه المصدر
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _emeraldLight,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.info_outline_rounded,
                      size: 16, color: _emeraldDark),
                  const SizedBox(width: 8),
                  Text(
                    'المصدر: Aladhan API — طريقة أم القرى',
                    style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        color: _emeraldDark),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCityCard() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF18221E) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF26352F) : const Color(0xFFEEEEEE)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                _cityName,
                style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: _textPrimary),
              ),
              Text(
                _formattedDate(),
                style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 13,
                    color: _textMuted),
              ),
            ],
          ),
          const SizedBox(width: 12),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: _emeraldLight,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.location_on_rounded,
                color: _emeraldDark, size: 22),
          ),
        ],
      ),
    );
  }

  Widget _buildNextPrayerCard() {
    return AnimatedBuilder(
      animation: _pulseAnim,
      builder: (ctx, child) => Transform.scale(
        scale: _pulseAnim.value,
        child: child,
      ),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [_emerald, _emeraldDark],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: _emerald.withOpacity(0.3),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          children: [
            Text(
              'الصلاة القادمة',
              style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 13,
                  color: Colors.white70),
            ),
            const SizedBox(height: 8),
            Text(
              _nextPrayer,
              style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                  color: Colors.white),
            ),
            Text(
              _nextPrayerTime,
              style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 36,
                  fontWeight: FontWeight.w700,
                  color: Colors.white),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.2),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                'باقي ${_formatTimeToNext()}',
                style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 14,
                    color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPrayerList() {
    final icons = {
      'الفجر':   Icons.wb_twilight_rounded,
      'الشروق':  Icons.wb_sunny_outlined,
      'الظهر':   Icons.light_mode_rounded,
      'العصر':   Icons.wb_cloudy_outlined,
      'المغرب':  Icons.nights_stay_outlined,
      'العشاء':  Icons.bedtime_rounded,
    };

    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF18221E) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF26352F) : const Color(0xFFEEEEEE)),
      ),
      child: Column(
        children: _prayerTimes.entries.map((e) {
          final isNext = e.key == _nextPrayer;
          final isLast = e.key == _prayerTimes.keys.last;
          return Column(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 16, vertical: 14),
                decoration: BoxDecoration(
                  color: isNext ? _emeraldLight : Colors.transparent,
                  borderRadius: isLast
                      ? const BorderRadius.vertical(bottom: Radius.circular(14))
                      : null,
                ),
                child: Row(
                  children: [
                    // الوقت
                    Text(
                      e.value,
                      style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: isNext ? _emeraldDark : _textPrimary),
                    ),
                    const Spacer(),
                    // الاسم + أيقونة
                    Text(
                      e.key,
                      style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 15,
                          fontWeight: isNext ? FontWeight.w700 : FontWeight.w500,
                          color: isNext ? _emeraldDark : _textPrimary),
                    ),
                    const SizedBox(width: 10),
                    Icon(
                      icons[e.key] ?? Icons.access_time_rounded,
                      color: isNext ? _emeraldDark : _gold,
                      size: 20,
                    ),
                  ],
                ),
              ),
              if (!isLast)
                const Divider(height: 1, color: Color(0xFFEEEEEE)),
            ],
          );
        }).toList(),
      ),
    );
  }

  Widget _buildQiblaCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF18221E) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF26352F) : const Color(0xFFEEEEEE)),
      ),
      child: Column(
        children: [
          const Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Text(
                'اتجاه القبلة',
                style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: _textPrimary),
              ),
              SizedBox(width: 8),
              Icon(Icons.explore_rounded, color: _gold, size: 20),
            ],
          ),
          const SizedBox(height: 20),

          // بوصلة بصرية مرسومة
          SizedBox(
            width: 180,
            height: 180,
            child: CustomPaint(
              painter: _QiblaPainter(angleDeg: _qiblaAngle),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            '${_qiblaAngle.toStringAsFixed(1)}° من الشمال',
            style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 14,
                color: _textMuted),
          ),
          const SizedBox(height: 4),
          const Text(
            'وجِّه الجهاز نحو الاتجاه المشار إليه',
            style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12,
                color: _textMuted),
          ),
        ],
      ),
    );
  }

  String _formattedDate() {
    final now = DateTime.now();
    const months = [
      'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
      'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر',
    ];
    return '${now.day} ${months[now.month - 1]} ${now.year}';
  }
}

// رسام بوصلة القبلة
class _QiblaPainter extends CustomPainter {
  final double angleDeg;
  _QiblaPainter({required this.angleDeg});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 8;

    // خلفية الدائرة
    canvas.drawCircle(
      center,
      radius,
      Paint()..color = const Color(0xFFE1F5EE),
    );

    // حافة الدائرة
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = const Color(0xFF1D9E75)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );

    // علامات الجهات (N, S, E, W)
    final labelPaint = TextPainter(textDirection: TextDirection.ltr);
    final labels = {'N': 0.0, 'E': 90.0, 'S': 180.0, 'W': 270.0};
    for (final entry in labels.entries) {
      final rad = (entry.value - 90) * math.pi / 180;
      final lx  = center.dx + (radius - 18) * math.cos(rad);
      final ly  = center.dy + (radius - 18) * math.sin(rad);
      labelPaint
        ..text = TextSpan(
          text: entry.key,
          style: const TextStyle(
              color: Color(0xFF0F6E56),
              fontSize: 11,
              fontWeight: FontWeight.w700),
        )
        ..layout()
        ..paint(canvas,
            Offset(lx - labelPaint.width / 2, ly - labelPaint.height / 2));
    }

    // سهم القبلة
    final arrowAngleRad = (angleDeg - 90) * math.pi / 180;
    final arrowTip = Offset(
      center.dx + (radius - 28) * math.cos(arrowAngleRad),
      center.dy + (radius - 28) * math.sin(arrowAngleRad),
    );
    final arrowEnd = Offset(
      center.dx - (radius - 48) * math.cos(arrowAngleRad),
      center.dy - (radius - 48) * math.sin(arrowAngleRad),
    );

    // ذيل السهم (رمادي)
    canvas.drawLine(
      center,
      arrowEnd,
      Paint()
        ..color = const Color(0xFFB0BEC5)
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );

    // رأس السهم (ذهبي)
    canvas.drawLine(
      center,
      arrowTip,
      Paint()
        ..color = const Color(0xFFBA7517)
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round,
    );

    // نقطة المركز
    canvas.drawCircle(center, 5, Paint()..color = const Color(0xFF0F6E56));

    // أيقونة الكعبة (مربع صغير)
    final kaabaPaint = Paint()
      ..color = const Color(0xFFBA7517)
      ..style = PaintingStyle.fill;
    canvas.drawRect(
      Rect.fromCenter(center: arrowTip, width: 10, height: 10),
      kaabaPaint,
    );
  }

  @override
  bool shouldRepaint(_QiblaPainter old) => old.angleDeg != angleDeg;
}