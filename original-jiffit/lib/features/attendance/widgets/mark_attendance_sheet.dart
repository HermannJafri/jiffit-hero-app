import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../../core/theme.dart';
import '../../../shared/widgets/jiffit_button.dart';
import '../../auth/providers/auth_provider.dart';
import '../providers/attendance_provider.dart';
import '../../../core/app_language.dart';

enum _Step { selfie, location, success }

Future<void> showMarkAttendanceSheet(BuildContext context) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _MarkAttendanceSheet(),
  );
}

class _MarkAttendanceSheet extends ConsumerStatefulWidget {
  const _MarkAttendanceSheet();

  @override
  ConsumerState<_MarkAttendanceSheet> createState() => _MarkAttendanceSheetState();
}

class _MarkAttendanceSheetState extends ConsumerState<_MarkAttendanceSheet> {
  _Step _step = _Step.selfie;
  Position? _position;
  XFile? _selfie;
  bool _locating = false;
  String? _locationStatus; // 'ok' | 'anywhere' | 'far' | 'no_hub' | 'error'
  int? _distanceMeters;
  bool _confirming = false;
  String? _confirmError;

  @override
  void initState() {
    super.initState();
    // Request both permissions upfront so no dialog interrupts mid-flow
    _requestPermissions();
  }

  Future<void> _requestPermissions() async {
    await [
      Permission.camera,
      Permission.locationWhenInUse,
      Permission.notification,
    ].request();
  }

  // ─── Step 1: Selfie ──────────────────────────────────────────────────────

  Future<void> _captureSelfie() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.camera,
      preferredCameraDevice: CameraDevice.front,
      imageQuality: 80,
    );
    if (picked == null) return;
    setState(() {
      _selfie = picked;
      _step = _Step.location;
    });
    _getLocation();
  }

  // ─── Step 2: Location ────────────────────────────────────────────────────

  Future<void> _getLocation() async {
    setState(() {
      _locating = true;
      _locationStatus = null;
    });

    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        setState(() {
          _locating = false;
          _locationStatus = 'error';
        });
        return;
      }

      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        setState(() {
          _locating = false;
          _locationStatus = 'error';
        });
        return;
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );

      final hero = ref.read(authProvider).hero;
      final hubLat = hero?.hubLat;
      final hubLng = hero?.hubLng;
      final radius = hero?.hubCheckinRadius ?? 500;

      if (hubLat == null || hubLng == null) {
        setState(() {
          _position = pos;
          _locating = false;
          _locationStatus = 'no_hub';
        });
        return;
      }

      final dist = Geolocator.distanceBetween(pos.latitude, pos.longitude, hubLat, hubLng);
      // Heroes granted the waiver check in from wherever they start their round,
      // so distance is recorded but never blocks. The server applies the same
      // rule; this just keeps the sheet from refusing a check-in it would accept.
      final anywhere = hero?.canCheckInAnywhere ?? false;
      setState(() {
        _position = pos;
        _distanceMeters = dist.round();
        _locating = false;
        _locationStatus = dist <= radius ? 'ok' : (anywhere ? 'anywhere' : 'far');
      });
    } catch (_) {
      setState(() {
        _locating = false;
        _locationStatus = 'error';
      });
    }
  }

  Future<void> _confirmLocation() async {
    if (_position == null) return;
    setState(() {
      _confirming = true;
      _confirmError = null;
    });
    try {
      await ref.read(attendanceProvider.notifier).checkIn(
            _position!.latitude,
            _position!.longitude,
            selfiePath: _selfie?.path,
          );
      setState(() {
        _confirming = false;
        _step = _Step.success;
      });
    } catch (e) {
      setState(() {
        _confirming = false;
        _confirmError = ref.read(attendanceProvider).error ?? 'Check-in failed. Try again.';
      });
    }
  }

  // ─── Build ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: context.jf.bg,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 12),
          Container(width: 40, height: 4, decoration: BoxDecoration(color: context.jf.divider, borderRadius: BorderRadius.circular(2))),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(context.l10n.text('Mark Attendance'),
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: context.jf.textPrimary),
              ),
              if (_step != _Step.success)
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: Icon(Icons.close, color: context.jf.textSecondary),
                ),
            ],
          ),
          const SizedBox(height: 28),
          if (_step == _Step.selfie) _SelfieStep(onCapture: _captureSelfie),
          if (_step == _Step.location)
            _LocationStep(
              locating: _locating,
              status: _locationStatus,
              distanceMeters: _distanceMeters,
              confirming: _confirming,
              error: _confirmError,
              onRetry: _getLocation,
              onConfirm: (_locationStatus == 'ok' || _locationStatus == 'anywhere') ? _confirmLocation : null,
            ),
          if (_step == _Step.success) _SuccessStep(onDone: () => Navigator.pop(context)),
          const SizedBox(height: 40),
        ],
      ),
    );
  }
}

