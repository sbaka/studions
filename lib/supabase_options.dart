/// Supabase configuration options for the application.
///
/// To configure Supabase:
/// 1. Create a Supabase project at https://supabase.com
/// 2. Replace the placeholder values below with your project credentials
///    from the Supabase dashboard (Settings > API)
/// 3. For production, consider using environment variables or
///    compile-time definitions (--dart-define) instead of hardcoding values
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
///
/// For production builds, you can use:
/// ```bash
/// flutter run --dart-define=SUPABASE_URL=your_url --dart-define=SUPABASE_ANON_KEY=your_key
/// ```
class SupabaseOptions {
  /// Supabase project URL
  /// Replace with your Supabase project URL from the project settings
  /// Or use: const.fromEnvironment('SUPABASE_URL', defaultValue: 'YOUR_SUPABASE_URL')
  static const String url = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://njzellycwgrqqjztdisk.supabase.co',
  );

  /// Supabase anonymous key (public)
  /// Replace with your Supabase anon key from the project settings
  /// Or use: const.fromEnvironment('SUPABASE_ANON_KEY', defaultValue: 'YOUR_SUPABASE_ANON_KEY')
  static const String anonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue:
        'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Im5qemVsbHljd2dycXFqenRkaXNrIiwicm9sZSI6ImFub24iLCJpYXQiOjE3Mzc0NjI2NjMsImV4cCI6MjA1MzAzODY2M30.9CRZy5t2zKfNLyXCJlPgO9QSQeDFkmGOh-WgvwKBAh8',
  );

  /// Private constructor to prevent instantiation
  SupabaseOptions._();
}
