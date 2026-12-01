# Đề xuất API bổ sung cho Mobile App — Physio Rehab AI

Tài liệu này liệt kê các API **mobile app (bệnh nhân) đang cần nhưng `backend_api` chưa có**, kèm JSON
cụ thể. Các API hiện có giữ nguyên như [MOBILE_API.md](MOBILE_API.md).

- Quy ước giữ như backend hiện tại: tiền tố `/api`, JSON `snake_case`, `Authorization: Bearer <token>`,
  lỗi `{"detail": "..."}`, thời gian ISO 8601 có múi giờ (UTC), ngày `YYYY-MM-DD`.
- Tên trường đã khớp với model của mobile app (`lib/data/models/*.dart`). Làm đúng tên trường thì
  mobile chỉ cần đổi lớp gọi API, không phải sửa giao diện.
- Ký hiệu: 🔴 bắt buộc theo đặc tả · 🟠 cần để app chạy đúng nghiệp vụ · 🟢 nên có.

---

## 0. Tóm tắt ưu tiên

| # | Nhóm | Vì sao | Mục |
|---|---|---|---|
| 1 | 🔴 Báo cáo dừng do đau | Đặc tả yêu cầu báo cho bác sĩ; hiện chỉ lưu trên điện thoại | §3 |
| 2 | 🔴 Kê đơn / lộ trình + liều tập | Bác sĩ chưa giao được bài, set, rep, lịch | §2 |
| 3 | 🔴 Cấu hình biên độ khớp của bài tập | App cần để đếm rep và bắt lỗi tư thế; hiện viết cứng trong app | §2.1 |
| 4 | 🔴 Vai trò bác sĩ + phân quyền theo bệnh nhân | Đặc tả: bác sĩ chỉ xem bệnh nhân mình phụ trách | §1.1 |
| 5 | 🟠 Hồ sơ bệnh nhân, SĐT, hồ sơ sức khỏe | Đặc tả mục III.1; hiện chỉ lưu trên máy, bác sĩ không xem được | §1 |
| 6 | 🟠 Lọc lịch sử theo ngày + thống kê tiến độ | App đang tải hàng trăm buổi để tự tính | §4 |
| 7 | 🟠 Nhận xét của bác sĩ + thông báo | Hiện chỉ có `notes` trên buổi tập | §5 |
| 8 | 🟢 Đổi / quên mật khẩu, ảnh đại diện, consent | Hoàn thiện tài khoản | §1.3–1.5 |

---

## 1. Tài khoản & hồ sơ bệnh nhân

### 1.1. Bổ sung vào bảng `users` / thêm bảng `patient_profiles`

| Trường | Kiểu | Ghi chú |
|---|---|---|
| `phone` | `varchar(15)`, unique, nullable | Đăng nhập bằng SĐT (đặc tả mục III.1, IV.2) |
| `role` | thêm giá trị `doctor` | `admin` / `doctor` / `patient` |
| `doctor_id` | FK `users.id`, nullable | Bác sĩ phụ trách bệnh nhân. Dùng cho phân quyền |
| `date_of_birth` | `date` | |
| `gender` | `varchar(10)` | `Nam` / `Nữ` / `Khác` |
| `diagnosis` | `text` | Chẩn đoán hiện tại |
| `avatar_url` | `varchar(500)` | §1.4 |
| `must_change_password` | `bool`, mặc định `true` | Buộc đổi mật khẩu tạm lần đầu (§1.3) |

**Phân quyền (RBAC):**

- `patient`: chỉ đọc/ghi dữ liệu của chính mình.
- `doctor`: chỉ đọc/ghi bệnh nhân có `doctor_id = mình`.
- `admin`: toàn quyền.
- Áp dụng cho **mọi** API có `patient_id` hoặc `session_id`, kể cả `GET /api/sessions/{id}` và `PATCH .../notes` hiện có. Hiện các API này cho mọi admin xem mọi bệnh nhân.

