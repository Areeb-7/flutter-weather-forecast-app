import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/weather_service.dart';
import '../services/location_service.dart';
import 'package:intl/intl.dart';
import 'package:geolocator/geolocator.dart';

// ────────────────────────────────────────────────────────────────
//  HomeScreen
// ────────────────────────────────────────────────────────────────
class HomeScreen extends StatefulWidget {
  final String apiKey;
  const HomeScreen({super.key, required this.apiKey});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  late WeatherService _weatherService;
  late LocationService _locationService;

  bool _isLoading = true;
  String? _errorMessage;
  CurrentWeather? _currentWeather;
  WeatherForecast? _forecast;
  AQIData? _aqiData;
  bool _usingSearch = false;

  // Recent searches (max 5)
  List<String> _recentSearches = [];
  static const _prefsKey = 'recent_searches';

  // Favourite / saved cities
  List<String> _favoriteCities = [];
  static const _favoritesKey = 'favorite_cities';

  // Animated background controller
  AnimationController? _bgAnim;

  // Minimum loading display duration
  DateTime? _loadStart;
  static const _minLoadDuration = Duration(seconds: 1);

  @override
  void initState() {
    super.initState();
    _weatherService = WeatherService(apiKey: widget.apiKey);
    _locationService = LocationService();
    _bgAnim = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 18),
    )..repeat();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
    _loadRecentSearches();
    _loadFavoriteCities();
    _fetchWeatherByLocation();
  }

  @override
  void dispose() {
    _bgAnim?.dispose();
    super.dispose();
  }

  // ── DATA FETCH ──────────────────────────────────────────────────

  Future<void> _doRefresh() async {
    if (_isLoading) return;
    if (_usingSearch && _currentWeather != null) {
      await _fetchWeatherByCity(_currentWeather!.cityName);
    } else {
      await _fetchWeatherByLocation();
    }
  }

  Future<void> _fetchWeatherByLocation() async {
    setState(() {
      _isLoading = true;
      _loadStart = DateTime.now();
      _errorMessage = null;
      _usingSearch = false;
    });
    try {
      Position? pos = await _locationService.getCurrentLocation();
      if (pos == null) {
        await _finishLoading(error: 'Location permission denied.\nPlease enable location.');
        return;
      }
      await _loadWeatherData(pos.latitude, pos.longitude, null);
    } on WeatherException catch (e) {
      await _setError(e.message);
    } catch (_) {
      await _setError('Failed to fetch weather data');
    }
  }

  Future<void> _fetchWeatherByCity(String city) async {
    if (city.trim().isEmpty) return;
    setState(() {
      _isLoading = true;
      _loadStart = DateTime.now();
      _errorMessage = null;
      _usingSearch = true;
    });
    try {
      final data = await _weatherService.getCompleteWeatherData(city.trim());
      final cw = data['current'] as CurrentWeather;
      final fc = data['forecast'] as WeatherForecast;
      final aqi = await _weatherService.getAQI(cw.lat, cw.lon);
      await _finishLoading();
      if (!mounted) return;
      setState(() {
        _currentWeather = cw;
        _forecast = fc;
        _aqiData = aqi;
      });
    } on WeatherException catch (e) {
      await _setError(e.message);
    } catch (_) {
      await _setError('Could not find that city');
    }
  }

  Future<void> _loadWeatherData(
      double lat, double lon, String? cityOverride) async {
    final data =
        await _weatherService.getCompleteWeatherDataByCoordinates(lat, lon);
    final aqi = await _weatherService.getAQI(lat, lon);
    final current = data['current'] as CurrentWeather;
    final forecast = data['forecast'] as WeatherForecast;
    await _finishLoading();
    if (!mounted) return;
    setState(() {
      _currentWeather = current;
      _forecast = forecast;
      _aqiData = aqi;
    });
  }

  Future<void> _finishLoading({String? error}) async {
    if (_loadStart != null) {
      final elapsed = DateTime.now().difference(_loadStart!);
      if (elapsed < _minLoadDuration) {
        await Future.delayed(_minLoadDuration - elapsed);
      }
    }
    if (!mounted) return;
    setState(() {
      _isLoading = false;
      if (error != null) _errorMessage = error;
    });
  }

  Future<void> _setError(String msg) async {
    await _finishLoading(error: msg);
  }

  // ── RECENT SEARCHES ──────────────────────────────────────────────

  Future<void> _loadRecentSearches() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_prefsKey);
    setState(() {
      _recentSearches = raw != null ? List<String>.from(raw) : <String>[];
    });
  }

  Future<void> _saveSearch(String city) async {
    final trimmed = city.trim();
    if (trimmed.isEmpty) return;
    final updated = [
      trimmed,
      ..._recentSearches.where((s) => s.toLowerCase() != trimmed.toLowerCase()),
    ].take(5).toList();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_prefsKey, updated);
    setState(() => _recentSearches = updated);
  }

  Future<void> _removeRecentSearch(String city) async {
    final updated =
        _recentSearches.where((s) => s != city).toList();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_prefsKey, updated);
    setState(() => _recentSearches = updated);
  }

  // ── FAVOURITE CITIES ──────────────────────────────────────────

  Future<void> _loadFavoriteCities() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_favoritesKey);
    setState(() {
      _favoriteCities = raw != null ? List<String>.from(raw) : <String>[];
    });
  }

  Future<void> _addFavoriteCity(String city) async {
    final trimmed = city.trim();
    if (trimmed.isEmpty) return;
    if (_favoriteCities.any((c) => c.toLowerCase() == trimmed.toLowerCase())) {
      return;
    }
    final updated = List<String>.from(_favoriteCities)..add(trimmed);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_favoritesKey, updated);
    setState(() => _favoriteCities = updated);
  }

  Future<void> _removeFavoriteCity(String city) async {
    final updated =
        _favoriteCities.where((c) => c != city).toList();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_favoritesKey, updated);
    setState(() => _favoriteCities = updated);
  }

  Future<void> _openManageCities() async {
    final result = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => ManageCitiesPage(
          weatherService: _weatherService,
          favoriteCities: List<String>.from(_favoriteCities),
          onRemove: _removeFavoriteCity,
        ),
      ),
    );
    if (result != null && result.isNotEmpty) {
      _fetchWeatherByCity(result);
    }
  }

  // ── SEARCH PAGE ───────────────────────────────────────────────────

  Future<void> _openSearch() async {
    final result = await Navigator.push<String>(
      context,
      PageRouteBuilder(
        pageBuilder: (ctx, anim, _) => SearchPage(
          weatherService: _weatherService,
          recentSearches: List<String>.from(_recentSearches),
          onRemoveRecent: _removeRecentSearch,
        ),
        transitionsBuilder: (ctx, anim, _, child) {
          return FadeTransition(opacity: anim, child: child);
        },
        transitionDuration: const Duration(milliseconds: 280),
      ),
    );
    if (result != null && result.isNotEmpty) {
      await _saveSearch(result);
      _fetchWeatherByCity(result);
    }
  }

  // ── HELPERS ──────────────────────────────────────────────────────

  bool get _isNight {
    final now = DateTime.now();
    if (_currentWeather?.sunrise != null && _currentWeather?.sunset != null) {
      return now.isBefore(_currentWeather!.sunrise!) ||
          now.isAfter(_currentWeather!.sunset!);
    }
    final h = now.hour;
    return h < 6 || h >= 20;
  }

  /// Moon phase 0–1 (0=new, 0.5=full)
  double get _moonPhase {
    final reference = DateTime(2000, 1, 6, 18, 14); // known new moon
    final days = DateTime.now().difference(reference).inSeconds / 86400.0;
    return (days % 29.53059) / 29.53059;
  }

  String get _moonPhaseEmoji {
    final p = _moonPhase;
    if (p < 0.0625 || p >= 0.9375) return '🌑';
    if (p < 0.1875) return '🌒';
    if (p < 0.3125) return '🌓';
    if (p < 0.4375) return '🌔';
    if (p < 0.5625) return '🌕';
    if (p < 0.6875) return '🌖';
    if (p < 0.8125) return '🌗';
    return '🌘';
  }

  String get _moonPhaseName {
    final p = _moonPhase;
    if (p < 0.0625 || p >= 0.9375) return 'New Moon';
    if (p < 0.1875) return 'Waxing Crescent';
    if (p < 0.3125) return 'First Quarter';
    if (p < 0.4375) return 'Waxing Gibbous';
    if (p < 0.5625) return 'Full Moon';
    if (p < 0.6875) return 'Waning Gibbous';
    if (p < 0.8125) return 'Last Quarter';
    return 'Waning Crescent';
  }

  /// Sun progress 0–1 through the day arc
  double get _sunProgress {
    if (_currentWeather?.sunrise == null || _currentWeather?.sunset == null) {
      final h = DateTime.now().hour + DateTime.now().minute / 60.0;
      return ((h - 6) / 14).clamp(0.0, 1.0);
    }
    final now = DateTime.now().millisecondsSinceEpoch.toDouble();
    final rise = _currentWeather!.sunrise!.millisecondsSinceEpoch.toDouble();
    final set = _currentWeather!.sunset!.millisecondsSinceEpoch.toDouble();
    return ((now - rise) / (set - rise)).clamp(0.0, 1.0);
  }

  List<Color> get _bgColors {
    final cond = _currentWeather?.condition.toLowerCase() ?? '';
    final h = DateTime.now().hour;
    // Night
    if (_isNight) return const [Color(0xFF0D1B2A), Color(0xFF1A2940)];
    // Dawn  05–07
    if (h >= 5 && h < 7) return const [Color(0xFFE8724A), Color(0xFF8B4FA8)];
    // Dusk 17–20
    if (h >= 17 && h < 20) return const [Color(0xFFD95F4B), Color(0xFF7E538E)];
    // Condition-based daytime
    if (cond.contains('thunder')) {
      return const [Color(0xFF1C2B3A), Color(0xFF2E3E52)];
    }
    if (cond.contains('rain') || cond.contains('drizzle')) {
      return const [Color(0xFF3A5268), Color(0xFF4A6478)];
    }
    if (cond.contains('snow')) {
      return const [Color(0xFF7BA3BF), Color(0xFF9BBDD4)];
    }
    if (cond.contains('cloud')) {
      return const [Color(0xFF4D6E8A), Color(0xFF60809A)];
    }
    if (cond.contains('mist') || cond.contains('fog')) {
      return const [Color(0xFF6B8FA8), Color(0xFF7EA2BA)];
    }
    // Clear / sunny
    return const [Color(0xFF2E86C1), Color(0xFF5DADE2)];
  }

  Widget _condIcon(String cond, {double size = 24, Color? color}) {
    final c = cond.toLowerCase();
    IconData ic;
    if (c.contains('clear') || c.contains('sun')) {
      ic = _isNight ? Icons.nightlight_round : Icons.wb_sunny;
    } else if (c.contains('rain') || c.contains('drizzle')) {
      ic = Icons.grain;
    } else if (c.contains('snow')) {
      ic = Icons.ac_unit;
    } else if (c.contains('thunder')) {
      ic = Icons.flash_on;
    } else if (c.contains('mist') || c.contains('fog')) {
      ic = Icons.foggy;
    } else {
      ic = Icons.cloud;
    }
    return Icon(ic, size: size, color: color ?? Colors.white);
  }

  String _condDescription() {
    if (_currentWeather == null) return '';
    final c = _currentWeather!.condition.toLowerCase();
    final w = _currentWeather!.windSpeed.toStringAsFixed(0);
    if (c.contains('cloud')) {
      return 'Cloudy conditions will continue all day. Wind gusts up to $w m/s.';
    }
    if (c.contains('rain')) {
      return 'Rainy conditions expected throughout the day. Wind gusts up to $w m/s.';
    }
    if (c.contains('snow')) {
      return 'Snowfall expected. Wind gusts up to $w m/s.';
    }
    if (c.contains('clear') || c.contains('sun')) {
      return 'Clear conditions throughout the day. Wind gusts up to $w m/s.';
    }
    final d = _currentWeather!.description;
    return '${d[0].toUpperCase()}${d.substring(1)}. Wind gusts up to $w m/s.';
  }

  Color _aqiColor(int aqi) {
    switch (aqi) {
      case 1:
        return const Color(0xFF4CAF50);
      case 2:
        return const Color(0xFF8BC34A);
      case 3:
        return const Color(0xFFFFC107);
      case 4:
        return const Color(0xFFFF5722);
      case 5:
        return const Color(0xFFF44336);
      default:
        return Colors.grey;
    }
  }

  // ── BUILD ────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.search, color: Colors.white, size: 22),
          onPressed: _openSearch,
          tooltip: 'Search city',
        ),
        title: _usingSearch && _currentWeather != null
            ? GestureDetector(
                onTap: _fetchWeatherByLocation,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.my_location,
                        color: Colors.white70, size: 16),
                    const SizedBox(width: 6),
                    Text(
                      'Use My Location',
                      style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.8),
                          fontSize: 14),
                    ),
                  ],
                ),
              )
            : null,
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.menu, color: Colors.white, size: 22),
            tooltip: 'Menu',
            color: const Color(0xFF1C3150),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(
                  color: Colors.white.withValues(alpha: 0.15), width: 0.5),
            ),
            elevation: 8,
            offset: const Offset(0, 44),
            onSelected: (value) {
              if (value == 'refresh') {
                if (!_isLoading) _doRefresh();
              } else if (value == 'favorite') {
                _openManageCities();
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'refresh',
                child: Row(children: [
                  Icon(Icons.refresh_rounded,
                      color: Colors.white.withValues(alpha: 0.85), size: 18),
                  const SizedBox(width: 10),
                  Text('Refresh',
                      style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.90),
                          fontSize: 14,
                          letterSpacing: 0.3)),
                ]),
              ),
              const PopupMenuDivider(height: 1),
              PopupMenuItem(
                value: 'favorite',
                child: Row(children: [
                  Icon(Icons.star_outline_rounded,
                      color: Colors.white.withValues(alpha: 0.85), size: 18),
                  const SizedBox(width: 10),
                  Text('Favorite',
                      style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.90),
                          fontSize: 14,
                          letterSpacing: 0.3)),
                ]),
              ),
            ],
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          // ── Animated background ─────────────────────────────────
          if (_bgAnim != null)
            AnimatedBuilder(
              animation: _bgAnim!,
              builder: (context, child) => CustomPaint(
                painter: _WeatherBgPainter(
                  colors: _bgColors,
                  condition: _currentWeather?.condition ?? '',
                  isNight: _isNight,
                  animValue: _bgAnim!.value,
                ),
              ),
            )
          else
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: _bgColors,
                ),
              ),
            ),
          // ── Content ─────────────────────────────────────────────
          SafeArea(
            top: false,
            child: _isLoading
                ? const _WeatherLoadingOverlay()
                : _errorMessage != null
                    ? _buildError()
                    : RefreshIndicator(
                        onRefresh: _fetchWeatherByLocation,
                        color: Colors.white,
                        backgroundColor: Colors.black38,
                        child: SingleChildScrollView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          child: Column(children: [
                            _buildHeader(),
                            const SizedBox(height: 24),
                            _buildHourlyDescCard(),
                            const SizedBox(height: 14),
                            _buildSunMoonCard(),
                            const SizedBox(height: 14),
                            _buildTenDayCard(),
                            const SizedBox(height: 14),
                            _buildMapCard(),
                            const SizedBox(height: 14),
                            _buildDetailsGrid(),
                            const SizedBox(height: 40),
                          ]),
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  // ── ERROR ────────────────────────────────────────────────────────

  Widget _buildError() {
    return Center(
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        const Icon(Icons.cloud_off, size: 64, color: Colors.white70),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Text(_errorMessage!,
              style: const TextStyle(color: Colors.white, fontSize: 16),
              textAlign: TextAlign.center),
        ),
        const SizedBox(height: 24),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.white.withValues(alpha: 0.2),
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20)),
          ),
          icon: const Icon(Icons.refresh, size: 18),
          label: const Text('Retry GPS'),
          onPressed: _fetchWeatherByLocation,
        ),
        const SizedBox(height: 12),
        TextButton(
          onPressed: _openSearch,
          child: const Text('Search for a city',
              style: TextStyle(color: Colors.white70)),
        ),
      ]),
    );
  }

  // ── HEADER ───────────────────────────────────────────────────────

  Widget _buildHeader() {
    final now = DateTime.now();
    final dateStr = DateFormat('EEEE, d MMMM').format(now);
    final timeStr = DateFormat('HH:mm').format(now);
    final highT = (_currentWeather!.temperature + 5).toStringAsFixed(0);
    final lowT = (_currentWeather!.temperature - 2).toStringAsFixed(0);

    return Padding(
      padding: const EdgeInsets.only(top: 72),
      child: Column(children: [
        // Date & time
        Text(
          '$dateStr  ·  $timeStr',
          style: TextStyle(
              fontSize: 14,
              color: Colors.white.withValues(alpha: 0.75),
              fontWeight: FontWeight.w400,
              letterSpacing: 0.3),
        ),
        const SizedBox(height: 6),
        // City
        Text(
          _currentWeather!.cityName,
          style: const TextStyle(
              fontSize: 34,
              fontWeight: FontWeight.w400,
              color: Colors.white,
              letterSpacing: 0.2),
        ),
        const SizedBox(height: 2),
        // Huge temperature
        Text(
          '${_currentWeather!.temperature.toStringAsFixed(0)}°',
          style: const TextStyle(
              fontSize: 96,
              fontWeight: FontWeight.w200,
              color: Colors.white,
              height: 0.9),
        ),
        const SizedBox(height: 4),
        // Condition
        Text(
          _currentWeather!.condition,
          style: const TextStyle(
              fontSize: 22, fontWeight: FontWeight.w400, color: Colors.white),
        ),
        const SizedBox(height: 4),
        // H/L
        Text(
          'H:$highT°  L:$lowT°',
          style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w500,
              color: Colors.white),
        ),
        const SizedBox(height: 10),
        // AQI badge + heart toggle
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Invisible spacer on left mirrors heart+gap on right → AQI pill stays centred
            if (_currentWeather != null) const SizedBox(width: 36),
            if (_aqiData != null)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                decoration: BoxDecoration(
                  color: _aqiColor(_aqiData!.aqi).withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                      color: _aqiColor(_aqiData!.aqi).withValues(alpha: 0.6),
                      width: 1),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.air, size: 14, color: _aqiColor(_aqiData!.aqi)),
                  const SizedBox(width: 5),
                  Text(
                    'AQI ${_aqiData!.aqi}  ·  ${_aqiData!.label}',
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _aqiColor(_aqiData!.aqi)),
                  ),
                ]),
              ),
            if (_currentWeather != null) ...[
              const SizedBox(width: 10),
              GestureDetector(
                onTap: () {
                  final city = _currentWeather!.cityName;
                  final isFav = _favoriteCities.any(
                      (c) => c.toLowerCase() == city.toLowerCase());
                  if (isFav) {
                    _removeFavoriteCity(city);
                  } else {
                    _addFavoriteCity(city);
                  }
                },
                child: Icon(
                  _favoriteCities.any((c) =>
                          c.toLowerCase() ==
                          _currentWeather!.cityName.toLowerCase())
                      ? Icons.favorite
                      : Icons.favorite_border,
                  size: 26,
                  color: _favoriteCities.any((c) =>
                          c.toLowerCase() ==
                          _currentWeather!.cityName.toLowerCase())
                      ? Colors.redAccent
                      : Colors.white,
                ),
              ),
            ],
          ],
        ),
      ]),
    );
  }

  // ── HOURLY + DESCRIPTION CARD ────────────────────────────────────

  Widget _buildHourlyDescCard() {
    if (_forecast == null || _forecast!.forecasts.isEmpty) {
      return const SizedBox.shrink();
    }
    final items = _forecast!.forecasts.take(8).toList();

    return _glassCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          child: Text(
            _condDescription(),
            style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w400,
                color: Colors.white.withValues(alpha: 0.9),
                height: 1.35),
          ),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: Divider(
              color: Colors.white24, height: 0.5, thickness: 0.5),
        ),
        SizedBox(
          height: 90,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            itemCount: items.length,
            itemBuilder: (_, i) {
              final item = items[i];
              final timeLabel = i == 0
                  ? 'Now'
                  : DateFormat('ha').format(item.timestamp).toLowerCase();
              return SizedBox(
                width: 64,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    Text(timeLabel,
                        style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: Colors.white)),
                    _condIcon(item.condition, size: 22),
                    Text('${item.temperature.toStringAsFixed(0)}°',
                        style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w500,
                            color: Colors.white)),
                  ],
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 12),
      ]),
    );
  }

  // ── SUN / MOON CARD ──────────────────────────────────────────────

  Widget _buildSunMoonCard() {
    return _glassCard(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: _isNight ? _buildMoonInfo() : _buildSunInfo(),
      ),
    );
  }

  Widget _buildSunInfo() {
    final sunrise = _currentWeather?.sunrise;
    final sunset = _currentWeather?.sunset;
    final riseStr =
        sunrise != null ? DateFormat('HH:mm').format(sunrise) : '--:--';
    final setStr =
        sunset != null ? DateFormat('HH:mm').format(sunset) : '--:--';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _cardHeader(Icons.wb_sunny_outlined, 'SUNRISE & SUNSET'),
        const SizedBox(height: 10),
        SizedBox(
          height: 72,
          width: double.infinity,
          child: CustomPaint(
            painter: _SunArcPainter(progress: _sunProgress),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _sunTimeLabel('↑ $riseStr', 'Sunrise'),
            _sunTimeLabel('↓ $setStr', 'Sunset'),
          ],
        ),
      ],
    );
  }

  Widget _sunTimeLabel(String top, String bottom) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(top,
              style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Colors.white)),
          Text(bottom,
              style: TextStyle(
                  fontSize: 12,
                  color: Colors.white.withValues(alpha: 0.65))),
        ],
      );

  Widget _buildMoonInfo() {
    return Row(children: [
      Text(
        _moonPhaseEmoji,
        style: const TextStyle(fontSize: 52),
      ),
      const SizedBox(width: 20),
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _cardHeader(Icons.nightlight, 'MOON PHASE'),
        const SizedBox(height: 8),
        Text(
          _moonPhaseName,
          style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w500,
              color: Colors.white),
        ),
        const SizedBox(height: 4),
        Text(
          '${(_moonPhase * 100).toStringAsFixed(0)}% of cycle',
          style: TextStyle(
              fontSize: 14, color: Colors.white.withValues(alpha: 0.65)),
        ),
      ]),
    ]);
  }

  // ── 10-DAY FORECAST ──────────────────────────────────────────────

  Widget _buildTenDayCard() {
    if (_forecast == null || _forecast!.forecasts.isEmpty) {
      return const SizedBox.shrink();
    }

    final Map<String, List<ForecastItem>> grouped = {};
    for (var item in _forecast!.forecasts) {
      final key = DateFormat('yyyy-MM-dd').format(item.timestamp);
      grouped.putIfAbsent(key, () => []).add(item);
    }
    final days = grouped.keys.take(10).toList();

    final allT = _forecast!.forecasts.map((i) => i.temperature);
    final gMin = allT.reduce((a, b) => a < b ? a : b);
    final gMax = allT.reduce((a, b) => a > b ? a : b);
    final gRange = (gMax - gMin).clamp(1.0, double.infinity);

    return _glassCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SizedBox(height: 4),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: _cardHeader(Icons.calendar_today_outlined, '10-DAY FORECAST'),
        ),
        const SizedBox(height: 8),
        const Divider(
            color: Colors.white24, height: 0.5, thickness: 0.5),
        ...List.generate(days.length, (idx) {
          final key = days[idx];
          final items = grouped[key]!;
          final date = DateTime.parse(key);
          final isToday =
              DateFormat('yyyy-MM-dd').format(DateTime.now()) == key;
          final minT = items
              .map((i) => i.temperature)
              .reduce((a, b) => a < b ? a : b);
          final maxT = items
              .map((i) => i.temperature)
              .reduce((a, b) => a > b ? a : b);
          final mid = items[items.length ~/ 2];
          final hasRain = mid.condition.toLowerCase().contains('rain') ||
              mid.condition.toLowerCase().contains('drizzle');
          final barLeft = (minT - gMin) / gRange;
          final barWidth = ((maxT - minT) / gRange).clamp(0.05, 1.0);

          return Column(children: [
            Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: 16, vertical: 9),
              child: Row(children: [
                SizedBox(
                  width: 52,
                  child: Text(
                    isToday ? 'Today' : DateFormat('EEE').format(date),
                    style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w500,
                        color: Colors.white),
                  ),
                ),
                _condIcon(mid.condition, size: 24),
                if (hasRain) ...[
                  const SizedBox(width: 4),
                  const Text('60%',
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFF5BAADC))),
                ],
                const Spacer(),
                Text('${minT.toStringAsFixed(0)}°',
                    style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w500,
                        color: Colors.white.withValues(alpha: 0.45))),
                const SizedBox(width: 8),
                Expanded(
                  child: LayoutBuilder(builder: (_, c) {
                    final w = c.maxWidth;
                    final lp = barLeft.clamp(0.0, 1.0) * w;
                    final bw = (barWidth * w).clamp(8.0, w);
                    return Stack(
                      alignment: Alignment.centerLeft,
                      children: [
                        Container(
                          height: 4,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        Positioned(
                          left: lp,
                          child: Container(
                            width: bw,
                            height: 4,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(colors: [
                                Colors.yellow.shade400,
                                Colors.orange.shade500,
                              ]),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                      ],
                    );
                  }),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 34,
                  child: Text('${maxT.toStringAsFixed(0)}°',
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w500,
                          color: Colors.white)),
                ),
              ]),
            ),
            if (idx < days.length - 1)
              const Divider(
                  color: Colors.white24,
                  height: 0.5,
                  thickness: 0.5,
                  indent: 16,
                  endIndent: 16),
          ]);
        }),
        const SizedBox(height: 4),
      ]),
    );
  }

  // ── TEMPERATURE MAP CARD ──────────────────────────────────────────

  Widget _buildMapCard() {
    final temp      = _currentWeather!.temperature;
    final lat       = _currentWeather!.lat;
    final lon       = _currentWeather!.lon;
    final cityName  = _currentWeather!.cityName;
    final sunrise   = _currentWeather!.sunrise;
    final sunset    = _currentWeather!.sunset;
    final now       = DateTime.now();
    final isNight   = (sunrise != null && sunset != null)
        ? (now.isBefore(sunrise) || now.isAfter(sunset))
        : (now.hour < 6 || now.hour >= 20);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
            color: Colors.white.withValues(alpha: 0.20), width: 0.5),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Header with glass blur
            ClipRect(
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                child: Container(
                  color: Colors.white.withValues(alpha: 0.10),
                  padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _cardHeader(Icons.thermostat_outlined, 'TEMPERATURE MAP'),
                      Row(children: [
                        // Day / night badge
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: (isNight
                                    ? const Color(0xFF4B6CB7)
                                    : const Color(0xFFFF9A3C))
                                .withValues(alpha: 0.22),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: (isNight
                                      ? const Color(0xFF4B6CB7)
                                      : const Color(0xFFFF9A3C))
                                  .withValues(alpha: 0.55),
                              width: 0.8,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                isNight ? Icons.nights_stay_outlined : Icons.wb_sunny_outlined,
                                color: isNight
                                    ? const Color(0xFF82A8F4)
                                    : const Color(0xFFFFD166),
                                size: 10,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                isNight ? 'NIGHT' : 'DAY',
                                style: TextStyle(
                                  color: isNight
                                      ? const Color(0xFF82A8F4)
                                      : const Color(0xFFFFD166),
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 0.8,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '${temp.toStringAsFixed(0)}°C',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.75),
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            letterSpacing: 0.4,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: _tempBadgeColor(temp).withValues(alpha: 0.20),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: _tempBadgeColor(temp).withValues(alpha: 0.55),
                              width: 0.8,
                            ),
                          ),
                          child: Text(
                            _tempLabel(temp),
                            style: TextStyle(
                              color: _tempBadgeColor(temp),
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ),
                      ]),
                    ],
                  ),
                ),
              ),
            ),
            // ── Tile map
            SizedBox(
              height: 200,
              child: FlutterMap(
                options: MapOptions(
                  initialCenter: LatLng(lat, lon),
                  initialZoom: 8.0,
                  interactionOptions: const InteractionOptions(
                    flags: InteractiveFlag.none,
                  ),
                ),
                children: [
                  // Base: dark CartoDB at night, OSM in daytime
                  if (isNight)
                    TileLayer(
                      urlTemplate:
                          'https://{s}.basemaps.cartocdn.com/dark_all/{z}/{x}/{y}{r}.png',
                      subdomains: const ['a', 'b', 'c', 'd'],
                      userAgentPackageName:
                          'com.example.weather_forecast_app',
                    )
                  else
                    TileLayer(
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName:
                          'com.example.weather_forecast_app',
                    ),
                  // Heat overlay: full vivid colour (red/yellow/green/blue)
                  // at 0.88 opacity — no colour matrix so reds/yellows stay vibrant
                  Opacity(
                    opacity: 0.88,
                    child: TileLayer(
                      urlTemplate:
                          'https://tile.openweathermap.org/map/temp_new/{z}/{x}/{y}.png?appid=${widget.apiKey}',
                    ),
                  ),
                  // Pin
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: LatLng(lat, lon),
                        width: 52,
                        height: 56,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.70),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(
                                    color: Colors.white24, width: 0.5),
                              ),
                              child: Text(
                                cityName,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 8,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 0.5,
                                ),
                                overflow: TextOverflow.ellipsis,
                                maxLines: 1,
                              ),
                            ),
                            Icon(
                              Icons.location_pin,
                              color: isNight
                                  ? const Color(0xFF82A8F4)
                                  : Colors.redAccent,
                              size: 36,
                              shadows: const [
                                Shadow(color: Colors.black54, blurRadius: 8),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Color _tempBadgeColor(double t) {
    if (t <= 0)  return const Color(0xFF60CFFF);
    if (t <= 15) return const Color(0xFF4EEEC8);
    if (t <= 25) return const Color(0xFFFFD166);
    if (t <= 35) return const Color(0xFFFF9A3C);
    return const Color(0xFFFF5C87);
  }

  String _tempLabel(double t) {
    if (t <= 0)  return 'FREEZING';
    if (t <= 15) return 'COOL';
    if (t <= 25) return 'MILD';
    if (t <= 35) return 'WARM';
    return 'HOT';
  }

  // ── DETAILS GRID ─────────────────────────────────────────────────

  Widget _buildDetailsGrid() {
    if (_currentWeather == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(children: [
        Row(children: [
          Expanded(child: _buildWindCard()),
          const SizedBox(width: 12),
          Expanded(child: _buildPrecipCard()),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: _buildFeelsLikeCard()),
          const SizedBox(width: 12),
          Expanded(child: _buildHumidityCard()),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: _buildVisibilityCard()),
          const SizedBox(width: 12),
          Expanded(child: _buildPressureCard()),
        ]),
      ]),
    );
  }

  Widget _buildWindCard() => _detailBox(
        header: _cardHeader(Icons.air, 'WIND'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              const Icon(Icons.navigation,
                  color: Colors.white, size: 24),
              const SizedBox(width: 8),
              Text(
                _currentWeather!.windSpeed.toStringAsFixed(1),
                style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w300,
                    color: Colors.white),
              ),
              const SizedBox(width: 4),
              const Padding(
                padding: EdgeInsets.only(bottom: 3),
                child: Text('m/s',
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w400,
                        color: Colors.white70)),
              ),
            ]),
            const SizedBox(height: 6),
            Text('North',
                style: TextStyle(
                    fontSize: 14,
                    color: Colors.white.withValues(alpha: 0.7))),
          ],
        ),
      );

  Widget _buildPrecipCard() => _detailBox(
        header: _cardHeader(Icons.water_drop_outlined, 'PRECIPITATION'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('0"',
                style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w300,
                    color: Colors.white)),
            Text('in last 24h',
                style: TextStyle(
                    fontSize: 13,
                    color: Colors.white.withValues(alpha: 0.8))),
            const SizedBox(height: 6),
            Text('None in\nnext 10 days',
                style: TextStyle(
                    fontSize: 13,
                    height: 1.3,
                    color: Colors.white.withValues(alpha: 0.65))),
          ],
        ),
      );

  Widget _buildFeelsLikeCard() => _detailBox(
        header: _cardHeader(Icons.thermostat_outlined, 'FEELS LIKE'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('${_currentWeather!.feelsLike.toStringAsFixed(0)}°',
                style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w300,
                    color: Colors.white)),
            const SizedBox(height: 6),
            Text(
              _currentWeather!.feelsLike >= _currentWeather!.temperature
                  ? 'Feels warmer\nthan actual'
                  : 'Similar to\nactual temp',
              style: TextStyle(
                  fontSize: 13,
                  height: 1.3,
                  color: Colors.white.withValues(alpha: 0.75)),
            ),
          ],
        ),
      );

  Widget _buildHumidityCard() {
    final dew = (_currentWeather!.temperature - (100 - _currentWeather!.humidity) / 5.0)
        .toStringAsFixed(0);
    return _detailBox(
      header: _cardHeader(Icons.water_drop, 'HUMIDITY'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text('${_currentWeather!.humidity}%',
              style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w300,
                  color: Colors.white)),
          const SizedBox(height: 6),
          Text('Dew point\n$dew°',
              style: TextStyle(
                  fontSize: 13,
                  height: 1.3,
                  color: Colors.white.withValues(alpha: 0.75))),
        ],
      ),
    );
  }

  Widget _buildVisibilityCard() => _detailBox(
        header: _cardHeader(Icons.visibility_outlined, 'VISIBILITY'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text('10 km',
                style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w300,
                    color: Colors.white)),
            const SizedBox(height: 6),
            Text('Clear\nvisibility',
                style: TextStyle(
                    fontSize: 13,
                    height: 1.3,
                    color: Colors.white.withValues(alpha: 0.75))),
          ],
        ),
      );

  Widget _buildPressureCard() => _detailBox(
        header: _cardHeader(Icons.speed_outlined, 'PRESSURE'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              const Text('1013',
                  style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w300,
                      color: Colors.white)),
              const SizedBox(width: 4),
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text('hPa',
                    style: TextStyle(
                        fontSize: 13,
                        color: Colors.white.withValues(alpha: 0.8))),
              ),
            ]),
            const SizedBox(height: 6),
            Text('Normal\npressure',
                style: TextStyle(
                    fontSize: 13,
                    height: 1.3,
                    color: Colors.white.withValues(alpha: 0.75))),
          ],
        ),
      );

  // ── SHARED HELPERS ───────────────────────────────────────────────

  Widget _glassCard({required Widget child}) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
            color: Colors.white.withValues(alpha: 0.2), width: 0.5),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 25, sigmaY: 25),
          child: child,
        ),
      ),
    );
  }

  Widget _detailBox({required Widget header, required Widget child}) {
    return Container(
      height: 150,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
            color: Colors.white.withValues(alpha: 0.2), width: 0.5),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 25, sigmaY: 25),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                header,
                const SizedBox(height: 8),
                Expanded(child: child),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _cardHeader(IconData icon, String title) {
    return Row(children: [
      Icon(icon, color: Colors.white60, size: 13),
      const SizedBox(width: 5),
      Text(title,
          style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Colors.white.withValues(alpha: 0.6),
              letterSpacing: 0.3)),
    ]);
  }
}

