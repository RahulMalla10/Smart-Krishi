import 'package:krishi_smart/core/database/app_database.dart';
import 'package:krishi_smart/core/errors/app_exception.dart';
import 'package:krishi_smart/core/network/api_client.dart';
import 'package:krishi_smart/features/home/data/product_models.dart';

class SellerReviewRepository {
  SellerReviewRepository(this._database, this._apiClient);

  final AppDatabase _database;
  final ApiClient _apiClient;

  Future<void> submitReview({
    required String sellerId,
    required int rating,
    String? comment,
    String? productId,
  }) async {
    final response = await _apiClient.post(
      '/api/v1/reviews',
      body: {
        'seller_id': sellerId,
        'product_id': productId,
        'rating': rating.clamp(1, 5),
        'comment': comment?.trim().isEmpty ?? true ? null : comment?.trim(),
      },
    );
    final review = _reviewFromApi(response);
    await _database.insertReview(review.toMap());
  }

  Future<List<SellerReview>> getReviewsForSeller(String sellerId) async {
    try {
      final response = await _apiClient.get(
        '/api/v1/reviews',
        queryParameters: {'seller_id': sellerId},
      );
      if (response is! List) {
        throw const FormatException('Invalid review response');
      }
      final reviews = response
          .whereType<Map<String, dynamic>>()
          .map(_reviewFromApi)
          .toList();
      for (final review in reviews) {
        await _database.insertReview(review.toMap());
      }
      return reviews;
    } on NetworkException {
      final rows = await _database.getReviewsForSeller(sellerId);
      return rows.map(SellerReview.fromMap).toList();
    }
  }

  Future<double> getAverageRatingForSeller(String sellerId) async {
    final reviews = await getReviewsForSeller(sellerId);
    if (reviews.isEmpty) return 0;
    return reviews.fold<int>(0, (total, review) => total + review.rating) /
        reviews.length;
  }

  Future<int> getReviewCountForSeller(String sellerId) async {
    return (await getReviewsForSeller(sellerId)).length;
  }

  Future<List<SellerReview>> getReviewsForProduct(String productId) async {
    try {
      final response = await _apiClient.get(
        '/api/v1/reviews',
        queryParameters: {'product_id': productId},
      );
      if (response is! List) {
        throw const FormatException('Invalid review response');
      }
      return response
          .whereType<Map<String, dynamic>>()
          .map(_reviewFromApi)
          .toList();
    } on NetworkException {
      final rows = await _database.getReviewsForProduct(productId);
      return rows.map(SellerReview.fromMap).toList();
    }
  }

  SellerReview _reviewFromApi(Map<String, dynamic> map) {
    return SellerReview(
      id: map['id'] as String,
      sellerId: map['seller_id'] as String,
      buyerId: map['buyer_id'] as String?,
      productId: map['product_id'] as String?,
      rating: (map['rating'] as num).toInt(),
      comment: map['comment'] as String?,
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }
}
