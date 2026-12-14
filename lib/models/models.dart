class Robot {
  final int robotId;
  final String name;
  final String? deviceAddress;
  final String hardware;
  final String firmwareVersion;
  final String status; // AVAILABLE, BUSY, OFFLINE
  final int batteryPct;
  final int? currentLocationId;
  final String currentLocationName;
  final String currentFloorName;

  Robot({
    required this.robotId,
    required this.name,
    this.deviceAddress,
    required this.hardware,
    required this.firmwareVersion,
    required this.status,
    required this.batteryPct,
    this.currentLocationId,
    required this.currentLocationName,
    this.currentFloorName = 'Unknown',
  });

  factory Robot.fromJson(Map<String, dynamic> json) {
    return Robot(
      robotId: json['robot_id'] ?? 0,
      name: json['name'] ?? 'Robot',
      deviceAddress: json['device_address'],
      hardware: json['hardware'] ?? 'Unknown',
      firmwareVersion: json['firmware_version'] ?? '',
      status: json['status'] ?? 'OFFLINE',
      batteryPct: json['battery_pct'] ?? 0,
      currentLocationId: json['current_location_id'],
      currentLocationName: json['current_location_name'] ?? 'Unknown',
      currentFloorName: json['current_floor_name'] ?? 'Unknown',
    );
  }
}

class FloorItem {
  final int floorId;
  final int buildingId;
  final String? buildingName;
  final int floorNumber;
  final String name;

  FloorItem({
    required this.floorId,
    required this.buildingId,
    this.buildingName,
    required this.floorNumber,
    required this.name,
  });

  factory FloorItem.fromJson(Map<String, dynamic> json) {
    return FloorItem(
      floorId: json['floor_id'] ?? 0,
      buildingId: json['building_id'] ?? 0,
      buildingName: json['building_name'],
      floorNumber: json['floor_number'] ?? 0,
      name: json['name'] ?? 'Unknown',
    );
  }
}

class LocationAdjacencyItem {
  final int adjacentLocationId;
  final String name;
  final String locationType;
  final String adjacencyType; // 'LT' or 'ROOM'
  final String side; // 'LEFT' or 'RIGHT'

  LocationAdjacencyItem({
    required this.adjacentLocationId,
    required this.name,
    required this.locationType,
    required this.adjacencyType,
    required this.side,
  });

  factory LocationAdjacencyItem.fromJson(Map<String, dynamic> json) {
    return LocationAdjacencyItem(
      adjacentLocationId: json['adjacent_location_id'] ?? 0,
      name: json['name'] ?? '',
      locationType: json['location_type'] ?? 'ROOM',
      adjacencyType: json['adjacency_type'] ?? 'ROOM',
      side: json['side'] ?? 'RIGHT',
    );
  }
}

class LocationItem {
  final int locationId;
  final int floorId;
  final String floorName;
  final String name;
  final String locationType;
  final String adjacentRooms;
  final String adjacentPaths;
  final List<LocationAdjacencyItem> adjacencies;

  LocationItem({
    required this.locationId,
    required this.floorId,
    required this.floorName,
    required this.name,
    required this.locationType,
    required this.adjacentRooms,
    required this.adjacentPaths,
    this.adjacencies = const [],
  });

  factory LocationItem.fromJson(Map<String, dynamic> json) {
    final adjList = (json['adjacencies'] as List<dynamic>?)
            ?.map((e) => LocationAdjacencyItem.fromJson(e as Map<String, dynamic>))
            .toList() ??
        const [];
    return LocationItem(
      locationId: json['location_id'] ?? 0,
      floorId: json['floor_id'] ?? 0,
      floorName: json['floor_name'] ?? 'Unknown',
      name: json['name'] ?? '',
      locationType: json['location_type'] ?? 'ROOM',
      adjacentRooms: json['adjacent_rooms'] ?? 'None',
      adjacentPaths: json['adjacent_paths'] ?? 'None',
      adjacencies: adjList,
    );
  }
}

class MissionItem {
  final int missionId;
  final String pickup;
  final String drop;
  final String status;
  final int distanceM;
  final String duration;
  final String timeAgo;
  final String note;

  MissionItem({
    required this.missionId,
    required this.pickup,
    required this.drop,
    required this.status,
    required this.distanceM,
    required this.duration,
    required this.timeAgo,
    required this.note,
  });

  factory MissionItem.fromJson(Map<String, dynamic> json) {
    return MissionItem(
      missionId: json['mission_id'] ?? 0,
      pickup: json['pickup'] ?? 'Unknown',
      drop: json['drop'] ?? 'Unknown',
      status: json['status'] ?? 'SUCCESS',
      distanceM: json['distance_m'] ?? 0,
      duration: json['duration'] ?? '0m 0s',
      timeAgo: json['time_ago'] ?? '',
      note: json['note'] ?? '',
    );
  }
}

class LiveMissionTelemetry {
  final int missionId;
  final int robotId;
  final String status;
  final String pickup;
  final String drop;
  final int totalDistanceM;
  final int distanceSoFarM;
  final double speedMps;
  final int etaSeconds;
  final String positionNote;
  final String safetyStatus;
  final double? closestDistanceM;
  final String? primaryObstacleClass;
  final int? primaryConfidence;
  final String recommendedAction;
  final String instruction;

