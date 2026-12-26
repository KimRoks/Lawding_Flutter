import '../../data/network/network_error.dart';
import '../core/result.dart';
import '../entities/leave_policy.dart';
import '../entities/leave_policy_request.dart';
import '../entities/leave_usage_type.dart';
import '../entities/user_me.dart';
import '../repositories/leave_policy_repository.dart';
import '../repositories/user_repository.dart';

/// 기존 사용자의 최소연차 사용 단위 저장
/// PUT /users/leave-policy는 전체 필드가 필요하다.
/// - 연차 정책 필드: GET /users/leave-policy 값을 그대로 사용
/// - GET에 없는 nickname · totalLeave · usedLeave: GET /users/me 값으로 채움
class UpdateLeaveUsageTypeUseCase {
  final UserRepository _userRepository;
  final LeavePolicyRepository _leavePolicyRepository;

  UpdateLeaveUsageTypeUseCase(
    this._userRepository,
    this._leavePolicyRepository,
  );

  Future<Result<void, NetworkError>> execute(LeaveUsageType type) async {
    final policyResult = await _leavePolicyRepository.fetch();
    if (policyResult case Failure(:final error)) return Failure(error);
    final policy = (policyResult as Success<LeavePolicy, NetworkError>).value;

    final meResult = await _userRepository.getMe();
    if (meResult case Failure(:final error)) return Failure(error);
    final me = (meResult as Success<UserMe, NetworkError>).value;

    final request = buildRequest(policy, me, type);
    if (request == null) {
      return const Failure(
        ServerError(message: '내 정보가 비어 있어 연차 정책을 저장할 수 없습니다'),
      );
    }
    return _leavePolicyRepository.update(request);
  }

  /// GET 정책 + 내 정보 → PUT body.
  /// 내 정보는 파싱 시 빠진 값을 빈 문자열·0으로 채우므로,
  /// 거기서 가져오는 값이 비어 있으면 null을 돌려 빈 값으로 덮어쓰지 않게 한다.
  static LeavePolicyRequest? buildRequest(
    LeavePolicy policy,
    UserMe me,
    LeaveUsageType type,
  ) {
    final balance = me.leaveBalance;
    final dailyMinutes = balance.avgDailyWorkHours * 60;
    if (me.user.nickname.isEmpty || dailyMinutes <= 0) return null;

    // 서버가 분 단위로 가진 값을 같은 기준(하루 평균 근무시간)으로 일 단위로 되돌린다.
    // 요일마다 근무시간이 다르면 나누어떨어지지 않으므로(예: 510분 / 498분)
    // 서버가 받는 소수점 3자리로 반올림한다. 하루가 1000분 미만이면
    // 서버가 다시 분으로 바꿀 때 반올림 기준으로 원래 분이 그대로 나온다.
    double toDays(int minutes) =>
        (minutes / dailyMinutes * 1000).round() / 1000;

    return LeavePolicyRequest(
      nickname: me.user.nickname,
      acceptedTerms: true, // 기본 정보 입력 때 이미 동의함 (GET의 acceptedAt)
      leaveAccrualBasis: policy.leaveAccrualBasis,
      fiscalYearBaseMonth: policy.fiscalYearBaseMonth,
      hireDate: policy.hireDate,
      workPattern: policy.workPattern,
      breakTimePattern: policy.breakTimePattern,
      companySize: policy.companySize,
      totalLeave: toDays(balance.totalLeaveMinutes),
      usedLeave: toDays(balance.usedLeaveMinutes),
      leaveUsageType: type,
    );
  }
}
