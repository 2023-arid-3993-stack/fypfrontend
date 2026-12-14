import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import '../services/api_service.dart';
import 'mjpeg_viewer.dart';

class PhoneCameraVisionWidget extends StatefulWidget {
  final int robotId;
  final int? missionId;
  final Function(
    Map<String, dynamic> summary,
    List<dynamic> detections,
    Map<String, dynamic>? locationUpdate,
  )? onGuidanceUpdated;

  const PhoneCameraVisionWidget({
    super.key,
    this.robotId = 1,
    this.missionId,
    this.onGuidanceUpdated,
  });

  @override
  State<PhoneCameraVisionWidget> createState() => _PhoneCameraVisionWidgetState();
}

class _PhoneCameraVisionWidgetState extends State<PhoneCameraVisionWidget> {
  CameraController? _cameraController;
  List<CameraDescription>? _cameras;
  bool _isCameraReady = false;
  bool _usePhoneCamera = true;
  bool _disposed = false;

  // WebSocket persistent connection state
  WebSocket? _ws;
  bool _wsConnected = false;
  bool _wsConnecting = false;
  bool _isCapturing = false;
  bool _awaitingServerResponse = false;
  Timer? _reconnectTimer;
  Timer? _ackTimeoutTimer;

  String _cameraStatus = "Initializing camera...";
  String? _networkError;
  bool _missionFinished = false;
  double _frameWidth = 480.0;
  double _frameHeight = 640.0;

  List<dynamic> _detections = [];
  Map<String, dynamic>? _latestSummary;
  Map<String, dynamic>? _ocrResult;
  Map<String, dynamic>? _locationUpdate;

  @override
  void initState() {
    super.initState();
    _initCamera();
  }

  Future<void> _initCamera() async {
    try {
      _cameras = await availableCameras();
      if (_cameras == null || _cameras!.isEmpty) {
        if (mounted) {
          setState(() {
            _cameraStatus = "No camera found on this device";
            _usePhoneCamera = false;
          });
        }
        return;
      }

      final backCamera = _cameras!.firstWhere(
        (cam) => cam.lensDirection == CameraLensDirection.back,
        orElse: () => _cameras!.first,
      );

      _cameraController = CameraController(
        backCamera,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );

      await _cameraController!.initialize();

      if (mounted && !_disposed) {
        setState(() {
          _isCameraReady = true;
          _cameraStatus = "Camera Ready";
        });
        _connectWebSocket();
      }
    } catch (e) {
      if (mounted && !_disposed) {
        setState(() {
          _cameraStatus = "Camera Error: $e";
          _usePhoneCamera = false;
        });
      }
    }
  }

  Future<void> _connectWebSocket() async {
    if (_disposed || !_usePhoneCamera || _wsConnecting || _wsConnected) return;

    _wsConnecting = true;
    final wsUrl = ApiService.getVisionWebSocketUrl(
      robotId: widget.robotId,
      missionId: widget.missionId,
    );

    try {
      final socket = await WebSocket.connect(wsUrl).timeout(const Duration(seconds: 4));
      if (_disposed || !_usePhoneCamera) {
        await socket.close();
        _wsConnecting = false;
        return;
      }

      _ws = socket;
      _wsConnected = true;
      _wsConnecting = false;
      _awaitingServerResponse = false;

      if (mounted) {
        setState(() {
          _networkError = null;
        });
      }

      socket.listen(
        _onWebSocketMessage,
        onError: (err) => _handleWebSocketDisconnect("WebSocket error: $err"),
        onDone: () => _handleWebSocketDisconnect("WebSocket closed"),
        cancelOnError: true,
      );

      // Start continuous frame streaming over the open WebSocket
      _sendNextFrame();
    } catch (e) {
      _wsConnecting = false;
      _handleWebSocketDisconnect("Cannot connect WebSocket at $wsUrl");
    }
  }

