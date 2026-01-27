import 'package:flutter/material.dart';
import 'package:studions/pages/login.dart';
import 'package:studions/pages/workspace/workspaces_list_page.dart';
import 'package:studions/theme/app_theme.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// Dev credentials from environment variables
const String devEmail = String.fromEnvironment('DEV_EMAIL', defaultValue: '');
const String devPassword =
    String.fromEnvironment('DEV_PASSWORD', defaultValue: '');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: 'https://njzellycwgrqqjztdisk.supabase.co',
    anonKey: 'sb_publishable_-WNJmhM0VQ0AVO0EBvC8Kw_FsB2Gi49',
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
      // Use premium dark theme with green accents
      theme: AppTheme.darkTheme,
      home: _isUserLoggedIn ? const WorkspacesListPage() : const LoginPage(),
    );
  }
}
