import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/category_theme_repository.dart';
import '../../../core/theme/category_theme_tokens.dart';
import '../../../design_system/colors.dart';
import '../models/trip_item.dart';
import '../providers/travel_provider.dart';
import '../../../shared/widgets/app_modal_bottom_sheet.dart';

CategoryThemeTokens get _travelTokens =>
    CategoryThemeRegistry.instance.activeTokensForKey('travel');
Color get _kSkyBg => _travelTokens.borderAndBadgeColor;
Color get _kSkySoftBg => _travelTokens.cardTintColor;
Color get _kSkyText => _travelTokens.accentTextColor;
Color get _kSkyBorder => _travelTokens.borderColor;

/// Day별 세부 일정 추가 / 수정 모달 (교통/티켓 스마트 자동완성 지원)
class AddDayScheduleModal extends ConsumerStatefulWidget {
  const AddDayScheduleModal({
    super.key,
    required this.trip,
    required this.dayNumber,
    this.insertAtDayIndex,
    this.initialItem,
  });

  final TripItem trip;
  final int dayNumber;
  final int? insertAtDayIndex;
  final DayScheduleItem? initialItem;

  static Future<void> show(
    BuildContext context, {
    required TripItem trip,
    required int dayNumber,
    int? insertAtDayIndex,
    DayScheduleItem? initialItem,
  }) {
    return showAppModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AddDayScheduleModal(
        trip: trip,
        dayNumber: dayNumber,
        insertAtDayIndex: insertAtDayIndex,
        initialItem: initialItem,
      ),
    );
  }

  @override
  ConsumerState<AddDayScheduleModal> createState() =>
      _AddDayScheduleModalState();
}

class _AddDayScheduleModalState extends ConsumerState<AddDayScheduleModal> {
  late final TextEditingController _titleController;
  late final TextEditingController _timeController;
  late final TextEditingController _locationController;
  late final TextEditingController _flightOrTrainNoController;
  late final TextEditingController _seatNumberController;

  late ScheduleTransportType _transportType;
  late bool _applySameTransportToAll;

  /// 동행 인원별 개별 좌석 입력 컨트롤러
  final Map<String, TextEditingController> _perPersonSeatControllers = {};

  List<String> get _participants => widget.trip.allParticipantNames;

