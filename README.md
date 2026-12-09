# PhysioCare – Mobile App (bệnh nhân)

App Flutter cho bệnh nhân tập vật lý trị liệu tại nhà, nối với `backend_api` (FastAPI) và model AI v12.1.
App **chỉ làm những gì backend đang có**, không dùng dữ liệu mẫu hay dữ liệu viết cứng.

- Hợp đồng API đang dùng: [docs/MOBILE_API.md](docs/MOBILE_API.md) và [docs/CARE_API.md](docs/CARE_API.md)
  (bản sao tài liệu của backend).
- Thay đổi cần làm theo model v15 và refresh token: [docs/MOBILE_CHANGES_MODEL_V15.md](docs/MOBILE_CHANGES_MODEL_V15.md)
- API đề xuất bổ sung (báo cáo đau, thông báo, đổi mật khẩu...): [docs/API_CONTRACT.md](docs/API_CONTRACT.md).
  Phần lộ trình và hồ sơ trong đó backend đã làm theo cách riêng (phác đồ, hồ sơ bệnh án), xem `CARE_API.md`.

## Chức năng

| Chức năng | API backend |
|---|---|
| Đăng nhập bằng tài khoản bác sĩ cấp (SĐT / tên đăng nhập + mật khẩu), tự làm mới phiên khi hết hạn, đăng xuất | `POST /api/auth/login`, `POST /api/auth/refresh`, `POST /api/auth/logout`, `GET /api/auth/me` |
| Màn chờ báo rõ máy chủ tắt hay máy chủ lỗi | `GET /health` |
| **Kế hoạch hôm nay**: bài bác sĩ giao, số lần hợp lệ / chỉ tiêu, trạng thái chưa tập / đang tập / hoàn thành | `GET /api/prescriptions/me/today` |
| Tập theo phác đồ: buổi tập gắn `prescription_id`, chấm theo ngưỡng điểm của bác sĩ, được cộng vào kế hoạch ngày | `POST /api/sessions`, `POST /api/sessions/video` |
| Phác đồ của tôi: khối lượng, lịch theo thứ, thời gian áp dụng, lời dặn | `GET /api/patients/{id}/prescriptions` |
| Hồ sơ bệnh án: bác sĩ phụ trách, chẩn đoán, tiền sử, mục tiêu, lưu ý an toàn | `GET /api/patients/{id}/profile` |
| **Tiến độ** (7 / 30 / 90 ngày): tuân thủ phác đồ, điểm trung bình, tỉ lệ đúng, điểm theo ngày, lỗi theo bộ phận / mức độ / loại | `GET /api/patients/{id}/report` |
| Danh sách, chi tiết bài tập (mô tả, ảnh / video hướng dẫn, lỗi hay gặp); luyện tập tự do không cần phác đồ | `GET /api/exercises`, `GET /api/exercises/{id}`, `GET /api/exercises/{id}/media/{kind}` |
| **Tập với camera AI**: nhận diện khung xương trên máy, bấm Bắt đầu / Xong cho từng lần tập, AI chấm ngay, dừng khẩn cấp | `POST /api/sessions`, `POST /api/sessions/{id}/attempts`, `POST /api/sessions/{id}/complete` |
| **Quay video gửi chấm** (nhiều lần tập trong một video, tối đa 5 phút, ≤ 100 MB), màn kết quả tự chờ server chấm xong | `POST /api/sessions/video`, `GET /api/sessions/{id}` |
| Lịch sử buổi tập (tải dần khi cuộn, lọc theo bài, hình thức, trạng thái) | `GET /api/sessions/me` |
| Kết quả buổi tập: điểm, số lần đạt, AI chấm từng lần (lỗi, bộ phận, mức độ), nhận xét của bác sĩ | `GET /api/sessions/{id}` |
| Xem lại video đã gửi (link MinIO ký sẵn, hết hạn sau 15 phút) | `GET /api/sessions/{id}/video-url` |
| Giao diện sáng/tối (lưu trên máy) | (không cần backend) |

Chưa làm vì backend chưa có API: đếm rep tự động theo cấu hình góc, ảnh đại diện, báo cáo đau,
thông báo / nhắc lịch tập, hướng dẫn bằng giọng nói, đổi mật khẩu. Code một số phần này còn trong
lịch sử git (commit `605ef74`, `e20d0cf`) để bổ sung lại khi backend có API.

## Chạy

Backend dùng một file `backend_api/.env` (tạo từ `.env.example`, đã được `.gitignore` bỏ qua) cho cả
FastAPI lẫn Docker Compose. Xem thêm `backend_api/docker/README.md`.

### 1. Database + MinIO (Docker)

```powershell
cd D:\ĐTTN\backend_api
docker compose --env-file .env -f docker/docker-compose.yml up -d db adminer minio
# PostgreSQL :5433, Adminer :ADMINER_PORT (máy này dùng 8081 vì 8080 bận), MinIO :9000 (console :9001)
```

### 2. Backend

Cần **Python 3.11** (code dùng `datetime.UTC`). Virtualenv đặt ở đường dẫn **không dấu**
`D:\venvs\physio_backend311`, vì MediaPipe không mở được file model khi thư mục thư viện có ký tự như `Đ`.

