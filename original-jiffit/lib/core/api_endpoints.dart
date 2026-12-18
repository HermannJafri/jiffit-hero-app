class APIEndpoints {
  // ── Base URL ───────────────────────────────────────────────────────────────
  // Override per build with --dart-define=JIFFIT_API_BASE_URL=<url>.
  static const String baseUrl = String.fromEnvironment(
    'JIFFIT_API_BASE_URL',
    defaultValue: 'https://jiffit-backend-v2-igply.ondigitalocean.app/api/v1',
  );

  // ── Auth ───────────────────────────────────────────────────────────────────
  static const String sendOtp = '/auth/hero/send-otp';
  static const String verifyOtp = '/auth/hero/verify-otp';
  static const String refreshToken = '/auth/hero/refresh';
  static const String logout = '/auth/hero/logout';
  static const String getMe = '/auth/hero/me';
  static const String updateProfile = '/auth/hero/profile';
  static const String submitProfile = '/auth/hero/profile/submit';

  // ── Geography ──────────────────────────────────────────────────────────────
  static const String cities = '/public/cities';
  static String hubs(int cityId) => '/public/hubs?cityId=$cityId';

  // ── Job Roles ──────────────────────────────────────────────────────────────
  static const String jobRolesPublic = '/job-roles/public';

  // ── Attendance ─────────────────────────────────────────────────────────────
  static const String attendanceCheckIn = '/attendance/check-in';
  static const String attendanceCheckOut = '/attendance/check-out';
  static const String attendanceToday = '/attendance/today';
  static const String attendanceMonth = '/attendance/month';
  static const String attendanceRequests = '/attendance/requests';
  static const String heroLocation = '/hero-location';

  // ── Earnings ───────────────────────────────────────────────────────────────
  static const String heroEarnings = '/hero-earnings';
  static const String heroEarningsIncentives = '/hero-earnings/incentives';
  static const String heroPerformanceMe = '/hero-performance/me';

  // ── Leaves ─────────────────────────────────────────────────────────────────
  static const String heroLeaves = '/hero-leaves';
  static const String heroLeaveProof = '/hero-leaves/proof';

  // ── Breaks (kept on the server so the countdown survives the app) ──────────
  static const String heroBreakCurrent = '/hero-breaks/current';
  static const String heroBreakLunchStart = '/hero-breaks/lunch/start';
  static const String heroBreakFinish = '/hero-breaks/finish';
  static String cancelLeave(int id) => '/hero-leaves/$id/cancel';
  static const String weekendLeaveRequest = '/hero-leaves/weekend-request';

  // ── Team ───────────────────────────────────────────────────────────────────
  /// Today's two-hero team: GET to see it, POST {partnerHeroId} to make it, DELETE to break it up.
  static const String dayTeamMe = '/hero-day-teams/me';
  static const String heroTeam = '/hero-team';
  static const String teamLookup = '/hero-team/lookup';
  static const String teamInvite = '/hero-team/invite';
  static const String teamInvitesSent = '/hero-team/invitations/sent';
  static const String teamInvitesReceived = '/hero-team/invitations/received';
  static String approveInvite(int id) => '/hero-team/invitations/$id/approve';
  static String rejectInvite(int id) => '/hero-team/invitations/$id/reject';
  static String removeTeamMember(int id) => '/hero-team/members/$id';

  // ── Profile ────────────────────────────────────────────────────────────────
  static const String profilePicture = '/auth/hero/profile-picture';

  // ── Hero KYC documents (Aadhaar / PAN front & back) ─────────────────────────
  static const String heroDocuments = '/auth/hero/documents';
  static const String deleteAccount = '/auth/hero/account';

  // ── Social ─────────────────────────────────────────────────────────────────
  static const String socialPosts = '/social/hero';
  static String pushOpened(int logId) => '/social/push/$logId/opened/hero';

  // ── Training ───────────────────────────────────────────────────────────────
  static const String trainingVideos = '/training/hero';

  // ── Maps ───────────────────────────────────────────────────────────────────
  static const String mapsRoute = '/maps/route';
  static const String mapsGeocode = '/maps/geocode';

  // ── Hero Bookings ──────────────────────────────────────────────────────────
  static const String myBookings = '/hero-bookings';
  static const String myStats = '/hero-bookings/stats';
  static const String myHistory = '/hero-bookings/history';
  static const String activeBookingOffers = '/hero-bookings/offers/active';
  static String bookingById(int id) => '/hero-bookings/$id';
  static String acceptBooking(int id) => '/hero-bookings/$id/accept';
  static String declineBooking(int id) => '/hero-bookings/$id/decline';
  static String bookingBeforePhoto(int id) => '/hero-bookings/$id/before-photo';
  static String bookingAfterPhoto(int id) => '/hero-bookings/$id/after-photo';
  static String onTheWayBooking(int id) => '/hero-bookings/$id/on-the-way';
  static String arrivedBooking(int id) => '/hero-bookings/$id/arrived';
  static String startBooking(int id) => '/hero-bookings/$id/start';
  static String teamArrived(int id) => '/hero-bookings/$id/team-arrived';
  static String completeBooking(int id) => '/hero-bookings/$id/complete';
  static String completeService(int id) =>
      '/hero-bookings/$id/complete-service';
  static String heroOnlinePaymentLink(int id) =>
      '/hero-bookings/$id/payments/online-link';
  static String heroPaymentStatus(int id) =>
      '/hero-bookings/$id/payments/status';
  static String refreshHeroPaymentStatus(int id) =>
      '/hero-bookings/$id/payments/status/refresh';
  static String setPartner(int id) => '/hero-bookings/$id/partner';

  // ── Certificates ───────────────────────────────────────────────────────────
  static const String certificates = '/certificates/hero';

  // ── Shop ───────────────────────────────────────────────────────────────────
  static const String shopProducts = '/shop/hero/products';
  static const String shopOrders = '/shop/hero/orders';
  static String cancelShopOrder(int id) => '/shop/hero/orders/$id/cancel';
  /// Company equipment currently with this hero — lent, not bought.
  static const String shopMyAssets = '/shop/hero/assets';

  // ── FAQs ───────────────────────────────────────────────────────────────────
  static const String faqs = '/faqs/hero';

  // ── Support Chat (multi-ticket) ────────────────────────────────────────────
  static const String supportTickets = '/support/hero/tickets';
  static String supportTicketById(int id) => '/support/hero/tickets/$id';
  static String supportTicketMessages(int id) =>
      '/support/hero/tickets/$id/messages';
  static String supportTicketMarkRead(int id) =>
      '/support/hero/tickets/$id/read';

  // ── FCM Token ──────────────────────────────────────────────────────────────
  static const String fcmToken = '/auth/hero/fcm-token';

  // ── Referrals ──────────────────────────────────────────────────────────────
  static const String referrals = '/auth/hero/referrals';

  // ── HRA (Hero-facing read-only) ────────────────────────────────────────────
  static const String holidaysHero = '/hra/holidays/hero';
  static const String announcementsHero = '/hra/announcements/hero';

  // ── Incentives (hero-facing) ───────────────────────────────────────────────
  static const String heroIncentivesMe = '/hero-incentives/me';

  // ── Off-day work requests ──────────────────────────────────────────────────
  static const String offDayWorkRequests = '/off-day-work-requests';
  static String offDayWorkRequestForDate(String date) =>
      '/off-day-work-requests?date=$date';

  // ── App settings (public — no auth) ───────────────────────────────────────
  static const String settingsPublic = '/settings/public';
  static const String heroWorkSchedule = '/settings/hero/work-schedule';
}