// ────────────────────────────────────────────────────────────────
//  Animated Weather Background CustomPainter
// ────────────────────────────────────────────────────────────────
class _WeatherBgPainter extends CustomPainter {
  final List<Color> colors;
  final String condition;
  final bool isNight;
  final double animValue; // 0–1 repeating

  _WeatherBgPainter({
    required this.colors,
    required this.condition,
    required this.isNight,
    required this.animValue,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // Base gradient
    final bgPaint = Paint();
    final bgRect = Offset.zero & size;
    bgPaint.shader = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: colors,
    ).createShader(bgRect);
    canvas.drawRect(bgRect, bgPaint);

    final cond = condition.toLowerCase();

    if (isNight) {
      _drawStars(canvas, size);
    } else if (cond.contains('rain') || cond.contains('drizzle')) {
      _drawRain(canvas, size);
    } else if (cond.contains('snow')) {
      _drawSnow(canvas, size);
    } else if (cond.contains('thunder')) {
      _drawFloatingBlobs(canvas, size, Colors.indigo.shade900);
    } else if (cond.contains('cloud') ||
        cond.contains('mist') ||
        cond.contains('fog')) {
      _drawClouds(canvas, size);
    } else {
      // Clear / sunny — drifting light blobs
      _drawFloatingBlobs(canvas, size, Colors.lightBlue.shade300);
    }
  }

