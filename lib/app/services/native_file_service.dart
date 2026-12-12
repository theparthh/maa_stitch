import 'package:flutter/services.dart';

/// Android-side helpers on the app's file channel.
class NativeFileService {
  static const MethodChannel _channel =
      MethodChannel('com.maadesign.viewstitch/file_intent');

  /// Offers [path] to other installed apps (Android "Open with" chooser).
  /// Returns false when no other app can open it or not on Android.
  Future<bool> openWithOtherApp(String path) async {
    try {
      return await _channel.invokeMethod<bool>('openWithOtherApp', path) ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}
