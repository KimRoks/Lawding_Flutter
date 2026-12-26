import 'package:flutter_test/flutter_test.dart';
import 'package:lawding_flutter/data/leave_policy/leave_policy_repository_impl.dart';
import 'package:lawding_flutter/data/leave_policy/leave_policy_response.dart';
import 'package:lawding_flutter/data/network/dio_client.dart';
import 'package:lawding_flutter/data/network/network_error.dart';
import 'package:lawding_flutter/data/user/user_me_response.dart';
import 'package:lawding_flutter/domain/core/result.dart';
import 'package:lawding_flutter/domain/entities/leave_policy_request.dart';
import 'package:lawding_flutter/domain/entities/leave_usage_type.dart';

import '../../helpers/mock_dio_helper.dart';

LeavePolicyRequest _makeRequest(LeaveUsageType type) {
  return LeavePolicyRequest(
    nickname: '홍길동',
    acceptedTerms: true,
    leaveAccrualBasis: 1,
    hireDate: '2024-05-08',
    workPattern: const {'MONDAY': WorkTimeSlot(start: '09:00', end: '18:00')},
    breakTimePattern: const {
      'MONDAY': WorkTimeSlot(start: '12:00', end: '13:00'),
    },
    companySize: 30,
    totalLeave: 15,
    usedLeave: 2,
    leaveUsageType: type,
  );
}

Map<String, dynamic> _policyJson({String? leaveUsageType}) => {
  'userId': 1,
  'acceptedAt': '2026-07-05T15:35:56',
  'leaveAccrualBasis': 1,
  'hireDate': '2024-05-08',
  'companySize': 30,
  'workPattern': {
    'MONDAY': {'start': '09:00:00', 'end': '18:00:00'},
  },
  'breakTimePattern': {
    'MONDAY': {'start': '12:00:00', 'end': '13:00:00'},
  },
  if (leaveUsageType != null) 'leaveUsageType': leaveUsageType,
};

