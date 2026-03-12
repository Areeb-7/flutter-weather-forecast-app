/// Model class for weather data from OpenWeather API
class WeatherModel {
  final String cityName;
  final double temperature;
  final int humidity;
  final double windSpeed;
  final String description;
  final String icon;

  WeatherModel({
    required this.cityName,
    required this.temperature,
    required this.humidity,
    required this.windSpeed,
    required this.description,
    required this.icon,
  });

  /// Factory constructor to create WeatherModel from JSON
  factory WeatherModel.fromJson(Map<String, dynamic> json) {
    return WeatherModel(
      cityName: json['name'] as String,
      temperature: (json['main']['temp'] as num).toDouble(),
      humidity: json['main']['humidity'] as int,
      windSpeed: (json['wind']['speed'] as num).toDouble(),
      description: json['weather'][0]['description'] as String,
      icon: json['weather'][0]['icon'] as String,
    );
  }

  /// Converts WeatherModel to JSON
  Map<String, dynamic> toJson() {
    return {
      'name': cityName,
      'main': {
        'temp': temperature,
        'humidity': humidity,
      },
      'wind': {
        'speed': windSpeed,
      },
      'weather': [
        {
          'description': description,
          'icon': icon,
        }
      ],
    };
  }

  /// Returns the icon URL for the weather condition
  String get iconUrl => 'https://openweathermap.org/img/wn/$icon@2x.png';

  @override
  String toString() {
    return 'WeatherModel(cityName: $cityName, temperature: $temperature°C, '
        'humidity: $humidity%, windSpeed: $windSpeed m/s, '
        'description: $description, icon: $icon)';
  }
}
