import 'dart:math';

import 'package:flutter/material.dart';

import '../../app/strings.dart';
import '../../app/theme.dart';
import '../../app/zalo_strings.dart';
import '../../core/failure.dart';
import '../../models/conversation.dart';
import '../../models/message.dart';
import '../../models/outgoing_attachment.dart';
import '../../models/outgoing_message.dart';
import '../common/failure_text.dart';
import '../inbox/channel_avatar.dart';
import 'conversation_view_model.dart';
import 'message_attachments.dart';
import 'thread_items.dart';

typedef ComposeAgain = void Function(
  String text, {
  List<OutgoingAttachment> attachments,
  bool attachmentsGone,
  OutgoingMessage? discard,
});

/// Vẽ một mục trong khung tin nhắn, kèm vạch ngày nếu có.
class ThreadItemView extends StatelessWidget {
  const ThreadItemView({
    super.key,
    required this.item,
    this.startsGroup = true,
    required this.conversation,
    required this.myUserId,
    required this.now,
    required this.imageOf,
    required this.onOpenImage,
    required this.onReloadImage,
    required this.keptAttachments,
    required this.canReply,
    required this.busy,
    required this.onResend,
    required this.onCompose,
    required this.onDiscard,
  });

  final ThreadItem item;

  /// Tin đầu trong một loạt tin khách: kèm ảnh đại diện.
  final bool startsGroup;
  final Conversation conversation;
  final String myUserId;
  final DateTime now;
  final ThreadImage Function(Attachment attachment) imageOf;
  final ValueChanged<Attachment> onOpenImage;
  final ValueChanged<Attachment> onReloadImage;

  /// Đính kèm còn trong máy của tin đã có trên server, theo client_id.
  final List<OutgoingAttachment> Function(String clientId) keptAttachments;

  /// Mình đang giữ hội thoại và được trả lời.
  final bool canReply;

  /// Đang chờ một thao tác: khoá mọi nút.
  final bool busy;
  final ValueChanged<OutgoingMessage> onResend;

