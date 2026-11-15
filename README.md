# PhysioCare – Mobile App (bệnh nhân)

App Flutter cho bệnh nhân tập vật lý trị liệu tại nhà, có camera AI theo dõi động tác.
Hiện chạy bằng **dữ liệu mẫu (mock)**, chưa nối backend.

## Chạy

```bash
flutter pub get
flutter run                      # mock, tài khoản demo 0912345678 / 123456
flutter test                     # unit test engine đếm rep
```

Nối backend thật (khi có):

```bash
flutter run --dart-define=USE_MOCK=false --dart-define=API_BASE_URL=http://10.0.2.2:8000/api
```

> **Windows:** Gradle không build được khi đường dẫn có ký tự như `Đ` (`D:\ĐTTN\...`).
> Build Android từ một đường dẫn chỉ có ký tự ASCII, ví dụ `subst X: D:\ĐTTN` rồi
> `cd X:\mobile_app`.

Camera AI cần thiết bị thật (Android 7.0+/iOS 15.5+); emulator thường không có camera phù hợp.

## Chức năng theo đặc tả

| Đặc tả | Màn hình / file |
|---|---|
| Đăng nhập bằng SĐT | `features/auth/login_screen.dart` |
| Khai báo sức khỏe, tiền sử chấn thương | `features/profile/health_profile_screen.dart` |
| Danh sách bài tập được giao, lịch tập | `features/home/home_screen.dart`, `features/exercises/schedule_screen.dart` |
| Chi tiết bài: video mẫu, mô tả, set/rep/giữ | `features/exercises/exercise_detail_screen.dart` |
| Nhắc lịch tập hằng ngày | `services/notification_service.dart` (Hồ sơ → Cài đặt) |
| Hướng dẫn đặt camera + cân chỉnh tự động | `training/camera_setup_sheet.dart`, `training/engine/calibration.dart` |
| Khung xương overlay realtime | `training/pose/pose_painter.dart` (ML Kit Pose, chạy trên máy) |
| Đếm rep tự động theo biên độ | `training/engine/rep_counter.dart` |
| Cảnh báo lỗi: khớp đỏ + giọng nói | `training/engine/motion_analyzer.dart`, `services/tts_service.dart` |
| Dừng khẩn cấp, ghi nhận thời điểm đau | `training/pain_stop_sheet.dart`, `TrainingSession.recordPain` |
| Kết quả buổi tập (điểm, rep, lỗi) | `features/history/session_result_screen.dart` |
| Lịch sử + biểu đồ tiến bộ | `features/history/history_screen.dart` |
| Nhận xét / điều chỉnh đơn của bác sĩ | `features/feedback/feedback_screen.dart` |
| Đồng ý lưu video (consent) | Hồ sơ → Quyền riêng tư |
| Hiệu năng 15–30 FPS, giảm nóng máy | camera 480p, model `base`, bỏ frame khi đang xử lý, ~5 FPS lúc nghỉ, hiển thị FPS |

## Cấu trúc

```
lib/
  core/        config, theme, router (go_router), providers (Riverpod)
  data/        models, repositories (mock + REST), mock/mock_data.dart
  features/    auth, home, exercises, training, history, feedback, profile
  services/    thông báo, giọng nói
  shared/      widget dùng chung
```

## Cấu hình bài tập (do bác sĩ thiết lập trên web admin)

Mỗi bài có `MotionConfig`:

- `primary`: góc dùng để đếm rep, ví dụ `rightHip–rightShoulder–rightElbow` (dùng tên landmark của ML Kit).
- `start_angle` / `target_angle`: tư thế nghỉ và biên độ cần đạt. Rep được tính khi đạt ≥ 92% biên độ, giữ đủ `hold_seconds` rồi trở về.
- `form_rules`: ràng buộc tư thế `[min, max]`, sai thì tô đỏ khớp và đọc `message`. Nếu không có `c`, rule đo góc của đoạn a→b so với phương thẳng đứng (dùng để kiểm tra độ nghiêng thân).
- `camera_view`: `front` hoặc `side`.

Điểm buổi tập = 60% × tỉ lệ rep hoàn thành + 40% × tỉ lệ rep đúng tư thế.
