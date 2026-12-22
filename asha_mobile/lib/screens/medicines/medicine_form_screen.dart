import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../models/beneficiary_model.dart';
import '../../models/medicine_record_model.dart';
import '../../services/beneficiary_service.dart';
import '../../services/medicine_service.dart';
import '../../utils/date_helper.dart';
import '../../utils/validators.dart';
import '../../widgets/custom_text_field.dart';

/// Records ONLY medicines or vaccines that were actually given and verified.
class MedicineFormScreen extends StatefulWidget {
  const MedicineFormScreen({
    super.key,
    this.beneficiaryId,
    this.existingRecord,
  });

  final String? beneficiaryId;
  final MedicineRecordModel? existingRecord;

  bool get isEditing => existingRecord != null;

  @override
  State<MedicineFormScreen> createState() => _MedicineFormScreenState();
}

class _MedicineFormScreenState extends State<MedicineFormScreen> {
  final _formKey = GlobalKey<FormState>();

  String? _selectedBeneficiaryId;
  late String _itemType;
  late DateTime _dateGiven;
  DateTime? _nextFollowUpDate;
  bool _verifiedGiven = false;

  final _itemNameController = TextEditingController();
  final _quantityController = TextEditingController();
  final _remarksController = TextEditingController();

  List<BeneficiaryModel> _beneficiaries = [];
  bool _loadingBeneficiaries = true;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existingRecord;
    _selectedBeneficiaryId = e?.beneficiaryId ?? widget.beneficiaryId;
    _itemType = e?.itemType ?? 'medicine';
    _dateGiven = DateTime.tryParse(e?.dateGiven ?? '') ?? DateTime.now();
    _nextFollowUpDate = e?.nextFollowUpDate != null
        ? DateTime.tryParse(e!.nextFollowUpDate!)
        : null;
    _itemNameController.text = e?.itemName ?? '';
    _quantityController.text = e?.quantity ?? '';
    _remarksController.text = e?.remarks ?? '';
    _verifiedGiven = widget.isEditing;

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
    _itemNameController.dispose();
    _quantityController.dispose();
    _remarksController.dispose();
    super.dispose();
  }

  Future<void> _pickDateGiven() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dateGiven,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (picked != null && mounted) {
      setState(() => _dateGiven = picked);
    }
  }

  Future<void> _pickNextDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate:
          _nextFollowUpDate ?? DateTime.now().add(const Duration(days: 30)),
      firstDate: DateTime.now().subtract(const Duration(days: 30)),
      lastDate: DateTime.now().add(const Duration(days: 730)),
    );
    if (picked != null && mounted) {
      setState(() => _nextFollowUpDate = picked);
    }
  }

  Future<void> _save() async {
    if (_isSaving || !_formKey.currentState!.validate()) return;
    if (_selectedBeneficiaryId == null || _selectedBeneficiaryId!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a beneficiary.')),
      );
      return;
    }
    if (!_verifiedGiven) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Please confirm this item was actually given/administered and verified.',
          ),
        ),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      final service = context.read<MedicineService>();
      final dateStr = DateFormat('yyyy-MM-dd').format(_dateGiven);
      final nextStr = _nextFollowUpDate != null
          ? DateFormat('yyyy-MM-dd').format(_nextFollowUpDate!)
          : null;

      final MedicineRecordModel saved;
      if (widget.isEditing) {
        saved = await service.updateRecord(
          widget.existingRecord!,
          itemName: _itemNameController.text,
          itemType: _itemType,
          quantity: _quantityController.text,
          dateGiven: dateStr,
          nextFollowUpDate: nextStr,
          remarks: _remarksController.text,
        );
      } else {
        saved = await service.addRecord(
          beneficiaryId: _selectedBeneficiaryId!,
          itemName: _itemNameController.text,
          itemType: _itemType,
          quantity: _quantityController.text,
          dateGiven: dateStr,
          nextFollowUpDate: nextStr,
          remarks: _remarksController.text,
        );
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              widget.isEditing
                  ? 'Record updated locally • Pending sync'
                  : 'Record saved offline • Pending sync',
            ),
            backgroundColor: AppTheme.primaryTeal,
          ),
        );
      Navigator.of(context).pop<MedicineRecordModel>(saved);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not save record. Please try again.'),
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
        title: Text(
          widget.isEditing
              ? 'Edit Medicine / Vaccine'
              : 'Add Medicine / Vaccine',
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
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
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(
                      value: 'medicine',
                      label: Text('Medicine'),
                      icon: Icon(Icons.medication_outlined),
                    ),
                    ButtonSegment(
                      value: 'vaccine',
                      label: Text('Vaccine'),
                      icon: Icon(Icons.vaccines_outlined),
                    ),
                  ],
                  selected: {_itemType},
                  onSelectionChanged: (selection) {
                    setState(() => _itemType = selection.first);
                  },
                ),
                const SizedBox(height: 14),
                CustomTextField(
                  label: _itemType == 'vaccine'
                      ? 'Vaccine name *'
                      : 'Medicine name *',
                  controller: _itemNameController,
                  prefixIcon: _itemType == 'vaccine'
                      ? Icons.vaccines_outlined
                      : Icons.medication_outlined,
                  validator: (v) => Validators.validateRequired(
                    v,
                    label: _itemType == 'vaccine'
                        ? 'Vaccine name'
                        : 'Medicine name',
                  ),
                ),
                const SizedBox(height: 14),
                CustomTextField(
                  label: 'Quantity / Dose *',
                  controller: _quantityController,
                  prefixIcon: Icons.numbers_outlined,
                  hintText: 'e.g. 10 tablets, 1 dose',
                  validator: (v) =>
                      Validators.validateRequired(v, label: 'Quantity'),
                ),
                const SizedBox(height: 14),
                InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: _pickDateGiven,
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Date given *',
                      prefixIcon: Icon(Icons.calendar_today_outlined),
                    ),
                    child:
                        Text(DateHelper.formatDate(_dateGiven.toIso8601String())),
                  ),
                ),
                const SizedBox(height: 14),
                InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: _pickNextDate,
                  child: InputDecorator(
                    decoration: InputDecoration(
                      labelText: 'Next follow-up date (optional)',
                      prefixIcon: const Icon(Icons.event_repeat_outlined),
                      suffixIcon: _nextFollowUpDate != null
                          ? IconButton(
                              tooltip: 'Clear date',
                              icon: const Icon(Icons.close),
                              onPressed: () =>
                                  setState(() => _nextFollowUpDate = null),
                            )
                          : null,
                    ),
                    child: Text(
                      _nextFollowUpDate == null
                          ? 'Not set'
                          : DateHelper.formatDate(
                              _nextFollowUpDate!.toIso8601String(),
                            ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                CustomTextField(
                  label: 'Remarks',
                  controller: _remarksController,
                  prefixIcon: Icons.notes_outlined,
                  maxLines: 3,
                ),
                const SizedBox(height: 12),
                Card(
                  color: AppTheme.infoBg,
                  child: CheckboxListTile(
                    value: _verifiedGiven,
                    onChanged: (val) =>
                        setState(() => _verifiedGiven = val ?? false),
                    controlAffinity: ListTileControlAffinity.leading,
                    title: const Text(
                      'I confirm this activity was actually performed or verified.',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.infoBlue,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 22),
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
                        : (widget.isEditing ? 'Save Changes' : 'Save Record'),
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
