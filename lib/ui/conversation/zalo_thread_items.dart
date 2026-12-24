import 'dart:math';

import 'package:flutter/material.dart';

import '../../app/strings.dart';
import '../../app/theme.dart';
import '../../app/zalo_image_strings.dart';
import '../../app/zalo_strings.dart';
import '../../core/failure.dart';
import '../../models/outgoing_attachment.dart';
import '../../models/zalo.dart';
import '../common/failure_text.dart';
import 'conversation_banner.dart';
import 'message_attachments.dart';
import 'thread_items.dart';
import 'zalo_thread_controller.dart';

/// Các việc người dùng làm được trên mục Zalo; null thì không có nút.
typedef ZaloThreadActions = ({
  /// Đang chờ một thao tác: khoá mọi nút.
  bool busy,
  void Function(
    String text, {
    List<OutgoingAttachment> images,
    bool imagesGone,
    ZaloOutgoing? discard,
  })?
  onCompose,
  ValueChanged<ZaloOutgoing>? onResend,
  ValueChanged<ZaloOutgoing> onDiscard,
  ValueChanged<ZaloDraft>? onApprove,
  ValueChanged<ZaloDraft>? onDiscardDraft,
});

/// Xen lệnh gửi theo giờ vào [items]; tin máy này đang gửi rồi tới nháp nằm
/// cuối. Nháp không bao giờ là một tin.
List<ThreadItem> addZaloItems(
  List<ThreadItem> items,
  ZaloThreadController zalo, {
  required String agent,
  required DateTime Function() now,
  required ZaloThreadActions Function() actions,
}) {
  final all = [...items];
  for (final send in zalo.sends) {
    final at = send.createdAt;
    final item = WidgetItem(
      ThreadItem.zaloKey(send.commandId),
      (_) => _ServerSend(
        send,
        images: zalo.imagesOf(send.commandId),
        mine: zalo.isMine(send.commandId),
        agent: agent,
        now: now(),
        actions: actions(),
      ),
      time: at,
    );
    final index = at == null
        ? -1
        : all.indexWhere((other) => other.time?.isAfter(at) ?? false);
    all.insert(index < 0 ? all.length : index, item);
  }
  return [
    ...all,
    for (final message in zalo.outgoing)
      WidgetItem(switch (message.command) {
        final command? => ThreadItem.zaloKey(command.commandId),
        null => 'zalo-gui-${message.clientId}',
      }, (_) => _LocalSend(message, now: now(), actions: actions())),
    for (final draft in zalo.drafts)
      WidgetItem(
        'zalo-nhap-${draft.id}',
        (_) => _DraftCard(
          draft,
          agent: agent,
          working: zalo.workingDraft,
          actions: actions(),
        ),
      ),
  ];
}

class _ServerSend extends StatelessWidget {
  const _ServerSend(
    this.send, {
    required this.images,
    required this.mine,
    required this.agent,
    required this.now,
    required this.actions,
  });

  final ZaloSend send;

  /// Ảnh máy này còn giữ; rỗng thì chỉ biết số ảnh.
  final List<OutgoingAttachment> images;
  final bool mine;
  final String agent;
  final DateTime now;
  final ZaloThreadActions actions;

  @override
  Widget build(BuildContext context) => _SendBubble(
    label: send.fromAi
        ? AppStrings.aiMessageLabel(agent)
        : mine
        ? AppStrings.you
        : AppStrings.yourTeam,
    fromAi: send.fromAi,
    text: send.text,
    images: images,
    imageCount: send.imageCount,
    time: switch (send.sentAt ?? send.createdAt) {
      null => null,
      final at => ZaloStrings.time(at, now),
    },
    command: send,
    busy: actions.busy,
    buttons: _composeAgain(
      send,
      send.text,
      actions,
      images: images,
      imagesGone: images.length < send.imageCount,
    ),
  );
}

class _LocalSend extends StatelessWidget {
  const _LocalSend(this.message, {required this.now, required this.actions});

  final ZaloOutgoing message;
  final DateTime now;
  final ZaloThreadActions actions;

