import 'package:lawding_flutter/data/network/network_error.dart';
import 'package:lawding_flutter/domain/core/result.dart';
import 'package:lawding_flutter/domain/entities/leave_policy.dart';
import 'package:lawding_flutter/domain/entities/leave_policy_request.dart';
import 'package:lawding_flutter/domain/entities/leave_usage_type.dart';
import 'package:lawding_flutter/domain/entities/leave_yearly_balance.dart';
import 'package:lawding_flutter/domain/entities/user_me.dart';
import 'package:lawding_flutter/domain/entities/user_profile.dart';
import 'package:lawding_flutter/domain/repositories/leave_policy_repository.dart';
import 'package:lawding_flutter/domain/repositories/user_repository.dart';

/// 연차 사용 단위 저장 흐름 테스트용 가짜 저장소와 내 정보

UserMe makeUserMe({
  String nickname = '홍길동',
  String hireDate = '2025-03-01',
  int leaveAccrualBasis = 2,
  int? fiscalYearBaseMonth = 1,
  int companySize = 5,
  Map<String, WorkTimeSlot>? workPattern,
  Map<String, WorkTimeSlot>? breakTimePattern,
  int totalLeaveMinutes = 7200, // 15일 × 8시간
  int usedLeaveMinutes = 1440, // 3일 × 8시간
  int remainingLeaveMinutes = 5760,
  double avgDailyWorkHours = 8.0,
}) {
  return UserMe(
    user: UserProfile(
      id: 1,
      username: 'u',
      email: 'e',
      provider: 'kakao',
      nickname: nickname,
      onboardingCompleted: true,
      deleted: false,
    ),
    leavePolicy: LeavePolicy(
      userId: 1,
      acceptedAt: '2025-03-01T10:00:00',
      leaveAccrualBasis: leaveAccrualBasis,
      hireDate: hireDate,
      fiscalYearBaseMonth: fiscalYearBaseMonth,
      companySize: companySize,
      workPattern:
          workPattern ??
          const {'MONDAY': WorkTimeSlot(start: '09:00:00', end: '18:00:00')},
      breakTimePattern:
          breakTimePattern ??
          const {'MONDAY': WorkTimeSlot(start: '12:00:00', end: '13:00:00')},
    ),
    leaveBalance: LeaveYearlyBalance(
      usedLeaveMinutes: usedLeaveMinutes,
      remainingLeaveMinutes: remainingLeaveMinutes,
      totalLeaveMinutes: totalLeaveMinutes,
      avgDailyWorkHours: avgDailyWorkHours,
    ),
  );
}

class FakeUserRepository implements UserRepository {
  Result<UserMe, NetworkError> me = Success(makeUserMe());

  @override
  Future<Result<UserMe, NetworkError>> getMe() async => me;

  @override
  Future<Result<void, NetworkError>> updateProfile({
    required String nickname,
  }) async => const Success(null);

  @override
  Future<Result<void, NetworkError>> deleteAccount() async =>
      const Success(null);

  @override
  Future<Result<void, NetworkError>> updateRemainingLeaveMinutes({
    required int remainingLeaveMinutes,
  }) async => const Success(null);
}

/// GET /users/leave-policy 응답에 해당하는 정책
/// [unevenWorkHours]: 금요일만 휴게 30분이라 순 근무시간이 요일마다 다름
LeavePolicy makePolicy({
  LeaveUsageType? leaveUsageType,
  bool unevenWorkHours = false,
}) {
  const days = ['MONDAY', 'TUESDAY', 'WEDNESDAY', 'THURSDAY', 'FRIDAY'];
  return LeavePolicy(
    userId: 1,
    acceptedAt: '2026-08-01T12:00:00',
    leaveAccrualBasis: 1,
    hireDate: '2024-07-15',
    companySize: 30,
    workPattern: {
      for (final d in days)
        d: const WorkTimeSlot(start: '10:00:00', end: '19:00:00'),
    },
    breakTimePattern: {
      for (final d in days)
        d: WorkTimeSlot(
          start: '13:00:00',
          end: unevenWorkHours && d == 'FRIDAY' ? '13:30:00' : '14:00:00',
        ),
    },
    leaveUsageType: leaveUsageType,
  );
}

class FakeLeavePolicyRepository implements LeavePolicyRepository {
  Result<LeavePolicy, NetworkError> policy = Success(makePolicy());
  bool shouldFail = false;
  LeavePolicyRequest? updated;

  @override
  Future<Result<LeavePolicy, NetworkError>> fetch() async => policy;

  @override
  Future<Result<void, NetworkError>> submit(LeavePolicyRequest request) async =>
      const Success(null);

  @override
  Future<Result<void, NetworkError>> delete() async => const Success(null);

  @override
  Future<Result<void, NetworkError>> update(LeavePolicyRequest request) async {
    if (shouldFail) return const Failure(ServerError(message: 'fail'));
    updated = request;
    return const Success(null);
  }
}