  /// Đưa chữ và đính kèm về nháp; kèm tin chưa lưu trên server để bỏ khỏi hàng
  /// gửi.
  final ComposeAgain onCompose;
  final ValueChanged<OutgoingMessage> onDiscard;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.md,
      vertical: AppSpacing.xs,
    ),
    child: switch (item) {
      HandoverItem(:final reason, :final description) => _HandoverCard(
        reason: reason,
        description: description,
      ),
      WidgetItem(:final builder) => builder(context),
      EntryItem(:final entry, :final day) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          if (day != null)
            Semantics(
              header: true,
              child: _CenterText(AppStrings.dayLabel(day, now)),
            ),
          switch (entry) {
            ServerEntry(:final message) => _server(message),
            OutgoingEntry(:final outgoing) => _outgoing(outgoing),
            NoteEntry(:final note) => _NoteCard(note),
          },
        ],
      ),
    },
  );

  Widget _server(Message message) {
    final text = message.message?.trim() ?? '';
    final time = AppStrings.clockTime(message.createdAt);
    final agent = message.agentName?.trim() ?? '';
    final (side, label) = switch (message.messageType) {
      MessageType.user => (_Side.customer, null),
      MessageType.bot || MessageType.product => (
        _Side.ai,
        AppStrings.aiMessageLabel(
          agent.isEmpty ? conversation.agentLabel : agent,
        ),
      ),
      MessageType.agent => (_Side.team, _teamLabel(message)),
      MessageType.system || MessageType.unknown => (null, null),
    };
    if (side == null) return _CenterText(_centerText(message, text));

    final empty =
        text.isEmpty && message.attachments.isEmpty && message.products.isEmpty;
    final undelivered = message.isUndelivered || message.isDeliveryBlocked;
    final hasFiles = message.attachments.isNotEmpty;
    final mine =
        message.messageType == MessageType.agent && message.userId == myUserId;
    return _Bubble(
      side: side,
      label: mine ? null : label,
      avatar: side == _Side.customer && startsGroup
          ? ChannelAvatar(
              name: conversation.customerLabel,
              seed: conversation.sessionId,
              radius: _Bubble.avatarSize / 2,
            )
          : null,
      speaker: label ?? conversation.customerLabel,
      text: message.isMissingZaloMedia
          ? [
              text,
              AppStrings.zaloMediaMissing,
            ].where((part) => part.isNotEmpty).join('\n')
          : empty && message.zaloImageCount > 0
          ? ZaloStrings.withImages(message.zaloImageCount)
          : empty
          ? AppStrings.messageUnsupported
          : text,
      products: message.products,
      attachments: message.attachments,
      imageOf: imageOf,
      onOpenImage: onOpenImage,
      onReloadImage: onReloadImage,
      status: side == _Side.customer || undelivered
          ? time
          : switch (message.channelStatus) {
              ChannelStatus.sent => '$time · ${AppStrings.statusSent}',
              ChannelStatus.delivered =>
                '$time · ${AppStrings.statusDelivered}',
              ChannelStatus.read => '$time · ${AppStrings.statusRead}',
              _ => time,
            },
      problems: message.isDeliveryBlocked
          ? const [AppStrings.deliveryBlocked]
          : message.isUndelivered
          ? _undelivered(message)
          : const [],
      busy: busy,
      actions: [
        if (undelivered && mine && canReply && (text.isNotEmpty || hasFiles))
          (
            AppStrings.compose,
            () {
              final clientId = message.clientId;
              final kept = clientId == null
                  ? const <OutgoingAttachment>[]
                  : keptAttachments(clientId);
              onCompose(
                text,
                attachments: kept,
                attachmentsGone: hasFiles && kept.isEmpty,
              );
            },
          ),
      ],
    );
  }

  Widget _outgoing(OutgoingMessage outgoing) {
    final time = AppStrings.clockTime(outgoing.createdAt);
    final failure = outgoing.failure;
    return _Bubble(
      side: _Side.team,
      label: null,
      speaker: AppStrings.you,
      text: outgoing.text,
      waiting: outgoing.attachments,
      imageOf: imageOf,
      onOpenImage: onOpenImage,
      onReloadImage: onReloadImage,
      status: switch (outgoing.status) {
        OutgoingStatus.sending => AppStrings.sending,
        OutgoingStatus.sent => '$time · ${AppStrings.statusSent}',
        OutgoingStatus.notSent || OutgoingStatus.undelivered => time,
      },
      problems: switch (outgoing.status) {
        OutgoingStatus.sending || OutgoingStatus.sent => const [],
        OutgoingStatus.notSent => [
          AppStrings.notSent,
          if (outgoing.isHeldBack) AppStrings.heldBack,
          if (failure != null) _sendFailureText(failure, outgoing.attachments),
        ],
        OutgoingStatus.undelivered => switch (outgoing.serverMessage) {
          Message(isDeliveryBlocked: true) => const [
            AppStrings.deliveryBlocked,
          ],
          final message => _undelivered(message),
        },
      },
      busy: busy,
      actions: switch (outgoing.status) {
        OutgoingStatus.notSent => _unsentActions(outgoing),
        OutgoingStatus.undelivered when canReply => [
          (
            AppStrings.compose,
            () => onCompose(outgoing.text, attachments: outgoing.attachments),
          ),
        ],
        _ => const [],
      },
    );
  }

  /// Bị từ chối chắc chắn thì lấy lại chữ được. Kết quả không rõ thì không:
  /// soạn lại sẽ có client_id mới và khách có thể nhận hai tin.
  List<_BubbleAction> _unsentActions(OutgoingMessage outgoing) {
    final failure = outgoing.failure;
    final rejected =
        (failure is RejectedFailure || outgoing.isHeldBack) &&
        !outgoing.maybeDelivered;
    // Gửi lại y nguyên vẫn bị từ chối, phải sửa chữ.
    final mustEdit = failure is ValidationFailure;
    return [
      if (canReply && !mustEdit) (AppStrings.resend, () => onResend(outgoing)),
      if (rejected)
        (
          AppStrings.compose,
          () => onCompose(
            outgoing.text,
            attachments: outgoing.attachments,
            discard: outgoing,
          ),
        )
      else
        (AppStrings.discard, () => onDiscard(outgoing)),
    ];
  }

  String _teamLabel(Message message) {
    if (message.userId == myUserId) return AppStrings.you;
    if (message.isFromPhone) return AppStrings.yourTeam;
    final name = message.userName?.trim() ?? '';
    return name.isEmpty ? AppStrings.colleague : name;
  }

  static String _centerText(Message message, String text) {
    final unknown = message.messageType == MessageType.unknown;
    if (text.isNotEmpty && (!unknown || message.attachments.isEmpty)) {
      return text;
    }
    return [
      if (text.isNotEmpty) text,
      AppStrings.messageUnsupported,
      for (final attachment in message.attachments) attachment.filename,
    ].join('\n');
  }

  static List<String> _undelivered(Message? message) => [
    AppStrings.notDelivered,
    ?message?.undeliveredReason,
    ?message?.undeliveredFix,
  ];

  static String _sendFailureText(
    AppFailure failure,
    List<OutgoingAttachment> attachments,
  ) => switch (failure) {
    ForbiddenFailure() => AppStrings.errorNotHolder,
    ConflictFailure() => AppStrings.errorAlreadyClosed,
    ValidationFailure() =>
      vietnameseDetail(failure) ??
          switch (attachments) {
            [] => AppStrings.errorMessageRejected,
            _ when attachments.every((a) => a.isImage) =>
              AppStrings.errorImageRejected,
            _ => AppStrings.errorFileRejected,
          },
    _ => failureText(failure),
  };
}

