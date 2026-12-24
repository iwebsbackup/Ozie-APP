// Google Maps adapter. Purane (Mappls jaise) naam rakhe hain taaki screens na badlein.
import 'dart:async';
import 'dart:math' show Point;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as g;
import 'package:google_maps_flutter/google_maps_flutter.dart'
    show LatLng, LatLngBounds, CameraPosition;

export 'package:google_maps_flutter/google_maps_flutter.dart'
    show LatLng, LatLngBounds, CameraPosition;

class CameraUpdate {
  final g.CameraUpdate raw;
  CameraUpdate._(this.raw);
  static CameraUpdate newLatLngZoom(LatLng t, double zoom) =>
      CameraUpdate._(g.CameraUpdate.newLatLngZoom(t, zoom));
  static CameraUpdate newCameraPosition(CameraPosition p) =>
      CameraUpdate._(g.CameraUpdate.newCameraPosition(p));
  // Google sirf ek padding leta hai, isliye sabse bada wala.
  static CameraUpdate newLatLngBounds(LatLngBounds b,
      {double left = 0, double top = 0, double right = 0, double bottom = 0}) {
    final pad = [left, top, right, bottom].reduce((a, c) => a > c ? a : c);
    return CameraUpdate._(g.CameraUpdate.newLatLngBounds(b, pad));
  }
}

enum MyLocationTrackingMode { none, tracking, trackingCompass, trackingGps }

class Symbol {
  final String id;
  Symbol(this.id);
}

class Circle {
  final String id;
  Circle(this.id);
}

class Line {
  final String id;
  Line(this.id);
}

class SymbolOptions {
  final LatLng? geometry;
  final String? iconImage, textField;
  final double? iconRotate, iconSize, textSize;
  final Offset? textOffset;
  const SymbolOptions(
      {this.geometry,
      this.iconImage,
      this.iconRotate,
      this.iconSize,
      this.textField,
      this.textOffset,
      this.textSize});
}

class CircleOptions {
  final LatLng? geometry;
  final String? circleColor, circleStrokeColor;
  final double? circleRadius, circleStrokeWidth;
  const CircleOptions(
      {this.geometry,
      this.circleColor,
      this.circleRadius,
      this.circleStrokeColor,
      this.circleStrokeWidth});
}

class LineOptions {
  final List<LatLng>? geometry;
  final String? lineColor;
  final double? lineOpacity, lineWidth;
  const LineOptions(
      {this.geometry, this.lineColor, this.lineOpacity, this.lineWidth});
}

class SymbolTapCallbacks {
  final List<void Function(Symbol)> _list = [];
  void add(void Function(Symbol symbol) callback) => _list.add(callback);
}

Color _color(String? hex, [double opacity = 1]) {
  var h = (hex ?? '#000000').replaceFirst('#', '');
  if (h.length == 3) h = h.split('').map((c) => '$c$c').join();
  return Color(0xFF000000 | int.parse(h, radix: 16)).withValues(alpha: opacity);
}

double get _dpr =>
    ui.PlatformDispatcher.instance.views.first.devicePixelRatio;

Future<g.BitmapDescriptor> _draw(
    Size size, void Function(Canvas) paint) async {
  final rec = ui.PictureRecorder();
  final canvas = Canvas(rec)..scale(_dpr);
  paint(canvas);
  final img = await rec.endRecording().toImage(
      (size.width * _dpr).ceil(), (size.height * _dpr).ceil());
  final data = await img.toByteData(format: ui.ImageByteFormat.png);
  return g.BitmapDescriptor.bytes(data!.buffer.asUint8List(),
      imagePixelRatio: _dpr);
}

class MapplsMapController {
  final g.GoogleMapController _gm;
  final VoidCallback _changed;
  MapplsMapController._(this._gm, this._changed);

  final SymbolTapCallbacks onSymbolTapped = SymbolTapCallbacks();
  final Map<String, g.Marker> _markers = {};
  final Map<String, g.Polyline> _lines = {};
  final Map<String, Uint8List> _images = {};
  int _n = 0;

  Future<void> animateCamera(CameraUpdate u, {Duration? duration}) =>
      _gm.animateCamera(u.raw);

  Future<void> addImage(String name, Uint8List bytes) async {
    _images[name] = bytes;
  }

