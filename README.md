# PhysioCare – Mobile App (bệnh nhân)

App Flutter cho bệnh nhân tập vật lý trị liệu tại nhà, nối với `backend_api` (FastAPI) và model AI v11.
App **chỉ làm những gì backend đang có**, không dùng dữ liệu mẫu hay dữ liệu viết cứng.

- Hợp đồng API đang dùng: [docs/MOBILE_API.md](docs/MOBILE_API.md) (bản sao tài liệu của backend).
- API đề xuất bổ sung (lộ trình, hồ sơ sức khỏe, báo cáo đau, thông báo...): [docs/API_CONTRACT.md](docs/API_CONTRACT.md).

## Chức năng

| Chức năng | API backend |
|---|---|
| Đăng nhập bằng tài khoản bác sĩ cấp (SĐT / tên đăng nhập + mật khẩu), đăng xuất | `POST /api/auth/login`, `GET /api/auth/me` |
| Màn chờ báo rõ máy chủ tắt hay máy chủ lỗi | `GET /health` |
| Danh sách, chi tiết bài tập (mã AI, mô tả, link hướng dẫn) | `GET /api/exercises`, `GET /api/exercises/{id}` |
| **Tập với camera AI**: nhận diện khung xương trên máy, bấm Bắt đầu / Xong cho từng lần tập, AI chấm ngay, dừng khẩn cấp | `POST /api/sessions`, `POST /api/sessions/{id}/attempts`, `POST /api/sessions/{id}/complete` |
| **Quay video gửi chấm** (3–60 giây, ≤ 100 MB), màn kết quả tự chờ server chấm xong | `POST /api/sessions/video`, `GET /api/sessions/{id}` |
| Lịch sử buổi tập (tải dần khi cuộn, lọc theo bài, hình thức, trạng thái) | `GET /api/sessions/me` |
| Kết quả buổi tập: điểm, số lần đạt, AI chấm từng lần (lỗi, bộ phận, mức độ), nhận xét của bác sĩ | `GET /api/sessions/{id}` |
| Xem lại video đã gửi (link MinIO ký sẵn, hết hạn sau 15 phút) | `GET /api/sessions/{id}/video-url` |
| Giao diện sáng/tối (lưu trên máy) | (không cần backend) |

Chưa làm vì backend chưa có API: lộ trình / kê đơn, đếm rep tự động theo cấu hình góc, hồ sơ sức khỏe,
ảnh đại diện, báo cáo đau, thống kê / biểu đồ, thông báo / nhắc lịch tập, hướng dẫn bằng giọng nói,
đổi mật khẩu. Code các phần này còn trong
lịch sử git (commit `605ef74`, `e20d0cf`) để bổ sung lại khi backend có API.

## Chạy

### 1. Database (Docker)

```powershell
cd D:\ĐTTN\backend_api\src\docker
docker compose up -d          # PostgreSQL :5433, Adminer :8081, MinIO :9000 (console :9001)
```

### 2. Backend

Virtualenv đặt ở đường dẫn **không dấu** `D:\venvs\physio_backend`, vì MediaPipe không mở được
file model khi thư mục thư viện có ký tự như `Đ`.

```powershell
# Cài lần đầu
py -3.10 -m venv D:\venvs\physio_backend
$env:PYTHONUTF8 = "1"   # bắt buộc: đường dẫn repo AI có chữ "Đ"
D:\venvs\physio_backend\Scripts\python.exe -m pip install -r D:\ĐTTN\backend_api\requirements.txt
D:\venvs\physio_backend\Scripts\python.exe -m pip install -e "D:\ĐTTN\physiotherapy_multi_task_learning[inference]"

# Mỗi lần chạy
cd D:\ĐTTN\backend_api
$env:PYTHONUTF8 = "1"   # thiếu biến này Python trong venv không khởi động được
D:\venvs\physio_backend\Scripts\python.exe -m uvicorn app.main:app --app-dir src --host 0.0.0.0 --port 8001
```

