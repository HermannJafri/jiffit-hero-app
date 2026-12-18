import 'dart:async';

class OtpVerificationSingleFlight {
  bool _inFlight = false;
  bool _succeeded = false;

  bool get isInFlight => _inFlight;
  bool get hasSucceeded => _succeeded;

  Future<bool> submit({
    required Future<void> Function() verify,
    required FutureOr<void> Function() onSuccess,
  }) async {
    if (_inFlight || _succeeded) return false;
    _inFlight = true;
    try {
      await verify();
      if (_succeeded) return false;
      _succeeded = true;
      await onSuccess();
      return true;
    } catch (_) {
      if (!_succeeded) _inFlight = false;
      rethrow;
    } finally {
      if (!_succeeded) _inFlight = false;
    }
  }
}
