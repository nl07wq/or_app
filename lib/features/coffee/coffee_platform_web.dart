import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

class CoffeePlatform {
  web.AudioContext? _audio;
  web.PeriodicWave? _wave;
  final _oscillators = <web.OscillatorNode>[];
  web.WakeLockSentinel? _lock;
  bool _desired = false;
  bool _requesting = false;
  bool _disposed = false;

  Future<bool> unlock() async {
    try {
      if (_disposed) return false;
      _audio ??= web.AudioContext();
      return await reactivate();
    } catch (_) {
      return false;
    }
  }

  Future<bool> reactivate() async {
    final audio = _audio;
    if (_disposed || audio == null) return false;
    try {
      if (audio.state != 'running') {
        await audio.resume().toDart.timeout(const Duration(seconds: 2));
      }
      return audio.state == 'running';
    } catch (_) {
      return false;
    }
  }

  bool play(
    List<int> pattern,
    double gain, {
    int hz = 2000,
    int gap = 100,
    int? confirmationFrom,
  }) {
    final audio = _audio;
    if (_disposed || audio == null || audio.state != 'running') return false;
    stop();
    if (gain == 0) return true;
    var start = audio.currentTime + .01;
    final wave = _wave ??= audio.createPeriodicWave(
      List<JSNumber>.filled(6, 0.toJS).toJS,
      <double>[0, 1, 0, .24, 0, .08].map((v) => v.toJS).toList().toJS,
    );
    var toneIndex = 0;
    for (final tone in pattern) {
      if (tone < 0) {
        start += -tone / 1000;
        continue;
      }
      final osc = audio.createOscillator();
      final envelope = audio.createGain();
      osc.setPeriodicWave(wave);
      final isConfirmation =
          confirmationFrom != null && toneIndex >= confirmationFrom;
      osc.frequency.value = isConfirmation ? 2200 : hz.toDouble();
      toneIndex++;
      osc.connect(envelope);
      envelope.connect(audio.destination);
      final end = start + tone / 1000;
      envelope.gain.setValueAtTime(0, start);
      envelope.gain.linearRampToValueAtTime(gain * .16, start + .005);
      envelope.gain.setValueAtTime(gain * .16, end - .005);
      envelope.gain.linearRampToValueAtTime(0, end);
      osc.onended = ((web.Event _) {
        _oscillators.remove(osc);
        osc.disconnect();
        envelope.disconnect();
      }).toJS;
      _oscillators.add(osc);
      osc.start(start);
      osc.stop(end);
      start =
          end + (confirmationFrom == null || isConfirmation ? gap / 1000 : 0);
    }
    return true;
  }

  void stop() {
    for (final osc in List.of(_oscillators)) {
      try {
        osc.stop();
      } catch (_) {}
    }
  }

  Future<void> keepAwake(bool enabled) async {
    _desired = enabled;
    if (!enabled) {
      final lock = _lock;
      _lock = null;
      try {
        if (lock != null && !lock.released) await lock.release().toDart;
      } catch (_) {}
      return;
    }
    if (_requesting ||
        _lock?.released == false ||
        web.document.visibilityState != 'visible' ||
        !web.window.navigator.hasProperty('wakeLock'.toJS).toDart) {
      return;
    }
    _requesting = true;
    try {
      final lock = await web.window.navigator.wakeLock.request('screen').toDart;
      if (!_desired) {
        await lock.release().toDart;
      } else {
        _lock = lock;
      }
    } catch (_) {
      // Wake lock can be unavailable or rejected without affecting timing.
    } finally {
      _requesting = false;
    }
  }

  void dispose() {
    _disposed = true;
    stop();
    keepAwake(false);
    _audio?.close();
  }
}