// ─── Step 1 widget ──────────────────────────────────────────────────────────

class _SelfieStep extends StatelessWidget {
  final VoidCallback onCapture;
  const _SelfieStep({required this.onCapture});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          width: 140,
          height: 140,
          decoration: BoxDecoration(
            color: context.jf.brand.withAlpha(18),
            shape: BoxShape.circle,
          ),
          child: Icon(Icons.camera_alt_outlined, size: 64, color: context.jf.brand),
        ),
        const SizedBox(height: 24),
        Text(context.l10n.text('Take Your Selfie'), style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: context.jf.textPrimary)),
        const SizedBox(height: 8),
        Text(context.l10n.text('Make sure your face is clearly visible'),
          style: TextStyle(fontSize: 14, color: context.jf.textSecondary),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 32),
        JiffitButton(label: 'Capture Selfie', onTap: onCapture),
      ],
    );
  }
}

// ─── Step 2 widget ──────────────────────────────────────────────────────────

class _LocationStep extends StatelessWidget {
  final bool locating;
  final String? status;
  final int? distanceMeters;
  final bool confirming;
  final String? error;
  final VoidCallback onRetry;
  final VoidCallback? onConfirm;

  const _LocationStep({
    required this.locating,
    required this.status,
    required this.distanceMeters,
    required this.confirming,
    required this.error,
    required this.onRetry,
    required this.onConfirm,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          width: 140,
          height: 140,
          decoration: BoxDecoration(
            color: context.jf.brand.withAlpha(18),
            shape: BoxShape.circle,
          ),
          child: Icon(Icons.location_on_outlined, size: 64, color: context.jf.brand),
        ),
        const SizedBox(height: 24),
        Text(context.l10n.text('Verify Location'), style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: context.jf.textPrimary)),
        const SizedBox(height: 8),
        Text(context.l10n.text('Make sure you\'re within the work area'),
          style: TextStyle(fontSize: 14, color: context.jf.textSecondary),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 20),
        if (locating)
          Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: CircularProgressIndicator(strokeWidth: 2, color: context.jf.brand),
          )
        else if (status == 'ok')
          _StatusChip(
            icon: Icons.check_circle,
            label: 'You\'re in the correct location',
            color: context.jf.success,
            bg: context.jf.successSoft,
          )
        else if (status == 'anywhere')
          _StatusChip(
            icon: Icons.check_circle_outline,
            label: 'Checking in ${distanceMeters}m from your hub (allowed for you)',
            color: const Color(0xFF2563EB),
            bg: const Color(0xFFDBEAFE),
          )
        else if (status == 'far')
          _StatusChip(
            icon: Icons.location_off,
            label: 'You\'re ${distanceMeters}m away from your hub',
            color: context.jf.danger,
            bg: context.jf.dangerSoft,
          )
        else if (status == 'no_hub')
          _StatusChip(
            icon: Icons.warning_amber,
            label: 'No hub assigned to your profile. Contact HR.',
            color: context.jf.warning,
            bg: const Color(0xFFFEF3C7),
          )
        else if (status == 'error')
          _StatusChip(
            icon: Icons.warning_amber,
            label: 'Could not get location. Check permissions.',
            color: context.jf.warning,
            bg: const Color(0xFFFEF3C7),
          ),
        if (error != null) ...[
          const SizedBox(height: 12),
          Text(error!, style: TextStyle(color: context.jf.danger, fontSize: 13), textAlign: TextAlign.center),
        ],
        const SizedBox(height: 24),
        if (status == 'ok' || status == 'anywhere')
          JiffitButton(
            label: 'Confirm Location',
            onTap: confirming ? null : onConfirm,
            loading: confirming,
          )
        else if (status != 'no_hub' && !locating)
          JiffitButton(label: 'Try Again', onTap: onRetry),
      ],
    );
  }
}

class _StatusChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final Color bg;

  const _StatusChip({required this.icon, required this.label, required this.color, required this.bg});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Flexible(child: Text(context.l10n.text(label), style: TextStyle(color: color, fontWeight: FontWeight.w500, fontSize: 13))),
        ],
      ),
    );
  }
}

// ─── Step 3 widget ──────────────────────────────────────────────────────────

class _SuccessStep extends StatelessWidget {
  final VoidCallback onDone;
  const _SuccessStep({required this.onDone});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(Icons.check_circle, size: 100, color: context.jf.success),
        const SizedBox(height: 20),
        Text(context.l10n.text('Attendance Marked!'), style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: context.jf.textPrimary)),
        const SizedBox(height: 8),
        Text(context.l10n.text('You\'re now online and ready to work'),
          style: TextStyle(fontSize: 14, color: context.jf.textSecondary),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 32),
        JiffitButton(label: 'Go to Dashboard', onTap: onDone),
      ],
    );
  }
}
