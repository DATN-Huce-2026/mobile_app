# Mobile cần làm gì sau bản cập nhật model v15 và refresh token

Backend đã chuyển sang model v15: chấm lỗi theo đúng bài bác sĩ giao, tự tách nhiều rep trong video và báo riêng trường hợp tập sai bài. Đăng nhập trả thêm refresh token.

Không trường nào bị xoá, nên app cũ vẫn chạy. Nhưng có 4 việc bắt buộc để kết quả hiển thị đúng và người dùng không bị đăng xuất mỗi 24 giờ.

Chi tiết từng endpoint xem [MOBILE_API.md](MOBILE_API.md). Ví dụ JSON trong tài liệu này là dữ liệu mẫu.

**Mục lục**

1. [Bảng việc cần làm](#1-bảng-việc-cần-làm)
2. [Refresh token](#2-refresh-token)
3. [Chấm realtime](#3-chấm-realtime)
4. [Hiển thị kết quả mỗi rep](#4-hiển-thị-kết-quả-mỗi-rep)
5. [Upload video](#5-upload-video)
6. [Trường mới trong buổi tập và báo cáo](#6-trường-mới-trong-buổi-tập-và-báo-cáo)
7. [Kiểm thử trước khi phát hành app](#7-kiểm-thử-trước-khi-phát-hành-app)

---

## 1. Bảng việc cần làm

| Mức | Việc | Màn hình / API | Mục |
| :--- | :--- | :--- | :--- |
| **Bắt buộc** | Lưu `refresh_token`, tự gọi `/api/auth/refresh` khi gặp `401`, gọi `/api/auth/logout` khi đăng xuất | Đăng nhập, HTTP client, Đăng xuất | [2](#2-refresh-token) |
| **Bắt buộc** | Không lật ngang ảnh camera trước khi chạy MediaPipe; gửi `poseWorldLandmarks` | Màn tập realtime | [3](#3-chấm-realtime) |
| **Bắt buộc** | Hiển thị kết quả rep theo 4 trạng thái, thêm trạng thái "Sai bài" (`WrongExercise`) | Kết quả rep, chi tiết buổi tập | [4](#4-hiển-thị-kết-quả-mỗi-rep) |
| **Bắt buộc** | Màn kết quả video hiển thị nhiều rep (`attempts` có thể có nhiều phần tử) | Upload video, chi tiết buổi tập | [5](#5-upload-video) |
| Nên làm | Luôn mở phiên tập kèm `prescription_id` để AI chấm theo bài được giao | `POST /api/sessions`, `POST /api/sessions/video` | [3](#3-chấm-realtime) |
| Nên làm | Hướng dẫn người tập đứng yên ở tư thế ban đầu trước và sau mỗi rep khi quay video | Màn quay video | [5](#5-upload-video) |
| Nên làm | Hiển thị "Số lần nhầm động tác" (`wrong_exercise_reps`) | Tổng kết buổi tập, báo cáo tiến độ | [6](#6-trường-mới-trong-buổi-tập-và-báo-cáo) |
| Không đổi | Request body của gửi rep, upload video, polling; danh sách và chi tiết buổi tập giữ mọi trường cũ | — | — |

---

## 2. Refresh token

Đăng nhập giờ trả thêm `refresh_token` (hạn 30 ngày) và `expires_in` (số giây còn lại của `access_token`). Mỗi refresh token **chỉ dùng được một lần**: gọi refresh xong phải thay cả hai token bằng cặp mới.

**Luồng:**

1. **Đăng nhập:** `POST /api/auth/login`, lưu cả hai token vào Keychain / Keystore.
2. **Gọi API:** gửi `Authorization: Bearer <access_token>` như cũ.
3. **Gặp `401`:** gọi `POST /api/auth/refresh` một lần, lưu cặp token mới, gửi lại request.
4. **Đăng xuất:** gọi `POST /api/auth/logout` rồi xoá cả hai token.

### 2.1. Đăng nhập: `POST /api/auth/login`

Request không đổi. Response:

```json
{
  "access_token": "eyJhbGciOiJIUzI1NiIs...",
  "refresh_token": "q3Vx2...",
  "token_type": "bearer",
  "expires_in": 86400
}
```

### 2.2. Làm mới token: `POST /api/auth/refresh`

- Không cần header `Authorization`.
- Body: `{"refresh_token": "..."}`. Response cùng dạng với đăng nhập.
- `200`: lưu đè cả `access_token` lẫn `refresh_token`.
- `401`: token sai, hết hạn hoặc đã bị thu hồi. Xoá token, về màn đăng nhập.
- `403`: tài khoản bị khoá. Báo người dùng, về màn đăng nhập.

### 2.3. Đăng xuất: `POST /api/auth/logout`

- Body: `{"refresh_token": "..."}`. Luôn trả `204`.
- Gọi xong thì xoá cả hai token khỏi máy, kể cả khi mất mạng.
- Khi admin khoá tài khoản, mọi refresh token của tài khoản đó bị thu hồi.

### 2.4. Interceptor HTTP (giả mã)

```js
let refreshing = null

async function request(req) {
  let res = await send(withBearer(req, store.access))
  if (res.status !== 401 || req.isAuthCall) return res

  refreshing ??= refreshTokens().finally(() => { refreshing = null })
  const ok = await refreshing
  if (!ok) { await store.clear(); goToLogin(); return res }
  return send(withBearer(req, store.access))
}

async function refreshTokens() {
  const res = await post('/api/auth/refresh', { refresh_token: store.refresh })
  if (res.status !== 200) return false
  await store.save(res.body.access_token, res.body.refresh_token)
  return true
}
```

> **Chỉ refresh một lần dù nhiều request cùng lỗi.** Nếu hai lời gọi refresh dùng chung một token, lời gọi thứ hai bị server coi là token bị lộ và **thu hồi mọi phiên của tài khoản**, nên người dùng bị đăng xuất. Biến `refreshing` ở trên gom các request lại.

Hiện `access_token` vẫn sống 24 giờ. Khi app đã có refresh, backend sẽ rút xuống khoảng 30 phút.

---

## 3. Chấm realtime

Luồng gọi không đổi:

1. `POST /api/sessions` mở phiên.
2. Mỗi rep gửi `POST /api/sessions/{id}/attempts` với `timestamps` và `landmarks` dạng `[T][33][4]`.
3. Cuối buổi gọi `POST /api/sessions/{id}/complete`.

Khác ở chỗ model v15 **chấm lỗi theo bài được giao**. Bài được giao lấy từ phác đồ khi mở phiên có `prescription_id`, hoặc từ `expected_exercise_code`. Phiên tập tự do không có bài giao vẫn chạy, nhưng chấm kiểu cũ và không phát hiện được "Sai bài".

**Điều kiện để một rep được chấm:**

- Dài 3–60 giây.
- Ít nhất 70% số frame thấy đủ khớp, không mất khớp liên tục quá 0,5 giây.
- Không đạt thì rep trả về `skipped_reason` và không được tính.

### Quy tắc camera: tránh đảo tay trái/phải

Bốn bài phân biệt bên: `SFL`/`SFR`, `SAL`/`SAR`. Nếu ảnh bị lật trước khi vào MediaPipe, tay phải thành tay trái và rep bị chấm là sai bài.

- Đưa **ảnh gốc chưa lật** từ camera vào MediaPipe.
- Chỉ lật gương ở lớp hiển thị (ví dụ `transform: scaleX(-1)` hay `Transform.flip`).
- Gửi **`poseWorldLandmarks`** (đơn vị mét, quanh tâm hông) kèm `visibility`. Không gửi `poseLandmarks` (toạ độ 0..1 theo khung hình).

---

## 4. Hiển thị kết quả mỗi rep

Áp dụng cho từng `attempt`: realtime trả trong `AttemptSubmitResponse.attempt`, video nằm trong mảng `attempts` của chi tiết buổi tập. Xét **theo thứ tự**, gặp điều kiện nào trước thì dùng trạng thái đó. Trạng thái 3 là mới.

| # | Trạng thái | Điều kiện | Hiển thị |
| :---: | :--- | :--- | :--- |
| 1 | Chưa tính rep (vàng/xám) | `skipped_reason != null` hoặc `passed == null` | Hiện nguyên văn `skipped_reason`, hoặc `warnings[0]` nếu `passed == null`. Mời tập lại rep đó. |
| 2 | Đúng (xanh) | `passed == true` | Hiện `score` và `grade`. Nếu `warnings` có câu bắt đầu bằng "Nhắc nhở nhẹ:", hiện thành dòng nhỏ dưới điểm. |
| 3 | **Sai bài (cam) — mới** | `passed == false` và `error_type == "WrongExercise"` | Hiện `error_detail.description` (ví dụ "Tập sai bài: cần tập ELK…, nhưng đang tập SFE…"), kèm nút mở video hướng dẫn của bài được giao. Điểm luôn là 0 và rep **không** được tính. |
| 4 | Chưa đạt (đỏ) | `passed == false`, lỗi `Error1` / `Error2` / `Error3` / `Other` | Hiện `score` và `grade`. Dòng chính là `error_detail.description` (có thể đọc bằng TTS). Tô vùng cơ thể theo `body_part`, gắn nhãn theo `severity`. |

Ở trạng thái 4, `warnings` có thể chứa câu kỹ thuật như "Hình thái động tác giống ELK (48%) do lệch kỹ thuật…". Màn bệnh nhân chỉ cần `error_detail.description`; câu này dành cho bác sĩ.

### Bảng nhãn

| Trường | Giá trị | Hiển thị |
| :--- | :--- | :--- |
| `body_part` | `Spine` | Cột sống / thân |
| | `LeftArm` | Tay trái |
| | `RightArm` | Tay phải |
| | `BothArms` | Cả hai tay |
| `severity` | `SmallError` | Lỗi nhẹ |
| | `LargeError` | Lỗi nặng |
| `grade` | theo `score` | Tốt ≥ 80 · Khá ≥ 65 · Đạt ≥ 50 · Chưa đạt ≥ 35 · Kém |

### Trường mới / đổi nghĩa trong attempt

- `detected_exercise_code`: giờ là **bài model nhận ra** từ chuyển động, có thể khác bài được giao. Trước đây ở chế độ chấm theo bài, trường này hay trùng bài được giao.
- `raw_assessment.expected_exercise`: bài được giao.
- `raw_assessment.predicted_exercise`, `raw_assessment.predicted_exercise_confidence`: bài model nhận ra và độ tin cậy.
- `raw_assessment.conditioned`: `true` khi đã chấm theo bài được giao.
- `raw_assessment.failure_reason`: `"exercise_mismatch"` khi sai bài, `"low_exercise_confidence"` khi chưa đủ tin cậy.

---

## 5. Upload video

Luồng gọi không đổi:

1. `POST /api/sessions/video` (multipart: `file`, `prescription_id`) trả `202` với `status = "processing"`.
2. Polling `GET /api/sessions/{id}` tới khi `status` là `completed` hoặc `failed`.

Khác ở chỗ **một video giờ có thể chứa nhiều rep**. Server tự cắt từng rep dựa vào tư thế đứng yên ban đầu. Ví dụ video 14 giây có 2 rep:

```
| đứng yên | ------ rep 1 ------ | đứng yên | ------ rep 2 ------ | đứng yên |
   ≥ 1 s          3–60 s            ≥ 1 s          3–60 s            ≥ 1 s
```

### App cần sửa

- Màn kết quả lặp qua `attempts` (theo `attempt_index`), mỗi phần tử hiển thị theo [4 trạng thái](#4-hiển-thị-kết-quả-mỗi-rep). Không còn giả định video = 1 rep.
- `status = "failed"` chỉ khi **mọi** rep đều bị bỏ qua; lý do nằm ở `error_message` (lý do của rep đầu tiên). Có ít nhất một rep chấm được thì là `completed`, các rep hỏng vẫn có `skipped_reason` riêng.
- Bỏ giới hạn quay 60 giây ở app. Server chỉ đọc **300 giây đầu**, file vẫn tối đa 100 MB.

### Hướng dẫn người quay

- Đứng yên ở tư thế chuẩn bị khoảng 1 giây trước rep đầu tiên.
- Sau mỗi rep, trở về đúng tư thế ban đầu và giữ khoảng 1 giây trước khi làm rep tiếp.
- Toàn thân trong khung hình suốt video. Rep không về tư thế ban đầu trong 60 giây bị bỏ qua với lý do "Chưa trở về tư thế ban đầu trước thời gian tối đa".
- Nếu không tách được rep nào, server chấm cả video như 1 rep (chỉ khi video dài 3–60 giây).

---

## 6. Trường mới trong buổi tập và báo cáo

Đều là trường thêm vào, không xoá trường nào. Rep "Sai bài" bị loại khỏi mọi chỉ số hợp lệ và được đếm riêng.

| Trường | Có ở | Ý nghĩa |
| :--- | :--- | :--- |
| `wrong_exercise_reps` | Buổi tập; báo cáo `GET /api/patients/{id}/report` và từng ngày trong `daily` | Số rep tập sai bài. Gợi ý nhãn: "Số lần nhầm động tác". |
| `large_error_reps` | Buổi tập | Số rep hợp lệ có lỗi nặng (`LargeError`); không tính rep sai bài. |
| `needs_attention` | Buổi tập | `true` khi `large_error_reps >= 3` hoặc `score < 50`. Chủ yếu cho web bác sĩ; app có thể gợi ý liên hệ bác sĩ. |
| `attention_sessions` | Báo cáo | Số buổi đã hoàn thành có `needs_attention = true` trong khoảng ngày. |

### Đổi cách tính (không đổi tên trường)

- `valid_reps`, `score` của buổi tập, `average_score` và `correct_rate_percent` của báo cáo: không còn tính rep sai bài.
- Tiến độ phác đồ ở `GET /api/prescriptions/me/today` (`valid_reps`): rep sai bài không được cộng.
- `error_types` trong báo cáo: không còn khoá `"WrongExercise"`.
- `is_correct`: buổi tập chỉ toàn rep sai bài giờ là `false` thay vì `null`.

Ví dụ buổi tập:

```json
{
  "id": 42,
  "status": "completed",
  "expected_exercise_code": "SAR",
  "detected_exercise_code": "SAR",
  "score": 71.4,
  "total_reps": 6,
  "valid_reps": 4,
  "correct_reps": 3,
  "wrong_exercise_reps": 1,
  "large_error_reps": 1,
  "needs_attention": false,
  "attempts": []
}
```

---

## 7. Kiểm thử trước khi phát hành app

**Refresh token**

- [ ] Đăng nhập, chờ hoặc giả lập `401`: app tự refresh và request đi tiếp, không văng ra màn đăng nhập.
- [ ] Bắn 5 request song song với access token hết hạn: chỉ có **1** lời gọi `/api/auth/refresh`.
- [ ] Đăng xuất rồi dùng lại refresh token cũ: nhận `401`.
- [ ] Admin khoá tài khoản: lần refresh tiếp theo đưa về màn đăng nhập.

**Chấm điểm**

- [ ] Tập đúng bài được giao: `passed: true`, điểm khoảng 85–98.
- [ ] Tập đúng bài nhưng nghiêng người: `passed: false`, có `Error1/2/3` và `body_part`.
- [ ] Tập hẳn bài khác: trạng thái "Sai bài", 0 điểm, `wrong_exercise_reps` tăng.
- [ ] Bài `SFR` bằng camera trước: không bị nhận thành `SFL`.
- [ ] Video 3 rep có đứng nghỉ giữa các rep: chi tiết buổi tập có 3 attempt.

Backend cần chạy `alembic upgrade head` khi deploy. Câu hỏi về API: xem [MOBILE_API.md](MOBILE_API.md) hoặc liên hệ team backend.
