import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lawding_flutter/data/network/network_error.dart';
import 'package:lawding_flutter/domain/core/result.dart';
import 'package:lawding_flutter/domain/entities/calendar_event.dart';
import 'package:lawding_flutter/domain/entities/holiday.dart';
import 'package:lawding_flutter/domain/entities/leave_policy_request.dart';
import 'package:lawding_flutter/domain/entities/leave_usage_type.dart';
import 'package:lawding_flutter/domain/entities/user_me.dart';
import 'package:lawding_flutter/domain/repositories/holiday_repository.dart';
import 'package:lawding_flutter/presentation/core/design_system.dart';
import 'package:lawding_flutter/presentation/providers/providers.dart';
import 'package:lawding_flutter/presentation/screens/calendar/add_calendar_event_screen.dart';

import '../helpers/fake_leave_policy_repositories.dart';

class _NoHolidays implements HolidayRepository {
  @override
  Future<Result<List<Holiday>, NetworkError>> getHolidays({
    required int startYear,
    required int endYear,
  }) async => const Success([]);
}

const _weekdays = ['MONDAY', 'TUESDAY', 'WEDNESDAY', 'THURSDAY', 'FRIDAY'];

// 월~금 09~18시, 휴게 12~13시 → 매일 순 근무 8시간
// 반차(4h)는 9시 시작이면 휴게를 건너뛰어 14시, 반반차(2h)는 11시에 끝난다
UserMe _evenWorkUser() => makeUserMe(
  workPattern: {
    for (final d in _weekdays)
      d: const WorkTimeSlot(start: '09:00:00', end: '18:00:00'),
  },
  breakTimePattern: {
    for (final d in _weekdays)
      d: const WorkTimeSlot(start: '12:00:00', end: '13:00:00'),
  },
);

// 월·금 8시간, 화~목 8.5시간 (휴게 길이가 다름)
UserMe _unevenWorkUser() => makeUserMe(
  workPattern: {
    for (final d in _weekdays)
      d: const WorkTimeSlot(start: '10:00:00', end: '19:00:00'),
  },
  breakTimePattern: {
    for (final d in _weekdays)
      d: WorkTimeSlot(
        start: '15:00:00',
        end: d == 'MONDAY' || d == 'FRIDAY' ? '16:00:00' : '15:30:00',
      ),
  },
);

