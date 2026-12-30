import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/radio_station.dart';
import '../../../core/theme/skift_theme.dart';
import '../../../shared/widgets/skift_luxury_switch.dart';
import '../../../shared/widgets/tyfs_icons.dart';

const String _kBroadcastMapBadgeSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <polygon points="12,2.2 20.5,7.1 20.5,16.9 12,21.8 3.5,16.9 3.5,7.1" fill="#D6DCE8" fill-opacity="0.16" stroke="#D6DCE8" stroke-width="1.65" stroke-linejoin="round"/>
  <path d="M8.6 9.4A4.8 4.8 0 0 0 8.6 14.6M15.4 9.4A4.8 4.8 0 0 1 15.4 14.6" stroke="#F1F4F9" stroke-width="1.55" stroke-linecap="round"/>
  <circle cx="12" cy="12" r="2.1" fill="#F1F4F9"/>
  <path d="M12 14.1V17.4" stroke="#D6DCE8" stroke-width="1.55" stroke-linecap="round"/>
</svg>
''';

enum RadioMapLens {
  density('Density'),
  rf('RF Reach'),
  stealth('Stealth');

  const RadioMapLens(this.label);
  final String label;
}

class _HexLod {
  const _HexLod(this.id, this.hexSizeWorld, this.label);
  final String id;
  final double hexSizeWorld;
  final String label;
}

class _HexBin {
  const _HexBin({
    required this.key,
    required this.q,
    required this.r,
    required this.wx,
    required this.wy,
    required this.lng,
    required this.lat,
    required this.label,
    required this.stations,
  });

  final String key;
  final int q;
  final int r;
  final double wx;
  final double wy;
  final double lng;
  final double lat;
  final String label;
  final List<RadioStation> stations;
}

class _PlacedBadge {
  const _PlacedBadge({
    required this.bin,
    required this.rect,
    required this.anchor,
  });

  final _HexBin bin;
  final Rect rect;
  final Offset anchor;
}

class _MapViewport {
  const _MapViewport(this.centerLng, this.centerLat, this.zoom);
  final double centerLng;
  final double centerLat;
  final double zoom;
}

/// Signal-Atlas Interactive Hexbin Broadcast Map ported and enhanced from
/// `.skift_web-reference-only/assets/js/radio-hexmap.js`:
/// - True axial honeycomb landmass tessellation (3-tier elevation shading)
/// - 2-ring coastal bathymetry shelf glow + crisp regional shoreline contours
/// - 3-tier neon broadcast hex cells (Cyan 1–3, Lilac Hub 4–11, Rose Mega 12+)
/// - Clickable smoked-glass City/Province telemetry badges with leader lines
/// - Pinch-to-zoom, pan, double-tap zoom, animated fly-to, Signal Lenses,
///   Layers popover, and floating Station Drawer.
class RadioHexMapCard extends StatefulWidget {
  const RadioHexMapCard({
    required this.stations,
    required this.countryCode,
    required this.activeStationKey,
    required this.isPlaying,
    required this.onTuneStation,
    required this.onToggleSave,
    required this.isStationSaved,
    super.key,
    this.fullHeight = false,
    this.onToggleFullMap,
  });

  final List<RadioStation> stations;
  final String countryCode;
  final String? activeStationKey;
  final bool isPlaying;
  final ValueChanged<RadioStation> onTuneStation;
  final ValueChanged<RadioStation> onToggleSave;
  final bool Function(RadioStation) isStationSaved;
  final bool fullHeight;
  final VoidCallback? onToggleFullMap;

  @override
  State<RadioHexMapCard> createState() => _RadioHexMapCardState();
}

class _RadioHexMapCardState extends State<RadioHexMapCard>
    with TickerProviderStateMixin {
  static const double _worldW = 1000.0;
  static const double _worldH = 500.0;
  static const double _sqrt3 = 1.7320508075688772;

  static const List<_HexLod> _lods = [
    _HexLod('w', 5.2, 'GLOBAL'),
    _HexLod('r', 2.4, 'CONTINENTAL'),
    _HexLod('l', 1.05, 'REGIONAL'),
    _HexLod('u', 0.56, 'METRO'),
  ];

  // Camera state in world coordinates (0..1000 x 0..500)
  late double _camWx;
  late double _camWy;
  late double _zoom;

  // Smooth fly-to animation
  late final AnimationController _flyCtrl;
  double _flyStartWx = 0;
  double _flyStartWy = 0;
  double _flyStartZoom = 1;
  double _flyEndWx = 0;
  double _flyEndWy = 0;
  double _flyEndZoom = 1;

  // Radar / RF pulse animation (runs only when playing or RF lens active)
  late final AnimationController _pulseCtrl;

  // Interactive gesture tracking (pan + pinch zoom)
  double _scaleStartZoom = 1.0;
  Offset _lastFocalPoint = Offset.zero;

  // Visual controls & layers
  RadioMapLens _lens = RadioMapLens.density;
  bool _collapsed = true;
  bool _showLayersPopover = false;
  bool _layerBadges = true;
  bool _layerCoast = true;
  bool _layerGrid = true;

  _HexBin? _selectedBin;
  List<_PlacedBadge> _lastPlacedBadges = const [];

  // Cached landmask & coastal shelf depth lookups per LOD
  final Map<String, bool> _landCache = {};
  final Map<String, int> _coastCache = {};

  static const Map<String, _MapViewport> _countryViewports = {
    'PH': _MapViewport(122.2, 12.6, 8.8),
    '': _MapViewport(16.0, 18.0, 1.15),
    'US': _MapViewport(-97.0, 38.5, 2.8),
    'GB': _MapViewport(-2.5, 54.3, 7.2),
    'JP': _MapViewport(138.0, 36.2, 6.2),
    'KR': _MapViewport(127.8, 36.2, 8.5),
    'DE': _MapViewport(10.4, 51.2, 7.0),
    'FR': _MapViewport(2.2, 46.6, 6.4),
    'AU': _MapViewport(134.0, -25.5, 2.8),
    'CA': _MapViewport(-98.0, 56.0, 2.1),
    'SG': _MapViewport(103.8, 1.35, 11.0),
    'ID': _MapViewport(116.0, -2.5, 3.5),
    'BR': _MapViewport(-52.0, -14.0, 2.6),
    'IN': _MapViewport(79.0, 21.5, 3.8),
    'IT': _MapViewport(12.6, 42.5, 6.4),
    'ES': _MapViewport(-3.7, 40.3, 6.4),
  };

  static const List<(String, double, double)> _cityCoords = [
    ('manila', 14.5995, 120.9842),
    ('quezon', 14.6760, 121.0437),
    ('makati', 14.5547, 121.0244),
    ('pasig', 14.5764, 121.0851),
    ('taguig', 14.5176, 121.0509),
    ('cebu', 10.3157, 123.8854),
    ('davao', 7.0731, 125.6128),
    ('cagayan de oro', 8.4542, 124.6319),
    ('cdo', 8.4542, 124.6319),
    ('baguio', 16.4023, 120.5960),
    ('iloilo', 10.7202, 122.5621),
    ('bacolod', 10.6765, 122.9509),
    ('zamboanga', 6.9214, 122.0790),
    ('general santos', 6.1164, 125.1716),
    ('gensan', 6.1164, 125.1716),
    ('tacloban', 11.2447, 125.0038),
    ('legazpi', 13.1391, 123.7438),
    ('naga', 13.6218, 123.1948),
    ('dagupan', 16.0433, 120.3333),
    ('pampanga', 15.0794, 120.6200),
    ('angeles', 15.1450, 120.5887),
    ('batangas', 13.7565, 121.0583),
    ('palawan', 9.7392, 118.7353),
    ('puerto princesa', 9.7392, 118.7353),
    ('laoag', 18.1987, 120.5936),
    ('tuguegarao', 17.6132, 121.7270),
    ('butuan', 8.9475, 125.5406),
    ('dumaguete', 9.3068, 123.3054),
    ('bohol', 9.8500, 124.1435),
    ('tagbilaran', 9.6500, 123.8500),
    ('london', 51.5074, -0.1278),
    ('paris', 48.8566, 2.3522),
    ('berlin', 52.5200, 13.4050),
    ('tokyo', 35.6762, 139.6503),
    ('osaka', 34.6937, 135.5023),
    ('seoul', 37.5665, 126.9780),
    ('new york', 40.7128, -74.0060),
    ('los angeles', 34.0522, -118.2437),
    ('chicago', 41.8781, -87.6298),
    ('sydney', -33.8688, 151.2093),
    ('melbourne', -37.8136, 144.9631),
    ('toronto', 43.6532, -79.3832),
    ('singapore', 1.3521, 103.8198),
    ('jakarta', -6.2088, 106.8456),
    ('mumbai', 19.0760, 72.8777),
    ('sao paulo', -23.5505, -46.6333),
    ('rome', 41.9028, 12.4964),
    ('madrid', 40.4168, -3.7038),
  ];

  static const Map<String, (String, double, double)> _countryCapitals = {
    'PH': ('Manila', 14.5995, 120.9842),
    'US': ('New York', 40.7128, -74.0060),
    'GB': ('London', 51.5074, -0.1278),
    'JP': ('Tokyo', 35.6762, 139.6503),
    'KR': ('Seoul', 37.5665, 126.9780),
    'DE': ('Berlin', 52.5200, 13.4050),
    'FR': ('Paris', 48.8566, 2.3522),
    'AU': ('Sydney', -33.8688, 151.2093),
    'CA': ('Toronto', 43.6532, -79.3832),
    'SG': ('Singapore', 1.3521, 103.8198),
    'ID': ('Jakarta', -6.2088, 106.8456),
    'BR': ('São Paulo', -23.5505, -46.6333),
    'IN': ('Mumbai', 19.0760, 72.8777),
    'IT': ('Rome', 41.9028, 12.4964),
    'ES': ('Madrid', 40.4168, -3.7038),
  };

  static (double, double) _projectWorld(double lng, double lat) {
    final wx = ((lng + 180.0) / 360.0) * _worldW;
    final wy = ((90.0 - lat) / 180.0) * _worldH;
    return (wx, wy);
  }

  static (double, double) _unprojectWorld(double wx, double wy) {
    final lng = (wx / _worldW) * 360.0 - 180.0;
    final lat = 90.0 - (wy / _worldH) * 180.0;
    return (lng, lat);
  }

  static (double, double) _hexToWorld(int q, int r, double hexSize) {
    final wx = hexSize * (_sqrt3 * q + (_sqrt3 / 2.0) * r);
    final wy = hexSize * (1.5 * r);
    return (wx, wy);
  }

  static (int, int) _worldToHex(double wx, double wy, double hexSize) {
    final fq = ((_sqrt3 / 3.0) * wx - (1.0 / 3.0) * wy) / hexSize;
    final fr = ((2.0 / 3.0) * wy) / hexSize;
    final fs = -fq - fr;
    var rq = fq.round();
    var rr = fr.round();
    final rs = fs.round();
    final dq = (rq - fq).abs();
    final dr = (rr - fr).abs();
    final ds = (rs - fs).abs();
    if (dq > dr && dq > ds) {
      rq = -rr - rs;
    } else if (dr > ds) {
      rr = -rq - rs;
    }
    return (rq, rr);
  }

  _HexLod get _activeLod {
    if (_zoom >= 11.5) return _lods[3];
    if (_zoom >= 5.2) return _lods[2];
    if (_zoom >= 2.2) return _lods[1];
    return _lods[0];
  }

  @override
  void initState() {
    super.initState();
    final vp = _viewportFor(widget.countryCode);
    final (wx, wy) = _projectWorld(vp.centerLng, vp.centerLat);
    _camWx = wx;
    _camWy = wy;
    _zoom = vp.zoom;

    _flyCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 460),
    )..addListener(() {
        final t = Curves.easeOutCubic.transform(_flyCtrl.value);
        setState(() {
          _camWx = _flyStartWx + (_flyEndWx - _flyStartWx) * t;
          _camWy = _flyStartWy + (_flyEndWy - _flyStartWy) * t;
          _zoom = _flyStartZoom + (_flyEndZoom - _flyStartZoom) * t;
        });
      });

    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    );
    _syncPulseAnimation();
  }

  void _syncPulseAnimation() {
    final shouldPulse = (!_collapsed || widget.fullHeight) &&
        (widget.isPlaying || _lens == RadioMapLens.rf);
    if (shouldPulse && !_pulseCtrl.isAnimating) {
      _pulseCtrl.repeat();
    } else if (!shouldPulse && _pulseCtrl.isAnimating) {
      _pulseCtrl.stop();
    }
  }

  void _flyToWorld(double targetWx, double targetWy, double targetZoom) {
    _flyStartWx = _camWx;
    _flyStartWy = _camWy;
    _flyStartZoom = _zoom;
    _flyEndWx = targetWx.clamp(0.0, _worldW);
    _flyEndWy = targetWy.clamp(25.0, _worldH - 25.0);
    _flyEndZoom = targetZoom.clamp(1.0, 18.0);
    _flyCtrl.forward(from: 0);
  }

  @override
  void didUpdateWidget(covariant RadioHexMapCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.countryCode != widget.countryCode) {
      final vp = _viewportFor(widget.countryCode);
      final (wx, wy) = _projectWorld(vp.centerLng, vp.centerLat);
      _selectedBin = null;
      _flyToWorld(wx, wy, vp.zoom);
    }
    if (oldWidget.isPlaying != widget.isPlaying ||
        oldWidget.fullHeight != widget.fullHeight) {
      _syncPulseAnimation();
    }
  }

  @override
  void dispose() {
    _flyCtrl.dispose();
    _pulseCtrl.dispose();
    super.dispose();
  }

  _MapViewport _viewportFor(String cc) =>
      _countryViewports[cc.toUpperCase()] ?? const _MapViewport(16.0, 18.0, 1.2);

  static bool _pointInRing(double lng, double lat, List<List<double>> poly) {
    var inside = false;
    for (var i = 0, j = poly.length - 1; i < poly.length; j = i++) {
      final xi = poly[i][0];
      final yi = poly[i][1];
      final xj = poly[j][0];
      final yj = poly[j][1];
      final intersect = ((yi > lat) != (yj > lat)) &&
          (lng < (xj - xi) * (lat - yi) / ((yj - yi) == 0 ? 1e-9 : (yj - yi)) + xi);
      if (intersect) inside = !inside;
    }
    return inside;
  }

  static bool _isPointInLand(double lng, double lat) {
    if (lat < -60 || lat > 83) return false;
    for (var i = 0; i < _kWorldLandPolygons.length; i++) {
      final bb = _kPolygonBounds[i];
      if (lng < bb[0] || lng > bb[1] || lat < bb[2] || lat > bb[3]) continue;
      if (_pointInRing(lng, lat, _kWorldLandPolygons[i])) return true;
    }
    return false;
  }

  bool _isHexLand(int q, int r, _HexLod lod) {
    final key = '${lod.id}:$q,$r';
    final cached = _landCache[key];
    if (cached != null) return cached;
    final (wx, wy) = _hexToWorld(q, r, lod.hexSizeWorld);
    if (wx < 0 || wx > _worldW || wy < 0 || wy > _worldH) {
      _landCache[key] = false;
      return false;
    }
    final (lng, lat) = _unprojectWorld(wx, wy);
    final hit = _isPointInLand(lng, lat);
    _landCache[key] = hit;
    return hit;
  }

  static const List<(int, int)> _hexDirs = [
    (1, 0),
    (1, -1),
    (0, -1),
    (-1, 0),
    (-1, 1),
    (0, 1),
  ];

  int _coastalDepth(int q, int r, _HexLod lod) {
    final key = '${lod.id}:$q,$r';
    final cached = _coastCache[key];
    if (cached != null) return cached;

    for (final (dq, dr) in _hexDirs) {
      if (_isHexLand(q + dq, r + dr, lod)) {
        _coastCache[key] = 1;
        return 1;
      }
    }
    for (final (dq1, dr1) in _hexDirs) {
      for (final (dq2, dr2) in _hexDirs) {
        if (_isHexLand(q + dq1 + dq2, r + dr1 + dr2, lod)) {
          _coastCache[key] = 2;
          return 2;
        }
      }
    }
    _coastCache[key] = 0;
    return 0;
  }

  (double, double, String)? _resolveStationCoords(RadioStation st) {
    final cc = st.countryCode.toUpperCase();
    if (st.lat != null && st.lng != null) {
      final lat = st.lat!.clamp(-72.0, 78.0);
      final lng = st.lng!.clamp(-180.0, 180.0);
      final isGenericPhCentroid =
          cc == 'PH' && (lat - 12.88).abs() < 0.08 && (lng - 121.77).abs() < 0.08;
      if (!isGenericPhCentroid) {
        final label = st.city.isNotEmpty
            ? st.city
            : (st.state.isNotEmpty ? st.state : st.country);
        return (lat, lng, label.isNotEmpty ? label : st.name);
      }
    }

    final haystack =
        '${st.name} ${st.city} ${st.state} ${st.tags.join(' ')}'.toLowerCase();
    for (final (key, lat, lng) in _cityCoords) {
      if (haystack.contains(key)) {
        final label = st.city.isNotEmpty
            ? st.city
            : key
                .split(' ')
                .map((w) => w.isEmpty ? '' : '${w[0].toUpperCase()}${w.substring(1)}')
                .join(' ');
        return (lat, lng, label);
      }
    }

    final cap = _countryCapitals[cc];
    if (cap != null) {
      final h = st.stableKey.hashCode;
      final dLat = ((h & 0xFF) / 255.0 - 0.5) * 0.35;
      final dLng = (((h >> 8) & 0xFF) / 255.0 - 0.5) * 0.35;
      return (cap.$2 + dLat, cap.$3 + dLng, cap.$1);
    }
    return null;
  }

  Map<String, _HexBin> _buildBins(_HexLod lod) {
    final grouped = <String, List<(RadioStation, String)>>{};
    final coordsMap = <String, (int, int)>{};

    for (final st in widget.stations) {
      final resolved = _resolveStationCoords(st);
      if (resolved == null) continue;
      final (lat, lng, label) = resolved;
      final (wx, wy) = _projectWorld(lng, lat);
      final (q, r) = _worldToHex(wx, wy, lod.hexSizeWorld);
      final key = '$q,$r';
      grouped.putIfAbsent(key, () => []).add((st, label));
      coordsMap[key] = (q, r);
    }

    final out = <String, _HexBin>{};
    for (final entry in grouped.entries) {
      final (q, r) = coordsMap[entry.key]!;
      final (wx, wy) = _hexToWorld(q, r, lod.hexSizeWorld);
      final (lng, lat) = _unprojectWorld(wx, wy);

      // Pick the most frequent city/province label in this hex bin
      final labelCounts = <String, int>{};
      for (final item in entry.value) {
        final clean = item.$2.trim();
        if (clean.isNotEmpty) {
          labelCounts[clean] = (labelCounts[clean] ?? 0) + 1;
        }
      }
      var bestLabel = entry.value.first.$2;
      var bestHits = 0;
      labelCounts.forEach((lbl, hits) {
        if (hits > bestHits) {
          bestHits = hits;
          bestLabel = lbl;
        }
      });

      out[entry.key] = _HexBin(
        key: entry.key,
        q: q,
        r: r,
        wx: wx,
        wy: wy,
        lng: lng,
        lat: lat,
        label: bestLabel,
        stations: entry.value.map((e) => e.$1).toList(),
      );
    }
    return out;
  }

  Offset _worldToScreen(double wx, double wy, Size size) {
    final pxPerWorld = (size.width / _worldW) * _zoom;
    return Offset(
      size.width * 0.5 + (wx - _camWx) * pxPerWorld,
      size.height * 0.5 + (wy - _camWy) * pxPerWorld,
    );
  }

  void _zoomBy(double factor) {
    HapticFeedback.selectionClick();
    _flyToWorld(_camWx, _camWy, (_zoom * factor).clamp(1.0, 18.0));
  }

  void _recenterCountry() {
    HapticFeedback.selectionClick();
    final vp = _viewportFor(widget.countryCode);
    final (wx, wy) = _projectWorld(vp.centerLng, vp.centerLat);
    setState(() => _selectedBin = null);
    _flyToWorld(wx, wy, vp.zoom);
  }

  void _resetWorld() {
    HapticFeedback.selectionClick();
    final (wx, wy) = _projectWorld(16.0, 18.0);
    setState(() => _selectedBin = null);
    _flyToWorld(wx, wy, 1.15);
  }

  void _flyToRandomHex(Map<String, _HexBin> bins) {
    if (bins.isEmpty) return;
    HapticFeedback.mediumImpact();
    final list = bins.values.toList();
    final chosen = list[math.Random().nextInt(list.length)];
    setState(() => _selectedBin = chosen);
    _flyToWorld(chosen.wx, chosen.wy, math.max(_zoom, 7.6));
    widget.onTuneStation(chosen.stations.first);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final lod = _activeLod;
    if (_collapsed && !widget.fullHeight) {
      void expand() {
        setState(() => _collapsed = false);
        _syncPulseAnimation();
      }

      return Material(
        key: const Key('radio_hexmap_section'),
        color: tokens.ink.withAlpha(18),
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onToggleFullMap ?? expand,
          child: Padding(
            padding: const EdgeInsets.only(left: 14, right: 4),
            child: Row(
              children: [
                SvgPicture.string(
                  _kBroadcastMapBadgeSvg,
                  key: const Key('broadcast_map_svg_icon'),
                  width: 24,
                  height: 24,
                  colorFilter: ColorFilter.mode(tokens.ink, BlendMode.srcIn),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Explore station map',
                    style: context.text.titleSmall?.copyWith(
                      color: tokens.ink,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Preview map',
                  onPressed: expand,
                  icon: Icon(Icons.expand_more_rounded, color: tokens.ink),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final bins = _buildBins(lod);
    final mapHeight = widget.fullHeight ? 420.0 : 272.0;

    const broadcastOrange = Color(0xFFD6DCE8);
    const broadcastCoral = Color(0xFFFB7185);
    final hairline = broadcastOrange.withAlpha(56);

    return Container(
      key: const Key('radio_hexmap_section'),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF101216), Color(0xFF07080B)],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: hairline,
          width: 0.85,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(110),
            blurRadius: 22,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Minimalist iOS-style Broadcast Map Header Bar
          Container(
            padding: const EdgeInsets.fromLTRB(13, 10, 11, 10),
            decoration: BoxDecoration(
              color: const Color(0xFF0E1014),
              borderRadius: BorderRadius.vertical(
                top: const Radius.circular(19),
                bottom: _collapsed && !widget.fullHeight
                    ? const Radius.circular(19)
                    : Radius.zero,
              ),
              border: Border(
                bottom: BorderSide(
                  color: hairline,
                  width: 0.7,
                ),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SvgPicture.string(
                            _kBroadcastMapBadgeSvg,
                            key: const Key('broadcast_map_svg_icon'),
                            width: 14,
                            height: 14,
                            colorFilter: const ColorFilter.mode(
                              broadcastOrange,
                              BlendMode.srcIn,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              'Broadcast Map',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.titleSmall?.copyWith(
                                color: const Color(0xFFF5F6F8),
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.2,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        bins.isEmpty
                            ? 'Scanning frequencies…'
                            : '${widget.stations.length} stations · ${bins.length} hubs',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodySmall?.copyWith(
                          color: const Color(0xFF8E9096),
                          fontSize: 10.6,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                _AtlasToolbarBtn(
                  key: const Key('radio_hex_random_btn'),
                  label: 'Random',
                  icon: Icons.shuffle_rounded,
                  accent: broadcastCoral,
                  highlighted: true,
                  onTap: () => _flyToRandomHex(bins),
                ),
                if (widget.onToggleFullMap != null) ...[
                  const SizedBox(width: 5),
                  _AtlasToolbarBtn(
                    label: widget.fullHeight ? 'Compact' : 'Full',
                    accent: broadcastOrange,
                    highlighted: false,
                    onTap: widget.onToggleFullMap!,
                  ),
                ],
                if (!widget.fullHeight) ...[
                  const SizedBox(width: 5),
                  _AtlasToolbarBtn(
                    label: 'Hide',
                    accent: broadcastOrange,
                    highlighted: false,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _collapsed = true);
                      _syncPulseAnimation();
                    },
                  ),
                ],
              ],
            ),
          ),

          if (!_collapsed || widget.fullHeight)
            ClipRRect(
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(19),
              ),
              child: SizedBox(
                height: mapHeight,
                width: double.infinity,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final size = Size(
                      constraints.maxWidth,
                      constraints.maxHeight,
                    );
                    return Stack(
                      children: [
                        // Main Interactive Signal-Atlas Hexbin Canvas
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onDoubleTap: () => _zoomBy(1.55),
                          onScaleStart: (details) {
                            _flyCtrl.stop();
                            _scaleStartZoom = _zoom;
                            _lastFocalPoint = details.localFocalPoint;
                          },
                          onScaleUpdate: (details) {
                            final delta =
                                details.localFocalPoint - _lastFocalPoint;
                            _lastFocalPoint = details.localFocalPoint;
                            final pxPerWorld = (size.width / _worldW) * _zoom;
                            setState(() {
                              _camWx = (_camWx - delta.dx / pxPerWorld)
                                  .clamp(0.0, _worldW);
                              _camWy = (_camWy - delta.dy / pxPerWorld)
                                  .clamp(25.0, _worldH - 25.0);
                              if ((details.scale - 1.0).abs() > 0.005) {
                                _zoom = (_scaleStartZoom * details.scale)
                                    .clamp(1.0, 18.0);
                              }
                            });
                          },
                          onTapUp: (d) {
                            if (_showLayersPopover) {
                              setState(() => _showLayersPopover = false);
                              return;
                            }
                            // 1. Check clickable City/Province badges first
                            for (final placed in _lastPlacedBadges) {
                              if (placed.rect.inflate(4).contains(d.localPosition)) {
                                HapticFeedback.selectionClick();
                                setState(() => _selectedBin = placed.bin);
                                return;
                              }
                            }
                            // 2. Otherwise hit-test active glowing hex cells
                            _HexBin? hit;
                            var bestDist = 28.0;
                            for (final bin in bins.values) {
                              final pt = _worldToScreen(bin.wx, bin.wy, size);
                              final dist = (pt - d.localPosition).distance;
                              if (dist < bestDist) {
                                bestDist = dist;
                                hit = bin;
                              }
                            }
                            HapticFeedback.selectionClick();
                            setState(() => _selectedBin = hit);
                          },
                          child: AnimatedBuilder(
                            animation: _pulseCtrl,
                            builder: (context, _) {
                              return CustomPaint(
                                size: size,
                                painter: _SignalAtlasHexPainter(
                                  lod: lod,
                                  bins: bins,
                                  camWx: _camWx,
                                  camWy: _camWy,
                                  zoom: _zoom,
                                  lens: _lens,
                                  pulse: _pulseCtrl.value,
                                  accent: tokens.accent,
                                  activeStationKey: widget.activeStationKey,
                                  selectedBinKey: _selectedBin?.key,
                                  showBadges: _layerBadges,
                                  showCoast: _layerCoast,
                                  showGrid: _layerGrid,
                                  isHexLand: (q, r) => _isHexLand(q, r, lod),
                                  coastalDepth: (q, r) =>
                                      _coastalDepth(q, r, lod),
                                  onBadgesPlaced: (list) {
                                    _lastPlacedBadges = list;
                                  },
                                ),
                              );
                            },
                          ),
                        ),

                        // Top-Left Zoom & Detail Tier Pill (iOS frosted capsule)
                        Positioned(
                          top: 10,
                          left: 10,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4.5,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xDC111317),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: Colors.white.withAlpha(24),
                                width: 0.7,
                              ),
                            ),
                            child: Text(
                              '${_zoom.toStringAsFixed(1)}× · ${lod.label}',
                              style: SkiftTheme.mono(
                                color: const Color(0xFFF0F2F5),
                                size: 8.8,
                                weight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),

                        // Bottom-Left Unified iOS Maps Floating Zoom Capsule
                        Positioned(
                          bottom: 10,
                          left: 10,
                          child: Container(
                            height: 28,
                            decoration: BoxDecoration(
                              color: const Color(0xE0111317),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: Colors.white.withAlpha(24),
                                width: 0.7,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _HudSquareBtn(
                                  icon: Icons.add_rounded,
                                  onTap: () => _zoomBy(1.5),
                                ),
                                VerticalDivider(
                                  width: 1,
                                  indent: 5,
                                  endIndent: 5,
                                  color: Colors.white.withAlpha(20),
                                ),
                                _HudSquareBtn(
                                  icon: Icons.remove_rounded,
                                  onTap: () => _zoomBy(0.68),
                                ),
                                VerticalDivider(
                                  width: 1,
                                  indent: 5,
                                  endIndent: 5,
                                  color: Colors.white.withAlpha(20),
                                ),
                                _HudSquareBtn(
                                  icon: Icons.my_location_rounded,
                                  iconSize: 12.5,
                                  onTap: _recenterCountry,
                                ),
                                VerticalDivider(
                                  width: 1,
                                  indent: 5,
                                  endIndent: 5,
                                  color: Colors.white.withAlpha(20),
                                ),
                                _HudSquareBtn(
                                  label: 'ALL',
                                  onTap: _resetWorld,
                                ),
                              ],
                            ),
                          ),
                        ),

                        // Bottom-Right Signal Lenses Capsule + iOS Layers Pill
                        Positioned(
                          bottom: 10,
                          right: 10,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                height: 28,
                                padding: const EdgeInsets.all(2.5),
                                decoration: BoxDecoration(
                                  color: const Color(0xE0111317),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: Colors.white.withAlpha(24),
                                    width: 0.7,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: RadioMapLens.values.map((lens) {
                                    final active = _lens == lens;
                                    final lensAccent = switch (lens) {
                                      RadioMapLens.density => broadcastOrange,
                                      RadioMapLens.rf => broadcastCoral,
                                      RadioMapLens.stealth =>
                                        const Color(0xFFA78BFA),
                                    };
                                    return GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () {
                                        HapticFeedback.selectionClick();
                                        setState(() => _lens = lens);
                                        _syncPulseAnimation();
                                      },
                                      child: AnimatedContainer(
                                        duration:
                                            const Duration(milliseconds: 160),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7.5,
                                          vertical: 3.5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: active
                                              ? lensAccent.withAlpha(46)
                                              : Colors.transparent,
                                          borderRadius:
                                              BorderRadius.circular(11),
                                          border: active
                                              ? Border.all(
                                                  color: lensAccent
                                                      .withAlpha(135),
                                                  width: 0.65,
                                                )
                                              : null,
                                        ),
                                        child: Text(
                                          lens.label,
                                          style: context.text.labelSmall
                                              ?.copyWith(
                                            color: active
                                                ? lensAccent
                                                : const Color(0xFF8E9096),
                                            fontSize: 9.2,
                                            fontWeight: active
                                                ? FontWeight.w700
                                                : FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ),
                              const SizedBox(width: 5),
                              GestureDetector(
                                key: const Key('radio_hex_layers_btn'),
                                behavior: HitTestBehavior.opaque,
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  setState(
                                    () => _showLayersPopover =
                                        !_showLayersPopover,
                                  );
                                },
                                child: Container(
                                  height: 28,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _showLayersPopover
                                        ? Colors.white.withAlpha(24)
                                        : const Color(0xE0111317),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: _showLayersPopover
                                          ? Colors.white.withAlpha(90)
                                          : Colors.white.withAlpha(24),
                                      width: 0.7,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.layers_outlined,
                                        size: 12.5,
                                        color: _showLayersPopover
                                            ? broadcastOrange
                                            : const Color(0xFFF0F2F5),
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        'Layers',
                                        style:
                                            context.text.labelSmall?.copyWith(
                                          color: _showLayersPopover
                                              ? broadcastOrange
                                              : const Color(0xFFF0F2F5),
                                          fontSize: 9.2,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        // Layers & Legend Popover (iOS obsidian frosted card)
                        if (_showLayersPopover)
                          Positioned(
                            bottom: 44,
                            right: 10,
                            child: Container(
                              width: 200,
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: const Color(0xF5101216),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: Colors.white.withAlpha(26),
                                  width: 0.8,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withAlpha(150),
                                    blurRadius: 22,
                                    offset: const Offset(0, 8),
                                  ),
                                ],
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'MAP LAYERS',
                                    style: SkiftTheme.mono(
                                      color: const Color(0xFF8E9096),
                                      size: 8.8,
                                      weight: FontWeight.w800,
                                      letterSpacing: 0.8,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  _LayerSwitchRow(
                                    label: 'City Badges',
                                    value: _layerBadges,
                                    onTap: () => setState(
                                      () => _layerBadges = !_layerBadges,
                                    ),
                                  ),
                                  _LayerSwitchRow(
                                    label: 'Coastal Glow',
                                    value: _layerCoast,
                                    onTap: () => setState(
                                      () => _layerCoast = !_layerCoast,
                                    ),
                                  ),
                                  _LayerSwitchRow(
                                    label: 'Grid & Seas',
                                    value: _layerGrid,
                                    onTap: () => setState(
                                      () => _layerGrid = !_layerGrid,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Divider(
                                    height: 1,
                                    color: Colors.white.withAlpha(20),
                                  ),
                                  const SizedBox(height: 7),
                                  const Wrap(
                                    spacing: 8,
                                    runSpacing: 4,
                                    children: [
                                      _LegendDot(
                                        color: Color(0xFFD6DCE8),
                                        label: '1–3',
                                      ),
                                      _LegendDot(
                                        color: Color(0xFFE879F9),
                                        label: '4–11 Hub',
                                      ),
                                      _LegendDot(
                                        color: Color(0xFFFF6B8A),
                                        label: '12+ Mega',
                                      ),
                                      _LegendDot(
                                        color: Color(0xFF4ADE80),
                                        label: 'On Air',
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),

                        // Floating Station Drawer when a hex or badge is tapped
                        if (_selectedBin != null)
                          Positioned(
                            top: 10,
                            left: 10,
                            right: 10,
                            child: Container(
                              key: const Key('radio_hex_station_drawer'),
                              constraints: const BoxConstraints(maxHeight: 162),
                              padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
                              decoration: BoxDecoration(
                                color: const Color(0xF5101216),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: Colors.white.withAlpha(28),
                                  width: 0.8,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withAlpha(155),
                                    blurRadius: 20,
                                    offset: const Offset(0, 6),
                                  ),
                                ],
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Row(
                                    children: [
                                      const Icon(
                                        Icons.cell_tower_rounded,
                                        size: 13.5,
                                        color: broadcastOrange,
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          '${_selectedBin!.label} · ${_selectedBin!.stations.length} station${_selectedBin!.stations.length == 1 ? '' : 's'}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: context.text.labelMedium
                                              ?.copyWith(
                                            color: const Color(0xFFF5F6F8),
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w700,
                                            letterSpacing: -0.1,
                                          ),
                                        ),
                                      ),
                                      GestureDetector(
                                        behavior: HitTestBehavior.opaque,
                                        onTap: () => setState(
                                          () => _selectedBin = null,
                                        ),
                                        child: const Padding(
                                          padding: EdgeInsets.all(4),
                                          child: TyfsIcon(
                                            TyfsIconGlyph.close,
                                            size: 13,
                                            color: Colors.white70,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Flexible(
                                    child: ListView.separated(
                                      shrinkWrap: true,
                                      itemCount: _selectedBin!.stations.length,
                                      separatorBuilder: (_, __) => Divider(
                                        height: 1,
                                        color: Colors.white.withAlpha(18),
                                      ),
                                      itemBuilder: (ctx, i) {
                                        final st = _selectedBin!.stations[i];
                                        final isOnAir =
                                            widget.activeStationKey ==
                                                st.stableKey;
                                        final saved = widget.isStationSaved(st);
                                        return Padding(
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 5,
                                          ),
                                          child: Row(
                                            children: [
                                              Expanded(
                                                child: GestureDetector(
                                                  behavior:
                                                      HitTestBehavior.opaque,
                                                  onTap: () =>
                                                      widget.onTuneStation(st),
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Text(
                                                        st.name,
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: const TextStyle(
                                                          color: Colors.white,
                                                          fontSize: 12,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                        ),
                                                      ),
                                                      Text(
                                                        st.techSpec,
                                                        style: SkiftTheme.mono(
                                                          color: isOnAir
                                                              ? const Color(
                                                                  0xFF4ADE80,
                                                                )
                                                              : Colors.white54,
                                                          size: 8.6,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                              GestureDetector(
                                                behavior:
                                                    HitTestBehavior.opaque,
                                                onTap: () =>
                                                    widget.onToggleSave(st),
                                                child: Padding(
                                                  padding:
                                                      const EdgeInsets.all(4),
                                                  child: TyfsIcon(
                                                    saved
                                                        ? TyfsIconGlyph
                                                            .heartFilled
                                                        : TyfsIconGlyph.heart,
                                                    size: 14,
                                                    color: saved
                                                        ? SkiftPalette.coralRed
                                                        : Colors.white54,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 4),
                                              GestureDetector(
                                                behavior:
                                                    HitTestBehavior.opaque,
                                                onTap: () =>
                                                    widget.onTuneStation(st),
                                                child: Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                    horizontal: 8,
                                                    vertical: 4,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: isOnAir
                                                        ? const Color(
                                                            0xFF4ADE80,
                                                          )
                                                        : tokens.accent,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                      6,
                                                    ),
                                                  ),
                                                  child: Text(
                                                    isOnAir ? 'LIVE' : 'TUNE',
                                                    style: SkiftTheme.mono(
                                                      color: const Color(
                                                        0xFF090D14,
                                                      ),
                                                      size: 8.5,
                                                      weight: FontWeight.w800,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _AtlasToolbarBtn extends StatelessWidget {
  const _AtlasToolbarBtn({
    required this.label,
    required this.accent,
    required this.highlighted,
    required this.onTap,
    this.icon,
    super.key,
  });

  final String label;
  final IconData? icon;
  final Color accent;
  final bool highlighted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final itemColor = highlighted ? accent : const Color(0xFFE8EAEF);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: icon != null ? 8 : 9,
          vertical: 4.5,
        ),
        decoration: BoxDecoration(
          color: highlighted
              ? accent.withAlpha(26)
              : const Color(0xFF151618),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: highlighted
                ? accent.withAlpha(135)
                : Colors.white.withAlpha(22),
            width: 0.75,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 12, color: itemColor),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: context.text.labelMedium?.copyWith(
                color: itemColor,
                fontSize: 10.2,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HudSquareBtn extends StatelessWidget {
  const _HudSquareBtn({
    required this.onTap,
    this.label,
    this.icon,
    this.iconSize = 14.5,
  });

  final String? label;
  final IconData? icon;
  final double iconSize;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox(
        height: 28,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: label != null ? 8 : 7),
          child: Center(
            child: icon != null
                ? Icon(
                    icon,
                    size: iconSize,
                    color: const Color(0xFFF0F2F5),
                  )
                : Text(
                    label ?? '',
                    style: SkiftTheme.mono(
                      color: const Color(0xFFF0F2F5),
                      size: 8.8,
                      weight: FontWeight.w700,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class _LayerSwitchRow extends StatelessWidget {
  const _LayerSwitchRow({
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final bool value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  color: Color(0xFFE8EAEF),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            SkiftLuxurySwitch(
              value: value,
              compact: true,
              activeColor: const Color(0xFF34D058),
              semanticsLabel: label,
              onChanged: (_) {
                HapticFeedback.selectionClick();
                onTap();
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: SkiftTheme.mono(
            color: const Color(0xFF9FB0C9),
            size: 8.2,
            weight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _SignalAtlasHexPainter extends CustomPainter {
  const _SignalAtlasHexPainter({
    required this.lod,
    required this.bins,
    required this.camWx,
    required this.camWy,
    required this.zoom,
    required this.lens,
    required this.pulse,
    required this.accent,
    required this.activeStationKey,
    required this.selectedBinKey,
    required this.showBadges,
    required this.showCoast,
    required this.showGrid,
    required this.isHexLand,
    required this.coastalDepth,
    required this.onBadgesPlaced,
  });

  static const double _worldW = 1000.0;
  static const double _worldH = 500.0;
  static const double _sqrt3 = 1.7320508075688772;

  final _HexLod lod;
  final Map<String, _HexBin> bins;
  final double camWx;
  final double camWy;
  final double zoom;
  final RadioMapLens lens;
  final double pulse;
  final Color accent;
  final String? activeStationKey;
  final String? selectedBinKey;
  final bool showBadges;
  final bool showCoast;
  final bool showGrid;
  final bool Function(int q, int r) isHexLand;
  final int Function(int q, int r) coastalDepth;
  final void Function(List<_PlacedBadge>) onBadgesPlaced;

  Offset _worldToScreen(double wx, double wy, Size size) {
    final pxPerWorld = (size.width / _worldW) * zoom;
    return Offset(
      size.width * 0.5 + (wx - camWx) * pxPerWorld,
      size.height * 0.5 + (wy - camWy) * pxPerWorld,
    );
  }

  (double, double) _screenToWorld(double sx, double sy, Size size) {
    final pxPerWorld = (size.width / _worldW) * zoom;
    return (
      camWx + (sx - size.width * 0.5) / pxPerWorld,
      camWy + (sy - size.height * 0.5) / pxPerWorld,
    );
  }

  static void _appendPointyHex(Path path, Offset c, double radius) {
    for (var i = 0; i < 6; i++) {
      final a = (math.pi / 3.0) * i - math.pi / 6.0;
      final x = c.dx + math.cos(a) * radius;
      final y = c.dy + math.sin(a) * radius;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();
  }

  static double _terrainElevation(double lng, double lat) {
    final v = math.sin(lng * 0.31) * math.cos(lat * 0.27) +
        0.5 * math.sin((lng + lat) * 0.63);
    return ((v + 1.5) / 3.0).clamp(0.0, 1.0);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final isStealth = lens == RadioMapLens.stealth;
    final isRf = lens == RadioMapLens.rf;
    final pxPerWorld = (size.width / _worldW) * zoom;
    final drawR = (lod.hexSizeWorld * pxPerWorld * 0.94).clamp(2.2, 22.0);

    // 1. Deep Oceanic / Signal-Atlas Backdrop
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isStealth
              ? const [Color(0xFF0A090C), Color(0xFF121016)]
              : (isRf
                  ? const [Color(0xFF1D120B), Color(0xFF100B08)]
                  : const [Color(0xFF1B120C), Color(0xFF0E0B09)]),
        ).createShader(rect),
    );

    // Soft atmospheric bathymetry spotlight in the viewport center
    if (!isStealth) {
      canvas.drawRect(
        rect,
        Paint()
          ..shader = RadialGradient(
            center: Alignment.center,
            radius: 0.9,
            colors: [
              const Color(0xFFD6DCE8).withAlpha(24),
              Colors.transparent,
            ],
          ).createShader(rect),
      );
    }

    // Visible world bounds with small margin
    final (minWX, minWY) = _screenToWorld(-24, -24, size);
    final (maxWX, maxWY) = _screenToWorld(size.width + 24, size.height + 24, size);

    // 2. Coordinate Graticule & Cartographic Sea Labels
    if (showGrid) {
      final gridStep = zoom >= 5.5 ? 2.0 : (zoom >= 2.2 ? 10.0 : 30.0);
      final gridPaint = Paint()
        ..color = Colors.white.withAlpha(isStealth ? 9 : 14)
        ..strokeWidth = 0.55;
      for (var lng = -180.0; lng <= 180.0; lng += gridStep) {
        final wx = ((lng + 180.0) / 360.0) * _worldW;
        if (wx < minWX || wx > maxWX) continue;
        final sx = _worldToScreen(wx, camWy, size).dx;
        canvas.drawLine(Offset(sx, 0), Offset(sx, size.height), gridPaint);
      }
      for (var lat = -60.0; lat <= 75.0; lat += gridStep) {
        final wy = ((90.0 - lat) / 180.0) * _worldH;
        if (wy < minWY || wy > maxWY) continue;
        final sy = _worldToScreen(camWx, wy, size).dy;
        canvas.drawLine(Offset(0, sy), Offset(size.width, sy), gridPaint);
      }

      // Subtle sea & ocean cartographic watermarks
      for (final (name, lng, lat, minZoom) in _kSeaLabels) {
        if (zoom < minZoom) continue;
        final wx = ((lng + 180.0) / 360.0) * _worldW;
        final wy = ((90.0 - lat) / 180.0) * _worldH;
        if (wx < minWX || wx > maxWX || wy < minWY || wy > maxWY) continue;
        final pt = _worldToScreen(wx, wy, size);
        final tp = TextPainter(
          text: TextSpan(
            text: name,
            style: TextStyle(
              color: const Color(0xFFCBD5E1).withAlpha(isStealth ? 20 : 32),
              fontSize: 8.2,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.8,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(pt.dx - tp.width / 2, pt.dy - tp.height / 2));
      }
    }

    // 3. Axial Hexagonal Tessellation Grid: Coastal Bathymetry + 3-Tier Land Hexes
    final s = lod.hexSizeWorld;
    final rMin = (minWY / (1.5 * s)).floor() - 1;
    final rMax = (maxWY / (1.5 * s)).ceil() + 1;

    final coastRing2 = Path();
    final coastRing1 = Path();
    final landPaths = [Path(), Path(), Path()];
    var hasCoast2 = false;
    var hasCoast1 = false;
    final hasLand = [false, false, false];

    // Safety cap to keep frame time ultra-smooth even on extreme aspect ratios
    final totalRows = (rMax - rMin).clamp(1, 220);
    if (totalRows <= 180) {
      for (var r = rMin; r <= rMax; r++) {
        final qMin = (minWX / (s * _sqrt3) - r / 2.0).floor() - 1;
        final qMax = (maxWX / (s * _sqrt3) - r / 2.0).ceil() + 1;
        for (var q = qMin; q <= qMax; q++) {
          final wx = s * (_sqrt3 * q + (_sqrt3 / 2.0) * r);
          final wy = s * (1.5 * r);
          if (wx < 0 || wx > _worldW || wy < 0 || wy > _worldH) continue;
          final key = '$q,$r';
          final land = isHexLand(q, r);
          if (land) {
            if (bins.containsKey(key)) continue;
            final pt = _worldToScreen(wx, wy, size);
            final lng = (wx / _worldW) * 360.0 - 180.0;
            final lat = 90.0 - (wy / _worldH) * 180.0;
            final elev = _terrainElevation(lng, lat);
            final bucket = elev > 0.66 ? 2 : (elev > 0.40 ? 1 : 0);
            _appendPointyHex(landPaths[bucket], pt, drawR);
            hasLand[bucket] = true;
          } else if (showCoast && !isStealth) {
            final depth = coastalDepth(q, r);
            if (depth == 1) {
              _appendPointyHex(
                coastRing1,
                _worldToScreen(wx, wy, size),
                drawR * 1.04,
              );
              hasCoast1 = true;
            } else if (depth == 2) {
              _appendPointyHex(
                coastRing2,
                _worldToScreen(wx, wy, size),
                drawR * 1.05,
              );
              hasCoast2 = true;
            }
          }
        }
      }
    }

    // Draw 2-ring coastal bathymetry shelf shimmer
    if (hasCoast2) {
      canvas.drawPath(
        coastRing2,
        Paint()..color = const Color(0xFF334155).withAlpha(28),
      );
    }
    if (hasCoast1) {
      canvas.drawPath(
        coastRing1,
        Paint()..color = const Color(0xFF64748B).withAlpha(42),
      );
    }

    // Draw 3 elevation-shaded land hex buckets
    final landColors = isStealth
        ? const [Color(0xFF121418), Color(0xFF171A20), Color(0xFF1D2129)]
        : const [Color(0xFF14171D), Color(0xFF1B2028), Color(0xFF232934)];
    final landStrokePaint = Paint()
      ..color = isStealth
          ? const Color(0xFF475569).withAlpha(56)
          : const Color(0xFF94A3B8).withAlpha(64)
      ..style = PaintingStyle.stroke
      ..strokeWidth = (drawR * 0.11).clamp(0.45, 0.95);

    for (var b = 0; b < 3; b++) {
      if (!hasLand[b]) continue;
      canvas.drawPath(landPaths[b], Paint()..color = landColors[b]);
      canvas.drawPath(landPaths[b], landStrokePaint);
    }

    // 3b. Crisp luminous shoreline contour lines when zoomed into Regional/Metro
    if (zoom >= 5.0 && !isStealth) {
      final shorePaint = Paint()
        ..color = const Color(0xFFCBD5E1).withAlpha(54)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.85;
      for (final poly in _kWorldLandPolygons) {
        if (poly.length < 3) continue;
        final path = Path();
        var anyVisible = false;
        for (var i = 0; i < poly.length; i++) {
          final wx = ((poly[i][0] + 180.0) / 360.0) * _worldW;
          final wy = ((90.0 - poly[i][1]) / 180.0) * _worldH;
          if (wx >= minWX && wx <= maxWX && wy >= minWY && wy <= maxWY) {
            anyVisible = true;
          }
          final pt = _worldToScreen(wx, wy, size);
          if (i == 0) {
            path.moveTo(pt.dx, pt.dy);
          } else {
            path.lineTo(pt.dx, pt.dy);
          }
        }
        if (anyVisible) {
          path.close();
          canvas.drawPath(path, shorePaint);
        }
      }
    }

    // 4. RF Reach Propagation Contours (when RF lens active)
    if (isRf) {
      for (final bin in bins.values) {
        if (bin.wx < minWX || bin.wx > maxWX || bin.wy < minWY || bin.wy > maxWY) {
          continue;
        }
        final pt = _worldToScreen(bin.wx, bin.wy, size);
        final count = bin.stations.length;
        final reachBase = (drawR * (count >= 12 ? 4.4 : count >= 4 ? 3.4 : 2.6))
            .clamp(16.0, 68.0);
        for (var k = 0; k < 2; k++) {
          final phase = (pulse + k * 0.5) % 1.0;
          final rRing = reachBase * (0.4 + 0.85 * phase);
          canvas.drawCircle(
            pt,
            rRing,
            Paint()
              ..color = const Color(0xFFD6DCE8)
                  .withAlpha(((1.0 - phase) * 95).round())
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.1,
          );
        }
      }
    }

    // 5 & 6. Ambient Neon Bloom + Multi-Tier Active Broadcast Hex Cells
    _HexBin? playingBin;
    for (final bin in bins.values) {
      if (bin.wx < minWX || bin.wx > maxWX || bin.wy < minWY || bin.wy > maxWY) {
        continue;
      }
      final pt = _worldToScreen(bin.wx, bin.wy, size);
      final count = bin.stations.length;
      final isLive = activeStationKey != null &&
          bin.stations.any((st) => st.stableKey == activeStationKey);
      final isSelected = selectedBinKey == bin.key;
      if (isLive) playingBin = bin;

      final tier = count >= 12 ? 2 : (count >= 4 ? 1 : 0);

      // Ambient radial neon bloom
      final bloomR = math.max(
        drawR * (tier == 2 ? 4.4 : tier == 1 ? 3.5 : 2.8),
        tier == 2 ? 24.0 : 15.0,
      );
      final bloomColor = isLive
          ? const Color(0xFF4ADE80)
          : (tier == 2
              ? const Color(0xFFE2E8F0)
              : (tier == 1
                  ? const Color(0xFFCBD5E1)
                  : const Color(0xFF94A3B8)));
      canvas.drawCircle(
        pt,
        bloomR,
        Paint()
          ..shader = RadialGradient(
            colors: [
              bloomColor.withAlpha(isLive ? 140 : 115),
              bloomColor.withAlpha(32),
              Colors.transparent,
            ],
            stops: const [0.0, 0.48, 1.0],
          ).createShader(Rect.fromCircle(center: pt, radius: bloomR)),
      );

      // Active faceted gradient hexagon
      final rScaled = math.max(
        5.5,
        drawR * (isSelected || isLive ? 1.24 : 1.08),
      );
      final hex = Path();
      _appendPointyHex(hex, pt, rScaled);

      final gradColors = isLive
          ? const [Color(0xFF86EFAC), Color(0xFF22C55E)]
          : (tier == 2
              ? const [Color(0xFFF8FAFC), Color(0xFFCBD5E1)]
              : (tier == 1
                  ? const [Color(0xFFE2E8F0), Color(0xFF94A3B8)]
                  : const [Color(0xFFCBD5E1), Color(0xFF64748B)]));
      final strokeColor = isSelected
          ? Colors.white
          : (isLive
              ? const Color(0xFFDCFCE7)
              : (tier == 2
                  ? const Color(0xFFFFFFFF)
                  : (tier == 1
                      ? const Color(0xFFE2E8F0)
                      : const Color(0xFFCBD5E1))));

      canvas.drawPath(
        hex,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: gradColors,
          ).createShader(Rect.fromCircle(center: pt, radius: rScaled)),
      );
      canvas.drawPath(
        hex,
        Paint()
          ..color = strokeColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = isSelected || isLive ? 1.6 : 1.0,
      );

      // Crisp inline count when City Badges are toggled off
      if (!showBadges && count > 1 && rScaled >= 7.5) {
        final tp = TextPainter(
          text: TextSpan(
            text: '$count',
            style: const TextStyle(
              color: Color(0xFF071018),
              fontSize: 8.5,
              fontWeight: FontWeight.w900,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(pt.dx - tp.width / 2, pt.dy - tp.height / 2));
      }
    }

    // 7. Live On-Air Radar Pulse Ring
    if (playingBin != null) {
      final pt = _worldToScreen(playingBin.wx, playingBin.wy, size);
      for (var k = 0; k < 2; k++) {
        final p = (pulse + k * 0.5) % 1.0;
        final ringR = math.max(drawR, 7.0) + 5.0 + p * 24.0;
        canvas.drawCircle(
          pt,
          ringR,
          Paint()
            ..color = const Color(0xFF4ADE80).withAlpha(((1.0 - p) * 165).round())
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6,
        );
      }
    }

    // 8. Clickable Dual-Segment Smoked-Glass City / Province Telemetry Badges
    final placedBadges = <_PlacedBadge>[];
    if (showBadges && bins.isNotEmpty) {
      final avoidRects = <Rect>[
        const Rect.fromLTWH(0, 0, 128, 36), // Top-left zoom readout
        Rect.fromLTWH(0, size.height - 44, 148, 44), // Bottom-left zoom pad
        Rect.fromLTWH(size.width - 245, size.height - 44, 245, 44), // Lenses + Layers
      ];

      // Sort by priority: playing bin first, then highest station count
      final sorted = bins.values
          .where(
            (b) =>
                b.wx >= minWX && b.wx <= maxWX && b.wy >= minWY && b.wy <= maxWY,
          )
          .toList()
        ..sort((a, b) {
          final aLive = playingBin != null && a.key == playingBin.key ? 1 : 0;
          final bLive = playingBin != null && b.key == playingBin.key ? 1 : 0;
          if (aLive != bLive) return bLive - aLive;
          return b.stations.length.compareTo(a.stations.length);
        });

      final usedLabels = <String>{};
      final maxBadges = zoom >= 6.0 ? 12 : (zoom >= 2.5 ? 8 : 6);

      for (final bin in sorted) {
        if (placedBadges.length >= maxBadges) break;
        final cleanLabel = bin.label.trim();
        if (cleanLabel.isEmpty) continue;
        final normLabel = cleanLabel.toLowerCase();
        if (!usedLabels.add(normLabel)) continue;

        final anchor = _worldToScreen(bin.wx, bin.wy, size);
        final displayName =
            cleanLabel.length > 13 ? '${cleanLabel.substring(0, 12)}…' : cleanLabel;
        final countStr = '${bin.stations.length}';

        final nameTp = TextPainter(
          text: TextSpan(
            text: displayName,
            style: const TextStyle(
              color: Color(0xFFECF4FF),
              fontSize: 9.2,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.1,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();

        final countTp = TextPainter(
          text: TextSpan(
            text: countStr,
            style: const TextStyle(
              color: Color(0xFF080D16),
              fontSize: 8.4,
              fontWeight: FontWeight.w900,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();

        const badgeH = 19.0;
        final countBoxW = math.max(16.0, countTp.width + 8.0);
        final badgeW = 14.0 + nameTp.width + 7.0 + countBoxW + 3.0;

        // Try candidate offsets around the hex center so badges fan outward cleanly
        final candidates = <Offset>[
          Offset(anchor.dx + drawR + 10, anchor.dy - badgeH / 2),
          Offset(anchor.dx - drawR - 10 - badgeW, anchor.dy - badgeH / 2),
          Offset(anchor.dx - badgeW / 2, anchor.dy - drawR - badgeH - 8),
          Offset(anchor.dx - badgeW / 2, anchor.dy + drawR + 8),
        ];

        Rect? chosenRect;
        for (final pos in candidates) {
          final r = Rect.fromLTWH(pos.dx, pos.dy, badgeW, badgeH);
          if (r.left < 6 ||
              r.top < 6 ||
              r.right > size.width - 6 ||
              r.bottom > size.height - 6) {
            continue;
          }
          var collides = false;
          for (final avoid in avoidRects) {
            if (r.inflate(3).overlaps(avoid)) {
              collides = true;
              break;
            }
          }
          if (!collides) {
            for (final other in placedBadges) {
              if (r.inflate(4).overlaps(other.rect)) {
                collides = true;
                break;
              }
            }
          }
          if (!collides) {
            chosenRect = r;
            break;
          }
        }
        if (chosenRect == null) continue;

        final count = bin.stations.length;
        final isLive = playingBin != null && playingBin.key == bin.key;
        final tierColor = isLive
            ? const Color(0xFF4ADE80)
            : (count >= 12
                ? const Color(0xFFF1F5F9)
                : (count >= 4
                    ? const Color(0xFFCBD5E1)
                    : const Color(0xFF94A3B8)));

        // Outward callout leader line
        final edgePt = Offset(
          chosenRect.center.dx < anchor.dx
              ? chosenRect.right
              : chosenRect.left,
          chosenRect.center.dy,
        );
        canvas.drawLine(
          anchor,
          edgePt,
          Paint()
            ..color = tierColor.withAlpha(115)
            ..strokeWidth = 0.85,
        );

        // Smoked obsidian glass badge shell
        final rrect = RRect.fromRectAndRadius(
          chosenRect,
          const Radius.circular(6),
        );
        canvas.drawRRect(
          rrect.shift(const Offset(0, 2)),
          Paint()..color = Colors.black.withAlpha(110),
        );
        canvas.drawRRect(
          rrect,
          Paint()..color = const Color(0xE80A0F1C),
        );
        canvas.drawRRect(
          rrect,
          Paint()
            ..color = tierColor.withAlpha(isLive ? 200 : 120)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.75,
        );

        // Left glowing tier dot
        canvas.drawCircle(
          Offset(chosenRect.left + 7, chosenRect.center.dy),
          2.6,
          Paint()..color = tierColor,
        );

        // City / Province label
        nameTp.paint(
          canvas,
          Offset(
            chosenRect.left + 13.5,
            chosenRect.center.dy - nameTp.height / 2,
          ),
        );

        // Right station-count segment chip
        final countRect = RRect.fromRectAndRadius(
          Rect.fromLTWH(
            chosenRect.right - countBoxW - 2.5,
            chosenRect.top + 2.5,
            countBoxW,
            badgeH - 5,
          ),
          const Radius.circular(4),
        );
        canvas.drawRRect(countRect, Paint()..color = tierColor);
        countTp.paint(
          canvas,
          Offset(
            countRect.center.dx - countTp.width / 2,
            countRect.center.dy - countTp.height / 2,
          ),
        );

        placedBadges.add(
          _PlacedBadge(bin: bin, rect: chosenRect, anchor: anchor),
        );
      }
    }
    onBadgesPlaced(placedBadges);
  }

  @override
  bool shouldRepaint(covariant _SignalAtlasHexPainter oldDelegate) {
    return oldDelegate.camWx != camWx ||
        oldDelegate.camWy != camWy ||
        oldDelegate.zoom != zoom ||
        oldDelegate.lens != lens ||
        oldDelegate.pulse != pulse ||
        oldDelegate.activeStationKey != activeStationKey ||
        oldDelegate.selectedBinKey != selectedBinKey ||
        oldDelegate.showBadges != showBadges ||
        oldDelegate.showCoast != showCoast ||
        oldDelegate.showGrid != showGrid ||
        oldDelegate.bins.length != bins.length;
  }
}

/// Cartographic sea & ocean watermark labels `(label, lng, lat, minZoom)`.
const List<(String, double, double, double)> _kSeaLabels = [
  ('PHILIPPINE SEA', 127.8, 15.2, 4.5),
  ('WEST PHILIPPINE SEA', 116.8, 14.5, 4.5),
  ('SULU SEA', 120.4, 8.8, 5.2),
  ('CELEBES SEA', 122.4, 4.2, 5.2),
  ('SOUTH CHINA SEA', 113.5, 13.0, 1.8),
  ('PACIFIC OCEAN', -145.0, 14.0, 1.0),
  ('ATLANTIC OCEAN', -36.0, 26.0, 1.0),
  ('INDIAN OCEAN', 76.0, -14.0, 1.0),
];

/// Precomputed `[minLng, maxLng, minLat, maxLat]` bounding boxes matching
/// [_kWorldLandPolygons] for fast O(1) polygon rejection during hex tessellation.
final List<List<double>> _kPolygonBounds = _kWorldLandPolygons.map((poly) {
  var minLng = 180.0;
  var maxLng = -180.0;
  var minLat = 90.0;
  var maxLat = -90.0;
  for (final pt in poly) {
    if (pt[0] < minLng) minLng = pt[0];
    if (pt[0] > maxLng) maxLng = pt[0];
    if (pt[1] < minLat) minLat = pt[1];
    if (pt[1] > maxLat) maxLat = pt[1];
  }
  return [minLng, maxLng, minLat, maxLat];
}).toList(growable: false);

/// High-detail Philippines archipelago (22 islands) + global landmass polygons
/// ported directly from `.skift_web-reference-only/assets/js/radio-hexmap-data.js`.
const List<List<List<double>>> _kWorldLandPolygons = [
  // North America
  [
    [-168, 66], [-156, 71.3], [-133, 69.5], [-100, 68.5], [-82, 66], [-94, 60],
    [-82, 55], [-78, 62], [-65, 59], [-56, 52], [-66, 49], [-66, 44],
    [-74, 40.5], [-80, 32.5], [-80, 25.2], [-85, 30], [-97.2, 26], [-96, 19],
    [-87, 21.4], [-83.5, 11], [-78.2, 7.6], [-88, 13], [-103, 18.5],
    [-113, 31], [-122.5, 37.8], [-124.7, 48.4], [-136, 58], [-152, 59],
    [-165, 63], [-168, 66],
  ],
  // Greenland
  [
    [-44, 60], [-26, 69], [-18, 80], [-48, 82.5], [-72, 77], [-54, 70],
    [-44, 60],
  ],
  // South America
  [
    [-78, 8.6], [-62, 10.4], [-52, 4.5], [-34.8, -6.5], [-39.5, -18],
    [-48.5, -26.5], [-58, -38.5], [-68.5, -52.5], [-75, -49], [-71.5, -30],
    [-71.5, -17], [-81.3, -4.5], [-78, 8.6],
  ],
  // UK & Ireland
  [
    [-5.5, 50.1], [1.7, 52.6], [-1.5, 55.6], [-3.2, 58.6], [-6.1, 56.8],
    [-4.8, 53.2], [-5.5, 50.1],
  ],
  [
    [-10.2, 52], [-9.8, 54.3], [-5.8, 53.3], [-9.5, 51.5], [-10.2, 52],
  ],
  // Eurasia
  [
    [-9.2, 37], [-8.8, 43.3], [-4.5, 48.2], [4.5, 52.5], [10.6, 57.7],
    [24.5, 59.5], [16, 69], [31, 70], [68, 70], [104, 77.5], [142, 72.5],
    [178, 66.5], [164, 60], [141, 51], [132, 43], [129.3, 35.1], [126.2, 37.5],
    [122, 31], [114, 22.3], [108, 21.5], [109.2, 13.5], [103.8, 1.3],
    [97, 16], [89, 22], [77.6, 8.1], [72.7, 19.5], [56.5, 27], [59.8, 22.5],
    [44, 12.7], [34.5, 31.5], [27, 37], [36, 45.5], [20.5, 39], [13.5, 45.5],
    [16, 38], [5, 43.3], [-5.6, 36], [-9.2, 37],
  ],
  // Africa & Madagascar
  [
    [-17.4, 14.7], [-13, 28], [-5.8, 35.8], [10.5, 37], [32.5, 31.2],
    [43.3, 12.5], [51.3, 11.8], [41.5, -1], [40.5, -15.5], [32.8, -26.5],
    [20, -34.8], [14.5, -22.5], [12, -5], [3.5, 6.4], [-7.5, 4.5],
    [-17.4, 14.7],
  ],
  [
    [49.3, -12.2], [50.4, -15.5], [47, -25], [43.5, -21], [47.8, -14],
    [49.3, -12.2],
  ],
  // Taiwan & Japan
  [
    [121.5, 25.25], [122.0, 24.5], [120.85, 21.95], [120.1, 23.0],
    [121.5, 25.25],
  ],
  [
    [140.2, 42.2], [141.7, 45.4], [145.5, 43.3], [141, 41.6], [140.2, 42.2],
  ],
  [
    [130.9, 34], [136.5, 37], [140.4, 41.3], [141.5, 38], [139.8, 35.1],
    [135.8, 33.5], [130.9, 34],
  ],
  // High-Detail Philippines Archipelago (Luzon, Polillo, Catanduanes, Marinduque, Mindoro, Calamian, Palawan, Romblon, Masbate, Panay, Guimaras, Negros, Cebu, Siquijor, Bohol, Biliran, Leyte, Samar, Dinagat, Siargao, Mindanao, Basilan, Jolo)
  [
    [120.55, 18.62], [121.0, 18.62], [121.6, 18.45], [122.2, 18.5], [122.35, 17.9],
    [122.52, 17.35], [122.42, 16.5], [121.85, 16.0], [121.55, 15.6], [121.68, 14.85],
    [121.7, 14.25], [122.35, 14.25], [122.95, 14.2], [123.35, 13.85], [123.85, 13.85],
    [124.15, 13.3], [124.18, 12.6], [123.88, 12.52], [123.45, 12.95], [123.15, 13.3],
    [122.72, 13.15], [122.45, 13.65], [122.15, 13.9], [121.65, 13.85], [121.35, 13.62],
    [120.92, 13.68], [120.62, 13.88], [120.78, 14.35], [120.98, 14.62], [120.6, 14.78],
    [120.52, 14.42], [120.28, 14.78], [120.02, 14.95], [119.82, 15.85], [119.78, 16.38],
    [120.28, 16.05], [120.32, 16.65], [120.42, 17.48], [120.42, 18.15], [120.55, 18.62],
  ],
  [[121.82, 15.05], [122.05, 14.95], [122.0, 14.68], [121.82, 14.78], [121.82, 15.05]],
  [[124.1, 14.12], [124.38, 14.0], [124.42, 13.62], [124.1, 13.52], [124.02, 13.85], [124.1, 14.12]],
  [[121.8, 13.55], [122.12, 13.5], [122.12, 13.2], [121.84, 13.2], [121.8, 13.55]],
  [[120.35, 13.52], [121.22, 13.45], [121.54, 12.82], [121.3, 12.18], [120.95, 12.3], [120.5, 12.88], [120.35, 13.52]],
  [[119.85, 12.3], [120.3, 12.22], [120.25, 11.88], [119.85, 11.98], [119.85, 12.3]],
  [[119.55, 11.45], [119.75, 11.0], [119.22, 10.05], [118.62, 9.2], [117.85, 8.5], [117.22, 8.3], [117.05, 8.8], [117.75, 9.65], [118.55, 10.55], [119.15, 11.35], [119.55, 11.45]],
  [[121.95, 12.68], [122.18, 12.62], [122.12, 12.15], [121.92, 12.2], [121.95, 12.68]],
  [[123.22, 12.55], [123.75, 12.42], [124.05, 11.95], [123.92, 11.75], [123.58, 12.15], [123.25, 12.02], [123.15, 12.32], [123.22, 12.55]],
  [[121.88, 11.95], [122.45, 11.72], [123.15, 11.55], [123.12, 11.08], [122.65, 10.68], [122.02, 10.42], [121.88, 10.95], [121.88, 11.95]],
  [[122.52, 10.7], [122.74, 10.64], [122.66, 10.4], [122.48, 10.5], [122.52, 10.7]],
  [[123.18, 11.0], [123.55, 10.85], [123.38, 10.05], [123.32, 9.15], [122.92, 9.02], [122.42, 9.55], [122.78, 10.45], [123.02, 10.85], [123.18, 11.0]],
  [[124.02, 11.3], [124.12, 10.8], [124.0, 10.25], [123.62, 9.65], [123.32, 9.42], [123.32, 9.8], [123.58, 10.35], [123.82, 10.9], [124.02, 11.3]],
  [[123.48, 9.28], [123.7, 9.25], [123.65, 9.1], [123.46, 9.15], [123.48, 9.28]],
  [[123.78, 10.12], [124.58, 10.18], [124.55, 9.65], [123.85, 9.58], [123.72, 9.9], [123.78, 10.12]],
  [[124.38, 11.72], [124.6, 11.68], [124.58, 11.46], [124.36, 11.52], [124.38, 11.72]],
  [[124.32, 11.52], [125.06, 11.42], [125.12, 10.68], [125.26, 10.08], [124.88, 9.92], [124.72, 10.45], [124.38, 11.0], [124.32, 11.52]],
  [[124.32, 12.6], [125.22, 12.56], [125.56, 11.95], [125.78, 11.02], [125.25, 11.12], [124.95, 11.48], [124.72, 11.82], [124.28, 12.2], [124.32, 12.6]],
  [[125.5, 10.45], [125.72, 10.4], [125.68, 9.9], [125.5, 9.95], [125.5, 10.45]],
  [[125.95, 10.05], [126.18, 9.95], [126.14, 9.72], [125.92, 9.8], [125.95, 10.05]],
  [
    [125.45, 9.82], [126.18, 9.4], [126.4, 8.55], [126.6, 7.5], [126.25, 6.65],
    [125.92, 6.95], [125.62, 7.15], [125.58, 6.18], [125.22, 5.55], [124.42, 6.0],
    [123.95, 6.7], [124.18, 7.28], [123.4, 7.48], [122.82, 7.3], [122.02, 6.9],
    [121.92, 7.38], [122.45, 7.98], [123.05, 8.5], [123.62, 8.68], [123.85, 8.15],
    [124.25, 8.22], [124.65, 8.5], [124.78, 8.98], [125.38, 9.05], [125.45, 9.82],
  ],
  [[121.82, 6.72], [122.25, 6.7], [122.22, 6.45], [121.82, 6.5], [121.82, 6.72]],
  [[120.85, 6.12], [121.42, 6.08], [121.38, 5.9], [120.85, 5.95], [120.85, 6.12]],
  // Maritime SE Asia, Australia & NZ
  [[95.3, 5.5], [99.8, 3], [105.8, -4], [103.8, -5], [96.5, 3.5], [95.3, 5.5]],
  [[105.5, -6.2], [114.4, -7.8], [114.2, -8.6], [106, -7], [105.5, -6.2]],
  [[109, 1.5], [116.5, 6.8], [118.8, 5.2], [116, -3.8], [109.5, -1.5], [109, 1.5]],
  [[119.5, 0.5], [125, 1.5], [121.5, -0.5], [122.2, -4.6], [119.1, -5.2], [119.5, 0.5]],
  [[131, -1.5], [136.5, -2.5], [146, -5.5], [150.5, -10.2], [139, -8.2], [131, -1.5]],
  [
    [114, -22], [126.5, -14], [136.5, -12.3], [142.5, -10.8], [153.5, -28.5],
    [149.8, -37.5], [136, -34.5], [115, -34], [114, -22],
  ],
  [[172.7, -34.5], [178.4, -37.8], [175.2, -41.5], [172.7, -34.5]],
  [[173.5, -40.8], [174.2, -41.8], [168.4, -46.6], [166.5, -45.8], [173.5, -40.8]],
];
