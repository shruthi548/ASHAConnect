import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../models/beneficiary_model.dart';
import '../../models/household_model.dart';
import '../../services/beneficiary_service.dart';
import '../../services/household_service.dart';
import '../../utils/date_helper.dart';
import '../../utils/validators.dart';
import '../../widgets/custom_text_field.dart';

/// Add or edit a beneficiary linked to a household. Saves straight to SQLite.
class BeneficiaryFormScreen extends StatefulWidget {
  const BeneficiaryFormScreen({
    super.key,
    this.householdId,
    this.existingBeneficiary,
  });

  final String? householdId;
  final BeneficiaryModel? existingBeneficiary;

  bool get isEditing => existingBeneficiary != null;

  @override
  State<BeneficiaryFormScreen> createState() => _BeneficiaryFormScreenState();
}

class _BeneficiaryFormScreenState extends State<BeneficiaryFormScreen> {
  final _formKey = GlobalKey<FormState>();

  String? _selectedHouseholdId;
  late String _selectedGender;
  late String _selectedCategory;
  DateTime? _dateOfBirth;

  late final TextEditingController _nameController;
  late final TextEditingController _ageController;
  late final TextEditingController _mobileController;
  late final TextEditingController _relationshipController;

  List<HouseholdModel> _households = [];
  bool _loadingHouseholds = true;
  bool _isSaving = false;

  static const List<String> _genders = ['Female', 'Male', 'Other'];

  @override
  void initState() {
    super.initState();
    final e = widget.existingBeneficiary;
    _selectedHouseholdId = e?.householdId ?? widget.householdId;
    _selectedGender = e?.gender.isNotEmpty == true ? e!.gender : 'Female';
    _selectedCategory =
        e?.category ?? BeneficiaryCategories.pregnantWoman;
    _dateOfBirth = e?.dateOfBirth != null ? DateTime.tryParse(e!.dateOfBirth!) : null;

    _nameController = TextEditingController(text: e?.fullName ?? '');
    _ageController = TextEditingController(text: e?.age?.toString() ?? '');
    _mobileController = TextEditingController(text: e?.mobileNumber ?? '');
    _relationshipController =
        TextEditingController(text: e?.relationshipToHead ?? '');

    _loadInitial();
  }

  void _loadInitial() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadHouseholds();
    });
  }

  Future<void> _loadHouseholds() async {
    final service = context.read<HouseholdService>();
    await service.loadHouseholds();
    if (!mounted) return;
    setState(() {
      _households = service.households;
      _loadingHouseholds = false;
    });
  }

  Future<void> _pickDob() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dateOfBirth ?? DateTime(1995, 1, 1),
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
    );
    if (picked == null || !mounted) return;
    final now = DateTime.now();
    var age = now.year - picked.year;
    if (now.month < picked.month ||
        (now.month == picked.month && now.day < picked.day)) {
      age--;
    }
    setState(() {
      _dateOfBirth = picked;
      _ageController.text = age.clamp(0, 125).toString();
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _ageController.dispose();
    _mobileController.dispose();
    _relationshipController.dispose();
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

    final parsedAge = _ageController.text.trim().isNotEmpty
        ? int.tryParse(_ageController.text.trim())
        : null;
    if (_dateOfBirth == null && parsedAge == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter either date of birth or age.')),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      final service = context.read<BeneficiaryService>();
      final dobStr = _dateOfBirth != null
          ? DateFormat('yyyy-MM-dd').format(_dateOfBirth!)
          : null;

      final BeneficiaryModel saved;
      if (widget.isEditing) {
        saved = await service.updateBeneficiary(
          widget.existingBeneficiary!,
          householdId: _selectedHouseholdId!,
          fullName: _nameController.text,
          dateOfBirth: dobStr,
          age: parsedAge,
          gender: _selectedGender,
          mobileNumber: _mobileController.text,
          relationshipToHead: _relationshipController.text,
          category: _selectedCategory,
        );
      } else {
        saved = await service.addBeneficiary(
          householdId: _selectedHouseholdId!,
          fullName: _nameController.text,
          dateOfBirth: dobStr,
          age: parsedAge,
          gender: _selectedGender,
          mobileNumber: _mobileController.text,
          relationshipToHead: _relationshipController.text,
          category: _selectedCategory,
        );
      }

      if (!mounted) return;
      // Refresh household beneficiary counts too.
      await context.read<HouseholdService>().loadHouseholds();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              widget.isEditing
                  ? 'Beneficiary updated locally • Pending sync'
                  : 'Beneficiary saved offline • Pending sync',
            ),
            backgroundColor: AppTheme.primaryTeal,
          ),
        );
      Navigator.of(context).pop<BeneficiaryModel>(saved);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not save beneficiary. Please try again.'),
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
        title: Text(widget.isEditing ? 'Edit Beneficiary' : 'Add Beneficiary'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_loadingHouseholds)
                  const LinearProgressIndicator()
                else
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
                    onChanged: (val) =>
                        setState(() => _selectedHouseholdId = val),
                    validator: (val) =>
                        val == null || val.isEmpty ? 'Select a household' : null,
                  ),
                const SizedBox(height: 14),
                CustomTextField(
                  label: 'Full name *',
                  controller: _nameController,
                  prefixIcon: Icons.person_outline,
                  textInputAction: TextInputAction.next,
                  validator: (v) =>
                      Validators.validateRequired(v, label: 'Full name'),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: _pickDob,
                        child: InputDecorator(
                          decoration: const InputDecoration(
                            labelText: 'Date of birth',
                            prefixIcon: Icon(Icons.cake_outlined),
                          ),
                          child: Text(
                            _dateOfBirth == null
                                ? 'Pick date'
                                : DateHelper.formatDate(
                                    _dateOfBirth!.toIso8601String(),
                                  ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: CustomTextField(
                        label: 'Age (yrs)',
                        controller: _ageController,
                        keyboardType: TextInputType.number,
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) return null;
                          final n = int.tryParse(v.trim());
                          if (n == null || n < 0 || n > 125) {
                            return '0-125';
                          }
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  initialValue: _selectedGender,
                  decoration: const InputDecoration(
                    labelText: 'Gender *',
                    prefixIcon: Icon(Icons.wc_outlined),
                  ),
                  items: _genders
                      .map((g) => DropdownMenuItem(value: g, child: Text(g)))
                      .toList(),
                  onChanged: (val) {
                    if (val != null) setState(() => _selectedGender = val);
                  },
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  initialValue: _selectedCategory,
                  decoration: const InputDecoration(
                    labelText: 'Beneficiary category *',
                    prefixIcon: Icon(Icons.category_outlined),
                  ),
                  items: BeneficiaryCategories.all
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (val) {
                    if (val != null) setState(() => _selectedCategory = val);
                  },
                ),
                const SizedBox(height: 14),
                CustomTextField(
                  label: 'Relationship to household head *',
                  controller: _relationshipController,
                  prefixIcon: Icons.family_restroom_outlined,
                  hintText: 'e.g. Self, Spouse, Daughter, Child, Parent',
                  validator: (v) =>
                      Validators.validateRequired(v, label: 'Relationship'),
                ),
                const SizedBox(height: 14),
                CustomTextField(
                  label: 'Mobile number (optional)',
                  controller: _mobileController,
                  prefixIcon: Icons.phone_outlined,
                  keyboardType: TextInputType.phone,
                  validator: Validators.validateOptionalPhone,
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
                            : 'Save Beneficiary'),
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
