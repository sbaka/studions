import 'package:flutter/material.dart';
import 'package:studions/pages/login.dart';
import 'package:studions/pages/my_home_page.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'supabase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: SupabaseOptions.url,
    anonKey: SupabaseOptions.anonKey,
  );
  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  bool _isUserLoggedIn = false;

  @override
  void initState() {
    super.initState();
    // Check initial auth state
    _isUserLoggedIn = Supabase.instance.client.auth.currentUser != null;
    // Listen to auth state changes
    Supabase.instance.client.auth.onAuthStateChange.listen((data) {
      setState(() {
        _isUserLoggedIn = data.session != null;
      });
    });
  }

  // This widget is the root of your application.
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Studions',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xff134c73),
          secondary: const Color(0xff1b242c),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            backgroundColor: Theme.of(context).primaryColor,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
            foregroundColor: Colors.white,
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(),
        ),
        textTheme: const TextTheme(
          labelLarge: TextStyle(
            fontSize: 22,
            color: Colors.white,
          ),
        ),
        useMaterial3: true,
      ),
      home: _isUserLoggedIn ? const MyHomePage(title: 'Studions') : const LoginPage(),
    );
  }
}
