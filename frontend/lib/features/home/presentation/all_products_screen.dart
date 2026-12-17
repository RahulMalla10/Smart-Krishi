import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:krishi_smart/core/l10n/locale_provider.dart';
import 'package:krishi_smart/core/routing/app_router.dart';
import 'package:krishi_smart/core/widgets/product_showcase.dart';
import 'package:krishi_smart/features/home/data/product_models.dart';
import 'package:krishi_smart/features/home/data/product_repository.dart';
import 'package:krishi_smart/features/home/presentation/home_screen.dart';

class AllProductsScreen extends ConsumerStatefulWidget {
  const AllProductsScreen({super.key, this.categoryKey = 'all'});

  final String categoryKey;

  @override
  ConsumerState<AllProductsScreen> createState() => _AllProductsScreenState();
}

class _AllProductsScreenState extends ConsumerState<AllProductsScreen> {
  final _searchController = TextEditingController();
  Timer? _searchDebounce;
  String _query = '';
  String? _category;
  double? _minPrice;
  double? _maxPrice;

  @override
  void initState() {
    super.initState();
    if (widget.categoryKey != 'all' &&
        ProductCategory.values.any(
          (category) => category.dbValue == widget.categoryKey,
        )) {
      _category = widget.categoryKey;
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 300), () {
      if (mounted) setState(() => _query = value.trim());
    });
  }

  void _clearFilters() {
    _searchDebounce?.cancel();
    _searchController.clear();
    setState(() {
      _query = '';
      _category = null;
      _minPrice = null;
      _maxPrice = null;
    });
  }

  Future<void> _editPriceRange() async {
    final strings = ref.read(stringsProvider);
    final minController = TextEditingController(
      text: _minPrice?.toStringAsFixed(0) ?? '',
    );
    final maxController = TextEditingController(
      text: _maxPrice?.toStringAsFixed(0) ?? '',
    );
    var errorText = '';

    final range = await showDialog<({double? min, double? max})>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          title: Text(strings.t('Price range', 'मूल्य सीमा')),
          content: SizedBox(
            width: (MediaQuery.sizeOf(context).width - 72)
                .clamp(0, 420)
                .toDouble(),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: minController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: strings.t('Minimum (Rs)', 'न्यूनतम (रु)'),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: maxController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: strings.t('Maximum (Rs)', 'अधिकतम (रु)'),
                    border: const OutlineInputBorder(),
                  ),
                ),
                if (errorText.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    errorText,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, (min: null, max: null)),
              child: Text(strings.t('Clear', 'हटाउनुहोस्')),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(strings.t('Cancel', 'रद्द गर्नुहोस्')),
            ),
            FilledButton(
              onPressed: () {
                final min = minController.text.trim().isEmpty
                    ? null
                    : double.tryParse(minController.text.trim());
                final max = maxController.text.trim().isEmpty
                    ? null
                    : double.tryParse(maxController.text.trim());
                if ((minController.text.trim().isNotEmpty && min == null) ||
                    (maxController.text.trim().isNotEmpty && max == null) ||
                    (min != null && min < 0) ||
                    (max != null && max < 0) ||
                    (min != null && max != null && min > max)) {
                  setModalState(
                    () => errorText = strings.t(
                      'Enter valid prices and ensure minimum is not greater than maximum.',
                      'मान्य मूल्य राख्नुहोस् र न्यूनतम अधिकतमभन्दा बढी नहोस्।',
                    ),
                  );
                  return;
                }
                Navigator.pop(context, (min: min, max: max));
              },
              child: Text(strings.t('Apply', 'लागू गर्नुहोस्')),
            ),
          ],
        ),
      ),
    );

    minController.dispose();
    maxController.dispose();
    if (range != null && mounted) {
      setState(() {
        _minPrice = range.min;
        _maxPrice = range.max;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final filters = ProductFilters(
      search: _query,
      category: _category ?? 'all',
      minPrice: _minPrice,
      maxPrice: _maxPrice,
    );
    final productsAsync = ref.watch(productSearchProvider(filters));
    final hasFilters =
        _query.isNotEmpty ||
        _category != null ||
        _minPrice != null ||
        _maxPrice != null;

    return Scaffold(
      appBar: AppBar(title: Text(strings.t('Products', 'उत्पादनहरू'))),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Column(
              children: [
                SearchBar(
                  controller: _searchController,
                  leading: const Icon(Icons.search),
                  hintText: strings.searchHint,
                  onChanged: _onSearchChanged,
                  trailing: [
                    if (_searchController.text.isNotEmpty)
                      IconButton(
                        tooltip: strings.t('Clear search', 'खोज हटाउनुहोस्'),
                        onPressed: () {
                          _searchDebounce?.cancel();
                          _searchController.clear();
                          setState(() => _query = '');
                        },
                        icon: const Icon(Icons.close),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        key: ValueKey(_category ?? 'all'),
                        value: _category ?? 'all',
                        decoration: InputDecoration(
                          labelText: strings.t('Category', 'श्रेणी'),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 12,
                          ),
                          border: const OutlineInputBorder(),
                        ),
                        items: [
                          DropdownMenuItem(
                            value: 'all',
                            child: Text(
                              strings.t('All categories', 'सबै श्रेणी'),
                            ),
                          ),
                          ...ProductCategory.values.map(
                            (category) => DropdownMenuItem(
                              value: category.dbValue,
                              child: Text(
                                strings.t(
                                  switch (category) {
                                    ProductCategory.vegetables => 'Vegetables',
                                    ProductCategory.fruits => 'Fruits',
                                    ProductCategory.dairy => 'Dairy',
                                  },
                                  switch (category) {
                                    ProductCategory.vegetables => 'तरकारी',
                                    ProductCategory.fruits => 'फलफूल',
                                    ProductCategory.dairy => 'दुग्धजन्य',
                                  },
                                ),
                              ),
                            ),
                          ),
                        ],
                        onChanged: (value) => setState(
                          () => _category = value == 'all' ? null : value,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Badge(
                      isLabelVisible: _minPrice != null || _maxPrice != null,
                      child: IconButton.outlined(
                        onPressed: _editPriceRange,
                        tooltip: strings.t(
                          'Filter by price',
                          'मूल्यअनुसार छान्नुहोस्',
                        ),
                        icon: const Icon(Icons.tune),
                      ),
                    ),
                    if (hasFilters)
                      IconButton(
                        onPressed: _clearFilters,
                        tooltip: strings.t(
                          'Clear filters',
                          'फिल्टर हटाउनुहोस्',
                        ),
                        icon: const Icon(Icons.restart_alt),
                      ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: productsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        strings.t(
                          'Could not load products.',
                          'उत्पादनहरू लोड गर्न सकिएन।',
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: () =>
                            ref.invalidate(productSearchProvider(filters)),
                        child: Text(
                          strings.t('Try again', 'फेरि प्रयास गर्नुहोस्'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              data: (products) {
                if (products.isEmpty) {
                  return ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      SizedBox(
                        height: 300,
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.search_off,
                                  size: 44,
                                  color: Theme.of(context).colorScheme.outline,
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  strings.t(
                                    'No products match your search or filters.',
                                    'तपाईंको खोज वा फिल्टरसँग मिल्ने उत्पादन छैन।',
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                                if (hasFilters) ...[
                                  const SizedBox(height: 12),
                                  TextButton(
                                    onPressed: _clearFilters,
                                    child: Text(
                                      strings.t(
                                        'Clear filters',
                                        'फिल्टर हटाउनुहोस्',
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                }
                return LayoutBuilder(
                  builder: (context, constraints) {
                    final columns = (constraints.maxWidth / 180)
                        .floor()
                        .clamp(2, 5)
                        .toInt();
                    return RefreshIndicator(
                      onRefresh: () async =>
                          ref.invalidate(productSearchProvider(filters)),
                      child: GridView.builder(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: columns,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                          childAspectRatio: 0.78,
                        ),
                        itemCount: products.length,
                        itemBuilder: (context, index) => ProductCard(
                          product: products[index],
                          nepali: strings.isNepali,
                          onTap: () => context.push(
                            '${AppRoutes.productDetail}?id=${products[index].id}',
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
