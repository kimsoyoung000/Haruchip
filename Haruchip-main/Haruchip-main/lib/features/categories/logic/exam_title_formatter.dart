/// 시험/자격증 타이틀 및 일정 서브타이틀 클린 포맷터.
///
/// 괄호 중첩(`((...))`), 중복된 시험명, 불필요한 영문/기관/날짜 표기를 정리해
/// - 1줄 메인 텍스트: 핵심 시험명 + 일정명 (예: `토플 · 본시험`, `정보처리기사 · 실기시험`)
/// - 2줄 서브 텍스트: 회차 및 날짜/시간 (예: `2026년 12월 정기 · 12.19 (토) 08:30`)
/// 형태로 일관되게 노출한다.
class ExamTitleFormatter {
  ExamTitleFormatter._();

  static const List<String> _weekdaysKo = ['월', '화', '수', '목', '금', '토', '일'];

  /// 괄호 중첩을 안전하게 제거하고 최상위 괄호 그룹들을 분리한다.
  static ({String baseName, String? roundInfo}) parseExamTitle(String rawTitle) {
    final trimmed = rawTitle.trim();
    if (trimmed.isEmpty) {
      return (baseName: '', roundInfo: null);
    }

    // 최상위 괄호 블록 추출 (중첩 괄호 포함)
    final topGroups = <String>[];
    final baseBuffer = StringBuffer();
    int depth = 0;
    final groupBuffer = StringBuffer();

    for (int i = 0; i < trimmed.length; i++) {
      final ch = trimmed[i];
      if (ch == '(') {
        if (depth == 0) {
          groupBuffer.clear();
        } else {
          groupBuffer.write(ch);
        }
        depth++;
      } else if (ch == ')') {
        if (depth > 0) {
          depth--;
          if (depth == 0) {
            final g = groupBuffer.toString().trim();
            if (g.isNotEmpty) topGroups.add(g);
          } else {
            groupBuffer.write(ch);
          }
        }
      } else {
        if (depth == 0) {
          baseBuffer.write(ch);
        } else {
          groupBuffer.write(ch);
        }
      }
    }

    var base = baseBuffer.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
    // 앞쪽 연도 프리픽스 정리 (예: '2026 정보처리기사 2회차' -> base에서 회차 분리)
    String? extractedRound;

    for (final g in topGroups) {
      // 내부의 날짜 괄호 `(2026.12.19)`, `(2026.11.28 토)` 등 제거
      final withoutNestedDates = g
          .replaceAll(RegExp(r'\(\s*\d{4}\.\d{1,2}\.\d{1,2}[^)]*\)'), '')
          .replaceAll(RegExp(r'\(\s*\d{1,2}\.\d{1,2}[^)]*\)'), '')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();

      // 회차/정기/상시/학기 정보를 담은 괄호 그룹을 우선 roundInfo로 채택
      final looksLikeRound = RegExp(
        r'(\d+회|회차|정기|상시|주차|학기|차\b|수능|모의평가|시험)',
      ).hasMatch(withoutNestedDates);

      if (looksLikeRound && withoutNestedDates.isNotEmpty) {
        extractedRound = withoutNestedDates
            .replaceAll(RegExp(r'정기시험$'), '정기')
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();
      }
    }

    if (base.isEmpty && topGroups.isNotEmpty) {
      base = topGroups.first;
    }

    return (baseName: base, roundInfo: extractedRound);
  }

  /// 시험명에서 괄호/기관명 등을 제거한 핵심 시험명
  static String cleanExamName(String rawExamTitle) {
    return parseExamTitle(rawExamTitle).baseName;
  }

  /// 시험명에서 추출한 회차 정보 (없으면 null)
  static String? extractRoundLabel(String rawExamTitle) {
    return parseExamTitle(rawExamTitle).roundInfo;
  }