```powershell
# Cài lần đầu
py -3.11 -m venv D:\venvs\physio_backend311
$env:PYTHONUTF8 = "1"   # bắt buộc: đường dẫn repo có chữ "Đ"
$py = "D:\venvs\physio_backend311\Scripts\python.exe"
# requirements.txt ghim mediapipe==0.10.14 (qua rehab-mtl) nhưng PyPI đã gỡ bản này,
# nên cài rehab-mtl không kèm phụ thuộc rồi dùng mediapipe 0.10.21 (vẫn có mp.solutions.pose)
Get-Content D:\ĐTTN\backend_api\requirements.txt | Select-String -NotMatch rehab-mtl | Set-Content $env:TEMP\req.txt
& $py -m pip install -r $env:TEMP\req.txt
& $py -m pip install --no-deps "rehab-mtl @ git+https://github.com/DATN-Huce-2026/physiotherapy_multi_task_learning.git@model-v12.1"
& $py -m pip install "torch>=2.2" "scipy>=1.10" mediapipe==0.10.21 "numpy<2" tzdata   # tzdata: Windows thiếu múi giờ
# Model khớp tag rehab-mtl, đặt ở backend_api/artifacts/production/ (git bỏ qua)
curl.exe -fL -o D:\ĐTTN\backend_api\artifacts\production\best_model.pt `
  https://github.com/DATN-Huce-2026/physiotherapy_multi_task_learning/releases/download/model-v12.1/best_model.pt

# Tạo bảng + dữ liệu mặc định (admin, 8 bài tập). Chạy lại sau mỗi lần pull có migration mới.
cd D:\ĐTTN\backend_api
D:\venvs\physio_backend311\Scripts\alembic.exe upgrade head
$env:PYTHONPATH = "src"; & $py -m app.db.seed; Remove-Item Env:PYTHONPATH

# Mỗi lần chạy
cd D:\ĐTTN\backend_api
$env:PYTHONUTF8 = "1"
D:\venvs\physio_backend311\Scripts\python.exe -m uvicorn app.main:app --app-dir src --host 0.0.0.0 --port 8001
```

- `.env`: `AI_MODEL_PATH=artifacts/production/best_model.pt`, `STORAGE_BACKEND=s3`.
- Để app trên emulator mở được link xem lại video, đặt `S3_PUBLIC_ENDPOINT_URL=http://10.0.2.2:9000`
  (điện thoại thật: `http://<IP LAN>:9000`).
- Tài khoản: admin tạo bác sĩ, bác sĩ tạo bệnh nhân (tự gán cho mình), ghi hồ sơ và giao phác đồ
  (`docs/CARE_API.md`). Đặt **username = số điện thoại** để bệnh nhân đăng nhập bằng SĐT.
  App chỉ cho tài khoản `patient` đăng nhập.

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

- `test/physio_api_test.dart`: app gửi đúng request và đọc đúng JSON backend (đăng nhập, phân trang, chi tiết buổi tập, gửi lần tập, hồ sơ, phác đồ, kế hoạch ngày, báo cáo).
- `test/ai_capture_test.dart`: quy đổi khung xương, cắt lần tập, luồng Bắt đầu / Xong.
- `test/backend_integration_test.dart`: toạ độ pixel kiểu ML Kit → quy đổi → gửi backend → model AI chấm;
  tập theo phác đồ ELK có lịch hôm nay → kế hoạch ngày cộng lần hợp lệ. **Mỗi lần chạy tạo buổi tập thật.**

## Luồng chấm AI khi tập với camera

1. Hết đếm ngược: app mở buổi tập trên server (`POST /api/sessions`, gửi `prescription_id` nếu mở từ
   kế hoạch hôm nay). Backend từ chối (phác đồ không có lịch hôm nay...) thì app báo lý do và thoát.
2. Camera + ML Kit nhận diện 33 điểm khung xương ngay trên điện thoại; app vẽ khung xương và kiểm tra
   đã thấy đủ 14 khớp model cần (vai, khuỷu, cổ tay, hông, gối, cổ chân, mũi chân).
3. Mỗi lần tập (bấm **Bắt đầu** → động tác → **Xong**) được cắt từ bộ đệm khung xương, thêm khoảng
   đứng yên trước và sau, tối thiểu 3 giây, quy đổi sang dạng `poseWorldLandmarks` của MediaPipe rồi
   gửi `POST /api/sessions/{id}/attempts`. Kết quả AI hiện ngay trên màn hình.
4. Kết thúc: `POST /api/sessions/{id}/complete` → màn kết quả.

**Quy đổi toạ độ** (`features/training/engine/ai_capture.dart`): ML Kit trả toạ độ pixel; app đặt
gốc ở giữa hông và chia theo chiều dài thân (≈ 0,5 m) để ra đơn vị gần mét. Model dùng các góc khớp
3D (không phụ thuộc tỉ lệ), nên chỉ cần đúng gốc, chiều trục và tỉ lệ đồng đều. Ảnh đưa vào ML Kit là
ảnh gốc, không lật gương (chỉ lật phần hiển thị).

## Cấu trúc

```
lib/
  core/        config, theme, router (go_router), providers (Riverpod), lưu token
  data/        physio_api.dart (gọi backend), models (user, exercise, session, care)
  features/    auth, home (kế hoạch hôm nay), exercises, training, history, progress, profile (hồ sơ, phác đồ)
  shared/      widget dùng chung
```
