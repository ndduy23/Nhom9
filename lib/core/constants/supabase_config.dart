import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseConfig {
  static const String url = 'https://pdjwrbxwgburpcsbzawo.supabase.co';
  static const String publishableKey =
      'sb_publishable_vIrCpzyJClL6g2XZCW-53Q_X07lYn0Z';

  static SupabaseClient get client => Supabase.instance.client;

  static Future<void> initialize() async {
    await Supabase.initialize(url: url, publishableKey: publishableKey);
  }
}
