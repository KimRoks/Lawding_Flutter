import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lawding_flutter/data/network/network_error.dart';
import 'package:lawding_flutter/domain/core/result.dart';
import 'package:lawding_flutter/domain/entities/leave_usage_type.dart';
import 'package:lawding_flutter/presentation/providers/providers.dart';
import 'package:lawding_flutter/presentation/widgets/leave_usage_type_prompt.dart';

import '../helpers/fake_leave_policy_repositories.dart';

void main() {
  late FakeLeavePolicyRepository repository;

  setUp(() => repository = FakeLeavePolicyRepository());

  Future<ProviderContainer> pumpPrompt(
    WidgetTester tester, {
    required bool missing,
  }) async {
    final container = ProviderContainer(
      overrides: [
        leavePolicyRepositoryProvider.overrideWithValue(repository),
        userRepositoryProvider.overrideWithValue(FakeUserRepository()),
        leaveUsageTypeMissingProvider.overrideWith((ref) => missing),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: LeaveUsageTypePrompt(child: Scaffold(body: Text('메인'))),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  testWidgets('값이 있으면 안내하지 않는다', (tester) async {
    await pumpPrompt(tester, missing: false);

    expect(find.text('연차 사용 단위 입력'), findsNothing);
  });

  testWidgets('건너뛸 수 없다: 안내창에 선택하기만 있고 뒤로가기로 닫히지 않는다', (tester) async {
    await pumpPrompt(tester, missing: true);

    expect(find.text('나중에'), findsNothing);
    expect(find.text('선택하기'), findsOneWidget);

    // 바깥 탭·안드로이드 뒤로가기
    await tester.tapAt(const Offset(5, 5));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('연차 사용 단위 입력'), findsOneWidget);
  });

  testWidgets('입력 화면은 저장 전에는 나갈 수 없다', (tester) async {
    await pumpPrompt(tester, missing: true);
    await tester.tap(find.text('선택하기'));
    await tester.pumpAndSettle();

    expect(find.text('뒤로'), findsNothing); // 뒤로 버튼 없음
    await tester.binding.handlePopRoute(); // 안드로이드 뒤로가기
    await tester.pumpAndSettle();

    expect(find.text('최소연차 사용 단위를 선택해주세요'), findsOneWidget);
    expect(repository.updated, isNull);
  });

  testWidgets('선택하기 → 단위를 골라 저장하면 PUT 후 메인으로 돌아온다', (tester) async {
    final container = await pumpPrompt(tester, missing: true);

    await tester.tap(find.text('선택하기'));
    await tester.pumpAndSettle();
    expect(find.text('최소연차 사용 단위를 선택해주세요'), findsOneWidget);

    await tester.tap(find.text('반반차'));
    await tester.pump();
    await tester.tap(find.text('저장'));
    await tester.pumpAndSettle();

    expect(repository.updated?.leaveUsageType, LeaveUsageType.quarterDay);
    expect(container.read(leaveUsageTypeProvider), LeaveUsageType.quarterDay);
    expect(find.text('최소연차 사용 단위를 선택해주세요'), findsNothing);
    expect(find.text('메인'), findsOneWidget);
    expect(container.read(leaveUsageTypeMissingProvider), isFalse);
  });

  testWidgets('저장 실패 → 화면에 남아 다시 시도할 수 있다', (tester) async {
    repository.shouldFail = true;
    await pumpPrompt(tester, missing: true);

    await tester.tap(find.text('선택하기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('시간단위'));
    await tester.pump();
    await tester.tap(find.text('저장'));
    await tester.pump();

    expect(find.text('최소연차 사용 단위를 선택해주세요'), findsOneWidget);
    expect(repository.updated, isNull);
    // 오류 토스트 타이머(1.5초)가 끝날 때까지 진행
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('단위를 고르기 전에는 저장되지 않는다', (tester) async {
    await pumpPrompt(tester, missing: true);

    await tester.tap(find.text('선택하기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('저장'));
    await tester.pumpAndSettle();

    expect(repository.updated, isNull);
    expect(find.text('최소연차 사용 단위를 선택해주세요'), findsOneWidget);
  });

  group('checkLeaveUsageTypeMissing (GET /users/leave-policy로 판단)', () {
    Future<ProviderContainer> runCheck(WidgetTester tester) async {
      final container = ProviderContainer(
        overrides: [
          leavePolicyRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Consumer(
              builder: (context, ref, _) => TextButton(
                onPressed: () => checkLeaveUsageTypeMissing(ref),
                child: const Text('check'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('check'));
      await tester.pump();
      return container;
    }

    testWidgets('값이 null이면 안내 대상', (tester) async {
      repository.policy = Success(makePolicy());

      final container = await runCheck(tester);

      expect(container.read(leaveUsageTypeMissingProvider), isTrue);
    });

    testWidgets('값이 있으면 안내하지 않는다', (tester) async {
      repository.policy = Success(
        makePolicy(leaveUsageType: LeaveUsageType.hourly),
      );

      final container = await runCheck(tester);

      expect(container.read(leaveUsageTypeMissingProvider), isFalse);
      // 일정 등록 화면이 바로 쓰도록 값을 들고 있는다
      expect(container.read(leaveUsageTypeProvider), LeaveUsageType.hourly);
    });

    testWidgets('조회 실패 → 안내하지 않는다', (tester) async {
      repository.policy = const Failure(TimeoutError());

      final container = await runCheck(tester);

      expect(container.read(leaveUsageTypeMissingProvider), isFalse);
    });
  });
}
