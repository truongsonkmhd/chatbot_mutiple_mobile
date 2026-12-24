/// Repository giả. Mỗi thao tác có một hàm `on...` thay được: trả giá trị,
/// ném AppFailure, hoặc trả `Completer.future` để giữ lại phản hồi.
library;

import 'package:chatbot_mutiple_mobile/app/dependencies.dart';
import 'package:chatbot_mutiple_mobile/models/conversation.dart';
import 'package:chatbot_mutiple_mobile/models/message.dart';
import 'package:chatbot_mutiple_mobile/models/outgoing_attachment.dart';
import 'package:chatbot_mutiple_mobile/models/outgoing_message.dart';
import 'package:chatbot_mutiple_mobile/models/user.dart';
import 'package:chatbot_mutiple_mobile/repositories/auth_repository.dart';
import 'package:chatbot_mutiple_mobile/repositories/conversation_repository.dart';
import 'package:chatbot_mutiple_mobile/repositories/image_library.dart';
import 'package:chatbot_mutiple_mobile/repositories/inbox_repository.dart';
import 'package:chatbot_mutiple_mobile/repositories/outbox.dart';
import 'package:chatbot_mutiple_mobile/repositories/session_store.dart';
import 'package:flutter/foundation.dart';

import 'fake_clock.dart';
import 'fake_push.dart';
import 'fixtures.dart';

class FakeAuthRepository extends ChangeNotifier implements AuthRepository {
  FakeAuthRepository([this._state = const SessionRestoring()]);

  /// Đang đăng nhập sẵn bằng [testUser].
  FakeAuthRepository.signedIn({Set<String> permissions = manageAssigned})
    : _state = SignedIn(testUser(permissions: permissions));

  SessionState _state;
  int _epoch = 0;

  int restoreCalls = 0;
  int refreshCalls = 0;
  int signOutCalls = 0;
  final List<({String email, String password})> signInCalls = [];

  Future<void> Function() onRestore = () async {};
  Future<void> Function() onRefresh = () async {};

  /// Mặc định đăng nhập được bằng [testUser].
  late Future<void> Function(String email, String password) onSignIn = (
    _,
    _,
  ) async => emit(SignedIn(testUser()), newEpoch: true);
  late Future<void> Function() onSignOut = () async =>
      emit(const SignedOut(SignedOutReason.signedOut), newEpoch: true);

  /// Đổi trạng thái và báo cho người nghe.
  void emit(SessionState state, {bool newEpoch = false}) {
    _state = state;
    if (newEpoch) _epoch++;
    notifyListeners();
  }

  @override
  SessionState get state => _state;
  @override
  int get epoch => _epoch;

  @override
  Future<void> restore() {
    restoreCalls++;
    return onRestore();
  }

  @override
  Future<void> signIn({required String email, required String password}) {
    signInCalls.add((email: email, password: password));
    return onSignIn(email, password);
  }

  @override
  Future<void> refresh() {
    refreshCalls++;
    return onRefresh();
  }

  @override
  Future<void> signOut() {
    signOutCalls++;
    return onSignOut();
  }
}

class FakeSessionStore implements SessionStore {
  FakeSessionStore([this.session]);

  StoredSession? session;
  int reads = 0;
  int writes = 0;
  int clears = 0;

  /// Khác null thì lệnh tương ứng ném lỗi này.
  Object? readError;
  Object? writeError;
  Object? clearError;

  /// Chạy trước khi ghi; dùng để giữ lệnh ghi lại giữa chừng.
  Future<void> Function() beforeWrite = () async {};

  @override
  Future<StoredSession?> read() async {
    reads++;
    if (readError case final error?) throw error;
    return session;
  }

  @override
  Future<void> write(StoredSession session) async {
    writes++;
    await beforeWrite();
    if (writeError case final error?) throw error;
    this.session = session;
  }

  @override
  Future<void> clear() async {
    clears++;
    if (clearError case final error?) throw error;
    session = null;
  }
}

typedef PageCall = ({InboxQuery query, int skip, int limit});

class FakeInboxRepository implements InboxRepository {
  /// Dữ liệu mặc định, cắt theo skip và limit; không lọc theo query.
  List<ConversationSummary> rows = [];
  InboxCounts counts = const InboxCounts(
    open: 0,
    waitingForHuman: 0,
    assignedToMe: 0,
    aiHandling: 0,
    negative: 0,
    resolvedByAiToday: 0,
    mentions: 0,
    snoozed: 0,
  );

  /// Số dòng hỏng cộng vào `rawCount` của mỗi trang.
  int brokenRows = 0;

  final List<PageCall> pageCalls = [];
  final List<DateTime> countCalls = [];

  late Future<List<ConversationSummary>> Function(PageCall call) onFetchPage = (
    call,
  ) async => rows.skip(call.skip).take(call.limit).toList();
  late Future<InboxCounts> Function() onFetchCounts = () async => counts;

