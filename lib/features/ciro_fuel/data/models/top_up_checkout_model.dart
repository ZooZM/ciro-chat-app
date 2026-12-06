import '../../domain/entities/fuel_enums.dart';
import '../../domain/entities/top_up.dart';
import 'fuel_enum_codec.dart';
import 'fuel_json.dart';

class TopUpCheckoutModel {
  TopUpCheckoutModel._();

  static TopUpCheckout fromJson(Map<String, dynamic> json) {
    final raw = readStringOrNull(json['redirectUrl']);
    return TopUpCheckout(
      paymentId: readString(json['paymentId']),
      orderId: readString(json['orderId']),
      amountHalalas: readInt(json['amountHalalas']),
      status: FuelEnumCodec.topUp(json['status']) ?? TopUpStatus.pending,
      redirectUrl: raw == null ? null : Uri.tryParse(raw),
    );
  }

  /// The host rule the backend applies too: `https` and `edfapay.com` or a
  /// subdomain of it. The app opens nothing else.
  static bool isTrustedRedirect(Uri? url) {
    if (url == null || url.scheme != 'https') return false;
    final host = url.host.toLowerCase();
    return host == 'edfapay.com' || host.endsWith('.edfapay.com');
  }
}
