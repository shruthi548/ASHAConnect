import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../models/beneficiary_model.dart';
import '../../models/health_record_model.dart';
import '../../services/beneficiary_service.dart';
import '../../services/health_record_service.dart';
import '../../utils/date_helper.dart';
import '../../widgets/custom_text_field.dart';

/// Add or edit an observational health record linked to a beneficiary.
/// NOTE: Does not provide medical diagnosis or medicine prescriptions.
class HealthRecordFormScreen extends StatefulWidget {
  const HealthRecordFormScreen({
    super.key,
    this.beneficiaryId,
    this.existingRecord,
  });

  final String? beneficiaryId;
  final HealthRecordModel? existingRecord;

  bool get isEditing => existingRecord != null;

  @override
  State<HealthRecordFormScreen> createState() => _HealthRecordFormScreenState();
}

class _HealthRecordFormScreenState extends State<HealthRecordFormScreen> {
  final _formKey = GlobalKey<FormState>();

  String? _selectedBeneficiaryId;
  late String _selectedType;
  late String _selectedFollowUpStatus;
  late DateTime _recordDate;

  final _systolicController = TextEditingController();
  final _diastolicController = TextEditingController();
  final _bloodSugarController = TextEditingController();
  final _weightController = TextEditingController();
  final _summaryController = TextEditingController();
  final _remarksController = TextEditingController();

  List<BeneficiaryModel> _beneficiaries = [];
  bool _loadingBeneficiaries = true;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingRecord;
    _selectedBeneficiaryId = existing?.beneficiaryId ?? widget.beneficiaryId;
    _selectedType = existing?.recordType ?? HealthRecordTypes.generalCheckup;
    _selectedFollowUpStatus =
        existing?.followUpStatus ?? FollowUpStatuses.noFollowUp;
    _recordDate = DateTime.tryParse(existing?.recordDate ?? '') ?? DateTime.now();

