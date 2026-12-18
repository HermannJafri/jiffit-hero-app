import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/api_client.dart';
import '../../../core/api_endpoints.dart';
import '../../../core/theme.dart';
import '../../app_settings/app_settings_provider.dart';
import '../../auth/providers/auth_provider.dart';
import '../../onboarding/providers/onboarding_provider.dart';
import '../../../core/app_language.dart';

/// SharedPreferences key for whether a hero has opened their personal &
/// financial form (used by the onboarding step tracker).
String personalFinancialDoneKey(int heroId) =>
    'personal_financial_done_$heroId';

/// Enum value → the words the hero picked during sign-up. The labels match
/// kWorkTypes, kVehicleTypes and kEarningsTypes; the server takes either, and
/// the value is what it stores.
const _workTypes = {'HELPER': 'Helper', 'BIKE_RIDER': 'Bike Rider'};
const _vehicleTypes = {
  'CYCLE': 'Cycle',
  'BIKE': 'Bike',
  'ELECTRIC_BIKE': 'Electric Bike',
  'NO_VEHICLE': 'No Vehicle',
  'COMPANY_EV': 'Want EV from Company',
};
const _earningsTypes = {'SALARY': 'Salary-Based', 'COMMISSION': 'Commission-Based'};
/// Where a hero heard about Jiffit — the same answers as the sign-up step
/// (kDiscoverySources), stored as the server's values.
const _discoverySources = {
  'INSTAGRAM': 'Instagram',
  'FACEBOOK': 'Facebook',
  'WHATSAPP': 'WhatsApp',
  'REFERRAL': 'Referral',
  'JOB_PORTAL': 'Job Portal',
  'PAMPHLET': 'Pamphlet',
  'OTHER': 'Other',
};

/// The three languages the app speaks, as they name themselves.
const _languages = [('en', 'English'), ('hi', 'हिंदी'), ('hinglish', 'Hinglish')];

/// Everything the office needs, on one screen.
///
/// The sign-up questions (job role, city, hub, how you work, which vehicle,
/// how you are paid) used to live only in the step screens, and these details
/// in a screen a hero could skip — so heroes reached the office with half a
/// file, and every hero carried over from the old system has none of it.
///
/// [onboarding] is the same form as the mandatory step before verification:
/// there is no way back out of it, and submitting leads to the waiting screen.
class PersonalFinancialScreen extends ConsumerStatefulWidget {
  const PersonalFinancialScreen({super.key, this.onboarding = false});

  final bool onboarding;

  @override
  ConsumerState<PersonalFinancialScreen> createState() =>
      _PersonalFinancialScreenState();
}