enum _Side { customer, ai, team }

typedef _BubbleAction = (String label, VoidCallback onPressed);

class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.side,
    required this.label,
    required this.speaker,
    required this.text,
    required this.imageOf,
    required this.onOpenImage,
    required this.onReloadImage,
    required this.status,
    required this.busy,
    this.avatar,
    this.products = const [],
    this.attachments = const [],
    this.waiting = const [],
    this.problems = const [],
    this.actions = const [],
  });

  static const double avatarSize = 32;

  final _Side side;

  /// Ảnh đại diện của khách; null thì vẫn chừa chỗ cho thẳng hàng.
  final Widget? avatar;

  /// Tin của chính mình thì không cần nhãn.
  final String? label;

  /// Người gửi, cho trình đọc màn hình.
  final String speaker;
  final String text;
  final List<ProductLine> products;
  final List<Attachment> attachments;

  /// Đính kèm còn trong máy của tin chưa có trên server.
  final List<OutgoingAttachment> waiting;
  final ThreadImage Function(Attachment attachment) imageOf;
  final ValueChanged<Attachment> onOpenImage;
  final ValueChanged<Attachment> onReloadImage;
  final String status;
  final bool busy;

  /// Dòng đầu là trạng thái lỗi, các dòng sau là lý do và cách sửa.
  final List<String> problems;
  final List<_BubbleAction> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = AppColors.of(context);
    final small = theme.textTheme.bodySmall;
    final muted = theme.colorScheme.onSurfaceVariant;
    final body = theme.textTheme.bodyLarge?.copyWith(color: colors.text2);
    final customer = side == _Side.customer;
    final (background, labelColor) = switch (side) {
      _Side.customer => (colors.customerBubble, muted),
      _Side.ai => (colors.aiBubble, colors.aiInk),
      _Side.team => (colors.teamBubble, theme.colorScheme.primary),
    };
    final productLines = [
      for (final product in products)
        [product.title, ?product.price].join(' · '),
    ];
    final photos = waiting.where((a) => a.isImage);
    final files = [
      for (final file in attachments)
        if (!file.isImage) AppStrings.fileLabel(file.filename, file.fileSize),
      for (final file in waiting)
        if (!file.isImage)
          AppStrings.fileLabel(file.filename, file.bytes.length),
    ];
    // Chỉ có ảnh thì không vẽ khung chữ rỗng.
    final imageOnly =
        text.isEmpty &&
        products.isEmpty &&
        files.isEmpty &&
        (photos.isNotEmpty || attachments.isNotEmpty);
    // Có ảnh thì giờ nằm dưới ảnh, là phần cuối của tin.
    final timeInside =
        !imageOnly && photos.isEmpty && !attachments.any((a) => a.isImage);
    final statusLine = Text(status, style: small?.copyWith(color: muted));
    final labelLine = switch (label) {
      null => null,
      final label => Text(
        label,
        style: small?.copyWith(color: labelColor, fontWeight: FontWeight.w600),
      ),
    };
    final semanticLabel = [
      speaker,
      text,
      ...productLines,
      ...files,
      if (photos.isNotEmpty) AppStrings.imageCount(photos.length),
      status,
      ...problems,
    ].where((part) => part.isNotEmpty).join(', ');

    final bubble = ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: min(
          MediaQuery.sizeOf(context).width * .78,
          AppSizes.maxBubbleWidth,
        ),
      ),
      child: Column(
        crossAxisAlignment: customer
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.end,
        spacing: AppSpacing.xs,
        children: [
          if (!imageOnly)
            Semantics(
              container: true,
              label: semanticLabel,
              excludeSemantics: true,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: background,
                  borderRadius: BorderRadius.circular(AppRadius.bubble),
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
                      ?labelLine,
                      if (text.isNotEmpty) SelectableText(text, style: body),
                      for (final line in productLines)
                        SelectableText(line, style: body),
                      for (final file in files)
                        AttachmentFile(file, color: body?.color),
                      if (timeInside && status.isNotEmpty) statusLine,
                    ],
                  ),
                ),
              ),
            ),
          // Người gửi đã có trong nhãn đọc ở dòng trạng thái.
          if (imageOnly && labelLine != null)
            ExcludeSemantics(child: labelLine),
          for (final photo in photos)
            MemoryPhoto(image: photo, size: AttachmentImage.size),
          for (final attachment in attachments)
            if (attachment.isImage) ...[
              AttachmentImage(
                attachment: attachment,
                image: imageOf(attachment),
                onOpen: () => onOpenImage(attachment),
                onReload: () => onReloadImage(attachment),
              ),
              if (attachment.caption?.trim() case final caption?
                  when caption.isNotEmpty)
                Text(caption, style: theme.textTheme.bodyMedium),
            ],
          if (!timeInside || problems.isNotEmpty)
            Semantics(
              container: imageOnly,
              label: imageOnly ? semanticLabel : null,
              excludeSemantics: true,
              child: Column(
                crossAxisAlignment: customer
                    ? CrossAxisAlignment.start
                    : CrossAxisAlignment.end,
                children: [
                  for (final (index, problem) in problems.indexed)
                    Text(
                      problem,
                      textAlign: customer ? TextAlign.start : TextAlign.end,
                      style: small?.copyWith(
                        color: theme.colorScheme.error,
                        fontWeight: index == 0 ? FontWeight.w600 : null,
                      ),
                    ),
                  if (!timeInside) statusLine,
                ],
              ),
            ),
          if (actions.isNotEmpty)
            Wrap(
              alignment: WrapAlignment.end,
              children: [
                for (final (label, onPressed) in actions)
                  TextButton(
                    onPressed: busy ? null : onPressed,
                    child: Text(label),
                  ),
              ],
            ),
        ],
      ),
    );
    if (!customer) {
      return Align(alignment: Alignment.centerRight, child: bubble);
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.sm,
      children: [
        SizedBox(width: avatarSize, child: avatar),
        Flexible(child: bubble),
      ],
    );
  }
}

