import 'dart:math';

import '../../core/utils/formatters.dart';
import '../models/app_notification.dart';
import '../models/exercise.dart';
import '../models/feedback.dart';
import '../models/patient.dart';
import '../models/plan.dart';
import '../models/session.dart';

/// Dữ liệu mẫu cho chế độ mock (đau thắt lưng, giai đoạn 1).
class MockData {
  MockData._();

  static const demoPhone = '0912345678';
  static const demoPassword = '123456';

  static final patient = Patient(
    id: 'p001',
    fullName: 'Nguyễn Văn An',
    phone: demoPhone,
    dateOfBirth: DateTime(1985, 4, 12),
    gender: 'Nam',
    doctorName: 'BS. Trần Thị Minh',
    diagnosis: 'Đau thắt lưng mạn tính (L4-L5)',
  );

  static const healthProfile = HealthProfile(
    heightCm: 170,
    weightKg: 68,
    painLevel: 5,
    painAreas: ['Thắt lưng'],
    conditions: 'Đau lưng âm ỉ khi ngồi lâu',
    injuryHistory: 'Trượt ngã năm 2022, đau lưng từ đó',
    surgeries: '',
    medications: 'Paracetamol khi đau',
  );

  static const _elk = Exercise(
    id: 'ex_elk',
    code: 'ELK',
    name: 'Kéo giãn bên (nghiêng thân)',
    bodyRegion: 'Lưng – thân',
    description:
        'Đứng thẳng, giơ tay phải qua đầu rồi nghiêng thân sang trái để kéo giãn cơ bên thân và thắt lưng.',
    steps: [
      'Đứng thẳng, hai chân rộng bằng vai, mặt hướng về camera.',
      'Giơ tay phải thẳng lên cao qua đầu, khuỷu tay duỗi thẳng.',
      'Nghiêng thân sang trái từ từ đến khi cảm thấy căng bên hông phải.',
      'Giữ tư thế theo thời gian quy định rồi trở về vị trí ban đầu.',
    ],
    cautions: ['Không xoay vặn thân khi nghiêng.', 'Dừng ngay nếu đau nhói ở lưng.'],
    motion: MotionConfig(
      primary: [AngleSpec(a: 'rightHip', b: 'rightShoulder', c: 'rightElbow')],
      startAngle: 30,
      targetAngle: 150,
      cameraView: CameraView.front,
      requiredLandmarks: ['leftShoulder', 'rightShoulder', 'leftHip', 'rightHip'],
      formRules: [
        FormRule(
          id: 'elbow_bent',
          message: 'Duỗi thẳng khuỷu tay',
          angles: [AngleSpec(a: 'rightShoulder', b: 'rightElbow', c: 'rightWrist')],
          min: 140,
        ),
        FormRule(
          id: 'knee_bent',
          message: 'Giữ thẳng gối',
          angles: [
            AngleSpec(a: 'leftHip', b: 'leftKnee', c: 'leftAnkle'),
            AngleSpec(a: 'rightHip', b: 'rightKnee', c: 'rightAnkle'),
          ],
          min: 155,
        ),
      ],
    ),
  );

  static const _ctk = Exercise(
    id: 'ex_ctk',
    code: 'CTK',
    name: 'Nâng hai tay che đầu',
    bodyRegion: 'Vai – lưng trên',
    description:
        'Nâng đồng thời hai tay lên cao trước mặt rồi đưa hai bàn tay che đầu, giữ lưng thẳng.',
    steps: [
      'Đứng thẳng, hai tay buông dọc thân, mặt hướng về camera.',
      'Nâng hai tay ra trước rồi lên cao, đưa hai bàn tay ra sau đầu.',
      'Giữ lưng và cổ thẳng, không ưỡn hông.',
      'Hạ tay từ từ về vị trí ban đầu.',
    ],
    cautions: ['Không nhón gót hoặc ưỡn lưng khi nâng tay.'],
    motion: MotionConfig(
      primary: [
        AngleSpec(a: 'leftHip', b: 'leftShoulder', c: 'leftElbow'),
        AngleSpec(a: 'rightHip', b: 'rightShoulder', c: 'rightElbow'),
      ],
      startAngle: 25,
      targetAngle: 140,
      cameraView: CameraView.front,
      requiredLandmarks: ['leftHip', 'rightHip'],
      formRules: [
        FormRule(
          id: 'trunk_lean',
          message: 'Giữ thân người thẳng',
          angles: [
            AngleSpec(a: 'leftHip', b: 'leftShoulder'),
            AngleSpec(a: 'rightHip', b: 'rightShoulder'),
          ],
          max: 15,
        ),
      ],
    ),
  );

