import 'dart:convert';
import 'package:http/http.dart' as http;

/// Exception thrown when weather data cannot be fetched
class WeatherException implements Exception {
  final String message;
  WeatherException(this.message);

  @override
  String toString() => message;
}

/// Model for AQI (Air Quality Index) data
class AQIData {
  final int aqi; // 1=Good 2=Fair 3=Moderate 4=Poor 5=Very Poor
  final double pm25;
  final double pm10;
  final double o3;

  AQIData({
    required this.aqi,
    required this.pm25,
    required this.pm10,
    required this.o3,
  });

  factory AQIData.fromJson(Map<String, dynamic> json) {
    final item = (json['list'] as List).first as Map<String, dynamic>;
    final comp = item['components'] as Map<String, dynamic>;
    return AQIData(
      aqi: (item['main']['aqi'] as num).toInt(),
      pm25: (comp['pm2_5'] as num).toDouble(),
      pm10: (comp['pm10'] as num).toDouble(),
      o3: (comp['o3'] as num).toDouble(),
    );
  }

  String get label {
    switch (aqi) {
      case 1: return 'Good';
      case 2: return 'Fair';
      case 3: return 'Moderate';
      case 4: return 'Poor';
      case 5: return 'Very Poor';
      default: return 'N/A';
    }
  }
}

/// Model for current weather data
class CurrentWeather {
  final String cityName;
  final double temperature;
  final double feelsLike;
  final int humidity;
  final double windSpeed;
  final String condition;
  final String description;
  final String icon;
  final DateTime timestamp;
  final DateTime? sunrise;
  final DateTime? sunset;
  final double lat;
  final double lon;

  CurrentWeather({
    required this.cityName,
    required this.temperature,
    required this.feelsLike,
    required this.humidity,
    required this.windSpeed,
    required this.condition,
    required this.description,
    required this.icon,
    required this.timestamp,
    this.sunrise,
    this.sunset,
    this.lat = 0.0,
    this.lon = 0.0,
  });

  factory CurrentWeather.fromJson(Map<String, dynamic> json) {
    final iconCode = json['weather'][0]['icon'] as String;
    final sys = json['sys'] as Map<String, dynamic>?;
    final coord = json['coord'] as Map<String, dynamic>?;

    return CurrentWeather(
      cityName: json['name'] as String,
      temperature: (json['main']['temp'] as num).toDouble(),
      feelsLike: (json['main']['feels_like'] as num).toDouble(),
      humidity: json['main']['humidity'] as int,
      windSpeed: (json['wind']['speed'] as num).toDouble(),
      condition: json['weather'][0]['main'] as String,
      description: json['weather'][0]['description'] as String,
      icon: iconCode,
      timestamp: DateTime.fromMillisecondsSinceEpoch((json['dt'] as int) * 1000),
      sunrise: sys?['sunrise'] != null
          ? DateTime.fromMillisecondsSinceEpoch((sys!['sunrise'] as int) * 1000)
          : null,
      sunset: sys?['sunset'] != null
          ? DateTime.fromMillisecondsSinceEpoch((sys!['sunset'] as int) * 1000)
          : null,
      lat: coord != null ? (coord['lat'] as num).toDouble() : 0.0,
      lon: coord != null ? (coord['lon'] as num).toDouble() : 0.0,
    );
  }

  /// Returns the icon URL for the weather condition
  String get iconUrl => 'https://openweathermap.org/img/wn/$icon@2x.png';
}

/// Model for forecast item (3-hour interval)
class ForecastItem {
  final DateTime timestamp;
  final double temperature;
  final double feelsLike;
  final int humidity;
  final double windSpeed;
  final String condition;
  final String description;
  final String icon;

  ForecastItem({
    required this.timestamp,
    required this.temperature,
    required this.feelsLike,
    required this.humidity,
    required this.windSpeed,
    required this.condition,
    required this.description,
    required this.icon,
  });

  factory ForecastItem.fromJson(Map<String, dynamic> json) {
    return ForecastItem(
      timestamp: DateTime.fromMillisecondsSinceEpoch(
        (json['dt'] as int) * 1000,
      ),
      temperature: (json['main']['temp'] as num).toDouble(),
      feelsLike: (json['main']['feels_like'] as num).toDouble(),
      humidity: json['main']['humidity'] as int,
      windSpeed: (json['wind']['speed'] as num).toDouble(),
      condition: json['weather'][0]['main'] as String,
      description: json['weather'][0]['description'] as String,
      icon: json['weather'][0]['icon'] as String,
    );
  }

