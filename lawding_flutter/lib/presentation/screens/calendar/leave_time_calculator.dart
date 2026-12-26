import '../../../domain/entities/holiday.dart';
import '../../../domain/entities/leave_policy_request.dart';

/// 일정 등록 화면의 연차 차감 시간 계산 로직.
/// 상태에 의존하지 않는 순수 클래스이므로 단위 테스트가 가능합니다.
class LeaveTimeCalculator {
  final Map<String, WorkTimeSlot> workPattern;
  final Map<String, WorkTimeSlot> breakTimePattern;
  final List<Holiday> holidays;

  const LeaveTimeCalculator({
    required this.workPattern,
    required this.breakTimePattern,
    this.holidays = const [],
  });

  static const _weekdayNames = {
    1: 'MONDAY',
    2: 'TUESDAY',
    3: 'WEDNESDAY',
    4: 'THURSDAY',
    5: 'FRIDAY',
    6: 'SATURDAY',
    7: 'SUNDAY',
  };

  static int parseTimeStr(String t) {
    final p = t.split(':');
    return int.parse(p[0]) * 60 + int.parse(p[1]);
  }

  static bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  bool isHolidayDate(DateTime date) =>
      holidays.any((h) => _isSameDay(h.date, date));

  /// 요일의 순 근무시간(분) = 근무시간 - 휴게시간
  int _netWorkMinutes(String dayName) {
    final work = workPattern[dayName]!;
    final workMin = parseTimeStr(work.end) - parseTimeStr(work.start);
    final breakSlot = breakTimePattern[dayName];
    final breakMin = breakSlot == null
        ? 0
        : parseTimeStr(breakSlot.end) - parseTimeStr(breakSlot.start);
    return (workMin - breakMin).clamp(0, 1440);
  }

  /// 모든 근무일의 순 근무시간(휴게 제외)이 같으면 그 값, 다르거나 근무일이 없으면 null.
  /// 반차·반반차는 이 값이 있을 때만 쓸 수 있다.
  int? get uniformDailyWorkMinutes {
    final values = workPattern.keys.map(_netWorkMinutes).toSet();
    return values.length == 1 ? values.first : null;
  }

  /// 반차([divisor] 2)·반반차([divisor] 4)의 종료 시각(분).
  /// 길이는 순 근무시간 ÷ [divisor]이고, 그 사이 휴게시간은 세지 않고 건너뛴다.
  /// 근무일마다 순 근무시간이 다르면 null (반차·반반차 불가).
  /// 근무일이 아닌 날은 휴게 없이 계산하고, 같은 날 23:59를 넘지 않는다.
  int? presetEndMin(
    DateTime date, {
    required int startMin,
    required int divisor,
  }) {
    final net = uniformDailyWorkMinutes;
    if (net == null) return null;

    var remaining = (net / divisor).round();
    var t = startMin;
    final dayName = _weekdayNames[date.weekday]!;
    final breakSlot = workPattern.containsKey(dayName)
        ? breakTimePattern[dayName]
        : null;
    if (breakSlot != null) {
      final bStart = parseTimeStr(breakSlot.start);
      final bEnd = parseTimeStr(breakSlot.end);
      if (t >= bStart && t < bEnd) {
        t = bEnd; // 휴게 중에 시작하면 휴게가 끝난 뒤부터
      } else if (t < bStart && t + remaining > bStart) {
        remaining -= bStart - t; // 휴게 전까지 쓰고
        t = bEnd; // 휴게는 건너뛴다
      }
    }
    return (t + remaining).clamp(0, 1439);
  }