  @override
  void initState() {
    super.initState();
    final existing = widget.initialItem;
    _titleController = TextEditingController(text: existing?.title ?? '');
    _timeController = TextEditingController(text: existing?.time ?? '');
    _locationController = TextEditingController(text: existing?.location ?? '');
    _flightOrTrainNoController =
        TextEditingController(text: existing?.flightOrTrainNo ?? '');
    _seatNumberController =
        TextEditingController(text: existing?.seatNumber ?? '');

    _transportType = existing?.transportType ?? ScheduleTransportType.none;
    _applySameTransportToAll = existing?.applySameTransportToAll ?? true;

    for (final name in _participants) {
      final matched = existing?.passengerTickets
          .where((t) => t.travelerName == name)
          .toList();
      _perPersonSeatControllers[name] = TextEditingController(
        text: matched != null && matched.isNotEmpty
            ? matched.first.seatNumber
            : '',
      );
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _timeController.dispose();
    _locationController.dispose();
    _flightOrTrainNoController.dispose();
    _seatNumberController.dispose();
    for (final c in _perPersonSeatControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  /// 기준 좌석번호(예: 12A)로부터 옆 좌석(12B, 12C...) 자동 생성
  String _deriveAdjacentSeat(String baseSeat, int offset) {
    final trimmed = baseSeat.trim();
    if (trimmed.isEmpty || offset == 0) return trimmed;
    final lastCharCode = trimmed.codeUnitAt(trimmed.length - 1);
    final isUpperLetter = lastCharCode >= 65 && lastCharCode <= 90;
    final isLowerLetter = lastCharCode >= 97 && lastCharCode <= 122;
    if (isUpperLetter || isLowerLetter) {
      final prefix = trimmed.substring(0, trimmed.length - 1);
      final nextCode = lastCharCode + offset;
      return '$prefix${String.fromCharCode(nextCode)}';
    }
    final digitMatch = RegExp(r'^(.*?)(\d+)$').firstMatch(trimmed);
    if (digitMatch != null) {
      final prefix = digitMatch.group(1) ?? '';
      final numVal = int.tryParse(digitMatch.group(2) ?? '');
      if (numVal != null) {
        return '$prefix${numVal + offset}';
      }
    }
    return trimmed;
  }

  void _syncAutoFillSeats() {
    if (!_applySameTransportToAll) return;
    final baseSeat = _seatNumberController.text.trim();
    for (int i = 0; i < _participants.length; i++) {
      final name = _participants[i];
      _perPersonSeatControllers[name]?.text = _deriveAdjacentSeat(baseSeat, i);
    }
  }

  void _save() {
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('일정 또는 장소명을 입력해 주세요.')),
      );
      return;
    }

    final targetDate = widget.trip.startDate.add(
      Duration(days: (widget.dayNumber - 1).clamp(0, 365)),
    );
    final carrierNo = _flightOrTrainNoController.text.trim();
    final baseSeat = _seatNumberController.text.trim();

    final passengerTickets = <TransportSeatEntry>[];
    if (_transportType != ScheduleTransportType.none) {
      for (int i = 0; i < _participants.length; i++) {
        final name = _participants[i];
        final seat = _applySameTransportToAll
            ? _deriveAdjacentSeat(baseSeat, i)
            : (_perPersonSeatControllers[name]?.text.trim() ?? '');
        passengerTickets.add(
          TransportSeatEntry(
            travelerName: name,
            carrierOrFlightNo: carrierNo,
            seatNumber: seat,
          ),
        );
      }
    }

    final item = DayScheduleItem(
      id: widget.initialItem?.id ??
          'ds-${DateTime.now().microsecondsSinceEpoch}',
      dayNumber: widget.dayNumber,
      date: targetDate,
      time: _timeController.text.trim().isEmpty
          ? null
          : _timeController.text.trim(),
      title: title,
      location: _locationController.text.trim().isEmpty
          ? null
          : _locationController.text.trim(),
      transportType: _transportType,
      flightOrTrainNo:
          _transportType == ScheduleTransportType.none || carrierNo.isEmpty
              ? null
              : carrierNo,
      seatNumber:
          _transportType == ScheduleTransportType.none || baseSeat.isEmpty
              ? null
              : baseSeat,
      applySameTransportToAll: _applySameTransportToAll,
      passengerTickets: passengerTickets,
    );

    if (widget.initialItem != null) {
      ref
          .read(travelTripListProvider.notifier)
          .updateDaySchedule(widget.trip.id, item);
    } else {
      ref.read(travelTripListProvider.notifier).addDaySchedule(
            widget.trip.id,
            item,
            insertAtDayIndex: widget.insertAtDayIndex,
          );
    }

    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isTransport = _transportType != ScheduleTransportType.none;
    final carrierLabel =
        _transportType == ScheduleTransportType.flight ? '편명 (예: 7C113)' : '열차번호 (예: KTX 012)';

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      padding: EdgeInsets.fromLTRB(
        14,
        14,
        14,
        MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFFE5E7EB),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  widget.initialItem != null
                      ? 'Day ${widget.dayNumber} 일정 수정'
                      : 'Day ${widget.dayNumber} 일정 추가',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: AppColors.protoHeading,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 20),
                  onPressed: () => dismissBottomSheetSafely(context),
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 32, minHeight: 32),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // 일정 유형 선택 (일반 일정 / 비행기 / 기차)
            Row(
              children: [
                for (final type in ScheduleTransportType.values)
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(
                        right: type == ScheduleTransportType.train ? 0 : 6,
                      ),
                      child: InkWell(
                        key: Key('schedule_type_${type.name}'),
                        onTap: () => setState(() => _transportType = type),
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: _transportType == type
                                ? _kSkyBg
                                : AppColors.protoBackground,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: _transportType == type
                                  ? _kSkyText
                                  : const Color(0xFFE5E7EB),
                            ),
                          ),
                          child: Text(
                            type.label,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: _transportType == type
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: _transportType == type
                                  ? _kSkyText
                                  : const Color(0xFF4B5563),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),

            // 일정/장소명
            _buildInputField(
              key: const Key('day_schedule_title_input'),
              controller: _titleController,
              label: isTransport ? '구간 / 일정명' : '장소 / 일정명',
              hint: isTransport ? '예: 김포공항 출발, 서울역 KTX 탑승' : '예: 황리단길, 포석정지',
            ),
            const SizedBox(height: 10),

            // 시간 & 위치
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: _buildInputField(
                    key: const Key('day_schedule_time_input'),
                    controller: _timeController,
                    label: isTransport ? '출발 시간' : '시간 (선택)',
                    hint: '09:30',
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 3,
                  child: _buildInputField(
                    key: const Key('day_schedule_location_input'),
                    controller: _locationController,
                    label: '위치 (선택)',
                    hint: isTransport ? '터미널 / 탑승구' : '경주 시내',
                  ),
                ),
              ],
            ),

            // 교통/티켓 스마트 입력 영역
            if (isTransport) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: _kSkySoftBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _kSkyBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _buildInputField(
                            key: const Key('day_schedule_carrier_input'),
                            controller: _flightOrTrainNoController,
                            label: carrierLabel,
                            hint: _transportType == ScheduleTransportType.flight
                                ? '7C113'
                                : 'KTX 012',
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _buildInputField(
                            key: const Key('day_schedule_seat_input'),
                            controller: _seatNumberController,
                            label: '좌석번호',
                            hint: '12A',
                            onChanged: (_) => setState(_syncAutoFillSeats),
                          ),
                        ),
                      ],
                    ),
                    if (_participants.length > 1) ...[
                      const SizedBox(height: 8),
                      InkWell(
                        key: const Key('apply_same_transport_checkbox'),
                        onTap: () {
                          setState(() {
                            _applySameTransportToAll =
                                !_applySameTransportToAll;
                            if (_applySameTransportToAll) {
                              _syncAutoFillSeats();
                            }
                          });
                        },
                        borderRadius: BorderRadius.circular(8),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 22,
                              height: 22,
                              child: Checkbox(
                                value: _applySameTransportToAll,
                                activeColor: _kSkyText,
                                materialTapTargetSize:
                                    MaterialTapTargetSize.shrinkWrap,
                                onChanged: (val) {
                                  setState(() {
                                    _applySameTransportToAll = val ?? true;
                                    if (_applySameTransportToAll) {
                                      _syncAutoFillSeats();
                                    }
                                  });
                                },
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                '인원 전체 동일 항공편/열차 적용',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: _kSkyText,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      if (_applySameTransportToAll)
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (int i = 0; i < _participants.length; i++)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: _kSkyBorder),
                                ),
                                child: Text(
                                  '${_participants[i]}: ${_deriveAdjacentSeat(_seatNumberController.text, i).isEmpty ? '좌석 미정' : _deriveAdjacentSeat(_seatNumberController.text, i)}',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.protoHeading,
                                  ),
                                ),
                              ),
                          ],
                        )
                      else
                        Column(
                          children: [
                            for (final name in _participants)
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Row(
                                  children: [
                                    SizedBox(
                                      width: 56,
                                      child: Text(
                                        name,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.protoHeading,
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      child: TextField(
                                        controller:
                                            _perPersonSeatControllers[name],
                                        style: const TextStyle(fontSize: 12),
                                        decoration: InputDecoration(
                                          hintText: '$name 좌석번호',
                                          isDense: true,
                                          filled: true,
                                          fillColor: Colors.white,
                                          contentPadding:
                                              const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 8,
                                          ),
                                          border: OutlineInputBorder(
                                            borderRadius:
                                                BorderRadius.circular(8),
                                            borderSide: BorderSide(
                                              color: _kSkyBorder,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                    ],
                  ],
                ),
              ),
            ],

            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                key: const Key('day_schedule_submit_button'),
                onPressed: _save,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _kSkyBg,
                  foregroundColor: _kSkyText,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: _kSkyBorder),
                  ),
                ),
                child: Text(
                  widget.initialItem != null ? '일정 수정' : '일정 추가',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInputField({
    Key? key,
    required TextEditingController controller,
    required String label,
    required String hint,
    ValueChanged<String>? onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: Color(0xFF4B5563),
          ),
        ),
        const SizedBox(height: 4),
        TextField(
          key: key,
          controller: controller,
          onChanged: onChanged,
          style: const TextStyle(fontSize: 13),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: const TextStyle(fontSize: 12, color: Color(0xFF9CA3AF)),
            isDense: true,
            filled: true,
            fillColor: Colors.white,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: _kSkyText, width: 1.3),
            ),
          ),
        ),
      ],
    );
  }
}
