import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'src/auth.dart';
import 'src/config.dart';
import 'src/home_screen.dart';
import 'src/login_screen.dart';
import 'src/shop_link.dart';
import 'src/shop_screen.dart';
import 'src/preview_data.dart';
import 'src/theme.dart';
import 'src/tool_screens.dart';
import 'src/tool_screens_2.dart';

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
  late bool _signedIn =
      (previewScreen == 'home' || previewScreen == 'update') ||
      widget.auth?.session != null;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'قاعدة البيانات',
      debugShowCheckedModeBanner: false,
      theme: hubTheme(),
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: previewScreen == 'alerts'
          ? AlertsScreen(preview: previewSnapshots)
          : previewScreen == 'versions'
          ? VersionsScreen(preview: previewSnapshots)
          : previewScreen == 'search'
          ? SearchScreen(preview: previewSearch)
          : previewScreen == 'payments'
          ? PaymentsScreen(
              shops: [_previewShop, _previewShop2],
              preview: previewBilling,
            )
          : previewScreen == 'notes'
          ? NotesScreen(
              shops: [_previewShop, _previewShop2],
              preview: previewNotes,
            )
          : previewScreen == 'templates'
          ? TemplatesScreen(preview: previewTemplates)
          : previewScreen == 'audit'
          ? AuditScreen(
              shops: [_previewShop, _previewShop2],
              preview: previewAudit,
            )
          : previewScreen == 'broadcast'
          ? BroadcastScreen(shops: [_previewShop])
          : previewScreen.startsWith('shop')
          ? ShopScreen(
              shop: _previewShop,
              hub: null,
              initialTab: int.tryParse(previewScreen.substring(4)) ?? 0,
            )
          : _signedIn
          ? HomeScreen(
              hub: widget.auth?.db,
              preview: [_previewShop],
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

final _previewShop = HubShop('dar_dahab', 'دار دهب', 'SY', '', '');
final _previewShop2 = HubShop('test_shop', 'محل تجربة', 'SA', '', '');