  /// Returns the icon URL for the weather condition
  String get iconUrl => 'https://openweathermap.org/img/wn/$icon@2x.png';
}

/// Model for 5-day weather forecast
class WeatherForecast {
  final String cityName;
  final List<ForecastItem> forecasts;

  WeatherForecast({
    required this.cityName,
    required this.forecasts,
  });

  factory WeatherForecast.fromJson(Map<String, dynamic> json) {
    final List<dynamic> list = json['list'] as List<dynamic>;
    final forecasts = list
        .map((item) => ForecastItem.fromJson(item as Map<String, dynamic>))
        .toList();

    return WeatherForecast(
      cityName: json['city']['name'] as String,
      forecasts: forecasts,
    );
  }
}

/// Service class for fetching weather data from OpenWeatherMap API
class WeatherService {
  final String apiKey;
  static const String _baseUrl = 'https://api.openweathermap.org/data/2.5';

  WeatherService({required this.apiKey});

  /// Fetches current weather data for a city
  /// 
  /// [cityName] - Name of the city to fetch weather for
  /// 
  /// Returns [CurrentWeather] object with temperature, humidity, wind speed, etc.
  /// 
  /// Throws [WeatherException] if the city is not found or API request fails
  Future<CurrentWeather> getCurrentWeather(String cityName) async {
    if (cityName.trim().isEmpty) {
      throw WeatherException('City name cannot be empty');
    }

    final url = Uri.parse(
      '$_baseUrl/weather?q=$cityName&appid=$apiKey&units=metric',
    );

    try {
      final response = await http.get(url);

      if (response.statusCode == 200) {
        final data = json.decode(response.body) as Map<String, dynamic>;
        return CurrentWeather.fromJson(data);
      } else if (response.statusCode == 404) {
        throw WeatherException('City "$cityName" not found');
      } else if (response.statusCode == 401) {
        throw WeatherException('Invalid API key');
      } else {
        final data = json.decode(response.body) as Map<String, dynamic>;
        final message = data['message'] ?? 'Failed to fetch weather data';
        throw WeatherException('Error: $message');
      }
    } catch (e) {
      if (e is WeatherException) {
        rethrow;
      }
      throw WeatherException('Network error: ${e.toString()}');
    }
  }

  /// Fetches 5-day weather forecast for a city (3-hour intervals)
  /// 
  /// [cityName] - Name of the city to fetch forecast for
  /// 
  /// Returns [WeatherForecast] object containing list of forecast items
  /// 
  /// Throws [WeatherException] if the city is not found or API request fails
  Future<WeatherForecast> getFiveDayForecast(String cityName) async {
    if (cityName.trim().isEmpty) {
      throw WeatherException('City name cannot be empty');
    }

    final url = Uri.parse(
      '$_baseUrl/forecast?q=$cityName&appid=$apiKey&units=metric',
    );

    try {
      final response = await http.get(url);

      if (response.statusCode == 200) {
        final data = json.decode(response.body) as Map<String, dynamic>;
        return WeatherForecast.fromJson(data);
      } else if (response.statusCode == 404) {
        throw WeatherException('City "$cityName" not found');
      } else if (response.statusCode == 401) {
        throw WeatherException('Invalid API key');
      } else {
        final data = json.decode(response.body) as Map<String, dynamic>;
        final message = data['message'] ?? 'Failed to fetch forecast data';
        throw WeatherException('Error: $message');
      }
    } catch (e) {
      if (e is WeatherException) {
        rethrow;
      }
      throw WeatherException('Network error: ${e.toString()}');
    }
  }

  /// Fetches both current weather and 5-day forecast in a single call
  /// 
  /// [cityName] - Name of the city to fetch weather data for
  /// 
  /// Returns a Map with 'current' and 'forecast' keys
  /// 
  /// Throws [WeatherException] if the city is not found or API request fails
  Future<Map<String, dynamic>> getCompleteWeatherData(String cityName) async {
    final current = await getCurrentWeather(cityName);
    final forecast = await getFiveDayForecast(cityName);

    return {
      'current': current,
      'forecast': forecast,
    };
  }

