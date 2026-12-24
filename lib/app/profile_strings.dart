/// Chữ của trang cá nhân.
abstract final class ProfileStrings {
  static const title = 'Trang cá nhân';

  // Ảnh
  static const picture = 'Ảnh đại diện';
  static const changePicture = 'Đổi ảnh';
  static const removePicture = 'Xoá ảnh';
  static const removePictureTitle = 'Xoá ảnh đại diện?';
  static const savingPicture = 'Đang lưu ảnh…';
  static const pictureSaved = 'Đã đổi ảnh đại diện.';
  static const pictureRemoved = 'Đã xoá ảnh đại diện.';
  static const pictureRejected =
      'Ảnh này không dùng được. Hãy chọn ảnh JPG hoặc PNG dưới 5 MB.';
  static const pictureFailed = 'Chưa đổi được ảnh.';

  // Đang trực
  static const onDuty = 'Đang trực';
  static const onDutyOn =
      'Khách mới có thể được giao cho bạn. Muốn nghỉ thì tắt ở đây, đừng chỉ '
      'đóng app.';
  static const onDutyOff =
      'Khách mới không được giao cho bạn. Đăng nhập lại thì tự bật.';
  static const onDutyFailed = 'Chưa đổi được trạng thái trực.';

  // Thông tin
  static const info = 'Thông tin';
  static const fullName = 'Họ và tên';
  static const nameRequired = 'Hãy nhập họ và tên.';
  static const nameMaxLength = 100;
  static const save = 'Lưu tên';
  static const saving = 'Đang lưu…';
  static const nameSaved = 'Đã lưu tên.';
  static const nameFailed = 'Chưa lưu được tên.';
  static const email = 'Email';
  static const emailOnWeb = 'Đổi trên bản web';
  static const role = 'Vai trò';
  static const reloadFailed = 'Chưa tải được thông tin mới nhất.';

  // Mật khẩu
  static const changePassword = 'Đổi mật khẩu';
  static const currentPassword = 'Mật khẩu hiện tại';
  static const newPassword = 'Mật khẩu mới';
  static const confirmPassword = 'Nhập lại mật khẩu mới';
  static const passwordRule =
      'Ít nhất 8 ký tự, có 3 trong 4 loại: chữ hoa, chữ thường, số, ký tự đặc '
      'biệt.';
  static const othersSignedOut =
      'Đổi xong, các máy khác đang dùng tài khoản này sẽ bị đăng xuất. Máy '
      'này thì không.';
  static const currentRequired = 'Hãy nhập mật khẩu hiện tại.';
  static const passwordWeak = 'Mật khẩu mới chưa đủ mạnh.';
  static const passwordMismatch = 'Hai lần nhập mật khẩu mới không giống nhau.';
  static const currentWrong = 'Mật khẩu hiện tại không đúng.';
  static const changing = 'Đang đổi…';
  static const passwordChanged =
      'Đã đổi mật khẩu. Các máy khác đã bị đăng xuất.';
  static const passwordFailed = 'Chưa đổi được mật khẩu.';
  static const passwordUnknown =
      'Chưa rõ mật khẩu đã đổi chưa. Lần đăng nhập tới, hãy thử mật khẩu mới '
      'trước; không được thì dùng mật khẩu cũ.';

  static const outcomeUnknown =
      'Chưa rõ máy chủ đã lưu chưa. Hãy xem lại trước khi thử lại.';
}
