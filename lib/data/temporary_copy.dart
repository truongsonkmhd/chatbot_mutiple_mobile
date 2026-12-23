import 'dart:io';

/// Xóa bản sao tạm mà trình chọn ảnh để lại trong thư mục tạm của app.
///
/// Tệp ở mọi nơi khác có thể là ảnh gốc của người dùng: không đụng tới. Không
/// xóa được thì thôi, hệ điều hành sẽ tự dọn.
Future<void> deleteTemporaryCopy(String path) async {
  final file = File(path);
  if (!file.isAbsolute) return;
  try {
    // Đường dẫn thật, để `..` hay liên kết không dẫn ra ngoài.
    final folder = await file.parent.resolveSymbolicLinks();
    for (final root in _temporaryFolders()) {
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

/// Trên Android, thư mục tạm của Dart là `code_cache`, còn trình chọn ảnh ghi
/// vào `cache` ngay bên cạnh.
List<Directory> _temporaryFolders() {
  final temporary = Directory.systemTemp;
  return [
    temporary,
    if (temporary.uri.pathSegments.lastWhere((s) => s.isNotEmpty) ==
        'code_cache')
      Directory.fromUri(temporary.parent.uri.resolve('cache/')),
  ];
}