  @override
  Widget build(BuildContext context) {
    final failure = message.failure;
    final unknown = message.outcomeUnknown;
    final notSent = message.status == ZaloOutgoingStatus.notSent;
    // Gửi lại y nguyên vẫn bị từ chối, phải sửa chữ.
    final mustEdit = failure is ValidationFailure;
    return _SendBubble(
      label: AppStrings.you,
      text: message.text,
      images: message.images,
      imageCount: message.images.length,
      time: ZaloStrings.time(message.createdAt, now),
      command: message.command,
      busy: actions.busy,
      problems: notSent
          ? [
              if (unknown && !message.checked) ...[
                ZaloStrings.outcomeUnknown,
                ZaloStrings.checkingHint,
              ] else ...[
                AppStrings.notSent,
                if (failure != null)
                  _failureText(failure, hasImages: message.images.isNotEmpty),
              ],
            ]
          : const [],
      buttons: [
        if (notSent) ...[
          if (actions.onResend case final onResend? when !mustEdit)
            (AppStrings.resend, () => onResend(message)),
          // Chưa rõ thì không cho soạn lại: tin mới sẽ có client_id mới.
          if (actions.onCompose case final onCompose? when !unknown)
            (
              AppStrings.compose,
              () => onCompose(
                message.text,
                images: message.images,
                discard: message,
              ),
            )
          else
            (AppStrings.discard, () => actions.onDiscard(message)),
        ],
        if (message.command case final command?)
          ..._composeAgain(
            command,
            message.text,
            actions,
            images: message.images,
          ),
      ],
    );
  }

  static String _failureText(AppFailure failure, {required bool hasImages}) =>
      switch (failure) {
        ForbiddenFailure() => AppStrings.errorNotHolder,
        ConflictFailure() => AppStrings.errorAlreadyClosed,
        NotFoundFailure() => ZaloStrings.errorOff,
        ValidationFailure() =>
          vietnameseDetail(failure) ??
              (hasImages
                  ? ZaloImageStrings.refused
                  : AppStrings.errorMessageRejected),
        _ => failureText(failure),
      };
}

typedef _Button = (String label, VoidCallback onPressed);

/// Chỉ khi chắc chắn tin chưa đi.
List<_Button> _composeAgain(
  ZaloCommand command,
  String text,
  ZaloThreadActions actions, {
  required List<OutgoingAttachment> images,
  bool imagesGone = false,
}) => [
  if (actions.onCompose case final onCompose?
      when (text.isNotEmpty || images.isNotEmpty) &&
          (command.status == ZaloSendStatus.failed ||
              command.status == ZaloSendStatus.cancelled))
    (
      AppStrings.compose,
      () => onCompose(text, images: images, imagesGone: imagesGone),
    ),
];

class _SendBubble extends StatelessWidget {
  const _SendBubble({
    required this.label,
    required this.text,
    required this.images,
    required this.imageCount,
    required this.time,
    required this.command,
    required this.busy,
    required this.buttons,
    this.fromAi = false,
    this.problems = const [],
  });

  final String label;
  final bool fromAi;
  final String text;
  final List<OutgoingAttachment> images;
  final int imageCount;
  final String? time;

  /// null khi server chưa nhận.
  final ZaloCommand? command;

  /// Lỗi ở phía máy này; dòng đầu là trạng thái.
  final List<String> problems;
  final bool busy;
  final List<_Button> buttons;