  void _drawFloatingBlobs(Canvas canvas, Size size, Color blobColor) {
    final blobs = [
      _BlobConfig(
          ox: 0.1, oy: 0.2, r: 0.35, speedX: 0.04, speedY: 0.03, phase: 0),
      _BlobConfig(
          ox: 0.7, oy: 0.15, r: 0.28, speedX: -0.03, speedY: 0.04, phase: 0.25),
      _BlobConfig(
          ox: 0.4, oy: 0.55, r: 0.32, speedX: 0.025, speedY: -0.025, phase: 0.5),
      _BlobConfig(
          ox: 0.85, oy: 0.7, r: 0.22, speedX: -0.04, speedY: 0.02, phase: 0.75),
    ];

    for (final b in blobs) {
      final ax =
          math.sin((animValue * math.pi * 2 + b.phase * math.pi * 2) * b.speedX * 30) *
              size.width * 0.08;
      final ay =
          math.cos((animValue * math.pi * 2 + b.phase * math.pi * 2) * b.speedY * 30) *
              size.height * 0.06;

      final cx = b.ox * size.width + ax;
      final cy = b.oy * size.height + ay;
      final radius = b.r * size.width;

      final paint = Paint()
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 60)
        ..color = blobColor.withValues(alpha: 0.18);
      canvas.drawCircle(Offset(cx, cy), radius, paint);
    }
  }

  void _drawStars(Canvas canvas, Size size) {
    final rng = math.Random(42);
    final paint = Paint()..color = Colors.white;
    for (int i = 0; i < 80; i++) {
      final x = rng.nextDouble() * size.width;
      final y = rng.nextDouble() * size.height * 0.7;
      final twinkle = (math.sin(animValue * math.pi * 2 * 3 + i * 0.7) + 1) / 2;
      paint.color = Colors.white.withValues(alpha: 0.3 + twinkle * 0.55);
      final r = 0.8 + rng.nextDouble() * 1.2;
      canvas.drawCircle(Offset(x, y), r, paint);
    }
    // Soft moon glow
    final glowPaint = Paint()
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 40)
      ..color = Colors.white.withValues(alpha: 0.08);
    canvas.drawCircle(Offset(size.width * 0.75, size.height * 0.12), 80, glowPaint);
  }

  void _drawRain(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.lightBlue.withValues(alpha: 0.25)
      ..strokeWidth = 1.0
      ..strokeCap = StrokeCap.round;

    final rng = math.Random(7);
    for (int i = 0; i < 60; i++) {
      final progress = (animValue + i / 60.0) % 1.0;
      final x = rng.nextDouble() * size.width;
      final startY = progress * (size.height + 30) - 30;
      canvas.drawLine(
        Offset(x - 2, startY),
        Offset(x + 2, startY + 14),
        paint,
      );
    }
  }

  void _drawSnow(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.white.withValues(alpha: 0.55);
    final rng = math.Random(13);
    for (int i = 0; i < 40; i++) {
      final progress = (animValue + i / 40.0) % 1.0;
      final drift = math.sin(progress * math.pi * 2 + i) * 15;
      final x = rng.nextDouble() * size.width + drift;
      final y = progress * (size.height + 20) - 20;
      final r = 2.0 + rng.nextDouble() * 2.5;
      canvas.drawCircle(Offset(x, y), r, paint);
    }
  }

  void _drawClouds(Canvas canvas, Size size) {
    final clouds = [
      _CloudConfig(y: 0.08, speed: 0.012, width: 0.55),
      _CloudConfig(y: 0.18, speed: -0.008, width: 0.4),
      _CloudConfig(y: 0.05, speed: 0.006, width: 0.3),
    ];
    for (final cloud in clouds) {
      final offsetX = (animValue * cloud.speed * size.width * 6) %
          (size.width * cloud.width + size.width);
      _drawCloudShape(
          canvas, size, cloud.y, offsetX - size.width * 0.1, cloud.width);
    }
  }

  void _drawCloudShape(
      Canvas canvas, Size size, double relY, double offsetX, double relW) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.07)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 20);
    final cy = relY * size.height;
    final w = relW * size.width;
    canvas.drawOval(
        Rect.fromCenter(
            center: Offset(w / 2 + offsetX, cy), width: w, height: w * 0.38),
        paint);
    canvas.drawCircle(Offset(w * 0.25 + offsetX, cy - w * 0.07), w * 0.17,
        paint);
    canvas.drawCircle(Offset(w * 0.55 + offsetX, cy - w * 0.1), w * 0.21,
        paint);
  }

  @override
  bool shouldRepaint(_WeatherBgPainter old) =>
      old.animValue != animValue ||
      old.condition != condition ||
      old.isNight != isNight;
}

