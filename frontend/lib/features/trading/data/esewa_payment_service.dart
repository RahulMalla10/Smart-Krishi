import 'package:krishi_smart/core/network/api_client.dart';

class EsewaPaymentService {
  EsewaPaymentService(this._apiClient);

  static const merchantCode = 'EPAYTEST';
  static const merchantName = 'eSewa';

  final ApiClient _apiClient;

  Future<EsewaPaymentRequest> initiatePayment(String orderId) async {
    final response = await _apiClient.post(
      '/api/v1/payments/esewa/initiate',
      body: {'order_id': orderId},
    );
    final url = response['checkout_url'];
    final transactionUuid = response['transaction_uuid'];
    final formUrl = response['form_url'];
    final rawFields = response['form_fields'];
    if (url is! String ||
        transactionUuid is! String ||
        formUrl is! String ||
        rawFields is! Map<String, dynamic> ||
        rawFields.values.any((value) => value is! String)) {
      throw const FormatException('Invalid eSewa checkout response');
    }
    return EsewaPaymentRequest(
      checkoutUrl: Uri.parse(url),
      transactionUuid: transactionUuid,
      formUrl: Uri.parse(formUrl),
      formFields: rawFields.map((key, value) => MapEntry(key, value as String)),
    );
  }

  Future<void> verifyPayment(String transactionUuid) async {
    await _apiClient.post(
      '/api/v1/payments/esewa/verify',
      body: {'transaction_uuid': transactionUuid},
    );
  }
}

class EsewaPaymentRequest {
  const EsewaPaymentRequest({
    required this.checkoutUrl,
    required this.transactionUuid,
    required this.formUrl,
    required this.formFields,
  });

  final Uri checkoutUrl;
  final String transactionUuid;
  final Uri formUrl;
  final Map<String, String> formFields;
}
