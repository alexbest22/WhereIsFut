import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:ui_web' as ui_web;

import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:web/web.dart' as web;

import 'live_match_effects.dart';

/// Apito e tela acesa no navegador. Usado quando o app roda na web.
LiveMatchEffects? browserLiveMatchEffects() => BrowserLiveMatchEffects();

/// O apito toca sem toque do usuário (fim do tempo, encerramento depois da
/// sincronização). Navegadores como o Safari só permitem isso a um elemento de
/// áudio que já tocou durante um gesto, então [unlock] toca o apito sem som no
/// primeiro toque na súmula e o mesmo elemento é reutilizado no alarme.
final class BrowserLiveMatchEffects implements LiveMatchEffects {
  BrowserLiveMatchEffects()
    : _audio = web.HTMLAudioElement()
        ..src = ui_web.assetManager.getAssetUrl('assets/audio/fim_partida.wav')
        ..preload = 'auto'
        ..volume = 0.4;
  final web.HTMLAudioElement _audio;
  bool _unlocked = false, _unlocking = false;
  int _alarms = 0;

  @override
  Future<void> awake(bool enabled) => WakelockPlus.toggle(enable: enabled);

  @override
  void unlock() {
    if (_unlocked || _unlocking) return;
    _unlocking = true;
    final alarms = _alarms;
    _audio.muted = true;
    // play() precisa ser chamado dentro do gesto; por isso não há await antes.
    _audio
        .play()
        .toDart
        .then((_) {
          _unlocked = true;
          // Um alarme iniciado nesse meio tempo continua tocando.
          if (_alarms == alarms) {
            _audio
              ..pause()
              ..currentTime = 0;
          }
        }, onError: (Object _) {})
        .whenComplete(() {
          _unlocking = false;
          if (_alarms == alarms) _audio.muted = false;
        });
  }

  @override
  Future<void> alarm() async {
    _alarms++;
    _audio
      ..muted = false
      ..currentTime = 0;
    // Vibra no Android quando o navegador permite; não substitui o som.
    final JSObject navigator = web.window.navigator;
    if (navigator.has('vibrate')) {
      web.window.navigator.vibrate(
        [300, 150, 300].map((v) => v.toJS).toList().toJS,
      );
    }
    await _audio.play().toDart;
  }

  @override
  Future<void> close() async {
    _audio
      ..pause()
      ..removeAttribute('src')
      ..load();
    await WakelockPlus.disable();
  }
}
