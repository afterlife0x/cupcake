/// Runs one asynchronous pass at a time and repeats it while there may be more
/// work.
///
/// A [request] that arrives while a pass runs is not dropped: another pass
/// follows. A pass that returns `true` (it consumed an item, for example one
/// Guardian link from the native inbox) also schedules another pass, so items
/// queued while the previous one was open are taken in turn.
class SerialPump {
  SerialPump(this._pass, {this.maxPasses = 16});

  final Future<bool> Function() _pass;

  /// Upper bound of passes per [request], so a source that never runs dry
  /// cannot keep the app busy; a later request continues.
  final int maxPasses;

  bool _running = false;
  bool _again = false;

  bool get running => _running;

  Future<void> request() async {
    if (_running) {
      _again = true;
      return;
    }
    _running = true;
    try {
      var passes = 0;
      do {
        _again = false;
        passes++;
        if (await _pass()) _again = true;
      } while (_again && passes < maxPasses);
    } finally {
      _running = false;
    }
  }
}
