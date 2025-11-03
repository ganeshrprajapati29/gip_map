import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:geolocator/geolocator.dart';
import 'package:provider/provider.dart';
import '../main.dart';
import '../services/mock_location_channel.dart';

/// ✅ Final Full Version
/// Smooth blue-dot animation + all icons visible + glowing center Play/Pause button
class MapPage extends StatefulWidget {
  const MapPage({super.key});

  @override
  State<MapPage> createState() => _MapPageState();
}

class _MapPageState extends State<MapPage> with SingleTickerProviderStateMixin {
  final Completer<GoogleMapController> _controller = Completer();
  bool _isMocking = false;
  bool _showSimulatedBlue = false;

  LatLng? _gpsPosition;
  LatLng? _targetPosition;
  LatLng? _blueDotPosition;

  StreamSubscription<Position>? _gpsStream;
  Timer? _animationTimer;

  late AnimationController _glowController;

  @override
  void initState() {
    super.initState();
    _glowController =
        AnimationController(vsync: this, duration: const Duration(seconds: 2))
          ..repeat(reverse: true);
    _initLocation();
    _startGpsStream();

    // Listen for system notifications (like when mock is stopped by system)
    MockLocationChannel.setMethodCallHandler((call) async {
      if (call.method == 'onMockStoppedBySystem') {
        // Update UI to reflect that mocking was stopped
        setState(() {
          _isMocking = false;
          _showSimulatedBlue = false;
          _blueDotPosition = _gpsPosition;
        });
        _notify('Mock Stopped', 'Mock location was automatically stopped to prevent interference with other apps.');
      }
    });
  }

  @override
  void dispose() {
    _gpsStream?.cancel();
    _animationTimer?.cancel();
    _glowController.dispose();
    super.dispose();
  }

