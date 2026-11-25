import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'browser_live_match_effects_stub.dart'
    if (dart.library.js_interop) 'browser_live_match_effects.dart';

abstract interface class LiveMatchEffects {
  Future<void> awake(bool enabled);

  /// Chamado durante um toque do usuário na súmula. O navegador só deixa
  /// tocar o apito sozinho, no fim do tempo, depois que o som foi liberado
  /// por um gesto.
  void unlock();
  Future<void> alarm();
  Future<void> close();
}

final liveEffectsProvider = Provider.autoDispose<LiveMatchEffects>((ref) {
  final effects = browserLiveMatchEffects() ?? NativeLiveMatchEffects();
  ref.onDispose(effects.close);
  return effects;
});

final class NativeLiveMatchEffects implements LiveMatchEffects {
  final _audio = AudioPlayer();
  @override
  Future<void> awake(bool enabled) => WakelockPlus.toggle(enable: enabled);
  @override
  void unlock() {}
  @override
  Future<void> alarm() =>
      _audio.play(AssetSource('audio/fim_partida.wav'), volume: 0.4);
  @override
  Future<void> close() async {
    await WakelockPlus.disable();
    await _audio.dispose();
  }
}