  /// Fetches current weather data by coordinates
  /// 
  /// [lat] - Latitude
  /// [lon] - Longitude
  /// 
  /// Returns [CurrentWeather] object with temperature, humidity, wind speed, etc.
  /// 
  /// Throws [WeatherException] if API request fails
  Future<CurrentWeather> getCurrentWeatherByCoordinates(
      double lat, double lon) async {
    final url = Uri.parse(
      '$_baseUrl/weather?lat=$lat&lon=$lon&appid=$apiKey&units=metric',
    );

    try {
      final response = await http.get(url);

      if (response.statusCode == 200) {
        final data = json.decode(response.body) as Map<String, dynamic>;
        return CurrentWeather.fromJson(data);
      } else if (response.statusCode == 401) {
        throw WeatherException('Invalid API key');
      } else {
        final data = json.decode(response.body) as Map<String, dynamic>;
        final message = data['message'] ?? 'Failed to fetch weather data';
        throw WeatherException('Error: $message');
      }
    } catch (e) {
      if (e is WeatherException) {
        rethrow;
      }
      throw WeatherException('Network error: ${e.toString()}');
    }
  }

  /// Fetches 5-day weather forecast by coordinates
  /// 
  /// [lat] - Latitude
  /// [lon] - Longitude
  /// 
  /// Returns [WeatherForecast] object containing list of forecast items
  /// 
  /// Throws [WeatherException] if API request fails
  Future<WeatherForecast> getFiveDayForecastByCoordinates(
      double lat, double lon) async {
    final url = Uri.parse(
      '$_baseUrl/forecast?lat=$lat&lon=$lon&appid=$apiKey&units=metric',
    );

    try {
      final response = await http.get(url);

      if (response.statusCode == 200) {
        final data = json.decode(response.body) as Map<String, dynamic>;
        return WeatherForecast.fromJson(data);
      } else if (response.statusCode == 401) {
        throw WeatherException('Invalid API key');
      } else {
        final data = json.decode(response.body) as Map<String, dynamic>;
        final message = data['message'] ?? 'Failed to fetch forecast data';
        throw WeatherException('Error: $message');
      }
    } catch (e) {
      if (e is WeatherException) {
        rethrow;
      }
      throw WeatherException('Network error: ${e.toString()}');
    }
  }

  /// Fetches both current weather and 5-day forecast by coordinates
  Future<Map<String, dynamic>> getCompleteWeatherDataByCoordinates(
      double lat, double lon) async {
    final current = await getCurrentWeatherByCoordinates(lat, lon);
    final forecast = await getFiveDayForecastByCoordinates(lat, lon);
    return {'current': current, 'forecast': forecast};
  }

  /// Fetches Air Quality Index (AQI) data for given coordinates
  Future<AQIData?> getAQI(double lat, double lon) async {
    final url = Uri.parse(
      'https://api.openweathermap.org/data/2.5/air_pollution?lat=$lat&lon=$lon&appid=$apiKey',
    );
    try {
      final response = await http.get(url);
      if (response.statusCode == 200) {
        final data = json.decode(response.body) as Map<String, dynamic>;
        return AQIData.fromJson(data);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Returns up to 5 city suggestions for [query] using Geocoding API
  Future<List<CitySearchResult>> getSearchSuggestions(String query) async {
    if (query.trim().length < 2) return [];
    final url = Uri.parse(
      'https://api.openweathermap.org/geo/1.0/direct?q=${Uri.encodeComponent(query.trim())}&limit=5&appid=$apiKey',
    );
    try {
      final response = await http.get(url);
      if (response.statusCode == 200) {
        final list = json.decode(response.body) as List<dynamic>;
        return list
            .map((e) => CitySearchResult.fromJson(e as Map<String, dynamic>))
            .toList();
      }
      return [];
    } catch (_) {
      return [];
    }
  }
}

/// Represents a single geocoding suggestion result
class CitySearchResult {
  final String name;
  final String country;
  final String? state;
  final double lat;
  final double lon;

  const CitySearchResult({
    required this.name,
    required this.country,
    this.state,
    required this.lat,
    required this.lon,
  });

  factory CitySearchResult.fromJson(Map<String, dynamic> json) {
    return CitySearchResult(
      name: json['name'] as String,
      country: json['country'] as String,
      state: json['state'] as String?,
      lat: (json['lat'] as num).toDouble(),
      lon: (json['lon'] as num).toDouble(),
    );
  }

  String get displayName {
    final parts = [name];
    if (state != null && state!.isNotEmpty) parts.add(state!);
    parts.add(country);
    return parts.join(', ');
  }
}
