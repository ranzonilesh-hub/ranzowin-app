
import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/tournament.dart';

class TournamentService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  Future<void> createTournament(Tournament tournament) async {
    await _db
        .collection('tournaments')
        .doc(tournament.id)
        .set(tournament.toMap());
  }
}
