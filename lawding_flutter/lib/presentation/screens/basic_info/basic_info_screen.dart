import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/core/result.dart';
import '../../../domain/entities/leave_policy_request.dart';
import '../../../domain/entities/leave_usage_type.dart';
import '../../../infrastructure/services/analytics_service.dart';
import '../../core/design_system.dart';
import '../../providers/providers.dart';
import '../../widgets/common/custom_app_bar.dart';
import '../calendar/leave_time_calculator.dart';
import 'steps/step1_name_terms.dart';
import 'steps/step2_leave_standard.dart';
import 'steps/step3_work_schedule.dart';
import 'steps/step4_leave_usage_type.dart';
import 'steps/step5_worker_count.dart';
import 'steps/step6_annual_leave_result.dart';
import 'steps/step7_used_leave.dart';

class BasicInfoScreen extends ConsumerStatefulWidget {
  final VoidCallback onCompleted;

  const BasicInfoScreen({
    super.key,
    required this.onCompleted,
  });

  @override
  ConsumerState<BasicInfoScreen> createState() => _BasicInfoScreenState();
}

class _BasicInfoScreenState extends ConsumerState<BasicInfoScreen> {
  final _pageController = PageController();
  final _stepValidity = <int, bool>{};
  int _currentStep = 0;
  bool _canProceed = false;
  bool _isSubmitting = false;

  // 각 step에서 수집한 데이터
  Step1Data? _step1Data;
  Step2Data? _step2Data;
  Step3Data? _step3Data;
  LeaveUsageType? _leaveUsageType;
  int? _companySize;
  double? _totalDays;
  double? _usedLeave;

  static const int _totalSteps = 7;

  static const _dayNames = {
    1: 'MONDAY',
    2: 'TUESDAY',
    3: 'WEDNESDAY',
    4: 'THURSDAY',
    5: 'FRIDAY',
    6: 'SATURDAY',
    7: 'SUNDAY',
  };

  void _setStepValid(int stepIndex, bool valid) {
    _stepValidity[stepIndex] = valid;
    if (_currentStep == stepIndex && _canProceed != valid) {
      setState(() => _canProceed = valid);
    }
  }

  void _onStep2DataChanged(Step2Data data) {
    setState(() => _step2Data = data);
  }

  void _onTotalDaysChanged(double? days) {
    setState(() => _totalDays = days);
  }

