import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../models/beneficiary_model.dart';
import '../../models/household_model.dart';
import '../../models/visit_log_model.dart';
import '../../services/beneficiary_service.dart';
import '../../services/household_service.dart';
import '../../services/visit_service.dart';
import '../../utils/date_helper.dart';
import '../../utils/validators.dart';
import '../../widgets/custom_text_field.dart';

/// Add or edit an ASHA household visit and optional follow-up reminder.
class VisitFormScreen extends StatefulWidget {
  const VisitFormScreen({
    super.key,
    this.householdId,
    this.beneficiaryId,
    this.existingVisit,
  });

  final String? householdId;
  final String? beneficiaryId;
  final VisitLogModel? existingVisit;

  bool get isEditing => existingVisit != null;

  @override
  State<VisitFormScreen> createState() => _VisitFormScreenState();
}

class _VisitFormScreenState extends State<VisitFormScreen> {
  final _formKey = GlobalKey<FormState>();

  String? _selectedHouseholdId;
  String? _selectedBeneficiaryId;
  late DateTime _visitDate;
  bool _followUpRequired = false;
  DateTime? _followUpDate;
  bool _followUpCompleted = false;

  final _observationsController = TextEditingController();

  List<HouseholdModel> _households = [];
  List<BeneficiaryModel> _beneficiaries = [];
  bool _loadingLookups = true;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final v = widget.existingVisit;
    _selectedHouseholdId = v?.householdId ?? widget.householdId;
    _selectedBeneficiaryId = v?.beneficiaryId ?? widget.beneficiaryId;
    _visitDate = DateTime.tryParse(v?.visitDate ?? '') ?? DateTime.now();
    _followUpRequired = v?.followUpRequired ?? false;
    _followUpDate = v?.followUpDate != null
        ? DateTime.tryParse(v!.followUpDate!)
        : null;
    _followUpCompleted = v?.followUpCompleted ?? false;
    _observationsController.text = v?.observations ?? '';

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadLookups();
    });
  }

  Future<void> _loadLookups() async {
    final hhService = context.read<HouseholdService>();
    final benService = context.read<BeneficiaryService>();
    await hhService.loadHouseholds();
    List<BeneficiaryModel> bens = [];
    if (_selectedHouseholdId != null && _selectedHouseholdId!.isNotEmpty) {
      bens = await benService.getByHousehold(_selectedHouseholdId!);
    }
    if (!mounted) return;
    setState(() {
      _households = hhService.households;
      _beneficiaries = bens;
      _loadingLookups = false;
    });
  }

  Future<void> _onHouseholdChanged(String? id) async {
    setState(() {
      _selectedHouseholdId = id;
      _selectedBeneficiaryId = null;
      _beneficiaries = [];
    });
    if (id == null || id.isEmpty) return;
    final bens = await context.read<BeneficiaryService>().getByHousehold(id);
    if (!mounted) return;
    setState(() => _beneficiaries = bens);
  }

  Future<void> _pickVisitDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _visitDate,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 7)),
    );
    if (picked != null && mounted) {
      setState(() => _visitDate = picked);
    }
  }

  Future<void> _pickFollowUpDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate:
          _followUpDate ?? DateTime.now().add(const Duration(days: 7)),
      firstDate: DateTime.now().subtract(const Duration(days: 30)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null && mounted) {
      setState(() => _followUpDate = picked);
    }
  }

  @override
  void dispose() {
    _observationsController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_isSaving || !_formKey.currentState!.validate()) return;
    if (_selectedHouseholdId == null || _selectedHouseholdId!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a household.')),
      );
      return;
    }
    if (_followUpRequired && _followUpDate == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a follow-up date.')),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      final service = context.read<VisitService>();
      final visitDateStr = DateFormat('yyyy-MM-dd').format(_visitDate);
      final followUpStr = _followUpDate != null
          ? DateFormat('yyyy-MM-dd').format(_followUpDate!)
          : null;

      final VisitLogModel saved;
      if (widget.isEditing) {
        saved = await service.updateVisit(
          widget.existingVisit!,
          householdId: _selectedHouseholdId!,
          beneficiaryId: _selectedBeneficiaryId,
          visitDate: visitDateStr,
          observations: _observationsController.text,
          followUpRequired: _followUpRequired,
          followUpDate: followUpStr,
          followUpCompleted: _followUpCompleted,
        );
      } else {
        saved = await service.addVisit(
          householdId: _selectedHouseholdId!,
          beneficiaryId: _selectedBeneficiaryId,
          visitDate: visitDateStr,
          observations: _observationsController.text,
          followUpRequired: _followUpRequired,
          followUpDate: followUpStr,
        );
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              widget.isEditing
                  ? 'Visit updated locally • Pending sync'
                  : 'Visit saved offline • Pending sync',
            ),
            backgroundColor: AppTheme.primaryTeal,
          ),
        );
      Navigator.of(context).pop<VisitLogModel>(saved);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not save visit. Please try again.'),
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
        title: Text(widget.isEditing ? 'Edit Visit' : 'Record Visit'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_loadingLookups)
                  const LinearProgressIndicator()
                else ...[
                  DropdownButtonFormField<String>(
                    initialValue: _households.any(
                      (h) => h.id == _selectedHouseholdId,
                    )
                        ? _selectedHouseholdId
                        : null,
                    decoration: const InputDecoration(
                      labelText: 'Household *',
                      prefixIcon: Icon(Icons.home_outlined),
                    ),
                    items: _households
                        .map(
                          (h) => DropdownMenuItem<String>(
                            value: h.id,
                            child: Text(
                              '${h.headName} (Ward ${h.ward})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: _onHouseholdChanged,
                    validator: (val) =>
                        val == null || val.isEmpty ? 'Select a household' : null,
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String?>(
                    initialValue: _beneficiaries.any(
                      (b) => b.id == _selectedBeneficiaryId,
                    )
                        ? _selectedBeneficiaryId
                        : null,
                    decoration: const InputDecoration(
                      labelText: 'Beneficiary (optional)',
                      prefixIcon: Icon(Icons.person_outline),
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('General household visit'),
                      ),
                      ..._beneficiaries.map(
                        (b) => DropdownMenuItem<String?>(
                          value: b.id,
                          child: Text(
                            '${b.fullName} (${b.category})',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                    onChanged: (val) =>
                        setState(() => _selectedBeneficiaryId = val),
                  ),
                ],
                const SizedBox(height: 14),
                InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: _pickVisitDate,
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Visit date *',
                      prefixIcon: Icon(Icons.event_outlined),
                    ),
                    child:
                        Text(DateHelper.formatDate(_visitDate.toIso8601String())),
                  ),
                ),
                const SizedBox(height: 14),
                CustomTextField(
                  label: 'Visit observations *',
                  controller: _observationsController,
                  prefixIcon: Icons.notes_outlined,
                  maxLines: 4,
                  hintText: 'Note home visit discussions and observations...',
                  validator: (v) =>
                      Validators.validateRequired(v, label: 'Observations'),
                ),
                const SizedBox(height: 14),
                Card(
                  child: SwitchListTile(
                    title: const Text(
                      'Follow-up required',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: const Text(
                      'Pending follow-ups appear on the dashboard',
                    ),
                    value: _followUpRequired,
                    onChanged: (val) => setState(() {
                      _followUpRequired = val;
                      if (val && _followUpDate == null) {
                        _followUpDate =
                            DateTime.now().add(const Duration(days: 7));
                      }
                    }),
                  ),
                ),
                if (_followUpRequired) ...[
                  const SizedBox(height: 12),
                  InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: _pickFollowUpDate,
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'Follow-up date *',
                        prefixIcon: Icon(Icons.event_repeat_outlined),
                      ),
                      child: Text(
                        _followUpDate == null
                            ? 'Select date'
                            : DateHelper.formatDate(
                                _followUpDate!.toIso8601String(),
                              ),
                      ),
                    ),
                  ),
                  if (widget.isEditing) ...[
                    const SizedBox(height: 8),
                    CheckboxListTile(
                      value: _followUpCompleted,
                      onChanged: (val) =>
                          setState(() => _followUpCompleted = val ?? false),
                      title: const Text('Mark follow-up as completed'),
                      controlAffinity: ListTileControlAffinity.leading,
                    ),
                  ],
                ],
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
                        : (widget.isEditing ? 'Save Changes' : 'Save Visit'),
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