void main() {
  group('leaveUsageType 요청 (POST /users/leave-policy body)', () {
    test('선택한 사용 단위가 서버 값으로 body에 들어간다', () {
      expect(
        _makeRequest(LeaveUsageType.fullDay).toJson()['leaveUsageType'],
        'FULL_DAY',
      );
      expect(
        _makeRequest(LeaveUsageType.halfDay).toJson()['leaveUsageType'],
        'HALF_DAY',
      );
      expect(
        _makeRequest(LeaveUsageType.quarterDay).toJson()['leaveUsageType'],
        'QUARTER_DAY',
      );
      expect(
        _makeRequest(LeaveUsageType.hourly).toJson()['leaveUsageType'],
        'HOURLY',
      );
    });
  });

  group('leaveUsageType 응답', () {
    test('fromApi: 서버 값 → enum, 없거나 모르는 값은 null', () {
      expect(LeaveUsageType.fromApi('QUARTER_DAY'), LeaveUsageType.quarterDay);
      expect(LeaveUsageType.fromApi(null), isNull);
      expect(LeaveUsageType.fromApi('UNKNOWN'), isNull);
    });

    test('GET /users/leave-policy 응답에서 읽는다', () {
      final policy = LeavePolicyResponse.fromJson(
        _policyJson(leaveUsageType: 'HALF_DAY'),
      ).toDomain();
      expect(policy.leaveUsageType, LeaveUsageType.halfDay);
    });

    UserMeResponse parse(Map<String, dynamic> policy) =>
        UserMeResponse.fromJson({
          'user': <String, dynamic>{},
          'leavePolicy': policy,
          'leaveBalance': <String, dynamic>{},
        });

    test('GET /users/me 응답의 leavePolicy에서 읽고, 필드가 없으면 null', () {
      expect(
        parse(
          _policyJson(leaveUsageType: 'QUARTER_DAY'),
        ).leavePolicy.leaveUsageType,
        LeaveUsageType.quarterDay,
      );
      expect(parse(_policyJson()).leavePolicy.leaveUsageType, isNull);
    });
  });

  group('기존 사용자 저장 (PUT /users/leave-policy)', () {
    late MockDioHelper mockDioHelper;
    late LeavePolicyRepositoryImpl repository;

    const path = '/v1/users/leave-policy';

    setUp(() {
      mockDioHelper = MockDioHelper(baseUrl: 'https://api.test.com');
      repository = LeavePolicyRepositoryImpl(
        DioClient(baseUrl: 'https://api.test.com', dio: mockDioHelper.dio),
      );
    });

    test('전체 body로 PUT', () async {
      final request = _makeRequest(LeaveUsageType.quarterDay);
      // body가 정확히 이 값일 때만 응답하도록 등록
      mockDioHelper.mockPut(
        path: path,
        responseData: {'success': true},
        requestData: request.toJson(),
      );

      final result = await repository.update(request);

      expect(result, isA<Success<void, NetworkError>>());
    });

    test('서버 에러 (500) → Failure', () async {
      mockDioHelper.mockError(path: path, method: 'PUT', statusCode: 500);

      final result = await repository.update(
        _makeRequest(LeaveUsageType.halfDay),
      );

      expect(result, isA<Failure<void, NetworkError>>());
    });
  });

  group('정책 조회 (GET /users/leave-policy)', () {
    late MockDioHelper mockDioHelper;
    late LeavePolicyRepositoryImpl repository;

    const path = '/v1/users/leave-policy';

    setUp(() {
      mockDioHelper = MockDioHelper(baseUrl: 'https://api.test.com');
      repository = LeavePolicyRepositoryImpl(
        DioClient(baseUrl: 'https://api.test.com', dio: mockDioHelper.dio),
      );
    });

    // 명세의 성공 응답 형식 (data로 감싸져 옴)
    Map<String, dynamic> envelope(Map<String, dynamic> data) => {
      'status': 'success',
      'message': 'success',
      'data': data,
      'timestamp': '2026-08-01T12:00:00+09:00',
    };

    test('명세 응답을 읽는다', () async {
      mockDioHelper.mockGet(
        path: path,
        responseData: envelope({
          ..._policyJson(leaveUsageType: 'QUARTER_DAY'),
          'fiscalYearBaseMonth': null,
        }),
      );

      final result = await repository.fetch();

      final policy = (result as Success).value;
      expect(policy.hireDate, '2024-05-08');
      expect(policy.companySize, 30);
      expect(policy.fiscalYearBaseMonth, isNull);
      expect(policy.leaveUsageType, LeaveUsageType.quarterDay);
    });

    test('아직 설정하지 않은 사용자 (null) → null', () async {
      mockDioHelper.mockGet(
        path: path,
        responseData: envelope({..._policyJson(), 'leaveUsageType': null}),
      );

      final result = await repository.fetch();

      expect((result as Success).value.leaveUsageType, isNull);
    });

    test('약관 동의 일시(acceptedAt)가 null인 기존 사용자도 읽는다', () async {
      // 실제 서버 응답: 명세와 달리 기존 사용자는 acceptedAt이 null로 온다.
      // PUT에 쓰지 않는 값이라 실패로 처리하면 안 된다.
      mockDioHelper.mockGet(
        path: path,
        responseData: envelope({
          ..._policyJson(),
          'acceptedAt': null,
          'leaveUsageType': null,
        }),
      );

      final result = await repository.fetch();

      expect(result, isA<Success>());
      expect((result as Success).value.leaveUsageType, isNull);
    });

    test('필수 필드가 빠진 응답 → Failure (빈 값으로 PUT 하지 않도록)', () async {
      mockDioHelper.mockGet(
        path: path,
        responseData: envelope({..._policyJson()}..remove('hireDate')),
      );

      final result = await repository.fetch();

      expect(result, isA<Failure>());
    });
  });
}