  void _showValidationAlert() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('입력 확인'),
        content: const Text('모든 항목을 올바르게 입력해주세요.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('확인'),
          ),
        ],
      ),
    );
  }

  Future<void> _onNext() async {
    if (_isSubmitting) return;
    if (!_canProceed) {
      _showValidationAlert();
      return;
    }
    if (_currentStep < _totalSteps - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    } else {
      await _submitLeavePolicy();
    }
  }

  Future<void> _submitLeavePolicy() async {
    final request = _buildRequest();
    if (request == null) return;

    setState(() => _isSubmitting = true);

    final result = await ref.read(submitLeavePolicyUseCaseProvider).execute(request);

    if (!mounted) return;
    setState(() => _isSubmitting = false);

    switch (result) {
      case Success():
        AnalyticsService().logBasicInfoSubmitSucceeded(isEditMode: false);
        widget.onCompleted();
      case Failure(:final error):
        AnalyticsService().logBasicInfoSubmitFailed(error.toString());
        debugPrint('[LeavePolicySubmit] 실패: $error');
    }
  }

  /// 3단계 입력 → 요일별 근무·휴게 시간 (API 형식)
  (Map<String, WorkTimeSlot>, Map<String, WorkTimeSlot>) _patternsOf(
    Step3Data s3,
  ) {
    String fmtTime(TimeOfDay t) =>
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

    final workPattern = {
      for (final day in s3.workStarts.keys)
        _dayNames[day]!: WorkTimeSlot(
          start: fmtTime(s3.workStarts[day]!),
          end: fmtTime(s3.workEnds[day]!),
        ),
    };

    final breakTimePattern = {
      for (final day in s3.breakStarts.keys)
        _dayNames[day]!: WorkTimeSlot(
          start: fmtTime(s3.breakStarts[day]!),
          end: fmtTime(s3.breakEnds[day]!),
        ),
    };
    return (workPattern, breakTimePattern);
  }

  /// 3단계에서 정한 근무시간이 요일마다 같을 때만 4단계에서 반차·반반차를 고를 수 있다
  bool get _halfDayUnitsAvailable {
    final s3 = _step3Data;
    if (s3 == null) return true;
    final (workPattern, breakTimePattern) = _patternsOf(s3);
    return LeaveTimeCalculator(
          workPattern: workPattern,
          breakTimePattern: breakTimePattern,
        ).uniformDailyWorkMinutes !=
        null;
  }

  LeavePolicyRequest? _buildRequest() {
    final s1 = _step1Data;
    final s2 = _step2Data;
    final s3 = _step3Data;
    final usageType = _leaveUsageType;
    final size = _companySize;
    final total = _totalDays;
    final used = _usedLeave;

    if (s1 == null ||
        s2 == null ||
        s3 == null ||
        usageType == null ||
        size == null ||
        total == null ||
        used == null) {
      debugPrint('[LeavePolicyRequest] 데이터 누락 — 요청 생성 불가');
      return null;
    }

    String fmtDate(DateTime d) =>
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

    final (workPattern, breakTimePattern) = _patternsOf(s3);

    final request = LeavePolicyRequest(
      nickname: s1.nickname,
      acceptedTerms: s1.acceptedTerms,
      leaveAccrualBasis: s2.standard == LeaveStandard.hireDate ? 1 : 2,
      fiscalYearBaseMonth: s2.fiscalMonth != null
          ? int.parse(s2.fiscalMonth!)
          : null,
      hireDate: fmtDate(s2.hireDate),
      workPattern: workPattern,
      breakTimePattern: breakTimePattern,
      companySize: size,
      totalLeave: total,
      usedLeave: used,
      leaveUsageType: usageType,
    );

    return request;
  }

  void _onBack() {
    AnalyticsService().logBasicInfoBackTapped(_currentStep);
    if (_currentStep > 0) {
      _pageController.previousPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    } else {
      Navigator.of(context, rootNavigator: true).pop();
    }
  }

  @override
  void initState() {
    super.initState();
    AnalyticsService().logBasicInfoScreenViewed(isEditMode: false);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: CustomAppBar(title: '기본 정보 입력', onBack: _onBack),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildProgressBar(),
            Expanded(
              child: PageView(
                controller: _pageController,
                physics: const NeverScrollableScrollPhysics(),
                onPageChanged: (i) {
                  setState(() {
                    _currentStep = i;
                    _canProceed = _stepValidity[i] ?? false;
                  });
                  AnalyticsService().logBasicInfoStepViewed(i);
                },
                children: [
                  Step1NameTerms(
                    onValidChanged: (v) => _setStepValid(0, v),
                    onDataChanged: (d) => setState(() => _step1Data = d),
                  ),
                  Step2LeaveStandard(
                    onValidChanged: (v) => _setStepValid(1, v),
                    onDataChanged: _onStep2DataChanged,
                  ),
                  Step3WorkSchedule(
                    onValidChanged: (v) => _setStepValid(2, v),
                    onDataChanged: (d) => setState(() => _step3Data = d),
                  ),
                  Step4LeaveUsageType(
                    halfDayUnitsAvailable: _halfDayUnitsAvailable,
                    onValidChanged: (v) => _setStepValid(3, v),
                    onDataChanged: (v) => setState(() => _leaveUsageType = v),
                  ),
                  Step5WorkerCount(
                    onValidChanged: (v) => _setStepValid(4, v),
                    onDataChanged: (v) => setState(() => _companySize = v),
                  ),
                  Step6AnnualLeaveResult(
                    onValidChanged: (v) => _setStepValid(5, v),
                    step2Data: _step2Data,
                    onResultChanged: _onTotalDaysChanged,
                  ),
                  Step7UsedLeave(
                    onValidChanged: (v) => _setStepValid(6, v),
                    onDataChanged: (v) => setState(() => _usedLeave = v),
                    totalDays: _totalDays,
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
              child: _buildNextButton(),
            ),
          ],
          ),
      ),
    );
  }


  Widget _buildProgressBar() {
    const segmentWidth = 29.42;
    const segmentGap = 5.25;
    const totalWidth =
        _totalSteps * segmentWidth + (_totalSteps - 1) * segmentGap;

    return Center(
      child: SizedBox(
        width: totalWidth,
        height: 4,
        child: Row(
          children: List.generate(_totalSteps, (i) {
            return Padding(
              padding: EdgeInsets.only(
                right: i < _totalSteps - 1 ? segmentGap : 0,
              ),
              child: Container(
                width: segmentWidth,
                height: 4,
                decoration: BoxDecoration(
                  color: i <= _currentStep
                      ? AppColors.brandColor
                      : const Color(0xFFE1E1E1),
                  borderRadius: BorderRadius.circular(27),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }

  Widget _buildNextButton() {
    return GestureDetector(
      onTap: _isSubmitting ? null : _onNext,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
        height: 48,
        decoration: BoxDecoration(
          color: (_canProceed && !_isSubmitting)
              ? AppColors.brandColor
              : const Color(0xFFBEC1C8),
          borderRadius: BorderRadius.circular(10),
          boxShadow: const [
            BoxShadow(color: AppColors.shadow, blurRadius: 10, spreadRadius: 2),
          ],
        ),
        alignment: Alignment.center,
        child: AnimatedDefaultTextStyle(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeInOut,
          style: pretendard(
            weight: 700,
            size: 15,
            color: Colors.white.withValues(
              alpha: (_canProceed && !_isSubmitting) ? 1.0 : 0.7,
            ),
          ),
          child: _isSubmitting
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : Text(_currentStep == _totalSteps - 1 ? '시작하기' : '다음'),
        ),
      ),
    );
  }
}