  /// 일정명에서 중복 시험명/괄호 부가설명 정리 (예: '토플 본시험 (센터/Home)' -> '본시험')
  static String cleanStageName(String rawStageName, {String? examBaseName}) {
    var s = rawStageName.trim();
    if (s.isEmpty) return '';

    // 괄호 부가설명 제거 (예: '(CBT)', '(필답형)', '(센터/Home)', '(시험 2일전)')
    s = s.replaceAll(RegExp(r'\([^)]*\)'), '').replaceAll(RegExp(r'\s+'), ' ').trim();

    // 앞쪽에 시험명이 중복되어 있으면 제거 (예: '토플 본시험' -> '본시험', '토익 정기시험일' -> '정기시험일')
    if (examBaseName != null && examBaseName.isNotEmpty) {
      final firstToken = examBaseName.split(' ').first;
      if (firstToken.length >= 2 && s.startsWith('$firstToken ')) {
        final stripped = s.substring(firstToken.length).trim();
        if (stripped.isNotEmpty) {
          s = stripped;
        }
      }
    }

    // 흔한 축약 접두어 중복 제거 (예: '컴활 필기 시험일' -> '필기 시험일')
    if (examBaseName != null &&
        examBaseName.contains('컴퓨터활용능력') &&
        s.startsWith('컴활 ')) {
      s = s.substring(3).trim();
    }

    return s;
  }

  /// 1줄 메인 텍스트: `핵심 시험명 · 일정명` (예: `토플 · 본시험`, `정보처리기사 · 실기 시험`)
  static String formatStageTitle(String rawExamTitle, String rawStageName) {
    final base = cleanExamName(rawExamTitle);
    final stage = cleanStageName(rawStageName, examBaseName: base);
    if (base.isEmpty) return stage;
    if (stage.isEmpty) return base;
    return '$base · $stage';
  }

  /// 2줄 서브 텍스트: `회차 · MM.DD (요일) HH:MM` (예: `2026년 12월 정기 · 12.19 (토) 08:30`)
  static String formatStageSubtitle({
    required String examTitle,
    required DateTime date,
    DateTime? endDate,
    String? testTime,
  }) {
    final round = extractRoundLabel(examTitle);
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    final wd = _weekdaysKo[date.weekday - 1];

    String datePart = '$m.$d ($wd)';
    if (endDate != null) {
      final em = endDate.month.toString().padLeft(2, '0');
      final ed = endDate.day.toString().padLeft(2, '0');
      final ewd = _weekdaysKo[endDate.weekday - 1];
      datePart = '$m.$d~$em.$ed ($ewd)';
    }

    String? timePart;
    if (testTime != null && testTime.trim().isNotEmpty) {
      // '08:30 입실완료 (09:00~11:00 시험)' -> '08:30' 등 핵심 시각 추출
      final timeMatch = RegExp(r'\d{1,2}:\d{2}').firstMatch(testTime);
      timePart = timeMatch != null ? timeMatch.group(0) : testTime.trim();
    }

    final parts = <String>[];
    if (round != null && round.isNotEmpty) {
      parts.add(round);
    }
    parts.add(timePart != null ? '$datePart $timePart' : datePart);
    return parts.join(' · ');
  }

  /// 레거시 `PlanItem.title` (예: `[토플 (TOEFL iBT) (2026년 12월 정기시험 (2026.12.19))] 토플 본시험`) 정리
  static String cleanPlanItemTitle(String rawPlanTitle) {
    final trimmed = rawPlanTitle.trim();
    if (trimmed.isEmpty) return '';

    // `[examTitle] stageName` 패턴 분해
    final bracketMatch = RegExp(r'^\[(.+)\]\s*(.+)$').firstMatch(trimmed);
    if (bracketMatch != null) {
      final examPart = bracketMatch.group(1) ?? '';
      final stagePart = bracketMatch.group(2) ?? '';
      return formatStageTitle(examPart, stagePart);
    }

    // `examTitle · stageName` 패턴 분해
    if (trimmed.contains('·')) {
      final idx = trimmed.lastIndexOf('·');
      final left = trimmed.substring(0, idx).trim();
      final right = trimmed.substring(idx + 1).trim();
      return formatStageTitle(left, right);
    }

    return cleanExamName(trimmed);
  }
}