  Future<Symbol> addSymbol(SymbolOptions o) async {
    final s = Symbol('s${_n++}');
    void tap() {
      for (final f in onSymbolTapped._list) {
        f(s);
      }
    }

    final bytes = _images[o.iconImage];
    if (bytes != null) {
      _markers[s.id] = g.Marker(
        markerId: g.MarkerId(s.id),
        position: o.geometry!,
        icon: g.BitmapDescriptor.bytes(bytes,
            imagePixelRatio: _dpr / (o.iconSize ?? 1)),
        anchor: const Offset(0.5, 0.5),
        rotation: o.iconRotate ?? 0,
        flat: true,
        zIndexInt: 2,
        onTap: tap,
      );
    }
    final text = o.textField ?? '';
    if (text.isNotEmpty) {
      final size = o.textSize ?? 12;
      final tp = TextPainter(
        text: TextSpan(
            text: text,
            style: TextStyle(
                fontSize: size,
                fontWeight: FontWeight.bold,
                color: Colors.black,
                shadows: const [Shadow(color: Colors.white, blurRadius: 3)])),
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
      )..layout();
      final box = Size(tp.width + 6, tp.height + 6);
      final icon = await _draw(box, (c) => tp.paint(c, const Offset(3, 3)));
      final dy = (o.textOffset?.dy ?? 0) * size;
      _markers['${s.id}t'] = g.Marker(
        markerId: g.MarkerId('${s.id}t'),
        position: o.geometry!,
        icon: icon,
        anchor: Offset(0.5, 0.5 - dy / box.height),
        zIndexInt: 3,
        onTap: tap,
      );
    }
    _changed();
    return s;
  }

  Future<Circle> addCircle(CircleOptions o) async {
    final c = Circle('c${_n++}');
    final r = o.circleRadius ?? 5;
    final w = o.circleStrokeWidth ?? 0;
    final d = (r + w) * 2;
    final icon = await _draw(Size(d, d), (canvas) {
      final mid = Offset(d / 2, d / 2);
      canvas.drawCircle(mid, r + w, Paint()..color = _color(o.circleStrokeColor));
      canvas.drawCircle(mid, r, Paint()..color = _color(o.circleColor));
    });
    _markers[c.id] = g.Marker(
      markerId: g.MarkerId(c.id),
      position: o.geometry!,
      icon: icon,
      anchor: const Offset(0.5, 0.5),
      zIndexInt: 1,
    );
    _changed();
    return c;
  }

  Future<Line> addLine(LineOptions o) async {
    final l = Line('l${_n++}');
    _lines[l.id] = g.Polyline(
      polylineId: g.PolylineId(l.id),
      points: o.geometry ?? const [],
      color: _color(o.lineColor, o.lineOpacity ?? 1),
      width: (o.lineWidth ?? 4).round(),
      zIndex: _n,
    );
    _changed();
    return l;
  }

  Future<void> removeSymbol(Symbol s) async {
    _markers.remove(s.id);
    _markers.remove('${s.id}t');
    _changed();
  }

  Future<void> removeCircle(Circle c) async {
    _markers.remove(c.id);
    _changed();
  }

  Future<void> removeLine(Line l) async {
    _lines.remove(l.id);
    _changed();
  }
}

class MapplsMap extends StatefulWidget {
  final CameraPosition initialCameraPosition;
  final void Function(MapplsMapController controller)? onMapCreated;
  final VoidCallback? onStyleLoadedCallback;
  final void Function(Point<double> point, LatLng latLng)? onMapClick;
  final bool compassEnabled;
  final bool myLocationEnabled;
  final MyLocationTrackingMode myLocationTrackingMode;

  const MapplsMap({
    super.key,
    required this.initialCameraPosition,
    this.onMapCreated,
    this.onStyleLoadedCallback,
    this.onMapClick,
    this.compassEnabled = true,
    this.myLocationEnabled = false,
    this.myLocationTrackingMode = MyLocationTrackingMode.none,
  });

  @override
  State<MapplsMap> createState() => _MapplsMapState();
}

class _MapplsMapState extends State<MapplsMap> {
  MapplsMapController? _c;
  StreamSubscription<Position>? _sub;

  @override
  void initState() {
    super.initState();
    _track();
  }

  @override
  void didUpdateWidget(MapplsMap old) {
    super.didUpdateWidget(old);
    if (old.myLocationTrackingMode != widget.myLocationTrackingMode) _track();
  }

  // Google me tracking mode nahi hota, isliye camera khud move karte hain.
  void _track() {
    _sub?.cancel();
    _sub = null;
    if (widget.myLocationTrackingMode == MyLocationTrackingMode.none) return;
    _sub = Geolocator.getPositionStream().listen(
      (p) => _c?._gm.animateCamera(
          g.CameraUpdate.newLatLng(LatLng(p.latitude, p.longitude))),
      onError: (_) {},
    );
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => g.GoogleMap(
        initialCameraPosition: widget.initialCameraPosition,
        compassEnabled: widget.compassEnabled,
        myLocationEnabled: widget.myLocationEnabled,
        markers: {...?_c?._markers.values},
        polylines: {...?_c?._lines.values},
        onTap: (p) => widget.onMapClick?.call(const Point(0, 0), p),
        onMapCreated: (gm) {
          _c = MapplsMapController._(gm, () {
            if (mounted) setState(() {});
          });
          widget.onMapCreated?.call(_c!);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) widget.onStyleLoadedCallback?.call();
          });
        },
      );
}
