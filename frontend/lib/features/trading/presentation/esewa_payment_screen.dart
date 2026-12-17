import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:krishi_smart/core/l10n/app_strings.dart';
import 'package:krishi_smart/core/l10n/locale_provider.dart';
import 'package:krishi_smart/core/models/user_role.dart';
import 'package:krishi_smart/core/providers/app_providers.dart';
import 'package:krishi_smart/core/widgets/app_feedback.dart';
import 'package:krishi_smart/core/routing/app_router.dart';
import 'package:krishi_smart/features/home/data/product_models.dart';
import 'package:krishi_smart/features/home/presentation/home_screen.dart';
import 'package:krishi_smart/features/seller_analytics/presentation/seller_analytics_screen.dart';
import 'package:krishi_smart/features/trading/data/esewa_payment_service.dart';
import 'package:krishi_smart/features/trading/presentation/product_detail_screen.dart';
import 'package:krishi_smart/features/trading/presentation/review_providers.dart';
import 'package:krishi_smart/features/trading/presentation/submit_review_sheet.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// eSewa brand green (sandbox UI).
const _esewaGreen = Color(0xFF5CB85C);
const _esewaGreenDark = Color(0xFF3D9A3D);

enum _EsewaStep { confirm, awaitingPayment, success }

class EsewaPaymentScreen extends ConsumerStatefulWidget {
  const EsewaPaymentScreen({
    super.key,
    required this.productId,
    required this.quantity,
    required this.buyerName,
    required this.buyerPhone,
    required this.buyerAddress,
    required this.buyerLandmark,
  });

  final String productId;
  final double quantity;
  final String buyerName;
  final String buyerPhone;
  final String buyerAddress;
  final String buyerLandmark;

  @override
  ConsumerState<EsewaPaymentScreen> createState() => _EsewaPaymentScreenState();
}

class _EsewaPaymentScreenState extends ConsumerState<EsewaPaymentScreen> {
  _EsewaStep _step = _EsewaStep.confirm;
  bool _loading = false;
  bool _downloadingReceipt = false;
  String? _error;
  String? _txnRef;
  String? _txnInitiator;
  String? _txnRemarks;
  String? _orderId;
  Uri? _checkoutUrl;
  WebViewController? _webViewController;
  bool _checkoutFailed = false;
  bool _reviewSubmitted = false;
  FarmerProduct? _product;

  double get _total => (_product?.priceNpr ?? 0) * widget.quantity;

