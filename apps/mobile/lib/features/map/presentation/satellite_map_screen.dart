import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../../../core/api/api_client.dart';
import '../../../core/auth/auth_state.dart';

/// Satellite-only imagery basemap. The ArcGIS Location Platform API key is
/// supplied at build time and is never committed to source control.
const _arcgisApiKey = String.fromEnvironment('ARCGIS_API_KEY');
const _mokhaCenter = LatLng(13.3167, 43.25); // Approximate city-center camera only.

String get _satelliteStyle {
  final tileUrl = 'https://ibasemaps-api.arcgis.com/arcgis/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}?token=$_arcgisApiKey';
  return jsonEncode({
    'version': 8,
    'name': 'Go Green Power Satellite',
    'sources': {
      'satellite': {
        'type': 'raster',
        'tiles': [tileUrl],
        'tileSize': 256,
        'minzoom': 0,
        'maxzoom': 19,
        'attribution': 'Imagery: Esri, Maxar, Earthstar Geographics and GIS User Community',
      }
    },
    'layers': [
      {'id': 'satellite-imagery', 'type': 'raster', 'source': 'satellite', 'minzoom': 0, 'maxzoom': 22}
    ],
  });
}

class SatelliteMapScreen extends ConsumerStatefulWidget {
  const SatelliteMapScreen({super.key});

  @override
  ConsumerState<SatelliteMapScreen> createState() => _SatelliteMapScreenState();
}

