import 'dart:async';
import 'package:flutter/material.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../widgets/phone_camera_vision_widget.dart';

class LiveTrackingScreen extends StatefulWidget {
  final int missionId;
  final Robot selectedRobot;
  final Function(int) onTabChanged;
  final String pickupName;
  final String dropName;

  const LiveTrackingScreen({
    super.key,
    required this.missionId,
    required this.selectedRobot,
    required this.onTabChanged,
    required this.pickupName,
    required this.dropName,
  });

  @override
  State<LiveTrackingScreen> createState() => _LiveTrackingScreenState();
}

class _LiveTrackingScreenState extends State<LiveTrackingScreen> {
  LiveMissionTelemetry? telemetry;
  LocationUpdate? liveLocation;
  bool _notifiedCompleteOcr = false;
  bool _navigatedAfterComplete = false;
  Timer? _redirectTimer;

  @override
  void initState() {
    super.initState();
    _fetchInitialMissionState();
  }

  @override
  void dispose() {
    _redirectTimer?.cancel();
    super.dispose();
  }

  void _returnToLocationSelection() {
    if (_navigatedAfterComplete || !mounted) return;
    _navigatedAfterComplete = true;
    _redirectTimer?.cancel();
    Navigator.popUntil(context, (r) => r.isFirst);
    widget.onTabChanged(1);
  }

  void _showMissionCompletedDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Row(
          children: [
            Icon(Icons.check_circle_rounded, color: Color(0xFF15803D), size: 26),
            SizedBox(width: 10),
            Text(
              'Mission Completed',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
            ),
          ],
        ),
        content: Text(
          'Arrived at ${widget.dropName}. Returning to location selection to start a new mission.',
          style: const TextStyle(fontSize: 13.5, color: Color(0xFF475569), height: 1.4),
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF15803D),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: _returnToLocationSelection,
            child: const Text('New Mission', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
    _redirectTimer = Timer(const Duration(seconds: 3), _returnToLocationSelection);
  }

