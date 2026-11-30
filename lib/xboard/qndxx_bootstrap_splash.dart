import 'package:flutter/material.dart';

import '../common/preferences.dart';
import 'qndxx_config_service.dart';

/// First Flutter frame shown immediately, before Rust, database and platform
/// initialization. It follows the operating system appearance so Android's
/// first Flutter splash never flashes a light surface in dark mode.
class QndxxBootstrapSplash extends StatefulWidget {
  const QndxxBootstrapSplash({super.key});

  @override
  State<QndxxBootstrapSplash> createState() => _QndxxBootstrapSplashState();
}

class _QndxxBootstrapSplashState extends State<QndxxBootstrapSplash> {
  ThemeMode _themeMode = ThemeMode.system;

  @override
  void initState() {
    super.initState();
    _restoreThemeMode();
  }

  Future<void> _restoreThemeMode() async {
    try {
      final config = await preferences.getConfig();
      if (!mounted || config == null) return;
      setState(() {
        _themeMode = ThemeMode.values.firstWhere(
          (mode) => mode.name == config.themeProps.themeMode.name,
          orElse: () => ThemeMode.system,
        );
      });
    } catch (_) {
      // The splash remains system-themed when saved settings are unavailable.
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      themeMode: _themeMode,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.light,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF2867D8),
          brightness: Brightness.light,
        ),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF8AB4FF),
          brightness: Brightness.dark,
          surface: const Color(0xFF101827),
        ),
      ),
      home: const _BootstrapSplashBody(),
    );
  }
}

class _BootstrapSplashBody extends StatelessWidget {
  const _BootstrapSplashBody();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: colors.surface,
      body: Center(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.82, end: 1),
          duration: const Duration(milliseconds: 1500),
          curve: Curves.easeOutCubic,
          builder: (context, scale, child) => Opacity(
            opacity: ((scale - 0.82) / 0.18).clamp(0.0, 1.0),
            child: Transform.scale(scale: scale, child: child),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(26),
                clipBehavior: Clip.antiAliasWithSaveLayer,
                child: Image.asset(
                  'assets/images/logo.png',
                  width: 112,
                  height: 112,
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.high,
                  errorBuilder: (_, _, _) => SizedBox(
                    width: 112,
                    height: 112,
                    child: Center(
                      child: Icon(
                        Icons.apps_rounded,
                        size: 72,
                        color: colors.onSurface,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 26),
              Text(
                '青年大学习',
                style: TextStyle(
                  fontSize: 27,
                  fontWeight: FontWeight.w800,
                  color: colors.onSurface,
                  decoration: TextDecoration.none,
                ),
              ),
              const SizedBox(height: 10),
              ValueListenableBuilder<int>(
                valueListenable: QndxxConfigService.instance.configRevision,
                builder: (context, _, _) => Text(
                  QndxxConfigService.instance.appWebsite,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: colors.primary,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                '安全、稳定、便捷的网络连接体验',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  color: colors.onSurfaceVariant,
                  decoration: TextDecoration.none,
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: colors.primary,
                ),
              ),
              SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: colors.primary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