  LiveMissionTelemetry({
    required this.missionId,
    required this.robotId,
    required this.status,
    required this.pickup,
    required this.drop,
    required this.totalDistanceM,
    required this.distanceSoFarM,
    required this.speedMps,
    required this.etaSeconds,
    required this.positionNote,
    required this.safetyStatus,
    this.closestDistanceM,
    this.primaryObstacleClass,
    this.primaryConfidence,
    this.recommendedAction = "MOVE FORWARD",
    this.instruction = "Path is clear. Move Forward.",
  });

  factory LiveMissionTelemetry.fromJson(Map<String, dynamic> json) {
    final det = json['latest_detection'] ?? {};
    final primary = det['primary'];

    return LiveMissionTelemetry(
      missionId: json['mission_id'] ?? 0,
      robotId: json['robot_id'] ?? 0,
      status: json['status'] ?? 'IN_PROGRESS',
      pickup: json['pickup'] ?? 'Unknown',
      drop: json['drop'] ?? 'Unknown',
      totalDistanceM: json['total_distance_m'] ?? 0,
      distanceSoFarM: json['distance_so_far_m'] ?? 0,
      speedMps: (json['speed_mps'] ?? 0.0).toDouble(),
      etaSeconds: json['eta_seconds'] ?? 0,
      positionNote: json['position_note'] ?? 'Waiting for Start OCR',
      safetyStatus: det['safety_status'] ?? 'CLEAR',
      closestDistanceM: det['closest_distance_m'] != null ? (det['closest_distance_m']).toDouble() : null,
      primaryObstacleClass: primary != null ? primary['class'] : null,
      primaryConfidence: primary != null ? primary['confidence_pct'] : null,
      recommendedAction: det['recommended_action'] ?? "MOVE FORWARD",
      instruction: det['instruction'] ?? "Path is clear. Move Forward.",
    );
  }
}

class NavigationGuidance {
  final int totalObstacles;
  final String? objectClass;
  final int? confidencePct;
  final double? distanceM;
  final String safetyStatus;
  final String recommendedAction; // MOVE FORWARD, MOVE LEFT, MOVE RIGHT, MOVE BACKWARD
  final String instruction;
  final String arrow;

  NavigationGuidance({
    required this.totalObstacles,
    this.objectClass,
    this.confidencePct,
    this.distanceM,
    required this.safetyStatus,
    required this.recommendedAction,
    required this.instruction,
    required this.arrow,
  });

  factory NavigationGuidance.fromJson(Map<String, dynamic> json) {
    final primary = json['primary'];
    return NavigationGuidance(
      totalObstacles: json['total_obstacles'] ?? 0,
      objectClass: primary != null ? primary['class'] : null,
      confidencePct: primary != null ? primary['confidence_pct'] : null,
      distanceM: primary != null && primary['distance_m'] != null
          ? (primary['distance_m']).toDouble()
          : null,
      safetyStatus: json['safety_status'] ?? 'CLEAR',
      recommendedAction: json['recommended_action'] ?? 'MOVE FORWARD',
      instruction: json['instruction'] ?? 'Path is clear. Move Forward.',
      arrow: json['arrow'] ?? '^ MOVE FORWARD ^',
    );
  }
}

class LocationUpdate {
  final int robotId;
  final int? locationId;
  final String locationName;
  final double x;
  final double y;
  final int headingDeg;
  final double distanceTraveledM;
  final String lastAction;
  final String positionNote;
  final bool ocrMatched;
  final String? ocrDetectedText;
  final String? missionStatus;
  final bool missionPickupStarted;
  final bool missionCompleted;
  final String? ocrMissionEvent;

  LocationUpdate({
    required this.robotId,
    this.locationId,
    required this.locationName,
    required this.x,
    required this.y,
    required this.headingDeg,
    required this.distanceTraveledM,
    required this.lastAction,
    required this.positionNote,
    this.ocrMatched = false,
    this.ocrDetectedText,
    this.missionStatus,
    this.missionPickupStarted = false,
    this.missionCompleted = false,
    this.ocrMissionEvent,
  });

  factory LocationUpdate.fromJson(Map<String, dynamic> json) {
    return LocationUpdate(
      robotId: json['robot_id'] ?? 0,
      locationId: json['location_id'],
      locationName: json['location_name'] ?? 'Unknown',
      x: (json['x'] as num?)?.toDouble() ?? 0.0,
      y: (json['y'] as num?)?.toDouble() ?? 0.0,
      headingDeg: (json['heading_deg'] as num?)?.toInt() ?? 0,
      distanceTraveledM: (json['distance_traveled_m'] as num?)?.toDouble() ?? 0.0,
      lastAction: json['last_action'] ?? 'MOVE FORWARD',
      positionNote: json['position_note'] ?? 'Ready',
      ocrMatched: json['ocr_matched'] ?? false,
      ocrDetectedText: json['ocr_detected_text'],
      missionStatus: json['mission_status'],
      missionPickupStarted: json['mission_pickup_started'] ?? false,
      missionCompleted: json['mission_completed'] ?? false,
      ocrMissionEvent: json['ocr_mission_event'],
    );
  }
}