### 1.2. Đăng nhập bằng số điện thoại

`POST /api/auth/login`: giữ body hiện tại, nhưng `username` chấp nhận **username hoặc SĐT**
(tìm theo `username` trước, không thấy thì tìm theo `phone`). Không cần endpoint mới.

`GET /api/auth/me`: thêm các trường hồ sơ:

```json
{
  "id": 2,
  "username": "0912345678",
  "phone": "0912345678",
  "full_name": "Nguyễn Văn An",
  "role": "patient",
  "is_active": true,
  "date_of_birth": "1985-04-12",
  "gender": "Nam",
  "doctor_id": 5,
  "doctor_name": "BS. Trần Thị Minh",
  "diagnosis": "Đau thắt lưng mạn tính (L4-L5)",
  "avatar_url": "/api/files/avatars/2_1732170000.jpg",
  "must_change_password": false,
  "created_by_id": 5,
  "created_at": "2026-11-21T06:30:00Z"
}
```

### 1.3. Đổi mật khẩu 🟢

`POST /api/auth/change-password` (Auth)

```json
{ "current_password": "123456", "new_password": "MatKhauMoi@1" }
```

- `204 No Content`. `400` nếu sai mật khẩu hiện tại hoặc mật khẩu mới không hợp lệ (6..72 byte).
- Đặt `must_change_password = false`.

Quên mật khẩu (tuỳ chọn, cần dịch vụ SMS):

- `POST /api/auth/forgot-password` `{ "phone": "0912345678" }` → `202`. Luôn trả 202 để không lộ SĐT nào có tài khoản.
- `POST /api/auth/reset-password` `{ "phone": "...", "otp": "123456", "new_password": "..." }` → `204`.

### 1.4. Ảnh đại diện 🟢

| Method & Path | Body | Response |
|---|---|---|
| `POST /api/patients/me/avatar` | `multipart/form-data`, field `file` (jpg/png ≤ 2 MB) | `200` + object `me` (§1.2) với `avatar_url` mới |
| `DELETE /api/patients/me/avatar` | — | `200` + object `me`, `avatar_url: null` |

Ảnh nên trả qua một endpoint có kiểm tra quyền, không public thư mục `uploads/`.

### 1.5. Hồ sơ sức khỏe 🟠

Bảng `health_profiles` (1–1 với bệnh nhân).

| Method & Path | Quyền |
|---|---|
| `GET /api/patients/me/health-profile` | patient |
| `PUT /api/patients/me/health-profile` | patient |
| `GET /api/patients/{patient_id}/health-profile` | doctor phụ trách / admin |

Body / response (khớp `HealthProfile` của app):

```json
{
  "height_cm": 170,
  "weight_kg": 68,
  "pain_level": 5,
  "pain_areas": ["Thắt lưng"],
  "conditions": "Đau lưng âm ỉ khi ngồi lâu",
  "injury_history": "Trượt ngã năm 2022",
  "surgeries": "",
  "medications": "Paracetamol khi đau",
  "notes": "",
  "consent_video_storage": false,
  "updated_at": "2026-11-21T08:00:00Z"
}
```

- `pain_level`: 0..10. `pain_areas`: mảng chuỗi tự do. `updated_at` do server đặt.
- `consent_video_storage`: bệnh nhân đồng ý lưu video (đã làm mờ mặt) lên server. **Server phải từ chối `POST /api/sessions/video` nếu cờ này là `false`** (đặc tả mục V).

---

## 2. Bài tập & kê đơn

### 2.1. Mở rộng `exercises` 🔴

Thêm vào bảng `exercises` và vào response của `GET /api/exercises`, `GET /api/exercises/{id}`:

```json
{
  "id": 1,
  "code": "ELK",
  "name": "Kéo giãn bên (nghiêng thân)",
  "body_region": "Lưng – thân",
  "description": "Đứng thẳng, giơ tay phải qua đầu rồi nghiêng thân sang trái...",
  "steps": [
    "Đứng thẳng, mặt hướng về camera, thấy rõ từ đầu tới mũi chân.",
    "Giơ tay phải thẳng lên cao qua đầu.",
    "Nghiêng thân sang trái rồi trở về."
  ],
  "cautions": ["Không xoay vặn thân khi nghiêng."],
  "video_url": "https://.../elk.mp4",
  "thumbnail_url": null,
  "motion": {
    "primary": [{ "a": "rightHip", "b": "rightShoulder", "c": "rightElbow" }],
    "start_angle": 30,
    "target_angle": 150,
    "camera_view": "front",
    "required_landmarks": ["leftShoulder", "rightShoulder", "leftHip", "rightHip"],
    "form_rules": [
      {
        "id": "elbow_bent",
        "message": "Duỗi thẳng khuỷu tay",
        "angles": [{ "a": "rightShoulder", "b": "rightElbow", "c": "rightWrist" }],
        "min": 140,
        "max": null
      }
    ]
  },
  "created_at": "2026-11-21T06:00:00Z"
}
```

**`motion`**: cấu hình biên độ khớp chuẩn (đặc tả mục IV.1). Có thể lưu nguyên khối vào một cột JSONB.

- Tên khớp theo `PoseLandmarkType` của ML Kit (= 33 điểm BlazePose): `nose`, `leftShoulder`, `rightElbow`, `leftHip`, `leftKnee`, `leftAnkle`, `leftFootIndex`...
- `primary`: góc dùng để đếm rep (nhiều góc thì app lấy trung bình). Góc đo tại khớp `b`, tạo bởi `a`–`b`–`c`.
- `start_angle` / `target_angle`: góc ở tư thế nghỉ và góc cần đạt (độ). Rep được tính khi đạt ≥ 92% biên độ rồi trở về.
- `form_rules`: góc phải nằm trong `[min, max]` (null = không giới hạn phía đó), sai thì app tô đỏ khớp và đọc `message`. Nếu không có `c` thì đo góc của đoạn `a→b` so với phương thẳng đứng.
- `camera_view`: `front` | `side`.
- **`motion` = `null`** nghĩa là bài không đếm tự động. App dùng nút “Bắt đầu / Xong lần tập” (như RTK hiện nay).

Lưu ý: hiện backend chuyển `code` sang **chữ thường** khi tạo/sửa bài (`exercise_service`), nhưng
model AI và dữ liệu seed dùng **chữ hoa** (`ELK`, `RTK`). Nên thống nhất lưu chữ hoa.

### 2.2. Kê đơn / lộ trình 🔴

Bảng gợi ý:

- `treatment_plans`: `id, patient_id, doctor_id, title, diagnosis, phase, goals, start_date, end_date, reminder_hour, reminder_minute, status (active|ended), created_at`
- `plan_items`: `id, plan_id, exercise_id, sets, reps, hold_seconds, rest_seconds, weekdays int[], times_per_day, doctor_note, sort_order`

**Bệnh nhân lấy lộ trình đang áp dụng:**

`GET /api/patients/me/plan` (Auth) → `200`, hoặc `404` nếu bác sĩ chưa kê đơn.

```json
{
  "id": 12,
  "title": "Phục hồi chức năng thắt lưng",
  "diagnosis": "Đau thắt lưng mạn tính (L4-L5)",
  "phase": "Giai đoạn 1 – Giảm đau, tăng linh hoạt",
  "goals": "Giảm đau xuống ≤ 3/10",
  "start_date": "2026-11-01",
  "end_date": "2026-12-13",
  "doctor_name": "BS. Trần Thị Minh",
  "reminder_hour": 8,
  "reminder_minute": 0,
  "items": [
    {
      "id": 31,
      "exercise": { "...": "object bài tập đầy đủ như §2.1" },
      "sets": 2,
      "reps": 8,
      "hold_seconds": 3,
      "rest_seconds": 30,
      "weekdays": [1, 2, 3, 4, 5, 6, 7],
      "times_per_day": 1,
      "doctor_note": "Nghiêng vừa phải, không cố quá biên độ khi còn đau."
    }
  ]
}
```