    if (existing != null) {
      _systolicController.text =
          existing.details['bp_systolic']?.toString() ?? '';
      _diastolicController.text =
          existing.details['bp_diastolic']?.toString() ?? '';
      _bloodSugarController.text =
          existing.details['blood_sugar']?.toString() ?? '';
      _weightController.text = existing.details['weight_kg']?.toString() ?? '';
      _summaryController.text = existing.details['summary']?.toString() ?? '';
      _remarksController.text = existing.remarks;
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadBeneficiaries();
    });
  }

  Future<void> _loadBeneficiaries() async {
    final service = context.read<BeneficiaryService>();
    await service.loadBeneficiaries();
    if (!mounted) return;
    setState(() {
      _beneficiaries = service.beneficiaries;
      _loadingBeneficiaries = false;
    });
  }

  @override
  void dispose() {
    _systolicController.dispose();
    _diastolicController.dispose();
    _bloodSugarController.dispose();
    _weightController.dispose();
    _summaryController.dispose();
    _remarksController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _recordDate,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (picked != null && mounted) {
      setState(() => _recordDate = picked);
    }
  }

  Map<String, dynamic> _buildDetails() {
    final details = <String, dynamic>{};
    if (_systolicController.text.trim().isNotEmpty) {
      details['bp_systolic'] = _systolicController.text.trim();
    }
    if (_diastolicController.text.trim().isNotEmpty) {
      details['bp_diastolic'] = _diastolicController.text.trim();
    }
    if (_bloodSugarController.text.trim().isNotEmpty) {
      details['blood_sugar'] = _bloodSugarController.text.trim();
    }
    if (_weightController.text.trim().isNotEmpty) {
      details['weight_kg'] = _weightController.text.trim();
    }
    if (_summaryController.text.trim().isNotEmpty) {
      details['summary'] = _summaryController.text.trim();
    }
    return details;
  }

  Future<void> _save() async {
    if (_isSaving || !_formKey.currentState!.validate()) return;
    if (_selectedBeneficiaryId == null || _selectedBeneficiaryId!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a beneficiary.')),
      );
      return;
    }

    final details = _buildDetails();
    if (details.isEmpty && _remarksController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter at least one measurement, summary, or remark.'),
        ),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      final service = context.read<HealthRecordService>();
      final dateStr = DateFormat('yyyy-MM-dd').format(_recordDate);

      final HealthRecordModel saved;
      if (widget.isEditing) {
        saved = await service.updateRecord(
          widget.existingRecord!,
          recordType: _selectedType,
          recordDate: dateStr,
          details: details,
          remarks: _remarksController.text,
          followUpStatus: _selectedFollowUpStatus,
        );
      } else {
        saved = await service.addRecord(
          beneficiaryId: _selectedBeneficiaryId!,
          recordType: _selectedType,
          recordDate: dateStr,
          details: details,
          remarks: _remarksController.text,
          followUpStatus: _selectedFollowUpStatus,
        );
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              widget.isEditing
                  ? 'Health record updated locally • Pending sync'
                  : 'Health record saved offline • Pending sync',
            ),
            backgroundColor: AppTheme.primaryTeal,
          ),
        );
      Navigator.of(context).pop<HealthRecordModel>(saved);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not save health record. Please try again.'),
          backgroundColor: AppTheme.failedRed,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isEditing ? 'Edit Health Record' : 'Add Health Record'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.pendingBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.info_outline,
                          color: AppTheme.pendingAmber, size: 20),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Record observed measurements and checkup notes only. Do not enter medical diagnoses or prescriptions.',
                          style: TextStyle(
                            color: AppTheme.pendingAmber,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                if (_loadingBeneficiaries)
                  const LinearProgressIndicator()
                else
                  DropdownButtonFormField<String>(
                    initialValue: _beneficiaries.any(
                      (b) => b.id == _selectedBeneficiaryId,
                    )
                        ? _selectedBeneficiaryId
                        : null,
                    decoration: const InputDecoration(
                      labelText: 'Beneficiary *',
                      prefixIcon: Icon(Icons.person_outline),
                    ),
                    items: _beneficiaries
                        .map(
                          (b) => DropdownMenuItem<String>(
                            value: b.id,
                            child: Text(
                              '${b.fullName} (${b.category})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: widget.isEditing
                        ? null
                        : (val) => setState(() => _selectedBeneficiaryId = val),
                    validator: (val) =>
                        val == null || val.isEmpty ? 'Select a beneficiary' : null,
                  ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  initialValue: _selectedType,
                  decoration: const InputDecoration(
                    labelText: 'Record type *',
                    prefixIcon: Icon(Icons.monitor_heart_outlined),
                  ),
                  items: HealthRecordTypes.all
                      .map(
                        (type) => DropdownMenuItem<String>(
                          value: type,
                          child: Text(type),
                        ),
                      )
                      .toList(),
                  onChanged: (val) {
                    if (val != null) setState(() => _selectedType = val);
                  },
                ),
                const SizedBox(height: 14),
                InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: _pickDate,
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Record date *',
                      prefixIcon: Icon(Icons.calendar_today_outlined),
                    ),
                    child: Text(DateHelper.formatDate(_recordDate.toIso8601String())),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Measurements (optional)',
                  style: Theme.of(context)
                      .textTheme
                      .titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: CustomTextField(
                        label: 'BP Systolic (mmHg)',
                        controller: _systolicController,
                        keyboardType: TextInputType.number,
                        hintText: 'e.g. 120',
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: CustomTextField(
                        label: 'BP Diastolic (mmHg)',
                        controller: _diastolicController,
                        keyboardType: TextInputType.number,
                        hintText: 'e.g. 80',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: CustomTextField(
                        label: 'Blood sugar (mg/dL)',
                        controller: _bloodSugarController,
                        keyboardType: TextInputType.number,
                        hintText: 'e.g. 110',
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: CustomTextField(
                        label: 'Weight (kg)',
                        controller: _weightController,
                        keyboardType:
                            const TextInputType.numberWithOptions(decimal: true),
                        hintText: 'e.g. 58.5',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                CustomTextField(
                  label: 'Recorded checkup information',
                  controller: _summaryController,
                  prefixIcon: Icons.assignment_outlined,
                  maxLines: 2,
                  hintText: 'Pregnancy checkup, child growth, vaccination note...',
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  initialValue: _selectedFollowUpStatus,
                  decoration: const InputDecoration(
                    labelText: 'Follow-up status',
                    prefixIcon: Icon(Icons.flag_outlined),
                  ),
                  items: FollowUpStatuses.all
                      .map(
                        (s) => DropdownMenuItem<String>(
                          value: s,
                          child: Text(s),
                        ),
                      )
                      .toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _selectedFollowUpStatus = val);
                    }
                  },
                ),
                const SizedBox(height: 14),
                CustomTextField(
                  label: 'Remarks',
                  controller: _remarksController,
                  prefixIcon: Icons.notes_outlined,
                  maxLines: 3,
                  validator: (v) {
                    if (v != null && v.length > 500) {
                      return 'Keep remarks under 500 characters';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: _isSaving ? null : _save,
                  icon: _isSaving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.save_outlined),
                  label: Text(
                    _isSaving
                        ? 'Saving...'
                        : (widget.isEditing
                            ? 'Save Changes'
                            : 'Save Health Record'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
