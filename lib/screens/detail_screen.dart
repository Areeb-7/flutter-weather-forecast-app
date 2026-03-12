import 'package:flutter/material.dart';
import '../services/weather_service.dart';
import 'package:intl/intl.dart';
import 'package:cached_network_image/cached_network_image.dart';

class DetailScreen extends StatelessWidget {
  final CurrentWeather currentWeather;
  final WeatherForecast forecast;

  const DetailScreen({
    super.key,
    required this.currentWeather,
    required this.forecast,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(currentWeather.cityName),
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: _getBackgroundColors(),
          ),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            child: Column(
              children: [
                _buildCurrentWeatherSection(),
                const SizedBox(height: 16),
                _buildDetailedInfoSection(),
                const SizedBox(height: 16),
                _buildHourlyForecastSection(),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Color> _getBackgroundColors() {
    final condition = currentWeather.condition.toLowerCase();

    if (condition.contains('clear') || condition.contains('sun')) {
      return [Colors.orange.shade400, Colors.orange.shade100];
    } else if (condition.contains('rain') || condition.contains('drizzle') || condition.contains('thunder')) {
      return [Colors.blue.shade700, Colors.blue.shade300];
    } else if (condition.contains('cloud')) {
      return [Colors.grey.shade600, Colors.grey.shade300];
    } else if (condition.contains('snow') || condition.contains('sleet')) {
      return [Colors.lightBlue.shade300, Colors.lightBlue.shade50];
    } else {
      return [Colors.blue.shade400, Colors.blue.shade100];
    }
  }

  Widget _buildCurrentWeatherSection() {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Card(
        elevation: 8,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            children: [
              Text(
                DateFormat('EEEE, MMMM d, yyyy').format(currentWeather.timestamp),
                style: TextStyle(
                  fontSize: 16,
                  color: Colors.grey.shade700,
                ),
              ),
              const SizedBox(height: 16),
              CachedNetworkImage(
                imageUrl: currentWeather.iconUrl,
                width: 120,
                height: 120,
                placeholder: (context, url) => const SizedBox(
                  width: 120,
                  height: 120,
                  child: Center(
                    child: CircularProgressIndicator(),
                  ),
                ),
                errorWidget: (context, url, error) {
                  return const Icon(Icons.wb_sunny, size: 120, color: Colors.amber);
                },
              ),
              const SizedBox(height: 8),
              Text(
                '${currentWeather.temperature.toStringAsFixed(1)}°C',
                style: const TextStyle(
                  fontSize: 56,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                currentWeather.condition,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                currentWeather.description.toUpperCase(),
                style: TextStyle(
                  fontSize: 14,
                  color: Colors.grey.shade600,
                  letterSpacing: 1.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDetailedInfoSection() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      child: Card(
        elevation: 4,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Weather Details',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 20),
              _buildDetailRow(
                Icons.thermostat,
                'Temperature',
                '${currentWeather.temperature.toStringAsFixed(1)}°C',
                Colors.red,
              ),
              const SizedBox(height: 16),
              _buildDetailRow(
                Icons.thermostat_outlined,
                'Feels Like',
                '${currentWeather.feelsLike.toStringAsFixed(1)}°C',
                Colors.orange,
              ),
              const SizedBox(height: 16),
              _buildDetailRow(
                Icons.water_drop,
                'Humidity',
                '${currentWeather.humidity}%',
                Colors.blue,
              ),
              const SizedBox(height: 16),
              _buildDetailRow(
                Icons.air,
                'Wind Speed',
                '${currentWeather.windSpeed.toStringAsFixed(1)} m/s',
                Colors.teal,
              ),
              const SizedBox(height: 16),
              _buildDetailRow(
                Icons.wb_sunny,
                'Condition',
                currentWeather.condition,
                Colors.amber,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDetailRow(IconData icon, String label, String value, Color iconColor) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: iconColor.withOpacity(0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            icon,
            color: iconColor,
            size: 28,
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  color: Colors.grey.shade600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildHourlyForecastSection() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      child: Card(
        elevation: 4,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Hourly Forecast',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 140,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  itemCount: forecast.forecasts.take(12).length,
                  itemBuilder: (context, index) {
                    final item = forecast.forecasts[index];
                    return _buildHourlyItem(item);
                  },
                ),
              ),
              const SizedBox(height: 16),
              const Divider(),
              const SizedBox(height: 16),
              const Text(
                'Detailed Forecast',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: forecast.forecasts.length,
                separatorBuilder: (context, index) => const Divider(height: 24),
                itemBuilder: (context, index) {
                  final item = forecast.forecasts[index];
                  return _buildDetailedForecastItem(item);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHourlyItem(ForecastItem item) {
    return Container(
      width: 100,
      margin: const EdgeInsets.only(right: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.blue.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: Colors.blue.shade100,
          width: 1,
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            DateFormat('HH:mm').format(item.timestamp),
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          CachedNetworkImage(
            imageUrl: item.iconUrl,
            width: 40,
            height: 40,
            placeholder: (context, url) => const SizedBox(
              width: 40,
              height: 40,
              child: Center(
                child: CircularProgressIndicator(strokeWidth:  2),
              ),
            ),
            errorWidget: (context, url, error) {
              return const Icon(Icons.wb_cloudy, size: 40, color: Colors.grey);
            },
          ),
          const SizedBox(height: 8),
          Text(
            '${item.temperature.toStringAsFixed(0)}°C',
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailedForecastItem(ForecastItem item) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            CachedNetworkImage(
              imageUrl: item.iconUrl,
              width: 50,
              height: 50,
              placeholder: (context, url) => const SizedBox(
                width: 50,
                height: 50,
                child: Center(
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
              errorWidget: (context, url, error) {
                return const Icon(Icons.wb_cloudy, size: 50, color: Colors.grey);
              },
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    DateFormat('EEE, MMM d - HH:mm').format(item.timestamp),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    item.description,
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.grey.shade600,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              '${item.temperature.toStringAsFixed(1)}°C',
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _buildSmallDetail(
              Icons.water_drop,
              '${item.humidity}%',
              Colors.blue,
            ),
            _buildSmallDetail(
              Icons.air,
              '${item.windSpeed.toStringAsFixed(1)} m/s',
              Colors.teal,
            ),
            _buildSmallDetail(
              Icons.thermostat_outlined,
              '${item.feelsLike.toStringAsFixed(0)}°C',
              Colors.orange,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSmallDetail(IconData icon, String value, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 4),
        Text(
          value,
          style: TextStyle(
            fontSize: 14,
            color: Colors.grey.shade700,
          ),
        ),
      ],
    );
  }
}
