import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../design_system/colors.dart';
import '../logic/money_format.dart';
import '../logic/remittance_links.dart';
import '../models/schedule_room.dart';

/// 송금하기 화면 — 받는 분의 계좌/카카오페이 송금코드로 토스·카카오페이 앱을 연다.
///
/// 하루칩은 돈을 직접 다루지 않는다. 앱을 열거나 링크를 눌러도 송금 완료로 처리하지 않으며,
/// 사용자가 각 앱에서 받는 분·금액을 확인하고 직접 보낸다(CLAUDE.md §7-6).
class SettlementTransferScreen extends StatelessWidget {
  const SettlementTransferScreen({
    super.key,
    required this.recipient,
    required this.amount,
  });

  final RoomMember recipient;
  final int amount;

  String get _bank => recipient.payoutBankName?.trim() ?? '';
  String get _account => recipient.payoutAccountNumber?.trim() ?? '';
  String get _holder => recipient.payoutAccountHolder?.trim() ?? '';
  bool get _hasAccount => _bank.isNotEmpty && _account.isNotEmpty && _holder.isNotEmpty;

  void _toast(BuildContext context, String msg) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<bool> _open(Uri uri) async {
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  Future<void> _copy(BuildContext context, String text, String msg) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (context.mounted) _toast(context, msg);
  }

  Future<void> _sendWithToss(BuildContext context) async {
    final uri = buildTossTransferUri(bankName: _bank, accountNumber: _account, amount: amount);
    if (uri == null) {
      _toast(context, '받는 분이 계좌를 등록하지 않아 토스로 바로 보낼 수 없어요.');
      return;
    }
    if (await _open(uri)) return;
    // 토스 앱이 없거나 열리지 않으면 계좌번호를 복사해 직접 붙여넣게 한다.
    if (context.mounted) {
      await _copy(context, '$_bank $_account', '토스 앱을 열지 못했어요. 계좌번호를 복사했어요.');
    }
  }

  Future<void> _sendWithKakaoPay(BuildContext context) async {
    final uri = buildKakaoPayUri(recipient.payoutKakaoPayLink);
    if (uri == null) {
      if (_hasAccount) {
        await _copy(
          context,
          '$_bank $_account',
          '카카오페이 송금코드가 없어 계좌번호를 복사했어요. 카카오페이 계좌송금에 붙여넣어 주세요.',
        );
      } else {
        _toast(context, '받는 분이 카카오페이 송금코드를 등록하지 않았어요.');
      }
      return;
    }
    // 카카오페이 송금코드 링크에는 금액을 넣을 수 없어 금액을 먼저 복사해 둔다.
    // 복사에 실패해도 송금 앱 열기는 막지 않는다.
    try {
      await Clipboard.setData(ClipboardData(text: '$amount'));
    } catch (_) {}
    final opened = await _open(uri);
    if (!context.mounted) return;
    _toast(
      context,
      opened ? '금액 ${formatWon(amount)}을 복사했어요. 카카오페이에서 붙여넣어 주세요.' : '카카오페이를 열지 못했어요.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasKakao = isValidKakaoPayLink(recipient.payoutKakaoPayLink);
    return Scaffold(
      appBar: AppBar(title: const Text('송금하기')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text('받는 분: ${recipient.name}', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Row(
              children: [
                Text(formatWon(amount), style: theme.textTheme.headlineMedium),
                IconButton(
                  tooltip: '금액 복사',
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  onPressed: () => _copy(context, '$amount', '금액을 복사했어요.'),
                ),
              ],
            ),
            const SizedBox(height: 20),
            const Text('받는 분 송금 정보', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_hasAccount) ...[
                      Text(_bank),
                      SelectableText(_account),
                      Text('예금주: $_holder'),
                      TextButton(
                        onPressed: () => _copy(context, '$_bank $_account', '계좌번호를 복사했어요.'),
                        child: const Text('계좌번호 복사'),
                      ),
                    ] else
                      const Text('등록된 계좌가 없어요.'),
                    Text(hasKakao ? '카카오페이 송금코드: 등록됨' : '카카오페이 송금코드: 미등록'),
                    if (!_hasAccount && !hasKakao) ...[
                      const SizedBox(height: 8),
                      const Text('받는 분이 정산 화면의 "내 송금 받을 정보"를 등록하면 바로 보낼 수 있어요.'),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _hasAccount ? () => _sendWithToss(context) : null,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.tossBlue,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              child: const Text('토스로 송금하기'),
            ),
            const SizedBox(height: 10),
            FilledButton(
              onPressed: (hasKakao || _hasAccount) ? () => _sendWithKakaoPay(context) : null,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.kakaoContainer,
                foregroundColor: AppColors.kakaoLabel,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              child: const Text('카카오페이로 송금하기'),
            ),
            const SizedBox(height: 16),
            Text(
              '토스·카카오페이 앱에서 받는 분과 금액을 꼭 확인한 뒤 보내 주세요. '
              '하루칩은 돈을 직접 보내지 않으며, 앱을 연 것만으로 송금 완료 처리되지 않아요.',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
