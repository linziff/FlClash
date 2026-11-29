import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:in_app_webview_flutter/flutter_inappwebview.dart';

import 'qndxx_config_service.dart';

/// Crisp is rendered inside the current QNDXX page on Android, Windows and
/// macOS. HomePage owns the dock's safe content inset; this view must not add
/// another bottom reservation or wrap/intercept the dock's hit-test region.
class QndxxSupportView extends StatefulWidget {
  const QndxxSupportView({super.key});

  @override
  State<QndxxSupportView> createState() => _QndxxSupportViewState();
}

class _QndxxSupportViewState extends State<QndxxSupportView> {
  InAppWebViewController? _controller;
  String? _error;
  Brightness? _lastBrightness;

  Future<void> _applyWebTheme() async {
    final controller = _controller;
    if (controller == null) return;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final theme = dark ? 'dark' : 'light';
    try {
      await controller.evaluateJavascript(
        source:
            """
        (function() {
          try {
            window.\$crisp = window.\$crisp || [];
            window.\$crisp.push(['config', 'color:mode', ['$theme']]);
            var style = document.getElementById('qndxx-support-theme');
            if (!style) {
              style = document.createElement('style');
              style.id = 'qndxx-support-theme';
              document.head.appendChild(style);
            }
            style.textContent = 'html,body { color-scheme: $theme !important; background-color: ${dark ? '#151922' : '#ffffff'} !important; } body { background-color: ${dark ? '#151922' : '#ffffff'} !important; }';
          } catch (_) {}
        })();
      """,
      );
    } catch (_) {}
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final brightness = Theme.of(context).brightness;
    if (_lastBrightness != brightness) {
      _lastBrightness = brightness;
      WidgetsBinding.instance.addPostFrameCallback((_) => _applyWebTheme());
    }
  }

  String get _crispUrl {
    final websiteId = QndxxConfigService.instance.crispWebsiteId.trim();
    return 'https://go.crisp.chat/chat/embed/?website_id=${Uri.encodeComponent(websiteId)}';
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    return ColoredBox(
      color: const Color(0xFFFFFFFF),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (topInset > 0)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: topInset,
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF111820), Color(0xFF263443)],
                  ),
                ),
                child: CustomPaint(painter: _CrispHeaderPatternPainter()),
              ),
            ),
          SafeArea(
            top: true,
            bottom: false,
            child: Scaffold(
              resizeToAvoidBottomInset: true,
              title: '在线客服',
              backgroundColor: const Color(0xFFFFFFFF),
              body: Stack(
                fit: StackFit.expand,
                children: [
                  Positioned.fill(
                    // Android only: keep Crisp's fixed composer above the bottom
                    // dock and let the reserved area show the same white background.
                    // Windows and macOS retain their original full-height viewport.
                    bottom: defaultTargetPlatform == TargetPlatform.android
                        ? context.bottomInset
                        : 0,
                    child: ColoredBox(
                      color: context.colorScheme.surface,
                      child: InAppWebView(
                        initialUrlRequest: URLRequest(url: WebUri(_crispUrl)),
                        initialSettings: InAppWebViewSettings(
                          transparentBackground: false,
                          javaScriptEnabled: true,
                          domStorageEnabled: true,
                          thirdPartyCookiesEnabled: true,
                          mediaPlaybackRequiresUserGesture: false,
                          supportZoom: false,
                          useHybridComposition: true,
                        ),
                        onWebViewCreated: (controller) {
                          _controller = controller;
                          WidgetsBinding.instance.addPostFrameCallback(
                            (_) => _applyWebTheme(),
                          );
                        },
                        onLoadStart: (controller, url) {
                          _applyWebTheme();
                          if (!mounted) return;
                          setState(() {
                            _error = null;
                          });
                        },
                        onLoadStop: (controller, url) {
                          if (!mounted) return;
                          _applyWebTheme();
                        },
                        onReceivedError: (controller, request, error) {
                          if (!mounted || request.isForMainFrame != true)
                            return;
                          setState(() {
                            _error = error.description;
                          });
                        },
                      ),
                    ),
                  ),
                  // Crisp renders its own loading indicator. A second Flutter spinner
                  // here caused the duplicate-loader effect seen during navigation.
                  if (_error != null)
                    ColoredBox(
                      color: context.colorScheme.surface,
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(_error!, textAlign: TextAlign.center),
                              const SizedBox(height: 16),
                              FilledButton(
                                onPressed: () {
                                  setState(() {
                                    _error = null;
                                  });
                                  _controller?.reload();
                                },
                                child: const Text('重新加载客服'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CrispHeaderPatternPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0x18FFFFFF)
      ..strokeWidth = 1;
    for (var x = -size.height; x < size.width + size.height; x += 18) {
      canvas.drawLine(
        Offset(x, 0),
        Offset(x + size.height, size.height),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
