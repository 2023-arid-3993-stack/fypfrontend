import 'package:flutter/material.dart';
import '../models/models.dart';
import '../services/api_service.dart';

class AddLocationScreen extends StatefulWidget {
  const AddLocationScreen({Key? key}) : super(key: key);

  @override
  State<AddLocationScreen> createState() => _AddLocationScreenState();
}

class _AddLocationScreenState extends State<AddLocationScreen> {
  final _nameController = TextEditingController();
  FloorItem? _selectedFloor;
  String? _selectedType;
  final Map<int, String> _selectedRooms = {}; // locationId -> 'LEFT' | 'RIGHT'
  final Map<int, String> _selectedLandmarks = {}; // locationId -> 'LEFT' | 'RIGHT'
  bool _isSaving = false;
  bool _isLoadingData = true;

  List<FloorItem> _floors = [];
  List<String> _types = [];
  List<LocationItem> _allLocations = [];

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _loadInitialData() async {
    final results = await Future.wait([
      ApiService.fetchFloors(),
      ApiService.fetchLocationTypes(),
      ApiService.fetchLocations(),
    ]);
    final floors = results[0] as List<FloorItem>;
    final types = results[1] as List<String>;
    final locations = results[2] as List<LocationItem>;

    if (mounted) {
      setState(() {
        _floors = floors;
        _selectedFloor = floors.isNotEmpty ? floors.first : null;
        _types = types;
        _selectedType = types.contains('LAB') ? 'LAB' : (types.isNotEmpty ? types.first : null);
        _allLocations = locations;
        _isLoadingData = false;
      });
    }
  }

  List<LocationItem> get _rooms => _allLocations
      .where((l) => ['LAB', 'ROOM', 'OFFICE'].contains(l.locationType.toUpperCase()))
      .toList();

  List<LocationItem> get _landmarks => _allLocations
      .where((l) => ['LT', 'PATH', 'GATE', 'STAIRS', 'OFFICE'].contains(l.locationType.toUpperCase()))
      .toList();

