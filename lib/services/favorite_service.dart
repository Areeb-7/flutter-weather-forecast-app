import 'package:shared_preferences/shared_preferences.dart';

/// Service for managing favorite cities using SharedPreferences
class FavoriteService {
  static const String _favoriteCitiesKey = 'favorite_cities';

  /// Adds a city to the favorites list
  /// 
  /// [city] - The name of the city to add
  /// 
  /// Returns true if the city was added successfully, false if it already exists
  Future<bool> addFavoriteCity(String city) async {
    if (city.trim().isEmpty) {
      return false;
    }

    final prefs = await SharedPreferences.getInstance();
    final favorites = await getFavoriteCities();

    // Check if city already exists (case-insensitive)
    final cityLower = city.trim().toLowerCase();
    if (favorites.any((c) => c.toLowerCase() == cityLower)) {
      return false;
    }

    favorites.add(city.trim());
    return await prefs.setStringList(_favoriteCitiesKey, favorites);
  }

  /// Removes a city from the favorites list
  /// 
  /// [city] - The name of the city to remove
  /// 
  /// Returns true if the city was removed successfully
  Future<bool> removeFavoriteCity(String city) async {
    final prefs = await SharedPreferences.getInstance();
    final favorites = await getFavoriteCities();

    // Remove city (case-insensitive)
    final cityLower = city.trim().toLowerCase();
    favorites.removeWhere((c) => c.toLowerCase() == cityLower);

    return await prefs.setStringList(_favoriteCitiesKey, favorites);
  }

  /// Gets the list of favorite cities
  /// 
  /// Returns a list of favorite city names
  Future<List<String>> getFavoriteCities() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(_favoriteCitiesKey) ?? [];
  }

  /// Checks if a city is in the favorites list
  /// 
  /// [city] - The name of the city to check
  /// 
  /// Returns true if the city is a favorite
  Future<bool> isFavoriteCity(String city) async {
    final favorites = await getFavoriteCities();
    final cityLower = city.trim().toLowerCase();
    return favorites.any((c) => c.toLowerCase() == cityLower);
  }

  /// Clears all favorite cities
  /// 
  /// Returns true if cleared successfully
  Future<bool> clearFavorites() async {
    final prefs = await SharedPreferences.getInstance();
    return await prefs.remove(_favoriteCitiesKey);
  }

  /// Gets the count of favorite cities
  /// 
  /// Returns the number of favorite cities
  Future<int> getFavoritesCount() async {
    final favorites = await getFavoriteCities();
    return favorites.length;
  }
}
