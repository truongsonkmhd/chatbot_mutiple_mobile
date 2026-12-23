import 'package:flutter/foundation.dart';

import '../../core/failure.dart';
import '../../models/push.dart';
import '../../repositories/push_repository.dart';

/// Bốn công tắc loại thông báo của tài khoản.
class PushKindsViewModel extends ChangeNotifier {
  PushKindsViewModel(this._repository, {required this.onError});

  final PushRepository _repository;

  /// Chưa lưu được một công tắc; công tắc đó đã trở về giá trị cũ.
  final ValueChanged<AppFailure?> onError;

  final Map<PushKind, bool> _saved = {};
  final Map<PushKind, bool> _shown = {};
  final Set<PushKind> _saving = {};
  bool _failed = false;
  bool _loading = false;
  bool _disposed = false;

  bool get failed => _failed;

  /// null khi chưa tải xong.
  bool? operator [](PushKind kind) => _shown[kind];

  Future<void> load() async {
    if (_loading) return;
    _loading = true;
    _failed = false;
    _notify();
    try {
      final kinds = await _repository.fetchKinds();
      _saved.addAll(kinds);
      _shown.addAll(kinds);
    } on SessionChangedFailure {
      // Cả màn sắp bị gỡ.
    } catch (_) {
      _failed = true;
    }
    _loading = false;
    _notify();
  }

  /// Hiện ngay. Đổi tiếp trong lúc lưu thì lưu lần nữa theo giá trị cuối.
  Future<void> set(PushKind kind, bool enabled) async {
    _shown[kind] = enabled;
    _notify();
    if (!_saving.add(kind)) return;
    try {
      while (_shown[kind] != _saved[kind]) {
        final value = _shown[kind]!;
        try {
          await _repository.setKind(kind, value);
          _saved[kind] = value;
        } on SessionChangedFailure {
          return;
        } catch (error) {
          // Người dùng đã đổi ý trong lúc chờ thì giá trị mới vẫn được lưu.
          if (_shown[kind] != value) continue;
          _shown[kind] = _saved[kind]!;
          _notify();
          if (!_disposed) onError(error is AppFailure ? error : null);
        }
      }
    } finally {
      _saving.remove(kind);
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
