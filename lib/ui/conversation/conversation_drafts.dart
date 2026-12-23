import '../../models/outgoing_image.dart';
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
  final Map<String, List<OutgoingImage>> _images = {};
  String? _userId;

  String read(String sessionId) => _texts[sessionId] ?? '';

  void write(String sessionId, String text) {
    if (text.isEmpty) {
      _texts.remove(sessionId);
    } else {
      _texts[sessionId] = text;
    }
  }

  List<OutgoingImage> readImages(String sessionId) =>
      _images[sessionId] ?? const [];

  void writeImages(String sessionId, List<OutgoingImage> images) {
    if (images.isEmpty) {
      _images.remove(sessionId);
    } else {
      _images[sessionId] = images;
    }
  }

  void _clear() {
    _texts.clear();
    _images.clear();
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
