import '../../models/outgoing_attachment.dart';
import '../../repositories/auth_repository.dart';

/// Nháp theo hội thoại, chỉ trong bộ nhớ. Hết phiên thì giữ cho đúng người
/// đăng nhập lại; đăng xuất hoặc đổi tài khoản thì xoá.
class ConversationDrafts {
  ConversationDrafts._(this._auth) {
    _auth.addListener(_onAuthChanged);
    _onAuthChanged();
  }

  /// Một bộ nháp cho mỗi [auth], sống cùng nó.
  factory ConversationDrafts.of(AuthRepository auth) =>
      _byAuth[auth] ??= ConversationDrafts._(auth);

  static final _byAuth = Expando<ConversationDrafts>();

  final AuthRepository _auth;
  final Map<String, String> _texts = {};
  final Map<String, List<OutgoingAttachment>> _attachments = {};
  final Map<String, String> _notes = {};
  final Map<String, int> _unsureNotes = {};
  String? _userId;

  String read(String sessionId) => _texts[sessionId] ?? '';

  void write(String sessionId, String text) => _write(_texts, sessionId, text);

  /// Nháp ghi chú nội bộ, tách hẳn nháp trả lời khách.
  String readNote(String sessionId) => _notes[sessionId] ?? '';

  void writeNote(String sessionId, String text) =>
      _write(_notes, sessionId, text);

  /// Khác null khi nháp ghi chú có thể đã được lưu mà chưa rõ kết quả: id ghi
  /// chú mới nhất đã biết trước lần lưu đó.
  int? unsureNoteAfter(String sessionId) => _unsureNotes[sessionId];

  /// Lần lưu chưa rõ đầu tiên được giữ làm mốc.
  void markNoteUnsure(String sessionId, {required int newestKnownId}) =>
      _unsureNotes.putIfAbsent(sessionId, () => newestKnownId);

  void clearNoteUnsure(String sessionId) => _unsureNotes.remove(sessionId);

  static void _write(
    Map<String, String> drafts,
    String sessionId,
    String text,
  ) {
    if (text.isEmpty) {
      drafts.remove(sessionId);
    } else {
      drafts[sessionId] = text;
    }
  }

  List<OutgoingAttachment> readAttachments(String sessionId) =>
      _attachments[sessionId] ?? const [];

  void writeAttachments(
    String sessionId,
    List<OutgoingAttachment> attachments,
  ) {
    if (attachments.isEmpty) {
      _attachments.remove(sessionId);
    } else {
      _attachments[sessionId] = attachments;
    }
  }

  void _clear() {
    _texts.clear();
    _attachments.clear();
    _notes.clear();
    _unsureNotes.clear();
  }

  void _onAuthChanged() {
    switch (_auth.state) {
      case SignedIn(:final user):
        if (user.id != _userId) _clear();
        _userId = user.id;
      case SignedOut(:final reason) when reason != SignedOutReason.expired:
        _clear();
      default:
    }
  }
}
