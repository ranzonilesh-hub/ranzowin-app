
import 'package:cloud_firestore/cloud_firestore.dart';

class Tournament {
  final String id;
  final String title;
  final String gameMode;
  final String matchType;
  final int teamSize;
  final int maxSlots;
  final String slotType;
  final List<String> joiningOptions;
  final String status;
  final DateTime startAt;

  Tournament({
    required this.id,
    required this.title,
    required this.gameMode,
    required this.matchType,
    required this.teamSize,
    required this.maxSlots,
    required this.slotType,
    required this.joiningOptions,
    required this.status,
    required this.startAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'title': title,
      'gameMode': gameMode,
      'matchType': matchType,
      'teamSize': teamSize,
      'maxSlots': maxSlots,
      'slotType': slotType,
      'joiningOptions': joiningOptions,
      'status': status,
      'startAt': Timestamp.fromDate(startAt),
      'createdAt': FieldValue.serverTimestamp(),
    };
  }
}
