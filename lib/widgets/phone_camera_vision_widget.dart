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
  int _successFrames = 0;
  double _frameWidth = 480.0;
  double _frameHeight = 640.0;

  List<dynamic> _detections = [];
  Map<String, dynamic>? _latestSummary;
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
          final locUpdate = result["location_update"] as Map<String, dynamic>?;
          final fw = (result["frame_width"] as num?)?.toDouble();
          final fh = (result["frame_height"] as num?)?.toDouble();

          setState(() {
            _detections = detections;
            _latestSummary = summary;
            _locationUpdate = locUpdate;
            if (fw != null && fw > 0) _frameWidth = fw;
            if (fh != null && fh > 0) _frameHeight = fh;
            _networkError = null;
            _successFrames++;
          });

          widget.onGuidanceUpdated?.call(summary, detections, locUpdate);
        }
      }
    } catch (e) {
      // Ignore malformed frame payload and keep streaming
    }

    // Immediately capture and send the next frame for smooth real-time streaming
    Future.delayed(const Duration(milliseconds: 35), () {
      if (!_disposed && _wsConnected && _usePhoneCamera) {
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
                              ? (_wsConnected ? 'WS STREAM ($_successFrames)' : 'WS RECONNECTING')
                              : 'ROBOT MJPEG STREAM',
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
                            '$_networkError\nTap here to verify/change backend IP address.',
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
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.82),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: isClear ? const Color(0xFF22C55E) : const Color(0xFFF59E0B),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        isClear
                            ? Icons.navigation_rounded
                            : (action.contains("LEFT")
                                ? Icons.turn_left_rounded
                                : (action.contains("RIGHT") ? Icons.turn_right_rounded : Icons.warning_amber_rounded)),
                        color: isClear ? const Color(0xFF22C55E) : const Color(0xFFF59E0B),
                        size: 16,
                      ),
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
                ),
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
        if (_detections.isNotEmpty)
          CustomPaint(
            painter: YoloBoundingBoxPainter(
              detections: _detections,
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

/// Paints YOLOv8 detection boxes and distance tags directly on top of the CameraPreview
class YoloBoundingBoxPainter extends CustomPainter {
  final List<dynamic> detections;
  final double frameWidth;
  final double frameHeight;

  YoloBoundingBoxPainter({
    required this.detections,
    this.frameWidth = 480.0,
    this.frameHeight = 640.0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (detections.isEmpty) return;

    final double scaleX = size.width / frameWidth;
    final double scaleY = size.height / frameHeight;

    for (var det in detections) {
      final bbox = det['bbox'] as List<dynamic>?;
      if (bbox == null || bbox.length < 4) continue;

      final double left = (bbox[0] as num).toDouble() * scaleX;
      final double top = (bbox[1] as num).toDouble() * scaleY;
      final double right = (bbox[2] as num).toDouble() * scaleX;
      final double bottom = (bbox[3] as num).toDouble() * scaleY;

      final double dist = (det['distance_m'] as num?)?.toDouble() ?? 2.5;
      final String cls = (det['class'] as String? ?? 'object').toUpperCase();
      final int conf = (det['confidence_pct'] as num?)?.toInt() ?? 90;
      final String zone = det['zone'] as String? ?? 'CENTER';

      Color boxColor = const Color(0xFF22C55E); // Green
      if (dist < 1.8) {
        boxColor = const Color(0xFFEF4444); // Red
      } else if (dist < 3.0) {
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

      final label = '$cls $conf% | ${dist.toStringAsFixed(1)}m [$zone]';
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