class _PersonalFinancialScreenState
    extends ConsumerState<PersonalFinancialScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _aadhaarCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _altPhoneCtrl = TextEditingController();
  final _dobCtrl = TextEditingController();
  final _fatherCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _pincodeCtrl = TextEditingController();
  final _panCtrl = TextEditingController();
  final _bankAccCtrl = TextEditingController();
  final _accHolderCtrl = TextEditingController();
  final _ifscCtrl = TextEditingController();
  final _licenceCtrl = TextEditingController();
  final _upiCtrl = TextEditingController();
  final _discoveryOtherCtrl = TextEditingController();

  String? _gender;
  DateTime? _dobDate;
  bool _isSaving = false;
  bool _loading = true;
  String? _uploadingDocKey;

  // ── Work details (asked during sign-up, editable here) ────────────────────
  Set<int> _jobRoleIds = {};
  int? _cityId;
  int? _hubId;
  String? _workType;
  String? _vehicleType;
  String? _earningsType;
  String? _discoverySource;

  /// The record as the server holds it: what is already on file decides what a
  /// verified hero may still fill in.
  Map<String, dynamic> _onFile = const {};
  String _status = 'INCOMPLETE';

  /// What the server says is still missing, in its own words.
  List<Map<String, dynamic>> _missing = const [];

  // Existing document image URLs (so the boxes show what's already uploaded).
  String? _aadhaarFrontUrl;
  String? _aadhaarBackUrl;
  String? _panFrontUrl;
  String? _licenceFrontUrl;
  String? _licenceBackUrl;
  String? _passbookUrl;

  bool get _verified => _status == 'VERIFIED';

  /// Whether to offer the driving licence fields: only to a hero who rides.
  /// Optional even then — not everyone has one. Read from the choice on this
  /// screen so it follows the vehicle as it is picked.
  bool get _offersLicence =>
      _workType == 'BIKE_RIDER' ||
      const {'BIKE', 'ELECTRIC_BIKE', 'COMPANY_EV'}.contains(_vehicleType);

  /// What the office checked stays as checked: a verified hero may still fill
  /// a blank the old system never carried, but changing something already on
  /// file goes through the office. The server enforces the same rule.
  bool _locked(String key) {
    if (!_verified) return false;
    final value = _onFile[key];
    return value != null && value.toString().trim().isNotEmpty;
  }

  bool get _jobRolesLocked =>
      _verified && ((_onFile['jobRoles'] as List?) ?? const []).isNotEmpty;

  @override
  void initState() {
    super.initState();
    final hero = ref.read(authProvider).hero;
    if (hero != null) {
      _nameCtrl.text = hero.name ?? '';
      _phoneCtrl.text = hero.phone;
    }
    _loadProfile();
  }

  // Pull the full hero record so existing details are pre-filled and edits
  // update (rather than duplicate) the saved data.
  Future<void> _loadProfile() async {
    try {
      final res = await dio.get(APIEndpoints.getMe);
      final data = (res.data['data'] as Map?)?.cast<String, dynamic>() ?? {};
      final m = (data['hero'] as Map?)?.cast<String, dynamic>() ?? {};
      String s(dynamic v) => v?.toString() ?? '';
      String? orNull(dynamic v) {
        final text = s(v).trim();
        return text.isEmpty ? null : text;
      }

      _onFile = m;
      _status = s(m['status']).isEmpty ? 'INCOMPLETE' : s(m['status']);
      _nameCtrl.text = s(m['name']);
      _emailCtrl.text = s(m['email']);
      _aadhaarCtrl.text = s(m['aadhaarNumber']);
      _phoneCtrl.text = s(m['phone']);
      _altPhoneCtrl.text = s(m['alternatePhone']);
      _fatherCtrl.text = s(m['fatherName']);
      _addressCtrl.text = s(m['addressLine1']);
      _pincodeCtrl.text = s(m['pincode']);
      _panCtrl.text = s(m['panNumber']);
      _bankAccCtrl.text = s(m['bankAccountNumber']);
      _accHolderCtrl.text = s(m['bankAccountName']);
      _ifscCtrl.text = s(m['bankIfsc']);
      _upiCtrl.text = s(m['upiId']);

      _jobRoleIds = ((m['jobRoles'] as List?) ?? const [])
          .map((role) => (role as Map)['id'] as int)
          .toSet();
      _cityId = m['cityId'] as int?;
      _hubId = (m['hub'] as Map?)?['id'] as int? ?? m['hubId'] as int?;
      _workType = orNull(m['workType']);
      _vehicleType = orNull(m['vehicleType']);
      _earningsType = orNull(m['earningsType']);
      _discoverySource = orNull(m['discoverySource']);
      _discoveryOtherCtrl.text = s(m['discoverySourceOther']);

      final profile = (data['profile'] as Map?)?.cast<String, dynamic>();
      _missing = ((profile?['missing'] as List?) ?? const [])
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();

      const genderLabels = {
        'MALE': 'Male',
        'FEMALE': 'Female',
        'OTHER': 'Other',
      };
      final g = m['gender']?.toString();
      if (g != null && genderLabels.containsKey(g)) _gender = genderLabels[g];

      final dobRaw = m['dateOfBirth']?.toString();
      if (dobRaw != null && dobRaw.isNotEmpty) {
        final dob = DateTime.tryParse(dobRaw);
        if (dob != null) {
          _dobDate = dob;
          _dobCtrl.text =
              '${dob.day.toString().padLeft(2, '0')}/${dob.month.toString().padLeft(2, '0')}/${dob.year}';
        }
      }
    } catch (_) {
      // keep whatever we have from the cached hero
    }

    try {
      await _loadDocuments();
    } catch (_) {
      // document previews are optional while the profile still loads
    }

    if (mounted) setState(() => _loading = false);
  }

  Future<void> _loadDocuments() async {
    final res = await dio.get(APIEndpoints.heroDocuments);
    final docs = (res.data['data'] as List?) ?? const [];
    for (final raw in docs) {
      final doc = (raw as Map?)?.cast<String, dynamic>();
      if (doc != null) _applyDocument(doc);
    }
  }

  void _applyDocument(Map<String, dynamic> doc) {
    String? url(dynamic v) {
      final text = v?.toString().trim() ?? '';
      return text.isEmpty ? null : text;
    }

    switch (doc['type']?.toString()) {
      case 'AADHAR':
        _aadhaarFrontUrl = url(doc['frontUrl']) ?? _aadhaarFrontUrl;
        _aadhaarBackUrl = url(doc['backUrl']) ?? _aadhaarBackUrl;
        break;
      case 'PAN':
        _panFrontUrl = url(doc['frontUrl']) ?? _panFrontUrl;
        break;
      case 'DRIVING_LICENSE':
        _licenceFrontUrl = url(doc['frontUrl']) ?? _licenceFrontUrl;
        _licenceBackUrl = url(doc['backUrl']) ?? _licenceBackUrl;
        // The number lives on the document, not the hero, so it comes from
        // here — without this a hero who had given it was asked for it again.
        final licenceNumber = url(doc['number']);
        if (licenceNumber != null && _licenceCtrl.text.trim().isEmpty) {
          _licenceCtrl.text = licenceNumber;
        }
        break;
      case 'BANK_PASSBOOK':
        _passbookUrl = url(doc['frontUrl']) ?? _passbookUrl;
        break;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _aadhaarCtrl.dispose();
    _phoneCtrl.dispose();
    _altPhoneCtrl.dispose();
    _dobCtrl.dispose();
    _fatherCtrl.dispose();
    _addressCtrl.dispose();
    _pincodeCtrl.dispose();
    _panCtrl.dispose();
    _bankAccCtrl.dispose();
    _accHolderCtrl.dispose();
    _ifscCtrl.dispose();
    _licenceCtrl.dispose();
    _upiCtrl.dispose();
    _discoveryOtherCtrl.dispose();
    super.dispose();
  }

  Future<ImageSource?> _pickImageSource() {
    return showModalBottomSheet<ImageSource>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: context.jf.divider,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Text(context.l10n.text('Upload Document'),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: context.jf.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              ListTile(
                leading: CircleAvatar(
                  backgroundColor: context.jf.brandFill,
                  child: Icon(Icons.camera_alt, color: Colors.white, size: 20),
                ),
                title: Text(context.l10n.text('Take a Photo'),
                  style: TextStyle(fontWeight: FontWeight.w500),
                ),
                onTap: () => Navigator.pop(ctx, ImageSource.camera),
              ),
              ListTile(
                leading: CircleAvatar(
                  backgroundColor: context.jf.success,
                  child: Icon(
                    Icons.photo_library,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
                title: Text(context.l10n.text('Choose from Gallery'),
                  style: TextStyle(fontWeight: FontWeight.w500),
                ),
                onTap: () => Navigator.pop(ctx, ImageSource.gallery),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _uploadDocument({
    required String type,
    required String side,
  }) async {
    if (_uploadingDocKey != null) return;

    final source = await _pickImageSource();
    if (source == null || !mounted) return;

    final file = await ImagePicker().pickImage(
      source: source,
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 82,
    );
    if (file == null || !mounted) return;

    final key = '$type:$side';
    setState(() => _uploadingDocKey = key);

    String? number;
    if (type == 'AADHAR' && _aadhaarCtrl.text.trim().isNotEmpty) {
      number = _aadhaarCtrl.text.trim();
    } else if (type == 'PAN' && _panCtrl.text.trim().isNotEmpty) {
      number = _panCtrl.text.trim().toUpperCase();
    } else if (type == 'DRIVING_LICENSE' &&
        _licenceCtrl.text.trim().isNotEmpty) {
      number = _licenceCtrl.text.trim().toUpperCase();
    }

    try {
      final bytes = await file.readAsBytes();
      final ext = file.name.split('.').last.toLowerCase();
      final subtype = ext == 'png' ? 'png' : 'jpeg';
      final formMap = <String, dynamic>{
        'type': type,
        'side': side,
        'file': MultipartFile.fromBytes(
          bytes,
          filename: file.name.isEmpty ? 'document.jpg' : file.name,
          contentType: DioMediaType('image', subtype),
        ),
      };
      if (number != null) {
        formMap['number'] = number;
      }
      final formData = FormData.fromMap(formMap);

      final res = await dio.post(APIEndpoints.heroDocuments, data: formData);
      final doc = (res.data['data'] as Map?)?.cast<String, dynamic>() ?? {};

      if (!mounted) return;
      setState(() => _applyDocument(doc));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.text('Document uploaded successfully!'))),
      );
    } catch (e) {
      if (!mounted) return;
      final msg = e is DioException
          ? ((e.response?.data as Map?)?['message'] as String? ??
                'Could not upload document')
          : 'Could not upload document';
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(msg), backgroundColor: Colors.red));
    } finally {
      if (mounted) setState(() => _uploadingDocKey = null);
    }
  }

  Future<void> _syncDocumentNumbers() async {
    final aadhaar = _aadhaarCtrl.text.trim();
    final pan = _panCtrl.text.trim().toUpperCase();

    if (aadhaar.isNotEmpty) {
      await dio.post(
        APIEndpoints.heroDocuments,
        data: {'type': 'AADHAR', 'side': 'front', 'number': aadhaar},
      );
    }

    if (pan.isNotEmpty) {
      await dio.post(
        APIEndpoints.heroDocuments,
        data: {'type': 'PAN', 'side': 'front', 'number': pan},
      );
    }

    final licence = _licenceCtrl.text.trim().toUpperCase();
    if (licence.isNotEmpty) {
      await dio.post(
        APIEndpoints.heroDocuments,
        data: {'type': 'DRIVING_LICENSE', 'side': 'front', 'number': licence},
      );
    }
  }

  void _toast(String message, {Color? background}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: background),
    );
  }

  /// Saves everything, then tells the office the profile is ready. The server
  /// refuses the second half while anything is missing and names what — the
  /// same list this screen shows at the top.
  /// Everything required that is still empty on this screen, in the order the
  /// form shows it — the same items, with the same names, as the server's
  /// list (hero-profile-requirements.ts in the backend).
  List<String> _missingOnForm() {
    bool empty(TextEditingController c) => c.text.trim().isEmpty;
    return [
      if (_jobRoleIds.isEmpty) 'Job role',
      if (_cityId == null) 'City',
      if (_hubId == null) 'Hub',
      if (_workType == null) 'How you work',
      if (_vehicleType == null) 'Vehicle',
      if (_earningsType == null) 'Earnings type',
      if (_discoverySource == null) 'Heard about us from',
      if (_discoverySource == 'OTHER' && empty(_discoveryOtherCtrl))
        'Where you heard about Jiffit',
      if (empty(_nameCtrl)) 'Full name',
      if (_dobDate == null && empty(_dobCtrl)) 'Date of birth',
      if (_gender == null) 'Gender',
      if (empty(_fatherCtrl)) "Father's name",
      if (empty(_addressCtrl)) 'Address',
      if (empty(_pincodeCtrl)) 'Pincode',
      if (empty(_aadhaarCtrl)) 'Aadhaar number',
      if (_aadhaarFrontUrl == null) 'Aadhaar front photo',
      if (_aadhaarBackUrl == null) 'Aadhaar back photo',
      if (empty(_panCtrl)) 'PAN number',
      if (_panFrontUrl == null) 'PAN photo',
      if (empty(_bankAccCtrl)) 'Bank account number',
      if (empty(_accHolderCtrl)) 'Account holder name',
      if (empty(_ifscCtrl)) 'IFSC code',
      if (_passbookUrl == null) 'Bank passbook photo',
      if (empty(_upiCtrl)) 'UPI ID',
    ];
  }

  /// "Still to fill: A, B" from the server, as its items.
  List<String> _serverMissing(String message) {
    const prefix = 'Still to fill:';
    if (!message.startsWith(prefix)) return [message];
    return message
        .substring(prefix.length)
        .split(',')
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty)
        .toList();
  }

  /// Names what is missing, one line each. A snackbar was gone in four
  /// seconds and a red field below the fold was never seen; this waits until
  /// the hero has read it.
  Future<void> _showMissing(List<String> items, {bool formatProblem = false}) {
    final c = context.jf;
    final l10n = context.l10n;
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: c.outline, width: JfBrutal.border),
        ),
        title: Row(
          children: [
            Icon(Icons.assignment_late_outlined, color: c.danger),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                l10n.text(items.isEmpty
                    ? 'Please check your details'
                    : 'Please complete these'),
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: c.textPrimary,
                ),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final item in items)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    children: [
                      Icon(Icons.error_outline, size: 18, color: c.danger),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          l10n.text(item),
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: c.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              if (formatProblem)
                Padding(
                  padding: EdgeInsets.only(top: items.isEmpty ? 0 : 12),
                  child: Text(
                    l10n.text('Fields marked in red are not in the right format.'),
                    style: TextStyle(fontSize: 13, color: c.textSecondary),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(
              l10n.text('OK'),
              style: TextStyle(color: c.brand, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _save() async {
    if (_uploadingDocKey != null) {
      _toast(context.l10n.text('Please wait for the document upload to finish'));
      return;
    }
    // Validate first so the red marks are on the fields when the modal
    // closes, then say in one place everything that is still empty.
    final formValid = _formKey.currentState!.validate();
    final missing = _missingOnForm();
    if (missing.isNotEmpty || !formValid) {
      await _showMissing(missing, formatProblem: !formValid);
      return;
    }

    setState(() => _isSaving = true);

    String? trimOrNull(String s) => s.trim().isEmpty ? null : s.trim();
    final dob = _dobDate;

    // A field the office has already checked is not sent: it is read-only here
    // and the server would refuse it anyway.
    final payload = <String, dynamic>{
      if (!_locked('name')) 'name': _nameCtrl.text.trim(),
      if (!_locked('email') && trimOrNull(_emailCtrl.text) != null)
        'email': _emailCtrl.text.trim(),
      if (!_locked('aadhaarNumber') && trimOrNull(_aadhaarCtrl.text) != null)
        'aadhaarNumber': _aadhaarCtrl.text.trim(),
      if (!_locked('alternatePhone') && trimOrNull(_altPhoneCtrl.text) != null)
        'alternatePhone': _altPhoneCtrl.text.trim(),
      if (!_locked('dateOfBirth') && dob != null)
        'dateOfBirth':
            '${dob.year.toString().padLeft(4, '0')}-${dob.month.toString().padLeft(2, '0')}-${dob.day.toString().padLeft(2, '0')}',
      if (!_locked('fatherName') && trimOrNull(_fatherCtrl.text) != null)
        'fatherName': _fatherCtrl.text.trim(),
      if (!_locked('gender') && _gender != null) 'gender': _gender,
      if (!_locked('addressLine1') && trimOrNull(_addressCtrl.text) != null)
        'addressLine1': _addressCtrl.text.trim(),
      if (!_locked('pincode') && trimOrNull(_pincodeCtrl.text) != null)
        'pincode': _pincodeCtrl.text.trim(),
      if (!_locked('panNumber') && trimOrNull(_panCtrl.text) != null)
        'panNumber': _panCtrl.text.trim(),
      if (!_locked('bankAccountNumber') && trimOrNull(_bankAccCtrl.text) != null)
        'bankAccountNumber': _bankAccCtrl.text.trim(),
      if (!_locked('bankAccountName') && trimOrNull(_accHolderCtrl.text) != null)
        'bankAccountName': _accHolderCtrl.text.trim(),
      if (!_locked('bankIfsc') && trimOrNull(_ifscCtrl.text) != null)
        'bankIfsc': _ifscCtrl.text.trim(),
      if (!_locked('upiId') && trimOrNull(_upiCtrl.text) != null)
        'upiId': _upiCtrl.text.trim(),
      // The sign-up answers, now part of the same form.
      if (!_jobRolesLocked && _jobRoleIds.isNotEmpty)
        'jobRoleIds': _jobRoleIds.toList(),
      if (!_locked('cityId') && _cityId != null) 'cityId': _cityId,
      if (!_locked('hubId') && _hubId != null) 'hubId': _hubId,
      if (!_locked('workType') && _workType != null) 'workType': _workType,
      if (!_locked('vehicleType') && _vehicleType != null)
        'vehicleType': _vehicleType,
      if (!_locked('earningsType') && _earningsType != null)
        'earningsType': _earningsType,
      if (_discoverySource != null) 'discoverySource': _discoverySource,
      if (_discoverySource == 'OTHER')
        'discoverySourceOther': _discoveryOtherCtrl.text.trim(),
      // Saving is not submitting: the Submit call below does that, and only
      // with everything in.
      'submitSeparately': true,
    };

    try {
      await dio.put(APIEndpoints.updateProfile, data: payload);
      await _syncDocumentNumbers();

      final hero = ref.read(authProvider).hero;
      if (hero != null) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(personalFinancialDoneKey(hero.id), true);
      }

      String? stillMissing;
      try {
        await dio.post(APIEndpoints.submitProfile);
      } on DioException catch (e) {
        if (e.response?.statusCode != 400) rethrow;
        stillMissing = (e.response?.data as Map?)?['message'] as String?;
      }

      await ref.read(authProvider.notifier).refreshHero();
      await _loadProfile();
      if (!mounted) return;
      setState(() => _isSaving = false);

      if (stillMissing != null) {
        // Saved, but the server still counts something missing — the same
        // modal, with its list.
        await _showMissing(_serverMissing(stillMissing));
        return;
      }
      _toast(context.l10n.text(_verified
          ? 'Details sent to the office'
          : 'Sent for verification'));
      if (widget.onboarding) {
        context.go('/pending');
      } else {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      final msg = e is DioException
          ? ((e.response?.data as Map?)?['message'] as String? ??
                'Could not save details')
          : 'Could not save details';
      _toast(msg, background: Colors.red);
    }
  }

  /// English, Hindi or Hinglish. The form turns at once; the server is told
  /// after, so notifications follow the same choice.
  Future<void> _pickLanguage() async {
    final current = AppLanguageController.instance.language.code;
    final code = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: context.jf.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                ctx.l10n.text('Language'),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: ctx.jf.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              for (final (value, label) in _languages)
                ListTile(
                  title: Text(
                    label,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: ctx.jf.textPrimary,
                    ),
                  ),
                  trailing: value == current
                      ? Icon(Icons.check_circle, color: ctx.jf.brand)
                      : null,
                  onTap: () => Navigator.of(ctx).pop(value),
                ),
            ],
          ),
        ),
      ),
    );
    if (code == null || code == current || !mounted) return;
    await AppLanguageController.instance.setLanguageCode(code);
    try {
      await ref.read(authProvider.notifier).updateLanguage(code);
    } catch (_) {
      // The form already shows the new language; the server learns it the
      // next time the profile is saved or the language is changed again.
    }
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dobDate ?? DateTime(2000),
      firstDate: DateTime(1950),
      lastDate: now,
      builder: (ctx, child) => Theme(
        data: Theme.of(
          ctx,
        ).copyWith(colorScheme: ColorScheme.light(primary: context.jf.brand)),
        child: child!,
      ),
    );
    if (picked != null) {
      setState(() {
        _dobDate = picked;
        _dobCtrl.text =
            '${picked.day.toString().padLeft(2, '0')}/${picked.month.toString().padLeft(2, '0')}/${picked.year}';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = _isSaving || _uploadingDocKey != null;
    return PopScope(
      // The form is the step before verification: there is nowhere to go back to.
      canPop: !widget.onboarding,
      child: Scaffold(
        backgroundColor: context.jf.bg,
        appBar: AppBar(
          backgroundColor: context.jf.surface,
          elevation: 0,
          automaticallyImplyLeading: !widget.onboarding,
          leading: widget.onboarding
              ? null
              : IconButton(
                  icon: Icon(
                    Icons.arrow_back_ios_new,
                    size: 20,
                    color: context.jf.textPrimary,
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                ),
          title: Text(
            context.l10n.text(widget.onboarding
                ? 'Complete your profile'
                : 'Personal & Financial Details'),
            style: TextStyle(
              color: context.jf.textPrimary,
              fontWeight: FontWeight.w700,
              fontSize: 16,
            ),
          ),
          actions: [
            // The whole form in the hero's own language, switched here rather
            // than a trip to settings in the middle of filling it in.
            TextButton.icon(
              onPressed: _pickLanguage,
              icon: Icon(Icons.translate, size: 18, color: context.jf.brand),
              label: Text(
                _languages
                    .firstWhere(
                      (l) => l.$1 == AppLanguageController.instance.language.code,
                      orElse: () => _languages.first,
                    )
                    .$2,
                style: TextStyle(
                  color: context.jf.brand,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 6),
          ],
          centerTitle: false,
          bottom: PreferredSize(
            preferredSize: Size.fromHeight(1),
            child: Divider(height: 1, color: context.jf.divider),
          ),
        ),
        body: _loading
            ? Center(child: CircularProgressIndicator(color: context.jf.brand))
            : Form(
                key: _formKey,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_missing.isNotEmpty) _MissingCard(items: _missing),
                      if (_verified && _missing.isEmpty) const _VerifiedNote(),

                      // ── Work details ───────────────────────────────────────
                      _SectionHeader('Work Details'),
                      const SizedBox(height: 14),
                      _jobRoles(),
                      _city(),
                      _hub(),
                      _workTypeField(),
                      _vehicleField(),
                      _earningsField(),
                      _discoveryField(),

                      const SizedBox(height: 8),

                      // ── Personal Details ───────────────────────────────────
                      _SectionHeader('Personal Details'),
                      const SizedBox(height: 14),

                      _FieldLabel('Full Name', required: true),
                      _InputField(
                        controller: _nameCtrl,
                        hint: 'Hero Partner',
                        icon: Icons.person_outline,
                        locked: _locked('name'),
                        validator: (v) =>
                            v == null || v.trim().isEmpty ? 'Required' : null,
                      ),

                      _FieldLabel('Email (Optional)'),
                      _InputField(
                        controller: _emailCtrl,
                        hint: 'email@example.com',
                        icon: Icons.email_outlined,
                        keyboardType: TextInputType.emailAddress,
                        locked: _locked('email'),
                      ),

                      _FieldLabel('Phone Number', required: true),
                      _InputField(
                        controller: _phoneCtrl,
                        hint: '10-digit mobile number',
                        icon: Icons.phone_outlined,
                        keyboardType: TextInputType.phone,
                        // The number this account signs in with; it is changed
                        // by the office, never here.
                        locked: true,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(10),
                        ],
                      ),

                      _FieldLabel('Alternate Number (Family Member)'),
                      _InputField(
                        controller: _altPhoneCtrl,
                        hint: 'Emergency contact number',
                        icon: Icons.group_outlined,
                        keyboardType: TextInputType.phone,
                        locked: _locked('alternatePhone'),
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(10),
                        ],
                      ),

                      _FieldLabel('Date of Birth', required: true),
                      _InputField(
                        controller: _dobCtrl,
                        hint: 'dd/mm/yyyy',
                        icon: Icons.calendar_month_outlined,
                        readOnly: true,
                        locked: _locked('dateOfBirth'),
                        onTap: _locked('dateOfBirth') ? null : _pickDate,
                        validator: (v) =>
                            v == null || v.trim().isEmpty ? 'Required' : null,
                      ),

                      _FieldLabel("Father's Name", required: true),
                      _InputField(
                        controller: _fatherCtrl,
                        hint: "Enter father's name",
                        icon: Icons.person_outline,
                        locked: _locked('fatherName'),
                        validator: (v) =>
                            v == null || v.trim().isEmpty ? 'Required' : null,
                      ),

                      _FieldLabel('Gender', required: true),
                      _Choice<String>(
                        value: _gender,
                        hint: 'Select gender',
                        icon: Icons.person_outline,
                        locked: _locked('gender'),
                        items: const {
                          'Male': 'Male',
                          'Female': 'Female',
                          'Other': 'Other',
                        },
                        onChanged: (v) => setState(() => _gender = v),
                        validator: (v) => v == null ? 'Required' : null,
                      ),

                      _FieldLabel('Address Line 1', required: true),
                      _InputField(
                        controller: _addressCtrl,
                        hint: 'Street, Building name, etc.',
                        icon: Icons.location_on_outlined,
                        locked: _locked('addressLine1'),
                        validator: (v) =>
                            v == null || v.trim().isEmpty ? 'Required' : null,
                      ),

                      _FieldLabel('Pincode', required: true),
                      _InputField(
                        controller: _pincodeCtrl,
                        hint: '6-digit PIN',
                        icon: Icons.pin_outlined,
                        keyboardType: TextInputType.number,
                        locked: _locked('pincode'),
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(6),
                        ],
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) return 'Required';
                          if (v.trim().length != 6) return '6 digits';
                          return null;
                        },
                      ),

                      const SizedBox(height: 8),

                      // ── Document Upload ────────────────────────────────────
                      _SectionHeader('Document Upload'),
                      const SizedBox(height: 14),

                      // Each document's number sits right above its photos.
                      _FieldLabel('Aadhaar Number', required: true),
                      _InputField(
                        controller: _aadhaarCtrl,
                        hint: 'XXXX XXXX XXXX',
                        icon: Icons.credit_card_outlined,
                        keyboardType: TextInputType.number,
                        locked: _locked('aadhaarNumber'),
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(12),
                        ],
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) return 'Required';
                          if (v.trim().length != 12) {
                            return 'Enter 12-digit Aadhaar';
                          }
                          return null;
                        },
                      ),

                      _FieldLabel('Aadhaar Card - Front', required: true),
                      _UploadBox(
                        label: 'Upload Front Side',
                        imageUrl: _aadhaarFrontUrl,
                        isUploading: _uploadingDocKey == 'AADHAR:front',
                        locked: _verified && _aadhaarFrontUrl != null,
                        onTap: () =>
                            _uploadDocument(type: 'AADHAR', side: 'front'),
                      ),
                      const SizedBox(height: 14),

                      _FieldLabel('Aadhaar Card - Back', required: true),
                      _UploadBox(
                        label: 'Upload Back Side',
                        highlighted: true,
                        imageUrl: _aadhaarBackUrl,
                        isUploading: _uploadingDocKey == 'AADHAR:back',
                        locked: _verified && _aadhaarBackUrl != null,
                        onTap: () =>
                            _uploadDocument(type: 'AADHAR', side: 'back'),
                      ),
                      const SizedBox(height: 14),

                      if (_offersLicence) ...[
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            context.l10n.text('Driving licence is optional — add it if you have one.'),
                            style: TextStyle(fontSize: 12, color: context.jf.textSecondary),
                          ),
                        ),
                        _FieldLabel('Driving Licence Number'),
                        _InputField(
                          controller: _licenceCtrl,
                          hint: 'BR01 20200012345',
                          icon: Icons.badge_outlined,
                          textCapitalization: TextCapitalization.characters,
                          locked: _verified && _licenceFrontUrl != null,
                          inputFormatters: [
                            LengthLimitingTextInputFormatter(20),
                          ],
                        ),

                        _FieldLabel('Driving Licence - Front'),
                        _UploadBox(
                          label: 'Upload Front Side',
                          imageUrl: _licenceFrontUrl,
                          isUploading:
                              _uploadingDocKey == 'DRIVING_LICENSE:front',
                          locked: _verified && _licenceFrontUrl != null,
                          onTap: () => _uploadDocument(
                            type: 'DRIVING_LICENSE',
                            side: 'front',
                          ),
                        ),
                        const SizedBox(height: 14),

                        _FieldLabel('Driving Licence - Back'),
                        _UploadBox(
                          label: 'Upload Back Side',
                          highlighted: true,
                          imageUrl: _licenceBackUrl,
                          isUploading: _uploadingDocKey == 'DRIVING_LICENSE:back',
                          locked: _verified && _licenceBackUrl != null,
                          onTap: () => _uploadDocument(
                            type: 'DRIVING_LICENSE',
                            side: 'back',
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),

                      // ── Financial Details ──────────────────────────────────
                      _SectionHeader('Financial Details'),
                      const SizedBox(height: 14),

                      _FieldLabel('PAN Card Number', required: true),
                      _InputField(
                        controller: _panCtrl,
                        hint: 'ABCDE1234F',
                        icon: Icons.credit_card_outlined,
                        textCapitalization: TextCapitalization.characters,
                        locked: _locked('panNumber'),
                        inputFormatters: [LengthLimitingTextInputFormatter(10)],
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) return 'Required';
                          if (v.trim().length != 10) {
                            return 'Enter 10-character PAN';
                          }
                          return null;
                        },
                      ),

                      _FieldLabel('Upload PAN Card', required: true),
                      _UploadBox(
                        label: 'Upload PAN Proof',
                        imageUrl: _panFrontUrl,
                        isUploading: _uploadingDocKey == 'PAN:front',
                        locked: _verified && _panFrontUrl != null,
                        onTap: () => _uploadDocument(type: 'PAN', side: 'front'),
                      ),
                      const SizedBox(height: 14),

                      _FieldLabel('Bank Account Number', required: true),
                      _InputField(
                        controller: _bankAccCtrl,
                        hint: 'Enter account number',
                        icon: Icons.account_balance_outlined,
                        keyboardType: TextInputType.number,
                        locked: _locked('bankAccountNumber'),
                        validator: (v) =>
                            v == null || v.trim().isEmpty ? 'Required' : null,
                      ),

                      _FieldLabel('Account Holder Name', required: true),
                      _InputField(
                        controller: _accHolderCtrl,
                        hint: 'As per bank records',
                        icon: Icons.person_outline,
                        locked: _locked('bankAccountName'),
                        validator: (v) =>
                            v == null || v.trim().isEmpty ? 'Required' : null,
                      ),

                      _FieldLabel('IFSC Code', required: true),
                      _InputField(
                        controller: _ifscCtrl,
                        hint: 'SBIN0001234',
                        icon: Icons.grid_3x3_outlined,
                        textCapitalization: TextCapitalization.characters,
                        locked: _locked('bankIfsc'),
                        inputFormatters: [LengthLimitingTextInputFormatter(11)],
                        validator: (v) =>
                            v == null || v.trim().isEmpty ? 'Required' : null,
                      ),

                      _FieldLabel('Bank Passbook', required: true),
                      _UploadBox(
                        label: 'Upload Passbook Photo',
                        imageUrl: _passbookUrl,
                        isUploading: _uploadingDocKey == 'BANK_PASSBOOK:front',
                        locked: _verified && _passbookUrl != null,
                        onTap: () => _uploadDocument(
                          type: 'BANK_PASSBOOK',
                          side: 'front',
                        ),
                      ),
                      const SizedBox(height: 14),

                      _FieldLabel('UPI ID', required: true),
                      _InputField(
                        controller: _upiCtrl,
                        hint: 'yourname@upi',
                        icon: Icons.edit_outlined,
                        keyboardType: TextInputType.emailAddress,
                        locked: _locked('upiId'),
                        validator: (v) {
                          final value = v?.trim() ?? '';
                          if (value.isEmpty) return 'Required';
                          if (!RegExp(r'^[\w.\-]{2,}@[a-zA-Z]{2,}$').hasMatch(value)) {
                            return 'Enter a UPI ID like name@bank';
                          }
                          return null;
                        },
                      ),

                      const SizedBox(height: 24),

                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: busy ? null : _save,
                          icon: busy
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    color: Colors.white,
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.check_circle_outline, size: 20),
                          label: Text(context.l10n.text(_uploadingDocKey != null
                              ? 'Uploading...'
                              : (_isSaving
                                  ? 'Saving...'
                                  : (_verified
                                      ? 'Send to office'
                                      : 'Submit for verification')))),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: context.jf.brandFill,
                            foregroundColor: Colors.white,
                            minimumSize: const Size(double.infinity, 52),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            textStyle: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),

                      const SizedBox(height: 12),

                      Center(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.lock_outline,
                              size: 12,
                              color: context.jf.textSecondary,
                            ),
                            SizedBox(width: 4),
                            Text(context.l10n.text('Your information is secure and encrypted'),
                              style: TextStyle(
                                fontSize: 11,
                                color: context.jf.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  // ── Work fields ───────────────────────────────────────────────────────────

  Widget _jobRoles() {
    final roles = ref.watch(jobRolesProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _FieldLabel('Job Role', required: true),
        roles.when(
          loading: () => const LinearProgressIndicator(minHeight: 2),
          error: (e, _) => Text(
            context.l10n.text('Could not load job roles'),
            style: TextStyle(color: context.jf.danger, fontSize: 12),
          ),
          data: (list) => Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final role in list)
                FilterChip(
                  label: Text(role['name'] as String),
                  selected: _jobRoleIds.contains(role['id'] as int),
                  onSelected: _jobRolesLocked
                      ? null
                      : (on) => setState(() {
                            final id = role['id'] as int;
                            if (on) {
                              _jobRoleIds.add(id);
                            } else {
                              _jobRoleIds.remove(id);
                            }
                          }),
                ),
            ],
          ),
        ),
        if (_jobRolesLocked) const _LockedNote(),
      ],
    );
  }

  Widget _city() {
    final cities = ref.watch(citiesProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _FieldLabel('City', required: true),
        cities.when(
          loading: () => const LinearProgressIndicator(minHeight: 2),
          error: (e, _) => Text(
            context.l10n.text('Could not load cities'),
            style: TextStyle(color: context.jf.danger, fontSize: 12),
          ),
          data: (list) => _Choice<int>(
            value: _cityId,
            hint: 'Select your city',
            icon: Icons.location_city_outlined,
            locked: _locked('cityId'),
            items: {
              for (final city in list) city['id'] as int: city['name'] as String,
            },
            // A hub belongs to a city, so changing the city clears the hub
            // rather than leaving one from the city before.
            onChanged: (v) => setState(() {
              _cityId = v;
              _hubId = null;
            }),
            validator: (v) => v == null ? 'Required' : null,
          ),
        ),
      ],
    );
  }

  Widget _hub() {
    final cityId = _cityId;
    if (cityId == null) return const SizedBox.shrink();
    final hubs = ref.watch(hubsProvider(cityId));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _FieldLabel('Hub', required: true),
        hubs.when(
          loading: () => const LinearProgressIndicator(minHeight: 2),
          error: (e, _) => Text(
            context.l10n.text('Could not load hubs'),
            style: TextStyle(color: context.jf.danger, fontSize: 12),
          ),
          data: (list) => list.isEmpty
              ? Text(
                  context.l10n.text('No hubs in this city yet. Please contact Jiffit support.'),
                  style: TextStyle(color: context.jf.textSecondary, fontSize: 12),
                )
              : _Choice<int>(
                  // Rebuilds when the city changes, so a hub from the city
                  // before is never left showing.
                  key: ValueKey('hub-$cityId'),
                  value: _hubId,
                  hint: 'Select your hub',
                  icon: Icons.store_mall_directory_outlined,
                  locked: _locked('hubId'),
                  items: {
                    for (final hub in list) hub['id'] as int: hub['name'] as String,
                  },
                  onChanged: (v) => setState(() => _hubId = v),
                  validator: (v) => v == null ? 'Required' : null,
                ),
        ),
      ],
    );
  }

  Widget _workTypeField() => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _FieldLabel('How will you work?', required: true),
          _Choice<String>(
            value: _workType,
            hint: 'Select',
            icon: Icons.work_outline,
            locked: _locked('workType'),
            items: _workTypes,
            onChanged: (v) => setState(() => _workType = v),
            validator: (v) => v == null ? 'Required' : null,
          ),
        ],
      );

  Widget _vehicleField() => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _FieldLabel('Which vehicle do you use?', required: true),
          _Choice<String>(
            value: _vehicleType,
            hint: 'Select',
            icon: Icons.two_wheeler_outlined,
            locked: _locked('vehicleType'),
            items: _vehicleTypes,
            onChanged: (v) => setState(() => _vehicleType = v),
            validator: (v) => v == null ? 'Required' : null,
          ),
        ],
      );

  Widget _discoveryField() => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _FieldLabel('Heard about us from', required: true),
          _Choice<String>(
            value: _discoverySource,
            hint: 'Select',
            icon: Icons.campaign_outlined,
            items: _discoverySources,
            onChanged: (v) => setState(() => _discoverySource = v),
            validator: (v) => v == null ? 'Required' : null,
          ),
          if (_discoverySource == 'OTHER')
            _InputField(
              controller: _discoveryOtherCtrl,
              hint: 'Tell us where you heard about Jiffit',
              icon: Icons.edit_note_outlined,
              validator: (v) =>
                  v == null || v.trim().isEmpty ? 'Required' : null,
            ),
        ],
      );

  Widget _earningsField() {
    // Commission is offered only where this business pays it — the same rule
    // the sign-up step follows.
    final commissionEnabled =
        ref.watch(appSettingsProvider).pay.commissionEnabled;
    final items = commissionEnabled
        ? _earningsTypes
        : {'SALARY': _earningsTypes['SALARY']!};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _FieldLabel('Earnings type', required: true),
        _Choice<String>(
          value: items.containsKey(_earningsType) ? _earningsType : null,
          hint: 'Select',
          icon: Icons.payments_outlined,
          locked: _locked('earningsType'),
          items: items,
          onChanged: (v) => setState(() => _earningsType = v),
          validator: (v) => v == null ? 'Required' : null,
        ),
      ],
    );
  }
}

