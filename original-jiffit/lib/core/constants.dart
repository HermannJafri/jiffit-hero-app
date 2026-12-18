// Base URL is now in APIEndpoints.baseUrl (lib/core/api_endpoints.dart)
// Change it there to switch between local and production.

const String kTokenKey = 'hero_access_token';
const String kRefreshTokenKey = 'hero_refresh_token';
const String kHeroKey = 'hero_data';
const String kHeroAuthOutcomeKey = 'hero_auth_outcome';
const String kInstallationIdKey = 'hero_installation_id';

const List<String> kLanguages = ['English', 'Hindi', 'Hinglish'];
const List<String> kLanguageCodes = ['en', 'hi', 'hinglish'];

const List<String> kJobRoles = [
  'House keeping partner',
  'AC Technician',
  'Car Cleaner',
  'Other',
];

const List<String> kWorkTypes = ['Helper', 'Bike Rider'];

const List<String> kVehicleTypes = [
  'Cycle',
  'Bike',
  'Electric Bike',
  'No Vehicle',
  'Want EV from Company',
];

const List<String> kEarningsTypes = ['Salary-Based', 'Commission-Based'];

// Where a hero first heard about Jiffit. 'Other' is last on purpose: the source
// screen opens its free-text box on the final entry rather than on a named one.
const List<String> kDiscoverySources = [
  'Instagram',
  'Facebook',
  'WhatsApp',
  'Referral',
  'Job Portal',
  'Pamphlet',
  'Other',
];