- `weekdays`: 1 = Thứ Hai … 7 = Chủ Nhật.
- `items[].id` là **id của dòng kê đơn** (`plan_item_id`). App gửi lại id này khi mở buổi tập (§3.1) để biết buổi tập thuộc bài nào trong đơn.
- Bác sĩ đổi đơn thì tạo thông báo `plan_update` cho bệnh nhân (§5).

**Bác sĩ quản lý đơn** (cho admin web):

| Method & Path | Mô tả |
|---|---|
| `POST /api/patients/{patient_id}/plans` | Tạo lộ trình mới (lộ trình đang `active` trước đó chuyển sang `ended`) |
| `GET /api/patients/{patient_id}/plans` | Danh sách lộ trình theo giai đoạn |
| `PATCH /api/plans/{plan_id}` | Sửa tiêu đề, giai đoạn, ngày, mục tiêu, giờ nhắc |
| `PUT /api/plans/{plan_id}/items` | Thay toàn bộ danh sách bài + liều tập |

---

## 3. Buổi tập: bổ sung cho luồng realtime

### 3.1. Mở buổi tập kèm thông tin đơn 🟠

`POST /api/sessions`: thêm trường (tuỳ chọn, giữ tương thích):

```json
{
  "expected_exercise_code": "ELK",
  "plan_item_id": 31,
  "target_sets": 2,
  "target_reps": 16
}
```

Lưu vào `workout_sessions` và trả lại trong `WorkoutSessionResponse`. Hiện app phải tự lưu số rep mục tiêu trên máy.

### 3.2. Báo cáo dừng do đau 🔴

`POST /api/sessions/{session_id}/pain-report` (Auth, chủ buổi tập). Gọi **trước** `/complete`.

```json
{
  "at": "2026-11-21T09:12:30Z",
  "elapsed_seconds": 74,
  "set": 1,
  "rep": 4,
  "pain_level": 7,
  "body_area": "Thắt lưng",
  "note": "Đau nhói khi nghiêng sang trái",
  "current_angle": 128.5,
  "active_errors": ["elbow_bent"],
  "phase": "exercising"
}
```

- `201` + object vừa lưu. Đặt `workout_sessions.status = "pain_stopped"` (thêm giá trị enum) hoặc thêm cột `stopped_reason`.
- Trả `pain_report` (hoặc `null`) trong `WorkoutSessionResponse` và `WorkoutSessionDetailResponse`.
- Tạo thông báo cho **bác sĩ phụ trách**. Khi bác sĩ đã xem thì tạo thông báo `pain_report` cho bệnh nhân (§5).
- Bác sĩ: `GET /api/pain-reports?patient_id=&unread=true` để admin web hiện danh sách cần xử lý.

### 3.3. Kết thúc giữa chừng 🟢

`POST /api/sessions/{session_id}/complete`: thêm body tuỳ chọn:

```json
{ "stopped_early": true }
```

Lưu thành `stopped_early` hoặc trạng thái riêng để phân biệt “dừng giữa chừng” với “hoàn thành đủ”. Hiện mọi buổi tập kết thúc đều thành `completed`.

---

## 4. Lịch sử & tiến độ 🟠

### 4.1. Lọc theo ngày + phân trang theo con trỏ

`GET /api/sessions/me`: thêm query (giữ `skip/limit` cho tương thích):

| Param | Kiểu | Mô tả |
|---|---|---|
| `from` | `date` | Từ ngày (tính theo giờ Việt Nam, bao gồm) |
| `to` | `date` | Đến ngày (bao gồm) |
| `cursor` | `string` | Con trỏ trang sau, lấy từ `next_cursor` |
| `limit` | `int` | Mặc định 20, tối đa 100 |

