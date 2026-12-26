import '../../data/network/network_error.dart';
import '../core/result.dart';
import '../entities/leave_policy.dart';
import '../entities/leave_policy_request.dart';

abstract interface class LeavePolicyRepository {
  Future<Result<LeavePolicy, NetworkError>> fetch();
  Future<Result<void, NetworkError>> submit(LeavePolicyRequest request);
  Future<Result<void, NetworkError>> delete();
  Future<Result<void, NetworkError>> update(LeavePolicyRequest request);
}
