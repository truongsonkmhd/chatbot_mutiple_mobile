import 'package:flutter/material.dart';

/// Chữ trên ảnh đại diện: chữ đầu của từ đầu và từ cuối, "Nguyễn Thảo Vy"
/// thành "NV". Tên không có chữ (số điện thoại) thì là hình người.
class Initials extends StatelessWidget {
  const Initials(this.name, {super.key, required this.radius});

  final String name;

  /// Bán kính vòng tròn chứa nó.
  final double radius;

  static final _separator = RegExp(r'\s+');
  static final _letter = RegExp(r'^\p{L}', unicode: true);
  static final _shown = RegExp(r'^[\p{L}\p{N}]', unicode: true);

  static String of(String name) {
    final words = name.trim().split(_separator).where(_shown.hasMatch).toList();
    if (!words.any(_letter.hasMatch)) return '';
    final ends = [words.first, if (words.length > 1) words.last];
    return ends.map((word) => word.characters.first.toUpperCase()).join();
  }

  @override
  Widget build(BuildContext context) {
    final text = of(name);
    if (text.isEmpty) {
      return Icon(Icons.person, size: radius * 1.1, color: Colors.white);
    }
    return Text(
      text,
      style: TextStyle(
        color: Colors.white,
        fontSize: radius * (text.characters.length > 1 ? .68 : .8),
        letterSpacing: 0,
        fontWeight: FontWeight.w600,
      ),
      // Tên đầy đủ nằm bên cạnh và phóng to được.
      textScaler: TextScaler.noScaling,
    );
  }
}
