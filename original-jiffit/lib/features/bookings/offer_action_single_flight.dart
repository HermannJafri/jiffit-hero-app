class OfferActionSingleFlight {
  final Set<int> _inFlight = <int>{};
  final Set<int> _terminal = <int>{};

  bool isTerminal(int id) => _terminal.contains(id);
  void markTerminal(int id) => _terminal.add(id);

  Future<bool> run(int id, Future<void> Function() action) async {
    if (_terminal.contains(id) || !_inFlight.add(id)) return false;
    try {
      await action();
      _terminal.add(id);
      return true;
    } finally {
      _inFlight.remove(id);
    }
  }
}