  void _onWebSocketMessage(dynamic data) {
    if (_disposed || !mounted) return;
    _ackTimeoutTimer?.cancel();
    _awaitingServerResponse = false;

    try {
      if (data is String) {
        final result = jsonDecode(data) as Map<String, dynamic>;
        if (result["type"] == "vision_result") {
          final detections = result["detections"] as List<dynamic>? ?? [];
          final summary = result["summary"] as Map<String, dynamic>? ?? {};
          final ocrResult = result["ocr_result"] as Map<String, dynamic>?;
          final locUpdate = result["location_update"] as Map<String, dynamic>?;
          final fw = (result["frame_width"] as num?)?.toDouble();
          final fh = (result["frame_height"] as num?)?.toDouble();

          final bool missionDone = locUpdate?["mission_completed"] == true;
          setState(() {
            _detections = detections;
            _latestSummary = summary;
            _ocrResult = ocrResult;
            _locationUpdate = locUpdate;
            if (fw != null && fw > 0) _frameWidth = fw;
            if (fh != null && fh > 0) _frameHeight = fh;
            _networkError = null;
            if (missionDone) {
              _missionFinished = true;
            }
          });

          widget.onGuidanceUpdated?.call(summary, detections, locUpdate);

          if (missionDone) {
            _closeWebSocket();
            return;
          }
        }
      }
    } catch (e) {
      // Ignore malformed frame payload and keep streaming
    }

    // Immediately capture and send the next frame for smooth real-time streaming
    Future.delayed(const Duration(milliseconds: 35), () {
      if (!_disposed && !_missionFinished && _wsConnected && _usePhoneCamera) {
        _sendNextFrame();
      }
    });
  }

  Future<void> _sendNextFrame() async {
    if (_disposed ||
        !_isCameraReady ||
        _cameraController == null ||
        !_cameraController!.value.isInitialized ||
        !_usePhoneCamera ||
        !_wsConnected ||
        _ws == null ||
        _isCapturing ||
        _awaitingServerResponse) {
      return;
    }

    _isCapturing = true;
    try {
      final xfile = await _cameraController!.takePicture();
      final bytes = await xfile.readAsBytes();
      if (_disposed || !_wsConnected || _ws == null) {
        _isCapturing = false;
        return;
      }

      _awaitingServerResponse = true;
      _ackTimeoutTimer?.cancel();
      _ackTimeoutTimer = Timer(const Duration(milliseconds: 2500), () {
        if (!_disposed && _awaitingServerResponse) {
          _awaitingServerResponse = false;
          _sendNextFrame();
        }
      });

      _ws!.add(bytes);
    } catch (e) {
      _awaitingServerResponse = false;
      if (_wsConnected && !_disposed) {
        Future.delayed(const Duration(milliseconds: 200), _sendNextFrame);
      }
    } finally {
      _isCapturing = false;
    }
  }

  void _handleWebSocketDisconnect(String reason) {
    _ackTimeoutTimer?.cancel();
    _ws = null;
    _wsConnected = false;
    _awaitingServerResponse = false;

    if (mounted && !_disposed) {
      setState(() {
        _networkError = reason;
      });
    }

    if (!_disposed && _usePhoneCamera) {
      _reconnectTimer?.cancel();
      _reconnectTimer = Timer(const Duration(seconds: 2), () {
        if (!_disposed && _usePhoneCamera) {
          _connectWebSocket();
        }
      });
    }
  }

  void _closeWebSocket() {
    _reconnectTimer?.cancel();
    _ackTimeoutTimer?.cancel();
    _wsConnected = false;
    _awaitingServerResponse = false;
    try {
      _ws?.close();
    } catch (_) {}
    _ws = null;
  }

