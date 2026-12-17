import 'package:krishi_smart/core/database/app_database.dart';
import 'package:krishi_smart/core/errors/app_exception.dart';
import 'package:krishi_smart/core/images/image_reference.dart';
import 'package:krishi_smart/core/network/api_client.dart';
import 'package:krishi_smart/features/home/data/product_models.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';

class ProductFilters {
  const ProductFilters({
    this.search = '',
    this.category = 'all',
    this.minPrice,
    this.maxPrice,
  });

  final String search;
  final String category;
  final double? minPrice;
  final double? maxPrice;

  @override
  bool operator ==(Object other) =>
      other is ProductFilters &&
      other.search == search &&
      other.category == category &&
      other.minPrice == minPrice &&
      other.maxPrice == maxPrice;

  @override
  int get hashCode => Object.hash(search, category, minPrice, maxPrice);
}

class ProductRepository {
  ProductRepository(this._database, this._apiClient);

  final AppDatabase _database;
  final ApiClient _apiClient;

  Future<List<FarmerProduct>> getListings({
    bool inStockOnly = true,
    String search = '',
    String category = 'all',
    double? minPrice,
    double? maxPrice,
  }) async {
    List<FarmerProduct> products;
    try {
      final queryParameters = <String, String>{'category': category};
      if (search.trim().isNotEmpty) queryParameters['search'] = search.trim();
      if (minPrice != null) queryParameters['min_price'] = '$minPrice';
      if (maxPrice != null) queryParameters['max_price'] = '$maxPrice';
      final response = await _apiClient.get(
        '/api/v1/products',
        queryParameters: queryParameters,
        authenticated: false,
      );
      if (response is! List) {
        throw const FormatException('Invalid product response');
      }
      products = response
          .whereType<Map<String, dynamic>>()
          .map(_productFromApi)
          .toList();
      final unfiltered =
          search.trim().isEmpty &&
          category == 'all' &&
          minPrice == null &&
          maxPrice == null;
      if (unfiltered) {
        await _database.replaceProducts(
          products.map((product) => product.toMap()).toList(),
        );
      } else {
        for (final product in products) {
          await _database.insertProduct(product.toMap());
        }
      }
    } on NetworkException {
      products = (await _database.getProducts())
          .map(FarmerProduct.fromMap)
          .toList();
    }
    if (search.trim().isNotEmpty) {
      products = products
          .where((product) => product.matchesQuery(search))
          .toList();
    }
    if (category != 'all') {
      products = products
          .where((product) => product.category.dbValue == category)
          .toList();
    }
    if (minPrice != null) {
      products = products
          .where((product) => product.priceNpr >= minPrice)
          .toList();
    }
    if (maxPrice != null) {
      products = products
          .where((product) => product.priceNpr <= maxPrice)
          .toList();
    }
    if (inStockOnly) {
      products = products.where((p) => p.inStock).toList();
    }
    return products;
  }

  Future<FarmerProduct?> getById(String id) async {
    try {
      final response = await _apiClient.get(
        '/api/v1/products/$id',
        authenticated: false,
      );
      if (response is! Map<String, dynamic>) {
        throw const FormatException('Invalid product response');
      }
      final product = _productFromApi(response);
      await _database.insertProduct(product.toMap());
      return product;
    } on ApiException catch (error) {
      if (error.statusCode != 404) rethrow;
      await _database.deleteProduct(id);
      return null;
    } on NetworkException {
      final row = await _database.getProductById(id);
      return row == null ? null : FarmerProduct.fromMap(row);
    }
  }

