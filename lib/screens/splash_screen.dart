import 'dart:async';
import 'dart:io';

import 'package:android_intent_plus/android_intent.dart';
import 'package:android_intent_plus/flag.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:video_player/video_player.dart';
import '../import/froid_auto_importer.dart';
import '../license/license_service.dart';
import 'select_operation_screen.dart';

class SplashScreen extends StatefulWidget {
  final LicenseService licenseService;

  const SplashScreen({super.key, required this.licenseService});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with WidgetsBindingObserver {
  static const String _androidPackageName = 'com.example.tracker_osm';

  late VideoPlayerController _controller;
  bool _initialized = false;
  bool _failed = false;
  bool _navigating = false;
  Completer<void>? _resumeCompleter;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initializeVideo();
  }

  Future<void> _initializeVideo() async {
    _controller = VideoPlayerController.asset('assets/video/splash.mp4');

    try {
      await _controller.initialize();
      await _controller.setLooping(false);
      await _controller.setVolume(1.0);
      _controller.addListener(_handleVideoProgress);

      if (!mounted) return;
      setState(() {
        _initialized = true;
      });
      _controller.play();
    } catch (error, stack) {
      if (!mounted) return;
      debugPrint('SplashScreen asset error: $error\n$stack');
      setState(() {
        _failed = true;
      });
      _scheduleFallback();
    }
  }

  void _handleVideoProgress() {
    if (!_initialized || !_controller.value.isInitialized) return;

    if (_controller.value.position >= _controller.value.duration) {
      _navigateToDashboard();
    }
  }

  void _scheduleFallback() {
    Future.delayed(const Duration(seconds: 2), () {
      if (!mounted) return;
      _navigateToDashboard();
    });
  }

  Future<void> _navigateToDashboard() async {
    if (!mounted || _navigating) return;
    _navigating = true;

    try {
      final canReadFroidDirectory = await _ensureManageStoragePermission();
      if (canReadFroidDirectory) {
        final summary = await const FroidAutoImporter()
            .importAvailableDatabases();
        debugPrint(
          '[FROID_AUTO_IMPORT] END candidates=${summary.candidates}, '
          'valid=${summary.validDatabases}, imported=${summary.importedDatabases}, '
          'inserted=${summary.inserted}, updated=${summary.updated}, '
          'ignored=${summary.ignored}',
        );
      } else {
        debugPrint(
          '[FROID_AUTO_IMPORT] omitida: permiso de almacenamiento no concedido.',
        );
      }
    } catch (error, stack) {
      debugPrint('[FROID_AUTO_IMPORT] unexpected error: $error');
      debugPrintStack(stackTrace: stack);
    }

    if (!mounted) return;

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) =>
            SelectOperationScreen(licenseService: widget.licenseService),
      ),
    );
  }

  Future<bool> _ensureManageStoragePermission() async {
    if (!Platform.isAndroid) return true;

    var status = await Permission.manageExternalStorage.status;
    if (status.isGranted) return true;

    if (!mounted) return false;
    final shouldOpenSettings = await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Permiso de archivos requerido'),
            content: const Text(
              'Territorio Atlas necesita acceso a los archivos del dispositivo '
              'para detectar automaticamente las rutas FROID disponibles.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('Continuar sin importar'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text('Conceder permiso'),
              ),
            ],
          ),
        ) ??
        false;

    if (!shouldOpenSettings || !mounted) return false;

    await _openManageStorageSettings();
    await _waitForSettingsReturn();

    status = await Permission.manageExternalStorage.status;
    return status.isGranted;
  }

  Future<void> _openManageStorageSettings() async {
    try {
      final intent = AndroidIntent(
        action: 'android.settings.MANAGE_APP_ALL_FILES_ACCESS_PERMISSION',
        data: 'package:$_androidPackageName',
        flags: <int>[Flag.FLAG_ACTIVITY_NEW_TASK],
      );
      await intent.launch();
      return;
    } catch (_) {
      // Some Android builds expose only the general all-files access settings.
    }

    try {
      final intent = AndroidIntent(
        action: 'android.settings.MANAGE_ALL_FILES_ACCESS_PERMISSION',
        flags: <int>[Flag.FLAG_ACTIVITY_NEW_TASK],
      );
      await intent.launch();
    } catch (_) {
      await openAppSettings();
    }
  }

  Future<void> _waitForSettingsReturn() async {
    final completer = Completer<void>();
    _resumeCompleter = completer;

    try {
      await completer.future.timeout(
        const Duration(minutes: 3),
        onTimeout: () {},
      );
    } finally {
      if (identical(_resumeCompleter, completer)) {
        _resumeCompleter = null;
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final completer = _resumeCompleter;
      if (completer != null && !completer.isCompleted) {
        completer.complete();
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    final completer = _resumeCompleter;
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
    _controller.removeListener(_handleVideoProgress);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: Text('Cargando app...', style: TextStyle(color: Colors.white)),
        ),
      );
    }

    if (!_initialized) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: Center(child: CircularProgressIndicator(color: Colors.white)),
      );
    }

    return Scaffold(
      backgroundColor: Colors.black,
      body: Center(
        child: AspectRatio(
          aspectRatio: _controller.value.aspectRatio,
          child: VideoPlayer(_controller),
        ),
      ),
    );
  }
}
