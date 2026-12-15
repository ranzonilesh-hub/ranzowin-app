import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

// false = aapke app jaisa dark look, true = video jaisa white look
const bool kLightLook = false;

class TUI {
  static const Color red = Color(0xFFDC2626);
  static const Color gold = Color(0xFFF59E0B);
  static const Color green = Color(0xFF10B981);
  static const Color grey = Color(0xFF94A3B8);

  static const Color bg = kLightLook ? Color(0xFFF6F7FB) : Color(0xFF070101);
  static const Color card = kLightLook ? Color(0xFFFFFFFF) : Color(0xFF1E0808);
  static const Color field = kLightLook ? Color(0xFFF2F2F5) : Color(0xFF0D0303);
  static const Color text = kLightLook ? Color(0xFF16161A) : Color(0xFFF8FAFC);
  static const Color sub = kLightLook ? Color(0xFF6E6E78) : Color(0xFF94A3B8);
  static const Color line = kLightLook ? Color(0xFFE7E7EC) : Color(0xFF5C1212);
}

// "CS 1 VS 1" -> "cs_1_vs_1"
String tuiSlug(String s) {
  return s
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
}

const List<String> _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

// 23 Nov 2026, 2:00 PM
String formatWhen(DateTime d) {
  final hour = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final minute = d.minute.toString().padLeft(2, '0');
  final period = d.hour >= 12 ? 'PM' : 'AM';
  return '${d.day} ${_months[d.month - 1]} ${d.year}, $hour:$minute $period';
}

String normalizeTournamentStatus(dynamic value) {
  final status = (value ?? '').toString().trim().toLowerCase().replaceAll(
    RegExp(r'[^a-z]'),
    '',
  );
  if (status.contains('cancel')) return 'cancelled';
  if (status.contains('complete') ||
      status.contains('finish') ||
      status.contains('result') ||
      status.contains('ended')) {
    return 'completed';
  }
  if (status.contains('live') ||
      status.contains('ongoing') ||
      status.contains('running')) {
    return 'live';
  }
  return 'upcoming';
}

// live / upcoming / completed / cancelled
String matchState(Map<String, dynamic> m) {
  final status = normalizeTournamentStatus(m['status']);
  if (status == 'cancelled') return 'cancelled';
  if (status == 'completed') return 'completed';
  if (status == 'live') return 'live';

  final t = m['dateTime'];
  if (t is Timestamp) {
    final start = t.toDate();
    final now = DateTime.now();
    if (now.isAfter(start.add(const Duration(hours: 4)))) return 'completed';
    if (!now.isBefore(start)) return 'live';
  }
  return 'upcoming';
}

// Khaali ho to null
String? textOf(Map<String, dynamic> m, String key) {
  final v = (m[key] ?? '').toString().trim();
  return v.isEmpty ? null : v;
}

// Type: data mein 'type' ho to wahi, nahi to mode ke naam se (1 vs 1, 2 vs 2, Solo...)
String? typeOf(Map<String, dynamic> m) {
  final t = textOf(m, 'type');
  if (t != null) return t;

  final mode = (m['mode'] ?? '').toString().toUpperCase();
  final vs = RegExp(r'(\d+)\s*VS\s*(\d+)').firstMatch(mode);
  if (vs != null) return '${vs.group(1)} vs ${vs.group(2)}';
  if (mode.contains('SOLO')) return 'Solo';
  if (mode.contains('DUO')) return 'Duo';
  if (mode.contains('SQUAD')) return 'Squad';
  return null;
}

// App ke andar jitni images bundle hui hain unki list
Future<List<String>> loadAssetList() async {
  try {
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    return manifest.listAssets();
  } catch (_) {
    return [];
  }
}

// assets/modes/<game>/<mode>.<koi bhi extension>
String? modeImage(List<String> assets, String game, String mode) {
  final prefix = 'assets/modes/${tuiSlug(game)}/${tuiSlug(mode)}.';
  for (final a in assets) {
    if (a.startsWith(prefix)) return a;
  }
  return null;
}

Widget coinIcon([double size = 16]) {
  return Icon(Icons.monetization_on, size: size, color: TUI.gold);
}

Widget tuiCard({
  required Widget child,
  EdgeInsetsGeometry padding = const EdgeInsets.all(16),
  EdgeInsetsGeometry margin = const EdgeInsets.only(bottom: 12),
}) {
  return Container(
    width: double.infinity,
    margin: margin,
    padding: padding,
    decoration: BoxDecoration(
      color: TUI.card,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: TUI.line),
    ),
    child: child,
  );
}

Widget statValue(String v, {bool coin = false, double size = 16}) {
  return Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (coin) ...[coinIcon(size + 2), const SizedBox(width: 4)],
      Text(
        v,
        style: TextStyle(
          color: TUI.text,
          fontSize: size,
          fontWeight: FontWeight.w800,
        ),
      ),
    ],
  );
}

Widget statCell(String label, Widget value, {bool muted = false}) {
  return Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        label,
        style: TextStyle(
          color: muted ? TUI.sub : TUI.text,
          fontSize: 10.5,
          fontWeight: muted ? FontWeight.w600 : FontWeight.w800,
          letterSpacing: 0.3,
        ),
      ),
      const SizedBox(height: 6),
      value,
    ],
  );
}

Widget statusChip(String state) {
  Color c;
  String label;
  switch (state) {
    case 'live':
      c = TUI.green;
      label = 'LIVE';
      break;
    case 'completed':
      c = TUI.grey;
      label = 'COMPLETED';
      break;
    case 'cancelled':
      c = const Color(0xFFD32F2F);
      label = 'CANCELLED';
      break;
    default:
      c = TUI.red;
      label = 'UPCOMING';
  }
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: c.withValues(alpha: 0.15),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      label,
      style: TextStyle(
        color: c,
        fontSize: 11,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.4,
      ),
    ),
  );
}

// Gol logo (app ka icon)
class TuiAvatar extends StatelessWidget {
  final double size;
  const TuiAvatar({super.key, this.size = 40});

  @override
  Widget build(BuildContext context) {
    return ClipOval(
      child: Image.asset(
        'assets/icon/icon.png',
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stack) => Container(
          width: size,
          height: size,
          color: TUI.red,
          child: Icon(
            Icons.sports_esports,
            color: Colors.white,
            size: size * 0.55,
          ),
        ),
      ),
    );
  }
}