// ── Pieces ────────────────────────────────────────────────────────────────────

/// What the office still needs, in its own words, so the hero can see how far
/// off they are without hunting through the form.
class _MissingCard extends StatelessWidget {
  const _MissingCard({required this.items});

  final List<Map<String, dynamic>> items;

  @override
  Widget build(BuildContext context) {
    final c = context.jf;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.warningSoft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.outline, width: JfBrutal.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.l10n.t('still_to_fill_count', params: {'count': '${items.length}'}),
            style: TextStyle(fontWeight: FontWeight.w800, color: c.warning),
          ),
          const SizedBox(height: 6),
          Text(
            items
                .map((item) => context.l10n.text(item['label']?.toString() ?? ''))
                .join(' · '),
            style: TextStyle(fontSize: 12.5, color: c.textPrimary, height: 1.5),
          ),
        ],
      ),
    );
  }
}

/// Everything is on file and checked — the screen is a record, not a form.
class _VerifiedNote extends StatelessWidget {
  const _VerifiedNote();

  @override
  Widget build(BuildContext context) {
    final c = context.jf;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.successSoft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.outline, width: JfBrutal.border),
      ),
      child: Row(
        children: [
          Icon(Icons.verified_outlined, size: 18, color: c.success),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              context.l10n.text('Verified. To change any of this, ask the office.'),
              style: TextStyle(fontSize: 12.5, color: c.textPrimary),
            ),
          ),
        ],
      ),
    );
  }
}

