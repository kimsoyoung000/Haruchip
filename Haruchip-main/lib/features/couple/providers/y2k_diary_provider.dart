import 'dart:convert';
import 'dart:developer' as developer;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/sample_data.dart';
import '../../../services/storage/local_store.dart';
import '../models/y2k_diary_models.dart';

String formatDateKey(DateTime date) {
  final y = date.year.toString().padLeft(4, '0');
  final m = date.month.toString().padLeft(2, '0');
  final d = date.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

Map<String, Y2KDayData> _buildDefaultY2KDiaryMap() {
  final today = DateTime.now();
  final todayKey = formatDateKey(today);

  return {
    todayKey: Y2KDayData(
      dateKey: todayKey,
      todos: [
        RoomTodo(
          id: 'todo_1',
          title: '오늘의 디데이 확인하기 💖',
          isCompleted: true,
          createdAt: today,
        ),
        RoomTodo(
          id: 'todo_2',
          title: '하루 10분 다꾸 & 일기 쓰기 🎨',
          isCompleted: true,
          createdAt: today,
        ),
        RoomTodo(
          id: 'todo_3',
          title: '소중한 사람에게 한마디 남기기 💌',
          isCompleted: false,
          createdAt: today,
        ),
      ],
      diaryText: '오늘은 하루칩 다이어리를 꾸미는 날! 슈게임 플래시 감성이 너무 귀엽고 아기자기하다 🍓✨',
      stickers: [
        const PlacedSticker(
          id: 'stk_init_1',
          stickerId: 'rf_ribbon',
          icon: '🎀',
          name: '키치 리본',
          x: 0.22,
          y: 0.18,
          scale: 1.2,
          rotation: -0.15,
        ),
        const PlacedSticker(
          id: 'stk_init_2',
          stickerId: 'rf_cherry',
          icon: '🍒',
          name: '체리',
          x: 0.78,
          y: 0.22,
          scale: 1.1,
          rotation: 0.2,
        ),
        const PlacedSticker(
          id: 'stk_init_3',
          stickerId: 'custom_tape',
          icon: '🏷️',
          name: '손글씨 테이프',
          x: 0.5,
          y: 0.82,
          scale: 1.0,
          rotation: -0.05,
          isTextTape: true,
          text: '✨ Y2K Retro Memory ✨',
          tapeColorHex: '#FFE4E6',
        ),
      ],
      soundEnabled: true,
    ),
  };
}

Map<String, Y2KDayData>? _readY2KDiaryMap(LocalStore store, String storeKey) {
  final raw = store.readString(storeKey);
  if (raw == null || raw.trim().isEmpty) return null;
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) return null;
    final restored = <String, Y2KDayData>{};
    decoded.forEach((key, value) {
      if (value is! Map) return;
      try {
        final day = Y2KDayData.fromJson(Map<String, dynamic>.from(value));
        restored[key.toString()] = day;
      } catch (e) {
        developer.log(
          'skip corrupt y2k day entry $key in $storeKey: $e',
          name: 'Haruchip.Y2KStore',
        );
      }
    });
    return restored;
  } catch (e) {
    developer.log(
      'corrupt y2k diary store $storeKey: $e',
      name: 'Haruchip.Y2KStore',
    );
    return null;
  }
}

void _writeY2KDiaryMap(
  LocalStore store,
  String storeKey,
  Map<String, Y2KDayData> data,
) {
  try {
    final encoded = jsonEncode(
      data.map((k, v) => MapEntry(k, v.toJson())),
    );
    store.writeString(storeKey, encoded);
  } catch (e) {
    developer.log(
      'failed to persist y2k diary $storeKey: $e',
      name: 'Haruchip.Y2KStore',
    );
  }
}

/// Y2K 일자별 데이터 저장소 Notifier (`localStoreProvider` 영속화)
class Y2KDiaryNotifier extends Notifier<Map<String, Y2KDayData>> {
  static final String _defaultStoreKey =
      LocalStoreKeys.y2kDiaryForCategory('default');

  @override
  Map<String, Y2KDayData> build() {
    final store = ref.watch(localStoreProvider);
    listenSelf((_, next) {
      _writeY2KDiaryMap(store, _defaultStoreKey, next);
    });
    return _readY2KDiaryMap(store, _defaultStoreKey) ??
        (showSampleData ? _buildDefaultY2KDiaryMap() : <String, Y2KDayData>{});
  }

  Y2KDayData getDayData(DateTime date) {
    final key = formatDateKey(date);
    return state[key] ??
        Y2KDayData(
          dateKey: key,
          todos: [],
          diaryText: '',
          stickers: [],
          soundEnabled: state.values.isNotEmpty ? state.values.first.soundEnabled : true,
        );
  }

  void _updateDay(String dateKey, Y2KDayData Function(Y2KDayData current) updater) {
    final current = state[dateKey] ?? Y2KDayData(dateKey: dateKey);
    final updated = updater(current);
    state = {...state, dateKey: updated};
  }

