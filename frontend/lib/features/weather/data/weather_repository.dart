import 'package:krishi_smart/core/errors/app_exception.dart';
import 'package:krishi_smart/core/network/api_client.dart';

class WeatherForecast {
  const WeatherForecast({
    required this.locationLabel,
    required this.summary,
    required this.tempC,
    required this.humidity,
    required this.windKph,
    required this.isOfflineFallback,
  });

  final String locationLabel;
  final String summary;
  final double tempC;
  final int humidity;
  final double windKph;
  final bool isOfflineFallback;
}

class DailyForecast {
  const DailyForecast({
    required this.date,
    required this.label,
    required this.tempMinC,
    required this.tempMaxC,
    required this.summary,
    required this.icon,
  });

  final DateTime date;
  final String label;
  final double tempMinC;
  final double tempMaxC;
  final String summary;
  final String icon;
}

class WeatherAlert {
  const WeatherAlert({
    required this.severity,
    required this.title,
    required this.message,
  });

  final String severity;
  final String title;
  final String message;
}

class WeatherBundle {
  const WeatherBundle({
    required this.current,
    required this.daily,
    required this.alerts,
  });

  final WeatherForecast current;
  final List<DailyForecast> daily;
  final List<WeatherAlert> alerts;
}

class WeatherRepository {
  WeatherRepository(this._apiClient);

  final ApiClient _apiClient;

  Future<WeatherBundle> getWeatherBundle({
    double lat = 27.7172,
    double lon = 85.3240,
    String locationLabel = 'Kathmandu',
  }) async {
    try {
      final response = await _apiClient.get(
        '/api/v1/weather',
        authenticated: false,
        queryParameters: {'lat': '$lat', 'lon': '$lon'},
      );
      if (response is! Map<String, dynamic> ||
          response['current'] is! Map<String, dynamic> ||
          response['daily'] is! List) {
        throw const FormatException('Invalid weather response');
      }

      final current = response['current'] as Map<String, dynamic>;
      final forecast = WeatherForecast(
        locationLabel: response['location_label'] as String? ?? locationLabel,
        summary: current['summary'] as String? ?? '—',
        tempC: (current['temp_c'] as num).toDouble(),
        humidity: (current['humidity'] as num).toInt(),
        windKph: (current['wind_kph'] as num).toDouble(),
        isOfflineFallback: false,
      );
      final daily = (response['daily'] as List)
          .whereType<Map<String, dynamic>>()
          .map((row) {
            final date = DateTime.parse(row['date'] as String);
            return DailyForecast(
              date: date,
              label: _weekday(date),
              tempMinC: (row['temp_min_c'] as num).toDouble(),
              tempMaxC: (row['temp_max_c'] as num).toDouble(),
              summary: row['summary'] as String? ?? '',
              icon: row['icon'] as String? ?? '01d',
            );
          })
          .toList();
      return WeatherBundle(
        current: forecast,
        daily: daily,
        alerts: _deriveAlerts(forecast, daily),
      );
    } on NetworkException {
      return _offlineBundle(locationLabel);
    } on ApiException {
      return _offlineBundle(locationLabel);
    }
  }

  Future<WeatherForecast> getForecast({
    double lat = 27.7172,
    double lon = 85.3240,
    String locationLabel = 'Kathmandu',
  }) async {
    final bundle = await getWeatherBundle(
      lat: lat,
      lon: lon,
      locationLabel: locationLabel,
    );
    return bundle.current;
  }

  WeatherBundle _offlineBundle(String locationLabel) {
    const current = WeatherForecast(
      locationLabel: 'Kathmandu',
      summary: 'Live forecast unavailable — offline estimate',
      tempC: 24,
      humidity: 65,
      windKph: 8,
      isOfflineFallback: true,
    );
    final forecast = WeatherForecast(
      locationLabel: locationLabel,
      summary: current.summary,
      tempC: current.tempC,
      humidity: current.humidity,
      windKph: current.windKph,
      isOfflineFallback: true,
    );
    final daily = List.generate(5, (index) {
      final date = DateTime.now().add(Duration(days: index));
      return DailyForecast(
        date: date,
        label: _weekday(date),
        tempMinC: 18 + index.toDouble(),
        tempMaxC: 26 + index.toDouble(),
        summary: index == 0
            ? 'Partly cloudy — estimated'
            : index == 2
            ? 'Light rain possible — estimated'
            : 'Clear — estimated',
        icon: index == 2 ? '10d' : '02d',
      );
    });
    return WeatherBundle(
      current: forecast,
      daily: daily,
      alerts: _deriveAlerts(forecast, daily),
    );
  }

  List<WeatherAlert> _deriveAlerts(
    WeatherForecast current,
    List<DailyForecast> daily,
  ) {
    final alerts = <WeatherAlert>[];
    if (current.tempC >= 35) {
      alerts.add(
        const WeatherAlert(
          severity: 'high',
          title: 'Heat stress',
          message:
              'High temperature — irrigate crops in early morning or evening.',
        ),
      );
    }
    if (current.humidity >= 85) {
      alerts.add(
        const WeatherAlert(
          severity: 'medium',
          title: 'High humidity',
          message:
              'Fungal disease risk rises — scout tomatoes and potatoes for blight.',
        ),
      );
    }
    if (current.windKph >= 40) {
      alerts.add(
        const WeatherAlert(
          severity: 'medium',
          title: 'Strong wind',
          message:
              'Secure greenhouse plastic and delay spraying until winds calm.',
        ),
      );
    }
    if (daily.any((day) => day.summary.toLowerCase().contains('rain'))) {
      alerts.add(
        const WeatherAlert(
          severity: 'info',
          title: 'Rain expected',
          message:
              'Delay urea top-dress; good window for paddy transplant if fields are level.',
        ),
      );
    }
    if (alerts.isEmpty && current.isOfflineFallback) {
      alerts.add(
        const WeatherAlert(
          severity: 'info',
          title: 'Offline estimates',
          message:
              'Live forecasts are unavailable; reconnect to refresh weather.',
        ),
      );
    }
    return alerts;
  }

  String _weekday(DateTime date) {
    const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return names[date.weekday - 1];
  }
}
