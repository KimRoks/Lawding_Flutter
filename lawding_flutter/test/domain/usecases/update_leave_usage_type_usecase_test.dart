import 'package:flutter_test/flutter_test.dart';
import 'package:lawding_flutter/data/network/network_error.dart';
import 'package:lawding_flutter/domain/core/result.dart';
import 'package:lawding_flutter/domain/entities/leave_usage_type.dart';
import 'package:lawding_flutter/domain/usecases/update_leave_usage_type_usecase.dart';

import '../../helpers/fake_leave_policy_repositories.dart';

void main() {
  late FakeUserRepository userRepository;
  late FakeLeavePolicyRepository leavePolicyRepository;
  late UpdateLeaveUsageTypeUseCase useCase;

  setUp(() {
    userRepository = FakeUserRepository();
    leavePolicyRepository = FakeLeavePolicyRepository();
    useCase = UpdateLeaveUsageTypeUseCase(
      userRepository,
      leavePolicyRepository,
    );
  });

  test('정책 필드는 GET 값 그대로, 나머지는 내 정보로 채워 PUT', () async {
    // GET 정책(makePolicy)과 내 정보의 정책(makeUserMe)을 일부러 다르게 둠
    final result = await useCase.execute(LeaveUsageType.quarterDay);

    expect(result, isA<Success<void, NetworkError>>());
    final json = leavePolicyRepository.updated!.toJson();
    // GET /users/leave-policy
    expect(json['leaveAccrualBasis'], 1);
    expect(json.containsKey('fiscalYearBaseMonth'), isFalse);
    expect(json['hireDate'], '2024-07-15');
    expect(json['companySize'], 30);
    expect((json['workPattern'] as Map)['MONDAY'], {
      'start': '10:00:00',
      'end': '19:00:00',
    });
    expect((json['breakTimePattern'] as Map)['FRIDAY'], {
      'start': '13:00:00',
      'end': '14:00:00',
    });
    // GET /users/me
    expect(json['nickname'], '홍길동');
    expect(json['totalLeave'], 15.0);
    expect(json['usedLeave'], 3.0);
    // 고정값 · 선택값
    expect(json['acceptedTerms'], true);
    expect(json['leaveUsageType'], 'QUARTER_DAY');
  });

  test('일 단위 환산은 서버의 하루 평균 근무시간 기준', () async {
    // 하루 7.5시간: 15일 = 6750분, 2.5일 = 1125분
    userRepository.me = Success(
      makeUserMe(
        totalLeaveMinutes: 6750,
        usedLeaveMinutes: 1125,
        avgDailyWorkHours: 7.5,
      ),
    );

    await useCase.execute(LeaveUsageType.halfDay);

    final request = leavePolicyRepository.updated!;
    expect(request.totalLeave, 15.0);
    expect(request.usedLeave, 2.5);
  });

  test('나누어떨어지지 않으면 서버 허용 범위인 소수점 3자리로 반올림', () async {
    // 월·금 8시간, 화~목 8.5시간 → 하루 평균 8.3시간(498분).
    // 화요일 하루(510분)를 쓰면 510 / 498 = 1.0240963…
    userRepository.me = Success(
      makeUserMe(
        totalLeaveMinutes: 7500,
        usedLeaveMinutes: 510,
        avgDailyWorkHours: 8.3,
      ),
    );

    await useCase.execute(LeaveUsageType.halfDay);

    final request = leavePolicyRepository.updated!;
    expect(request.totalLeave, 15.06);
    expect(request.usedLeave, 1.024);
    // 서버가 다시 분으로 바꿔도(반올림) 원래 분이 그대로 나온다
    expect((request.totalLeave * 498).round(), 7500);
    expect((request.usedLeave * 498).round(), 510);
  });

  test('정책 조회(GET) 실패 → PUT 하지 않고 Failure', () async {
    leavePolicyRepository.policy = const Failure(TimeoutError());

    final result = await useCase.execute(LeaveUsageType.halfDay);

    expect(result, isA<Failure<void, NetworkError>>());
    expect(leavePolicyRepository.updated, isNull);
  });

  test('내 정보 조회 실패 → PUT 하지 않고 Failure', () async {
    userRepository.me = const Failure(TimeoutError());

    final result = await useCase.execute(LeaveUsageType.halfDay);

    expect(result, isA<Failure<void, NetworkError>>());
    expect(leavePolicyRepository.updated, isNull);
  });

  test('PUT 실패 → Failure', () async {
    leavePolicyRepository.shouldFail = true;

    final result = await useCase.execute(LeaveUsageType.halfDay);

    expect(result, isA<Failure<void, NetworkError>>());
  });

  group('내 정보에서 가져오는 값이 비어 있으면 PUT 하지 않는다', () {
    final cases = {
      '닉네임 없음': makeUserMe(nickname: ''),
      '하루 평균 근무시간 0': makeUserMe(avgDailyWorkHours: 0),
    };
    for (final MapEntry(key: name, value: me) in cases.entries) {
      test(name, () async {
        userRepository.me = Success(me);

        final result = await useCase.execute(LeaveUsageType.fullDay);

        expect(result, isA<Failure<void, NetworkError>>());
        expect(leavePolicyRepository.updated, isNull);
      });
    }
  });
}
