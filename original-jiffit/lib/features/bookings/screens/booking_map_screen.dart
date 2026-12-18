import 'dart:async';
import 'dart:math';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/api_client.dart';
import '../../../core/api_endpoints.dart';
import '../../../core/theme.dart';
import '../models/booking_model.dart';
import '../providers/booking_provider.dart';
import '../../../core/app_language.dart';
import '../../app_settings/app_settings_provider.dart';

/// How close the hero must be before "I've Arrived" unlocks.

enum _Phase { loading, ready, error }

/// A plain latitude/longitude pair.
///
/// This screen used to render a full in-app Google map, and took its point type
/// from that package. Driving now happens in Google Maps itself, so the screen
/// carries no map and no reason to depend on one.
class _Point {
  final double lat;
  final double lng;
  const _Point(this.lat, this.lng);
}

/// Where the hero is sent to reach a customer.
///
/// The in-app map is gone. Heroes drive with Google Maps regardless — it has
/// the live traffic, the lane guidance and the voice, and it keeps running when
/// the phone is in a pocket — so the previous screen's route line and follow
/// mode were a second, worse copy of navigation that also had to be kept alive
/// on screen to work.
///
/// What only this app can do is what stayed: resolving the destination when the
/// booking's pin is wrong, measuring the hero against the arrival geofence, and
/// recording arrival. Those need no map to work, only a GPS fix.
class BookingMapScreen extends ConsumerStatefulWidget {
  final BookingModel booking;
  final bool arrivalMode;

  const BookingMapScreen({
    super.key,
    required this.booking,
    this.arrivalMode = false,
  });

  @override
  ConsumerState<BookingMapScreen> createState() => _BookingMapScreenState();
}

class _BookingMapScreenState extends ConsumerState<BookingMapScreen> {
  /// How close the hero has to be, as the dashboard currently has it.
  /// Read at build time rather than captured once, so raising it on the
  /// dashboard reaches a hero already staring at this screen.
  double get _arrivalRadius =>
      ref.read(appSettingsProvider).booking.arrivalRadiusMeters;

  _Phase _phase = _Phase.loading;
  String? _errorMessage;

  _Point? _heroPos;
  _Point? _destinationPos;

  String? _distanceText;
  String? _durationText;

  double? _distanceToCustomerM;
  bool _markingArrived = false;