  void _showIpDialog() {
    final controller = TextEditingController(text: ApiService.baseUrl);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Update Server IP', style: TextStyle(fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Enter the laptop IP running the FastAPI server:',
              style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: controller,
              decoration: InputDecoration(
                hintText: 'http://192.168.18.25:8000',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              final newUrl = controller.text.trim();
              if (newUrl.isNotEmpty) {
                ApiService.setBaseUrl(newUrl);
                _closeWebSocket();
                setState(() {
                  _networkError = null;
                });
                _connectWebSocket();
              }
              Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _closeWebSocket();
    _cameraController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final action = _latestSummary?["recommended_action"] as String? ?? "MOVE FORWARD";
    final isClear = action == "MOVE FORWARD" || action == "FORWARD";

    return Container(
      width: double.infinity,
      height: 230,
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF334155)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.3),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Stack(
          fit: StackFit.expand,
          children: [
            _usePhoneCamera ? _buildPhoneCameraView() : _buildRobotMjpegView(),

            // Top Status & Switch HUD
            Positioned(
              top: 10,
              left: 10,
              right: 10,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: (_wsConnected && _networkError == null)
                            ? const Color(0xFF22C55E).withValues(alpha: 0.5)
                            : const Color(0xFFEF4444).withValues(alpha: 0.5),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: (_wsConnected && _networkError == null)
                                ? const Color(0xFF22C55E)
                                : const Color(0xFFEF4444),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          _usePhoneCamera
                              ? (_missionFinished
                                  ? 'COMPLETED'
                                  : (_wsConnected ? 'LIVE STREAM' : 'RECONNECTING'))
                              : 'ROBOT FEED',
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),

                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_networkError != null)
                        GestureDetector(
                          onTap: _showIpDialog,
                          child: Container(
                            margin: const EdgeInsets.only(right: 6),
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                            decoration: BoxDecoration(
                              color: const Color(0xFFEF4444),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Row(
                              children: [
                                Icon(Icons.settings_ethernet_rounded, color: Colors.white, size: 12),
                                SizedBox(width: 3),
                                Text('Set IP', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.white)),
                              ],
                            ),
                          ),
                        ),
                      GestureDetector(
                        onTap: () {
                          setState(() {
                            _usePhoneCamera = !_usePhoneCamera;
                            if (_usePhoneCamera && _isCameraReady) {
                              _connectWebSocket();
                            } else {
                              _closeWebSocket();
                            }
                          });
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFF4F46E5),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _usePhoneCamera ? Icons.switch_video_rounded : Icons.camera_alt_rounded,
                                color: Colors.white,
                                size: 13,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                _usePhoneCamera ? 'Robot Feed' : 'Phone Cam',
                                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.white),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // Network Error Banner
            if (_usePhoneCamera && _networkError != null)
              Positioned(
                top: 45,
                left: 10,
                right: 10,
                child: GestureDetector(
                  onTap: _showIpDialog,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFF7F1D1D).withValues(alpha: 0.9),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFEF4444)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.error_outline_rounded, color: Color(0xFFFCA5A5), size: 16),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            '$_networkError · Tap to update server IP.',
                            style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

            // Bottom Detections & Location HUD
            if (_usePhoneCamera && _latestSummary != null)
              Positioned(
                bottom: 8,
                left: 10,
                right: 10,
                child: Builder(builder: (context) {
                  final bool isStop = action.contains("STOP");
                  final Color hudColor = isStop
                      ? const Color(0xFFEF4444)
                      : (isClear ? const Color(0xFF22C55E) : const Color(0xFFF59E0B));
                  final IconData hudIcon = isStop
                      ? Icons.stop_circle_rounded
                      : (isClear
                          ? Icons.navigation_rounded
                          : (action.contains("LEFT")
                              ? Icons.turn_left_rounded
                              : (action.contains("RIGHT") ? Icons.turn_right_rounded : Icons.warning_amber_rounded)));
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.82),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: hudColor),
                    ),
                    child: Row(
                      children: [
                        Icon(hudIcon, color: hudColor, size: 16),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _latestSummary!["instruction"] ?? "Scanning corridor...",
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              if (_locationUpdate != null)
                                Text(
                                  '${_locationUpdate!["location_name"]} · (${_locationUpdate!["x"]}m, ${_locationUpdate!["y"]}m)',
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    color: Color(0xFF93C5FD),
                                    fontSize: 9,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                            ],
                          ),
                        ),
                        if (_locationUpdate?["mission_completed"] == true)
                          Container(
                            margin: const EdgeInsets.only(right: 6),
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFF10B981),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text(
                              'COMPLETED',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 9,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        if (_ocrResult != null && _ocrResult!["matched"] == true)
                          Container(
                            margin: const EdgeInsets.only(right: 6),
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFF7C3AED),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              'OCR: ${_ocrResult!["matched_location_name"]}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 9,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        if (_detections.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFFEF4444),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              '${_detections.length} DETECTED',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 9,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                }),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildPhoneCameraView() {
    if (!_isCameraReady || _cameraController == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(color: Color(0xFF4F46E5)),
            const SizedBox(height: 12),
            Text(
              _cameraStatus,
              style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        CameraPreview(_cameraController!),
        CustomPaint(
          painter: YoloBoundingBoxPainter(
            detections: _detections,
            ocrResult: _ocrResult,
            safeArea: _latestSummary?["safe_area"] as Map<String, dynamic>?,
            recommendedAction: _latestSummary?["recommended_action"] as String? ?? "MOVE FORWARD",
            missionCompleted: _locationUpdate?["mission_completed"] == true,
            frameWidth: _frameWidth,
            frameHeight: _frameHeight,
          ),
        ),
      ],
    );
  }

  Widget _buildRobotMjpegView() {
    return MjpegViewer(
      streamUrl: ApiService.liveStreamUrl,
      fit: BoxFit.cover,
    );
  }
}

/// Paints the visible Safe Area Bounding Box, YOLOv8 obstacle boxes, and OCR location boxes directly over CameraPreview
class YoloBoundingBoxPainter extends CustomPainter {
  final List<dynamic> detections;
  final Map<String, dynamic>? ocrResult;
  final Map<String, dynamic>? safeArea;
  final String recommendedAction;
  final bool missionCompleted;
  final double frameWidth;
  final double frameHeight;

