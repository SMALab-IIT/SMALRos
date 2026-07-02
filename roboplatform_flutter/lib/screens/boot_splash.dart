// lib/screens/boot_splash.dart

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class BootSplashWidget extends StatefulWidget {
  final VoidCallback onComplete;

  const BootSplashWidget({super.key, required this.onComplete});

  @override
  State<BootSplashWidget> createState() => _BootSplashWidgetState();
}

class _BootSplashWidgetState extends State<BootSplashWidget> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  ui.Image? _logoImage;
  
  // Animation curve bindings for the 7 stages
  late Animation<double> _gridOpacity;
  late Animation<double> _centerDotOpacity;
  late Animation<double> _gearProgress;
  
  late Animation<double> _armBaseProgress;
  late Animation<double> _armLowerProgress;
  late Animation<double> _armUpperProgress;
  late Animation<double> _armEffectorProgress;
  
  late Animation<double> _globeOpacity;
  late Animation<double> _orangeArcProgress;
  late Animation<double> _circuitsProgress;
  
  late Animation<double> _smalFillProgress;
  
  late Animation<double> _labNameOpacity;
  
  late Animation<double> _readyScale;
  late Animation<double> _readyTranslationY;
  late Animation<double> _readyBackgroundBrighten;
  
  String _loadingStatus = 'INITIALIZING COGNITIVE KERNEL...';
  double _overallProgressValue = 0.0;
  Timer? _statusTimer;

  @override
  void initState() {
    super.initState();
    
    // Total animation timeline is 5.5 seconds (Stage 1 to 7)
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 5500),
    );
    
    // STAGE 1 (0.0s -> 0.8s): System Boot & Grid Fade-In
    _gridOpacity = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.145, curve: Curves.easeIn),
    );
    _centerDotOpacity = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.145, curve: Curves.easeIn),
    );
    
    // STAGE 2 (0.8s -> 1.8s): Green Gear clockwise drawing
    _gearProgress = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.145, 0.327, curve: Curves.easeInOut),
    );
    
    // STAGE 3 (1.8s -> 2.8s): Piece-by-piece Purple Robotic Arm assembly
    _armBaseProgress = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.327, 0.381, curve: Curves.easeOut),
    );
    _armLowerProgress = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.372, 0.427, curve: Curves.easeOut),
    );
    _armUpperProgress = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.418, 0.473, curve: Curves.easeOut),
    );
    _armEffectorProgress = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.463, 0.509, curve: Curves.easeOut),
    );
    
    // STAGE 4 (2.8s -> 3.6s): AI Core activation
    _globeOpacity = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.509, 0.582, curve: Curves.easeIn),
    );
    _orangeArcProgress = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.527, 0.618, curve: Curves.easeInOut),
    );
    _circuitsProgress = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.563, 0.655, curve: Curves.easeIn),
    );
    
    // STAGE 5 (3.6s -> 4.4s): "SMAL" Letters outline & sweep fill
    _smalFillProgress = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.709, 0.800, curve: Curves.easeInOut),
    );
    
    // STAGE 6 (4.4s -> 5.0s): Lab name fade-up + tracking (letter spacing) reveal
    _labNameOpacity = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.800, 0.909, curve: Curves.easeIn),
    );
    
    // STAGE 7 (5.0s -> 5.5s): System Ready transition (scale, Y offset, brightness)
    _readyScale = Tween<double>(begin: 1.0, end: 0.92).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.909, 1.0, curve: Curves.easeInOutCubic),
      ),
    );
    _readyTranslationY = Tween<double>(begin: 0.0, end: -20.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.909, 1.0, curve: Curves.easeInOutCubic),
      ),
    );
    _readyBackgroundBrighten = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.909, 1.0, curve: Curves.easeInOut),
    );
    
    _controller.addListener(() {
      setState(() {
        _overallProgressValue = _controller.value;
        _updateStatusMessage(_controller.value);
      });
    });
    
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        widget.onComplete();
      }
    });
    
    _loadLogo();
  }

  Future<void> _loadLogo() async {
    try {
      final ByteData data = await rootBundle.load('assets/images/logo-nobg.png');
      final ui.Codec codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      final ui.FrameInfo fi = await codec.getNextFrame();
      final ui.Image image = fi.image;
      if (mounted) {
        setState(() {
          _logoImage = image;
        });
        _controller.forward();
      }
    } catch (e) {
      debugPrint('Failed to load logo image: $e');
      if (mounted) {
        _controller.forward();
      }
    }
  }

  void _updateStatusMessage(double t) {
    if (t < 0.145) {
      _loadingStatus = 'BOOTING SMAL ROBOTICS KERNEL...';
    } else if (t < 0.327) {
      _loadingStatus = 'MAPPING CLOCKWISE OUTER GEAR PROFILE...';
    } else if (t < 0.509) {
      _loadingStatus = 'ENGAGING PURPLE JOINT KINEMATICS...';
    } else if (t < 0.655) {
      _loadingStatus = 'ACTIVATING INTELLECTUAL AI CORE...';
    } else if (t < 0.800) {
      _loadingStatus = 'ENGRAVING COMPONENT SIGNATURES...';
    } else if (t < 0.909) {
      _loadingStatus = 'CONNECTING TO FOXGLOVE TELEMETRY CLIENTS...';
    } else {
      _loadingStatus = 'OS ONLINE — ENGAGING TEACH PENDANT PANEL';
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _statusTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Warm white base backgrounds: #FAFAF8 or #F7F7F5
    final Color warmWhite = Color.lerp(
      const Color(0xFFFAFAF8),
      const Color(0xFFFFFFFF),
      _readyBackgroundBrighten.value,
    )!;

    return Material(
      color: warmWhite,
      child: Stack(
        children: [
          // 1. Subtle grid background
          CustomPaint(
            size: Size.infinite,
            painter: GridPainter(opacity: _gridOpacity.value),
          ),
          
          // 2. Animated Center dot in Stage 1
          if (_overallProgressValue < 0.2)
            Center(
              child: Opacity(
                opacity: (1.0 - (_overallProgressValue / 0.2)).clamp(0.0, 1.0) * _centerDotOpacity.value,
                child: Container(
                  width: 6,
                  height: 6,
                  decoration: const BoxDecoration(
                    color: Color(0xFFD92B2B), // Industrial red dot
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),

          // 3. Central Composite Logo with animations
          Center(
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, child) {
                return Transform.translate(
                  offset: Offset(0.0, _readyTranslationY.value),
                  child: Transform.scale(
                    scale: _readyScale.value,
                    child: child,
                  ),
                );
              },
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Logo Painter rendering the original logo image directly
                  CustomPaint(
                    size: const Size(540, 320), // Aspect-ratio matching 830x492
                    painter: SmalLogoPainter(
                      logoImage: _logoImage,
                      gearProgress: _gearProgress.value,
                      baseProgress: _armBaseProgress.value,
                      lowerProgress: _armLowerProgress.value,
                      upperProgress: _armUpperProgress.value,
                      effectorProgress: _armEffectorProgress.value,
                      globeProgress: _globeOpacity.value,
                      orangeArcProgress: _orangeArcProgress.value,
                      circuitsProgress: _circuitsProgress.value,
                      smalFillProgress: _smalFillProgress.value,
                      labNameOpacity: _labNameOpacity.value,
                    ),
                  ),
                  const SizedBox(height: 16),
                  // Progress indicator + Loading message
                  Opacity(
                    opacity: (1.0 - _readyBackgroundBrighten.value).clamp(0.0, 1.0),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _loadingStatus,
                          style: const TextStyle(
                            fontFamily: 'Outfit',
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF666666),
                            letterSpacing: 1.5,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Container(
                          width: 260,
                          height: 2,
                          decoration: BoxDecoration(
                            color: const Color(0xFFE6E6E4),
                            borderRadius: BorderRadius.circular(1),
                          ),
                          child: FractionallySizedBox(
                            alignment: Alignment.centerLeft,
                            widthFactor: _overallProgressValue,
                            child: Container(
                              color: const Color(0xFFD92B2B), // Industrial JAKA Red loading bar
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          
          // Skip button
          Positioned(
            bottom: 24,
            right: 24,
            child: TextButton(
              onPressed: widget.onComplete,
              child: const Text(
                'SKIP SYSTEM INITIALIZATION',
                style: TextStyle(
                  fontFamily: 'Outfit',
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF7A7A7A),
                  letterSpacing: 1.5,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class GridPainter extends CustomPainter {
  final double opacity;
  GridPainter({required this.opacity});

  @override
  void paint(Canvas canvas, Size size) {
    if (opacity <= 0) return;
    
    final paint = Paint()
      ..color = const Color(0xFFE2E2E0).withOpacity(opacity * 0.4)
      ..strokeWidth = 1.0;

    const double step = 28.0; // Clean laboratory layout spacing
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant GridPainter oldDelegate) => oldDelegate.opacity != opacity;
}

class SmalLogoPainter extends CustomPainter {
  final ui.Image? logoImage;
  final double gearProgress;
  final double baseProgress;
  final double lowerProgress;
  final double upperProgress;
  final double effectorProgress;
  final double globeProgress;
  final double orangeArcProgress;
  final double circuitsProgress;
  final double smalFillProgress;
  final double labNameOpacity;

  SmalLogoPainter({
    required this.logoImage,
    required this.gearProgress,
    required this.baseProgress,
    required this.lowerProgress,
    required this.upperProgress,
    required this.effectorProgress,
    required this.globeProgress,
    required this.orangeArcProgress,
    required this.circuitsProgress,
    required this.smalFillProgress,
    required this.labNameOpacity,
  });

  Rect _getSrc(ui.Image img, double left, double top, double width, double height) {
    return Rect.fromLTWH(
      left * (img.width / 830.0),
      top * (img.height / 492.0),
      width * (img.width / 830.0),
      height * (img.height / 492.0),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final ui.Image? image = logoImage;
    if (image == null) return;

    final double scaleX = size.width / 830.0;
    final double scaleY = size.height / 492.0;
    final double minScale = math.min(scaleX, scaleY);

    canvas.save();
    canvas.translate((size.width - 830 * minScale) / 2, (size.height - 492 * minScale) / 2);
    canvas.scale(minScale);

    // 1. Gear outline construction (Stage 2)
    if (gearProgress > 0.0) {
      canvas.save();
      
      // Exclusion path for inner content (Arm, Core, SMAL text)
      final Path gearClipPath = Path.combine(
        PathOperation.difference,
        Path()..addRect(const Rect.fromLTWH(0, 0, 830, 492)),
        Path()..addRect(const Rect.fromLTWH(110, 85, 260, 310)), // Mask out the inner content area
      );
      
      // Progressive clockwise sweep path centered at (160, 245)
      final Path sweepPath = Path()
        ..moveTo(160, 245)
        ..arcTo(
          Rect.fromCircle(center: const Offset(160, 245), radius: 300),
          0.55 * math.pi,
          (1.45 - 0.55) * math.pi * gearProgress,
          false,
        )
        ..close();
      
      final Path finalGearClip = Path.combine(
        PathOperation.intersect,
        gearClipPath,
        sweepPath,
      );
      
      canvas.clipPath(finalGearClip);
      
      final Rect dst = const Rect.fromLTWH(10, 5, 325, 480);
      final Rect src = _getSrc(image, 10, 5, 325, 480);
      final Paint paint = Paint()..color = Colors.white; // Full opacity
      
      // Soft green glow effect (matching previous design)
      final double sigma = 4.0;
      final Paint glowPaint = Paint()
        ..color = const Color(0xFF2EA85C).withOpacity(gearProgress * 0.15)
        ..imageFilter = ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma);
      canvas.drawImageRect(image, src, dst, glowPaint);
      
      canvas.drawImageRect(image, src, dst, paint);
      canvas.restore();
    }

    // 2. Purple Robotic Arm (Stage 3)
    // 2a. Base Joint: slides up
    if (baseProgress > 0.0) {
      canvas.save();
      final double slideY = (1.0 - baseProgress) * 15.0;
      canvas.translate(0, slideY);
      
      final Rect dst = const Rect.fromLTWH(117, 241, 54, 42);
      final Rect src = _getSrc(image, 117, 241, 54, 42);
      final Paint paint = Paint()..color = Colors.white.withOpacity(baseProgress);
      canvas.drawImageRect(image, src, dst, paint);
      canvas.restore();
    }

    // 2b. Lower Arm: slides in from elbow connection point
    if (lowerProgress > 0.0) {
      canvas.save();
      final double slideFactor = 1.0 - lowerProgress;
      canvas.translate(-slideFactor * 15, -slideFactor * 15);
      
      final Rect dst = const Rect.fromLTWH(129, 131, 106, 115);
      final Rect src = _getSrc(image, 129, 131, 106, 115);
      final Paint paint = Paint()..color = Colors.white.withOpacity(lowerProgress);
      canvas.drawImageRect(image, src, dst, paint);
      canvas.restore();
    }

    // 2c. Upper Arm: slides in from elbow-wrist line
    if (upperProgress > 0.0) {
      canvas.save();
      final double slideFactor = 1.0 - upperProgress;
      canvas.translate(slideFactor * 15, -slideFactor * 10);
      
      final Rect dst = const Rect.fromLTWH(225, 90, 90, 101);
      final Rect src = _getSrc(image, 225, 90, 90, 101);
      final Paint paint = Paint()..color = Colors.white.withOpacity(upperProgress);
      canvas.drawImageRect(image, src, dst, paint);
      canvas.restore();
    }

    // 2d. End Effector: slides in from wrist
    if (effectorProgress > 0.0) {
      canvas.save();
      final double slideFactor = 1.0 - effectorProgress;
      canvas.translate(slideFactor * 15, slideFactor * 15);
      
      final Rect dst = const Rect.fromLTWH(310, 141, 58, 73);
      final Rect src = _getSrc(image, 310, 141, 58, 73);
      final Paint paint = Paint()..color = Colors.white.withOpacity(effectorProgress);
      canvas.drawImageRect(image, src, dst, paint);
      canvas.restore();
    }

    // 3. AI Core Globe (Stage 4)
    if (globeProgress > 0.0) {
      canvas.save();
      final Rect dst = const Rect.fromLTWH(179, 199, 87, 104);
      final Rect src = _getSrc(image, 179, 199, 87, 104);
      final Paint paint = Paint()..color = Colors.white.withOpacity(globeProgress);
      canvas.drawImageRect(image, src, dst, paint);
      canvas.restore();
    }

    // 4. AI Core Orange Arc (Stage 4)
    if (orangeArcProgress > 0.0) {
      canvas.save();
      
      // Sweep path centered at globe center (222, 251)
      final Path sweepPath = Path()
        ..moveTo(222, 251)
        ..arcTo(
          Rect.fromCircle(center: const Offset(222, 251), radius: 110),
          0.85 * math.pi,
          1.0 * math.pi * orangeArcProgress,
          false,
        )
        ..close();
      
      final Path arcClipPath = Path.combine(
        PathOperation.difference,
        sweepPath,
        Path()..addRect(const Rect.fromLTWH(179, 199, 87, 104)), // Exclude the globe to let it show separately
      );
      
      canvas.clipPath(arcClipPath);
      
      final Rect dst = const Rect.fromLTWH(146, 186, 187, 195);
      final Rect src = _getSrc(image, 146, 186, 187, 195);
      final Paint paint = Paint()..color = Colors.white;
      canvas.drawImageRect(image, src, dst, paint);
      canvas.restore();
    }

    // 5. AI Core Circuits (Stage 4)
    if (circuitsProgress > 0.0) {
      canvas.save();
      final Rect dst = const Rect.fromLTWH(227, 236, 87, 88);
      final Rect src = _getSrc(image, 227, 236, 87, 88);
      // Soft pulsing scale effect
      final double scaleFactor = 1.0 + 0.04 * math.sin(circuitsProgress * math.pi * 2);
      canvas.translate(227.0 + 43.5, 236.0 + 44.0);
      canvas.scale(scaleFactor);
      canvas.translate(-(227.0 + 43.5), -(236.0 + 44.0));
      
      final Paint paint = Paint()..color = Colors.white.withOpacity(circuitsProgress);
      canvas.drawImageRect(image, src, dst, paint);
      canvas.restore();
    }

    // 6. SMAL Typography (Stage 5)
    if (smalFillProgress > 0.0) {
      canvas.save();
      final double sweepX = 146.0 + 189.0 * smalFillProgress;
      
      // Render faintly first (outlines)
      final Rect dst = const Rect.fromLTWH(146, 348, 189, 33);
      final Rect src = _getSrc(image, 146, 348, 189, 33);
      final Paint basePaint = Paint()..color = Colors.white.withOpacity(0.12);
      canvas.drawImageRect(image, src, dst, basePaint);
      
      // Sweep-reveal solid letters behind the laser line
      canvas.clipRect(Rect.fromLTRB(146, 348, sweepX, 381));
      final Paint paint = Paint()..color = Colors.white;
      canvas.drawImageRect(image, src, dst, paint);
      
      // Laser line engraving effect
      final Paint laserPaint = Paint()
        ..color = const Color(0xFFD92B2B)
        ..strokeWidth = 2.0
        ..style = PaintingStyle.stroke;
      canvas.drawLine(Offset(sweepX, 346), Offset(sweepX, 382), laserPaint);
      
      canvas.restore();
    }

    // 7. Lab Name Text (Stage 6)
    if (labNameOpacity > 0.0) {
      canvas.save();
      final double slideY = (1.0 - labNameOpacity) * 8.0;
      canvas.translate(0, slideY);
      
      final Rect dst = const Rect.fromLTWH(301, 194, 529, 298);
      final Rect src = _getSrc(image, 301, 194, 529, 298);
      final Paint paint = Paint()..color = Colors.white.withOpacity(labNameOpacity);
      canvas.drawImageRect(image, src, dst, paint);
      canvas.restore();
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant SmalLogoPainter oldDelegate) {
    return oldDelegate.logoImage != logoImage ||
        oldDelegate.gearProgress != gearProgress ||
        oldDelegate.baseProgress != baseProgress ||
        oldDelegate.lowerProgress != lowerProgress ||
        oldDelegate.upperProgress != upperProgress ||
        oldDelegate.effectorProgress != effectorProgress ||
        oldDelegate.globeProgress != globeProgress ||
        oldDelegate.orangeArcProgress != orangeArcProgress ||
        oldDelegate.circuitsProgress != circuitsProgress ||
        oldDelegate.smalFillProgress != smalFillProgress ||
        oldDelegate.labNameOpacity != labNameOpacity;
  }
}
