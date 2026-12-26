/// 최소 연차 사용 단위 (API 필드: leaveUsageType)
enum LeaveUsageType {
  fullDay('FULL_DAY'), // 1일 단위
  halfDay('HALF_DAY'), // 반차: 4시간(0.5일)
  quarterDay('QUARTER_DAY'), // 반반차: 2시간(0.25일)
  hourly('HOURLY'); // 시간 단위

  const LeaveUsageType(this.apiValue);

  final String apiValue;

  /// 서버 값 → enum. 값이 없거나 모르는 값이면 null
  static LeaveUsageType? fromApi(String? value) {
    for (final type in values) {
      if (type.apiValue == value) return type;
    }
    return null;
  }
}