  YoloBoundingBoxPainter({
    required this.detections,
    this.ocrResult,
    this.safeArea,
    this.recommendedAction = 'MOVE FORWARD',
    this.missionCompleted = false,
    this.frameWidth = 480.0,
    this.frameHeight = 640.0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final double scaleX = size.width / frameWidth;
    final double scaleY = size.height / frameHeight;

    // 0. Always draw visible Safe Area Bounding Box inside the camera view
    final norm = (safeArea?['norm_bbox'] as List<dynamic>?) ?? const [0.25, 0.22, 0.75, 0.90];
    final double sx1 = (norm[0] as num).toDouble() * size.width;
    final double sy1 = (norm[1] as num).toDouble() * size.height;
    final double sx2 = (norm[2] as num).toDouble() * size.width;
    final double sy2 = (norm[3] as num).toDouble() * size.height;
    final Rect safeRect = Rect.fromLTRB(sx1, sy1, sx2, sy2);

    final bool safeViolated = safeArea?['violated'] == true;
    final bool isStopped = recommendedAction.contains('STOP');

    Color safeColor = const Color(0xFF22C55E);
    String safeTag = 'SAFE ZONE · CLEAR';
    if (missionCompleted) {
      safeColor = const Color(0xFF10B981);
      safeTag = 'ARRIVED · MISSION COMPLETED';
    } else if (isStopped) {
      safeColor = const Color(0xFFEF4444);
      safeTag = 'SAFE ZONE · STOP';
    } else if (safeViolated) {
      safeColor = const Color(0xFFF59E0B);
      safeTag = 'SAFE ZONE · $recommendedAction';
    }

    canvas.drawRect(
      safeRect,
      Paint()
        ..color = safeColor.withValues(alpha: safeViolated || isStopped ? 0.14 : 0.06)
        ..style = PaintingStyle.fill,
    );
    canvas.drawRect(
      safeRect,
      Paint()
        ..color = safeColor.withValues(alpha: 0.85)
        ..strokeWidth = 2.0
        ..style = PaintingStyle.stroke,
    );

    // Crisp corner brackets on the Safe Area box
    const double corner = 12.0;
    final bracketPaint = Paint()
      ..color = safeColor
      ..strokeWidth = 3.5
      ..style = PaintingStyle.stroke;
    // Top-left
    canvas.drawLine(Offset(sx1, sy1), Offset(sx1 + corner, sy1), bracketPaint);
    canvas.drawLine(Offset(sx1, sy1), Offset(sx1, sy1 + corner), bracketPaint);
    // Top-right
    canvas.drawLine(Offset(sx2, sy1), Offset(sx2 - corner, sy1), bracketPaint);
    canvas.drawLine(Offset(sx2, sy1), Offset(sx2, sy1 + corner), bracketPaint);
    // Bottom-left
    canvas.drawLine(Offset(sx1, sy2), Offset(sx1 + corner, sy2), bracketPaint);
    canvas.drawLine(Offset(sx1, sy2), Offset(sx1, sy2 - corner), bracketPaint);
    // Bottom-right
    canvas.drawLine(Offset(sx2, sy2), Offset(sx2 - corner, sy2), bracketPaint);
    canvas.drawLine(Offset(sx2, sy2), Offset(sx2, sy2 - corner), bracketPaint);

    final safeSpan = TextSpan(
      text: safeTag,
      style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w800),
    );
    final safePainter = TextPainter(text: safeSpan, textDirection: TextDirection.ltr)..layout();
    final safeTagRect = Rect.fromLTWH(sx1 + 4, (sy1 - 16).clamp(0, size.height), safePainter.width + 8, 14);
    canvas.drawRRect(RRect.fromRectAndRadius(safeTagRect, const Radius.circular(3)), Paint()..color = safeColor);
    safePainter.paint(canvas, Offset(sx1 + 8, (sy1 - 15).clamp(0, size.height)));

    // 1. Paint OCR sign box (Violet when matched to DB, Indigo otherwise)
    if (ocrResult != null && ocrResult!['bbox'] != null) {
      final obbox = ocrResult!['bbox'] as List<dynamic>;
      if (obbox.length >= 4) {
        final double oLeft = (obbox[0] as num).toDouble() * scaleX;
        final double oTop = (obbox[1] as num).toDouble() * scaleY;
        final double oRight = (obbox[2] as num).toDouble() * scaleX;
        final double oBottom = (obbox[3] as num).toDouble() * scaleY;
        final bool isMatched = ocrResult!['matched'] == true;
        final Color ocrColor = isMatched ? const Color(0xFF7C3AED) : const Color(0xFF6366F1);

        final ocrPaint = Paint()
          ..color = ocrColor
          ..strokeWidth = 2.5
          ..style = PaintingStyle.stroke;

        canvas.drawRect(Rect.fromLTRB(oLeft, oTop, oRight, oBottom), ocrPaint);

        final String ocrLabel = isMatched
            ? 'OCR: ${ocrResult!['matched_location_name']}'
            : 'OCR: ${ocrResult!['detected_text']}';
        final oSpan = TextSpan(
          text: ocrLabel,
          style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
        );
        final oPainter = TextPainter(text: oSpan, textDirection: TextDirection.ltr)..layout();
        final oBgRect = Rect.fromLTWH(oLeft, (oTop - 18).clamp(0, size.height), oPainter.width + 8, 16);
        canvas.drawRect(oBgRect, Paint()..color = ocrColor);
        oPainter.paint(canvas, Offset(oLeft + 4, (oTop - 16).clamp(0, size.height)));
      }
    }

    if (detections.isEmpty) return;

    for (var det in detections) {
      final bbox = det['bbox'] as List<dynamic>?;
      if (bbox == null || bbox.length < 4) continue;

      final double left = (bbox[0] as num).toDouble() * scaleX;
      final double top = (bbox[1] as num).toDouble() * scaleY;
      final double right = (bbox[2] as num).toDouble() * scaleX;
      final double bottom = (bbox[3] as num).toDouble() * scaleY;

      final double dist = (det['distance_m'] as num?)?.toDouble() ?? 2.0;
      final String cls = (det['class'] as String? ?? 'object').toUpperCase();
      final bool inSafe = det['in_safe_area'] == true;

      Color boxColor = const Color(0xFF22C55E); // Green
      if (dist <= 1.2) {
        boxColor = const Color(0xFFEF4444); // Red
      } else if (inSafe || dist <= 2.0) {
        boxColor = const Color(0xFFF59E0B); // Amber
      }

      final paint = Paint()
        ..color = boxColor
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke;

      final rect = Rect.fromLTRB(left, top, right, bottom);
      canvas.drawRect(rect, paint);

      final cx = (left + right) / 2;
      final cy = (top + bottom) / 2;
      canvas.drawLine(Offset(cx - 8, cy), Offset(cx + 8, cy), paint);
      canvas.drawLine(Offset(cx, cy - 8), Offset(cx, cy + 8), paint);

      final label = '$cls · ${dist.toStringAsFixed(1)}m';
      final textSpan = TextSpan(
        text: label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 10,
          fontWeight: FontWeight.bold,
        ),
      );
      final textPainter = TextPainter(
        text: textSpan,
        textDirection: TextDirection.ltr,
      )..layout();

      final bgRect = Rect.fromLTWH(left, (top - 18).clamp(0, size.height), textPainter.width + 8, 16);
      final bgPaint = Paint()..color = boxColor;
      canvas.drawRect(bgRect, bgPaint);
      textPainter.paint(canvas, Offset(left + 4, (top - 16).clamp(0, size.height)));
    }
  }

  @override
  bool shouldRepaint(covariant YoloBoundingBoxPainter oldDelegate) {
    return true;
  }
}
