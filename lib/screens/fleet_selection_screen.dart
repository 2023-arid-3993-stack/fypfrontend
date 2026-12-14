import 'package:flutter/material.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import 'home_screen.dart';

class FleetSelectionScreen extends StatefulWidget {
  const FleetSelectionScreen({Key? key}) : super(key: key);

  @override
  State<FleetSelectionScreen> createState() => _FleetSelectionScreenState();
}

class _FleetSelectionScreenState extends State<FleetSelectionScreen> {
  List<Robot> robots = [];
  int? selectedRobotId;
  bool isLoading = true;
  bool isConnecting = false;

  @override
  void initState() {
    super.initState();
    _loadRobots();
  }

  void _showIpDialog() {
    final controller = TextEditingController(text: ApiService.baseUrl);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Update Backend IP', style: TextStyle(fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Enter laptop Wi-Fi / Hotspot IP (or http://127.0.0.1:8000 with USB adb reverse):',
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
                Navigator.pop(ctx);
                setState(() => isLoading = true);
                _loadRobots();
              }
            },
            child: const Text('Save & Retry'),
          ),
        ],
      ),
    );
  }

  Future<void> _loadRobots() async {
    if (mounted) {
      setState(() => isLoading = true);
    }
    final list = await ApiService.fetchRobots();
    if (!mounted) return;
    setState(() {
      robots = list;
      isLoading = false;
      final availableList = robots.where((r) => r.status == 'AVAILABLE').toList();
      if (availableList.isNotEmpty) {
        final keepExisting = availableList.any((r) => r.robotId == selectedRobotId);
        if (!keepExisting) {
          selectedRobotId = availableList.first.robotId;
        }
      } else {
        selectedRobotId = null;
      }
    });
  }

  Future<void> _connectToSelectedRobot(Robot selectedRobot) async {
    if (isConnecting || isLoading || selectedRobot.status != 'AVAILABLE') return;
    setState(() => isConnecting = true);

    final connectedRobot = await ApiService.connectRobot(selectedRobot.robotId);
    if (!mounted) return;

    setState(() => isConnecting = false);
    if (connectedRobot != null) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => HomeScreen(selectedRobot: connectedRobot),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFFEF4444),
          content: Text('Unable to connect to ${selectedRobot.name}.'),
        ),
      );
      _loadRobots();
    }
  }

  @override
  Widget build(BuildContext context) {
    final availableRobots = robots.where((r) => r.status == 'AVAILABLE').toList();
    final busyOfflineRobots = robots.where((r) => r.status != 'AVAILABLE').toList();
    Robot? selectedRobot;
    if (selectedRobotId != null) {
      for (final r in availableRobots) {
        if (r.robotId == selectedRobotId) {
          selectedRobot = r;
          break;
        }
      }
    }

    final bool canConnect = !isLoading &&
        !isConnecting &&
        availableRobots.isNotEmpty &&
        selectedRobot != null &&
        selectedRobot.status == 'AVAILABLE';

    String buttonLabel;
    if (isLoading) {
      buttonLabel = 'Loading Robots...';
    } else if (isConnecting && selectedRobot != null) {
      final shortName = selectedRobot.name.replaceAll("VisionBot · ", "").replaceAll("VisionBot ", "");
      buttonLabel = 'Connecting to $shortName...';
    } else if (canConnect) {
      final shortName = selectedRobot.name.replaceAll("VisionBot · ", "").replaceAll("VisionBot ", "");
      buttonLabel = 'Connect to $shortName';
    } else if (robots.isEmpty) {
      buttonLabel = 'No Robots Found';
    } else {
      buttonLabel = 'No Available Robot';
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 12.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 12),
              const Text(
                'Available Robots',
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF0F172A),
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${robots.length} devices detected · ${availableRobots.length} available',
                style: const TextStyle(
                  fontSize: 12,
                  color: Color(0xFF64748B),
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 24),

              Expanded(
                child: isLoading
                    ? const Center(child: CircularProgressIndicator(color: Color(0xFF4F46E5)))
                    : robots.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Icons.wifi_off_rounded, size: 54, color: Color(0xFF94A3B8)),
                                const SizedBox(height: 12),
                                const Text(
                                  'No Robots Connected',
                                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Make sure backend is running at:\n${ApiService.baseUrl}',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                                ),
                                const SizedBox(height: 16),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    ElevatedButton.icon(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: const Color(0xFF4F46E5),
                                        foregroundColor: Colors.white,
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                      ),
                                      onPressed: () {
                                        setState(() => isLoading = true);
                                        _loadRobots();
                                      },
                                      icon: const Icon(Icons.refresh_rounded, size: 18),
                                      label: const Text('Retry'),
                                    ),
                                    const SizedBox(width: 10),
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: const Color(0xFF4F46E5),
                                        side: const BorderSide(color: Color(0xFF4F46E5)),
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                      ),
                                      onPressed: _showIpDialog,
                                      icon: const Icon(Icons.settings_ethernet_rounded, size: 18),
                                      label: const Text('Change IP'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          )
                        : ListView(
                            children: [
                              if (availableRobots.isNotEmpty) ...[
                                const Text(
                                  'AVAILABLE NOW',
                                  style: TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF94A3B8),
                                    letterSpacing: 1.1,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                ...availableRobots.map((robot) => _buildRobotCard(robot, isAvailable: true)),
                              ],
                              const SizedBox(height: 20),
                              if (busyOfflineRobots.isNotEmpty) ...[
                                const Text(
                                  'BUSY / OFFLINE',
                                  style: TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF94A3B8),
                                    letterSpacing: 1.1,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                ...busyOfflineRobots.map((robot) => _buildRobotCard(robot, isAvailable: false)),
                              ],
                            ],
                          ),
              ),

              // Connect Button (strictly disabled until robots finish loading & an AVAILABLE robot is selected)
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: canConnect ? const Color(0xFF4F46E5) : const Color(0xFFCBD5E1),
                    disabledBackgroundColor: const Color(0xFFCBD5E1),
                    disabledForegroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: canConnect
                      ? () => _connectToSelectedRobot(selectedRobot!)
                      : null,
                  child: isConnecting || isLoading
                      ? Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              buttonLabel,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        )
                      : Text(
                          buttonLabel,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 8),
              Center(
                child: Text(
                  canConnect
                      ? 'TAP CONNECT TO ENTER ROBOT DASHBOARD'
                      : (isLoading ? 'LOADING AVAILABLE ROBOTS...' : 'AVAILABLE ROBOT REQUIRED TO CONNECT'),
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 8.5,
                    color: Color(0xFF94A3B8),
                    letterSpacing: 0.8,
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRobotCard(Robot robot, {required bool isAvailable}) {
    final isSelected = isAvailable && selectedRobotId == robot.robotId;

    return GestureDetector(
      onTap: () {
        if (!isAvailable) return;
        setState(() {
          selectedRobotId = robot.robotId;
        });
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? const Color(0xFF4F46E5) : const Color(0xFFE2E8F0),
            width: isSelected ? 2 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: isSelected ? const Color(0xFF4F46E5).withOpacity(0.08) : Colors.black.withOpacity(0.02),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            // Icon Container
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: isAvailable ? const Color(0xFFEEF2FF) : const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Center(
                child: Icon(
                  robot.name.contains("Alpha") ? Icons.smart_toy_rounded : Icons.directions_car_rounded,
                  color: isAvailable ? const Color(0xFF4F46E5) : const Color(0xFF94A3B8),
                  size: 24,
                ),
              ),
            ),
            const SizedBox(width: 14),
            // Information
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    robot.name,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: isAvailable ? const Color(0xFF0F172A) : const Color(0xFF64748B),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${robot.currentLocationName} · ${robot.hardware}',
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 9,
                      color: Color(0xFF94A3B8),
                    ),
                  ),
                  const SizedBox(height: 6),
                  // Status Badge
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                    decoration: BoxDecoration(
                      color: robot.status == 'AVAILABLE'
                          ? const Color(0xFFDCFCE7)
                          : (robot.status == 'BUSY' ? const Color(0xFFFEF3C7) : const Color(0xFFF1F5F9)),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      '● ${robot.status} · ${robot.batteryPct}%',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 8.5,
                        fontWeight: FontWeight.w600,
                        color: robot.status == 'AVAILABLE'
                            ? const Color(0xFF15803D)
                            : (robot.status == 'BUSY' ? const Color(0xFFB45309) : const Color(0xFF64748B)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // Trailing icon
            if (isAvailable)
              Icon(
                isSelected ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
                color: isSelected ? const Color(0xFF4F46E5) : const Color(0xFFCBD5E1),
                size: 22,
              )
            else if (robot.status == 'BUSY')
              TextButton(
                onPressed: isConnecting
                    ? null
                    : () async {
                        await ApiService.releaseRobot(robot.robotId);
                        _loadRobots();
                      },
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  backgroundColor: const Color(0xFFFEF3C7),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                child: const Text(
                  'Release',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFFB45309)),
                ),
              )
            else
              const Icon(
                Icons.lock_rounded,
                color: Color(0xFFCBD5E1),
                size: 18,
              ),
          ],
        ),
      ),
    );
  }
}