class _SatelliteMapScreenState extends ConsumerState<SatelliteMapScreen> {
  MapLibreMapController? _controller;
  final TextEditingController _search = TextEditingController();
  final TextEditingController _transformer = TextEditingController();
  List<Map<String, dynamic>> _meters = [];
  List<Circle> _circles = [];
  List<Map<String, dynamic>> _visibleMeters = [];
  Map<String, dynamic>? _selected;
  bool _loading = false;
  bool _styleReady = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (_arcgisApiKey.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _loadMeters());
    }
  }

  Future<void> _loadMeters() async {
    if (_arcgisApiKey.isEmpty) return;
    setState(() { _loading = true; _error = null; });
    try {
      final response = await ref.read(apiClientProvider).dio.get(
        'map/meters',
        queryParameters: {
          // Initial Al Mokha view. Camera center is approximate; only server
          // supplied meter coordinates are ever drawn as operational points.
          'min_lat': 12.95, 'max_lat': 13.70,
          'min_lon': 42.95, 'max_lon': 43.65,
          'limit': 2000, 'offset': 0,
          if (_search.text.trim().isNotEmpty) 'q': _search.text.trim(),
          if (_transformer.text.trim().isNotEmpty) 'transformer': _transformer.text.trim(),
        },
      );
      final data = Map<String, dynamic>.from(response.data as Map);
      final rows = List<Map<String, dynamic>>.from(
        (data['items'] as List).map((e) => Map<String, dynamic>.from(e as Map)),
      );
      if (!mounted) return;
      setState(() => _meters = rows);
      await _renderMeters();
      if (data['has_more'] == true && mounted) {
        setState(() => _error = 'تم عرض أول ٢٠٠٠ عداد ضمن النطاق. ضيّق البحث أو استخدم المحول لتقليل النتائج.');
      }
    } on DioException catch (e) {
      if (mounted) setState(() => _error = e.response?.statusCode == 403
          ? 'ليس لديك صلاحية عرض مواقع العدادات.'
          : 'تعذر تحميل مواقع العدادات. تحقق من الاتصال ثم أعد المحاولة.');
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذر قراءة بيانات الخريطة.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _renderMeters() async {
    final map = _controller;
    if (map == null || !_styleReady) return;
    try {
      if (_circles.isNotEmpty) await map.removeCircles(_circles);
      final valid = _meters.where((m) {
        final lat = (m['latitude'] as num?)?.toDouble();
        final lon = (m['longitude'] as num?)?.toDouble();
        return lat != null && lon != null && lat >= -90 && lat <= 90 && lon >= -180 && lon <= 180;
      }).toList();
      _visibleMeters = valid;
      if (valid.isEmpty) { _circles = []; return; }
      _circles = await map.addCircles(valid.map((m) => CircleOptions(
        geometry: LatLng((m['latitude'] as num).toDouble(), (m['longitude'] as num).toDouble()),
        circleRadius: 6,
        circleColor: '#16A34A',
        circleStrokeColor: '#FFFFFF',
        circleStrokeWidth: 1.5,
        circleOpacity: 0.95,
      )).toList());
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذر رسم مواقع العدادات على الخريطة.');
    }
  }


  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
        child: Column(children: [
          Row(children: [
            Expanded(child: TextField(controller: _search, textInputAction: TextInputAction.search,
              onSubmitted: (_) => _loadMeters(), decoration: const InputDecoration(
                isDense: true, labelText: 'بحث برقم العداد أو المشترك أو الاسم', prefixIcon: Icon(Icons.search)))),
            const SizedBox(width: 8),
            IconButton.filledTonal(onPressed: _loading ? null : _loadMeters, icon: const Icon(Icons.filter_alt), tooltip: 'تطبيق البحث'),
          ]),
          const SizedBox(height: 6),
          Row(children: [
            Expanded(child: TextField(controller: _transformer, onSubmitted: (_) => _loadMeters(),
              decoration: const InputDecoration(isDense: true, labelText: 'رقم المحول (اختياري)', prefixIcon: Icon(Icons.electrical_services)))),
            const SizedBox(width: 8),
            Text('${_meters.length} عداد', style: Theme.of(context).textTheme.labelLarge),
          ]),
        ]),
      ),
      if (_loading) const LinearProgressIndicator(),
      if (_error != null) Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
      Expanded(child: _arcgisApiKey.isEmpty
        ? _configurationRequired(context)
        : Stack(children: [
            MapLibreMap(
              styleString: _satelliteStyle,
              initialCameraPosition: const CameraPosition(target: _mokhaCenter, zoom: 12),
              minMaxZoomPreference: const MinMaxZoomPreference(5, 19),
              compassEnabled: true,
              rotateGesturesEnabled: true,
              tiltGesturesEnabled: false,
              onMapCreated: (controller) { _controller = controller; },
              onStyleLoadedCallback: () { _styleReady = true; _renderMeters(); },
            ),
            Positioned(left: 10, bottom: 10, child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              color: Colors.black.withValues(alpha: 0.68),
              child: const Text('Imagery: Esri, Maxar, Earthstar Geographics, GIS User Community',
                style: TextStyle(color: Colors.white, fontSize: 9)),
            )),
            Positioned(left: 10, top: 10, child: FloatingActionButton.small(
              heroTag: 'refresh-satellite-map', onPressed: _loading ? null : _loadMeters,
              child: const Icon(Icons.refresh))),
            if (_selected != null) Positioned(right: 12, left: 12, bottom: 14,
              child: Card(child: ListTile(
                leading: const Icon(Icons.electric_meter),
                title: Text('العداد ${_selected!['meter_no'] ?? '—'}'),
                subtitle: Text('المشترك: ${_selected!['subscriber_no'] ?? '—'} • ${_selected!['subscriber_name'] ?? '—'}\nالمحول: ${_selected!['transformer'] ?? 'غير محدد'} • المنطقة: ${_selected!['neighborhood'] ?? 'غير محددة'}'),
                isThreeLine: true,
                trailing: IconButton(onPressed: () => setState(() => _selected = null), icon: const Icon(Icons.close)),
              ))),
          ])),
    ]),
  );

  Widget _configurationRequired(BuildContext context) => Center(child: Padding(
    padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [
      const Icon(Icons.satellite_alt, size: 54), const SizedBox(height: 12),
      const Text('خريطة الأقمار الصناعية جاهزة للربط', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
      const SizedBox(height: 8),
      const Text('يلزم إعداد مفتاح ArcGIS Location Platform قبل تحميل الصور الفضائية. لم يتم استخدام مصدر مجاني غير معتمد أو عرض خريطة شوارع بديلاً عن الصور الفضائية.', textAlign: TextAlign.center),
      const SizedBox(height: 12),
      SelectableText('flutter run --dart-define=ARCGIS_API_KEY=YOUR_KEY', textAlign: TextAlign.center,
        style: TextStyle(color: Theme.of(context).colorScheme.primary, fontFamily: 'monospace')),
    ]),
  ));

  @override
  void dispose() {
    _search.dispose();
    _transformer.dispose();
    super.dispose();
  }
}