  StreamSubscription<Position>? _posStream;
  Timer? _pinRefresh;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _posStream?.cancel();
    _pinRefresh?.cancel();
    super.dispose();
  }

  // ── Destination + trip estimate ───────────────────────────────────────────

  Future<void> _load() async {
    setState(() {
      _phase = _Phase.loading;
      _errorMessage = null;
    });

    // The pin as the server has it now, not as the previous screen loaded it:
    // the office may have just corrected it for a hero standing at the door.
    final fresh = await ref
        .read(bookingProvider.notifier)
        .fetchBooking(widget.booking.id);
    final current = fresh ?? widget.booking;
    final customerPos = current.hasValidCoordinates
        ? _Point(current.latitude!, current.longitude!)
        : await _geocodeBookingAddress();

    if (customerPos == null) {
      setState(() {
        _phase = _Phase.error;
        _errorMessage =
            'Could not locate this address. Ask the customer to update their map pin.';
      });
      return;
    }

    _destinationPos = customerPos;

    Position? pos;
    try {
      pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );
    } catch (_) {}

    if (pos == null) {
      setState(() {
        _phase = _Phase.error;
        _errorMessage =
            'Could not get your location. Enable location permission and try again.';
      });
      return;
    }

    final heroPos = _Point(pos.latitude, pos.longitude);
    _heroPos = heroPos;
    _updateDistanceToCustomer(heroPos);

    // The route call is only for the distance and ETA shown below — there is no
    // line to draw any more. A failure costs the estimate, not the screen.
    try {
      // The booking's pin stays the destination even when the route call
      // fails. It used to be swapped for the written address, geocoded — which
      // for "Basant Vihar Colony, Lucknow" is the middle of the colony, not
      // the house — so one failed estimate sent the hero, and the arrival
      // check, to the wrong place. A failed route now only costs the ETA.
      final data = await _fetchRoute(heroPos, customerPos);

      if (!mounted) return;
      setState(() {
        _distanceText = data['distanceText'] as String?;
        _durationText = data['durationText'] as String?;
        _phase = _Phase.ready;
      });
      if (widget.arrivalMode) _startArrivalTracking();
    } on DioException catch (e) {
      if (!mounted) return;
      final msg = (e.response?.data as Map?)?['message'] as String?;
      setState(() {
        // The destination is known and the geofence still works off GPS, so
        // this is only a missing estimate — not a dead screen. Arrival mode
        // stays usable; navigation mode says what is missing.
        _phase = widget.arrivalMode ? _Phase.ready : _Phase.error;
        _errorMessage = msg ?? 'Could not fetch route. Check your connection.';
      });
      if (widget.arrivalMode) _startArrivalTracking();
    }
  }

  Future<Map<String, dynamic>> _fetchRoute(_Point from, _Point to) async {
    final res = await dio.get<Map<String, dynamic>>(
      APIEndpoints.mapsRoute,
      queryParameters: {
        'from_lat': from.lat,
        'from_lng': from.lng,
        'to_lat': to.lat,
        'to_lng': to.lng,
      },
    );
    return res.data!['data'] as Map<String, dynamic>;
  }

  Future<_Point?> _geocodeBookingAddress() async {
    try {
      final res = await dio.get<Map<String, dynamic>>(
        APIEndpoints.mapsGeocode,
        queryParameters: {'address': widget.booking.serviceAddress},
      );
      final data = res.data!['data'] as Map<String, dynamic>;
      final lat = (data['latitude'] as num).toDouble();
      final lng = (data['longitude'] as num).toDouble();
      if (!lat.isFinite ||
          !lng.isFinite ||
          lat < -90 ||
          lat > 90 ||
          lng < -180 ||
          lng > 180 ||
          (lat.abs() < 0.000001 && lng.abs() < 0.000001)) {
        return null;
      }
      return _Point(lat, lng);
    } on DioException {
      return null;
    }
  }

  // ── Arrival geofence ──────────────────────────────────────────────────────

  void _updateDistanceToCustomer(_Point heroPos) {
    final destination = _destinationPos;
    if (destination == null) return;
    final d = _distanceBetween(heroPos, destination);
    if (mounted) setState(() => _distanceToCustomerM = d);
  }

  /// Keeps the distance reading current while the hero travels.
  ///
  /// This used to follow the drawn route and trim it as the hero advanced.
  /// Without a route to draw, a plain GPS stream is all the geofence needs, and
  /// it is the cheaper of the two on battery.
  void _startArrivalTracking() {
    _pinRefresh ??= Timer.periodic(
      const Duration(seconds: 30),
      (_) => _refreshPin(),
    );
    _posStream ??=
        Geolocator.getPositionStream(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            distanceFilter: 8,
          ),
        ).listen((pos) {
          if (!mounted) return;
          _heroPos = _Point(pos.latitude, pos.longitude);
          _updateDistanceToCustomer(_heroPos!);
        });
  }

  /// Picks up a pin the office corrected while the hero is on this screen.
  ///
  /// The distance and the "I've Arrived" button used to go by the pin this
  /// screen opened with, for as long as it stayed open. A hero at the right
  /// door with a wrong pin stayed locked out even after the office moved the
  /// pin to them (Booking → "Set pin to where the hero is"), until they backed
  /// out and came in again — which nobody thinks to do. Returns whether the
  /// pin moved.
  Future<bool> _refreshPin() async {
    final fresh = await ref
        .read(bookingProvider.notifier)
        .fetchBooking(widget.booking.id);
    if (!mounted || fresh == null || !fresh.hasValidCoordinates) return false;
    final next = _Point(fresh.latitude!, fresh.longitude!);
    final previous = _destinationPos;
    if (previous != null && _distanceBetween(previous, next) < 1) return false;
    _destinationPos = next;
    if (_heroPos != null) _updateDistanceToCustomer(_heroPos!);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          context.l10n.text('The office updated the customer location.'),
        ),
      ),
    );
    return true;
  }

  Future<void> _markArrived() async {
    if (_markingArrived) return;
    setState(() => _markingArrived = true);
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );
      await ref
          .read(bookingProvider.notifier)
          .markArrived(
            widget.booking.id,
            lat: pos.latitude,
            lng: pos.longitude,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.l10n.text('Arrived — you can now start the job')),
          backgroundColor: context.jf.success,
        ),
      );
      context.pop();
    } catch (e) {
      if (!mounted) return;

      // The booking's real status may have moved on since this screen
      // opened — e.g. arrival was already recorded from another session,
      // the customer/dashboard cancelled it, or "on the way" never actually
      // took effect. Refetch and guide the hero forward instead of leaving
      // them stuck on a dead-end error with no way to proceed.
      final fresh = await ref
          .read(bookingProvider.notifier)
          .fetchBooking(widget.booking.id);
      if (!mounted) return;
      if (fresh != null && fresh.status != widget.booking.status) {
        await _recoverFromStaleStatus(fresh);
        return;
      }
      // Refused as too far, perhaps against an old pin: if the office has
      // moved it since, the hero can try again straight away.
      if (await _refreshPin()) {
        if (mounted) setState(() => _markingArrived = false);
        return;
      }
      if (!mounted) return;

      final msg = e is DioException
          ? ((e.response?.data as Map?)?['message'] as String? ??
                'Could not mark arrived')
          : 'Could not mark arrived';
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(msg), backgroundColor: Colors.red));
      setState(() => _markingArrived = false);
    }
  }

  Future<void> _recoverFromStaleStatus(BookingModel fresh) async {
    if (fresh.status == 'ACCEPTED') {
      // "On the way" never actually took effect — nothing to navigate away
      // from yet; let the hero retry from the detail screen.
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.l10n.text("This booking hasn't been marked on the way yet. Go back and tap \"I'm On The Way\" again."),
          ),
          backgroundColor: Colors.orange,
        ),
      );
      setState(() => _markingArrived = false);
      return;
    }

    String message;
    bool isSuccess;
    switch (fresh.status) {
      case 'ARRIVED':
      case 'IN_PROGRESS':
      case 'COMPLETED':
        message = 'Arrival was already recorded for this booking.';
        isSuccess = true;
        break;
      case 'CANCELLED':
        message = 'This booking was cancelled.';
        isSuccess = false;
        break;
      default:
        message = 'This booking is no longer assigned to you.';
        isSuccess = false;
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(context.l10n.text(message)),
        backgroundColor: isSuccess ? context.jf.success : Colors.red,
      ),
    );
    context.pop();
  }

  double _distanceBetween(_Point a, _Point b) {
    const r = 6371000.0;
    final lat1 = a.lat * pi / 180;
    final lat2 = b.lat * pi / 180;
    final dLat = (b.lat - a.lat) * pi / 180;
    final dLng = (b.lng - a.lng) * pi / 180;
    final sl = sin(dLat / 2), sg = sin(dLng / 2);
    return r * 2 * asin(sqrt(sl * sl + cos(lat1) * cos(lat2) * sg * sg));
  }

  // ── Navigation hand-off ───────────────────────────────────────────────────

  Future<void> _openExternalMaps() async {
    final destination = _destinationPos;
    final query = destination != null
        ? '${destination.lat},${destination.lng}'
        : widget.booking.serviceAddress;
    final encodedQuery = Uri.encodeComponent(query);
    // google.navigation: starts turn-by-turn straight away; the web URL is the
    // fallback for a phone without the Maps app.
    final nav = Uri.parse('google.navigation:q=$encodedQuery&mode=d');
    if (await canLaunchUrl(nav)) {
      await launchUrl(nav);
    } else {
      await launchUrl(
        Uri.parse(
          'https://www.google.com/maps/dir/?api=1&destination=$encodedQuery&travelmode=driving',
        ),
        mode: LaunchMode.externalApplication,
      );
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.jf.bg,
      appBar: AppBar(
        title: Text(context.l10n.text(widget.arrivalMode ? 'Reach Customer' : 'Navigate')),
        backgroundColor: context.jf.surface,
        foregroundColor: context.jf.textPrimary,
        elevation: 0,
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _DestinationCard(
                      booking: widget.booking,
                      distanceText: _distanceText,
                      durationText: _durationText,
                      loading: _phase == _Phase.loading,
                    ),
                    const SizedBox(height: 14),
                    if (_phase == _Phase.error && _errorMessage != null)
                      _ErrorNotice(
                        message: _errorMessage!,
                        onRetry: _load,
                      ),
                    if (_phase != _Phase.loading) ...[
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: _openExternalMaps,
                          icon: const Icon(Icons.navigation_rounded, size: 20),
                          label: Text(context.l10n.text('Open in Google Maps')),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: context.jf.brandFill,
                            foregroundColor: Colors.white,
                            minimumSize: const Size(double.infinity, 54),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            textStyle: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        context.l10n.text(
                          'Turn-by-turn directions open in Google Maps. Come back here to mark your arrival.',
                        ),
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: context.jf.textSecondary),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (widget.arrivalMode && _phase != _Phase.loading)
              _ArrivalPanel(
                distanceM: _distanceToCustomerM,
                radiusM: _arrivalRadius,
                hasCoords: _destinationPos != null,
                marking: _markingArrived,
                durationText: _durationText,
                onArrived: _markArrived,
                onOpenMaps: _openExternalMaps,
              ),
          ],
        ),
      ),
    );
  }
}

