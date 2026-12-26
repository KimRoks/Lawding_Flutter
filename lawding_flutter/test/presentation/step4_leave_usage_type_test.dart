import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lawding_flutter/domain/entities/leave_usage_type.dart';
import 'package:lawding_flutter/presentation/core/design_system.dart';
import 'package:lawding_flutter/presentation/screens/basic_info/steps/step4_leave_usage_type.dart';

void main() {
  // 부모 화면처럼 사용 가능 여부를 바꿔 볼 수 있는 래퍼
  late StateSetter setAvailable;
  late bool available;
  late List<LeaveUsageType?> changes;
  late List<bool> validity;

  Future<void> pumpStep(
    WidgetTester tester, {
    required bool halfDayUnits,
  }) async {
    available = halfDayUnits;
    changes = [];
    validity = [];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              setAvailable = setState;
              return Step4LeaveUsageType(
                halfDayUnitsAvailable: available,
                onValidChanged: validity.add,
                onDataChanged: changes.add,
              );
            },
          ),
        ),
      ),
    );
  }

  Color? titleColor(WidgetTester tester, String title) =>
      tester.widget<Text>(find.text(title)).style?.color;

  testWidgets('근무시간이 요일마다 같으면 네 항목 모두 고를 수 있다', (tester) async {
    await pumpStep(tester, halfDayUnits: true);

    await tester.tap(find.text('반차'));
    await tester.pumpAndSettle();

    expect(changes, [LeaveUsageType.halfDay]);
    expect(titleColor(tester, '반반차'), isNot(AppColors.textGrayCC));
  });

  testWidgets('요일마다 다르면 반차·반반차는 회색이고, 누르면 안내만 하고 선택되지 않는다', (tester) async {
    await pumpStep(tester, halfDayUnits: false);

    expect(titleColor(tester, '반차'), AppColors.textGrayCC);
    expect(titleColor(tester, '반반차'), AppColors.textGrayCC);
    expect(titleColor(tester, '1일단위'), isNot(AppColors.textGrayCC));
    expect(titleColor(tester, '시간단위'), isNot(AppColors.textGrayCC));

    await tester.tap(find.text('반반차'));
    await tester.pump();
    expect(find.text(Step4LeaveUsageType.unavailableMessage), findsOneWidget);
    expect(changes, isEmpty);
    await tester.pump(const Duration(seconds: 3)); // 토스트 타이머 정리

    await tester.tap(find.text('시간단위'));
    await tester.pumpAndSettle();
    expect(changes, [LeaveUsageType.hourly]);
  });

  testWidgets('반차를 고른 뒤 근무시간을 바꿔 못 쓰게 되면 선택을 풀고 다음으로 못 넘어가게 한다', (
    tester,
  ) async {
    await pumpStep(tester, halfDayUnits: true);
    await tester.tap(find.text('반차'));
    await tester.pumpAndSettle();

    setAvailable(() => available = false); // 3단계로 돌아가 근무시간을 바꾼 경우
    await tester.pumpAndSettle();

    expect(changes.last, isNull);
    expect(validity.last, isFalse);
  });
}
