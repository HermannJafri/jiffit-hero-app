class HeroPaymentSingleFlight {
  bool _inFlight = false;

  bool get isInFlight => _inFlight;

  Future<T?> run<T>(Future<T> Function() action) async {
    if (_inFlight) return null;
    _inFlight = true;
    try {
      return await action();
    } finally {
      _inFlight = false;
    }
  }
}
