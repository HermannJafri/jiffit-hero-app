import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import '../../../core/api_client.dart';
import '../../../core/api_error.dart';
import '../../../core/api_endpoints.dart';
import '../../../core/theme.dart';
import '../../app_settings/app_settings_provider.dart';
import '../../holidays/screens/holidays_screen.dart' show holidaysProvider;
import '../providers/leave_provider.dart';
import '../../../core/app_language.dart';

const _kWeekdayCodes = ['MON','TUE','WED','THU','FRI','SAT','SUN']; // DateTime.weekday is 1=Mon..7=Sun

class LeaveApplyScreen extends ConsumerStatefulWidget {
  const LeaveApplyScreen({super.key});

  @override
  ConsumerState<LeaveApplyScreen> createState() => _LeaveApplyScreenState();
}

class _LeaveApplyScreenState extends ConsumerState<LeaveApplyScreen> {
  DateTime? _from;
  DateTime? _to;
  bool _halfDay = false;
  String _type = 'CASUAL';
  final _reasonCtrl = TextEditingController();
  bool _submitting = false;
  XFile? _proofFile;

  int get _totalDays {
    if (_from == null || _to == null) return 0;
    if (_halfDay) return 1;
    final ms = _to!.difference(_from!).inDays;
    return ms + 1;
  }

