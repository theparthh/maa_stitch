import 'package:flutter/services.dart';
import 'package:maa_design_stitch_viewer/app/di/injection.dart';
import 'package:maa_design_stitch_viewer/app/router/app_router.dart';
import 'package:maa_design_stitch_viewer/app/services/session_service.dart';

/// Global navigation plus the single place that decides where the app goes
/// when a design file arrives, on login and on logout.
///
/// Opening a file always respects the login gate: while logged out the file
/// is kept as *pending*, the user logs in, and the viewer then opens it on
/// top of Home (so Back lands on Home, never on the login screens).
class AppRouteHandler {
  AppRouteHandler._();
  static late AppRouter route;

  /// Overridable in tests.
  static bool Function() isLoggedIn = () => getIt<SessionService>().isLoggedIn;

  static String? _pendingFilePath;

  /// File waiting for login (or for the splash screen to finish).
  static String? get pendingFilePath => _pendingFilePath;

  static const MethodChannel _fileIntentChannel =
      MethodChannel('com.maadesign.viewstitch/file_intent');

  static const _authRoutes = {PhoneLoginRoute.name, OtpVerificationRoute.name};

  static void initFileIntentListener() {
    _fileIntentChannel.setMethodCallHandler((call) async {
      if (call.method == 'onFileOpened') {
        final filePath = call.arguments?.toString();
        if (filePath != null && filePath.trim().isNotEmpty) {
          openFile(filePath);
        }
      }
    });
  }

  /// Opens a file shared/opened from another app while this app runs.
  static void openFile(String filePath) {
    final top = route.topRoute.name;
    if (top == SplashRoute.name) {
      // Splash is still deciding where to go; it picks this up.
      _pendingFilePath = filePath;
    } else if (!isLoggedIn()) {
      _pendingFilePath = filePath;
      // Don't throw away a half-typed phone number or OTP.
      if (!_authRoutes.contains(top)) {
        route.replaceAll([const PhoneLoginRoute()]);
      }
    } else if (top == ViewerRoute.name) {
      route.replace(ViewerRoute(filePath: filePath));
    } else {
      route.push(ViewerRoute(filePath: filePath));
    }
  }

  /// Where the splash screen goes once it knows the session state.
  static void finishSplash({String? initialFilePath}) {
    final file = _takePending() ?? initialFilePath;
    if (isLoggedIn()) {
      route.replaceAll([
        const HomeRoute(),
        if (file != null) ViewerRoute(filePath: file),
      ]);
    } else {
      _pendingFilePath = file;
      route.replaceAll([const PhoneLoginRoute()]);
    }
  }

  /// After a successful OTP: Home, plus any file that was waiting.
  static void onLoggedIn() {
    final file = _takePending();
    route.replaceAll([
      const HomeRoute(),
      if (file != null) ViewerRoute(filePath: file),
    ]);
  }

  /// After logout: back to login with nothing left over.
  static void onLoggedOut() {
    _pendingFilePath = null;
    route.replaceAll([const PhoneLoginRoute()]);
  }

  static String? _takePending() {
    final file = _pendingFilePath;
    _pendingFilePath = null;
    return file;
  }
}
