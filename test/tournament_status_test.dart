import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:arena_app/screens/tournament_ui.dart';

void main() {
  group('normalizeTournamentStatus', () {
    test('normalizes status variants without dropping unknown values', () {
      expect(normalizeTournamentStatus('  ON-GOING  '), 'live');
      expect(normalizeTournamentStatus('Running now'), 'live');
      expect(normalizeTournamentStatus('not started'), 'upcoming');
      expect(normalizeTournamentStatus('Match finished'), 'completed');
      expect(normalizeTournamentStatus('cancelled_by_admin'), 'cancelled');
      expect(normalizeTournamentStatus('status not recognized'), 'upcoming');
      expect(normalizeTournamentStatus(null), 'upcoming');
    });

    test('keeps normalized matches in a visible list state', () {
      expect(matchState({'status': 'CANCELLED_BY_ADMIN'}), 'cancelled');
      expect(matchState({'status': 'Match completed'}), 'completed');
      expect(matchState({'status': 'unrecognized status'}), 'upcoming');
    });

    test('derives live and completed states from Timestamp when upcoming', () {
      final now = DateTime.now();
      expect(
        matchState({
          'status': 'upcoming',
          'dateTime': Timestamp.fromDate(now.add(const Duration(hours: 2))),
        }),
        'upcoming',
      );
      expect(
        matchState({
          'status': 'upcoming',
          'dateTime': Timestamp.fromDate(now.subtract(const Duration(minutes: 15))),
        }),
        'live',
      );
      expect(
        matchState({
          'status': 'upcoming',
          'dateTime': Timestamp.fromDate(now.subtract(const Duration(hours: 5))),
        }),
        'completed',
      );
    });
  });

  group('tournament UI helpers', () {
    test('tuiSlug and typeOf normalize game and mode labels', () {
      expect(tuiSlug('CS 1 VS 1'), 'cs_1_vs_1');
      expect(typeOf({'mode': 'CS 2 VS 2'}), '2 vs 2');
      expect(typeOf({'mode': 'CLASSIC SQUAD'}), 'Squad');
      expect(typeOf({'type': 'Custom', 'mode': 'SOLO'}), 'Custom');
    });
  });
}