  void addTodo(DateTime date, String title) {
    if (title.trim().isEmpty) return;
    final key = formatDateKey(date);
    _updateDay(key, (day) {
      final newTodo = RoomTodo(
        id: 'todo_${DateTime.now().microsecondsSinceEpoch}',
        title: title.trim(),
        isCompleted: false,
        createdAt: DateTime.now(),
      );
      return day.copyWith(todos: [...day.todos, newTodo]);
    });
  }

  void toggleTodo(DateTime date, String id) {
    final key = formatDateKey(date);
    _updateDay(key, (day) {
      final updatedTodos = day.todos.map((t) {
        if (t.id == id) {
          return t.copyWith(isCompleted: !t.isCompleted);
        }
        return t;
      }).toList();
      return day.copyWith(todos: updatedTodos);
    });
  }

  void deleteTodo(DateTime date, String id) {
    final key = formatDateKey(date);
    _updateDay(key, (day) {
      final updatedTodos = day.todos.where((t) => t.id != id).toList();
      return day.copyWith(todos: updatedTodos);
    });
  }

  void updateDiaryText(DateTime date, String text) {
    final key = formatDateKey(date);
    _updateDay(key, (day) => day.copyWith(diaryText: text));
  }

  void addSticker(
    DateTime date,
    StickerItemModel model, {
    String? customText,
    String? tapeColor,
  }) {
    final key = formatDateKey(date);
    _updateDay(key, (day) {
      final newSticker = PlacedSticker(
        id: 'stk_${DateTime.now().microsecondsSinceEpoch}',
        stickerId: model.id,
        icon: model.icon,
        name: model.name,
        x: 0.5,
        y: 0.45,
        scale: 1.0,
        rotation: 0.0,
        zIndex: day.stickers.length,
        isTextTape: model.isTape || customText != null,
        text: customText,
        tapeColorHex: tapeColor ?? model.defaultTapeColor,
      );
      return day.copyWith(stickers: [...day.stickers, newSticker]);
    });
  }

  void updateSticker(DateTime date, PlacedSticker sticker) {
    final key = formatDateKey(date);
    _updateDay(key, (day) {
      final updatedList = day.stickers.map((s) {
        if (s.id == sticker.id) return sticker;
        return s;
      }).toList();
      return day.copyWith(stickers: updatedList);
    });
  }

  void deleteSticker(DateTime date, String id) {
    final key = formatDateKey(date);
    _updateDay(key, (day) {
      final updatedList = day.stickers.where((s) => s.id != id).toList();
      return day.copyWith(stickers: updatedList);
    });
  }

  void clearCanvas(DateTime date) {
    final key = formatDateKey(date);
    _updateDay(key, (day) => day.copyWith(stickers: []));
  }

  void toggleSound(DateTime date) {
    final key = formatDateKey(date);
    _updateDay(key, (day) => day.copyWith(soundEnabled: !day.soundEnabled));
  }
}

final y2kDiaryProvider = NotifierProvider<Y2KDiaryNotifier, Map<String, Y2KDayData>>(
  Y2KDiaryNotifier.new,
);

/// 고유 `categoryId`별로 완전히 독립 저장되는 Y2K 다이어리 Notifier (`.family(categoryId)`)
class ScopedY2KDiaryNotifier
    extends FamilyNotifier<Map<String, Y2KDayData>, String> {
  String get _storeKey => LocalStoreKeys.y2kDiaryForCategory(arg);

  @override
  Map<String, Y2KDayData> build(String arg) {
    final store = ref.watch(localStoreProvider);
    listenSelf((_, next) {
      _writeY2KDiaryMap(store, _storeKey, next);
    });
    return _readY2KDiaryMap(store, _storeKey) ?? const <String, Y2KDayData>{};
  }

  void _updateDay(
    String dateKey,
    Y2KDayData Function(Y2KDayData current) updater,
  ) {
    final current = state[dateKey] ?? Y2KDayData(dateKey: dateKey);
    state = {...state, dateKey: updater(current)};
  }

  void addTodo(DateTime date, String title) {
    if (title.trim().isEmpty) return;
    final key = formatDateKey(date);
    _updateDay(
      key,
      (day) => day.copyWith(
        todos: [
          ...day.todos,
          RoomTodo(
            id: 'todo_${DateTime.now().microsecondsSinceEpoch}',
            title: title.trim(),
            isCompleted: false,
            createdAt: DateTime.now(),
          ),
        ],
      ),
    );
  }

  void updateDiaryText(DateTime date, String text) {
    _updateDay(formatDateKey(date), (day) => day.copyWith(diaryText: text));
  }
}

final y2kDiaryByCategoryProvider = NotifierProvider.family<
    ScopedY2KDiaryNotifier, Map<String, Y2KDayData>, String>(
  ScopedY2KDiaryNotifier.new,
);

/// 현재 선택된 Y2K 다이어리 날짜
final selectedDiaryDateProvider = StateProvider<DateTime>((ref) => DateTime.now());

/// 현재 선택된 날짜의 DayData
final currentDayDataProvider = Provider<Y2KDayData>((ref) {
  final date = ref.watch(selectedDiaryDateProvider);
  final allData = ref.watch(y2kDiaryProvider);
  final key = formatDateKey(date);
  return allData[key] ?? Y2KDayData(dateKey: key);
});