  @override
  Future<InboxPage> fetchPage(
    InboxQuery query, {
    int skip = 0,
    int limit = InboxRepository.pageSize,
  }) async {
    final call = (query: query, skip: skip, limit: limit);
    pageCalls.add(call);
    final rows = await onFetchPage(call);
    return InboxPage(rows: rows, rawCount: rows.length + brokenRows);
  }

  @override
  Future<InboxCounts> fetchCounts({required DateTime todayStart}) {
    countCalls.add(todayStart);
    return onFetchCounts();
  }
}

typedef SendCall = ({String sessionId, String clientId, String text});

class FakeConversationRepository implements ConversationRepository {
  FakeConversationRepository([ConversationDetail? detail])
    : detail = detail ?? testDetail();

  /// Kết quả mặc định của mọi lệnh trả chi tiết.
  ConversationDetail detail;

  /// Tên lệnh theo thứ tự gọi: fetch, takeOver, release, close, reopen, send.
  final List<String> calls = [];
  final List<SendCall> sendCalls = [];

  /// Đính kèm của từng lệnh trong [sendCalls].
  final List<List<OutgoingAttachment>> sentAttachments = [];
  bool? lastRequestRating;

  late Future<ConversationDetail> Function(String sessionId) onFetch = (
    _,
  ) async => detail;
  late Future<ConversationDetail> Function(String sessionId) onTakeOver = (
    _,
  ) async => detail;
  late Future<ConversationDetail> Function(String sessionId) onRelease = (
    _,
  ) async => detail;
  late Future<ConversationDetail> Function(String sessionId) onClose = (
    _,
  ) async => detail;
  late Future<ConversationDetail> Function(String sessionId) onReopen = (
    _,
  ) async => detail;

  /// Mặc định server nhận và trả lại đúng tin vừa gửi.
  Future<ReplyResult> Function(SendCall call) onSend = (call) async =>
      ReplyResult(
        message: testMessage(
          id: 102,
          text: call.text,
          type: MessageType.agent,
          userId: myUserId,
          clientId: call.clientId,
        ),
        canTemplate: false,
      );

  @override
  Future<ConversationDetail> fetch(String sessionId) {
    calls.add('fetch');
    return onFetch(sessionId);
  }

  @override
  Future<ConversationDetail> takeOver(
    String sessionId, {
    required String currentUserId,
  }) {
    calls.add('takeOver');
    return onTakeOver(sessionId);
  }

  @override
  Future<ConversationDetail> release(String sessionId) {
    calls.add('release');
    return onRelease(sessionId);
  }

  @override
  Future<ConversationDetail> close(
    String sessionId, {
    bool requestRating = true,
  }) {
    calls.add('close');
    lastRequestRating = requestRating;
    return onClose(sessionId);
  }

  @override
  Future<ConversationDetail> reopen(
    String sessionId, {
    required String currentUserId,
  }) {
    calls.add('reopen');
    return onReopen(sessionId);
  }

  late Future<List<Teammate>> Function() onTeammates = () async => const [
    Teammate(id: myUserId, email: 'nhanvien@example.com'),
    Teammate(id: colleagueId, email: 'b@example.com', fullName: 'Nhân Viên B'),
  ];

  @override
  Future<List<Teammate>> teammates() {
    calls.add('teammates');
    return onTeammates();
  }

  final List<({String toUserId, bool canViewAll})> reassignCalls = [];
  Future<void> Function(String toUserId) onReassign = (_) async {};

  @override
  Future<void> reassign(
    String sessionId, {
    required String toUserId,
    required bool canViewAll,
  }) {
    calls.add('reassign');
    reassignCalls.add((toUserId: toUserId, canViewAll: canViewAll));
    return onReassign(toUserId);
  }

  final List<({String body, String currentUserId, Set<int> knownNoteIds})>
  noteCalls = [];
  late Future<ConversationDetail> Function(String body) onAddNote = (_) async =>
      detail;

  @override
  Future<ConversationDetail> addNote(
    String sessionId, {
    required String body,
    required String currentUserId,
    required Set<int> knownNoteIds,
  }) {
    calls.add('addNote');
    noteCalls.add((
      body: body,
      currentUserId: currentUserId,
      knownNoteIds: knownNoteIds,
    ));
    return onAddNote(body);
  }

  @override
  Future<ReplyResult> sendMessage(
    String sessionId, {
    required String clientId,
    required String text,
    List<OutgoingAttachment> attachments = const [],
  }) {
    calls.add('send');
    sentAttachments.add(attachments);
    final call = (sessionId: sessionId, clientId: clientId, text: text);
    sendCalls.add(call);
    return onSend(call);
  }
}

