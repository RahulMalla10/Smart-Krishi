import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:krishi_smart/core/l10n/locale_provider.dart';
import 'package:krishi_smart/core/models/user_role.dart';
import 'package:krishi_smart/core/providers/app_providers.dart';
import 'package:krishi_smart/core/routing/app_router.dart';
import 'package:krishi_smart/core/widgets/app_feedback.dart';
import 'package:krishi_smart/features/home/data/product_models.dart';
import 'package:krishi_smart/features/trading/presentation/product_detail_screen.dart';

class CheckoutScreen extends ConsumerStatefulWidget {
  const CheckoutScreen({
    super.key,
    required this.productId,
    required this.quantity,
  });

  final String productId;
  final double quantity;

  @override
  ConsumerState<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends ConsumerState<CheckoutScreen> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();
  final _landmark = TextEditingController();
  bool _submitting = false;

  String _normalizedPhone() {
    final digits = _phone.text.replaceAll(RegExp(r'\D'), '');
    return digits.startsWith('977') ? '+$digits' : '+977$digits';
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _address.dispose();
    _landmark.dispose();
    super.dispose();
  }

  Future<void> _proceed(FarmerProduct product) async {
    final s = ref.read(stringsProvider);
    if (_name.text.trim().isEmpty ||
        _phone.text.trim().isEmpty ||
        _address.text.trim().isEmpty) {
      AppFeedback.showError(context, s.checkoutFieldsRequired);
      return;
    }
    final digits = _phone.text.replaceAll(RegExp(r'\D'), '');
    if ((digits.startsWith('977') ? digits.substring(3) : digits).length !=
        10) {
      AppFeedback.showError(
        context,
        s.t(
          'Enter a valid 10-digit phone number.',
          '१० अङ्कको मान्य फोन नम्बर प्रविष्ट गर्नुहोस्।',
        ),
      );
      return;
    }

    setState(() => _submitting = true);
    try {
      final accountId = await ref
          .read(authRepositoryProvider)
          .currentAccountId();
      if (!mounted) return;
      if (product.sellerId == accountId) {
        AppFeedback.showError(context, s.ownProductRestricted);
        return;
      }

      context.push(
        '${AppRoutes.esewaPay}?id=${product.id}&qty=${widget.quantity}'
        '&name=${Uri.encodeComponent(_name.text.trim())}'
        '&phone=${Uri.encodeComponent(_normalizedPhone())}'
        '&address=${Uri.encodeComponent(_address.text.trim())}'
        '&landmark=${Uri.encodeComponent(_landmark.text.trim())}',
      );
    } catch (error) {
      if (mounted) {
        AppFeedback.showError(context, '$error');
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final productAsync = ref.watch(productDetailProvider(widget.productId));
    final s = ref.watch(stringsProvider);

    return Scaffold(
      appBar: AppBar(title: Text(s.checkout)),
      body: productAsync.when(
        loading: () => Center(child: Text(s.loading)),
        error: (e, _) => Center(child: Text('$e')),
        data: (product) {
          if (product == null) return Center(child: Text(s.productNotFound));

          final u = StockUnit.byId(product.stockUnit);
          final total = widget.quantity * product.priceNpr;

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.orderSummary,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 14),
                      Text(
                        product.displayName(s.isNepali),
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${widget.quantity.toStringAsFixed(widget.quantity == widget.quantity.roundToDouble() ? 0 : 1)} ${s.isNepali ? u.labelNe : u.id} × Rs ${product.priceNpr.toStringAsFixed(0)}',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      const Divider(height: 28),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              s.total,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                          Text(
                            'Rs ${total.toStringAsFixed(0)}',
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(
                                  color: Theme.of(context).colorScheme.primary,
                                  fontWeight: FontWeight.bold,
                                ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                s.buyerDetails,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _name,
                decoration: InputDecoration(labelText: s.fullName),
                textCapitalization: TextCapitalization.words,
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  labelText: s.phone,
                  prefixText: '+977 ',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _address,
                decoration: InputDecoration(labelText: s.address),
                maxLines: 2,
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _landmark,
                decoration: InputDecoration(labelText: s.landmark),
              ),
              const SizedBox(height: 22),
              FilledButton(
                onPressed: _submitting ? null : () => _proceed(product),
                child: _submitting
                    ? const SizedBox(
                        height: 22,
                        width: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(s.proceedToEsewa),
              ),
            ],
          );
        },
      ),
    );
  }
}