class _BlobConfig {
  final double ox, oy, r, speedX, speedY, phase;
  const _BlobConfig({
    required this.ox,
    required this.oy,
    required this.r,
    required this.speedX,
    required this.speedY,
    required this.phase,
  });
}

class _CloudConfig {
  final double y;
  final double speed;
  final double width;
  const _CloudConfig({required this.y, required this.speed, required this.width});
}

// ────────────────────────────────────────────────────────────────
//  Sun Arc CustomPainter
// ────────────────────────────────────────────────────────────────
class _SunArcPainter extends CustomPainter {
  final double progress; // 0–1

  const _SunArcPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Arc track
    final trackPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.2)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;

    // Arc rect: center at (w/2, h) so endpoints sit at bottom with 8px margin
    // h*2 - 20 keeps endpoints at cy = h-10, well within the canvas
    final arcRect = Rect.fromLTRB(12, 6, w - 12, h * 2 - 20);
    canvas.drawArc(arcRect, math.pi, math.pi, false, trackPaint);

    // Sun position on arc
    final angle = math.pi + progress * math.pi;
    final rx = (arcRect.width / 2);
    final ry = (arcRect.height / 2);
    final cx = arcRect.center.dx + rx * math.cos(angle);
    final cy = arcRect.center.dy + ry * math.sin(angle);

    // Glow
    final glowPaint = Paint()
      ..color = Colors.yellow.withValues(alpha: 0.3)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);
    canvas.drawCircle(Offset(cx, cy), 12, glowPaint);

    // Sun
    final sunPaint = Paint()
      ..color = const Color(0xFFFDD835)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(cx, cy), 7, sunPaint);

    // Progress arc
    final progressPaint = Paint()
      ..color = Colors.yellow.withValues(alpha: 0.5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawArc(arcRect, math.pi, progress * math.pi, false, progressPaint);
  }

  @override
  bool shouldRepaint(_SunArcPainter old) => old.progress != progress;
}

