import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

/// Derives up to two uppercase initials from a user's [name] or [email].
String userInitials({String? name, String? email}) {
  final trimmedName = name?.trim() ?? '';
  final raw = trimmedName.isNotEmpty
      ? trimmedName
      : (email != null && email.trim().isNotEmpty
            ? email.trim().split('@').first
            : '');
  if (raw.isEmpty) return 'U';
  final parts = raw.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).take(2);
  final initials = parts.map((p) => p[0].toUpperCase()).join();
  return initials.isNotEmpty ? initials : 'U';
}

/// Returns a trimmed HTTP(S) avatar URL, or `null` when missing or invalid.
String? normalizeAvatarUrl(String? raw) {
  final trimmed = raw?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;
  final uri = Uri.tryParse(trimmed);
  if (uri == null || !uri.hasScheme || uri.host.isEmpty) return null;
  final scheme = uri.scheme.toLowerCase();
  if (scheme != 'http' && scheme != 'https') return null;
  return trimmed;
}

/// Circular user avatar showing local preview bytes, a network photo, or initials.
class UserAvatar extends StatelessWidget {
  const UserAvatar({
    super.key,
    this.name,
    this.email,
    this.avatarUrl,
    this.previewBytes,
    this.radius = 20,
    this.backgroundColor,
    this.foregroundColor,
    this.imageKey,
    this.networkImageKey,
    this.initialsKey,
  });

  final String? name;
  final String? email;
  final String? avatarUrl;
  final Uint8List? previewBytes;
  final double radius;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final Key? imageKey;
  final Key? networkImageKey;
  final Key? initialsKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final diameter = radius * 2;
    final bg = backgroundColor ?? colors.primaryContainer;
    final fg = foregroundColor ?? colors.onPrimaryContainer;
    final initials = userInitials(name: name, email: email);

    final initialsAvatar = CircleAvatar(
      key: initialsKey,
      radius: radius,
      backgroundColor: bg,
      foregroundColor: fg,
      child: Text(
        initials,
        style: TextStyle(
          color: fg,
          fontSize: (radius * 0.72).clamp(9.0, 22.0),
          fontWeight: FontWeight.w600,
        ),
      ),
    );

    final bytes = previewBytes;
    if (bytes != null) {
      return ClipOval(
        child: Image.memory(
          bytes,
          key: imageKey,
          width: diameter,
          height: diameter,
          fit: BoxFit.cover,
        ),
      );
    }

    final validUrl = normalizeAvatarUrl(avatarUrl);
    if (validUrl != null) {
      return ClipOval(
        child: Image.network(
          validUrl,
          key: networkImageKey,
          width: diameter,
          height: diameter,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => initialsAvatar,
        ),
      );
    }

    return initialsAvatar;
  }
}
