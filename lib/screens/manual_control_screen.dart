import 'package:flutter/material.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../widgets/phone_camera_vision_widget.dart';
import 'autonomous_setup_screen.dart';

class ManualControlScreen extends StatefulWidget {
  final Robot selectedRobot;
  final Function(int) onTabChanged;

  const ManualControlScreen({
    super.key,
    required this.selectedRobot,
    required this.onTabChanged,
  });

  @override
  State<ManualControlScreen> createState() => _ManualControlScreenState();
}

class _ManualControlScreenState extends State<ManualControlScreen> {
  double currentSpeed = 0.6;
  bool isEmergencyStop = false;
  String currentMode = 'Manual';

  NavigationGuidance? guidance;
  LocationUpdate? liveLocation;

  Future<void> _sendDirection(String dir) async {
    if (isEmergencyStop) return;
    final res = await ApiService.sendMoveCommand(widget.selectedRobot.robotId, dir, currentSpeed);
    if (mounted) {
      if (res != null && res['location_update'] != null) {
        setState(() {
          liveLocation = LocationUpdate.fromJson(res['location_update']);
        });
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Drive: $dir (${currentSpeed.toStringAsFixed(1)} m/s)'),
          duration: const Duration(milliseconds: 500),
        ),
      );
    }
  }

  void _triggerEStop() {
    setState(() => isEmergencyStop = true);
    ApiService.triggerEmergencyStop(widget.selectedRobot.robotId).then((res) {
      if (mounted && res != null && res['location_update'] != null) {
        setState(() {
          liveLocation = LocationUpdate.fromJson(res['location_update']);
        });
      }
    });
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Color(0xFFEF4444)),
            SizedBox(width: 8),
            Text('EMERGENCY STOP', style: TextStyle(fontWeight: FontWeight.w900)),
          ],
        ),
        content: const Text('Motor power has been cut. Robot drive system halted immediately.'),
        actions: [
          TextButton(
            onPressed: () {
              setState(() => isEmergencyStop = false);
              Navigator.pop(ctx);
            },
            child: const Text('Reset & Resume'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasObstacle = guidance != null && guidance!.objectClass != null;
    final locLabel = liveLocation?.locationName ?? widget.selectedRobot.currentLocationName;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.chevron_left_rounded, color: Color(0xFF0F172A), size: 30),
          onPressed: () => widget.onTabChanged(0), // return to home
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Robot Control',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Color(0xFF0F172A), letterSpacing: -0.4),
            ),
            Text(
              '${widget.selectedRobot.name} · ${widget.selectedRobot.hardware}',
              style: const TextStyle(fontSize: 10.5, color: Color(0xFF64748B), fontWeight: FontWeight.w500),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 14.0),
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFDCFCE7),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  '● WS LIVE',
                  style: TextStyle(fontFamily: 'monospace', fontSize: 9.5, fontWeight: FontWeight.w700, color: Color(0xFF15803D)),
                ),
              ),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 18.0, vertical: 6.0),
        child: Column(
          children: [
            // Live WebSocket Video Feed Container
            _buildLiveVideoView(),
            const SizedBox(height: 6),

            // Live Navigation Decision Card (Move Left / Move Right / Move Forward / Move Backward)
            _buildNavigationDecisionBanner(),
            const SizedBox(height: 6),

            // Detected obstacle & distance banner
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Row(
                children: [
                  Text(
                    hasObstacle ? '● DETECTED: ' : '● STATUS: ',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 9,
                      color: hasObstacle ? const Color(0xFFEF4444) : const Color(0xFF15803D),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    hasObstacle ? '${guidance!.objectClass!.toUpperCase()} ' : 'PATH CLEAR ',
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                  ),
                  if (hasObstacle && guidance!.confidencePct != null)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                      decoration: BoxDecoration(
                        color: const Color(0xFFDCFCE7),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        '${guidance!.confidencePct}%',
                        style: const TextStyle(fontFamily: 'monospace', fontSize: 9, color: Color(0xFF15803D), fontWeight: FontWeight.w700),
                      ),
                    ),
                  const Spacer(),
                  Text(
                    hasObstacle && guidance!.distanceM != null
                        ? '${guidance!.distanceM!.toStringAsFixed(1)} m'
                        : 'CLEAR',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                      color: hasObstacle ? const Color(0xFFEF4444) : const Color(0xFF15803D),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),

            // Live Location Update Banner (based on movement, decisions & OCR DB match)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: (liveLocation?.ocrMatched == true) ? const Color(0xFFF5F3FF) : Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: (liveLocation?.ocrMatched == true) ? const Color(0xFFC4B5FD) : const Color(0xFFE2E8F0),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    (liveLocation?.ocrMatched == true) ? Icons.document_scanner_rounded : Icons.my_location_rounded,
                    size: 15,
                    color: (liveLocation?.ocrMatched == true) ? const Color(0xFF7C3AED) : const Color(0xFF4F46E5),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      liveLocation != null
                          ? '$locLabel · (${liveLocation!.x}m, ${liveLocation!.y}m) · ${liveLocation!.headingDeg}°'
                          : '$locLabel · Waiting for movement',
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (liveLocation?.ocrMatched == true)
                    Container(
                      margin: const EdgeInsets.only(right: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFF7C3AED),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: const Text(
                        'OCR DB',
                        style: TextStyle(fontFamily: 'monospace', fontSize: 8.5, fontWeight: FontWeight.w800, color: Colors.white),
                      ),
                    ),
                  Text(
                    liveLocation != null ? '${liveLocation!.distanceTraveledM}m' : '0.0m',
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 10.5, fontWeight: FontWeight.w800, color: Color(0xFF4F46E5)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Segmented mode switch: Manual | Auto
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: const Color(0xFFE2E8F0),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(9),
                        boxShadow: [
                          BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 4),
                        ],
                      ),
                      child: const Center(
                        child: Text(
                          'Manual',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Color(0xFF4F46E5)),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => AutonomousSetupScreen(selectedRobot: widget.selectedRobot, onTabChanged: widget.onTabChanged),
                          ),
                        );
                      },
                      child: const Center(
                        child: Text(
                          'Auto',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF94A3B8)),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Controls & Telemetry Layout
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // D-Pad
                _buildDPad(),
                const SizedBox(width: 16),
                // Sliders & Telemetry Tiles
                Expanded(
                  child: Column(
                    children: [
                      // Speed Slider
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('SPEED', style: TextStyle(fontFamily: 'monospace', fontSize: 8.5, color: Color(0xFF64748B), fontWeight: FontWeight.w700)),
                          Text('${currentSpeed.toStringAsFixed(1)} m/s', style: const TextStyle(fontFamily: 'monospace', fontSize: 9.5, fontWeight: FontWeight.w700, color: Color(0xFF334155))),
                        ],
                      ),
                      SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          activeTrackColor: const Color(0xFF4F46E5),
                          inactiveTrackColor: const Color(0xFFE0E7FF),
                          thumbColor: const Color(0xFF4F46E5),
                          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                          trackHeight: 5,
                        ),
                        child: Slider(
                          value: currentSpeed,
                          min: 0.2,
                          max: 1.2,
                          divisions: 10,
                          onChanged: (v) => setState(() => currentSpeed = v),
                        ),
                      ),
                      const SizedBox(height: 8),
                      // Telemetry Cards
                      Row(
                        children: [
                          Expanded(
                            child: _telemetryTile(
                              title: 'WI-FI',
                              value: '92%',
                              sub: 'WebSocket',
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _telemetryTile(
                              title: 'BOARD',
                              value: widget.selectedRobot.hardware.split('-')[0],
                              sub: 'CAM HD',
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Emergency Stop Button
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFFEE2E2),
                  elevation: 0,
                  side: const BorderSide(color: Color(0xFFFCA5A5)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: _triggerEStop,
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.stop_rounded, color: Color(0xFFEF4444), size: 20),
                    SizedBox(width: 8),
                    Text(
                      'Emergency Stop',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Color(0xFFEF4444)),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: _buildBottomNav(),
    );
  }

  Widget _buildLiveVideoView() {
    return PhoneCameraVisionWidget(
      robotId: widget.selectedRobot.robotId,
      onGuidanceUpdated: (summary, detections, locUpdate) {
        if (mounted) {
          setState(() {
            final primary = summary["primary"];
            guidance = NavigationGuidance(
              totalObstacles: detections.length,
              objectClass: primary != null ? primary["class"] : null,
              confidencePct: primary != null ? primary["confidence_pct"] : null,
              distanceM: primary != null && primary["distance_m"] != null
                  ? (primary["distance_m"] as num).toDouble()
                  : null,
              safetyStatus: summary["safety_status"] ?? "CLEAR",
              recommendedAction: summary["recommended_action"] ?? "MOVE FORWARD",
              instruction: summary["instruction"] ?? "Path is clear. Move Forward.",
              arrow: summary["arrow"] ?? "^ MOVE FORWARD ^",
            );
            if (locUpdate != null) {
              liveLocation = LocationUpdate.fromJson(locUpdate);
            }
          });
        }
      },
    );
  }

  Widget _buildNavigationDecisionBanner() {
    final action = guidance?.recommendedAction ?? "MOVE FORWARD";
    final instruction = guidance?.instruction ?? "Path is clear. Move Forward.";

    Color bgColor = const Color(0xFFF0FDF4);
    Color borderColor = const Color(0xFFBBF7D0);
    Color textColor = const Color(0xFF15803D);
    IconData actionIcon = Icons.arrow_upward_rounded;
    String displayLabel = "Move Forward";

    if (action.contains("STOP")) {
      bgColor = const Color(0xFFFEF2F2);
      borderColor = const Color(0xFFFECACA);
      textColor = const Color(0xFFB91C1C);
      actionIcon = Icons.stop_circle_rounded;
      displayLabel = "STOP";
    } else if (action.contains("LEFT")) {
      bgColor = const Color(0xFFFFFBEB);
      borderColor = const Color(0xFFFDE68A);
      textColor = const Color(0xFFB45309);
      actionIcon = Icons.turn_left_rounded;
      displayLabel = "Move Left";
    } else if (action.contains("RIGHT")) {
      bgColor = const Color(0xFFFFFBEB);
      borderColor = const Color(0xFFFDE68A);
      textColor = const Color(0xFFB45309);
      actionIcon = Icons.turn_right_rounded;
      displayLabel = "Move Right";
    } else if (action.contains("BACKWARD")) {
      bgColor = const Color(0xFFFEF2F2);
      borderColor = const Color(0xFFFECACA);
      textColor = const Color(0xFFB91C1C);
      actionIcon = Icons.arrow_downward_rounded;
      displayLabel = "Move Backward";
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: textColor.withValues(alpha: 0.08),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: textColor.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: Icon(actionIcon, color: textColor, size: 22),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'DECISION: $displayLabel',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    color: textColor,
                    letterSpacing: 0.4,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  instruction,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: textColor.withValues(alpha: 0.9),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDPad() {
    return SizedBox(
      width: 145,
      height: 145,
      child: Stack(
        children: [
          Align(
            alignment: Alignment.topCenter,
            child: _dPadBtn(Icons.arrow_drop_up_rounded, () => _sendDirection('MOVE FORWARD')),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: _dPadBtn(Icons.arrow_left_rounded, () => _sendDirection('MOVE LEFT')),
          ),
          Align(
            alignment: Alignment.center,
            child: _dPadBtn(Icons.stop_rounded, () => _sendDirection('STOP'), isCenter: true),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: _dPadBtn(Icons.arrow_right_rounded, () => _sendDirection('MOVE RIGHT')),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: _dPadBtn(Icons.arrow_drop_down_rounded, () => _sendDirection('MOVE BACKWARD')),
          ),
        ],
      ),
    );
  }

  Widget _dPadBtn(IconData icon, VoidCallback onTap, {bool isCenter = false}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: isCenter ? const Color(0xFFF1F5F9) : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFE2E8F0)),
          boxShadow: [
            BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 4, offset: const Offset(0, 2)),
          ],
        ),
        child: Center(
          child: Icon(icon, color: isCenter ? const Color(0xFF0F172A) : const Color(0xFF475569), size: isCenter ? 18 : 28),
        ),
      ),
    );
  }

  Widget _telemetryTile({required String title, required String value, required String sub}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontFamily: 'monospace', fontSize: 7.5, color: Color(0xFF94A3B8), fontWeight: FontWeight.w700)),
          const SizedBox(height: 2),
          Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Color(0xFF0F172A))),
          Text(sub, style: const TextStyle(fontFamily: 'monospace', fontSize: 7.5, color: Color(0xFF64748B))),
        ],
      ),
    );
  }

  Widget _buildBottomNav() {
    return Container(
      height: 64,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _navItem(0, Icons.home_rounded, 'Home'),
          _navItem(1, Icons.videocam_rounded, 'Live'),
          _navItem(2, Icons.settings_rounded, 'Settings'),
        ],
      ),
    );
  }

  Widget _navItem(int index, IconData icon, String label) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => widget.onTabChanged(index),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: index == 1 ? const Color(0xFF4F46E5) : const Color(0xFF94A3B8), size: 22),
          const SizedBox(height: 3),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: index == 1 ? const Color(0xFF4F46E5) : const Color(0xFF94A3B8),
            ),
          ),
        ],
      ),
    );
  }
}