- `backend_api/.env` lấy từ file nhóm cung cấp; `AI_MODEL_PATH` trỏ tới
  `D:/ĐTTN/physiotherapy_multi_task_learning/artifacts/Model v11/best_model.pt`.
- Video lưu trên MinIO (`STORAGE_BACKEND=s3`). Để app trên emulator mở được link xem lại video,
  đặt `S3_PUBLIC_ENDPOINT_URL=http://10.0.2.2:9000` (điện thoại thật: `http://<IP LAN>:9000`).
- `src/docker/.env` cần thêm `MINIO_ROOT_USER`, `MINIO_ROOT_PASSWORD`, `MINIO_API_PORT`, `MINIO_CONSOLE_PORT`
  (xem `.env.example`), thiếu thì `docker compose up` báo lỗi cho mọi container.
- Lần đầu chạy, backend tự tạo admin (theo `.env`) và 2 bài **ELK**, **RTK**.
- Tài khoản bệnh nhân do admin tạo (`POST /api/users` hoặc admin web). Đặt **username = số điện
  thoại** để bệnh nhân đăng nhập bằng SĐT.

### 3. App

```powershell
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8001
```

- Emulator Android: `http://10.0.2.2:8001` (mặc định). Điện thoại thật cùng Wi-Fi: `http://<IP máy chạy backend>:8001`.
- Backend dev chạy `http://`, nên `AndroidManifest.xml` đang bật `usesCleartextTraffic`. Bỏ đi khi backend có HTTPS.

> **Windows:** Gradle không build được khi đường dẫn có ký tự như `Đ` (`D:\ĐTTN\...`).
> Build Android từ đường dẫn ASCII, ví dụ `subst X: D:\ĐTTN` rồi `cd X:\mobile_app`.

## Kiểm thử

```bash
flutter test                                   # không cần backend (API giả lập trong test)
BACKEND_URL=http://127.0.0.1:8001 flutter test test/backend_integration_test.dart   # với backend thật
```

- `test/physio_api_test.dart`: app gửi đúng request và đọc đúng JSON backend (đăng nhập, phân trang, chi tiết buổi tập, gửi lần tập).
- `test/ai_capture_test.dart`: quy đổi khung xương, cắt lần tập, luồng Bắt đầu / Xong.
- `test/backend_integration_test.dart`: toạ độ pixel kiểu ML Kit → quy đổi → gửi backend → model AI chấm.

## Luồng chấm AI khi tập với camera

1. Hết đếm ngược: app mở buổi tập trên server (`POST /api/sessions`).
2. Camera + ML Kit nhận diện 33 điểm khung xương ngay trên điện thoại; app vẽ khung xương và kiểm tra
   đã thấy đủ 14 khớp model cần (vai, khuỷu, cổ tay, hông, gối, cổ chân, mũi chân).
3. Mỗi lần tập (bấm **Bắt đầu** → động tác → **Xong**) được cắt từ bộ đệm khung xương, thêm khoảng
   đứng yên trước và sau, tối thiểu 3 giây, quy đổi sang dạng `poseWorldLandmarks` của MediaPipe rồi
   gửi `POST /api/sessions/{id}/attempts`. Kết quả AI hiện ngay trên màn hình.
4. Kết thúc: `POST /api/sessions/{id}/complete` → màn kết quả.

**Quy đổi toạ độ** (`features/training/engine/ai_capture.dart`): ML Kit trả toạ độ pixel; app đặt
gốc ở giữa hông và chia theo chiều dài thân (≈ 0,5 m) để ra đơn vị gần mét. Model v11 dùng 12 góc khớp
3D (không phụ thuộc tỉ lệ), nên chỉ cần đúng gốc, chiều trục và tỉ lệ đồng đều. Ảnh đưa vào ML Kit là
ảnh gốc, không lật gương (chỉ lật phần hiển thị).

## Cấu trúc

```
lib/
  core/        config, theme, router (go_router), providers (Riverpod), lưu token
  data/        physio_api.dart (gọi backend), models (user, exercise, session)
  features/    auth, home, exercises, training, history, profile
  shared/      widget dùng chung
```