class _CenterText extends StatelessWidget {
  const _CenterText(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      text,
      textAlign: TextAlign.center,
      style: theme.textTheme.bodySmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
  }
}

class _NoteCard extends StatelessWidget {
  const _NoteCard(this.note);

  final ConversationNote note;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return _Card(
      background: colors.noteBackground,
      border: colors.noteBorder,
      title: '${AppStrings.internalNote} · ${AppStrings.noteAuthor(note)}',
      titleColor: colors.teal,
      lines: [note.body],
      footer: AppStrings.clockTime(note.createdAt),
    );
  }
}

class _HandoverCard extends StatelessWidget {
  const _HandoverCard({required this.reason, required this.description});

  final String? reason;
  final String? description;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return _Card(
      background: colors.waitingBackground,
      border: colors.waitingBorder,
      title: AppStrings.handoverTitle,
      titleColor: colors.warn,
      lines: [
        if (reason case final reason?) AppStrings.transferReason(reason),
        ?description,
      ],
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({
    required this.background,
    required this.border,
    required this.title,
    required this.titleColor,
    required this.lines,
    this.footer,
  });

  final Color background;
  final Color border;
  final String title;
  final Color titleColor;
  final List<String> lines;
  final String? footer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final small = theme.textTheme.bodySmall;
    return Semantics(
      container: true,
      label: [title, ...lines, ?footer].join(', '),
      excludeSemantics: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: background,
          border: Border.all(color: border),
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpacing.xs,
          children: [
            Text(
              title,
              style: small?.copyWith(
                color: titleColor,
                fontWeight: FontWeight.w600,
              ),
            ),
            for (final line in lines)
              SelectableText(
                line,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.of(context).text2,
                ),
              ),
            if (footer case final footer?)
              Text(
                footer,
                style: small?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