  static const _photo = Size.square(96);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = AppColors.of(context);
    final small = theme.textTheme.bodySmall;
    final status = command?.status;
    final trouble = [
      ...problems,
      if (status == ZaloSendStatus.failed ||
          status == ZaloSendStatus.cancelled) ...[
        ZaloStrings.status(status!),
        ?ZaloStrings.reason(command?.lastError),
      ],
      if (status == ZaloSendStatus.unknown) ...[
        ZaloStrings.outcomeUnknown,
        ZaloStrings.unknownHint,
      ],
    ];
    final calm = [
      ?time,
      if (trouble.isEmpty)
        status == null ? AppStrings.sending : ZaloStrings.status(status),
    ].join(' · ');
    final hint = status == ZaloSendStatus.pending
        ? ZaloStrings.pendingHint
        : null;
    final withImages = imageCount == 0
        ? null
        : ZaloStrings.withImages(imageCount);
    const round = Radius.circular(AppRadius.bubble);
    return Align(
      alignment: Alignment.centerRight,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: min(
            MediaQuery.sizeOf(context).width * .82,
            AppSizes.maxBubbleWidth,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          spacing: AppSpacing.xs,
          children: [
            Semantics(
              container: true,
              label: [
                label,
                if (text.isNotEmpty) text,
                ?withImages,
                ...trouble,
                calm,
                ?hint,
              ].join(', '),
              excludeSemantics: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                spacing: AppSpacing.xs,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: fromAi ? colors.aiBubble : colors.teamBubble,
                      border: Border.all(
                        color: fromAi
                            ? colors.aiBubbleBorder
                            : colors.teamBubbleBorder,
                      ),
                      borderRadius: const BorderRadius.only(
                        topLeft: round,
                        topRight: round,
                        bottomLeft: round,
                        bottomRight: Radius.circular(AppRadius.bubbleTail),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                        vertical: AppSpacing.sm,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: AppSpacing.xs,
                        children: [
                          Text(
                            label,
                            style: small?.copyWith(
                              color: fromAi ? colors.accentInk : colors.coral,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (images.isNotEmpty)
                            Wrap(
                              spacing: AppSpacing.xs,
                              runSpacing: AppSpacing.xs,
                              children: [
                                for (final image in images)
                                  MemoryPhoto(image: image, size: _photo),
                              ],
                            ),
                          if (text.isNotEmpty)
                            SelectableText(
                              text,
                              style: theme.textTheme.bodyLarge?.copyWith(
                                color: colors.text2,
                              ),
                            ),
                          if (withImages != null && images.isEmpty)
                            Text(
                              withImages,
                              style: theme.textTheme.bodyLarge?.copyWith(
                                color: colors.text2,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  for (final (index, line) in trouble.indexed)
                    Text(
                      line,
                      textAlign: TextAlign.end,
                      style: small?.copyWith(
                        color: status == ZaloSendStatus.unknown
                            ? colors.warn
                            : theme.colorScheme.error,
                        fontWeight: index == 0 ? FontWeight.w600 : null,
                      ),
                    ),
                  for (final line in [if (calm.isNotEmpty) calm, ?hint])
                    Text(
                      line,
                      textAlign: TextAlign.end,
                      style: small?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
            if (buttons.isNotEmpty)
              Wrap(
                alignment: WrapAlignment.end,
                children: [
                  for (final (label, onPressed) in buttons)
                    TextButton(
                      onPressed: busy ? null : onPressed,
                      child: Text(label),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _DraftCard extends StatelessWidget {
  const _DraftCard(
    this.draft, {
    required this.agent,
    required this.working,
    required this.actions,
  });

  final ZaloDraft draft;
  final String agent;
  final String? working;
  final ZaloThreadActions actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = AppColors.of(context);
    final small = theme.textTheme.bodySmall;
    final title = draft.fromAi
        ? ZaloStrings.draftTitle(agent)
        : ZaloStrings.staffDraftTitle;
    final intent = ZaloStrings.intent(draft.intent);
    final locked = actions.busy || working != null;
    final onApprove = actions.onApprove;
    final onDiscard = actions.onDiscardDraft;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: colors.waitingBackground,
        border: Border.all(color: colors.waitingBorder),
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          Semantics(
            container: true,
            label: [title, intent, draft.text].join(', '),
            excludeSemantics: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpacing.xs,
              children: [
                Text(
                  title,
                  style: small?.copyWith(
                    color: colors.warn,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  intent,
                  style: small?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                SelectableText(
                  draft.text,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: colors.text2,
                  ),
                ),
              ],
            ),
          ),
          if (onDiscard != null)
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                FilledButton(
                  onPressed: locked || onApprove == null
                      ? null
                      : () => onApprove(draft),
                  child: ActionLabel(
                    ZaloStrings.approve,
                    busy: working == draft.id,
                  ),
                ),
                TextButton(
                  onPressed: locked ? null : () => onDiscard(draft),
                  child: const Text(ZaloStrings.discardDraft),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
