import 'package:material_ui/material_ui.dart';

import '../../widgets/app_widgets.dart';

String initialsOf(String name) {
  final parts =
      name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) return parts.first[0].toUpperCase();
  return (parts.first[0] + parts.last[0]).toUpperCase();
}

/// Round avatar: network photo, initials fallback.
class ProfileAvatar extends StatelessWidget {
  final String name;
  final String? photoUrl;
  final double radius;
  const ProfileAvatar({
    super.key,
    required this.name,
    this.photoUrl,
    this.radius = 28,
  });

  @override
  Widget build(BuildContext context) {
    final initials = CircleAvatar(
      radius: radius,
      backgroundColor: const Color(0xFFDCE9FA),
      child: Text(initialsOf(name),
          style: TextStyle(
              fontSize: radius * 0.7,
              fontWeight: FontWeight.w700,
              color: AppColors.blue)),
    );
    final url = photoUrl;
    if (url == null || url.isEmpty) return initials;
    return ClipOval(
      child: SizedBox(
        width: radius * 2,
        height: radius * 2,
        child: Image.network(
          url,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => initials,
          loadingBuilder: (_, child, p) => p == null ? child : initials,
        ),
      ),
    );
  }
}