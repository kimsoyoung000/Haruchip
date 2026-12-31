import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../design_system/app_spacing.dart';
import '../../../design_system/colors.dart';
import '../../../design_system/layout_tokens.dart';
import '../../../design_system/typography.dart';
import '../../../shared/widgets/app_skeleton.dart';
import '../logic/money_format.dart';
import '../logic/receipt_ocr_parser.dart';
import '../logic/remittance_links.dart';
import '../logic/settlement_calculator.dart';
import '../models/schedule_room.dart';
import '../providers/schedule_room_provider.dart';
import 'settlement_transfer_screen.dart';
import '../../../shared/widgets/app_modal_bottom_sheet.dart';

/// 정산 금액 입력 문자열을 검증해 1원 이상의 양수 정수로 반환한다.
/// 음수, 0, 빈 문자열, 비숫자 입력은 null을 반환한다.
int? parsePositiveSettlementAmount(String raw) {
  final cleaned = raw.replaceAll(',', '').trim();
  if (cleaned.isEmpty) return null;
  final value = int.tryParse(cleaned);
  if (value == null || value <= 0) return null;
  return value;
}

/// 다차수 & 예외 공제 스마트 정산 화면
class SettlementScreen extends ConsumerStatefulWidget {
  const SettlementScreen({super.key, required this.roomId});

  final String roomId;

  @override
  ConsumerState<SettlementScreen> createState() => _SettlementScreenState();
}

class _SettlementScreenState extends ConsumerState<SettlementScreen> {
  Color _hexToColor(String hex) {
    final clean = hex.replaceAll('#', '').trim();
    final full = clean.length == 6
        ? 'FF$clean'
        : (clean.length == 8 ? clean : 'FFE2E8F0');
    return Color(int.tryParse(full, radix: 16) ?? 0xFFE2E8F0);
  }

