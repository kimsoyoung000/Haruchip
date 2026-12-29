/// 알림 센터(haruchip_app.html openModal('notificationModal'), 683~706줄)
/// 에 뜨는 알림 1건. 로컬 영속화를 위해 JSON 직렬화(`toJson`/`fromJson`)를 지원한다.
class NotificationItem {
  const NotificationItem({
    required this.id,
    required this.title,
    required this.body,
  });

  final String id;

  /// 이모지 포함 제목. 예: "🎉 1주년 기념일 D-15".
  final String title;

  /// 본문 설명. 예: "커플룸에서 다가오는 기념일을 확인하세요!".
  final String body;

  NotificationItem copyWith({
    String? id,
    String? title,
    String? body,
  }) {
    return NotificationItem(
      id: id ?? this.id,
      title: title ?? this.title,
      body: body ?? this.body,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'body': body,
      };

  factory NotificationItem.fromJson(Map<String, dynamic> json) {
    final id = (json['id'] as String?)?.trim() ?? '';
    final title = (json['title'] as String?) ?? '';
    final body = (json['body'] as String?) ?? '';
    if (id.isEmpty) {
      throw const FormatException('NotificationItem id is empty');
    }
    return NotificationItem(
      id: id,
      title: title,
      body: body,
    );
  }
}