// ────────────────────────────────────────────────────────────────
//  Full-Page Search Screen
// ────────────────────────────────────────────────────────────────
class SearchPage extends StatefulWidget {
  final WeatherService weatherService;
  final List<String> recentSearches;
  final void Function(String) onRemoveRecent;

  const SearchPage({
    super.key,
    required this.weatherService,
    required this.recentSearches,
    required this.onRemoveRecent,
  });

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();

  List<CitySearchResult> _suggestions = [];
  Timer? _debounce;
  bool _loadingSuggestions = false;
  late List<String> _localRecents;

  @override
  void initState() {
    super.initState();
    _localRecents = List<String>.from(widget.recentSearches);
    _controller.addListener(_onQueryChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => _focusNode.requestFocus());
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onQueryChanged() {
    _debounce?.cancel();
    final q = _controller.text.trim();
    if (q.length < 2) {
      setState(() {
        _suggestions = [];
        _loadingSuggestions = false;
      });
      return;
    }
    setState(() => _loadingSuggestions = true);
    _debounce = Timer(const Duration(milliseconds: 400), () async {
      final results = await widget.weatherService.getSearchSuggestions(q);
      if (mounted) {
        setState(() {
          _suggestions = results;
          _loadingSuggestions = false;
        });
      }
    });
  }

  void _selectCity(String cityName) {
    Navigator.pop(context, cityName);
  }

  void _selectResult(CitySearchResult r) {
    Navigator.pop(context, r.name);
  }

  @override
  Widget build(BuildContext context) {
    final showRecents =
        _controller.text.trim().isEmpty && _localRecents.isNotEmpty;
    final showSuggestions = _suggestions.isNotEmpty;

    return Scaffold(
      backgroundColor: const Color(0xFF0F1C2A),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Top bar ──────────────────────────────────────────
            Padding(
              padding:
                  const EdgeInsets.fromLTRB(8, 12, 16, 8),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back,
                        color: Colors.white, size: 22),
                    onPressed: () => Navigator.pop(context),
                  ),
                  Expanded(
                    child: Container(
                      height: 48,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                            color: Colors.white.withValues(alpha: 0.15),
                            width: 0.5),
                      ),
                      child: TextField(
                        controller: _controller,
                        focusNode: _focusNode,
                        style: const TextStyle(
                            color: Colors.white, fontSize: 16),
                        cursorColor: Colors.white70,
                        textInputAction: TextInputAction.search,
                        onSubmitted: (v) {
                          if (v.trim().isNotEmpty) _selectCity(v.trim());
                        },
                        decoration: InputDecoration(
                          hintText: 'Search city, place...',
                          hintStyle: TextStyle(
                              color: Colors.white.withValues(alpha: 0.4),
                              fontSize: 15),
                          prefixIcon: const Icon(Icons.search,
                              color: Colors.white54, size: 20),
                          suffixIcon: _controller.text.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.close,
                                      color: Colors.white54, size: 18),
                                  onPressed: () {
                                    _controller.clear();
                                    _focusNode.requestFocus();
                                  },
                                )
                              : null,
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 14),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // ── Loading indicator ─────────────────────────────────
            if (_loadingSuggestions)
              const LinearProgressIndicator(
                minHeight: 1.5,
                backgroundColor: Colors.transparent,
                color: Colors.white38,
              ),

            // ── Recent searches ───────────────────────────────────
            if (showRecents) ...[
              Padding(
                padding:
                    const EdgeInsets.fromLTRB(20, 20, 20, 10),
                child: Text(
                  'RECENT SEARCHES',
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Colors.white.withValues(alpha: 0.5),
                      letterSpacing: 0.8),
                ),
              ),
              ...(_localRecents.map((city) => ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 20, vertical: 0),
                    leading: const Icon(Icons.history,
                        color: Colors.white38, size: 20),
                    title: Text(city,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w400)),
                    trailing: IconButton(
                      icon: const Icon(Icons.close,
                          color: Colors.white30, size: 16),
                      onPressed: () {
                        widget.onRemoveRecent(city);
                        setState(() => _localRecents.remove(city));
                      },
                    ),
                    onTap: () => _selectCity(city),
                  ))),
            ],

            // ── Suggestions ───────────────────────────────────────
            if (showSuggestions)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
                child: Text(
                  'SUGGESTIONS',
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Colors.white.withValues(alpha: 0.5),
                      letterSpacing: 0.8),
                ),
              ),
            if (showSuggestions)
              Expanded(
                child: ListView.separated(
                  padding: EdgeInsets.zero,
                  itemCount: _suggestions.length,
                  separatorBuilder: (ctx, i) => Divider(
                      height: 0.5,
                      thickness: 0.5,
                      color: Colors.white.withValues(alpha: 0.08),
                      indent: 56),
                  itemBuilder: (_, i) {
                    final r = _suggestions[i];
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 20, vertical: 2),
                      leading: const Icon(Icons.location_on_outlined,
                          color: Colors.white54, size: 20),
                      title: Text(r.name,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w500)),
                      subtitle: Text(
                        r.state != null && r.state!.isNotEmpty
                            ? '${r.state}, ${r.country}'
                            : r.country,
                        style: TextStyle(
                            fontSize: 13,
                            color: Colors.white.withValues(alpha: 0.5)),
                      ),
                      onTap: () => _selectResult(r),
                    );
                  },
                ),
              ),

            // ── No results placeholder ────────────────────────────
            if (!showRecents &&
                !showSuggestions &&
                !_loadingSuggestions &&
                _controller.text.trim().length >= 2)
              Padding(
                padding: const EdgeInsets.only(top: 60),
                child: Center(
                  child: Text(
                    'No cities found for\n"${_controller.text.trim()}"',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 16,
                        color: Colors.white.withValues(alpha: 0.45),
                        height: 1.5),
                  ),
                ),
              ),

            // ── Empty hint ────────────────────────────────────────
            if (_controller.text.isEmpty && _localRecents.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 60),
                child: Center(
                  child: Column(
                    children: [
                      Icon(Icons.search,
                          size: 48,
                          color: Colors.white.withValues(alpha: 0.15)),
                      const SizedBox(height: 12),
                      Text(
                        'Search for any city or place',
                        style: TextStyle(
                            fontSize: 16,
                            color: Colors.white.withValues(alpha: 0.35)),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ────────────────────────────────────────────────────────────────
//  ManageCitiesPage
// ────────────────────────────────────────────────────────────────

class _CityCardData {
  final String cityName;
  CurrentWeather? weather;
  AQIData? aqi;
  bool loading = true;
  String? error;

  _CityCardData({required this.cityName});
}

class ManageCitiesPage extends StatefulWidget {
  final WeatherService weatherService;
  final List<String> favoriteCities;
  final Future<void> Function(String) onRemove;

  const ManageCitiesPage({
    super.key,
    required this.weatherService,
    required this.favoriteCities,
    required this.onRemove,
  });

  @override
  State<ManageCitiesPage> createState() => _ManageCitiesPageState();
}

class _ManageCitiesPageState extends State<ManageCitiesPage> {
  final List<_CityCardData> _cards = [];

  @override
  void initState() {
    super.initState();
    _buildCards();
  }

  void _buildCards() {
    _cards.clear();
    // Only explicitly saved favourites
    for (final city in widget.favoriteCities) {
      _cards.add(_CityCardData(cityName: city));
    }
    // Kick off async load for each card
    for (final card in _cards) {
      _loadCard(card);
    }
  }

  Future<void> _loadCard(_CityCardData card) async {
    try {
      final result =
          await widget.weatherService.getCompleteWeatherData(card.cityName);
      final weather = result['current'] as CurrentWeather;
      final aqi = await widget.weatherService.getAQI(
        weather.lat,
        weather.lon,
      );
      if (!mounted) return;
      setState(() {
        card.weather = weather;
        card.aqi = aqi;
        card.loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        card.loading = false;
        card.error = 'Unable to load';
      });
    }
  }

  List<Color> _cardGradient(CurrentWeather? w) {
    if (w == null) {
      return const [Color(0xFF2E4057), Color(0xFF3E5370)];
    }
    final cond = w.condition.toLowerCase();
    // Use the city's own sunrise/sunset to determine night for that location
    final now = DateTime.now();
    bool isNight;
    if (w.sunrise != null && w.sunset != null) {
      isNight = now.isBefore(w.sunrise!) || now.isAfter(w.sunset!);
    } else {
      final h = now.hour;
      isNight = h < 6 || h >= 20;
    }
    if (isNight) return const [Color(0xFF0D1B2A), Color(0xFF1A2940)];
    final h = now.hour;
    if (h >= 5 && h < 7) return const [Color(0xFFE8724A), Color(0xFF8B4FA8)];
    if (h >= 17 && h < 20) return const [Color(0xFFD95F4B), Color(0xFF7E538E)];
    if (cond.contains('thunder')) {
      return const [Color(0xFF1C2B3A), Color(0xFF2E3E52)];
    }
    if (cond.contains('rain') || cond.contains('drizzle')) {
      return const [Color(0xFF3A5268), Color(0xFF4A6478)];
    }
    if (cond.contains('snow')) {
      return const [Color(0xFF7BA3BF), Color(0xFF9BBDD4)];
    }
    if (cond.contains('cloud')) {
      return const [Color(0xFF4D6E8A), Color(0xFF60809A)];
    }
    if (cond.contains('mist') || cond.contains('fog')) {
      return const [Color(0xFF6B8FA8), Color(0xFF7EA2BA)];
    }
    return const [Color(0xFF2E86C1), Color(0xFF5DADE2)];
  }

  Color _aqiColor(int aqi) {
    switch (aqi) {
      case 1:
        return const Color(0xFF4CAF50);
      case 2:
        return const Color(0xFF8BC34A);
      case 3:
        return const Color(0xFFFFC107);
      case 4:
        return const Color(0xFFFF5722);
      case 5:
        return const Color(0xFFF44336);
      default:
        return Colors.grey;
    }
  }

  Future<void> _deleteCard(int index) async {
    final card = _cards[index];
    await widget.onRemove(card.cityName);
    setState(() => _cards.removeAt(index));
  }

  Widget _buildCard(_CityCardData card, int index) {
    final gradient = _cardGradient(card.weather);
    final temp = card.weather != null
        ? '${card.weather!.temperature.round()}°'
        : '--°';
    final cond = card.weather?.condition ?? '';
    final aqiLabel = card.aqi != null ? 'AQI ${card.aqi!.aqi} · ${card.aqi!.label}' : '';
    final aqiVal = card.aqi?.aqi ?? 0;

    return Dismissible(
      key: Key('city_${card.cityName}_$index'),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        decoration: BoxDecoration(
          color: Colors.red.shade700,
          borderRadius: BorderRadius.circular(18),
        ),
        child: const Icon(Icons.delete_outline, color: Colors.white, size: 28),
      ),
      onDismissed: (_) => _deleteCard(index),
      child: GestureDetector(
        onTap: () => Navigator.pop(context, card.cityName),
        child: Container(
          height: 110,
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: LinearGradient(
              colors: gradient,
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            boxShadow: [
              BoxShadow(
                color: gradient.last.withValues(alpha: 0.45),
                blurRadius: 14,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 0, sigmaY: 0),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                child: card.loading
                    ? const Center(
                        child: SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white70,
                          ),
                        ),
                      )
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          // ── Left: city info ──────────────────────
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        card.cityName,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 20,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: -0.3,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                                if (aqiLabel.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: _aqiColor(aqiVal)
                                          .withValues(alpha: 0.25),
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(
                                        color: _aqiColor(aqiVal)
                                            .withValues(alpha: 0.55),
                                        width: 0.8,
                                      ),
                                    ),
                                    child: Text(
                                      aqiLabel,
                                      style: TextStyle(
                                        color: _aqiColor(aqiVal),
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          // ── Right: temp + condition ───────────────
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                temp,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 38,
                                  fontWeight: FontWeight.w200,
                                  letterSpacing: -1,
                                ),
                              ),
                              if (cond.isNotEmpty)
                                Text(
                                  cond,
                                  style: TextStyle(
                                    color:
                                        Colors.white.withValues(alpha: 0.75),
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0D1B2A),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new,
              color: Colors.white, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Favorite Cities',
          style: TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.3,
          ),
        ),
        centerTitle: true,
      ),
      body: _cards.isEmpty
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.location_city,
                      size: 64,
                      color: Colors.white.withValues(alpha: 0.15)),
                  const SizedBox(height: 16),
                  Text(
                    'No saved cities yet.\nTap + to add one.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 16,
                      color: Colors.white.withValues(alpha: 0.4),
                      height: 1.6,
                    ),
                  ),
                ],
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.only(top: 12, bottom: 100),
              itemCount: _cards.length,
              itemBuilder: (ctx, i) => _buildCard(_cards[i], i),
            ),
    );
  }
}

