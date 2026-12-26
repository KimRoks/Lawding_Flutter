import 'package:flutter/material.dart';

import '../../../../domain/entities/leave_usage_type.dart';
import '../../../core/design_system.dart';
import '../../../widgets/common/toast_message.dart';

class Step4LeaveUsageType extends StatefulWidget {
  final void Function(bool) onValidChanged;

  /// 선택이 바뀔 때. 고른 항목을 더 쓸 수 없게 되면 null
  final void Function(LeaveUsageType?)? onDataChanged;

  /// 이미 저장된 값이 있으면 선택된 상태로 시작 (설정에서 변경할 때)
  final LeaveUsageType? initialValue;

  /// 근무 요일마다 순 근무시간(휴게 제외)이 같을 때만 반차·반반차를 고를 수 있다.
  /// false면 두 항목은 회색으로 보이고, 누르면 안내 토스트를 띄운다.
  final bool halfDayUnitsAvailable;

  /// 반차·반반차를 쓸 수 없을 때 안내 (일정 등록 화면과 같은 문구)
  static const unavailableMessage = '근무 요일마다 근무시간이 달라 반차·반반차를 사용할 수 없어요';

  const Step4LeaveUsageType({
    super.key,
    required this.onValidChanged,
    this.onDataChanged,
    this.initialValue,
    this.halfDayUnitsAvailable = true,
  });

  @override
  State<Step4LeaveUsageType> createState() => _Step4LeaveUsageTypeState();
}

class _Step4LeaveUsageTypeState extends State<Step4LeaveUsageType>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  // 카드 제목 · 설명 (설명은 의미 단위로 줄바꿈)
  static const _labels = {
    LeaveUsageType.fullDay: ('1일단위', '하루종일로만\n사용 가능합니다'),
    LeaveUsageType.halfDay: ('반차', '4시간(0.5일)씩\n사용 가능합니다'),
    LeaveUsageType.quarterDay: ('반반차', '2시간(0.25일)씩\n사용 가능합니다'),
    LeaveUsageType.hourly: ('시간단위', '시간단위로 자유롭게\n사용 가능합니다'),
  };

  static const _halfDayUnits = {
    LeaveUsageType.halfDay,
    LeaveUsageType.quarterDay,
  };

  late LeaveUsageType? _selected = _isBlocked(widget.initialValue)
      ? null
      : widget.initialValue;

  bool _isBlocked(LeaveUsageType? type) =>
      !widget.halfDayUnitsAvailable && _halfDayUnits.contains(type);

  @override
  void didUpdateWidget(covariant Step4LeaveUsageType oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 근무시간을 다시 정해 반차·반반차를 못 쓰게 됐으면 고른 것을 풀어 준다
    if (_isBlocked(_selected)) {
      _selected = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        widget.onValidChanged(false);
        widget.onDataChanged?.call(null);
      });
    }
  }

  void _select(LeaveUsageType type) {
    if (_isBlocked(type)) {
      ToastManager().show(context, Step4LeaveUsageType.unavailableMessage);
      return;
    }
    setState(() => _selected = type);
    widget.onValidChanged(true);
    widget.onDataChanged?.call(type);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 45),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Text(
              '최소연차 사용 단위를 선택해주세요',
              textAlign: TextAlign.center,
              style: pretendard(
                weight: 600,
                size: 23,
                color: AppColors.brandColor,
              ),
            ),
          ),
          const SizedBox(height: 44),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              children: [
                _buildRow(LeaveUsageType.fullDay, LeaveUsageType.halfDay),
                const SizedBox(height: 19),
                _buildRow(LeaveUsageType.quarterDay, LeaveUsageType.hourly),
              ],
            ),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _buildRow(LeaveUsageType left, LeaveUsageType right) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: _buildCard(left)),
          const SizedBox(width: 18),
          Expanded(child: _buildCard(right)),
        ],
      ),
    );
  }

  Widget _buildCard(LeaveUsageType type) {
    final (title, description) = _labels[type]!;
    return _UsageTypeCard(
      title: title,
      description: description,
      isSelected: _selected == type,
      isDisabled: _isBlocked(type),
      onTap: () => _select(type),
    );
  }
}

// ============================================================================
// Sub-widgets
// ============================================================================

class _UsageTypeCard extends StatelessWidget {
  final String title;
  final String description;
  final bool isSelected;
  final bool isDisabled; // 고를 수 없는 항목: 글자를 옅은 회색으로
  final VoidCallback onTap;

  const _UsageTypeCard({
    required this.title,
    required this.description,
    required this.isSelected,
    required this.isDisabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeInOut,
        constraints: const BoxConstraints(minHeight: 113),
        // 테두리 1px이 안쪽 여백에 더해져 위 20 · 아래 14가 된다
        padding: const EdgeInsets.fromLTRB(9, 19, 9, 13),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFFF3FBFF) : Colors.white,
          border: Border.all(
            color: isSelected ? AppColors.brandColor : Colors.transparent,
          ),
          borderRadius: BorderRadius.circular(10),
          boxShadow: const [
            BoxShadow(color: AppColors.shadow, blurRadius: 10, spreadRadius: 2),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              textAlign: TextAlign.center,
              style: pretendard(
                weight: 600,
                size: 20,
                height: 24 / 20,
                color: isDisabled
                    ? AppColors.textGrayCC
                    : const Color(0xFF333333),
              ),
            ),
            // 설명은 높이 55 영역의 세로 가운데
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 55),
              child: Center(
                child: Text(
                  description,
                  textAlign: TextAlign.center,
                  style: pretendard(
                    weight: 400,
                    size: 13,
                    height: 16 / 13,
                    color: isSelected
                        ? AppColors.brandColor
                        : isDisabled
                        ? AppColors.textGrayCC
                        : AppColors.textGray99,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
