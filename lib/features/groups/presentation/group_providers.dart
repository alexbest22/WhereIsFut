import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/firebase/firebase_providers.dart';
import '../data/firebase_group_repository.dart';
import '../domain/group_repository.dart';

final groupRepositoryProvider = Provider<GroupRepository>((ref) {
  final services = ref.watch(firebaseServicesProvider);
  return FirebaseGroupRepository(services.firestore, services.functions);
});
