import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'src/auth.dart';
import 'src/config.dart';
import 'src/home_screen.dart';
import 'src/login_screen.dart';
import 'src/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  HubAuth? auth;
  if (previewScreen.isEmpty) {
    await Supabase.initialize(url: hubUrl, publishableKey: hubPublishableKey);
    auth = HubAuth(Supabase.instance.client);
    await auth.applyRemember();
  }
  runApp(HubApp(auth: auth));
}

class HubApp extends StatefulWidget {
  const HubApp({super.key, this.auth});
  final HubAuth? auth;

  @override
  State<HubApp> createState() => _HubAppState();
}

class _HubAppState extends State<HubApp> {
  late bool _signedIn = previewScreen == 'home' || widget.auth?.session != null;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'قاعدة البيانات',
      debugShowCheckedModeBanner: false,
      theme: hubTheme(),
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: _signedIn
          ? HomeScreen(
              onSignOut: () async {
                await widget.auth?.signOut();
                setState(() => _signedIn = false);
              },
            )
          : LoginScreen(
              auth: widget.auth,
              onSignedIn: () => setState(() => _signedIn = true),
            ),
    );
  }
}
