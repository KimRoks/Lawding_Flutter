import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/core/result.dart';
import '../providers/providers.dart';
import '../screens/basic_info/leave_usage_type_screen.dart';

/// 기본 정보 입력을 마친 사용자의 최소연차 사용 단위가 비어 있는지
/// GET /users/leave-policy로 확인해 [leaveUsageTypeMissingProvider]에 반영한다.
/// 조회에 실패하면 이번에는 안내하지 않는다.
/// 응답 전에 화면이 닫혀도 되도록 필요한 것을 먼저 읽어 둔다.
Future<void> checkLeaveUsageTypeMissing(WidgetRef ref) async {
  final getLeavePolicy = ref.read(getLeavePolicyUseCaseProvider);
  final missing = ref.read(leaveUsageTypeMissingProvider.notifier);
  final usageType = ref.read(leaveUsageTypeProvider.notifier);
  final result = await getLeavePolicy.execute();
  switch (result) {
    case Success(:final value):
      usageType.state = value.leaveUsageType;
      missing.state = value.leaveUsageType == null;
    case Failure(:final error):
      debugPrint('[LeavePolicy] 조회 실패: $error');
  }
}

/// 최소연차 사용 단위가 비어 있는 기존 사용자에게 입력을 받는다.
/// 건너뛸 수 없다: 안내창에는 '선택하기'만 있고, 입력 화면은 저장해야만 나갈 수 있다.
class LeaveUsageTypePrompt extends ConsumerStatefulWidget {
  final Widget child;

  const LeaveUsageTypePrompt({super.key, required this.child});

  @override
  ConsumerState<LeaveUsageTypePrompt> createState() =>
      _LeaveUsageTypePromptState();
}

class _LeaveUsageTypePromptState extends ConsumerState<LeaveUsageTypePrompt> {
  bool _isPrompting = false;

  @override
  void initState() {
    super.initState();
    // 앱 시작 시 스플래시에서 이미 true가 된 경우도 처리하도록 즉시 한 번 확인
    ref.listenManual<bool>(leaveUsageTypeMissingProvider, (_, missing) {
      if (!missing) return;
      WidgetsBinding.instance.addPostFrameCallback((_) => _prompt());
    }, fireImmediately: true);
  }

  Future<void> _prompt() async {
    if (_isPrompting || !mounted) return;
    _isPrompting = true;

    // 저장이 끝나 값이 채워질 때까지 반복 (예상치 못하게 화면이 닫혀도 다시 안내)
    while (true) {
      if (!mounted || !ref.read(leaveUsageTypeMissingProvider)) break;
      await showCupertinoDialog<void>(
        context: context,
        builder: (dialogContext) => PopScope(
          canPop: false, // 안드로이드 뒤로가기로도 닫히지 않게
          child: CupertinoAlertDialog(
            title: const Text('연차 사용 단위 입력'),
            content: const Text('최소연차 사용 단위 항목이 새로 추가되었어요.\n사용 단위를 선택해주세요.'),
            actions: [
              CupertinoDialogAction(
                isDefaultAction: true,
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('선택하기'),
              ),
            ],
          ),
        ),
      );
      if (!mounted) break;
      await Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute(
          builder: (_) => const LeaveUsageTypeScreen(isRequired: true),
        ),
      );
    }
    _isPrompting = false;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
