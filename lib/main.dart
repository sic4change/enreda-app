import 'package:country_picker/country_picker.dart';
import 'package:enreda_app/app/home/cupertino_scaffold.dart';
import 'package:enreda_app/app/home/home_page.dart';
import 'package:enreda_app/app/home/resources/resource_detail/resource_detail_link_page.dart';
import 'package:enreda_app/app/home/trainingPills/pages/training_pill_page_mobile.dart';
import 'package:enreda_app/app/home/web_home.dart';
import 'package:enreda_app/app_theme.dart';
import 'package:enreda_app/firebase_options.dart';
import 'package:enreda_app/services/auth.dart';
import 'package:enreda_app/services/database.dart';
import 'package:enreda_app/services/firestore_monitor.dart';
import 'package:enreda_app/utils/const.dart';
import 'package:enreda_app/values/strings.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';
import 'package:layout/layout.dart';
import 'package:provider/provider.dart';

import 'app/error_page.dart';
import 'app/home/competencies/certificate_competency_form.dart';
import 'app/sign_in/access/access_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // Pre-process deep links: if the browser URL already contains a resource or
  // training-pill path, store the ID so WebHome can redirect after Firebase
  // initializes. This is needed because GoRouter always starts at initialLocation
  // on web before the URL history is resolved.
  if (kIsWeb) {
    _processInitialDeepLink();
  }

  // Resources-collection audit logging — runs only in debug builds AND on
  // localhost (or any native debug device). No-op in release. Use this to
  // validate the cursor-pagination fix by watching `[RES-AUDIT]` log lines
  // and the every-30s summary in the console while exercising the app.
  FirestoreMonitor.startPeriodicResourcesSummary();

  SystemChrome.setPreferredOrientations(
      [DeviceOrientation.portraitUp, DeviceOrientation.portraitDown]);
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.manual, overlays: []);
  final app = MyApp();
  runApp(app);
  app.listenToNotificationTaps();
}

/// Reads the browser's initial URL and extracts any deep-link ID into
/// Constants so WebHome / email_sign_in can redirect the user after auth.
void _processInitialDeepLink() {
  try {
    final uri = Uri.base;
    final segments = uri.pathSegments;
    // Matches /resources/<id>  →  e.g. ['resources', 'mLRm36lvC6NiDLXNMsJh']
    if (segments.length >= 2 && segments[0] == 'resources') {
      Constants.initialDeepLinkResourceId = segments[1];
      debugPrint('>>> Deep link detected — initialDeepLinkResourceId: ${segments[1]}');
    } else if (segments.length >= 2 && segments[0] == 'training-pills') {
      Constants.initialDeepLinkTrainingPillId = segments[1];
      debugPrint('>>> Deep link detected — initialDeepLinkTrainingPillId: ${segments[1]}');
    }
  } catch (e) {
    debugPrint('>>> Deep link pre-processing failed: $e');
  }
}

class MyApp extends StatelessWidget {

  final _router = GoRouter(
    initialLocation: StringConst.PATH_HOME,
    routes: [
      GoRoute(
        path: StringConst.PATH_HOME,
        pageBuilder: (context, state) => MaterialPage<void>(
          key: state.pageKey,
          child: HomePage(),
        ),
      ),
      GoRoute(
        path: StringConst.PATH_LOGIN,
        pageBuilder: (context, state) => MaterialPage<void>(
          key: state.pageKey,
          child: AccessPage(),
          //child: EmailSignInPage(),
        ),
      ),
      GoRoute(
        path: StringConst.PATH_ACCESS,
        pageBuilder: (context, state) => MaterialPage<void>(
          key: state.pageKey,
          child: AccessPage(),
        ),
      ),
      GoRoute(
        path: '${StringConst.PATH_RESOURCES}/:rid',
        pageBuilder: (context, state) => MaterialPage<void>(
          fullscreenDialog: false,
          child: ResourceDetailLinkPage(resourceId: state.pathParameters['rid']!)
        ),

      ),
      GoRoute(
        path: '${StringConst.PATH_TRAINING_PILLS}/:rid',
        pageBuilder: (context, state) => MaterialPage<void>(
          fullscreenDialog: false,
          child: TrainingPillDetailPage(trainingPillId: state.pathParameters['rid']!),
        ),

      ),
      GoRoute(
        path: '${StringConst.PATH_COMPETENCIES}/:rid',
        pageBuilder: (context, state) => MaterialPage<void>(
          key: state.pageKey,
          child: CertificateCompetencyForm(certificationRequestId: state.pathParameters['rid']!),
        ),
      ),
      // The calendar is a section of the home page, not a page of its own:
      // select it and land on home. Session invitation notifications carry
      // `route: '/calendar'`, which Android also uses as the initial route
      // when the notification launches the app.
      GoRoute(
        path: StringConst.PATH_CALENDAR,
        redirect: (context, state) {
          CupertinoScaffold.controller.index = 3; // Account tab (mobile)
          WebHome.selectedIndex.value = 0;
          WebHome.controller.selectIndex(8); // SesionCalendarPage
          return StringConst.PATH_HOME;
        },
      ),
    ],
    errorBuilder: (context, state) => ErrorPage(state.error),
  );

  /// Opens the screen a push notification refers to when the user taps it.
  void listenToNotificationTaps() {
    if (kIsWeb) return;

    // App in background.
    FirebaseMessaging.onMessageOpenedApp.listen((message) {
      if (_isSessionInvitation(message)) {
        _router.go(StringConst.PATH_CALENDAR);
      } else if (message.data['resourceId'] != null) {
        _router.push(
            '${StringConst.PATH_RESOURCES}/${message.data['resourceId']}');
      }
    });

    // App closed: the tap launched it.
    FirebaseMessaging.instance.getInitialMessage().then((message) {
      if (message != null && _isSessionInvitation(message)) {
        _router.go(StringConst.PATH_CALENDAR);
      }
    });
  }

  bool _isSessionInvitation(RemoteMessage message) =>
      message.data['type'] == 'session_invitation';

  static FirebaseAnalytics analytics = FirebaseAnalytics.instance;
  static FirebaseAnalyticsObserver observer = FirebaseAnalyticsObserver(analytics: analytics);

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<AuthBase>(create: (context) => Auth()),
        Provider<Database>(create: (_) => FirestoreDatabase()),
        Provider<FirebaseAnalytics>.value(value: analytics),
        Provider<FirebaseAnalyticsObserver>.value(value: observer),
      ],
      child: Layout(
        child: MaterialApp.router(
          routerConfig: _router,
          debugShowCheckedModeBanner: false,
          title: 'Enreda',
          theme: AppTheme.lightThemeData,
          localizationsDelegates: [
            CountryLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
            DefaultWidgetsLocalizations.delegate,
          ],
          supportedLocales: [
            const Locale('es'),
          ],
          //scrollBehavior: MyCustomScrollBehavior(),
        ),
      ),
    );
  }
}
