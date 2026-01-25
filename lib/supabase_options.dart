/// Supabase configuration options for the application.
///
/// To configure Supabase:
/// 1. Create a Supabase project at https://supabase.com
/// 2. Replace the placeholder values below with your project credentials
/// 3. Ensure environment variables are properly set for production
///
/// Example usage:
/// ```dart
/// import 'supabase_options.dart';
/// // ...
/// await Supabase.initialize(
///   url: SupabaseOptions.url,
///   anonKey: SupabaseOptions.anonKey,
/// );
/// ```
class SupabaseOptions {
  /// Supabase project URL
  /// Replace with your Supabase project URL from the project settings
  static const String url = 'YOUR_SUPABASE_URL';

  /// Supabase anonymous key (public)
  /// Replace with your Supabase anon key from the project settings
  static const String anonKey = 'YOUR_SUPABASE_ANON_KEY';

  /// Private constructor to prevent instantiation
  SupabaseOptions._();
}