  Future<void> _saveLocation() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter location name')),
      );
      return;
    }
    if (_selectedFloor == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Floors not loaded. Please check backend connection.')),
      );
      return;
    }
    if (_selectedType == null || _selectedType!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a location type')),
      );
      return;
    }

    final List<Map<String, dynamic>> adjacencies = [
      ..._selectedRooms.entries.map((e) => {
            'adjacent_location_id': e.key,
            'adjacency_type': 'ROOM',
            'side': e.value,
          }),
      ..._selectedLandmarks.entries.map((e) => {
            'adjacent_location_id': e.key,
            'adjacency_type': 'LT',
            'side': e.value,
          }),
    ];

    setState(() => _isSaving = true);
    final success = await ApiService.addLocation(
      name: name,
      floorId: _selectedFloor!.floorId,
      type: _selectedType!,
      adjacencies: adjacencies,
      adjacentRooms: _selectedRooms.keys.toList(),
      adjacentLandmarks: _selectedLandmarks.keys.toList(),
    );

    if (!mounted) return;
    setState(() => _isSaving = false);
    if (success) {
      Navigator.pop(context, true);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to save location')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final subtitleFloor = _selectedFloor?.name ?? (_isLoadingData ? 'Loading floors...' : 'Select floor');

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
              'Add Location',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w900,
                color: Color(0xFF0F172A),
                letterSpacing: -0.4,
              ),
            ),
            Text(
              'New indoor destination · $subtitleFloor',
              style: const TextStyle(
                fontSize: 10.5,
                color: Color(0xFF64748B),
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 18.0, vertical: 8.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // LOCATION NAME
            _sectionLabel('LOCATION NAME'),
            TextField(
              controller: _nameController,
              decoration: InputDecoration(
                hintText: 'Enter destination name',
                hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFFDBE3EE)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFFDBE3EE)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFF4F46E5), width: 1.5),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // FLOOR DROPDOWN (Dynamic from MySQL `floor` table)
            _sectionLabel('FLOOR'),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFDBE3EE)),
              ),
              child: _isLoadingData
                  ? const Padding(
                      padding: EdgeInsets.symmetric(vertical: 14),
                      child: Row(
                        children: [
                          SizedBox(
                            height: 16,
                            width: 16,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF4F46E5)),
                          ),
                          SizedBox(width: 10),
                          Text('Loading floors from database...', style: TextStyle(fontSize: 12.5, color: Color(0xFF64748B))),
                        ],
                      ),
                    )
                  : _floors.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.symmetric(vertical: 14),
                          child: Text('No floors found in database', style: TextStyle(fontSize: 12.5, color: Color(0xFFEF4444))),
                        )
                      : DropdownButtonHideUnderline(
                          child: DropdownButton<int>(
                            value: _selectedFloor?.floorId,
                            isExpanded: true,
                            icon: const Icon(Icons.arrow_drop_down_rounded, color: Color(0xFF64748B)),
                            items: _floors
                                .map((flr) => DropdownMenuItem<int>(
                                      value: flr.floorId,
                                      child: Text(
                                        flr.buildingName != null && flr.buildingName!.isNotEmpty
                                            ? '${flr.name} · ${flr.buildingName}'
                                            : flr.name,
                                        style: const TextStyle(fontSize: 13),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ))
                                .toList(),
                            onChanged: (val) {
                              if (val != null) {
                                final matched = _floors.firstWhere((f) => f.floorId == val);
                                setState(() => _selectedFloor = matched);
                              }
                            },
                          ),
                        ),
            ),
            const SizedBox(height: 16),

            // LOCATION TYPE CHIPS (Dynamic from backend `/api/locations/types`)
            _sectionLabel('LOCATION TYPE'),
            _isLoadingData
                ? const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8.0),
                    child: SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF4F46E5))),
                  )
                : Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _types.map((type) {
                      final isSel = _selectedType == type;
                      return ChoiceChip(
                        label: Text(type),
                        selected: isSel,
                        selectedColor: const Color(0xFF4F46E5),
                        backgroundColor: Colors.white,
                        labelStyle: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: isSel ? Colors.white : const Color(0xFF475569),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(99),
                          side: BorderSide(color: isSel ? const Color(0xFF4F46E5) : const Color(0xFFDBE3EE)),
                        ),
                        onSelected: (_) => setState(() => _selectedType = type),
                      );
                    }).toList(),
                  ),
            const SizedBox(height: 16),

            // ADJACENT ROOM CHIPS
            _sectionLabel('ADJACENT ROOM'),
            _isLoadingData
                ? const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8.0),
                    child: SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF4F46E5))),
                  )
                : Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _rooms.map((room) {
                      final id = room.locationId;
                      final isSel = _selectedRooms.containsKey(id);
                      return FilterChip(
                        label: Text(isSel ? '${room.name} (${_selectedRooms[id]})' : room.name),
                        selected: isSel,
                        selectedColor: const Color(0xFF4F46E5),
                        backgroundColor: Colors.white,
                        labelStyle: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: isSel ? Colors.white : const Color(0xFF475569),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(99),
                          side: BorderSide(color: isSel ? const Color(0xFF4F46E5) : const Color(0xFFDBE3EE)),
                        ),
                        onSelected: (selected) {
                          setState(() {
                            if (selected) {
                              _selectedRooms[id] = 'RIGHT';
                            } else {
                              _selectedRooms.remove(id);
                            }
                          });
                        },
                      );
                    }).toList(),
                  ),
            const SizedBox(height: 16),

            // ADJACENT LANDMARK CHIPS
            _sectionLabel('ADJACENT LT / LANDMARK'),
            _isLoadingData
                ? const SizedBox.shrink()
                : Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _landmarks.map((lmk) {
                      final id = lmk.locationId;
                      final isSel = _selectedLandmarks.containsKey(id);
                      return FilterChip(
                        label: Text(isSel ? '${lmk.name} (${_selectedLandmarks[id]})' : lmk.name),
                        selected: isSel,
                        selectedColor: const Color(0xFF4F46E5),
                        backgroundColor: Colors.white,
                        labelStyle: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: isSel ? Colors.white : const Color(0xFF475569),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(99),
                          side: BorderSide(color: isSel ? const Color(0xFF4F46E5) : const Color(0xFFDBE3EE)),
                        ),
                        onSelected: (selected) {
                          setState(() {
                            if (selected) {
                              _selectedLandmarks[id] = 'RIGHT';
                            } else {
                              _selectedLandmarks.remove(id);
                            }
                          });
                        },
                      );
                    }).toList(),
                  ),

            if (_selectedRooms.isNotEmpty || _selectedLandmarks.isNotEmpty) ...[
              const SizedBox(height: 16),
              _sectionLabel('SIDE (LEFT / RIGHT)'),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFDBE3EE)),
                ),
                child: Column(
                  children: [
                    ..._selectedRooms.entries.map((entry) {
                      final locName = _allLocations
                          .firstWhere(
                            (l) => l.locationId == entry.key,
                            orElse: () => LocationItem(
                              locationId: entry.key,
                              floorId: _selectedFloor?.floorId ?? 0,
                              floorName: _selectedFloor?.name ?? 'Unknown',
                              name: 'Room ${entry.key}',
                              locationType: 'ROOM',
                              adjacentRooms: '',
                              adjacentPaths: '',
                            ),
                          )
                          .name;
                      return _sideSelectorRow(
                        label: '$locName (ROOM)',
                        side: entry.value,
                        onSideChanged: (s) => setState(() => _selectedRooms[entry.key] = s),
                      );
                    }),
                    ..._selectedLandmarks.entries.map((entry) {
                      final locName = _allLocations
                          .firstWhere(
                            (l) => l.locationId == entry.key,
                            orElse: () => LocationItem(
                              locationId: entry.key,
                              floorId: _selectedFloor?.floorId ?? 0,
                              floorName: _selectedFloor?.name ?? 'Unknown',
                              name: 'LT ${entry.key}',
                              locationType: 'LT',
                              adjacentRooms: '',
                              adjacentPaths: '',
                            ),
                          )
                          .name;
                      return _sideSelectorRow(
                        label: '$locName (LT)',
                        side: entry.value,
                        onSideChanged: (s) => setState(() => _selectedLandmarks[entry.key] = s),
                      );
                    }),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 28),

            // Save Button
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF4F46E5),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  elevation: 0,
                ),
                onPressed: _isSaving ? null : _saveLocation,
                child: _isSaving
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    : const Text(
                        'Save Location',
                        style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: Colors.white),
                      ),
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Widget _sideSelectorRow({
    required String label,
    required String side,
    required Function(String) onSideChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          for (final opt in const ['LEFT', 'RIGHT'])
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: ChoiceChip(
                label: Text(opt),
                selected: side == opt,
                selectedColor: const Color(0xFF4F46E5),
                backgroundColor: const Color(0xFFF8FAFC),
                visualDensity: VisualDensity.compact,
                labelStyle: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: side == opt ? Colors.white : const Color(0xFF475569),
                ),
                onSelected: (_) => onSideChanged(opt),
              ),
            ),
        ],
      ),
    );
  }

  Widget _sectionLabel(String label) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7.0),
      child: Text(
        label,
        style: const TextStyle(
          fontFamily: 'monospace',
          fontSize: 8.5,
          fontWeight: FontWeight.w700,
          color: Color(0xFF94A3B8),
          letterSpacing: 1.1,
        ),
      ),
    );
  }
}
