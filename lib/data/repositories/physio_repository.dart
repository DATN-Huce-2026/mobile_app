import '../models/app_notification.dart';
import '../models/feedback.dart';
import '../models/paging.dart';
import '../models/patient.dart';
import '../models/plan.dart';
import '../models/session.dart';

/// Giao diện truy cập backend. Có 2 bản: mock (chạy offline) và REST.
abstract class PhysioRepository {
  Future<AuthSession> login(String phone, String password);
  Future<void> logout();
  Future<Patient> getMe();

  /// Tải ảnh đại diện lên, trả về thông tin bệnh nhân đã cập nhật.
  Future<Patient> uploadAvatar(String filePath);
  Future<Patient> deleteAvatar();

  Future<HealthProfile> getHealthProfile();
  Future<HealthProfile> updateHealthProfile(HealthProfile profile);

  /// Lộ trình đang áp dụng, null nếu bác sĩ chưa kê đơn.
  Future<TreatmentPlan?> getActivePlan();

  /// Danh sách buổi tập mới nhất trước, lấy [pageSize] buổi cũ hơn [cursor]
  /// (null = trang đầu). Item ở dạng rút gọn, không có chi tiết từng rep;
  /// xem chi tiết bằng [getSession].
  Future<PagedResult<SessionResult>> getSessions(
    SessionQuery query, {
    String? cursor,
    int pageSize = 20,
  });

  /// Chi tiết đầy đủ một buổi tập.
  Future<SessionResult> getSession(String id);

  /// Thống kê tổng hợp + số liệu gộp theo [bucket] trong khoảng [query].
  Future<ProgressSummary> getProgressSummary(SessionQuery query, {StatBucket bucket});

  /// Các tháng có buổi tập kèm số buổi, mới nhất trước (để nhảy tới tháng cũ).
  Future<List<MonthCount>> getSessionMonths({String? exerciseId});

  /// Gửi kết quả buổi tập + chuỗi khung xương; server trả về kèm đánh giá AI.
  Future<SessionResult> submitSession(SessionResult session, PoseRecording? recording);

  /// Trung tâm thông báo: mới nhất trước, phân trang theo con trỏ.
  Future<PagedResult<AppNotification>> getNotifications({
    String? cursor,
    int pageSize = 20,
    bool unreadOnly = false,
  });

  /// Chỉ trả một con số cho huy hiệu chuông, không tải danh sách.
  Future<int> getUnreadNotificationCount();
  Future<void> markNotificationRead(String id);
  Future<void> markAllNotificationsRead();

  Future<List<DoctorFeedback>> getFeedback();
  Future<void> markFeedbackRead(String id);
}

class ApiException implements Exception {
  ApiException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}
