import 'package:supabase_flutter/supabase_flutter.dart';

class EstablishmentOwnerApplicationService {
  static SupabaseClient get _client => Supabase.instance.client;

  static Future<String> submit({
    required String establishmentName,
    required String address,
    required String category,
    String? description,
  }) async {
    final result = await _client.rpc(
      'submit_establishment_owner_application',
      params: {
        'p_establishment_name': establishmentName.trim(),
        'p_application_data': {
          'address': address.trim(),
          'category': category.trim(),
          if (description != null && description.trim().isNotEmpty)
            'description': description.trim(),
        },
      },
    );
    if (result is! String || result.isEmpty) {
      throw const FormatException(
        'Application service returned no request ID.',
      );
    }
    return result;
  }
}
