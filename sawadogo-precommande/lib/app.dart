import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'providers/admin_session_provider.dart';
import 'providers/app_services.dart';
import 'providers/catalog_provider.dart';
import 'providers/settings_provider.dart';
import 'providers/sync_provider.dart';
import 'screens/client/shop_home_screen.dart';
import 'utils/theme.dart';

final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();

class SawadogoApp extends StatefulWidget {
  final AppServices services;
  final SettingsProvider settings;
  final CatalogProvider catalog;
  final SyncProvider sync;
  final AdminSessionProvider session;

  const SawadogoApp({
    super.key,
    required this.services,
    required this.settings,
    required this.catalog,
    required this.sync,
    required this.session,
  });

  @override
  State<SawadogoApp> createState() => _SawadogoAppState();
}

class _SawadogoAppState extends State<SawadogoApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.session.addListener(_onSessionChanged);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.session.removeListener(_onSessionChanged);
    super.dispose();
  }

  /// Verrouillage : retour à la boutique.
  void _onSessionChanged() {
    if (!widget.session.unlocked) {
      rootNavigatorKey.currentState?.popUntil((r) => r.isFirst);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) widget.session.onPaused();
    if (state == AppLifecycleState.resumed) {
      widget.session.onResumed();
      widget.sync.scheduleSync();
    }
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<AppServices>.value(value: widget.services),
        ChangeNotifierProvider.value(value: widget.settings),
        ChangeNotifierProvider.value(value: widget.catalog),
        ChangeNotifierProvider.value(value: widget.sync),
        ChangeNotifierProvider.value(value: widget.session),
      ],
      child: Consumer<SettingsProvider>(
        builder: (context, s, _) => MaterialApp(
          navigatorKey: rootNavigatorKey,
          title: 'Sawadogo Précommande',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.build(s.settings),
          locale: const Locale('fr', 'FR'),
          supportedLocales: const [Locale('fr', 'FR')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
          ],
          home: const ShopHomeScreen(),
        ),
      ),
    );
  }
}
