import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../main.dart' show globalContainer;
import '../features/bookings/providers/job_lock.dart';
import '../features/auth/screens/splash_screen.dart';
import '../features/auth/screens/login_screen.dart';
import '../features/auth/screens/access_blocked_screen.dart';
import '../features/onboarding/screens/language_screen.dart';
import '../features/onboarding/screens/name_screen.dart';
import '../features/onboarding/screens/job_role_screen.dart';
import '../features/onboarding/screens/city_screen.dart';
import '../features/onboarding/screens/hub_screen.dart';
import '../features/onboarding/screens/work_type_screen.dart';
import '../features/onboarding/screens/vehicle_screen.dart';
import '../features/onboarding/screens/source_screen.dart';
import '../features/onboarding/screens/earnings_screen.dart';
import '../features/onboarding/screens/pending_screen.dart';
import '../features/onboarding/screens/success_screen.dart';
import '../features/home/screens/home_screen.dart';
import '../features/profile/screens/profile_screen.dart';
import '../features/share/screens/share_earn_screen.dart';
import '../features/shop/screens/shop_screen.dart';
import '../features/shop/screens/cart_screen.dart';
import '../features/shop/screens/orders_screen.dart';
import '../features/shop/screens/my_assets_screen.dart';
import '../features/profile/screens/share_visit_card_screen.dart';
import '../features/profile/screens/language_screen.dart';
import '../features/profile/screens/help_screen.dart';
import '../features/help/screens/support_chat_screen.dart';
import '../features/help/screens/tickets_list_screen.dart';
import '../features/profile/screens/delete_account_screen.dart';
import '../features/profile/screens/personal_financial_screen.dart';
import '../features/profile/screens/work_history_screen.dart';
import '../features/profile/screens/certificates_screen.dart';
import '../features/profile/screens/training_modules_screen.dart';
import '../features/holidays/screens/holidays_screen.dart';
import '../features/bookings/screens/booking_alert_screen.dart';
import '../features/bookings/screens/my_bookings_screen.dart';
import '../features/bookings/screens/booking_map_screen.dart';
import '../features/bookings/screens/booking_detail_screen.dart';
import '../features/bookings/screens/complete_task_screen.dart';
import '../features/bookings/screens/payment_screen.dart';
import '../features/bookings/screens/hero_payment_qr_code_screen.dart';
import '../features/bookings/screens/hero_upi_checkout_screen.dart';
import '../features/bookings/models/booking_model.dart';
import '../features/earnings/screens/earnings_attendance_screen.dart';
import '../features/break/screens/take_break_menu_screen.dart';
import '../features/break/screens/lunch_break_screen.dart';
import '../features/leaves/screens/leave_apply_screen.dart';
import '../features/leaves/screens/leave_history_screen.dart';
import '../features/leaves/screens/weekend_leave_request_screen.dart';
import '../features/team/screens/build_team_screen.dart';
import '../features/team/screens/day_team_screen.dart';
import '../features/team/screens/my_team_screen.dart';
import '../features/team/screens/team_request_alert_screen.dart';
import '../features/social/screens/social_screen.dart';
import '../features/permissions/screens/permission_gate_screen.dart';
import '../features/app_settings/screens/static_content_screen.dart';

/// Keeps a hero on the job they have taken.
///
/// Everything about which screens are allowed lives in JobLock; this only
/// applies it. It reads the container main.dart builds rather than a WidgetRef
/// because a redirect runs outside the widget tree — before the container
/// exists (the very first frame) it simply allows everything, which is right:
/// there are no bookings loaded yet to be locked to.
String? _jobLockRedirect(BuildContext context, GoRouterState state) {
  final container = globalContainer;
  if (container == null) return null;

  final lock = container.read(jobLockProvider);
  if (lock.allows(state.matchedLocation)) return null;

  // Returning the job's own screen rather than refusing: a hero who taps
  // Earnings mid-job should land back on the work, not on a dead end.
  final destination = lock.home;
  return state.matchedLocation == destination ? null : destination;
}

