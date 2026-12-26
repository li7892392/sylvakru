import 'dart:io';

import 'package:flutter/services.dart';

class ApkInstaller {
  static const MethodChannel _channel = MethodChannel('sylvakru/install');

  static bool get isSupported => Platform.isAndroid;

  static Future<bool> canRequestPackageInstalls() async {
    if (!Platform.isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>(
            'canRequestPackageInstalls',
          ) ??
          false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<void> openUnknownSourcesSettings() async {
    if (!Platform.isAndroid) return;
    await _channel.invokeMethod<void>('openUnknownSourcesSettings');
  }

  static Future<void> installApk(String path) async {
    final installed = await _channel.invokeMethod<bool>('installApk', {
      'path': path,
    });
    if (installed != true) {
      throw PlatformException(
        code: 'install_failed',
        message: 'The system installer did not open',
      );
    }
  }
}
