import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/core/result.dart';
import '../../../domain/entities/leave_usage_type.dart';
import '../../core/design_system.dart';
import '../../providers/providers.dart';
import '../../widgets/common/custom_app_bar.dart';
import '../../widgets/common/toast_message.dart';
import '../calendar/leave_time_calculator.dart';
import 'steps/step4_leave_usage_type.dart';

/// 가입 후 최소연차 사용 단위만 따로 입력·변경하는 화면
/// (값이 없는 기존 사용자 안내, 설정의 '연차 사용 단위 변경'에서 진입)
/// 기본 정보 입력 4단계 화면을 그대로 쓰고, 저장된 값이 있으면 선택된 상태로 시작한다.
class LeaveUsageTypeScreen extends ConsumerStatefulWidget {
  /// 값이 비어 있는 사용자에게 필수로 받을 때: 저장하기 전에는 나갈 수 없다
  /// (뒤로 버튼 없음, 스와이프·안드로이드 뒤로가기 막음)
  final bool isRequired;

  const LeaveUsageTypeScreen({super.key, this.isRequired = false});

  @override
  ConsumerState<LeaveUsageTypeScreen> createState() =>
      _LeaveUsageTypeScreenState();
}

class _LeaveUsageTypeScreenState extends ConsumerState<LeaveUsageTypeScreen> {
  LeaveUsageType? _selected;
  bool _halfDayUnitsAvailable = true;
  bool _isLoading = true;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _loadCurrent();
  }

  // 조회에 실패하면 선택 없이 시작 (저장 시 다시 조회하므로 진행에는 문제 없음)
  Future<void> _loadCurrent() async {
    final result = await ref.read(getLeavePolicyUseCaseProvider).execute();
    if (!mounted) return;
    setState(() {
      if (result case Success(:final value)) {
        // 근무 요일마다 근무시간이 다르면 반차·반반차는 고를 수 없다
        _halfDayUnitsAvailable =
            LeaveTimeCalculator(
              workPattern: value.workPattern,
              breakTimePattern: value.breakTimePattern,
            ).uniformDailyWorkMinutes !=
            null;
        final current = value.leaveUsageType;
        final blocked =
            !_halfDayUnitsAvailable &&
            (current == LeaveUsageType.halfDay ||
                current == LeaveUsageType.quarterDay);
        _selected = blocked ? null : current;
      }
      _isLoading = false;
    });
  }

  Future<void> _save() async {
    final type = _selected;
    if (type == null || _isSaving) return;

    setState(() => _isSaving = true);
    final result = await ref
        .read(updateLeaveUsageTypeUseCaseProvider)
        .execute(type);
    if (!mounted) return;
    setState(() => _isSaving = false);

    switch (result) {
      case Success():
        ref.read(leaveUsageTypeProvider.notifier).state = type;
        ref.read(leaveUsageTypeMissingProvider.notifier).state = false;
        Navigator.of(context).pop();
      case Failure(:final error):
        debugPrint('[LeaveUsageType] 저장 실패: $error');
        ToastManager().show(context, '저장 중 오류가 발생했습니다. 다시 시도해주세요.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final canSave = _selected != null && !_isLoading && !_isSaving;
    return PopScope(canPop: !widget.isRequired, child: _buildScaffold(canSave));
  }

  Widget _buildScaffold(bool canSave) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: widget.isRequired
          ? AppBar(
              automaticallyImplyLeading: false,
              backgroundColor: AppColors.background,
              surfaceTintColor: AppColors.background,
              elevation: 0,
              scrolledUnderElevation: 0,
            )
          : const CustomAppBar(title: ''),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : Step4LeaveUsageType(
                    initialValue: _selected,
                    halfDayUnitsAvailable: _halfDayUnitsAvailable,
                    onValidChanged: (_) {},
                    onDataChanged: (type) => setState(() => _selected = type),
                  ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
            child: GestureDetector(
              onTap: canSave ? _save : null,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeInOut,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: canSave
                      ? AppColors.brandColor
                      : const Color(0xFFBEC1C8),
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: const [
                    BoxShadow(
                      color: AppColors.shadow,
                      blurRadius: 10,
                      spreadRadius: 2,
                    ),
                  ],
                ),
                child: _isSaving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        '저장',
                        style: pretendard(
                          weight: 700,
                          size: 15,
                          color: Colors.white.withValues(
                            alpha: canSave ? 1.0 : 0.7,
                          ),
                        ),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