// ────────────────────────────────────────────────────────────────
//  Weather Loading Overlay
// ────────────────────────────────────────────────────────────────

class _WeatherLoadingOverlay extends StatefulWidget {
  const _WeatherLoadingOverlay();

  @override
  State<_WeatherLoadingOverlay> createState() => _WeatherLoadingOverlayState();
}

class _WeatherLoadingOverlayState extends State<_WeatherLoadingOverlay>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) => Stack(
        children: [
          CustomPaint(
            painter: _WeatherLoadingPainter(_ctrl.value),
            child: const SizedBox.expand(),
          ),
          Align(
            alignment: const Alignment(0, 0.72),
            child: Text(
              'Loading weather...',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.60),
                fontSize: 15,
                fontWeight: FontWeight.w300,
                letterSpacing: 3.0,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ────────────────────────────────────────────────────────────────
//  Weather Loading Painter
// ────────────────────────────────────────────────────────────────

class _WeatherLoadingPainter extends CustomPainter {
  final double animValue; // 0.0 → 1.0 per orbit

  const _WeatherLoadingPainter(this.animValue);

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final orbitR = math.min(cx, cy) * 0.30;

    // Sun angle: starts at top (−π/2), travels clockwise
    final sunAngle = -math.pi / 2 + animValue * 2 * math.pi;
    final moonAngle = sunAngle + math.pi;

    // ── Fixed calm deep-sky background (no colour flash) ─────────
    const skyTop = Color(0xFF0D1B2A);
    const skyBot = Color(0xFF1C3150);

    final bgRect = Rect.fromLTWH(0, 0, size.width, size.height);
    canvas.drawRect(
      bgRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [skyTop, skyBot],
        ).createShader(bgRect),
    );

    // ── Softly twinkling stars (always visible, no flash) ────────
    final rng = math.Random(7);
    final starPaint = Paint();
    for (int i = 0; i < 30; i++) {
      final sx = rng.nextDouble() * size.width;
      final sy = rng.nextDouble() * size.height * 0.85;
      final sr = 0.6 + rng.nextDouble() * 1.4;
      // gentle twinkle — stays between 0.15 and 0.55, never dramatic
      final twinkle = 0.15 +
          0.40 *
              (0.5 +
                  0.5 *
                      math.sin(animValue * 2 * math.pi *
                              (0.8 + rng.nextDouble() * 1.6) +
                          i.toDouble()));
      starPaint.color = Colors.white.withValues(alpha: twinkle);
      canvas.drawCircle(Offset(sx, sy), sr, starPaint);
    }

    // ── Orbit track ──────────────────────────────────────────────
    canvas.drawCircle(
      Offset(cx, cy),
      orbitR,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.1)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    // ── Clouds (soft, fixed opacity — no flash) ───────────────────
    _drawCloud(canvas, Offset(cx - orbitR * 0.75, cy - orbitR * 0.35), 1.0, 0.22);
    _drawCloud(canvas, Offset(cx + orbitR * 0.6,  cy - orbitR * 0.55), 0.75, 0.18);
    _drawCloud(canvas, Offset(cx - orbitR * 0.3,  cy + orbitR * 0.15), 0.6, 0.14);

    // ── Moon (crescent) ──────────────────────────────────────────
    final moonX = cx + orbitR * math.cos(moonAngle);
    final moonY = cy + orbitR * math.sin(moonAngle);
    const moonR = 10.0;
    canvas.drawCircle(
        Offset(moonX, moonY), moonR, Paint()..color = const Color(0xFFE8E8D0));
    canvas.drawCircle(
        Offset(moonX + moonR * 0.45, moonY - moonR * 0.1),
        moonR * 0.82,
        Paint()..color = const Color(0xFF0D1B2A).withValues(alpha: 0.92));

    // ── Sun glow ─────────────────────────────────────────────────
    final sunX = cx + orbitR * math.cos(sunAngle);
    final sunY = cy + orbitR * math.sin(sunAngle);
    const sunR = 13.0;
    canvas.drawCircle(
      Offset(sunX, sunY),
      sunR * 2.2,
      Paint()
        ..color = const Color(0xFFFFD700).withValues(alpha: 0.18)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 22),
    );
    canvas.drawCircle(
      Offset(sunX, sunY),
      sunR * 1.5,
      Paint()
        ..color = const Color(0xFFFFD700).withValues(alpha: 0.28)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
    );

    // ── Sun rays (slow self-spin) ────────────────────────────────
    final rayPaint = Paint()
      ..color = const Color(0xFFFFE066).withValues(alpha: 0.85)
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;
    for (int i = 0; i < 8; i++) {
      final ra = i * math.pi / 4 + animValue * 2 * math.pi * 0.25;
      canvas.drawLine(
        Offset(sunX + (sunR + 5) * math.cos(ra), sunY + (sunR + 5) * math.sin(ra)),
        Offset(sunX + (sunR + 13) * math.cos(ra), sunY + (sunR + 13) * math.sin(ra)),
        rayPaint,
      );
    }

    // ── Sun body ─────────────────────────────────────────────────
    canvas.drawCircle(
      Offset(sunX, sunY),
      sunR,
      Paint()
        ..shader = RadialGradient(
          colors: [const Color(0xFFFFE97F), const Color(0xFFFF9B00)],
        ).createShader(
            Rect.fromCircle(center: Offset(sunX, sunY), radius: sunR)),
    );

  }

  void _drawCloud(Canvas canvas, Offset c, double scale, double alpha) {
    if (alpha <= 0.01) return;
    final p = Paint()..color = Colors.white.withValues(alpha: alpha * 0.9);
    final r = 13.0 * scale;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
            center: Offset(c.dx, c.dy + r * 0.45),
            width: r * 3.2,
            height: r * 1.1),
        Radius.circular(r * 0.55),
      ),
      p,
    );
    canvas.drawCircle(c, r, p);
    canvas.drawCircle(Offset(c.dx + r * 0.85, c.dy + r * 0.15), r * 0.78, p);
    canvas.drawCircle(Offset(c.dx - r * 0.65, c.dy + r * 0.2), r * 0.68, p);
  }

  @override
  bool shouldRepaint(_WeatherLoadingPainter old) =>
      old.animValue != animValue;
}