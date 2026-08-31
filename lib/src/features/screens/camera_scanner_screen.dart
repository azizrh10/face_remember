import 'dart:io';
import 'package:camera/camera.dart';
import 'package:face_remember/src/common/const/global_variable.dart';
import 'package:face_remember/src/features/providers/face_recognition_provider.dart';
import 'package:face_remember/src/features/services/face_detector_service.dart';
import 'package:face_remember/src/router/routes.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

class CameraScannerScreen extends StatefulWidget {
  const CameraScannerScreen({super.key});

  @override
  State<CameraScannerScreen> createState() => _CameraScannerScreenState();
}

class _CameraScannerScreenState extends State<CameraScannerScreen>
    with WidgetsBindingObserver {
  CameraController? _cameraController;
  List<CameraDescription>? _availableCameras;
  int _selectedCameraIndex = 0;
  bool _isCameraInitialized = false;
  bool _isStreaming = false;
  bool _isProcessingFrame = false;
  bool _isCapturing = false;
  String? _cameraError;

  final FaceDetectorService _detectorService = FaceDetectorService();
  FaceGuidanceInfo _currentGuidance = const FaceGuidanceInfo(
    state: FaceGuidanceState.noFace,
    message: 'Align your face in the frame',
    isStraight: false,
  );

  int _consecutiveStraightFrames = 0;
  static const int _requiredStraightFrames = 3; // ~200-300ms of stable straight face

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initializeCamera();
  }

  Future<void> _initializeCamera({int? cameraIndex}) async {
    if (mounted) {
      setState(() {
        _isCameraInitialized = false;
        _isStreaming = false;
        _cameraError = null;
      });
    }

    try {
      _availableCameras ??= await availableCameras();
      if (_availableCameras != null && _availableCameras!.isNotEmpty) {
        if (cameraIndex != null) {
          _selectedCameraIndex = cameraIndex % _availableCameras!.length;
        } else {
          // Front camera preferred by default
          final frontIndex = _availableCameras!.indexWhere(
            (cam) => cam.lensDirection == CameraLensDirection.front,
          );
          _selectedCameraIndex = frontIndex != -1 ? frontIndex : 0;
        }

        final targetCamera = _availableCameras![_selectedCameraIndex];

        if (_cameraController != null) {
          if (_isStreaming) {
            try {
              await _cameraController!.stopImageStream();
            } catch (_) {}
            _isStreaming = false;
          }
          await _cameraController!.dispose();
        }

        _cameraController = CameraController(
          targetCamera,
          ResolutionPreset.medium,
          enableAudio: false,
          imageFormatGroup: Platform.isAndroid
              ? ImageFormatGroup.nv21
              : ImageFormatGroup.bgra8888,
        );

        await _cameraController!.initialize();

        if (mounted) {
          setState(() {
            _isCameraInitialized = true;
            _cameraError = null;
          });
          _startLiveDetectionStream();
        }
      } else {
        if (mounted) {
          setState(() {
            _cameraError = 'No camera found on this device.';
          });
        }
      }
    } catch (e) {
      debugPrint('Camera initialization error: $e');
      if (mounted) {
        setState(() {
          _isCameraInitialized = false;
          _cameraError =
              'Camera access error. Please grant Camera permission in device Settings.';
        });
      }
    }
  }

  void _startLiveDetectionStream() {
    if (_cameraController == null ||
        !_cameraController!.value.isInitialized ||
        _isStreaming ||
        _isCapturing) {
      return;
    }

    final targetCamera = _availableCameras![_selectedCameraIndex];
    final isFront = targetCamera.lensDirection == CameraLensDirection.front;

    try {
      _cameraController!.startImageStream((CameraImage cameraImage) async {
        if (_isProcessingFrame || _isCapturing || !mounted) return;

        // Skip detection while scan result is being shown
        final provider = context.read<FaceRecognitionProvider>();
        if (provider.tempImagePath != null || provider.isProcessing) return;

        _isProcessingFrame = true;

        try {
          final inputImage = _detectorService.inputImageFromCameraImage(
            image: cameraImage,
            camera: targetCamera,
            deviceOrientation: DeviceOrientation.portraitUp,
          );

          if (inputImage != null) {
            final faces = await _detectorService.detectFaces(inputImage);
            final guidance = _detectorService.evaluateGuidance(
              faces,
              isFrontCamera: isFront,
            );

            if (mounted) {
              setState(() {
                _currentGuidance = guidance;
              });

              if (guidance.isStraight) {
                _consecutiveStraightFrames++;
                if (_consecutiveStraightFrames >= _requiredStraightFrames &&
                    !_isCapturing) {
                  _consecutiveStraightFrames = 0;
                  _autoCaptureAndScan();
                }
              } else {
                _consecutiveStraightFrames = 0;
              }
            }
          }
        } catch (e) {
          debugPrint('Live frame processing error: $e');
        } finally {
          _isProcessingFrame = false;
        }
      });

      _isStreaming = true;
    } catch (e) {
      debugPrint('Error starting image stream: $e');
      _isStreaming = false;
    }
  }

  Future<void> _stopLiveDetectionStream() async {
    if (_cameraController != null && _isStreaming) {
      try {
        await _cameraController!.stopImageStream();
      } catch (e) {
        debugPrint('Error stopping image stream: $e');
      } finally {
        _isStreaming = false;
      }
    }
  }

  Future<void> _autoCaptureAndScan() async {
    if (_cameraController == null ||
        !_cameraController!.value.isInitialized ||
        _isCapturing) {
      return;
    }

    setState(() {
      _isCapturing = true;
    });

    final provider = Provider.of<FaceRecognitionProvider>(
      context,
      listen: false,
    );

    try {
      HapticFeedback.lightImpact();
      await _stopLiveDetectionStream();

      final XFile picture = await _cameraController!.takePicture();
      await provider.processImageFile(picture.path);
    } catch (e) {
      debugPrint('Error during auto-capture: $e');
      // Resume stream if failed
      if (mounted) {
        _startLiveDetectionStream();
      }
    } finally {
      if (mounted) {
        setState(() {
          _isCapturing = false;
        });
      }
    }
  }

  Future<void> _switchCamera() async {
    if (_availableCameras == null ||
        _availableCameras!.length < 2 ||
        _isCapturing) {
      return;
    }
    final nextIndex = (_selectedCameraIndex + 1) % _availableCameras!.length;
    await _initializeCamera(cameraIndex: nextIndex);
  }

  void _resumeScanning() {
    final provider = Provider.of<FaceRecognitionProvider>(
      context,
      listen: false,
    );
    provider.resetScanState();
    _consecutiveStraightFrames = 0;
    setState(() {
      _currentGuidance = const FaceGuidanceInfo(
        state: FaceGuidanceState.noFace,
        message: 'Align your face in the frame',
        isStraight: false,
      );
    });
    _startLiveDetectionStream();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopLiveDetectionStream();
    _cameraController?.dispose();
    _detectorService.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_cameraController == null || !_cameraController!.value.isInitialized) {
      return;
    }
    if (state == AppLifecycleState.inactive) {
      _stopLiveDetectionStream();
      _cameraController?.dispose();
    } else if (state == AppLifecycleState.resumed) {
      _initializeCamera(cameraIndex: _selectedCameraIndex);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<FaceRecognitionProvider>();
    final hasResult = provider.tempImagePath != null;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        title: const Text(
          'Face Remember',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        actions: [
          if (_availableCameras != null && _availableCameras!.length > 1)
            IconButton(
              icon: Icon(
                _availableCameras![_selectedCameraIndex].lensDirection ==
                        CameraLensDirection.front
                    ? Icons.camera_front_rounded
                    : Icons.camera_rear_rounded,
                color: Colors.white,
              ),
              tooltip: 'Switch Camera (Front/Back)',
              onPressed: _switchCamera,
            ),
          IconButton(
            icon: const Icon(Icons.people_alt_rounded, color: Colors.white),
            tooltip: 'Saved Directory',
            onPressed: () {
              context.pushNamed(AppRoute.personList);
            },
          ),
        ],
      ),
      body: Stack(
        children: [
          // 1. Live Camera Preview
          _isCameraInitialized && _cameraController != null
              ? Center(child: CameraPreview(_cameraController!))
              : Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        _cameraError != null
                            ? Icons.no_photography_outlined
                            : Icons.camera_alt_outlined,
                        size: 64,
                        color: Colors.white54,
                      ),
                      const SizedBox(height: 16),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 32.0),
                        child: Text(
                          _cameraError ?? 'Initializing Camera...',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white70),
                        ),
                      ),
                      if (_cameraError != null) ...[
                        const SizedBox(height: 16),
                        ElevatedButton.icon(
                          onPressed: () => _initializeCamera(),
                          icon: const Icon(Icons.refresh),
                          label: const Text('Retry Camera'),
                        ),
                      ],
                    ],
                  ),
                ),

          // 2. Face Scanner Bounding Frame with Live Orientation Guidance
          Center(
            child: _buildScannerFrame(provider, hasResult),
          ),

          // 3. Live Guidance Banner (Above scanner frame)
          if (!hasResult && _isCameraInitialized)
            Positioned(
              top: 40,
              left: 24,
              right: 24,
              child: _buildGuidanceBanner(),
            ),

          // 4. Capturing / Processing Overlay
          if (_isCapturing || provider.isProcessing)
            Positioned.fill(
              child: Container(
                color: Colors.black45,
                child: const Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(
                        color: Colors.cyanAccent,
                        strokeWidth: 3,
                      ),
                      SizedBox(height: 16),
                      Text(
                        'Analyzing Face...',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

          // 5. Bottom Result Panel
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: _buildDetectionResultCard(context, provider),
          ),
        ],
      ),
    );
  }

  Widget _buildScannerFrame(FaceRecognitionProvider provider, bool hasResult) {
    Color borderColor;
    if (hasResult) {
      borderColor = provider.isRecognized ? Colors.greenAccent : Colors.orangeAccent;
    } else if (_currentGuidance.isStraight || _isCapturing) {
      borderColor = Colors.cyanAccent;
    } else if (_currentGuidance.state == FaceGuidanceState.noFace) {
      borderColor = Colors.white.withValues(alpha: 0.4);
    } else {
      // Face present but needs alignment (turn left/right/up/down)
      borderColor = Colors.amberAccent;
    }

    return Container(
      width: 290,
      height: 370,
      decoration: BoxDecoration(
        border: Border.all(color: borderColor, width: 3.5),
        borderRadius: BorderRadius.circular(32),
        boxShadow: [
          if (_currentGuidance.isStraight || (hasResult && provider.isRecognized))
            BoxShadow(
              color: borderColor.withValues(alpha: 0.3),
              blurRadius: 20,
              spreadRadius: 2,
            ),
        ],
      ),
      child: Stack(
        children: [
          // Directional hint icon inside frame if face is angled
          if (!hasResult && !_currentGuidance.isStraight)
            Center(
              child: _buildDirectionIndicatorIcon(),
            ),
        ],
      ),
    );
  }

  Widget _buildDirectionIndicatorIcon() {
    IconData? icon;
    switch (_currentGuidance.state) {
      case FaceGuidanceState.turnLeft:
        icon = Icons.arrow_back_rounded;
        break;
      case FaceGuidanceState.turnRight:
        icon = Icons.arrow_forward_rounded;
        break;
      case FaceGuidanceState.tiltDown:
        icon = Icons.arrow_downward_rounded;
        break;
      case FaceGuidanceState.raiseUp:
        icon = Icons.arrow_upward_rounded;
        break;
      case FaceGuidanceState.straightenTilt:
        icon = Icons.screen_rotation_rounded;
        break;
      case FaceGuidanceState.tooFar:
        icon = Icons.zoom_in_rounded;
        break;
      default:
        return const SizedBox.shrink();
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.6),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.amberAccent, width: 1.5),
      ),
      child: Icon(icon, color: Colors.amberAccent, size: 36),
    );
  }

  Widget _buildGuidanceBanner() {
    Color badgeColor;
    IconData badgeIcon;

    if (_currentGuidance.isStraight || _isCapturing) {
      badgeColor = Colors.cyanAccent;
      badgeIcon = Icons.check_circle_rounded;
    } else if (_currentGuidance.state == FaceGuidanceState.noFace) {
      badgeColor = Colors.white70;
      badgeIcon = Icons.face_rounded;
    } else {
      badgeColor = Colors.amberAccent;
      badgeIcon = Icons.info_outline_rounded;
    }

    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.75),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: badgeColor.withValues(alpha: 0.8), width: 1.5),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(badgeIcon, color: badgeColor, size: 20),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                _currentGuidance.message,
                style: TextStyle(
                  color: badgeColor,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetectionResultCard(
    BuildContext context,
    FaceRecognitionProvider provider,
  ) {
    if (provider.tempImagePath == null) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: const BoxDecoration(
          color: Color(0xff1e1e1e),
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: const Row(
          children: [
            Icon(Icons.auto_awesome, color: Colors.cyanAccent),
            SizedBox(width: 14),
            Expanded(
              child: Text(
                'Auto-Detection active. Look straight into the camera to automatically scan.',
                style: TextStyle(color: Colors.white70, fontSize: 14),
              ),
            ),
          ],
        ),
      );
    }

    if (provider.isRecognized && provider.matchedPerson != null) {
      final person = provider.matchedPerson!;
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: const BoxDecoration(
          color: Color(0xff182e1e),
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child:
                      person.imagePath.isNotEmpty &&
                              File(person.imagePath).existsSync()
                          ? Image.file(
                              File(person.imagePath),
                              width: 65,
                              height: 65,
                              fit: BoxFit.cover,
                            )
                          : Container(
                              width: 65,
                              height: 65,
                              color: Colors.grey,
                              child: const Icon(Icons.person, color: Colors.white),
                            ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.check_circle,
                            color: Colors.greenAccent,
                            size: 20,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              person.name,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      if (person.post.isNotEmpty ||
                          (person.category.isNotEmpty &&
                              person.category != 'General')) ...[
                        const SizedBox(height: 2),
                        Text(
                          'Post: ${person.post.isNotEmpty ? person.post : person.category}',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 14,
                          ),
                        ),
                      ],
                      if (person.phone.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          'Phone: ${person.phone}',
                          style: const TextStyle(
                            color: Colors.white54,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _resumeScanning,
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Scan Again'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white70,
                      side: const BorderSide(color: Colors.white30),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () {
                      context.pushNamed(AppRoute.personDetail, extra: person);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.greenAccent,
                      foregroundColor: Colors.black,
                    ),
                    icon: const Icon(Icons.badge_outlined),
                    label: const Text(
                      'View Profile',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    // Face detected but UNRECOGNIZED
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: const BoxDecoration(
        color: Color(0xff2d1a1a),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: Colors.redAccent.withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.person_off_rounded,
                  color: Colors.redAccent,
                  size: 28,
                ),
              ),
              const SizedBox(width: 16),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Unrecognized Face',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'No matching records found in local storage.',
                      style: TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _resumeScanning,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Rescan'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white70,
                    side: const BorderSide(color: Colors.white30),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () async {
                    await context.pushNamed(AppRoute.registerPerson);
                    if (mounted) {
                      _resumeScanning();
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colorScheme(context).secondary,
                    foregroundColor: colorScheme(context).onSecondary,
                  ),
                  icon: const Icon(Icons.person_add_alt_1_rounded),
                  label: const Text(
                    'Add Person',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
