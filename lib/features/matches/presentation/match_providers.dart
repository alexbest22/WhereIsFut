import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/firebase/firebase_providers.dart';
import '../data/firebase_match_repository.dart';
import '../domain/match_repository.dart';

final matchRepositoryProvider = Provider<MatchRepository>((ref) {
  final services = ref.watch(firebaseServicesProvider);
  return FirebaseMatchRepository(services.firestore, services.functions);
});

final matchesProvider = StreamProvider.autoDispose
    .family<List<FootballMatch>, (String, String)>((ref, key) {
      return ref.watch(matchRepositoryProvider).watchMatches(key.$2);
    });
final matchProvider = StreamProvider.autoDispose
    .family<FootballMatch, (String, String, String)>((ref, key) {
      return ref.watch(matchRepositoryProvider).watchMatch(key.$2, key.$3);
    });
final attendanceProvider = StreamProvider.autoDispose
    .family<List<AttendanceEntry>, (String, String, String)>((ref, key) {
      return ref.watch(matchRepositoryProvider).watchAttendance(key.$2, key.$3);
    });
