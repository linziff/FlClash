import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:in_app_webview_flutter/flutter_inappwebview.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Owns the Windows WebView2 environment used by inline InAppWebView widgets.
/// WebView2's default profile is beside the executable and is not writable
/// when QNDXX is installed under Program Files.
class QndxxWebViewEnvironment {
  QndxxWebViewEnvironment._();

  static WebViewEnvironment? _instance;

  static WebViewEnvironment? get instance => _instance;

  static Future<void> initialize() async {
    if (!Platform.isWindows || _instance != null) return;

    final localAppData = Platform.environment['LOCALAPPDATA']?.trim();
    final basePath = localAppData != null && localAppData.isNotEmpty
        ? localAppData
        : (await getApplicationSupportDirectory()).path;
    final directory = Directory(
      p.join(basePath, 'QNDXX', 'WebView2', 'Inline'),
    );

    try {
      await directory.create(recursive: true);
      final probe = File(
        p.join(
          directory.path,
          '.qndxx_write_test_${DateTime.now().microsecondsSinceEpoch}',
        ),
      );
      await probe.writeAsString('ok', flush: true);
      await probe.delete();
    } on FileSystemException catch (error) {
      throw StateError(
        '无法创建 Windows 客服 WebView2 数据目录：${directory.path}。'
        '请检查当前 Windows 用户目录权限。详情：${error.message}',
      );
    }

    _instance = await WebViewEnvironment.create(
      settings: WebViewEnvironmentSettings(
        userDataFolder: directory.absolute.path,
      ),
    );
  }
}
