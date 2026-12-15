import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

class AnnouncementBar extends StatefulWidget {
  const AnnouncementBar({super.key});

  static const String defaultText =
      'Naye tournaments aa rahe hain, abhi join karo!';

  @override
  State<AnnouncementBar> createState() => _AnnouncementBarState();
}

class _AnnouncementBarState extends State<AnnouncementBar> {
  late final Stream<DocumentSnapshot> _announcementStream;

  @override
  void initState() {
    super.initState();
    _announcementStream = FirebaseFirestore.instance
        .collection('config')
        .doc('home')
        .snapshots();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot>(
      stream: _announcementStream,
      builder: (context, snapshot) {
        final data = snapshot.data?.data() as Map<String, dynamic>?;
        final saved = (data?['announcement'] ?? '').toString().trim();
        final text = saved.isEmpty ? AnnouncementBar.defaultText : saved;

        return GestureDetector(
          onTap: () {
            showDialog(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text('Announcement'),
                content: Text(text),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('OK'),
                  ),
                ],
              ),
            );
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0x1FF44336),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                const Icon(Icons.campaign, color: Colors.red),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const Icon(Icons.chevron_right, color: Colors.red),
              ],
            ),
          ),
        );
      },
    );
  }
}

// ===== FILE END =====
