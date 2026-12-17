import 'package:krishi_smart/core/network/api_client.dart';
import 'package:krishi_smart/features/seller_analytics/data/seller_analytics_models.dart';

class SellerAnalyticsRepository {
  SellerAnalyticsRepository(this._apiClient);

  final ApiClient _apiClient;

  Future<SellerDashboardStats> loadDashboard() async {
    final response = await _apiClient.get('/api/v1/seller/analytics');
    if (response is! Map<String, dynamic>) {
      throw const FormatException('Invalid seller analytics response');
    }

    final trend = (response['sales_trend'] as List)
        .whereType<Map<String, dynamic>>()
        .map(
          (point) => DailySalesPoint(
            date: DateTime.parse(point['date'] as String),
            revenueNpr: (point['revenue_npr'] as num).toDouble(),
            orderCount: (point['order_count'] as num).toInt(),
          ),
        )
        .toList();
    final topProducts = (response['top_products'] as List)
        .whereType<Map<String, dynamic>>()
        .map(
          (row) => ProductSalesRow(
            productId: row['product_id'] as String,
            name: row['name'] as String,
            nameNe: row['name_ne'] as String?,
            revenueNpr: (row['revenue_npr'] as num).toDouble(),
            unitsSold: (row['units_sold'] as num).toDouble(),
          ),
        )
        .toList();
    final inventory = (response['inventory'] as List)
        .whereType<Map<String, dynamic>>()
        .map(
          (row) => InventoryStatusRow(
            productId: row['id'] as String,
            name: row['name'] as String,
            nameNe: row['name_ne'] as String?,
            stockQuantity: (row['stock_quantity'] as num).toDouble(),
            stockUnit: row['stock_unit'] as String,
            priceNpr: (row['price_npr'] as num).toDouble(),
            category: row['category'] as String,
          ),
        )
        .toList();
    final orders = (response['orders'] as List)
        .whereType<Map<String, dynamic>>()
        .map(
          (row) => SellerOrderDetail(
            id: row['id'] as String,
            productName: row['product_name'] as String? ?? '',
            productNameNe: row['product_name_ne'] as String?,
            quantity: (row['quantity'] as num).toDouble(),
            unit: row['unit'] as String? ?? 'kg',
            totalNpr: (row['total_npr'] as num).toDouble(),
            buyerName: row['buyer_name'] as String,
            buyerPhone: row['buyer_phone'] as String,
            buyerAddress: row['buyer_address'] as String,
            buyerLandmark: row['buyer_landmark'] as String?,
            esewaRef: row['esewa_ref'] as String?,
            createdAt: DateTime.parse(row['created_at'] as String),
          ),
        )
        .toList();

    return SellerDashboardStats(
      totalRevenueNpr: (response['total_revenue_npr'] as num).toDouble(),
      orderCount: (response['order_count'] as num).toInt(),
      activeListings: (response['active_listings'] as num).toInt(),
      lowStockCount: (response['low_stock_count'] as num).toInt(),
      outOfStockCount: (response['out_of_stock_count'] as num).toInt(),
      salesTrend: trend,
      topProducts: topProducts,
      inventory: inventory,
      orders: orders,
    );
  }
}
