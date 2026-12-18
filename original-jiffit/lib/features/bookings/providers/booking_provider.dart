import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/api_client.dart';
import '../../../core/api_endpoints.dart';
import '../../../core/booking_notification_service.dart';
import '../models/booking_model.dart';
import '../models/hero_payment_collection.dart';
import '../models/booking_offer_model.dart';
import '../offer_action_single_flight.dart';
import '../../../core/api_error.dart';

class BookingState {
  final List<BookingModel> bookings;
  final bool isLoading;
  final String? error;
  // Pending alert from socket — hero must accept/decline
  final Map<String, dynamic>? incomingAlert;
  final List<BookingOfferModel> activeOffers;
  final Map<String, dynamic>? latestReminder;

  /// Work that is already finished — completed, cancelled or failed.
  ///
  /// Kept apart from [bookings] because it comes from a different endpoint and
  /// covers a different table as well: a hero carried over from the old system
  /// has thousands of subscription visits behind them and, until this existed,
  /// an app that told them they had never completed a job.
  final List<BookingModel> history;

  const BookingState({
    this.bookings = const [],
    this.isLoading = false,
    this.error,
    this.incomingAlert,
    this.activeOffers = const [],
    this.latestReminder,
    this.history = const [],
  });

  BookingState copyWith({
    List<BookingModel>? bookings,
    bool? isLoading,
    String? error,
    Map<String, dynamic>? incomingAlert,
    bool clearAlert = false,
    List<BookingOfferModel>? activeOffers,
    Map<String, dynamic>? latestReminder,
    List<BookingModel>? history,
  }) {
    return BookingState(
      bookings: bookings ?? this.bookings,
      isLoading: isLoading ?? this.isLoading,
      error: error,
      incomingAlert: clearAlert ? null : (incomingAlert ?? this.incomingAlert),
      activeOffers: activeOffers ?? this.activeOffers,
      latestReminder: latestReminder ?? this.latestReminder,
      history: history ?? this.history,
    );
  }
}

class BookingNotifier extends StateNotifier<BookingState> {
  final Dio _client;
  final OfferActionSingleFlight _offerActions = OfferActionSingleFlight();
  final Set<String> _seenEventIds = <String>{};

  BookingNotifier({Dio? client})
    : _client = client ?? dio,
      super(const BookingState());

