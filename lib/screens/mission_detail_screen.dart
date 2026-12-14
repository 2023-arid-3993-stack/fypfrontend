import 'package:flutter/material.dart';
import '../services/api_service.dart';

class MissionDetailScreen extends StatefulWidget {
  final int missionId;
  final String pickup;
  final String drop;
  final String status;

  const MissionDetailScreen({
    super.key,
    required this.missionId,
    required this.pickup,
    required this.drop,
    required this.status,
  });

  @override
  State<MissionDetailScreen> createState() => _MissionDetailScreenState();
}

class _MissionDetailScreenState extends State<MissionDetailScreen> {
  Map<String, dynamic>? detailData;
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadDetails();
  }

  Future<void> _loadDetails() async {
    final data = await ApiService.fetchMissionDetails(widget.missionId);
    if (mounted) {
      setState(() {
        detailData = data;
        isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final mission = (detailData?['mission'] as Map<String, dynamic>?) ?? {};
    final sessions = (detailData?['control_sessions'] as List<dynamic>?) ?? [];
    final tracks = (detailData?['mission_tracks'] as List<dynamic>?) ?? [];
    final detections = (detailData?['detections'] as List<dynamic>?) ?? [];
    final counts = (detailData?['counts'] as Map<String, dynamic>?) ?? {};

    final String status = mission['status'] ?? widget.status;
    final bool isSuccess = status == 'SUCCESS';
    final String pickup = mission['pickup'] ?? widget.pickup;
    final String drop = mission['drop'] ?? widget.drop;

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
            Text(
              'Mission #${widget.missionId}',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Color(0xFF0F172A), letterSpacing: -0.4),
            ),
            Text(
              '$pickup → $drop',
              style: const TextStyle(fontSize: 10.5, color: Color(0xFF64748B), fontWeight: FontWeight.w500),
            ),
          ],
        ),
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFF4F46E5)))
          : detailData == null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.cloud_off_rounded, size: 42, color: Color(0xFF94A3B8)),
                      const SizedBox(height: 10),
                      const Text('Unable to load mission details.', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Color(0xFF0F172A))),
                      const SizedBox(height: 12),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF4F46E5), foregroundColor: Colors.white),
                        onPressed: () {
                          setState(() => isLoading = true);
                          _loadDetails();
                        },
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                )
              : RefreshIndicator(
                  color: const Color(0xFF4F46E5),
                  onRefresh: _loadDetails,
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.symmetric(horizontal: 18.0, vertical: 8.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Dark Summary Hero Card matching HistoryScreen theme
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color: const Color(0xFF1E293B),
                            borderRadius: BorderRadius.circular(20),
                            boxShadow: [
                              BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 16, offset: const Offset(0, 6)),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    '${mission['robot_name'] ?? 'Robot'} · ${mission['mode'] ?? 'AUTO'}',
                                    style: const TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF94A3B8),
                                      letterSpacing: 1.0,
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: isSuccess ? const Color(0xFF065F46) : const Color(0xFF7F1D1D),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      status,
                                      style: TextStyle(
                                        fontFamily: 'monospace',
                                        fontSize: 9,
                                        fontWeight: FontWeight.w800,
                                        color: isSuccess ? const Color(0xFF34D399) : const Color(0xFFFCA5A5),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Text(
                                '$pickup → $drop',
                                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: Colors.white),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${mission['distance_m'] ?? 0} m · ${mission['duration'] ?? '0m 0s'} · ${mission['started_at'] ?? ''}',
                                style: const TextStyle(fontFamily: 'monospace', fontSize: 10, color: Color(0xFFCBD5E1)),
                              ),
                              const SizedBox(height: 16),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  _heroStat('${counts['sessions'] ?? sessions.length}', 'Sessions'),
                                  _heroStat('${counts['tracks'] ?? tracks.length}', 'Tracks'),
                                  _heroStat('${counts['detections'] ?? detections.length}', 'Detections', highlight: true),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 22),

                        // 1. CONTROL SESSION TABLE DATA
                        _sectionHeader('CONTROL SESSION'),
                        if (sessions.isEmpty)
                          _emptySectionCard('No control session recorded for this mission.')
                        else
                          ...sessions.map((s) => _buildSessionCard(Map<String, dynamic>.from(s))),
                        const SizedBox(height: 18),

                        // 2. MISSION TRACK TABLE DATA
                        _sectionHeader('MISSION TRACK'),
                        if (tracks.isEmpty)
                          _emptySectionCard('No track checkpoints recorded.')
                        else
                          ...tracks.asMap().entries.map(
                                (e) => _buildTrackCard(
                                  Map<String, dynamic>.from(e.value),
                                  isLast: e.key == tracks.length - 1,
                                ),
                              ),
                        const SizedBox(height: 18),

                        // 3. DETECTION TABLE DATA
                        _sectionHeader('DETECTIONS & GUIDANCE'),
                        if (detections.isEmpty)
                          _emptySectionCard('No obstacle or OCR detections logged for this mission.')
                        else
                          ...detections.map((d) => _buildDetectionCard(Map<String, dynamic>.from(d))),
                        const SizedBox(height: 20),
                      ],
                    ),
                  ),
                ),
    );
  }

  Widget _heroStat(String value, String label, {bool highlight = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w900,
            color: highlight ? const Color(0xFF818CF8) : Colors.white,
          ),
        ),
        Text(
          label,
          style: const TextStyle(fontSize: 10.5, color: Color(0xFF94A3B8), fontWeight: FontWeight.w500),
        ),
      ],
    );
  }

  Widget _sectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10.0, left: 2.0),
      child: Text(
        title,
        style: const TextStyle(
          fontFamily: 'monospace',
          fontSize: 9.5,
          fontWeight: FontWeight.w700,
          color: Color(0xFF94A3B8),
          letterSpacing: 1.1,
        ),
      ),
    );
  }

  Widget _emptySectionCard(String msg) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Text(msg, style: const TextStyle(fontSize: 12, color: Color(0xFF64748B))),
    );
  }

  Widget _buildSessionCard(Map<String, dynamic> s) {
    final bool estop = s['emergency_stop'] == true;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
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
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEEF2FF),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.settings_input_antenna_rounded, color: Color(0xFF4F46E5), size: 16),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Session #${s['session_id']} · ${s['mode']}',
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: estop ? const Color(0xFFFEE2E2) : const Color(0xFFDCFCE7),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  estop ? 'STOPPED' : 'NORMAL',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 8.5,
                    fontWeight: FontWeight.w800,
                    color: estop ? const Color(0xFFB91C1C) : const Color(0xFF15803D),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _miniMetric('SPEED', '${s['speed_mps']} m/s'),
              _miniMetric('WIFI', '${s['wifi_signal_pct']}%'),
              _miniMetric('STARTED', '${s['started_at'] ?? '--'}'.split(' ').last),
              _miniMetric('ENDED', '${s['ended_at'] ?? '--'}'.split(' ').last),
            ],
          ),
        ],
      ),
    );
  }

  Widget _miniMetric(String label, String val) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontFamily: 'monospace', fontSize: 7.5, color: Color(0xFF94A3B8), fontWeight: FontWeight.w700)),
        const SizedBox(height: 2),
        Text(val, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFF0F172A))),
      ],
    );
  }

  Widget _buildTrackCard(Map<String, dynamic> t, {required bool isLast}) {
    final String note = (t['position_note'] ?? '').toString();
    final bool isArrived = note.toLowerCase().contains('completed') || note.toLowerCase().contains('arrived');

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 24,
            child: Column(
              children: [
                Container(
                  width: 11,
                  height: 11,
                  margin: const EdgeInsets.only(top: 14),
                  decoration: BoxDecoration(
                    color: isArrived ? const Color(0xFF16A34A) : const Color(0xFF4F46E5),
                    shape: BoxShape.circle,
                  ),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(width: 2, color: const Color(0xFFE2E8F0)),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          '${t['location_name']}',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        '${t['recorded_at']}',
                        style: const TextStyle(fontFamily: 'monospace', fontSize: 9, color: Color(0xFF94A3B8), fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    note,
                    style: const TextStyle(fontSize: 11.5, color: Color(0xFF475569), fontWeight: FontWeight.w500),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'DIST ${t['distance_so_far_m']}m · ${t['speed_mps']} m/s · ETA ${t['eta_seconds']}s',
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 8.5, color: Color(0xFF64748B), fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetectionCard(Map<String, dynamic> d) {
    final String cls = (d['object_class'] ?? 'object').toString();
    final bool isOcr = cls == 'ocr_location';
    final String cmd = (d['guidance_cmd'] ?? 'MOVE FORWARD').toString();
    final bool isStop = cmd.contains('STOP');
    final bool isTurn = cmd.contains('LEFT') || cmd.contains('RIGHT');

    final Color cmdBg = isStop
        ? const Color(0xFFFEE2E2)
        : (isTurn ? const Color(0xFFFEF3C7) : const Color(0xFFDCFCE7));
    final Color cmdFg = isStop
        ? const Color(0xFFB91C1C)
        : (isTurn ? const Color(0xFFB45309) : const Color(0xFF15803D));

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: isOcr ? const Color(0xFFEDE9FE) : const Color(0xFFEEF2FF),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              isOcr ? Icons.document_scanner_rounded : Icons.visibility_rounded,
              color: isOcr ? const Color(0xFF7C3AED) : const Color(0xFF4F46E5),
              size: 18,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      isOcr ? 'OCR SIGN' : cls.toUpperCase(),
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${d['confidence_pct']}%',
                      style: const TextStyle(fontFamily: 'monospace', fontSize: 9.5, fontWeight: FontWeight.w700, color: Color(0xFF15803D)),
                    ),
                    if (d['distance_m'] != null) ...[
                      const SizedBox(width: 6),
                      Text(
                        '· ${(d['distance_m'] as num).toStringAsFixed(2)}m',
                        style: const TextStyle(fontFamily: 'monospace', fontSize: 9.5, fontWeight: FontWeight.w700, color: Color(0xFF4F46E5)),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  '${d['label_text'] ?? ''} · Track #${d['track_id'] ?? '--'} · ${d['detected_at'] ?? ''}',
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 8.5, color: Color(0xFF64748B)),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: cmdBg,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              cmd,
              style: TextStyle(fontFamily: 'monospace', fontSize: 8, fontWeight: FontWeight.w800, color: cmdFg),
            ),
          ),
        ],
      ),
    );
  }
}
