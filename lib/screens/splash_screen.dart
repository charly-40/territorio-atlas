import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import '../license/license_service.dart';
import 'select_operation_screen.dart';

class SplashScreen extends StatefulWidget {
  final LicenseService licenseService;

  const SplashScreen({super.key, required this.licenseService});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  late VideoPlayerController _controller;
  bool _initialized = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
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

  void _navigateToDashboard() {
    if (!mounted) return;

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) =>
            SelectOperationScreen(licenseService: widget.licenseService),
      ),
    );
  }

  @override
  void dispose() {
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