  Future<void> loadMyBookings({String? status}) async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final res = await _client.get(
        APIEndpoints.myBookings,
        queryParameters: status != null ? {'status': status} : null,
      );
      final list = (res.data['data'] as List<dynamic>)
          .map((e) => BookingModel.fromJson(e as Map<String, dynamic>))
          .toList();
      state = state.copyWith(bookings: list, isLoading: false);
    } on DioException catch (e) {
      state = state.copyWith(isLoading: false, error: _msg(e));
    }
  }

  /// Finished work, newest first, across both bookings and subscription visits.
  ///
  /// Failing quietly is deliberate: history is a record, not something the
  /// hero is waiting on, and blanking the tabs because one request timed out
  /// would look exactly like having done no work at all.
  Future<void> loadHistory({
    int? year,
    int? month,
    DateTime? from,
    DateTime? to,
  }) async {
    String day(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    try {
      final res = await _client.get(
        APIEndpoints.myHistory,
        // A range of days when one is chosen, as the customer app offers; a
        // month is still understood. With neither, the newest rows.
        queryParameters: from != null && to != null
            ? {'from': day(from), 'to': day(to)}
            : year != null && month != null
            ? {'year': year, 'month': month}
            : null,
      );
      final list = (res.data['data'] as List<dynamic>? ?? const [])
          .map((e) => BookingModel.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      state = state.copyWith(history: list);
    } on DioException {
      // Keep whatever was last loaded.
    } catch (_) {
      // A row this build cannot read must not empty the tabs. Losing one
      // row's shape is a bug to fix; showing a hero "you have completed
      // nothing" because of it is worse than showing the last good list.
    }
  }

  /// One-off check (doesn't touch `state`) for shift-end auto-logout — true if
  /// the hero has a booking that's been accepted and isn't finished yet, so
  /// auto-logout can skip them and let them keep working past shift end.
  Future<bool> hasActiveJob() async {
    try {
      final res = await _client.get(
        APIEndpoints.myBookings,
        queryParameters: {'status': 'ACCEPTED,ON_THE_WAY,ARRIVED,IN_PROGRESS'},
      );
      return (res.data['data'] as List).isNotEmpty;
    } on DioException {
      return true; // unsure — don't risk logging out a hero mid-job
    }
  }

  /// Fetches this hero's current view of a single booking — used to recover
  /// from a stale local snapshot, e.g. when "arrived"/"on the way" fails
  /// because the booking's real status has moved on since the screen
  /// holding it was opened (already actioned elsewhere, cancelled, etc).
  Future<BookingModel?> fetchBooking(int id) async {
    try {
      final res = await _client.get(APIEndpoints.bookingById(id));
      return BookingModel.fromJson(res.data['data'] as Map<String, dynamic>);
    } on DioException {
      return null;
    }
  }

  bool setIncomingAlert(Map<String, dynamic> alert) {
    final eventId = alert['eventId']?.toString();
    if (eventId != null && eventId.isNotEmpty && !_seenEventIds.add(eventId)) return false;
    final offerId = (alert['offerId'] as num?)?.toInt();
    if (offerId != null && _offerActions.isTerminal(offerId)) return false;
    state = state.copyWith(incomingAlert: alert);
    return true;
  }

  void clearAlert() {
    state = state.copyWith(clearAlert: true);
  }

  Future<bool> acceptBooking(int id, {int? offerId, double? lat, double? lng}) async {
    final actionId = offerId ?? -id;
    return _offerActions.run(actionId, () async {
      await _client.patch(
        APIEndpoints.acceptBooking(id),
        data: {
          'ifCurrentOfferId': offerId,
          'offerId': offerId,
          'lat': ?lat,
          'lng': ?lng,
        },
        options: Options(extra: {'disableAuthRetry': offerId != null}),
      );
      clearAlert();
      await loadMyBookings();
      await loadActiveOffers();
    });
  }

  /// Where a hero belongs the moment a booking becomes theirs.
  ///
  /// A job that takes more than one person goes to the team screen before
  /// anything else: accepting it alone and driving to the customer produced a
  /// job that could not legally be started, with the invite sheet buried two
  /// taps inside the booking screen. A solo job goes nowhere special — the
  /// caller's own destination stands.
  ///
  /// Read after acceptBooking, which reloads the list this looks in.
  String? teamRouteIfNeeded(int bookingId) {
    for (final booking in state.bookings) {
      if (booking.id != bookingId) continue;
      return booking.readiness.canStartWork ? null : '/booking/$bookingId/team';
    }
    return null;
  }

  Future<bool> declineBooking(int id, {int? offerId, String? reason}) async {
    final actionId = offerId ?? -id;
    return _offerActions.run(actionId, () async {
      await _client.patch(
        APIEndpoints.declineBooking(id),
        data: {'offerId': offerId, 'reason': reason ?? 'Hero declined'},
        options: Options(extra: {'disableAuthRetry': offerId != null}),
      );
      clearAlert();
      await loadMyBookings();
      await loadActiveOffers();
    });
  }

  /// Refreshes the offers inbox. False when the server could not be reached,
  /// so a caller can tell "not offered" from "could not check".
  Future<bool> loadActiveOffers() async {
    try {
      final response = await _client.get(APIEndpoints.activeBookingOffers);
      final offers = (response.data['data'] as List<dynamic>? ?? const [])
          .map((item) => BookingOfferModel.fromJson(Map<String, dynamic>.from(item as Map)))
          .where((offer) => !_offerActions.isTerminal(offer.offerId))
          .toList();
      state = state.copyWith(activeOffers: offers);
      return true;
    } on DioException {
      // Offers inbox is a fallback. Preserve the last server snapshot while offline.
      return false;
    }
  }

  Future<void> refreshExpiredOffer(int? offerId) async {
    await loadActiveOffers();
    final stillActive = offerId != null && state.activeOffers.any((offer) => offer.offerId == offerId);
    if (!stillActive) {
      if (offerId != null) _offerActions.markTerminal(offerId);
      clearAlert();
    }
  }

  void receiveReminder(Map<String, dynamic> reminder) {
    final eventId = reminder['eventId']?.toString();
    if (eventId != null && eventId.isNotEmpty && !_seenEventIds.add(eventId)) return;
    state = state.copyWith(latestReminder: reminder);
  }

  void terminalOffer(Map<String, dynamic> event) {
    final offerId = (event['offerId'] as num?)?.toInt();
    if (offerId != null) _offerActions.markTerminal(offerId);
    if (state.incomingAlert?['offerId'].toString() == offerId?.toString()) clearAlert();
    state = state.copyWith(activeOffers: state.activeOffers.where((offer) => offer.offerId != offerId).toList());
  }

  Future<void> markOnTheWay(int id) async {
    await _client.patch(APIEndpoints.onTheWayBooking(id));
    await loadMyBookings();
  }

  Future<void> markArrived(int id, {double? lat, double? lng}) async {
    await _client.patch(
      APIEndpoints.arrivedBooking(id),
      data: lat != null ? {'lat': lat, 'lng': lng} : null,
    );
    await loadMyBookings();
  }

  /// [startWithoutWaiting]: a day-team lead starting without a team that
  /// has not arrived by its expected time; that team is taken off the job.
  Future<void> startBooking(int id, {String? startOtp, bool startWithoutWaiting = false}) async {
    final data = <String, dynamic>{
      if (startOtp != null) 'startOtp': startOtp,
      if (startWithoutWaiting) 'startWithoutWaiting': true,
    };
    await _client.patch(
      APIEndpoints.startBooking(id),
      data: data.isEmpty ? null : data,
    );
    await loadMyBookings();
  }

  /// An invited day team's lead at the door.
  Future<void> markTeamArrived(int id, {double? lat, double? lng}) async {
    await _client.post(
      APIEndpoints.teamArrived(id),
      data: lat != null ? {'lat': lat, 'lng': lng} : null,
    );
    await loadMyBookings();
  }

  Future<void> completeBooking(int id, {String? paymentMethod}) async {
    await _client.patch(
      APIEndpoints.completeBooking(id),
      data: paymentMethod != null ? {'paymentMethod': paymentMethod} : null,
    );
    await BookingNotificationService.instance.cancelServiceCompletionWarning(
      id,
    );
    await loadMyBookings();
  }

  Future<void> completeService(int id) async {
    try {
      await _client.post(APIEndpoints.completeService(id));
    } on DioException catch (error) {
      // The server completes a job itself once its online payment is verified
      // and the after photo is in, so by the time the hero taps this the job
      // may already be done. That is the outcome they asked for, not an error.
      //
      // The refusal is not always "already COMPLETED", so when it is anything
      // else the booking itself is asked. JB 105059 was done on the server and
      // the hero was told "This job needs 3 people" on every tap.
      final data = error.response?.data;
      final message = data is Map ? data['message']?.toString() ?? '' : '';
      final alreadyCompleted =
          error.response?.statusCode == 409 && message.contains('COMPLETED');
      if (!alreadyCompleted && (await fetchBooking(id))?.status != 'COMPLETED') {
        rethrow;
      }
    }
    await BookingNotificationService.instance.cancelServiceCompletionWarning(
      id,
    );
    // The job is done by now; a list that fails to refresh is not a failed
    // completion, and must not put "could not be completed" in front of it.
    try {
      await loadMyBookings();
    } catch (_) {}
  }

  Future<HeroPaymentCollection> createHeroPaymentLink(int id) async {
    final response = await _client.post(APIEndpoints.heroOnlinePaymentLink(id));
    return HeroPaymentCollection.fromJson(
      response.data['data'] as Map<String, dynamic>,
    );
  }

  Future<HeroPaymentCollection> getHeroPaymentStatus(int id) async {
    final response = await _client.get(APIEndpoints.heroPaymentStatus(id));
    return HeroPaymentCollection.fromJson(
      response.data['data'] as Map<String, dynamic>,
    );
  }

  Future<HeroPaymentCollection> refreshHeroPaymentStatus(int id) async {
    final response = await _client.post(
      APIEndpoints.refreshHeroPaymentStatus(id),
    );
    return HeroPaymentCollection.fromJson(
      response.data['data'] as Map<String, dynamic>,
    );
  }

  Future<BookingModel?> setPartner(int bookingId, int? partnerHeroId) async {
    final res = await _client.patch(
      APIEndpoints.setPartner(bookingId),
      data: {'partnerHeroId': partnerHeroId},
    );
    final updated = BookingModel.fromJson(
      res.data['data'] as Map<String, dynamic>,
    );
    await loadMyBookings();
    return updated;
  }

  // Never e.message: for a dropped connection that is the HTTP client's own
  // text, server address and all (core/api_error.dart).
  String _msg(DioException e) => apiErrorMessage(e);
}

final bookingProvider = StateNotifierProvider<BookingNotifier, BookingState>((
  ref,
) {
  return BookingNotifier();
});