final appRouter = GoRouter(
  initialLocation: '/',
  redirect: _jobLockRedirect,
  routes: [
    GoRoute(path: '/', builder: (ctx, _) => const SplashScreen()),
    // One screen for both: the number and the code are two states of it, and
    // the old /auth/phone and /auth/otp routes are gone with the screens they
    // pushed. Everything that signs a hero out still sends them to /welcome.
    GoRoute(path: '/welcome', builder: (ctx, _) => const LoginScreen()),
    GoRoute(
      path: '/access-blocked',
      builder: (ctx, state) =>
          AccessBlockedScreen(code: state.extra as String?),
    ),
    GoRoute(
      path: '/onboarding/language',
      builder: (ctx, _) => const LanguageScreen(),
    ),
    GoRoute(path: '/onboarding/name', builder: (ctx, _) => const NameScreen()),
    GoRoute(
      path: '/onboarding/job-role',
      builder: (ctx, _) => const JobRoleScreen(),
    ),
    GoRoute(path: '/onboarding/city', builder: (ctx, _) => const CityScreen()),
    GoRoute(path: '/onboarding/hub', builder: (ctx, _) => const HubScreen()),
    GoRoute(
      path: '/onboarding/work-type',
      builder: (ctx, _) => const WorkTypeScreen(),
    ),
    GoRoute(
      path: '/onboarding/vehicle',
      builder: (ctx, _) => const VehicleScreen(),
    ),
    GoRoute(
      path: '/onboarding/source',
      builder: (ctx, _) => const SourceScreen(),
    ),
    GoRoute(
      path: '/onboarding/earnings',
      builder: (ctx, _) => const EarningsScreen(),
    ),
    // The whole profile in one form: the sign-up answers plus personal,
    // document and bank details. Submitting it is what asks for verification.
    GoRoute(
      path: '/onboarding/details',
      builder: (ctx, _) => const PersonalFinancialScreen(onboarding: true),
    ),
    GoRoute(path: '/pending', builder: (ctx, _) => const PendingScreen()),
    GoRoute(path: '/success', builder: (ctx, _) => const SuccessScreen()),
    GoRoute(path: '/home', builder: (ctx, _) => const HomeScreen()),
    GoRoute(path: '/profile', builder: (ctx, _) => const ProfileScreen()),
    GoRoute(path: '/share-earn', builder: (ctx, _) => const ShareEarnScreen()),
    GoRoute(path: '/shop', builder: (ctx, _) => const ShopScreen()),
    GoRoute(path: '/shop/cart', builder: (ctx, _) => const CartScreen()),
    GoRoute(path: '/shop/orders', builder: (ctx, _) => const OrdersScreen()),
    GoRoute(path: '/shop/assets', builder: (ctx, _) => const MyAssetsScreen()),
    GoRoute(
      path: '/profile/visit-card',
      builder: (ctx, _) => const ShareVisitCardScreen(),
    ),
    GoRoute(
      path: '/profile/language',
      builder: (ctx, _) => const LanguageSettingsScreen(),
    ),
    GoRoute(path: '/profile/help', builder: (ctx, _) => const HelpScreen()),
    GoRoute(
      path: '/profile/help/chat',
      builder: (ctx, _) => const TicketsListScreen(),
    ),
    GoRoute(
      path: '/profile/help/chat/:id',
      builder: (ctx, state) =>
          SupportChatScreen(ticketId: int.parse(state.pathParameters['id']!)),
    ),
    GoRoute(
      path: '/profile/delete-account',
      builder: (ctx, _) => const DeleteAccountScreen(),
    ),
    GoRoute(
      path: '/profile/personal-financial',
      builder: (ctx, _) => const PersonalFinancialScreen(),
    ),
    GoRoute(
      path: '/profile/work-history',
      builder: (ctx, _) => const WorkHistoryScreen(),
    ),
    GoRoute(
      path: '/profile/certificates',
      builder: (ctx, _) => const CertificatesScreen(),
    ),
    GoRoute(
      path: '/profile/training',
      builder: (ctx, _) => const TrainingModulesScreen(),
    ),
    GoRoute(path: '/holidays', builder: (ctx, _) => const HolidaysScreen()),
    GoRoute(
      path: '/booking-alert',
      builder: (ctx, _) => const BookingAlertScreen(),
    ),
    GoRoute(
      path: '/bookings',
      builder: (ctx, state) {
        final extra = state.extra as Map<String, dynamic>?;
        return MyBookingsScreen(
          defaultTab: extra?['defaultTab'] as int? ?? 0,
          showCompletion: extra?['showCompletion'] as bool? ?? false,
        );
      },
    ),
    GoRoute(
      path: '/booking-map',
      builder: (ctx, state) {
        final extra = state.extra;
        if (extra is Map) {
          return BookingMapScreen(
            booking: extra['booking'] as BookingModel,
            arrivalMode: extra['arrivalMode'] as bool? ?? false,
          );
        }
        return BookingMapScreen(booking: extra as BookingModel);
      },
    ),
    GoRoute(
      path: '/booking-detail/:id',
      builder: (ctx, state) => BookingDetailScreen(
        bookingId: int.parse(state.pathParameters['id']!),
      ),
    ),
    GoRoute(
      path: '/payment/:id',
      builder: (ctx, state) =>
          PaymentScreen(bookingId: int.parse(state.pathParameters['id']!)),
    ),
    GoRoute(
      path: '/payment/:id/qr',
      builder: (ctx, state) => HeroPaymentQRCodeScreen(
        bookingId: int.parse(state.pathParameters['id']!),
      ),
    ),
    GoRoute(
      path: '/payment/:id/upi',
      builder: (ctx, state) => HeroUpiCheckoutScreen(
        bookingId: int.parse(state.pathParameters['id']!),
      ),
    ),
    GoRoute(
      path: '/complete-task/:id',
      builder: (ctx, state) =>
          CompleteTaskScreen(bookingId: int.parse(state.pathParameters['id']!)),
    ),
    GoRoute(
      path: '/earnings-attendance',
      builder: (ctx, _) => const EarningsAttendanceScreen(),
    ),
    GoRoute(path: '/social', builder: (ctx, _) => const SocialScreen()),
    GoRoute(path: '/break', builder: (ctx, _) => const TakeBreakMenuScreen()),
    GoRoute(
      path: '/break/lunch',
      builder: (ctx, _) => const LunchBreakStartScreen(),
    ),
    GoRoute(
      path: '/break/lunch/active',
      builder: (ctx, _) => const LunchBreakActiveScreen(),
    ),
    GoRoute(
      path: '/leaves/apply',
      builder: (ctx, _) => const LeaveApplyScreen(),
    ),
    GoRoute(
      path: '/leaves/history',
      builder: (ctx, _) => const LeaveHistoryScreen(),
    ),
    GoRoute(
      path: '/leaves/weekend-request',
      builder: (ctx, _) => const WeekendLeaveRequestScreen(),
    ),
    GoRoute(path: '/team', builder: (ctx, _) => const MyTeamScreen()),
    GoRoute(path: '/day-team', builder: (ctx, _) => const DayTeamScreen()),
    // The step between accepting a job that takes more than one person and
    // setting off on it. See BuildTeamScreen.
    GoRoute(
      path: '/booking/:id/team',
      builder: (ctx, state) =>
          BuildTeamScreen(bookingId: int.parse(state.pathParameters['id']!)),
    ),
    GoRoute(
      path: '/team-request-alert',
      builder: (ctx, _) => const TeamRequestAlertScreen(),
    ),
    GoRoute(
      path: '/permissions',
      builder: (ctx, _) => const PermissionGateScreen(),
    ),
    GoRoute(
      path: '/terms',
      builder: (ctx, _) => const StaticContentScreen(
        title: 'Terms & Conditions',
        contentKey: StaticContentKey.termsAndConditions,
      ),
    ),
    GoRoute(
      path: '/privacy',
      builder: (ctx, _) => const StaticContentScreen(
        title: 'Privacy Policy',
        contentKey: StaticContentKey.privacyPolicy,
      ),
    ),
    GoRoute(
      path: '/about',
      builder: (ctx, _) => const StaticContentScreen(
        title: 'About Jiffit',
        contentKey: StaticContentKey.aboutUs,
      ),
    ),
  ],
);
