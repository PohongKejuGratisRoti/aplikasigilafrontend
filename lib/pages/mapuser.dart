import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:async';

class UserLocationData {
  final int userId;
  final double latitude;
  final double longitude;
  final DateTime updatedAt;
  

  UserLocationData({
    required this.userId,
    required this.latitude,
    required this.longitude,
    required this.updatedAt,
  });

  factory UserLocationData.fromJson(Map<String, dynamic> json) {
    return UserLocationData(
      userId: json['user_id'],
      latitude: json['latitude'].toDouble(),
      longitude: json['longitude'].toDouble(),
      updatedAt: DateTime.parse(json['updated_at']),
    );
  }
}

class MapUser extends StatefulWidget {
  final String jwtToken;
  final int currentUserId;

  const MapUser({
    super.key,
    required this.jwtToken,
    required this.currentUserId,
  });

  @override
  State<MapUser> createState() => _MapUserState();
}

class _MapUserState extends State<MapUser> {
  LatLng? _currentLocation;
  String? _errorMessage;
  bool _isLoading = true;
  bool _isSendingLocation = false;
  List<UserLocationData> _allUserLocations = [];
  Timer? _locationUpdateTimer;

  @override
  void initState() {
    super.initState();
    _determinePosition();
    // Auto-refresh other users' locations every 10 seconds
    _locationUpdateTimer = Timer.periodic(
      const Duration(seconds: 10),
      (_) => _fetchAllUserLocations(),
    );
  }

  @override
  void dispose() {
    _locationUpdateTimer?.cancel();
    super.dispose();
  }

  Future<void> _sendLocationToBackend(double latitude, double longitude) async {
    setState(() => _isSendingLocation = true);
    
    try {
      const String backendUrl = 'http://20.1.20.252:7000/location/update';
      
      final response = await http.post(
        Uri.parse(backendUrl),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer ${widget.jwtToken}',
        },
        body: jsonEncode({
          'latitude': latitude,
          'longitude': longitude,
        }),
      );

      if (response.statusCode == 200) {
        debugPrint('Location sent successfully');
        // Fetch all locations after updating own location
        await _fetchAllUserLocations();
      } else {
        debugPrint('Failed to send location: ${response.statusCode}');
        throw Exception('Failed to update location: ${response.body}');
      }
    } catch (e) {
      debugPrint('Error sending location: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to update location: $e'),
            backgroundColor: Colors.orange,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSendingLocation = false);
      }
    }
  }

  Future<void> _fetchAllUserLocations() async {
    try {
      const String backendUrl = 'http://20.1.20.252:7000/location/alllocations';
      
      final response = await http.get(
        Uri.parse(backendUrl),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer ${widget.jwtToken}',
        },
      );

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        if (mounted) {
          setState(() {
            _allUserLocations = data
                .map((json) => UserLocationData.fromJson(json))
                .toList();
          });
        }
        debugPrint('Fetched ${_allUserLocations.length} user locations');
      } else {
        debugPrint('Failed to fetch locations: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('Error fetching locations: $e');
    }
  }

  Future<void> _determinePosition() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      bool serviceEnabled;
      LocationPermission permission;

      serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        setState(() {
          _errorMessage = 'Location services are disabled. Please enable them.';
          _isLoading = false;
        });
        return;
      }

      permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          setState(() {
            _errorMessage = 'Location permissions are denied.';
            _isLoading = false;
          });
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        setState(() {
          _errorMessage = 'Location permissions are permanently denied. Please enable them in settings.';
          _isLoading = false;
        });
        return;
      }

      Position position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );
      
      if (mounted) {
        setState(() {
          _currentLocation = LatLng(position.latitude, position.longitude);
          _isLoading = false;
        });

        // Send location to backend and fetch all locations
        await _sendLocationToBackend(position.latitude, position.longitude);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Failed to get location: $e';
          _isLoading = false;
        });
      }
    }
  }

  List<Marker> _buildMarkers() {
  List<Marker> markers = [];

  // Current user (red)
  if (_currentLocation != null) {
    markers.add(
      Marker(
        point: _currentLocation!,
        width: 80,
        height: 80,
        child: const Column(
          children: [
            Icon(
              Icons.location_pin,
              color: Colors.red,
              size: 40,
            ),
            Text(
              'You',
              style: TextStyle(
                color: Colors.red,
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Other users (ALSO RED)
  for (var userLoc in _allUserLocations) {
    if (userLoc.userId == widget.currentUserId) continue;

    markers.add(
      Marker(
        point: LatLng(userLoc.latitude, userLoc.longitude),
        width: 100,
        height: 80,
        child: Column(
          children: [
            const Icon(
              Icons.person_pin_circle,
              color: Colors.red, // ← changed
              size: 40,
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.red, // ← changed
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                'User ${userLoc.userId}',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 10,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  return markers;
}


  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Dashboard (${_allUserLocations.length} users online)'),
        actions: [
          if (_isSendingLocation)
            const Padding(
              padding: EdgeInsets.all(16.0),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              ),
            ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _isLoading || _isSendingLocation ? null : _determinePosition,
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () {
              Navigator.pushReplacementNamed(context, '/login');
            },
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _errorMessage != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.error_outline, size: 60, color: Colors.red),
                        const SizedBox(height: 16),
                        Text(
                          _errorMessage!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 16),
                        ),
                        const SizedBox(height: 16),
                        ElevatedButton(
                          onPressed: _determinePosition,
                          child: const Text('Retry'),
                        ),
                        if (_errorMessage!.contains('permanently denied'))
                          TextButton(
                            onPressed: () => Geolocator.openAppSettings(),
                            child: const Text('Open Settings'),
                          ),
                      ],
                    ),
                  ),
                )
              : Stack(
                  children: [
                    FlutterMap(
                      options: MapOptions(
                        initialCenter: _currentLocation!,
                        initialZoom: 13,
                      ),
                      children: [
                        TileLayer(
                          urlTemplate: 'https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png',
                          subdomains: const ['a', 'b', 'c'],
                          userAgentPackageName: 'com.yourapp.package',
                        ),
                        MarkerLayer(
                          markers: _buildMarkers(),
                        ),
                      ],
                    ),
                    // Legend
                    Positioned(
                      bottom: 20,
                      right: 20,
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(8),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.2),
                              blurRadius: 8,
                            ),
                          ],
                        ),
                        child: const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.location_pin, color: Colors.red, size: 20),
                                SizedBox(width: 8),
                                Text('Your Location'),
                              ],
                            ),
                            SizedBox(height: 8),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.person_pin_circle, color: Colors.blue, size: 20),
                                SizedBox(width: 8),
                                Text('Other Users'),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
    );
  }
}