  /// 단일 날짜의 연차 차감 시간(분). 해당 요일의 근무시간·휴게시간 기준이며,
  /// 종일이면 그 요일 근무시간 전체(휴게 제외)를 차감한다.
  /// [inputStartMin] / [inputEndMin]: 분 단위 시작·종료 시각 (다일 이벤트 위치에 따라 호출자가 조정).
  int calcUsedMinutesForDate(
    DateTime date, {
    required int inputStartMin,
    required int inputEndMin,
    required bool isAllDay,
  }) {
    if (isHolidayDate(date)) return 0;

    final dayName = _weekdayNames[date.weekday]!;
    final workSlot = workPattern[dayName];
    if (workSlot == null) return 0;

    final workStart = parseTimeStr(workSlot.start);
    final workEnd = parseTimeStr(workSlot.end);

    final effStart = isAllDay || inputStartMin < workStart ? workStart : inputStartMin;
    final effEnd = isAllDay || inputEndMin > workEnd ? workEnd : inputEndMin;
    if (effStart >= effEnd) return 0;

    int breakDed = 0;
    final breakSlot = breakTimePattern[dayName];
    if (breakSlot != null) {
      final bStart = parseTimeStr(breakSlot.start);
      final bEnd = parseTimeStr(breakSlot.end);
      final oStart = effStart > bStart ? effStart : bStart;
      final oEnd = effEnd < bEnd ? effEnd : bEnd;
      if (oEnd > oStart) breakDed = oEnd - oStart;
    }

    return effEnd - effStart - breakDed;
  }

  /// 날짜 목록 전체의 합산 연차 차감 시간(분).
  /// 다일 이벤트: 첫날=startMin~workEnd, 중간=하루 전체, 마지막날=workStart~endMin
  int calcTotalUsedMinutes(
    List<DateTime> dates, {
    required int startMin,
    required int endMin,
    required bool isAllDay,
  }) {
    if (dates.isEmpty) return 0;
    if (dates.length == 1) {
      return calcUsedMinutesForDate(
        dates.first,
        inputStartMin: startMin,
        inputEndMin: endMin,
        isAllDay: isAllDay,
      );
    }
    int total = 0;
    for (int i = 0; i < dates.length; i++) {
      if (i == 0) {
        total += calcUsedMinutesForDate(
          dates[i],
          inputStartMin: startMin,
          inputEndMin: 24 * 60,
          isAllDay: isAllDay,
        );
      } else if (i == dates.length - 1) {
        total += calcUsedMinutesForDate(
          dates[i],
          inputStartMin: 0,
          inputEndMin: endMin,
          isAllDay: isAllDay,
        );
      } else {
        total += calcUsedMinutesForDate(
          dates[i],
          inputStartMin: 0,
          inputEndMin: 24 * 60,
          isAllDay: isAllDay,
        );
      }
    }
    return total;
  }

  /// 근로일이지만 입력 시간과 전혀 겹치지 않는 날이 있으면 true.
  /// 다일 이벤트: 첫날=startMin 기준, 중간날=항상 겹침, 마지막날=endMin 기준.
  bool hasWorkDayWithNoOverlap(
    List<DateTime> dates, {
    required int startMin,
    required int endMin,
  }) {
    for (int i = 0; i < dates.length; i++) {
      final d = dates[i];
      if (isHolidayDate(d)) continue;
      final workSlot = workPattern[_weekdayNames[d.weekday]!];
      if (workSlot == null) continue;
      final workStart = parseTimeStr(workSlot.start);
      final workEnd = parseTimeStr(workSlot.end);
      final isFirst = i == 0;
      final isLast = i == dates.length - 1;
      final inputStart = isFirst ? startMin : workStart;
      final inputEnd = isLast ? endMin : workEnd;
      final effStart = inputStart > workStart ? inputStart : workStart;
      final effEnd = inputEnd < workEnd ? inputEnd : workEnd;
      if (effStart >= effEnd) return true;
    }
    return false;
  }

  /// 첫날 시작·마지막날 종료 시각이 근무 시간 외에 걸치면 true.
  bool hasOutsideWorkHours(
    List<DateTime> dates, {
    required int startMin,
    required int endMin,
  }) {
    for (int i = 0; i < dates.length; i++) {
      final d = dates[i];
      if (isHolidayDate(d)) continue;
      final workSlot = workPattern[_weekdayNames[d.weekday]!];
      if (workSlot == null) continue;
      final workStart = parseTimeStr(workSlot.start);
      final workEnd = parseTimeStr(workSlot.end);
      final isFirst = i == 0;
      final isLast = i == dates.length - 1;
      if (isFirst && startMin < workStart) return true;
      if (isLast && endMin > workEnd) return true;
    }
    return false;
  }
}
