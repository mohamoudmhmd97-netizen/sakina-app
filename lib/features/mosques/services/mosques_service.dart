import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:sakina_app/core/location/location_service.dart';
import 'package:sakina_app/features/mosques/data/mosque_model.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

class MosquesService {
  MosquesService._();
  static final MosquesService instance = MosquesService._();

  static const _cacheKey = 'cached_nearby_mosques_v1';
  static const _userMosquesKey = 'user_added_mosques_v1';
  static const _endpoints = <String>[
    'https://overpass-api.de/api/interpreter',
    'https://lz4.overpass-api.de/api/interpreter',
    'https://overpass.kumi.systems/api/interpreter',
  ];

  Future<List<Mosque>> loadUserMosques({
    required double refLat,
    required double refLng,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_userMosquesKey);
    if (raw == null || raw.isEmpty) return [];
    final list = jsonDecode(raw) as List<dynamic>;
    return list.map((e) {
      final m = e as Map<String, dynamic>;
      final lat = (m['latitude'] as num).toDouble();
      final lng = (m['longitude'] as num).toDouble();
      final d = LocationService.instance.distanceMeters(
        startLat: refLat,
        startLng: refLng,
        endLat: lat,
        endLng: lng,
      );
      return Mosque(
        name: m['name'] as String? ?? 'مسجد',
        latitude: lat,
        longitude: lng,
        distanceMeters: d,
        address: m['address'] as String?,
      );
    }).toList();
  }

  Future<void> addUserMosque({
    required String name,
    String? address,
  }) async {
    final loc = await LocationService.instance.getCurrentOrCachedLocation();
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_userMosquesKey);
    final list = raw == null || raw.isEmpty
        ? <dynamic>[]
        : (jsonDecode(raw) as List<dynamic>);

    list.add({
      'name': name.trim(),
      'latitude': loc.latitude,
      'longitude': loc.longitude,
      'distanceMeters': 0.0,
      'address': (address == null || address.trim().isEmpty)
          ? 'مُضاف بواسطتك'
          : 'مُضاف بواسطتك • ${address.trim()}',
    });

    await prefs.setString(_userMosquesKey, jsonEncode(list));
  }

  Future<MosquesResult> fetchNearbyMosques({int radiusMeters = 3000}) async {
    final loc = await LocationService.instance.getCurrentOrCachedLocation();
    final userMosques = await loadUserMosques(
      refLat: loc.latitude,
      refLng: loc.longitude,
    );

    final query = '''
[out:json][timeout:20];
(
  node["amenity"="place_of_worship"]["religion"="muslim"](around:$radiusMeters,${loc.latitude},${loc.longitude});
  way["amenity"="place_of_worship"]["religion"="muslim"](around:$radiusMeters,${loc.latitude},${loc.longitude});
);
out center 50;
''';

    http.Response? okResponse;
    Object? lastError;

    for (final endpoint in _endpoints) {
      try {
        final response = await http
            .post(
              Uri.parse(endpoint),
              headers: const {
                'User-Agent': 'SakinaApp/1.0 (Android; Flutter)',
                'Content-Type': 'application/x-www-form-urlencoded; charset=utf-8',
                'Accept': 'application/json',
              },
              body: {'data': query},
            )
            .timeout(const Duration(seconds: 20));
        if (response.statusCode == 200) {
          okResponse = response;
          break;
        }
        lastError = Exception('HTTP ${response.statusCode}');
      } catch (e) {
        lastError = e;
      }
    }

    try {
      if (okResponse == null) {
        throw lastError ?? Exception('تعذر الاتصال بخدمة الخرائط.');
      }

      final bodyText = utf8.decode(okResponse.bodyBytes);
      final decoded = jsonDecode(bodyText) as Map<String, dynamic>;
      final elements = (decoded['elements'] as List<dynamic>? ?? []);
      final mosques = <Mosque>[...userMosques];

      for (final raw in elements) {
        final map = raw as Map<String, dynamic>;
        final tags = (map['tags'] as Map<String, dynamic>? ?? {});
        final center = map['center'] as Map<String, dynamic>?;
        final lat = (map['lat'] ?? center?['lat']) as num?;
        final lng = (map['lon'] ?? center?['lon']) as num?;
        if (lat == null || lng == null) continue;

        final name = (tags['name:ar'] ?? tags['name'] ?? 'مسجد').toString();
        final distance = LocationService.instance.distanceMeters(
          startLat: loc.latitude,
          startLng: loc.longitude,
          endLat: lat.toDouble(),
          endLng: lng.toDouble(),
        );

        mosques.add(
          Mosque(
            name: name,
            latitude: lat.toDouble(),
            longitude: lng.toDouble(),
            distanceMeters: distance,
            address: tags['addr:street']?.toString(),
          ),
        );
      }

      mosques.sort((a, b) => a.distanceMeters.compareTo(b.distanceMeters));
      await _saveCache(mosques);

      return MosquesResult(
        mosques: mosques,
        radiusMeters: radiusMeters,
        isFallbackLocation: loc.isFallback,
      );
    } catch (_) {
      final cached = await _loadCache();
      final merged = <Mosque>[...userMosques, ...cached];
      if (merged.isNotEmpty) {
        merged.sort((a, b) => a.distanceMeters.compareTo(b.distanceMeters));
        return MosquesResult(
          mosques: merged,
          radiusMeters: radiusMeters,
          isFallbackLocation: loc.isFallback,
          fromCache: true,
        );
      }
      rethrow;
    }
  }

  Future<void> _saveCache(List<Mosque> mosques) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _cacheKey,
      jsonEncode(mosques.map((m) => m.toJson()).toList()),
    );
  }

  Future<List<Mosque>> _loadCache() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_cacheKey);
    if (raw == null || raw.isEmpty) return const [];
    final list = jsonDecode(raw) as List<dynamic>;
    return list
        .map((e) => Mosque.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> openInMaps(Mosque mosque) async {
    final uri = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=${mosque.latitude},${mosque.longitude}',
    );
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}