  Future<FarmerProduct> createListing({
    required String name,
    required String nameNe,
    required ProductCategory category,
    required List<XFile> images,
    required double stockQuantity,
    required String stockUnit,
    required double priceNpr,
    String? sellerId,
  }) async {
    if (images.length < 2 || images.length > 5) {
      throw ArgumentError('Upload 2 to 5 photos');
    }
    if (stockQuantity <= 0 || priceNpr <= 0) {
      throw ArgumentError('Stock and price must be greater than zero');
    }

    if (sellerId != null) {
      final currentUser = await _apiClient.get('/api/v1/auth/me');
      if (currentUser is! Map<String, dynamic> ||
          currentUser['id'] != sellerId) {
        throw const AuthException(
          'The signed-in account does not own this listing.',
        );
      }
    }
    final localId = const Uuid().v4();
    final result = await _apiClient.uploadImages(
      '/api/v1/products',
      fields: {
        'name': name.trim(),
        'name_ne': nameNe.trim(),
        'category': category.dbValue,
        'stock_quantity': stockQuantity.toString(),
        'stock_unit': stockUnit,
        'price_npr': priceNpr.toString(),
      },
      images: images,
    );
    final localImagePaths = await saveProductImages(localId, images);
    final remoteProduct = _productFromApi(result);
    final product = FarmerProduct(
      id: remoteProduct.id,
      name: remoteProduct.name,
      nameNe: remoteProduct.nameNe,
      category: remoteProduct.category,
      imagePaths: [...remoteProduct.imagePaths, ...localImagePaths],
      stockQuantity: remoteProduct.stockQuantity,
      stockUnit: remoteProduct.stockUnit,
      priceNpr: remoteProduct.priceNpr,
      sellerId: remoteProduct.sellerId,
      sellerName: remoteProduct.sellerName,
      createdAt: remoteProduct.createdAt,
    );
    await _database.insertProduct(product.toMap());
    return product;
  }

  Future<FarmerProduct> updateListing({
    required String id,
    required String name,
    required String nameNe,
    required ProductCategory category,
    required double stockQuantity,
    required String stockUnit,
    required double priceNpr,
  }) async {
    if (name.trim().isEmpty || nameNe.trim().isEmpty) {
      throw ArgumentError('Enter both product names');
    }
    if (stockQuantity <= 0 || priceNpr <= 0) {
      throw ArgumentError('Stock and price must be greater than zero');
    }

    final response = await _apiClient.patch(
      '/api/v1/products/$id',
      body: {
        'name': name.trim(),
        'name_ne': nameNe.trim(),
        'category': category.dbValue,
        'stock_quantity': stockQuantity,
        'stock_unit': stockUnit,
        'price_npr': priceNpr,
      },
    );
    final product = _productFromApi(response);
    await _database.insertProduct(product.toMap());
    return product;
  }

  Future<MarketplaceOrder> placeOrder({
    required FarmerProduct product,
    required double quantity,
    required String buyerName,
    required String buyerPhone,
    required String buyerAddress,
    String? buyerLandmark,
    String? esewaRef,
  }) async {
    if (quantity <= 0 || quantity > product.stockQuantity) {
      throw ArgumentError('Invalid quantity');
    }

    final response = await _apiClient.post(
      '/api/v1/orders',
      body: {
        'product_id': product.id,
        'quantity': quantity,
        'buyer_name': buyerName.trim(),
        'buyer_phone': buyerPhone.trim(),
        'buyer_address': buyerAddress.trim(),
        'buyer_landmark': buyerLandmark?.trim(),
      },
    );
    final order = MarketplaceOrder(
      id: response['id'] as String,
      productId: response['product_id'] as String,
      quantity: (response['quantity'] as num).toDouble(),
      unit: response['unit'] as String,
      unitPriceNpr: (response['unit_price_npr'] as num).toDouble(),
      totalNpr: (response['total_npr'] as num).toDouble(),
      buyerName: response['buyer_name'] as String,
      buyerPhone: response['buyer_phone'] as String,
      buyerAddress: response['buyer_address'] as String,
      buyerLandmark: response['buyer_landmark'] as String?,
      paymentStatus: response['payment_status'] as String,
      esewaRef: response['esewa_ref'] as String? ?? esewaRef,
      createdAt: DateTime.parse(response['created_at'] as String),
    );
    return order;
  }

  FarmerProduct _productFromApi(Map<String, dynamic> response) {
    final imagePaths = (response['image_paths'] as List)
        .cast<String>()
        .map((path) => _apiClient.resolveUrl(path).toString())
        .toList();
    return FarmerProduct.fromMap({...response, 'image_paths': imagePaths});
  }
}