  Future<void> _fetchInitialMissionState() async {
    final t = await ApiService.getLiveMission(widget.missionId);
    if (mounted && t != null) {
      setState(() => telemetry = t);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.chevron_left_rounded, color: Color(0xFF0F172A), size: 30),
          onPressed: () => Navigator.pop(context),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Live Tracking',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Color(0xFF0F172A), letterSpacing: -0.4),
            ),
            Text(
              '${widget.pickupName} → ${widget.dropName} · autonomous',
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
            const SizedBox(height: 8),

            // Live Navigation Decision Card (Move Left / Move Right / Move Forward / Move Backward)
            _buildNavigationDecisionBanner(),
            const SizedBox(height: 10),

            // DETECTED OBSTACLES CARD
            _buildObstacleCard(),
            const SizedBox(height: 12),

            // ROUTE PROGRESS CARD
            _buildRouteProgressCard(),
            const SizedBox(height: 12),

            // CURRENT POSITION CARD
            _buildCurrentPositionCard(),
            const SizedBox(height: 16),
          ],
        ),
      ),
      bottomNavigationBar: _buildBottomNav(),
    );
  }

  Widget _buildLiveVideoView() {
    return PhoneCameraVisionWidget(
      robotId: widget.selectedRobot.robotId,
      missionId: widget.missionId,
      onGuidanceUpdated: (summary, detections, locUpdate) {
        if (mounted) {
          LocationUpdate? parsedLoc;
          if (locUpdate != null) {
            parsedLoc = LocationUpdate.fromJson(locUpdate);
          }
          setState(() {
            if (parsedLoc != null) {
              liveLocation = parsedLoc;
            }
            final missionProg = locUpdate?["mission_progress"] as Map<String, dynamic>?;
            final primary = summary["primary"];
            final isCompleted = (parsedLoc?.missionCompleted == true) ||
                (locUpdate?["mission_status"] == 'SUCCESS');

            telemetry = LiveMissionTelemetry(
              missionId: widget.missionId,
              robotId: widget.selectedRobot.robotId,
              status: isCompleted ? 'SUCCESS' : (telemetry?.status ?? 'IN_PROGRESS'),
              pickup: telemetry?.pickup ?? widget.pickupName,
              drop: telemetry?.drop ?? widget.dropName,
              totalDistanceM: missionProg?["total_distance_m"] ?? telemetry?.totalDistanceM ?? 70,
              distanceSoFarM: isCompleted
                  ? (missionProg?["total_distance_m"] ?? telemetry?.totalDistanceM ?? 70)
                  : (missionProg?["distance_so_far_m"] ?? telemetry?.distanceSoFarM ?? 0),
              speedMps: isCompleted
                  ? 0.0
                  : ((missionProg?["speed_mps"] as num?)?.toDouble() ?? telemetry?.speedMps ?? 0.6),
              etaSeconds: isCompleted ? 0 : (missionProg?["eta_seconds"] ?? telemetry?.etaSeconds ?? 116),
              positionNote: liveLocation?.positionNote ?? telemetry?.positionNote ?? 'In transit',
              safetyStatus: summary["safety_status"] ?? "CLEAR",
              closestDistanceM: (summary["closest_distance_m"] as num?)?.toDouble(),
              primaryObstacleClass: primary != null ? primary["class"] : null,
              primaryConfidence: primary != null ? primary["confidence_pct"] : null,
              recommendedAction: isCompleted ? "STOP" : (summary["recommended_action"] ?? "MOVE FORWARD"),
              instruction: summary["instruction"] ?? "Path is clear. Move Forward.",
            );
          });

          if (parsedLoc != null && parsedLoc.missionCompleted && !_notifiedCompleteOcr) {
            _notifiedCompleteOcr = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) {
                _showMissionCompletedDialog();
              }
            });
          }
        }
      },
    );
  }

  Widget _buildNavigationDecisionBanner() {
    final action = telemetry?.recommendedAction ?? "MOVE FORWARD";
    final instruction = telemetry?.instruction ?? "Path is clear. Move Forward.";
    final isMissionDone = telemetry?.status == 'SUCCESS' || liveLocation?.missionCompleted == true;

    Color bgColor = const Color(0xFFF0FDF4);
    Color borderColor = const Color(0xFFBBF7D0);
    Color textColor = const Color(0xFF15803D);
    IconData actionIcon = Icons.arrow_upward_rounded;
    String displayLabel = "Move Forward";

    if (isMissionDone) {
      bgColor = const Color(0xFFECFDF5);
      borderColor = const Color(0xFF6EE7B7);
      textColor = const Color(0xFF047857);
      actionIcon = Icons.flag_circle_rounded;
      displayLabel = "STOP · Mission Completed";
    } else if (action.contains("STOP")) {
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
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(14),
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
            padding: const EdgeInsets.all(7),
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
                    fontSize: 11.5,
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

  Widget _buildObstacleCard() {
    final hasObstacle = telemetry?.primaryObstacleClass != null;
    final obstacleName = telemetry?.primaryObstacleClass?.toUpperCase() ?? "NONE";
    final confidence = telemetry?.primaryConfidence ?? 0;
    final dist = telemetry?.closestDistanceM != null ? telemetry!.closestDistanceM!.toStringAsFixed(1) : "--";
    final action = telemetry?.recommendedAction ?? "MOVE FORWARD";

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 3.5,
                    backgroundColor: hasObstacle ? const Color(0xFFEF4444) : const Color(0xFF22C55E),
                  ),
                  const SizedBox(width: 6),
                  const Text(
                    'DETECTED OBSTACLES',
                    style: TextStyle(fontFamily: 'monospace', fontSize: 8.5, color: Color(0xFF64748B), fontWeight: FontWeight.w700, letterSpacing: 0.8),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                decoration: BoxDecoration(
                  color: hasObstacle ? const Color(0xFFFEE2E2) : const Color(0xFFDCFCE7),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  hasObstacle ? '● OBSTACLE IN PATH' : '● PATH CLEAR',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 8,
                    color: hasObstacle ? const Color(0xFFEF4444) : const Color(0xFF15803D),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: hasObstacle ? const Color(0xFFFFF7ED) : const Color(0xFFF0FDF4),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: hasObstacle ? const Color(0xFFFED7AA) : const Color(0xFFBBF7D0)),
            ),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: hasObstacle ? const Color(0xFFFFEDD5) : const Color(0xFFDCFCE7),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    hasObstacle ? Icons.warning_amber_rounded : Icons.check_circle_outline_rounded,
                    color: hasObstacle ? const Color(0xFFD97706) : const Color(0xFF15803D),
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            hasObstacle ? '$obstacleName ' : 'No Obstacle Detected',
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                          ),
                          if (hasObstacle)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                              decoration: BoxDecoration(color: const Color(0xFFDCFCE7), borderRadius: BorderRadius.circular(3)),
                              child: Text('$confidence% Match', style: const TextStyle(fontFamily: 'monospace', fontSize: 8.5, color: Color(0xFF15803D), fontWeight: FontWeight.w700)),
                            ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        hasObstacle ? 'Real-time WebSocket obstacle avoidance' : 'Corridor clear · Real-time WebSocket stream',
                        style: const TextStyle(fontSize: 9.5, color: Color(0xFF64748B)),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const Text('DISTANCE', style: TextStyle(fontFamily: 'monospace', fontSize: 7, color: Color(0xFF94A3B8), fontWeight: FontWeight.w700)),
                    Text(
                      hasObstacle ? '$dist m' : 'CLEAR',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                        color: hasObstacle ? const Color(0xFFEF4444) : const Color(0xFF15803D),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('AI MODEL', style: TextStyle(fontFamily: 'monospace', fontSize: 7.5, color: Color(0xFF94A3B8), fontWeight: FontWeight.w700)),
                  SizedBox(height: 2),
                  Text('YOLOv8 ONNX', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF0F172A))),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const Text('SAFETY ZONE', style: TextStyle(fontFamily: 'monospace', fontSize: 7.5, color: Color(0xFF94A3B8), fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(
                    telemetry?.safetyStatus ?? 'CLEAR',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: hasObstacle ? const Color(0xFFD97706) : const Color(0xFF15803D),
                    ),
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  const Text('DIRECTION', style: TextStyle(fontFamily: 'monospace', fontSize: 7.5, color: Color(0xFF94A3B8), fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(
                    action,
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF15803D)),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRouteProgressCard() {
    final totalDist = telemetry?.totalDistanceM ?? 70;
    final distSoFar = telemetry?.distanceSoFarM ?? 0;
    final progress = totalDist > 0 ? (distSoFar / totalDist).clamp(0.0, 1.0) : 0.0;
    final etaSec = telemetry?.etaSeconds ?? 0;
    final speed = telemetry?.speedMps ?? 0.6;
    final etaStr = "${etaSec ~/ 60}:${(etaSec % 60).toString().padLeft(2, '0')}";
    final isCompleted = telemetry?.status == 'SUCCESS' || (liveLocation?.missionCompleted == true);
    final isPickupStarted = liveLocation?.missionPickupStarted == true;

    final Color phaseBg = isCompleted
        ? const Color(0xFFDCFCE7)
        : (isPickupStarted ? const Color(0xFFEDE9FE) : const Color(0xFFFEF3C7));
    final Color phaseTextColor = isCompleted
        ? const Color(0xFF15803D)
        : (isPickupStarted ? const Color(0xFF6D28D9) : const Color(0xFFB45309));
    final String phaseLabel = isCompleted
        ? 'COMPLETED · ARRIVED AT ${widget.dropName.toUpperCase()}'
        : (isPickupStarted
            ? 'IN TRANSIT · ${widget.pickupName.toUpperCase()} -> ${widget.dropName.toUpperCase()}'
            : 'AWAITING START · ${widget.pickupName.toUpperCase()}');

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isCompleted ? const Color(0xFF6EE7B7) : const Color(0xFFE2E8F0)),
      ),
      child: Column(
        children: [
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: phaseBg,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              phaseLabel,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 8.5,
                fontWeight: FontWeight.w800,
                color: phaseTextColor,
              ),
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(widget.pickupName, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Color(0xFF0F172A))),
              Text(widget.dropName, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Color(0xFF0F172A))),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: isCompleted ? 1.0 : progress,
              minHeight: 6,
              backgroundColor: const Color(0xFFEEF2FF),
              valueColor: AlwaysStoppedAnimation<Color>(
                isCompleted ? const Color(0xFF10B981) : const Color(0xFF4F46E5),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('DIST ${isCompleted ? totalDist : distSoFar} / $totalDist m', style: const TextStyle(fontFamily: 'monospace', fontSize: 9, color: Color(0xFF64748B), fontWeight: FontWeight.w700)),
              Text('ETA $etaStr', style: const TextStyle(fontFamily: 'monospace', fontSize: 9, color: Color(0xFF64748B), fontWeight: FontWeight.w700)),
              Text('${speed.toStringAsFixed(1)} m/s', style: const TextStyle(fontFamily: 'monospace', fontSize: 9, color: Color(0xFF64748B), fontWeight: FontWeight.w700)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCurrentPositionCard() {
    final posNote = liveLocation?.positionNote ?? telemetry?.positionNote ?? "Main Path · En route to ${widget.dropName}";
    final coordsText = liveLocation != null
        ? 'Location: ${liveLocation!.locationName} · (${liveLocation!.x}m, ${liveLocation!.y}m) · ${liveLocation!.headingDeg}°'
        : 'Real-time WebSocket tracking active';
    final safety = telemetry?.safetyStatus ?? "CLEAR";
    final isClear = safety == "CLEAR";
    final isCompleted = telemetry?.status == 'SUCCESS' || (liveLocation?.missionCompleted == true);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'CURRENT POSITION & LOCATION UPDATE',
                style: TextStyle(fontFamily: 'monospace', fontSize: 8, color: Color(0xFF94A3B8), fontWeight: FontWeight.w700, letterSpacing: 0.8),
              ),
              if (liveLocation?.ocrMatched == true)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFF7C3AED),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: const Text(
                    'OCR VERIFIED',
                    style: TextStyle(fontFamily: 'monospace', fontSize: 8, fontWeight: FontWeight.w800, color: Colors.white),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            posNote,
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
          ),
          const SizedBox(height: 2),
          Text(
            coordsText,
            style: TextStyle(fontSize: 10.5, color: isClear ? const Color(0xFF15803D) : const Color(0xFFD97706), fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: isCompleted
                ? OutlinedButton.icon(
                    icon: const Icon(Icons.add_location_alt_rounded, color: Color(0xFF15803D), size: 16),
                    label: const Text('New Mission', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF15803D))),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Color(0xFFBBF7D0)),
                      backgroundColor: const Color(0xFFF0FDF4),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    onPressed: _returnToLocationSelection,
                  )
                : OutlinedButton.icon(
                    icon: const Icon(Icons.stop_circle_rounded, color: Color(0xFFEF4444), size: 16),
                    label: const Text('Abort Mission', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFFEF4444))),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Color(0xFFFECACA)),
                      backgroundColor: const Color(0xFFFEF2F2),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    onPressed: () async {
                      await ApiService.completeMission(widget.missionId, status: "STOPPED");
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Mission aborted.')),
                        );
                        Navigator.popUntil(context, (r) => r.isFirst);
                        widget.onTabChanged(0);
                      }
                    },
                  ),
          ),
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
      onTap: () {
        Navigator.popUntil(context, (r) => r.isFirst);
        widget.onTabChanged(index);
      },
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
