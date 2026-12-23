import 'dart:io';

/// Xóa bản sao tạm mà trình chọn ảnh hoặc tệp để lại trong thư mục tạm của app.
///
/// Tệp ở mọi nơi khác có thể là bản gốc của người dùng: không đụng tới. Không
/// xóa được thì thôi, hệ điều hành sẽ tự dọn.
Future<void> deleteTemporaryCopy(String path) async {
  final file = File(path);
  if (!file.isAbsolute) return;
  try {
    // Đường dẫn thật, để `..` hay liên kết không dẫn ra ngoài.
    final folder = await file.parent.resolveSymbolicLinks();
    for (final root in [Directory.systemTemp, ?_androidCache()]) {
      if (!await root.exists()) continue;
      final rootPath = await root.resolveSymbolicLinks();
      if (folder == rootPath ||
          folder.startsWith('$rootPath${Platform.pathSeparator}')) {
        await file.delete();
        return;
      }
    }
  } on FileSystemException {
    // Đã mất hoặc không có quyền.
  }
}

/// Những thứ trình chọn ảnh hoặc tệp tự tạo trong thư mục tạm, để so trước và
/// sau khi chọn; null khi không xem được.
///
/// Android chép mỗi mục vào `cache/<uuid>/` và không báo đường dẫn khi ảnh bị
/// thu nhỏ hoặc cả lượt chọn hỏng. iOS ghi ảnh thành
/// `image_picker_<uuid>-<số>.<đuôi>` và không báo gì khi cả lượt chọn hỏng.
Set<String>? listPickerCopies() {
  final cache = _androidCache();
  try {
    return {
      for (final entity in (cache ?? Directory.systemTemp).listSync(
        followLinks: false,
      ))
        if (cache == null
            ? entity is File && _iosCopy.hasMatch(_nameOf(entity))
            : entity is Directory && _uuid.hasMatch(_nameOf(entity)))
          entity.path,
    };
  } on FileSystemException {
    return null;
  }
}

/// Xóa những thứ không có trong [before]. Không rõ trước đó có gì thì thôi.
void deleteNewPickerCopies(Set<String>? before) {
  if (before == null) return;
  for (final path in listPickerCopies() ?? const <String>{}) {
    if (before.contains(path)) continue;
    try {
      // Gặp liên kết thì chỉ xóa liên kết, không đi theo.
      File(path).deleteSync(recursive: true);
    } on FileSystemException {
      // Hệ điều hành sẽ tự dọn.
    }
  }
}

const _uuidPattern = r'[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}';
final _uuid = RegExp('^$_uuidPattern\$', caseSensitive: false);
final _iosCopy = RegExp(
  '^image_picker_$_uuidPattern-[0-9a-f-]+\\.[a-z0-9]+\$',
  caseSensitive: false,
);

/// Trên Android, thư mục tạm của Dart là `code_cache`, còn trình chọn ảnh ghi
/// vào `cache` ngay bên cạnh. null khi không phải Android.
Directory? _androidCache() {
  final temporary = Directory.systemTemp;
  return _nameOf(temporary) == 'code_cache'
      ? Directory.fromUri(temporary.parent.uri.resolve('cache/'))
      : null;
}

String _nameOf(FileSystemEntity entity) =>
    entity.uri.pathSegments.lastWhere((part) => part.isNotEmpty);