/// Chỉ ghi lại lệnh; test tự đặt trạng thái tin bằng [put].
class FakeOutbox extends ChangeNotifier implements Outbox {
  final List<OutgoingMessage> _messages = [];
  final List<({String sessionId, String text})> sent = [];

  /// Đính kèm của từng lệnh trong [sent], và có tách tin chữ không.
  final List<List<OutgoingAttachment>> sentAttachments = [];
  final List<bool> sentApart = [];
  final List<String> retried = [];
  final List<String> discarded = [];
  int reconcileCalls = 0;
  int _nextId = 1;

  /// Thêm tin, hoặc thay tin cùng `clientId`.
  void put(OutgoingMessage message) {
    final index = _messages.indexWhere((m) => m.clientId == message.clientId);
    if (index < 0) {
      _messages.add(message);
    } else {
      _messages[index] = message;
    }
    notifyListeners();
  }

  @override
  int get unsentCount => _messages
      .where(
        (m) =>
            m.status == OutgoingStatus.sending ||
            m.status == OutgoingStatus.notSent,
      )
      .length;

  @override
  List<OutgoingMessage> messagesFor(String sessionId) => [
    for (final m in _messages)
      if (m.sessionId == sessionId) m,
  ];

  /// Tạo tin đang gửi với `clientId` lần lượt là client-1, client-2...
  @override
  void send(
    String sessionId,
    String text, {
    List<OutgoingAttachment> attachments = const [],
    bool textApart = false,
  }) {
    sentApart.add(textApart);
    sent.add((sessionId: sessionId, text: text));
    sentAttachments.add(attachments);
    put(
      OutgoingMessage(
        clientId: 'client-${_nextId++}',
        sessionId: sessionId,
        text: text,
        createdAt: testNow,
        attachments: attachments,
      ),
    );
  }

  /// Đính kèm trả về cho tin đã rời hàng chờ.
  final Map<String, List<OutgoingAttachment>> keptAttachments = {};

  @override
  List<OutgoingAttachment> attachmentsOf(String clientId) =>
      _messages.where((m) => m.clientId == clientId).firstOrNull?.attachments ??
      keptAttachments[clientId] ??
      const [];

  @override
  void retry(String clientId) => retried.add(clientId);

  @override
  void discard(String clientId) {
    discarded.add(clientId);
    _messages.removeWhere((m) => m.clientId == clientId);
    notifyListeners();
  }

  @override
  void reconcile(String sessionId, List<Message> serverMessages) {
    reconcileCalls++;
    final known = {for (final m in serverMessages) ?m.clientId};
    final before = _messages.length;
    _messages.removeWhere(
      (m) => m.sessionId == sessionId && known.contains(m.clientId),
    );
    if (_messages.length != before) notifyListeners();
  }
}

/// Trả [next] ở mỗi lần chọn hoặc chụp, [nextFiles] khi chọn tệp, hoặc ném
/// [error].
class FakeImageLibrary implements ImageLibrary {
  PickedImages next = const PickedImages([]);
  ImagePickException? error;
  final List<int> pickLimits = [];

  /// Mức ảnh phải vừa ở từng lần chọn hoặc chụp.
  final List<ImageLimits> fits = [];
  PickedFiles nextFiles = const PickedFiles([]);
  final List<int> fileLimits = [];
  int captureCalls = 0;

  @override
  Future<PickedImages> pick({
    required int limit,
    ImageLimits fit = ImageLimits.standard,
  }) async {
    fits.add(fit);
    pickLimits.add(limit);
    if (error case final error?) throw error;
    return next;
  }

  @override
  Future<PickedImages> capture({ImageLimits fit = ImageLimits.standard}) async {
    fits.add(fit);
    captureCalls++;
    if (error case final error?) throw error;
    return next;
  }

  @override
  Future<PickedFiles> pickFiles({required int limit}) async {
    fileLimits.add(limit);
    if (error case final error?) throw error;
    return nextFiles;
  }
}

/// Bộ phụ thuộc toàn đồ giả; truyền phần nào thì dùng phần đó.
AppDependencies fakeDependencies({
  FakeAuthRepository? auth,
  FakeInboxRepository? inbox,
  FakeConversationRepository? conversations,
  FakeOutbox? outbox,
  FakeImageLibrary? images,
  FakeClock? clock,
  FakePushDevice? pushDevice,
  FakePushRepository? pushRepository,
  FakePushStore? pushStore,
}) => AppDependencies(
  auth: auth ?? FakeAuthRepository(),
  inbox: inbox ?? FakeInboxRepository(),
  conversations: conversations ?? FakeConversationRepository(),
  outbox: outbox ?? FakeOutbox(),
  images: images ?? FakeImageLibrary(),
  clock: clock ?? FakeClock(),
  pushDevice: pushDevice,
  pushRepository: pushRepository ?? FakePushRepository(),
  pushStore: pushStore ?? FakePushStore(),
);