  static const _bridge = Exercise(
    id: 'ex_bridge',
    code: 'BRIDGE',
    name: 'Nâng hông (Bridge)',
    bodyRegion: 'Thắt lưng – mông',
    description:
        'Nằm ngửa, gập gối, nâng hông lên tạo thành đường thẳng từ vai đến gối để tăng sức mạnh cơ mông và cơ lưng dưới.',
    steps: [
      'Nằm ngửa, gập gối, bàn chân đặt trên sàn. Đặt camera ngang người, nhìn từ bên hông.',
      'Siết cơ bụng, nâng hông lên cho tới khi vai – hông – gối thẳng hàng.',
      'Giữ tư thế theo thời gian quy định.',
      'Hạ hông từ từ xuống sàn.',
    ],
    cautions: ['Không nâng hông quá cao gây ưỡn lưng.'],
    motion: MotionConfig(
      primary: [AngleSpec(a: 'leftShoulder', b: 'leftHip', c: 'leftKnee')],
      startAngle: 125,
      targetAngle: 165,
      cameraView: CameraView.side,
      requiredLandmarks: ['leftAnkle'],
      formRules: [
        FormRule(
          id: 'knee_angle',
          message: 'Giữ gối gập khoảng chín mươi độ',
          angles: [AngleSpec(a: 'leftHip', b: 'leftKnee', c: 'leftAnkle')],
          min: 70,
          max: 120,
        ),
      ],
    ),
  );

  static const _squat = Exercise(
    id: 'ex_squat',
    code: 'SQUAT',
    name: 'Ngồi xổm nhẹ (Mini squat)',
    bodyRegion: 'Chân – thắt lưng',
    description: 'Hạ người như ngồi ghế, giữ lưng thẳng, giúp tăng sức mạnh chân và ổn định thắt lưng.',
    steps: [
      'Đứng nghiêng người với camera, hai chân rộng bằng vai.',
      'Đẩy hông ra sau, gập gối hạ người xuống như ngồi ghế.',
      'Giữ lưng thẳng, gối không vượt quá mũi chân.',
      'Đứng thẳng trở lại.',
    ],
    cautions: ['Không cúi gập lưng.'],
    motion: MotionConfig(
      primary: [AngleSpec(a: 'leftHip', b: 'leftKnee', c: 'leftAnkle')],
      startAngle: 170,
      targetAngle: 110,
      cameraView: CameraView.side,
      requiredLandmarks: ['leftShoulder'],
      formRules: [
        FormRule(
          id: 'back_lean',
          message: 'Giữ lưng thẳng, không cúi người',
          angles: [AngleSpec(a: 'leftHip', b: 'leftShoulder')],
          max: 40,
        ),
      ],
    ),
  );

  static TreatmentPlan plan() {
    final now = DateTime.now();
    return TreatmentPlan(
      id: 'plan01',
      title: 'Phục hồi chức năng thắt lưng',
      diagnosis: 'Đau thắt lưng mạn tính (L4-L5)',
      phase: 'Giai đoạn 1 – Giảm đau, tăng linh hoạt',
      startDate: now.subtract(const Duration(days: 42)), // giai đoạn hiện tại: 6 tuần
      endDate: now.add(const Duration(days: 28)),
      doctorName: 'BS. Trần Thị Minh',
      goals: 'Giảm đau xuống ≤ 3/10, ngồi làm việc liên tục 1 giờ không đau.',
      reminderHour: 8,
      items: const [
        AssignedExercise(
          id: 'a1',
          exercise: _elk,
          sets: 2,
          reps: 8,
          holdSeconds: 3,
          restSeconds: 30,
          doctorNote: 'Nghiêng vừa phải, không cố quá biên độ khi còn đau.',
        ),
        AssignedExercise(id: 'a2', exercise: _ctk, sets: 3, reps: 10, restSeconds: 30),
        AssignedExercise(
          id: 'a3',
          exercise: _bridge,
          sets: 2,
          reps: 10,
          holdSeconds: 5,
          restSeconds: 45,
          weekdays: [1, 3, 5],
        ),
        AssignedExercise(
          id: 'a4',
          exercise: _squat,
          sets: 2,
          reps: 12,
          restSeconds: 45,
          weekdays: [2, 4, 6],
        ),
      ],
    );
  }