Khi có `cursor` (hoặc thêm `?paged=true` để không phá client cũ), trả về dạng:

```json
{
  "items": [ { "...": "WorkoutSessionResponse, không cần attempts/raw_assessment" } ],
  "total": 65,
  "next_cursor": "2026-11-20T09:15:00Z|41"
}
```

- Con trỏ = `created_at|id` của bản ghi cuối trang. Truy vấn
  `WHERE user_id = ? AND (created_at, id) < (?, ?) ORDER BY created_at DESC, id DESC LIMIT n`,
  index `(user_id, created_at DESC, id DESC)`.
- Con trỏ không bị lệch khi có buổi tập mới chen vào trong lúc người dùng đang cuộn (khác `skip`).
- `next_cursor = null` khi hết dữ liệu.

### 4.2. Thống kê tiến độ

`GET /api/patients/me/progress?from=&to=&exercise_code=&bucket=day|week|month`

```json
{
  "total_sessions": 24,
  "avg_score": 81.4,
  "total_reps": 318,
  "pain_stops": 1,
  "streak_days": 5,
  "last_session_at": "2026-11-21T09:00:00Z",
  "bucket": "day",
  "daily": [
    { "date": "2026-11-20", "sessions": 2, "avg_score": 84.0, "completed_reps": 16, "correct_reps": 13 }
  ],
  "exercises": { "ELK": "Kéo giãn bên", "RTK": "Xoay thân" }
}
```

- `daily[].date` là ngày đầu của khoảng gộp. Tuần bắt đầu Thứ Hai, tháng là ngày 1.
- Gộp bằng `date_trunc(bucket, created_at AT TIME ZONE 'Asia/Ho_Chi_Minh')`.
- `streak_days`: số ngày liên tiếp có buổi tập, tính đến hôm nay (hoặc hôm qua nếu hôm nay chưa tập), luôn trên toàn bộ lịch sử.
- `completed_reps` = `valid_reps`, `correct_reps` = `correct_reps` hiện có.
- Bác sĩ: `GET /api/patients/{patient_id}/progress` (cùng format).

### 4.3. Danh mục tháng

`GET /api/sessions/me/months?exercise_code=`

```json
[ { "month": "2026-11", "count": 32 }, { "month": "2026-10", "count": 65 } ]
```

Tháng mới nhất trước. Dùng cho nút “Xem theo tháng” để nhảy tới dữ liệu cũ mà không phải cuộn qua mọi trang.

---

## 5. Nhận xét của bác sĩ & thông báo 🟠

### 5.1. Nhận xét / kết luận / điều chỉnh đơn

Bảng `doctor_feedback`: `id, patient_id, doctor_id, type, title, content, session_id (nullable), read_at, created_at`.

| Method & Path | Quyền |
|---|---|
| `GET /api/patients/me/feedback` | patient |
| `POST /api/patients/me/feedback/{id}/read` | patient → `204` |
| `POST /api/patients/{patient_id}/feedback` | doctor phụ trách |

```json
{
  "id": 7,
  "doctor_name": "BS. Trần Thị Minh",
  "created_at": "2026-11-20T10:00:00Z",
  "type": "comment",
  "title": "Nhận xét tuần 2",
  "content": "Anh tập đều, biên độ bài kéo giãn bên đã tốt hơn...",
  "session_id": 41,
  "read": false
}
```

- `type`: `comment` | `plan_update` | `conclusion`.
- Có thể giữ `PATCH /api/sessions/{id}/notes` hiện có, nhưng nên tạo thêm một bản ghi `doctor_feedback` (`type = comment`, `session_id`) để bệnh nhân nhận được thông báo.

### 5.2. Trung tâm thông báo

