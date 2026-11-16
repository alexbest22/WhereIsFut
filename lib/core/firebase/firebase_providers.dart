import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'firebase_services.dart';

final firebaseServicesProvider = Provider<FirebaseServices>((ref) {
  throw StateError('Inicialize os serviços Firebase antes de abrir o app.');
});