void main() {
  // 화면이 Firebase Analytics로 이벤트를 남기므로 테스트용으로 대체
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/firebase_analytics'),
          (_) async => null,
        );
  });

  Future<void> pumpScreen(
    WidgetTester tester,
    LeaveUsageType? type, {
    CalendarEventEntity? editEvent,
    LeaveUsageType? cached,
    bool unevenWorkHours = false,
    bool settle = true,
  }) async {
    tester.view.physicalSize = const Size(375, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final repository = FakeLeavePolicyRepository()
      ..policy = Success(makePolicy(leaveUsageType: type));
    final container = ProviderContainer(
      overrides: [
        leavePolicyRepositoryProvider.overrideWithValue(repository),
        userRepositoryProvider.overrideWithValue(
          FakeUserRepository()
            ..me = Success(
              unevenWorkHours ? _unevenWorkUser() : _evenWorkUser(),
            ),
        ),
        holidayRepositoryProvider.overrideWithValue(_NoHolidays()),
        leaveUsageTypeProvider.overrideWith((ref) => cached),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: AddCalendarEventScreen(
            initialDate: DateTime(2026, 3, 3),
            editEvent: editEvent,
          ),
        ),
      ),
    );
    if (settle) await tester.pumpAndSettle();
  }

  // 뱃지가 켜져 있으면 연한 브랜드색 배경
  bool pillOn(WidgetTester tester, String label) {
    final pill = tester.widget<Container>(
      find
          .ancestor(of: find.text(label), matching: find.byType(Container))
          .first,
    );
    return (pill.decoration as BoxDecoration).color == AppColors.brandLight;
  }

  List<String> selectedPills(WidgetTester tester) => [
    for (final label in ['직접 입력', '반반차', '반차', '종일 연차'])
      if (find.text(label).evaluate().isNotEmpty && pillOn(tester, label))
        label,
  ];

  // 시간 pill을 눌러 그대로(초기값) 확인
  Future<void> pickTime(WidgetTester tester, Finder pill) async {
    await tester.tap(pill);
    await tester.pumpAndSettle();
    await tester.tap(find.text('확인'));
    await tester.pumpAndSettle();
  }

  Future<void> tapPill(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  testWidgets('처음엔 직접 입력이 선택돼 있고, 시작일·종료일이 보인다', (tester) async {
    await pumpScreen(tester, LeaveUsageType.halfDay);

    expect(find.text('종일'), findsNothing); // 기존 종일 토글 대신 뱃지
    expect(selectedPills(tester), ['직접 입력']);
    expect(find.text('시작일'), findsOneWidget);
    expect(find.text('종료일'), findsOneWidget);
    // 카드 머리 + 시작일·종료일 pill
    expect(find.text('26.03.03(화)'), findsNWidgets(3));
  });

  testWidgets('반차: 시작시간을 정하면 순 근무 4시간 뒤로(휴게 건너뜀) 종료시간이 따라온다', (tester) async {
    await pumpScreen(tester, LeaveUsageType.halfDay);

    await tapPill(tester, '반차');
    await pickTime(tester, find.text('오전 00시00분').first);

    expect(selectedPills(tester), ['반차']);
    expect(find.text('오전 9시00분'), findsOneWidget);
    expect(find.text('오후 2시00분'), findsOneWidget);
  });

  testWidgets('직접 입력으로 정한 시작시간도 반차를 켜는 순간 종료시간을 맞춘다', (tester) async {
    await pumpScreen(tester, LeaveUsageType.halfDay);

    await pickTime(tester, find.text('오전 00시00분').first);
    expect(find.text('오후 2시00분'), findsNothing); // 직접 입력은 따라오지 않음

    await tapPill(tester, '반차');

    expect(selectedPills(tester), ['반차']);
    expect(find.text('오후 2시00분'), findsOneWidget);
  });

  testWidgets('반차 종료시간을 바꾸면 직접 입력으로 바뀐다', (tester) async {
    await pumpScreen(tester, LeaveUsageType.halfDay);
    await tapPill(tester, '반차');
    await pickTime(tester, find.text('오전 00시00분').first);

    // 그대로 확인하면 반차 유지
    await pickTime(tester, find.text('오후 2시00분'));
    expect(selectedPills(tester), ['반차']);

    // 시(hour) 휠을 한 칸 내려 오후 2시로 바꾼다
    await tester.tap(find.text('오후 2시00분'));
    await tester.pumpAndSettle();
    await tester.drag(
      find.byType(ListWheelScrollView).first,
      const Offset(0, -37),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('확인'));
    await tester.pumpAndSettle();

    expect(find.text('오후 3시00분'), findsOneWidget);
    expect(selectedPills(tester), ['직접 입력']);
  });

  testWidgets('반차를 켠 뒤 날짜를 다시 고르면 직접 입력으로 바뀐다', (tester) async {
    await pumpScreen(tester, LeaveUsageType.halfDay);
    await tapPill(tester, '반차');
    await pickTime(tester, find.text('오전 00시00분').first);

    await tester.tap(find.text('5')); // 3일 → 3~5일
    await tester.pumpAndSettle();

    expect(selectedPills(tester), ['직접 입력']);
    // 입력한 시간은 그대로 둔다
    expect(find.text('오전 9시00분'), findsOneWidget);
    expect(find.text('오후 2시00분'), findsOneWidget);
  });

  testWidgets('이틀 이상 선택하면 반차를 고를 수 없고 직접 입력으로 남는다', (tester) async {
    await pumpScreen(tester, LeaveUsageType.halfDay);
    await tester.tap(find.text('5')); // 3일 → 3~5일
    await tester.pumpAndSettle();

    await tapPill(tester, '반차');

    expect(selectedPills(tester), ['직접 입력']);

    // 다시 하루로 고르면 반차를 고를 수 있다
    await tester.tap(find.text('10'));
    await tester.pumpAndSettle();
    await tapPill(tester, '반차');
    expect(selectedPills(tester), ['반차']);
  });

  testWidgets('켜진 뱃지를 다시 누르면 직접 입력으로 돌아간다', (tester) async {
    await pumpScreen(tester, LeaveUsageType.halfDay);

    await tapPill(tester, '반차');
    await tapPill(tester, '반차');
    expect(selectedPills(tester), ['직접 입력']);

    await tapPill(tester, '종일 연차');
    expect(selectedPills(tester), ['종일 연차']);
    expect(find.text('시작일'), findsNothing); // 종일 연차는 시간 입력 숨김

    await tapPill(tester, '종일 연차');
    expect(selectedPills(tester), ['직접 입력']);
    expect(find.text('시작일'), findsOneWidget);
  });

  testWidgets('앱 시작 때 받아둔 사용 단위로 첫 화면부터 뱃지를 그린다', (tester) async {
    await pumpScreen(
      tester,
      LeaveUsageType.halfDay,
      cached: LeaveUsageType.halfDay,
      settle: false, // 서버 응답 전 첫 프레임
    );

    expect(find.text('반차'), findsOneWidget);
    expect(find.text('종일'), findsNothing);
    await tester.pumpAndSettle();
  });

  testWidgets('받아둔 값이 바뀌었으면 서버 값으로 다시 그린다', (tester) async {
    await pumpScreen(
      tester,
      LeaveUsageType.quarterDay,
      cached: LeaveUsageType.halfDay,
    );

    expect(find.text('반반차'), findsOneWidget);
  });

  group('근무 요일마다 근무시간이 다르면', () {
    testWidgets('반차·반반차가 회색이고, 누르면 안내 후 선택되지 않는다', (tester) async {
      await pumpScreen(
        tester,
        LeaveUsageType.quarterDay,
        unevenWorkHours: true,
      );

      for (final label in ['반반차', '반차']) {
        final text = tester.widget<Text>(find.text(label));
        expect(text.style?.color, AppColors.textGrayCC, reason: label);
      }

      await tapPill(tester, '반차');
      expect(find.text('근무 요일마다 근무시간이 달라 반차·반반차를 사용할 수 없어요'), findsOneWidget);
      expect(selectedPills(tester), ['직접 입력']);
      await tester.pump(const Duration(seconds: 3)); // 토스트 타이머 정리
    });

    testWidgets('직접 입력과 종일 연차는 그대로 쓸 수 있다', (tester) async {
      await pumpScreen(tester, LeaveUsageType.halfDay, unevenWorkHours: true);

      await tapPill(tester, '종일 연차');
      expect(selectedPills(tester), ['종일 연차']);
      await tapPill(tester, '직접 입력');
      expect(selectedPills(tester), ['직접 입력']);
    });

    testWidgets('수정 모드에서도 반차로 열지 않는다', (tester) async {
      await pumpScreen(
        tester,
        LeaveUsageType.halfDay,
        unevenWorkHours: true,
        editEvent: CalendarEventEntity(
          id: 1,
          title: '',
          description: '',
          startDatetime: DateTime(2026, 3, 3, 10),
          endDatetime: DateTime(2026, 3, 3, 14),
          usedLeaveMinutes: 240,
          isAllDay: false,
          isLeaveEvent: true,
        ),
      );
      expect(selectedPills(tester), ['직접 입력']);
    });
  });

  testWidgets('반차 사용자에게는 반반차가 없다', (tester) async {
    await pumpScreen(tester, LeaveUsageType.halfDay);

    expect(find.text('반반차'), findsNothing);
  });

  group('반반차 사용자', () {
    testWidgets('직접 입력 · 반반차 · 반차 · 종일 연차 순서', (tester) async {
      await pumpScreen(tester, LeaveUsageType.quarterDay);

      final xs = [
        for (final label in ['직접 입력', '반반차', '반차', '종일 연차'])
          tester.getCenter(find.text(label)).dx,
      ];
      expect(xs, orderedEquals([...xs]..sort()));
      expect(selectedPills(tester), ['직접 입력']);
      // 4개가 카드 안에 들어간다 (오른쪽 끝 355 이내)
      expect(tester.getRect(find.text('종일 연차')).right, lessThanOrEqualTo(355));
    });

    testWidgets('반반차: 시작시간을 정하면 순 근무 2시간 뒤로 종료시간이 따라온다', (tester) async {
      await pumpScreen(tester, LeaveUsageType.quarterDay);

      await tapPill(tester, '반반차');
      await pickTime(tester, find.text('오전 00시00분').first);

      expect(selectedPills(tester), ['반반차']);
      expect(find.text('오전 9시00분'), findsOneWidget);
      expect(find.text('오전 11시00분'), findsOneWidget);

      // 반차로 바꾸면 같은 시작시간에서 순 근무 4시간 (휴게 12~13시 건너뜀)
      await tapPill(tester, '반차');
      expect(selectedPills(tester), ['반차']);
      expect(find.text('오후 2시00분'), findsOneWidget);
    });

    testWidgets('이틀 이상이면 반반차도 고를 수 없다', (tester) async {
      await pumpScreen(tester, LeaveUsageType.quarterDay);
      await tapPill(tester, '반반차');

      await tester.tap(find.text('5')); // 3일 → 3~5일
      await tester.pumpAndSettle();
      expect(selectedPills(tester), ['직접 입력']);

      await tapPill(tester, '반반차');
      expect(selectedPills(tester), ['직접 입력']);
    });
  });

  group('일정 수정: 저장된 길이에 맞는 뱃지로 연다', () {
    CalendarEventEntity event(int startHour, int endHour) =>
        CalendarEventEntity(
          id: 1,
          title: '',
          description: '',
          startDatetime: DateTime(2026, 3, 3, startHour),
          endDatetime: DateTime(2026, 3, 3, endHour),
          usedLeaveMinutes: (endHour - startHour) * 60,
          isAllDay: false,
          isLeaveEvent: true,
        );

    testWidgets('반반차 길이(9~11시) 일정 → 반반차 사용자는 반반차', (tester) async {
      await pumpScreen(
        tester,
        LeaveUsageType.quarterDay,
        editEvent: event(9, 11),
      );
      expect(selectedPills(tester), ['반반차']);
    });

    testWidgets('반반차 길이 일정 → 반차 사용자는 직접 입력', (tester) async {
      await pumpScreen(tester, LeaveUsageType.halfDay, editEvent: event(9, 11));
      expect(selectedPills(tester), ['직접 입력']);
    });

    testWidgets('반차 길이(9~14시, 휴게 포함) 일정 → 반차', (tester) async {
      await pumpScreen(tester, LeaveUsageType.halfDay, editEvent: event(9, 14));
      expect(selectedPills(tester), ['반차']);
    });
  });

  testWidgets('시간단위 사용자는 반반차 사용자와 같은 뱃지', (tester) async {
    await pumpScreen(tester, LeaveUsageType.hourly);

    expect(find.text('종일'), findsNothing);
    for (final label in ['직접 입력', '반반차', '반차', '종일 연차']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(selectedPills(tester), ['직접 입력']);
  });

  testWidgets('1일단위·미설정 사용자는 기존 종일 토글 그대로', (tester) async {
    for (final type in [LeaveUsageType.fullDay, null]) {
      await pumpScreen(tester, type);

      expect(find.text('종일'), findsOneWidget, reason: '$type');
      expect(find.text('종일 연차'), findsNothing, reason: '$type');
    }
  });
}
