import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lawding_flutter/domain/core/result.dart';
import 'package:lawding_flutter/domain/entities/leave_usage_type.dart';
import 'package:lawding_flutter/presentation/providers/providers.dart';
import 'package:lawding_flutter/presentation/screens/basic_info/leave_usage_type_screen.dart';
import 'package:lawding_flutter/presentation/screens/basic_info/steps/step4_leave_usage_type.dart';
import 'package:lawding_flutter/presentation/screens/setting/setting_screen.dart';

import '../helpers/fake_leave_policy_repositories.dart';

void main() {
  late FakeLeavePolicyRepository repository;

  setUp(() => repository = FakeLeavePolicyRepository());

  Future<void> pumpApp(
    WidgetTester tester,
    Widget home, {
    bool loggedIn = true,
  }) async {
    final container = ProviderContainer(
      overrides: [
        leavePolicyRepositoryProvider.overrideWithValue(repository),
        userRepositoryProvider.overrideWithValue(FakeUserRepository()),
        calendarAuthStateProvider.overrideWith((ref) => loggedIn),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(home: home),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('연차 사용 단위 화면 (기존 사용자 · 설정)', () {
    testWidgets('저장된 값이 선택된 채로 시작하고, 그대로 저장할 수 있다', (tester) async {
      repository.policy = Success(
        makePolicy(leaveUsageType: LeaveUsageType.halfDay),
      );
      await pumpApp(tester, const LeaveUsageTypeScreen());

      await tester.tap(find.text('저장'));
      await tester.pumpAndSettle();

      expect(repository.updated?.leaveUsageType, LeaveUsageType.halfDay);
    });

    testWidgets('값이 없으면 선택 없이 시작한다', (tester) async {
      await pumpApp(tester, const LeaveUsageTypeScreen());

      await tester.tap(find.text('저장'));
      await tester.pumpAndSettle();

      expect(repository.updated, isNull);
    });

    testWidgets('근무시간이 요일마다 다르면 저장된 반차도 선택하지 않고, 고를 수 없다', (tester) async {
      repository.policy = Success(
        makePolicy(
          leaveUsageType: LeaveUsageType.halfDay,
          unevenWorkHours: true,
        ),
      );
      await pumpApp(tester, const LeaveUsageTypeScreen());

      await tester.tap(find.text('반차'));
      await tester.pump();
      expect(find.text(Step4LeaveUsageType.unavailableMessage), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));

      // 아무것도 선택되지 않아 저장되지 않는다
      await tester.tap(find.text('저장'));
      await tester.pumpAndSettle();
      expect(repository.updated, isNull);
    });

    testWidgets('가입 단계와 달리 화면 제목이 없다', (tester) async {
      await pumpApp(tester, const LeaveUsageTypeScreen());

      expect(find.text('기본 정보 입력'), findsNothing);
      expect(find.text('최소연차 사용 단위를 선택해주세요'), findsOneWidget);
    });
  });

  group('설정 > 연차 사용 단위 변경', () {
    testWidgets('로그인 상태면 화면이 열린다', (tester) async {
      await pumpApp(tester, const SettingScreen());

      await tester.tap(find.text('연차 사용 단위 변경'));
      await tester.pumpAndSettle();

      expect(find.byType(LeaveUsageTypeScreen), findsOneWidget);
    });

    testWidgets('로그인하지 않았으면 들어갈 수 없다', (tester) async {
      await pumpApp(tester, const SettingScreen(), loggedIn: false);

      await tester.tap(find.text('연차 사용 단위 변경'));
      await tester.pump();

      expect(find.byType(LeaveUsageTypeScreen), findsNothing);
      expect(find.text('로그인이 필요한 서비스입니다.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3)); // 토스트 타이머 정리
    });
  });
}