// ── Pieces ──────────────────────────────────────────────────────────────────

class _DestinationCard extends StatelessWidget {
  final BookingModel booking;
  final String? distanceText;
  final String? durationText;
  final bool loading;

  const _DestinationCard({
    required this.booking,
    required this.distanceText,
    required this.durationText,
    required this.loading,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: context.jf.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(color: Colors.black12, blurRadius: 0, offset: Offset(0, 2)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: context.jf.brand.withAlpha(24),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.place_rounded, color: context.jf.brand, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      booking.customerName,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: context.jf.textPrimary,
                      ),
                    ),
                    Text(
                      booking.bookingNo,
                      style: TextStyle(fontSize: 12, color: context.jf.textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            booking.serviceAddress,
            style: const TextStyle(fontSize: 14, height: 1.4),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _RouteChip(
                  icon: Icons.straighten,
                  label: 'Distance',
                  value: loading ? '…' : (distanceText ?? '—'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _RouteChip(
                  icon: Icons.schedule,
                  label: 'ETA',
                  value: loading ? '…' : (durationText ?? '—'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ErrorNotice extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _ErrorNotice({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.orange.withAlpha(24),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.orange.withAlpha(80)),
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline, color: Colors.orange.shade800, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              context.l10n.text(message),
              style: TextStyle(fontSize: 13, color: Colors.orange.shade900),
            ),
          ),
          TextButton(onPressed: onRetry, child: Text(context.l10n.text('Retry'))),
        ],
      ),
    );
  }
}

class _ArrivalPanel extends StatelessWidget {
  final double? distanceM;
  final double radiusM;
  final bool hasCoords;
  final bool marking;
  final String? durationText;
  final VoidCallback onArrived;
  final VoidCallback onOpenMaps;

  const _ArrivalPanel({
    required this.distanceM,
    required this.radiusM,
    required this.hasCoords,
    required this.marking,
    required this.durationText,
    required this.onArrived,
    required this.onOpenMaps,
  });

  String get _distanceLabel {
    if (distanceM == null) return '—';
    if (distanceM! >= 1000) {
      return '${(distanceM! / 1000).toStringAsFixed(1)} km';
    }
    return '${distanceM!.round()} m';
  }

  @override
  Widget build(BuildContext context) {
    // No saved coordinates → the geofence cannot apply, so allow marking
    // arrived rather than trapping the hero at a booking they have reached.
    final withinRange =
        !hasCoords || (distanceM != null && distanceM! <= radiusM);
    final canPress = withinRange && !marking;

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
      decoration: BoxDecoration(
        color: context.jf.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [
          BoxShadow(color: Colors.black26, blurRadius: 0, offset: Offset(0, -3)),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: _RouteChip(
                  icon: Icons.straighten,
                  label: 'Distance to customer',
                  value: _distanceLabel,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _RouteChip(
                  icon: Icons.schedule,
                  label: 'ETA',
                  value: durationText ?? '—',
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: withinRange
                  ? context.jf.success.withAlpha(20)
                  : Colors.orange.withAlpha(20),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Icon(
                  withinRange ? Icons.check_circle : Icons.directions_walk,
                  size: 16,
                  color: withinRange
                      ? context.jf.success
                      : Colors.orange.shade800,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(context.l10n.text(withinRange
                        ? "You've reached the customer location"
                        : 'Move within ${radiusM.round()} m of the customer to mark arrival'),
                    style: TextStyle(
                      fontSize: 12,
                      color: withinRange
                          ? context.jf.success
                          : Colors.orange.shade900,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: canPress ? onArrived : null,
              icon: marking
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.flag_rounded, size: 20),
              label: Text(context.l10n.text(marking ? 'Marking…' : "I've Arrived")),
              style: ElevatedButton.styleFrom(
                backgroundColor: context.jf.success,
                foregroundColor: Colors.white,
                disabledBackgroundColor: Colors.grey.shade300,
                minimumSize: const Size(double.infinity, 52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                textStyle: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: onOpenMaps,
            icon: const Icon(Icons.open_in_new, size: 15),
            label: Text(context.l10n.text('Open in Google Maps')),
            style: TextButton.styleFrom(foregroundColor: context.jf.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _RouteChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _RouteChip({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: context.jf.bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: context.jf.brand),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.l10n.text(label),
                  style: TextStyle(fontSize: 10, color: context.jf.textSecondary),
                ),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: context.jf.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