  /// 2 năm lịch sử mẫu (~1.400 buổi) để thử với dữ liệu lớn.
  static const historyDays = 730;
  static List<SessionResult>? _sessionsCache;

  /// Lịch sử mẫu, tạo một lần rồi cache (ngày tính theo lúc tạo).
  static List<SessionResult> sessions() => _sessionsCache ??= _generateSessions();

  static List<SessionResult> _generateSessions() {
    final rnd = Random(7);
    final p = plan();
    final list = <SessionResult>[];
    final now = DateTime.now();
    for (var d = historyDays; d >= 1; d--) {
      final day = now.subtract(Duration(days: d));
      // Theo lịch tuần của từng bài, không phụ thuộc ngày bắt đầu giai đoạn hiện tại
      for (final item in p.items.where((i) => i.weekdays.contains(day.weekday))) {
        if (rnd.nextDouble() < 0.25) continue; // bỏ buổi
        final progress = (historyDays - d) / historyDays;
        final total = item.totalReps;
        final completed = (total * (0.7 + 0.3 * progress)).round().clamp(0, total);
        final correct = (completed * (0.55 + 0.4 * progress + rnd.nextDouble() * 0.05))
            .round()
            .clamp(0, completed);
        final errors = completed - correct;
        final firstRule = item.exercise.motion.formRules.firstOrNull;
        list.add(SessionResult(
          id: 's${list.length + 1}',
          assignmentId: item.id,
          exerciseId: item.exercise.id,
          exerciseName: item.exercise.name,
          startedAt: DateTime(day.year, day.month, day.day, 8 + rnd.nextInt(10), rnd.nextInt(60)),
          durationSeconds: 240 + rnd.nextInt(200),
          targetSets: item.sets,
          targetReps: total,
          completedReps: completed,
          correctReps: correct,
          incompleteReps: total - completed,
          score: _score(total, completed, correct),
          status: SessionStatus.completed,
          errorCounts: firstRule == null || errors == 0 ? {} : {firstRule.id: errors},
          errorMessages: firstRule == null ? {} : {firstRule.id: firstRule.message},
          avgFps: 24,
        ));
      }
    }
    return list.reversed.toList();
  }

  static double _score(int target, int completed, int correct) {
    if (target == 0) return 0;
    final completion = completed / target;
    final accuracy = completed == 0 ? 0 : correct / completed;
    return double.parse((100 * (0.6 * completion + 0.4 * accuracy)).toStringAsFixed(1));
  }

  static List<DoctorFeedback> feedback() {
    final now = DateTime.now();
    return [
      DoctorFeedback(
        id: 'f3',
        doctorName: 'BS. Trần Thị Minh',
        createdAt: now.subtract(const Duration(days: 1)),
        type: FeedbackType.comment,
        title: 'Nhận xét tuần 2',
        content:
            'Anh tập đều, biên độ bài kéo giãn bên đã tốt hơn. Bài nâng hai tay còn hay ưỡn thân, '
            'chú ý siết bụng và giữ lưng thẳng.',
      ),
      DoctorFeedback(
        id: 'f2',
        doctorName: 'BS. Trần Thị Minh',
        createdAt: now.subtract(const Duration(days: 6)),
        type: FeedbackType.planUpdate,
        title: 'Thêm bài Mini squat',
        content: 'Đã thêm bài Mini squat vào các ngày T3, T5, T7. Tập nhẹ, không cần xuống sâu.',
        read: true,
      ),
      DoctorFeedback(
        id: 'f1',
        doctorName: 'BS. Trần Thị Minh',
        createdAt: now.subtract(const Duration(days: 14)),
        type: FeedbackType.conclusion,
        title: 'Kết luận khám ban đầu',
        content:
            'Đau thắt lưng mạn tính, không có dấu hiệu chèn ép thần kinh. Chỉ định tập vật lý trị liệu '
            'tại nhà 6 tuần, tái khám sau 3 tuần.',
        read: true,
      ),
    ];
  }