class _LockedNote extends StatelessWidget {
  const _LockedNote();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          Icon(Icons.lock_outline, size: 12, color: context.jf.textSecondary),
          const SizedBox(width: 4),
          Text(
            context.l10n.text('Verified — the office can change this'),
            style: TextStyle(fontSize: 11, color: context.jf.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  const _SectionHeader(this.title);

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        Text(
          context.l10n.text(title),
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: context.jf.textPrimary,
          ),
        ),
        const SizedBox(height: 6),
        Divider(color: context.jf.divider, height: 1),
      ],
    );
  }
}

class _FieldLabel extends StatelessWidget {
  final String label;
  final bool required;
  const _FieldLabel(this.label, {this.required = false});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 6),
      child: Row(
        children: [
          Text(
            context.l10n.text(label),
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: context.jf.textPrimary,
            ),
          ),
          if (required)
            Text(
              ' *',
              style: TextStyle(
                color: context.jf.danger,
                fontWeight: FontWeight.w700,
              ),
            ),
        ],
      ),
    );
  }
}

InputDecoration _fieldDecoration(
  BuildContext context, {
  required String hint,
  required IconData icon,
  bool locked = false,
}) {
  return InputDecoration(
    hintText: context.l10n.text(hint),
    hintStyle: const TextStyle(color: Color(0xFFBDBDBD), fontSize: 14),
    prefixIcon: Icon(icon, color: context.jf.brand, size: 20),
    suffixIcon: locked
        ? Icon(Icons.lock_outline, size: 18, color: context.jf.textSecondary)
        : null,
    filled: true,
    fillColor: locked ? context.jf.surfaceAlt : context.jf.surface,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: context.jf.divider),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: context.jf.divider),
    ),
    disabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: context.jf.divider),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: context.jf.brand, width: 2),
    ),
    errorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: Colors.red),
    ),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
  );
}