  Future<void> _initLocation() async {
    try {
      bool enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) {
        await Geolocator.openLocationSettings();
        return;
      }

      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
        if (perm == LocationPermission.denied) return;
      }

      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 10),
      );
      setState(() {
        _gpsPosition = LatLng(pos.latitude, pos.longitude);
        _targetPosition ??= _gpsPosition;
        _blueDotPosition = _gpsPosition;
      });
      await _safeAnimateTo(_gpsPosition);
    } catch (e) {
      debugPrint('initLocation error: $e');
      // Fallback to default location if GPS fails
      setState(() {
        _gpsPosition = const LatLng(28.6139, 77.2090); // Delhi as default
        _targetPosition ??= _gpsPosition;
        _blueDotPosition = _gpsPosition;
      });
      await _safeAnimateTo(_gpsPosition);
    }
  }

  void _startGpsStream() {
    _gpsStream = Geolocator.getPositionStream(
      locationSettings:
          const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 5),
    ).listen((pos) async {
      if (!_isMocking) {
        setState(() {
          _gpsPosition = LatLng(pos.latitude, pos.longitude);
          _blueDotPosition = _gpsPosition;
        });
        await _safeAnimateTo(_gpsPosition);
      }
    });
  }

  Future<void> _safeAnimateTo(LatLng? pos, {double zoom = 17}) async {
    if (pos == null) return;
    try {
      if (!_controller.isCompleted) return;
      final c = await _controller.future;
      await c.animateCamera(CameraUpdate.newLatLngZoom(pos, zoom));
    } catch (_) {}
  }

  Future<void> _startMock() async {
    if (_targetPosition == null || _blueDotPosition == null) return;
    try {
      await MockLocationChannel.startMock(
        lat: _targetPosition!.latitude,
        lng: _targetPosition!.longitude,
        accuracy: 5,
        speed: 0,
        intervalMs: 1000,
      );

      setState(() {
        _isMocking = true;
        _showSimulatedBlue = true;
      });

      _animateBlueDotSmoothly(_blueDotPosition!, _targetPosition!);
      _notify('Mock Started', 'Blue dot moving to selected location...');
    } catch (e) {
      debugPrint('startMock failed: $e');
    }
  }

  Future<void> _stopMock() async {
    try {
      await MockLocationChannel.stopMock();
    } catch (_) {}
    _animationTimer?.cancel();
    setState(() {
      _isMocking = false;
      _showSimulatedBlue = false;
      _blueDotPosition = _gpsPosition;
    });
    await _safeAnimateTo(_gpsPosition);
    _notify('Mock Stopped', 'Returned to real GPS.');
  }

  Future<void> _notify(String title, String body) async {
    const android = AndroidNotificationDetails(
      'mock_location_channel',
      'Mock Notifications',
      importance: Importance.max,
      priority: Priority.high,
    );
    const details = NotificationDetails(android: android);
    await flutterLocalNotificationsPlugin.show(0, title, body, details);
  }

  /// 🔵 Smoothly animate blue-dot from [from] → [to] in 1 second (no map scrolling)
  void _animateBlueDotSmoothly(LatLng from, LatLng to) {
    _animationTimer?.cancel();
    const steps = 100; // increased for ultra-smoothness
    const duration = Duration(seconds: 1); // fast 1-second animation
    int i = 0;

    _animationTimer = Timer.periodic(duration ~/ steps, (timer) {
      i++;
      final lat = from.latitude + (to.latitude - from.latitude) * (i / steps);
      final lng = from.longitude + (to.longitude - from.longitude) * (i / steps);

      setState(() {
        _blueDotPosition = LatLng(lat, lng);
      });
      // Removed _safeAnimateTo to prevent map scrolling

      if (i >= steps) {
        timer.cancel();
        setState(() => _blueDotPosition = to);
      }
    });
  }

  // markers
  Set<Marker> get _markers {
    final m = <Marker>{};
    if (_gpsPosition != null) {
      m.add(Marker(
        markerId: const MarkerId('gps'),
        position: _gpsPosition!,
        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
        infoWindow: const InfoWindow(title: 'Current GPS'),
      ));
    }
    if (_targetPosition != null) {
      m.add(Marker(
        markerId: const MarkerId('target'),
        position: _targetPosition!,
        draggable: true,
        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueViolet),
        onDragEnd: (p) async {
          setState(() => _targetPosition = p);
          if (_isMocking && _blueDotPosition != null) {
            _animateBlueDotSmoothly(_blueDotPosition!, p);
          }
        },
      ));
    }
    return m;
  }

  // blue-dot circles
  Set<Circle> get _circles {
    final c = <Circle>{};
    if (_showSimulatedBlue && _blueDotPosition != null) {
      c.add(Circle(
        circleId: const CircleId('dot_core'),
        center: _blueDotPosition!,
        radius: 8,
        fillColor: Colors.blueAccent,
        strokeColor: Colors.white,
        strokeWidth: 2,
      ));
      c.add(Circle(
        circleId: const CircleId('dot_halo'),
        center: _blueDotPosition!,
        radius: 25,
        fillColor: Colors.blue.withOpacity(0.15),
        strokeColor: Colors.blue.withOpacity(0.4),
        strokeWidth: 1,
      ));
    }
    return c;
  }

  Widget _icon(IconData icon, Color color, String label, VoidCallback onTap) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(50),
          child: Column(
            children: [
              CircleAvatar(
                radius: 26,
                backgroundColor: color.withOpacity(0.9),
                child: Icon(icon, color: Colors.white, size: 26),
              ),
              const SizedBox(height: 4),
              Text(label,
                  style: const TextStyle(color: Colors.black54, fontSize: 12))
            ],
          ),
        ),
      );

  Widget _currentLocationIcon() => Positioned(
        bottom: 160,
        right: 20,
        child: FloatingActionButton(
          onPressed: () async {
            if (_gpsPosition != null) {
              await _safeAnimateTo(_gpsPosition);
            }
          },
          backgroundColor: Colors.blue,
          child: const Icon(Icons.my_location, color: Colors.white),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final theme = Provider.of<ThemeProvider>(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mock Location Map'),
        backgroundColor: Colors.indigo,
        actions: [
          IconButton(
            icon: Icon(theme.themeMode == ThemeMode.light
                ? Icons.dark_mode
                : Icons.light_mode),
            onPressed: () => theme.toggleTheme(),
          ),
        ],
      ),
      body: Stack(
        children: [
          (_gpsPosition == null)
              ? const Center(child: CircularProgressIndicator())
              : GoogleMap(
                  initialCameraPosition:
                      CameraPosition(target: _gpsPosition!, zoom: 17),
                  onMapCreated: (c) async {
                    if (!_controller.isCompleted) _controller.complete(c);
                    await _safeAnimateTo(_gpsPosition);
                  },
                  myLocationEnabled: !_isMocking,
                  myLocationButtonEnabled: true,
                  markers: _markers,
                  circles: _circles,
                  onTap: (p) async {
                    // Only update target position if not currently mocking
                    // This prevents changing location while mock is active
                    if (!_isMocking) {
                      setState(() => _targetPosition = p);
                    }
                  },
                ),

          // Right-side icons (full list)
          Positioned(
            right: 10,
            top: 80,
            bottom: 150,
            child: SingleChildScrollView(
              child: Column(
                children: [
                  _icon(Icons.close, Colors.red, "Close", () {
                    Navigator.pop(context);
                  }),
                  _icon(Icons.save, Colors.blue, "Save", () {
                    _notify('Saved', 'Location saved.');
                  }),
                  _icon(Icons.notifications, Colors.purple, "Alert", () {
                    _notify('Alerts', 'No alerts currently.');
                  }),
                  _icon(Icons.camera_alt, Colors.pink, "Camera", () {
                    _notify('Instagram', 'Instagram opened.');
                  }),
                  _icon(Icons.star, Colors.amber, "Fav", () {
                    _notify('Favorite', 'Added to favorites.');
                  }),
                  _icon(Icons.add, Colors.greenAccent, "Zoom +", () async {
                    if (!_controller.isCompleted) return;
                    final c = await _controller.future;
                    c.animateCamera(CameraUpdate.zoomIn());
                  }),
                  _icon(Icons.remove, Colors.greenAccent, "Zoom -", () async {
                    if (!_controller.isCompleted) return;
                    final c = await _controller.future;
                    c.animateCamera(CameraUpdate.zoomOut());
                  }),
                  _icon(Icons.restaurant, Colors.deepOrange, "Cafe", () {
                    _notify('Nearby', 'Showing restaurants...');
                  }),
                  _icon(Icons.settings, Colors.indigo, "Settings", () {
                    _notify('Settings', 'Settings opened.');
                  }),
                ],
              ),
            ),
          ),

          // Centered glowing Play/Pause button
          Positioned(
            bottom: 50,
            left: 0,
            right: 0,
            child: Center(
              child: AnimatedBuilder(
                animation: _glowController,
                builder: (context, _) {
                  double scale = 1 + 0.1 * _glowController.value;
                  return Transform.scale(
                    scale: scale,
                    child: GestureDetector(
                      onTap: _isMocking ? _stopMock : _startMock,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 300),
                        height: 90,
                        width: 90,
                        decoration: BoxDecoration(
                          color: _isMocking ? Colors.red : Colors.green,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: _isMocking
                                  ? Colors.redAccent.withOpacity(0.6)
                                  : Colors.greenAccent.withOpacity(0.6),
                              blurRadius: 25,
                              spreadRadius: 8,
                            ),
                          ],
                        ),
                        child: Icon(
                          _isMocking
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          color: Colors.white,
                          size: 55,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),

          // Current location icon
          _currentLocationIcon(),
        ],
      ),
    );
  }
}