  @override
  void initState() {
    super.initState();
    // Which types may be asked for comes with the leave list.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ref.read(leaveProvider).allowedTypes == null) {
        ref.read(leaveProvider.notifier).load();
      }
    });
  }

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  static const _allTypes = [
    _TypeChipData('CASUAL', 'Casual'),
    _TypeChipData('SICK', 'Sick'),
    _TypeChipData('EMERGENCY', 'Emergency'),
    _TypeChipData('OTHER', 'Other'),
  ];

  /// The types offered: all of them, or only unpaid leave before six months.
  List<_TypeChipData> _offered(List<String>? allowed) {
    if (allowed == null || allowed.isEmpty) return _allTypes;
    if (allowed.length == 1 && allowed.first == 'OTHER') {
      return const [_TypeChipData('OTHER', 'Unpaid leave')];
    }
    return _allTypes.where((t) => allowed.contains(t.value)).toList();
  }

  Future<void> _pick(bool isFrom) async {
    final initial = (isFrom ? _from : _to) ?? DateTime.now();
    final weeklyOffs = ref.read(appSettingsProvider).schedule.weeklyOffs;

    // Eagerly fetch this year's holidays so the picker can grey them out.
    final year = initial.year;
    List<DateTime> holidayDates = const [];
    try {
      final hols = await ref.read(holidaysProvider(year).future);
      holidayDates = hols.map((h) {
        final d = DateTime.parse(h.date).toLocal();
        return DateTime(d.year, d.month, d.day);
      }).toList();
    } catch (_) { /* ignore — picker still works without holiday list */ }

    if (!mounted) return;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      // Disable configured weekly-off days (e.g. Thursday) and public holidays —
      // no leave needed for those.
      selectableDayPredicate: (d) {
        if (d.weekday == DateTime.saturday || d.weekday == DateTime.sunday) {
          return false;
        }
        final code = _kWeekdayCodes[d.weekday - 1];
        if (weeklyOffs.contains(code)) return false;
        final dayOnly = DateTime(d.year, d.month, d.day);
        if (holidayDates.any((h) => h.isAtSameMomentAs(dayOnly))) return false;
        return true;
      },
    );
    if (picked != null) {
      setState(() {
        if (isFrom) {
          _from = picked;
          if (_to != null && _to!.isBefore(picked)) _to = picked;
        } else {
          _to = picked;
        }
      });
    }
  }

  bool _rangeHasWeekend(DateTime from, DateTime to) {
    final d = DateTime(from.year, from.month, from.day);
    final end = DateTime(to.year, to.month, to.day);
    for (var day = d; !day.isAfter(end); day = day.add(const Duration(days: 1))) {
      if (day.weekday == DateTime.saturday || day.weekday == DateTime.sunday) {
        return true;
      }
    }
    return false;
  }

  Future<void> _pickProof() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            ListTile(
              leading: Icon(Icons.camera_alt_outlined, color: context.jf.brand),
              title: Text(context.l10n.text('Take proof photo')),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: Icon(Icons.photo_library_outlined, color: context.jf.brand),
              title: Text(context.l10n.text('Choose from gallery')),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;
    final file = await ImagePicker().pickImage(
      source: source,
      imageQuality: 82,
      maxWidth: 1600,
      maxHeight: 1600,
    );
    if (file == null) return;
    setState(() => _proofFile = file);
  }

  Future<String?> _uploadProofIfNeeded() async {
    final file = _proofFile;
    if (file == null) return null;
    final formData = FormData.fromMap({
      'file': await MultipartFile.fromFile(
        file.path,
        filename: 'leave-proof.jpg',
      ),
    });
    final res = await dio.post(APIEndpoints.heroLeaveProof, data: formData);
    return res.data['data']['url'] as String?;
  }

  Future<void> _submit() async {
    if (_from == null || _to == null) {
      _err('Please select both dates'); return;
    }
    if (_reasonCtrl.text.trim().length < 3) {
      _err('Please enter a reason'); return;
    }
    final toDate = _halfDay ? _from! : _to!;
    if (_rangeHasWeekend(_from!, toDate)) {
      _err('Saturday and Sunday are weekly offs. Please select working days only.');
      return;
    }
    setState(() => _submitting = true);
    try {
      final fmt = DateFormat('yyyy-MM-dd');
      final proofUrl = await _uploadProofIfNeeded();
      final offered = _offered(ref.read(leaveProvider).allowedTypes);
      final type = offered.any((t) => t.value == _type) ? _type : offered.first.value;
      await ref.read(leaveProvider.notifier).apply(
            type: type,
            fromDate: fmt.format(_from!),
            toDate: fmt.format(toDate),
            isHalfDay: _halfDay,
            reason: _reasonCtrl.text.trim(),
            proofUrl: proofUrl,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.text('Leave request submitted')), backgroundColor: Colors.green),
      );
      context.pushReplacement('/leaves/history');
    } on DioException catch (e) {
      final data = e.response?.data;
      _err(data is Map && data['message'] is String ? data['message'] as String : 'Failed: ${e.message}');
    } catch (e) {
      _err(apiErrorMessage(e, fallback: 'Could not submit the leave request.'));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _err(String msg) => ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), backgroundColor: Colors.red),
      );

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('d MMM yyyy');
    final leaveState = ref.watch(leaveProvider);
    final offered = _offered(leaveState.allowedTypes);
    final selectedType = offered.any((t) => t.value == _type) ? _type : offered.first.value;
    return Scaffold(
      backgroundColor: context.jf.bg,
      appBar: AppBar(
        backgroundColor: context.jf.surface,
        foregroundColor: context.jf.textPrimary,
        elevation: 0,
        title: Text(context.l10n.text('Leave Apply'), style: TextStyle(fontWeight: FontWeight.bold)),
        leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => context.pop()),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: const Color(0xFFE5E7EB), borderRadius: BorderRadius.circular(14)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(context.l10n.text('Leave Type *'), style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                if (leaveState.leaveNotice != null) ...[
                  Text(
                    leaveState.leaveNotice!,
                    style: TextStyle(fontSize: 12, color: context.jf.textSecondary),
                  ),
                  const SizedBox(height: 8),
                ],
                Wrap(spacing: 8, children: offered.map((t) => ChoiceChip(
                      label: Text(context.l10n.text(t.label)),
                      selected: selectedType == t.value,
                      onSelected: (_) => setState(() => _type = t.value),
                      selectedColor: context.jf.brand,
                      labelStyle: TextStyle(color: selectedType == t.value ? Colors.white : context.jf.textPrimary),
                    )).toList()),
                const SizedBox(height: 16),
                Text(context.l10n.text('From Date *'), style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                _DateField(
                  text: _from == null ? 'Select Start Date' : fmt.format(_from!),
                  onTap: () => _pick(true),
                ),
                const SizedBox(height: 16),
                Text(context.l10n.text('To Date *'), style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                _DateField(
                  text: _to == null ? 'Select End Date' : fmt.format(_to!),
                  onTap: _halfDay ? null : () => _pick(false),
                ),
                const SizedBox(height: 12),
                CheckboxListTile(
                  value: _halfDay,
                  onChanged: (v) => setState(() => _halfDay = v ?? false),
                  title: Text(context.l10n.text('Half Day'), style: TextStyle(fontWeight: FontWeight.w700)),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  activeColor: context.jf.brand,
                ),
                const SizedBox(height: 8),
                Text(context.l10n.text('Total Days'), style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                  decoration: BoxDecoration(color: context.jf.surface, borderRadius: BorderRadius.circular(10)),
                  child: Row(children: [
                    Icon(Icons.calendar_today, color: context.jf.textSecondary, size: 18),
                    const SizedBox(width: 12),
                    Expanded(child: Text(context.l10n.text(_halfDay ? '0.5 Days' : '$_totalDays Days'),
                      style: TextStyle(color: context.jf.textSecondary),
                    )),
                  ]),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text(context.l10n.text('Reason for Leave *'), style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
          const SizedBox(height: 10),
          TextField(
            controller: _reasonCtrl,
            minLines: 5,
            maxLines: 7,
            decoration: InputDecoration(hintText: context.l10n.text('Describe the reason')),
          ),
          const SizedBox(height: 20),
          Text(context.l10n.text('Proof (Optional)'), style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
          const SizedBox(height: 10),
          InkWell(
            onTap: _submitting ? null : _pickProof,
            borderRadius: BorderRadius.circular(10),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 14),
              decoration: BoxDecoration(color: context.jf.surface, borderRadius: BorderRadius.circular(10), border: Border.all(color: context.jf.divider)),
              child: Column(children: [
                Icon(
                  _proofFile == null ? Icons.upload_file_outlined : Icons.description_outlined,
                  size: 40,
                  color: _proofFile == null ? context.jf.textSecondary : context.jf.brand,
                ),
                const SizedBox(height: 10),
                Text(context.l10n.text(_proofFile?.name ?? 'Upload your documents'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(context.l10n.text(_proofFile == null ? 'Take or upload a proof photo' : 'Tap to change proof photo'),
                  style: TextStyle(fontSize: 11, color: context.jf.textSecondary),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 24),
          ElevatedButton(
            onPressed: _submitting ? null : _submit,
            child: _submitting
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                : Text(context.l10n.text('Submit Leave Request')),
          ),
        ],
      ),
    );
  }
}

class _DateField extends StatelessWidget {
  const _DateField({required this.text, this.onTap});
  final String text;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(color: context.jf.surface, borderRadius: BorderRadius.circular(10)),
        child: Row(children: [
          Icon(Icons.calendar_today, color: context.jf.textSecondary, size: 18),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: TextStyle(color: context.jf.textSecondary))),
        ]),
      ),
    );
  }
}

class _TypeChipData {
  final String value;
  final String label;
  const _TypeChipData(this.value, this.label);
}