  Future<void> _confirmPay() async {
    final product = _product;
    if (product == null) return;

    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      var orderId = _orderId;
      if (orderId == null) {
        final order = await ref
            .read(productRepositoryProvider)
            .placeOrder(
              product: product,
              quantity: widget.quantity,
              buyerName: widget.buyerName,
              buyerPhone: widget.buyerPhone,
              buyerAddress: widget.buyerAddress,
              buyerLandmark: widget.buyerLandmark.isEmpty
                  ? null
                  : widget.buyerLandmark,
            );
        orderId = order.id;
        _orderId = orderId;
      }

      final checkout = await ref
          .read(esewaPaymentServiceProvider)
          .initiatePayment(orderId);
      if (kIsWeb) {
        final launched = await launchUrl(
          checkout.checkoutUrl,
          mode: LaunchMode.externalApplication,
        );
        if (!launched) {
          throw StateError('Could not open the eSewa checkout page.');
        }
        if (mounted) {
          setState(() {
            _txnRef = checkout.transactionUuid;
            _checkoutUrl = checkout.checkoutUrl;
            _step = _EsewaStep.awaitingPayment;
          });
        }
      } else {
        final successUrl = checkout.formFields['success_url'];
        if (successUrl == null) {
          throw const FormatException('eSewa success URL is missing');
        }
        final controller = WebViewController();
        await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
        await controller.setNavigationDelegate(
          NavigationDelegate(
            onNavigationRequest: (request) =>
                _handleCheckoutNavigation(request, Uri.parse(successUrl)),
            onWebResourceError: (error) {
              if (!mounted || error.isForMainFrame != true) return;
              setState(() {
                _checkoutFailed = true;
                _error = ref.read(stringsProvider).esewaConnectionFailed;
              });
            },
          ),
        );
        if (mounted) {
          setState(() {
            _txnRef = checkout.transactionUuid;
            _checkoutUrl = checkout.checkoutUrl;
            _webViewController = controller;
            _checkoutFailed = false;
            _step = _EsewaStep.awaitingPayment;
          });
          await controller.loadRequest(
            checkout.formUrl,
            method: LoadRequestMethod.post,
            headers: const {
              'Content-Type': 'application/x-www-form-urlencoded',
            },
            body: Uint8List.fromList(
              utf8.encode(Uri(queryParameters: checkout.formFields).query),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _checkPayment() async {
    final transactionUuid = _txnRef;
    if (transactionUuid == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await ref
          .read(esewaPaymentServiceProvider)
          .verifyPayment(transactionUuid);
      ref.invalidate(productsProvider);
      ref.invalidate(productDetailProvider(widget.productId));
      ref.invalidate(sellerAnalyticsProvider);
      if (mounted) {
        setState(() {
          _step = _EsewaStep.success;
          _txnInitiator = widget.buyerPhone;
          _txnRemarks =
              '${_product?.name ?? ''} - ${widget.quantity} ${_product?.stockUnit ?? ''}';
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openCheckout() async {
    final url = _checkoutUrl;
    if (url == null) return;
    if (kIsWeb) {
      final launched = await launchUrl(
        url,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && mounted) {
        setState(() => _error = 'Could not open the eSewa checkout page.');
      }
      return;
    }
    await _webViewController?.loadRequest(url);
  }

  NavigationDecision _handleCheckoutNavigation(
    NavigationRequest request,
    Uri checkoutUrl,
  ) {
    final uri = Uri.tryParse(request.url);
    if (uri == null || uri.origin != checkoutUrl.origin) {
      return NavigationDecision.navigate;
    }
    if (uri.path.endsWith('/payments/esewa/return')) {
      unawaited(_checkPayment());
      return NavigationDecision.prevent;
    }
    if (uri.path.endsWith('/payments/esewa/failure')) {
      setState(() {
        _checkoutFailed = true;
        _error = ref.read(stringsProvider).esewaPaymentFailed;
      });
      return NavigationDecision.prevent;
    }
    return NavigationDecision.navigate;
  }

  Future<void> _downloadReceipt() async {
    final transactionId = _txnRef;
    final product = _product;
    if (transactionId == null || product == null) return;

    setState(() => _downloadingReceipt = true);
    try {
      final document = pw.Document();
      document.addPage(
        pw.Page(
          build: (_) => pw.Padding(
            padding: const pw.EdgeInsets.all(28),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'Krishi Smart - Transaction receipt',
                  style: pw.TextStyle(
                    fontSize: 22,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.SizedBox(height: 8),
                pw.Text('Payment successful'),
                pw.Divider(),
                _pdfRow('Payment ID', transactionId),
                _pdfRow('Payment initiator', _txnInitiator ?? ''),
                _pdfRow('Receiver', EsewaPaymentService.merchantName),
                _pdfRow('Total amount', 'NPR ${_total.toStringAsFixed(2)}'),
                _pdfRow('Remarks', _txnRemarks ?? product.name),
                _pdfRow('Date', DateTime.now().toIso8601String()),
              ],
            ),
          ),
        ),
      );
      await Printing.sharePdf(
        bytes: await document.save(),
        filename: 'transaction-$transactionId.pdf',
      );
    } catch (error) {
      if (mounted) {
        final s = ref.read(stringsProvider);
        AppFeedback.showError(context, '${s.pdfDownloadFailed} $error');
      }
    } finally {
      if (mounted) setState(() => _downloadingReceipt = false);
    }
  }

  Future<void> _writeReview() async {
    final product = _product;
    final sellerId = product?.sellerId;
    if (product == null || sellerId == null) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => SubmitReviewBottomSheet(
        sellerId: sellerId,
        productId: product.id,
        onReviewSubmitted: () {
          if (mounted) setState(() => _reviewSubmitted = true);
          ref.invalidate(sellerReviewsProvider(sellerId));
          ref.invalidate(sellerAverageRatingProvider(sellerId));
          ref.invalidate(sellerReviewCountProvider(sellerId));
        },
      ),
    );
  }

  pw.Widget _pdfRow(String label, String value) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 8),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.SizedBox(
            width: 140,
            child: pw.Text(
              label,
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
            ),
          ),
          pw.Expanded(child: pw.Text(value)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final productAsync = ref.watch(productDetailProvider(widget.productId));
    final s = ref.watch(stringsProvider);

    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      appBar: AppBar(
        backgroundColor: _esewaGreen,
        foregroundColor: Colors.white,
        title: Text(s.payWithEsewa),
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: productAsync.when(
        loading: () => Center(child: Text(s.loading)),
        error: (e, _) => Center(child: Text('$e')),
        data: (product) {
          if (product == null) return Center(child: Text(s.productNotFound));
          _product ??= product;

          return Column(
            children: [
              _EsewaHeader(amount: _total, step: _step, strings: s),
              Expanded(
                child: switch (_step) {
                  _EsewaStep.awaitingPayment when !kIsWeb =>
                    _awaitingPaymentStep(context, s),
                  _EsewaStep.awaitingPayment => SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: _awaitingPaymentWebStep(context, s),
                  ),
                  _ => SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 280),
                      child: _buildStep(context, s, product),
                    ),
                  ),
                },
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildStep(BuildContext context, AppStrings s, FarmerProduct product) {
    return switch (_step) {
      _EsewaStep.confirm => _confirmStep(context, s, product),
      _EsewaStep.awaitingPayment => _awaitingPaymentWebStep(context, s),
      _EsewaStep.success => _successStep(context, s),
    };
  }

  Widget _awaitingPaymentWebStep(BuildContext context, AppStrings s) {
    return Column(
      key: const ValueKey('awaiting-payment-web'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error != null)
          Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        _EsewaPrimaryButton(
          label: s.esewaCheckPayment,
          loading: _loading,
          onPressed: _checkPayment,
        ),
        if (_checkoutUrl != null)
          TextButton(
            onPressed: _loading ? null : _openCheckout,
            child: Text(s.esewaCompletePayment),
          ),
      ],
    );
  }

  Widget _awaitingPaymentStep(BuildContext context, AppStrings s) {
    return Column(
      key: const ValueKey('awaiting-payment'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_checkoutFailed)
          Expanded(
            child: Center(
              child: Text(
                _error ?? s.esewaPaymentFailed,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          )
        else
          Expanded(
            child: _webViewController == null
                ? const Center(child: CircularProgressIndicator())
                : WebViewWidget(controller: _webViewController!),
          ),
        if (_error != null && !_checkoutFailed)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        _EsewaPrimaryButton(
          label: _checkoutFailed ? s.esewaRetryPayment : s.esewaCheckPayment,
          loading: _loading,
          onPressed: _checkoutFailed ? _confirmPay : _checkPayment,
        ),
      ],
    );
  }

  Widget _confirmStep(
    BuildContext context,
    AppStrings s,
    FarmerProduct product,
  ) {
    final unit = StockUnit.byId(product.stockUnit);
    return Column(
      key: const ValueKey('confirm'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          s.esewaConfirmTitle,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _row(s.merchant, EsewaPaymentService.merchantName),
                _row(s.amount, 'Rs ${_total.toStringAsFixed(0)}'),
                _row(s.orderSummary, product.displayName(s.isNepali)),
                _row(
                  s.quantity,
                  '${widget.quantity.toStringAsFixed(widget.quantity == widget.quantity.roundToDouble() ? 0 : 1)} ${s.isNepali ? unit.labelNe : unit.id}',
                ),
              ],
            ),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
        const SizedBox(height: 24),
        _EsewaPrimaryButton(
          label: s.esewaPayNow,
          loading: _loading,
          onPressed: _confirmPay,
        ),
      ],
    );
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }

  Widget _successStep(BuildContext context, AppStrings s) {
    final theme = Theme.of(context);
    return Column(
      key: const ValueKey('success'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 4),
        Icon(Icons.check_circle, size: 64, color: theme.colorScheme.primary),
        const SizedBox(height: 12),
        Text(
          s.paymentSuccess,
          style: theme.textTheme.headlineSmall,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 20),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(s.transactionOverview, style: theme.textTheme.titleMedium),
                const Divider(height: 24),
                _transactionDetail(s.paymentId, _txnRef ?? ''),
                _transactionDetail(s.paymentInitiator, _txnInitiator ?? ''),
                _transactionDetail(
                  s.receiver,
                  EsewaPaymentService.merchantName,
                ),
                _transactionDetail(
                  s.totalAmount,
                  'Rs ${_total.toStringAsFixed(2)}',
                  emphasize: true,
                ),
                _transactionDetail(s.remarks, _txnRemarks ?? ''),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 40),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: _downloadingReceipt ? null : _downloadReceipt,
                    icon: _downloadingReceipt
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.download_outlined, size: 18),
                    label: Text(s.downloadPdf),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_product?.sellerId != null) ...[
          const SizedBox(height: 12),
          if (_reviewSubmitted)
            Center(
              child: Text(
                s.reviewSubmitted,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
            )
          else
            OutlinedButton.icon(
              onPressed: _writeReview,
              icon: const Icon(Icons.rate_review_outlined),
              label: Text(s.writeReviewOptional),
            ),
        ],
        const SizedBox(height: 16),
        _EsewaPrimaryButton(
          label: s.backToHome,
          loading: false,
          onPressed: () => context.go(AppRoutes.home),
        ),
      ],
    );
  }

  Widget _transactionDetail(
    String label,
    String value, {
    bool emphasize = false,
  }) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: theme.textTheme.labelMedium),
          const SizedBox(height: 2),
          Text(
            value,
            style: emphasize
                ? theme.textTheme.titleMedium?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.bold,
                  )
                : theme.textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }
}

class _EsewaHeader extends StatelessWidget {
  const _EsewaHeader({
    required this.amount,
    required this.step,
    required this.strings,
  });

  final double amount;
  final _EsewaStep step;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      decoration: const BoxDecoration(
        gradient: LinearGradient(colors: [_esewaGreen, _esewaGreenDark]),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(20)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  'eSewa',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                'Rs ${amount.toStringAsFixed(0)}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _StepIndicator(step: step),
        ],
      ),
    );
  }
}

class _StepIndicator extends StatelessWidget {
  const _StepIndicator({required this.step});

  final _EsewaStep step;

  @override
  Widget build(BuildContext context) {
    final index = switch (step) {
      _EsewaStep.confirm => 0,
      _EsewaStep.awaitingPayment => 1,
      _EsewaStep.success => 2,
    };

    return Row(
      children: List.generate(3, (i) {
        final active = i <= index;
        return Expanded(
          child: Container(
            margin: EdgeInsets.only(right: i < 2 ? 6 : 0),
            height: 4,
            decoration: BoxDecoration(
              color: active
                  ? Colors.white
                  : Colors.white.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        );
      }),
    );
  }
}

class _EsewaPrimaryButton extends StatelessWidget {
  const _EsewaPrimaryButton({
    required this.label,
    required this.loading,
    required this.onPressed,
  });

  final String label;
  final bool loading;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: _esewaGreen,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        onPressed: loading ? null : onPressed,
        child: loading
            ? const SizedBox(
                height: 22,
                width: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : Text(
                label,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
              ),
      ),
    );
  }
}
