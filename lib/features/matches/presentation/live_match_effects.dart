import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

abstract interface class LiveMatchEffects {
  Future<void> awake(bool enabled);
  Future<void> alarm();
  Future<void> close();
}

final liveEffectsProvider = Provider.autoDispose<LiveMatchEffects>((ref) {
  final effects = NativeLiveMatchEffects();
  ref.onDispose(effects.close);
  return effects;
});

final class NativeLiveMatchEffects implements LiveMatchEffects {
  final _audio = AudioPlayer();
  @override
  Future<void> awake(bool enabled) => WakelockPlus.toggle(enable: enabled);
  @override
  Future<void> alarm() =>
      _audio.play(AssetSource('audio/fim_partida.wav'), volume: 0.4);
  @override
  Future<void> close() async {
    await WakelockPlus.disable();
    await _audio.dispose();
  }
}