class _InputField extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final IconData icon;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final String? Function(String?)? validator;
  final TextCapitalization textCapitalization;

  /// Already checked by the office: shown, never typed over.
  final bool locked;
  final bool readOnly;
  final VoidCallback? onTap;

  const _InputField({
    required this.controller,
    required this.hint,
    required this.icon,
    this.keyboardType,
    this.inputFormatters,
    this.validator,
    this.textCapitalization = TextCapitalization.none,
    this.locked = false,
    this.readOnly = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      textCapitalization: textCapitalization,
      // Validators return English; the hero reads it in their language.
      validator: validator == null
          ? null
          : (v) {
              final message = validator!(v);
              return message == null ? null : context.l10n.text(message);
            },
      enabled: !locked,
      readOnly: readOnly,
      onTap: onTap,
      decoration: _fieldDecoration(context, hint: hint, icon: icon, locked: locked),
    );
  }
}

/// A dropdown that reads as a field: the same box, the same lock.
class _Choice<T> extends StatelessWidget {
  const _Choice({
    super.key,
    required this.value,
    required this.hint,
    required this.icon,
    required this.items,
    required this.onChanged,
    this.validator,
    this.locked = false,
  });

  final T? value;
  final String hint;
  final IconData icon;
  final Map<T, String> items;
  final ValueChanged<T?> onChanged;
  final String? Function(T?)? validator;
  final bool locked;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: DropdownButtonFormField<T>(
        initialValue: items.containsKey(value) ? value : null,
        onChanged: locked ? null : onChanged,
        validator: validator == null
            ? null
            : (v) {
                final message = validator!(v);
                return message == null ? null : context.l10n.text(message);
              },
        isExpanded: true,
        decoration: _fieldDecoration(context, hint: hint, icon: icon, locked: locked),
        items: [
          for (final entry in items.entries)
            DropdownMenuItem(
              value: entry.key,
              child: Text(context.l10n.text(entry.value), overflow: TextOverflow.ellipsis),
            ),
        ],
      ),
    );
  }
}