Bảng `notifications`: `id, user_id, type, title, body, route, read_at, created_at`.

| Method & Path | Response |
|---|---|
| `GET /api/patients/me/notifications?cursor=&limit=20&unread=true` | `{ "items": [...], "total": 40, "next_cursor": "..." }` |
| `GET /api/patients/me/notifications/unread-count` | `{ "count": 3 }` |
| `POST /api/patients/me/notifications/{id}/read` | `204` |
| `POST /api/patients/me/notifications/read-all` | `204`. Đánh dấu mọi thông báo có `created_at ≤ thời điểm gọi` |

```json
{
  "id": 105,
  "type": "doctor_comment",
  "title": "BS. Trần Thị Minh đã nhận xét buổi tập",
  "body": "Anh tập đều, biên độ đã tốt hơn...",
  "created_at": "2026-11-20T10:00:00Z",
  "read": false,
  "route": "/session/41"
}
```

- `type`: `doctor_comment` | `conclusion` | `plan_update` | `ai_result` | `pain_report` | `reminder` | `system`. Loại mới app sẽ hiển thị như `system`.
- `route`: màn hình app mở khi bấm, **chỉ là đường dẫn nội bộ**: `/session/{id}`, `/schedule`, `/feedback`, `/health-profile`, `/home`.
- Phân trang theo con trỏ `created_at|id` như §4.1.
- Server tạo thông báo khi: bác sĩ gửi nhận xét hoặc kết luận, bác sĩ đổi đơn, buổi tập video xử lý xong, bác sĩ đã xem báo cáo đau.

### 5.3. Thông báo đẩy 🟢

`POST /api/patients/me/devices` `{ "fcm_token": "...", "platform": "android" }` → `204`.
Server gửi FCM khi tạo thông báo ở §5.2. Cần nhóm tạo project Firebase.

---

## 6. Ghi chú kỹ thuật cho backend hiện tại

1. **Phân quyền**: `GET /api/sessions/{id}` và `GET /api/sessions` đang cho mọi `admin` xem mọi bệnh nhân. Cần lọc theo `doctor_id` khi có vai trò `doctor` (§1.1).
2. **Mã bài tập**: `exercise_service` chuyển `code` sang chữ thường, khác dữ liệu seed và model AI (chữ hoa).
3. **`created_at` / múi giờ**: thống kê theo ngày (§4) phải gộp theo giờ Việt Nam, không theo UTC. Nếu không, buổi tập trước 7 giờ sáng sẽ bị tính sang ngày hôm trước.
4. **Migration**: hiện tạo bảng bằng `create_all`, nên thêm cột vào bảng đã có sẽ không tự cập nhật. Nên dùng Alembic trước khi mở rộng các bảng trên.
5. **Video**: §1.5 yêu cầu kiểm tra `consent_video_storage` trước khi nhận video. Tài liệu backend có ghi `GET /api/sessions/{id}/video` chưa có; khi làm cần kiểm tra quyền như §1.1.

---

## 7. Phía mobile sẽ làm khi backend có API

Lớp REST của app (`lib/data/repositories/http_physio_repository.dart`) đang tự xử lý các phần trên.
Khi backend bổ sung, app sẽ đổi sang gọi API và bỏ phần tạm:

| Hiện app tự xử lý | Đổi sang |
|---|---|
| Mọi bài = bài được giao, 1 hiệp × 5 lần | `GET /api/patients/me/plan` |
| Cấu hình đếm rep viết cứng (`exercise_catalog.dart`) | `exercise.motion` |
| Báo cáo đau, số rep mục tiêu lưu trên máy | `POST .../pain-report`, `target_sets/target_reps` |
| Hồ sơ sức khỏe, ảnh đại diện lưu trên máy | §1.4, §1.5 |
| Lọc ngày / thống kê bằng cách tải nhiều trang | §4 |
| Nhận xét = `notes`, thông báo suy ra từ lịch sử | §5 |