  /// 내가 송금 받을 정보(계좌 / 카카오페이 송금코드 링크) 등록 — 같은 방 멤버에게만 보인다.
  void _showPayoutSheet(ScheduleRoom room, RoomMember me) {
    final bankCtrl = TextEditingController(text: me.payoutBankName ?? '');
    final accountCtrl = TextEditingController(text: me.payoutAccountNumber ?? '');
    final holderCtrl = TextEditingController(text: me.payoutAccountHolder ?? '');
    final kakaoCtrl = TextEditingController(text: me.payoutKakaoPayLink ?? '');
    String? error;

    showAppModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      clipBehavior: Clip.antiAlias,
      builder: (ctx) => StatefulBuilder(
        builder: (modalCtx, setModalState) => Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.lg,
            AppSpacing.lg,
            MediaQuery.viewInsetsOf(modalCtx).bottom + AppSpacing.xl,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '내 송금 받을 정보',
                        style: AppTypography.sectionTitle,
                      ),
                    ),
                    IconButton(
                      tooltip: '닫기',
                      constraints: const BoxConstraints(
                        minWidth: AppSpacing.minTouchTarget,
                        minHeight: AppSpacing.minTouchTarget,
                      ),
                      onPressed: () => dismissBottomSheetSafely(ctx),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                Text(
                  '이 모임방 멤버에게만 보여요. 등록하면 멤버들이 토스·카카오페이로 바로 보낼 수 있어요.',
                  style: AppTypography.label.copyWith(color: const Color(0xFF64748B)),
                ),
                const SizedBox(height: AppSpacing.lg),
                TextField(controller: bankCtrl, decoration: const InputDecoration(labelText: '은행 (예: 토스뱅크, 국민)')),
                TextField(
                  controller: accountCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9-]'))],
                  decoration: const InputDecoration(labelText: '계좌번호'),
                ),
                TextField(controller: holderCtrl, decoration: const InputDecoration(labelText: '예금주')),
                const SizedBox(height: 12),
                TextField(
                  controller: kakaoCtrl,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: '카카오페이 송금코드 링크 (선택)',
                    hintText: 'https://qr.kakaopay.com/…',
                    helperText: '카카오페이 앱 → 송금 → 송금코드 → 링크 복사',
                  ),
                ),
                if (error != null) ...[
                  const SizedBox(height: 10),
                  Text(error!, style: const TextStyle(color: Color(0xFFDC2626), fontSize: 12)),
                ],
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () {
                    final msg = validatePayoutInput(
                      bankName: bankCtrl.text,
                      accountNumber: accountCtrl.text,
                      accountHolder: holderCtrl.text,
                      kakaoPayLink: kakaoCtrl.text,
                    );
                    if (msg != null) {
                      setModalState(() => error = msg);
                      return;
                    }
                    String? v(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
                    ref.read(scheduleRoomsProvider.notifier).updateMyPayout(
                          roomId: room.id,
                          uid: me.uid,
                          bankName: v(bankCtrl),
                          accountNumber: v(accountCtrl),
                          accountHolder: v(holderCtrl),
                          kakaoPayLink: v(kakaoCtrl),
                        );
                    Navigator.of(ctx).pop();
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('송금 받을 정보를 저장했어요.')),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(0, AppSpacing.minTouchTarget),
                  ),
                  child: const Text('저장'),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, AppSpacing.minTouchTarget),
                  ),
                  child: const Text('닫기'),
                ),
              ],
            ),
          ),
        ),
      ),
    ).whenComplete(() {
      _disposeAfterSheetClose([bankCtrl, accountCtrl, holderCtrl, kakaoCtrl]);
    });
  }

  void _showAddRoundDialog(ScheduleRoom room, {SettlementRound? existing}) {
    final titleController = TextEditingController(text: existing?.title ?? '${room.rounds.length + 1}차 ');
    final amountController = TextEditingController(text: existing?.totalAmount.toString());
    final memberUids = room.members.map((m) => m.uid).toSet();
    String selectedPayerUid =
        (existing?.payerUid != null && memberUids.contains(existing!.payerUid))
            ? existing.payerUid
            : (room.members.isNotEmpty ? room.members.first.uid : '');
    final existingAttendees =
        existing?.attendeeUids.where(memberUids.contains).toSet();
    final selectedAttendees =
        (existingAttendees != null && existingAttendees.isNotEmpty)
            ? existingAttendees
            : memberUids.toSet();

    final exceptionNameController = TextEditingController();
    final exceptionAmountController = TextEditingController();
    final exemptMembers = <String>{};
    final tempExceptions = <SettlementException>[...?existing?.exceptions];
    bool readingReceipt = false;
    String? receiptMessage;
    String? exceptionError;
    String? roundValidationError;

    showAppModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (modalCtx, setModalState) {
          return Container(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(modalCtx).height * 0.90,
            ),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                children: [
                  Center(
                    child: Container(
                      margin: const EdgeInsets.only(top: 10, bottom: 8),
                      width: 38,
                      height: 4.5,
                      decoration: BoxDecoration(
                        color: const Color(0xFFCBD5E1),
                        borderRadius: BorderRadius.circular(2.5),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                      vertical: AppSpacing.sm,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          existing == null ? '🧾 정산 차수 추가' : '🧾 정산 차수 수정',
                          style: AppTypography.sectionTitle,
                        ),
                        IconButton(
                          tooltip: '닫기',
                          constraints: const BoxConstraints(
                            minWidth: AppSpacing.minTouchTarget,
                            minHeight: AppSpacing.minTouchTarget,
                          ),
                          onPressed: () => dismissBottomSheetSafely(modalCtx),
                          icon: const Icon(Icons.close_rounded, size: 22, color: Colors.grey),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1, color: Color(0xFFF1F5F9)),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('영수증 · 카드 결제내역', style: TextStyle(fontWeight: FontWeight.bold)),
                          for (final source in [ImageSource.camera, ImageSource.gallery])
                            OutlinedButton.icon(
                              icon: Icon(source == ImageSource.camera ? Icons.camera_alt_outlined : Icons.photo_library_outlined),
                              label: Text(source == ImageSource.camera ? '영수증 촬영' : '결제내역 캡처 선택'),
                              onPressed: readingReceipt ? null : () async {
                                setModalState(() { readingReceipt = true; receiptMessage = null; });
                                try {
                                  final image = await ImagePicker().pickImage(source: source, maxWidth: 2000);
                                  if (image == null || !modalCtx.mounted) return;
                                  final text = await const MethodChannel('com.haruchip.app/receipt_ocr').invokeMethod<String>('recognize', {'path': image.path});
                                  if (!modalCtx.mounted) return;
                                  final drafts = parseReceiptDrafts(text ?? '');
                                  if (drafts.isEmpty) {
                                    setModalState(() => receiptMessage = '금액을 인식하지 못했어요. 직접 입력해 주세요.');
                                    return;
                                  }
                                  final draft = await showDialog<ReceiptDraft>(context: modalCtx, builder: (ctx) => SimpleDialog(
                                    title: const Text('정산에 사용할 결제금액 선택'),
                                    children: [
                                      for (final item in drafts)
                                        SimpleDialogOption(onPressed: () => Navigator.pop(ctx, item), child: Text('${item.title.isEmpty ? '금액 후보' : item.title} · ${formatWon(item.amount)}')),
                                      SimpleDialogOption(onPressed: () => Navigator.pop(ctx), child: const Text('직접 입력')),
                                    ],
                                  ));
                                  if (draft == null || !modalCtx.mounted) return;
                                  setModalState(() {
                                    amountController.text = draft.amount.toString();
                                    if (draft.title.isNotEmpty) titleController.text = '${existing?.roundNumber ?? room.rounds.length + 1}차 ${draft.title}';
                                    receiptMessage = '인식 결과를 원본과 대조한 뒤 수정하고 저장해 주세요. 취소·환불 및 중복 결제도 확인하세요.';
                                  });
                                } catch (_) {
                                  if (modalCtx.mounted) setModalState(() => receiptMessage = '이 기기에서 이미지 인식이 어렵습니다. 직접 입력해 주세요.');
                                } finally {
                                  if (modalCtx.mounted) setModalState(() => readingReceipt = false);
                                }
                              },
                            ),
                          if (readingReceipt) const LinearProgressIndicator(),
                          if (receiptMessage != null) Text(receiptMessage!),
                          const SizedBox(height: 14),
                          const Text('차수 이름', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF64748B))),
                          const SizedBox(height: 6),
                          TextField(
                            controller: titleController,
                            decoration: InputDecoration(
                              hintText: '예: 1차 삼겹살, 2차 맥주창고',
                              filled: true,
                              fillColor: const Color(0xFFF8FAFC),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                          ),
                          const SizedBox(height: 14),

                          const Text('총 결제 금액 (원)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF64748B))),
                          const SizedBox(height: 6),
                          TextField(
                            controller: amountController,
                            keyboardType: TextInputType.number,
                            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9,-]'))],
                            decoration: InputDecoration(
                              hintText: '예: 85000',
                              filled: true,
                              fillColor: const Color(0xFFF8FAFC),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                          ),
                          const SizedBox(height: 14),

                          const Text('결제한 멤버', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF64748B))),
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFFCBD5E1)),
                            ),
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<String>(
                                isExpanded: true,
                                value: selectedPayerUid,
                                items: room.members.map((m) {
                                  return DropdownMenuItem(
                                    value: m.uid,
                                    child: Text('${m.icon} ${m.name}'),
                                  );
                                }).toList(),
                                onChanged: (val) {
                                  if (val != null) setModalState(() => selectedPayerUid = val);
                                },
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),

                          const Text('참석 멤버 선택', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF64748B))),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            children: room.members.map((m) {
                              final isSelected = selectedAttendees.contains(m.uid);
                              return FilterChip(
                                label: Text('${m.icon} ${m.name}'),
                                selected: isSelected,
                                onSelected: (sel) {
                                  setModalState(() {
                                    if (sel) {
                                      selectedAttendees.add(m.uid);
                                    } else {
                                      if (selectedAttendees.length > 1) {
                                        selectedAttendees.remove(m.uid);
                                      }
                                    }
                                  });
                                },
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 18),

                          // Exceptions section
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Expanded(
                                child: Text(
                                  '특정 항목 예외 공제 (술값 등)',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF64748B)),
                                ),
                              ),
                              TextButton.icon(
                                onPressed: () {
                                  final title = exceptionNameController.text.trim();
                                  final parsedAmount = parsePositiveSettlementAmount(
                                    exceptionAmountController.text,
                                  );
                                  if (title.isEmpty) {
                                    setModalState(() {
                                      exceptionError = '예외 항목명을 입력해 주세요.';
                                    });
                                    return;
                                  }
                                  if (parsedAmount == null) {
                                    setModalState(() {
                                      exceptionError =
                                          '예외 공제 금액은 1원 이상의 양수로 입력해 주세요.';
                                    });
                                    return;
                                  }
                                  setModalState(() {
                                    exceptionError = null;
                                    tempExceptions.add(SettlementException(
                                      id: 'exp-${DateTime.now().microsecondsSinceEpoch}',
                                      title: title,
                                      amount: parsedAmount,
                                      exemptMemberUids: exemptMembers.toList(),
                                    ));
                                    exceptionNameController.clear();
                                    exceptionAmountController.clear();
                                    exemptMembers.clear();
                                  });
                                },
                                icon: const Icon(Icons.add, size: 14),
                                label: const Text('예외 추가', style: TextStyle(fontSize: 12)),
                              ),
                            ],
                          ),
                          Row(
                            children: [
                              Expanded(
                                flex: 3,
                                child: TextField(
                                  controller: exceptionNameController,
                                  decoration: InputDecoration(
                                    hintText: '항목명 (예: 술값)',
                                    filled: true,
                                    fillColor: const Color(0xFFF8FAFC),
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                flex: 2,
                                child: TextField(
                                  controller: exceptionAmountController,
                                  keyboardType: TextInputType.number,
                                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9,-]'))],
                                  decoration: InputDecoration(
                                    hintText: '금액',
                                    filled: true,
                                    fillColor: const Color(0xFFF8FAFC),
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (exceptionError != null) ...[
                            const SizedBox(height: 6),
                            Text(
                              exceptionError!,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFFDC2626),
                              ),
                            ),
                          ],
                          const SizedBox(height: 6),
                          const Text('비참여(미부담) 멤버 선택:', style: TextStyle(fontSize: 11, color: Color(0xFF64748B))),
                          Wrap(
                            spacing: 6,
                            children: room.members.map((m) {
                              final isExempt = exemptMembers.contains(m.uid);
                              return FilterChip(
                                label: Text('${m.icon} ${m.name} 제외'),
                                selected: isExempt,
                                onSelected: (sel) {
                                  setModalState(() {
                                    if (sel) {
                                      exemptMembers.add(m.uid);
                                    } else {
                                      exemptMembers.remove(m.uid);
                                    }
                                  });
                                },
                              );
                            }).toList(),
                          ),

                          if (tempExceptions.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            for (int idx = 0; idx < tempExceptions.length; idx++)
                              Container(
                                margin: const EdgeInsets.only(bottom: 6),
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFEF2F2),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '${tempExceptions[idx].name}: ${formatWon(tempExceptions[idx].amount)} (${tempExceptions[idx].exemptMemberUids.length}명 제외)',
                                        style: const TextStyle(fontSize: 12, color: Color(0xFF991B1B), fontWeight: FontWeight.w600),
                                      ),
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.close, size: 16, color: Color(0xFF991B1B)),
                                      onPressed: () => setModalState(() => tempExceptions.removeAt(idx)),
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (roundValidationError != null) ...[
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Text(
                              roundValidationError!,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFFDC2626),
                              ),
                            ),
                          ),
                        ],
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: readingReceipt ? null : () {
                              final title = titleController.text.trim();
                              final totalAmt = parsePositiveSettlementAmount(
                                amountController.text,
                              );
                              if (title.isEmpty) {
                                setModalState(() {
                                  roundValidationError = '차수 이름을 입력해 주세요.';
                                });
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('⚠️ 차수 이름을 입력해 주세요.')),
                                );
                                return;
                              }
                              if (totalAmt == null) {
                                setModalState(() {
                                  roundValidationError =
                                      '총 결제 금액은 1원 이상의 양수로 입력해 주세요.';
                                });
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('⚠️ 총 결제 금액은 1원 이상의 양수로 입력해 주세요.'),
                                  ),
                                );
                                return;
                              }
                              if (tempExceptions.any((e) => e.amount <= 0)) {
                                setModalState(() {
                                  roundValidationError =
                                      '예외 공제 금액은 1원 이상의 양수여야 합니다.';
                                });
                                return;
                              }
                              final totalExceptionAmt = tempExceptions.fold<int>(
                                0,
                                (sum, e) => sum + e.amount,
                              );
                              if (totalExceptionAmt > totalAmt) {
                                setModalState(() {
                                  roundValidationError =
                                      '예외 공제 합계(${formatWon(totalExceptionAmt)})가 총 결제 금액(${formatWon(totalAmt)})을 초과할 수 없습니다.';
                                });
                                return;
                              }

                              final newRound = SettlementRound(
                                id: existing?.id ?? 'round-${DateTime.now().microsecondsSinceEpoch}',
                                roundNumber: existing?.roundNumber ?? room.rounds.length + 1,
                                title: title,
                                payerUid: selectedPayerUid,
                                totalAmount: totalAmt,
                                attendeeUids: selectedAttendees.toList(),
                                exceptions: tempExceptions,
                              );

                              final updatedRounds = existing == null ? [...room.rounds, newRound] : [for (final r in room.rounds) if (r.id == existing.id) newRound else r];
                              ref.read(scheduleRoomsProvider.notifier).saveMultiRoundSettlement(room.id, updatedRounds);
                              Navigator.of(modalCtx).pop();
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.chipYellowBg,
                              foregroundColor: AppColors.chipYellowText,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                              elevation: 0,
                            ),
                            child: const Text('차수 저장하기', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    ).whenComplete(() {
      // 시트 닫힘 애니메이션이 끝나기 전에 폐기하면 TextField 가 폐기된 컨트롤러를 다시 쓴다
      _disposeAfterSheetClose([
        titleController,
        amountController,
        exceptionNameController,
        exceptionAmountController,
      ]);
    });
  }

  /// 바텀시트 닫힘 애니메이션(약 0.2~0.3초)이 끝난 뒤에 컨트롤러를 폐기한다.
  void _disposeAfterSheetClose(List<TextEditingController> controllers) {
    Future<void>.delayed(const Duration(milliseconds: 350), () {
      for (final c in controllers) {
        c.dispose();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final rooms = ref.watch(scheduleRoomsProvider);
    final isRoomsLoading = ref.watch(scheduleRoomsLoadingProvider);
    final hasRoom = rooms.any((r) => r.id == widget.roomId);
    final room = rooms.firstWhere(
      (r) => r.id == widget.roomId,
      orElse: () => ScheduleRoom(
        id: widget.roomId,
        name: '정산',
        inviteCode: '-',
        members: const [],
        dates: const {},
      ),
    );

    if (isRoomsLoading && !hasRoom) {
      return Scaffold(
        backgroundColor: AppColors.cleanCanvasBg,
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0,
          foregroundColor: const Color(0xFF0F172A),
          title: Text(
            '스마트 정산',
            style: AppTypography.sectionTitle.copyWith(
              color: const Color(0xFF0F172A),
            ),
          ),
        ),
        body: const SafeArea(child: SettlementSkeleton()),
      );
    }

    final multiResult = calculateMultiRoundSettlement(
      rounds: room.rounds,
      members: room.members,
    );

    String nameOf(String uid) {
      final match = room.members.where((m) => m.uid == uid);
      return match.isEmpty ? uid : match.first.name;
    }

    String iconOf(String uid) {
      final match = room.members.where((m) => m.uid == uid);
      return match.isEmpty ? '👤' : match.first.icon;
    }

    return Scaffold(
      backgroundColor: AppColors.cleanCanvasBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        foregroundColor: const Color(0xFF0F172A),
        title: Text(
          '${room.name} 스마트 정산',
          style: AppTypography.sectionTitle.copyWith(
            color: const Color(0xFF0F172A),
          ),
        ),
        actions: [
          IconButton(
            tooltip: '차수 추가',
            constraints: const BoxConstraints(
              minWidth: AppSpacing.minTouchTarget,
              minHeight: AppSpacing.minTouchTarget,
            ),
            icon: const Icon(Icons.add_circle_outline_rounded, size: 22),
            onPressed: () => _showAddRoundDialog(room),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: AppLayoutTokens.detailScreenPadding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Grand Total Header Card
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: const Color(0xFF0F172A),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          '총 모임 지출액',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF94A3B8)),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '총 ${room.rounds.length}개 차수',
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      formatWon(multiResult.grandTotal),
                      style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: Colors.white),
                    ),
                    const SizedBox(height: 12),
                    const Divider(height: 1, color: Color(0xFF334155)),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            '참여 인원: ${room.members.length}명',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, color: Color(0xFFCBD5E1)),
                          ),
                        ),
                        const SizedBox(width: 8),
                        InkWell(
                          onTap: () => _showAddRoundDialog(room),
                          child: const Row(
                            children: [
                              Icon(Icons.add_rounded, size: 14, color: Colors.amberAccent),
                              SizedBox(width: 4),
                              Text(
                                '차수 추가하기',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.amberAccent),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),

              // Multi-Rounds Breakdown
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '차수별 지출 내역 (${room.rounds.length})',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              if (room.rounds.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: const Center(
                    child: Text('등록된 정산 차수가 없습니다. [차수 추가하기]를 눌러 등록해보세요.', style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8))),
                  ),
                )
              else
                for (int i = 0; i < room.rounds.length; i++) ...[
                  () {
                    final r = room.rounds[i];
                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  r.title,
                                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                                ),
                              ),
                              if (room.members.any((m) => m.uid == ref.watch(currentUserProfileProvider).uid && m.canManageRoom))
                                IconButton(tooltip: '차수 수정', onPressed: () => _showAddRoundDialog(room, existing: r), icon: const Icon(Icons.edit_outlined)),
                              const SizedBox(width: 8),
                              Text(
                                formatWon(r.totalAmount),
                                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '결제자: ${iconOf(r.payerUid)} ${nameOf(r.payerUid)} · 참석: ${r.attendeeUids.length}명',
                            style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                          ),
                          if (r.exceptions.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            for (final exp in r.exceptions)
                              Container(
                                margin: const EdgeInsets.only(top: 2),
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFEF2F2),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  '예외 항목: ${exp.name} ${formatWon(exp.amount)} (${exp.exemptMemberUids.length}명 제외)',
                                  style: const TextStyle(fontSize: 11, color: Color(0xFFDC2626), fontWeight: FontWeight.w600),
                                ),
                              ),
                          ],
                        ],
                      ),
                    );
                  }(),
                ],

              const SizedBox(height: 22),

              // Individual Member Balances
              const Text(
                '멤버별 최종 정산 현황',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
              ),
              const SizedBox(height: 10),

              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  children: [
                    for (final d in multiResult.memberDetails)
                      _MemberBalanceRow(detail: d, dotColor: _hexToColor(d.member.colorHex)),
                    if (room.members.length < 2)
                      const Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: Text(
                          '지금은 나 혼자라 주고받을 돈이 없어요. 멤버를 초대하면 나눠서 계산해요.',
                          style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                        ),
                      ),
                  ],
                ),
              ),

              const SizedBox(height: 24),

              // 내가 송금 받을 정보 (계좌 / 카카오페이 송금코드)
              Builder(builder: (_) {
                final myUid = ref.watch(currentUserProfileProvider).uid;
                final me = room.members.where((m) => m.uid == myUid).firstOrNull;
                if (me == null) return const SizedBox.shrink();
                final hasAccount = (me.payoutAccountNumber ?? '').isNotEmpty;
                final hasKakao = isValidKakaoPayLink(me.payoutKakaoPayLink);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: OutlinedButton.icon(
                    onPressed: () => _showPayoutSheet(room, me),
                    icon: const Icon(Icons.account_balance_wallet_outlined, size: 18),
                    label: Text(
                      hasAccount || hasKakao
                          ? '내 송금 받을 정보 수정 (${[if (hasAccount) '계좌', if (hasKakao) '카카오페이'].join(' · ')})'
                          : '내 송금 받을 정보 등록',
                    ),
                  ),
                );
              }),

              // Minimum Transactions & Remittance Cards
              const Text(
                '최소 송금 안내 (스마트 매칭)',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
              ),
              const SizedBox(height: 10),

              if (multiResult.transactions.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: const Center(
                    child: Text('정산할 차액이 없습니다. 깔끔하게 완료되었습니다! 🎉', style: TextStyle(fontSize: 13, color: Color(0xFF16A34A), fontWeight: FontWeight.bold)),
                  ),
                )
              else
                for (final tx in multiResult.transactions)
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.02),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            // 이름이 길면 말줄임 — 금액(오른쪽)은 항상 다 보이게
                            Flexible(
                              child: Text(
                                '${iconOf(tx.from)} ${nameOf(tx.from)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                              ),
                            ),
                            const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 8),
                              child: Icon(Icons.arrow_forward_rounded, size: 14, color: Color(0xFF94A3B8)),
                            ),
                            Flexible(
                              child: Text(
                                '${iconOf(tx.to)} ${nameOf(tx.to)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                              ),
                            ),
                            const Spacer(),
                            Text(
                              formatWon(tx.amount),
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Color(0xFF2563EB)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        if (tx.from == ref.watch(currentUserProfileProvider).uid)
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton(
                              onPressed: () {
                                final recipient = room.members.where((m) => m.uid == tx.to).firstOrNull;
                                if (recipient == null) return;
                                Navigator.of(context).push(MaterialPageRoute<void>(
                                  builder: (_) => SettlementTransferScreen(recipient: recipient, amount: tx.amount),
                                ));
                              },
                              child: const Text('송금하기'),
                            ),
                          ),

                      ],
                    ),
                  ),

              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () {
                    final totalAmt = room.rounds.fold<int>(0, (sum, r) => sum + r.totalAmount);
                    final perMemberAmounts = <String, int>{};
                    final transferStatus = <String, bool>{};

                    for (final d in multiResult.memberDetails) {
                      if (d.netBalance < 0) {
                        perMemberAmounts[d.member.uid] = -d.netBalance;
                        transferStatus[d.member.uid] = false;
                      } else {
                        transferStatus[d.member.uid] = true;
                      }
                    }

                    final newRecord = SettlementRecord(
                      id: 'settle-rec-${DateTime.now().microsecondsSinceEpoch}',
                      roomId: room.id,
                      title: '${DateTime.now().month}/${DateTime.now().day} ${room.name} ${room.rounds.length}차 정산',
                      date: DateTime.now(),
                      totalAmount: totalAmt,
                      rounds: room.rounds,
                      payerUid: room.members.isNotEmpty ? room.members.first.uid : null,
                      attendeeUids: room.members.map((m) => m.uid).toList(),
                      perMemberAmounts: perMemberAmounts,
                      transferStatus: transferStatus,
                      createdAt: DateTime.now(),
                    );

                    ref.read(scheduleRoomsProvider.notifier).addSettlementRecord(room.id, newRecord);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('🧾 정산 영수증이 모임 장부에 성공적으로 저장되었습니다!')),
                    );
                    Navigator.of(context).pop();
                  },
                  icon: const Icon(Icons.receipt_long_rounded, size: 18),
                  label: const Text('정산 완료 및 영수증 장부에 저장', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.chipYellowBg,
                    foregroundColor: AppColors.chipYellowText,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    elevation: 0,
                  ),
                ),
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }
}

/// 멤버 한 명의 정산 결과 — 이름 / 받을·보낼 금액 / 낸 돈과 내 몫.
class _MemberBalanceRow extends StatelessWidget {
  const _MemberBalanceRow({required this.detail, required this.dotColor});

  final MemberSettlementDetail detail;
  final Color dotColor;

  @override
  Widget build(BuildContext context) {
    final net = detail.netBalance;
    final label = net > 0
        ? '${formatWon(net)} 받을 돈'
        : net < 0
            ? '${formatWon(-net)} 보낼 돈'
            : '주고받을 돈 없음';
    final color = net > 0
        ? const Color(0xFF15803D)
        : net < 0
            ? const Color(0xFFDC2626)
            : const Color(0xFF64748B);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(width: 10, height: 10, decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${detail.member.icon} ${detail.member.name}',
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(label, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: color)),
          const SizedBox(height: 2),
          Text(
            '낸 돈 ${formatWon(detail.totalPaid)} · 내 몫 ${formatWon(detail.totalOwed)}',
            style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
          ),
        ],
      ),
    );
  }
}