class _UploadBox extends StatelessWidget {
  final String label;
  final bool highlighted;
  final String? imageUrl;
  final bool isUploading;
  final bool locked;
  final VoidCallback onTap;

  const _UploadBox({
    required this.label,
    required this.onTap,
    this.highlighted = false,
    this.imageUrl,
    this.isUploading = false,
    this.locked = false,
  });

  @override
  Widget build(BuildContext context) {
    final hasImage = imageUrl != null && imageUrl!.isNotEmpty;

    return GestureDetector(
      onTap: (isUploading || locked) ? null : onTap,
      child: Container(
        width: double.infinity,
        constraints: const BoxConstraints(minHeight: 118),
        decoration: BoxDecoration(
          color: context.jf.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: highlighted ? context.jf.brand : const Color(0xFFD1D5DB),
            width: 1.5,
            style: BorderStyle.solid,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: hasImage
            ? Stack(
                children: [
                  Image.network(
                    imageUrl!,
                    width: double.infinity,
                    height: 150,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) => Container(
                      height: 150,
                      color: context.jf.surfaceAlt,
                      alignment: Alignment.center,
                      child: Icon(
                        Icons.image_not_supported_outlined,
                        color: context.jf.textSecondary,
                      ),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      color: Colors.black.withValues(alpha: 0.58),
                      child: Row(
                        children: [
                          Icon(
                            locked ? Icons.verified : Icons.check_circle,
                            color: const Color(0xFF22C55E),
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              locked
                                  ? context.l10n.text('Verified — the office can change this')
                                  : '${context.l10n.text(label)} ${context.l10n.text('uploaded')}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Icon(
                            locked ? Icons.lock_outline : Icons.edit_outlined,
                            color: Colors.white,
                            size: 18,
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (isUploading)
                    Positioned.fill(
                      child: Container(
                        color: Colors.black.withValues(alpha: 0.42),
                        alignment: Alignment.center,
                        child: const CircularProgressIndicator(
                          color: Colors.white,
                        ),
                      ),
                    ),
                ],
              )
            : Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 20,
                  horizontal: 14,
                ),
                child: Column(
                  children: [
                    isUploading
                        ? SizedBox(
                            width: 26,
                            height: 26,
                            child: CircularProgressIndicator(
                              color: context.jf.brand,
                              strokeWidth: 2.4,
                            ),
                          )
                        : Icon(
                            Icons.cloud_upload_outlined,
                            size: 26,
                            color: highlighted ? context.jf.brand : context.jf.textSecondary,
                          ),
                    const SizedBox(height: 6),
                    Text(context.l10n.text(isUploading ? 'Uploading...' : label),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: highlighted ? context.jf.brand : context.jf.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(context.l10n.text('Take a photo or choose from gallery'),
                      style: TextStyle(fontSize: 11, color: context.jf.textSecondary),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}
