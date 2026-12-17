import 'package:krishi_smart/core/errors/app_exception.dart';
import 'package:krishi_smart/core/network/api_client.dart';

class AgricultureNewsItem {
  const AgricultureNewsItem({
    required this.title,
    required this.link,
    required this.summary,
    required this.publishedAt,
    required this.source,
  });

  final String title;
  final String link;
  final String summary;
  final DateTime? publishedAt;
  final String source;
}

class NewsRepository {
  const NewsRepository(this._apiClient);

  final ApiClient _apiClient;

  Future<List<AgricultureNewsItem>> fetchNepalAgNews({int limit = 24}) async {
    final response = await _apiClient.get(
      '/api/v1/news',
      queryParameters: {'limit': '$limit'},
      authenticated: false,
    );
    if (response is! List) {
      throw const NetworkException('Server returned an invalid news response.');
    }

    return response.map((item) {
      if (item is! Map<String, dynamic>) {
        throw const NetworkException('Server returned an invalid news item.');
      }
      final title = item['title'];
      final link = item['link'];
      final summary = item['summary'];
      final source = item['source'];
      final publishedAt = item['published_at'];
      if (title is! String ||
          link is! String ||
          summary is! String ||
          source is! String ||
          (publishedAt != null && publishedAt is! String)) {
        throw const NetworkException('Server returned an invalid news item.');
      }
      return AgricultureNewsItem(
        title: title,
        link: link,
        summary: summary,
        source: source,
        publishedAt: publishedAt == null
            ? null
            : DateTime.tryParse(publishedAt as String),
      );
    }).toList();
  }
}
