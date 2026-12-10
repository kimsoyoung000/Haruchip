import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/schedule_room.dart';

/// 송금 방법 UI. 이 단계에서는 실제 간편송금 API/딥링크를 실행하지 않는다.
class SettlementTransferScreen extends StatelessWidget {
  const SettlementTransferScreen({
    super.key,
    required this.recipient,
    required this.amount,
    this.provider,
  });

  final RoomMember recipient;
  final int amount;
  final String? provider;

  @override
  Widget build(BuildContext context) {
    final bank = recipient.payoutBankName?.trim() ?? '';
    final account = recipient.payoutAccountNumber?.trim() ?? '';
    final holder = recipient.payoutAccountHolder?.trim() ?? '';
    final hasAccount = bank.isNotEmpty && account.isNotEmpty && holder.isNotEmpty;
    return Scaffold(
      appBar: AppBar(title: Text(provider == null ? '송금하기' : '$provider 송금')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text('받는 분: ${recipient.name}', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            Text('$amount원', style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 24),
            const Text('등록된 송금 계좌', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (hasAccount) ...[
                      Text(bank),
                      SelectableText(account),
                      Text('예금주: $holder'),
                      TextButton(
                        onPressed: () async {
                          await Clipboard.setData(ClipboardData(text: account));
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('계좌번호를 복사했어요.')));
                          }
                        },
                        child: const Text('계좌번호 복사'),
                      ),
                    ] else ...[
                      const Text('은행명: 미등록'),
                      const Text('계좌번호: 미등록'),
                      const Text('예금주: 미등록'),
                      const SizedBox(height: 8),
                      const Text('등록된 계좌 정보가 없습니다.'),
                      const Text('받는 분이 송금 계좌를 등록하면 여기에 표시돼요.'),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            if (provider == null) ...[
              for (final method in ['토스', '카카오'])
                OutlinedButton(
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => SettlementTransferScreen(recipient: recipient, amount: amount, provider: method),
                  )),
                  child: Text('$method로 송금하기'),
                ),
              const Text('송금 수단 연결 준비 중입니다. 실제 송금은 각 앱에서 직접 확인해 주세요.'),
            ] else ...[
              Text('$provider 송금 연결 준비 중', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              const Text('현재는 송금 안내 화면입니다. 돈이 이체되거나 송금 완료로 처리되지 않습니다.'),
              if (hasAccount) const Text('계좌를 복사한 다음 해당 앱에서 예금주와 금액을 확인해 주세요.'),
            ],
          ],
        ),
      ),
    );
  }
}