  static double scoreOf(int target, int completed, int correct) =>
      _score(target, completed, correct);

  static List<AppNotification>? _notificationsCache;

  /// Thông báo mẫu từ mọi nguồn, gắn với dữ liệu mock (nhận xét, buổi tập gần đây).
  /// Thông báo cũ hơn 3 ngày coi như đã đọc.
  static List<AppNotification> notifications() =>
      _notificationsCache ??= _generateNotifications();

  static List<AppNotification> _generateNotifications() {
    final now = DateTime.now();
    final list = <AppNotification>[];
    void add(NotificationType type, String title, String body, DateTime at, String? route) {
      // Không để thông báo mẫu nằm ở tương lai (vd. nhắc 07:30 khi chưa tới 07:30)
      final time = at.isAfter(now) ? now.subtract(Duration(minutes: list.length + 1)) : at;
      list.add(AppNotification(
        id: 'n${list.length + 1}',
        type: type,
        title: title,
        body: body,
        createdAt: time,
        read: now.difference(time).inDays >= 3,
        route: route,
      ));
    }

    // Từ bác sĩ: lấy đúng các nhận xét mẫu
    for (final f in feedback()) {
      add(
        switch (f.type) {
          FeedbackType.comment => NotificationType.doctorComment,
          FeedbackType.planUpdate => NotificationType.planUpdate,
          FeedbackType.conclusion => NotificationType.conclusion,
        },
        '${f.doctorName}: ${f.title}',
        f.content,
        f.createdAt,
        f.type == FeedbackType.planUpdate ? '/schedule' : '/feedback',
      );
    }

    // Kết quả phân tích AI cho các buổi tập gần đây
    for (final s in sessions().take(24)) {
      add(
        NotificationType.aiResult,
        'Đã có kết quả phân tích buổi tập',
        '${s.exerciseName}: ${s.score.toStringAsFixed(0)} điểm, '
            '${s.correctReps}/${s.targetReps} rep đúng chuẩn.',
        s.startedAt.add(const Duration(minutes: 2)),
        '/session/${s.id}',
      );
    }

    // Nhắc nhở / bỏ lỡ lịch
    for (var d = 1; d <= 9; d += 4) {
      add(
        NotificationType.reminder,
        'Bạn còn bài tập chưa hoàn thành',
        'Hôm ${d == 1 ? 'qua' : fmtShortDate(now.subtract(Duration(days: d)))} '
            'bạn chưa tập đủ bài theo lộ trình. Hãy cố gắng duy trì đều đặn nhé!',
        DateTime(now.year, now.month, now.day - d + 1, 7, 30),
        '/home',
      );
    }

    add(
      NotificationType.painReport,
      'Bác sĩ đã xem báo cáo đau của bạn',
      'BS. Trần Thị Minh đã xem lần dừng do đau và giảm biên độ bài Kéo giãn bên.',
      now.subtract(const Duration(days: 10, hours: 3)),
      '/feedback',
    );
    add(
      NotificationType.system,
      'Chào mừng bạn đến với PhysioCare',
      'Tài khoản của bạn đã được bác sĩ khởi tạo. Hãy cập nhật hồ sơ sức khỏe trước buổi tập đầu tiên.',
      now.subtract(const Duration(days: 42)),
      '/health-profile',
    );
    add(
      NotificationType.system,
      'Cập nhật hồ sơ sức khỏe định kỳ',
      'Đã 2 tuần kể từ lần cập nhật gần nhất. Hãy cho bác sĩ biết mức đau hiện tại của bạn.',
      now.subtract(const Duration(hours: 5)),
      '/health-profile',
    );
    return list;
  }
}
