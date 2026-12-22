import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../models/household_model.dart';
import '../../services/household_service.dart';
import '../../utils/validators.dart';
import '../../widgets/custom_text_field.dart';

/// Screen to add a new household or edit an existing one.
/// Every save writes straight to SQLite and adds a pending sync queue entry.
class HouseholdFormScreen extends StatefulWidget {
  const HouseholdFormScreen({
    super.key,
    this.existingHousehold,
    this.defaultWard = '',
    this.defaultLocalBody = '',
    this.ashaWorkerId,
  });

  final HouseholdModel? existingHousehold;
  final String defaultWard;
  final String defaultLocalBody;
  final String? ashaWorkerId;

  bool get isEditing => existingHousehold != null;

  @override
  State<HouseholdFormScreen> createState() => _HouseholdFormScreenState();
}

class _HouseholdFormScreenState extends State<HouseholdFormScreen> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _headNameController;
  late final TextEditingController _contactController;
  late final TextEditingController _addressController;
  late final TextEditingController _wardController;
  late final TextEditingController _localBodyController;
  late final TextEditingController _membersController;

  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final h = widget.existingHousehold;
    _headNameController = TextEditingController(text: h?.headName ?? '');
    _contactController = TextEditingController(text: h?.contactNumber ?? '');
    _addressController = TextEditingController(text: h?.address ?? '');
    _wardController = TextEditingController(
      text: h?.ward ?? widget.defaultWard,
    );
    _localBodyController = TextEditingController(
      text: h?.localBody ?? widget.defaultLocalBody,
    );
    _membersController = TextEditingController(
      text: h != null ? h.familyMembersCount.toString() : '1',
    );
  }

  @override
  void dispose() {
    _headNameController.dispose();
    _contactController.dispose();
    _addressController.dispose();
    _wardController.dispose();
    _localBodyController.dispose();
    _membersController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_isSaving || !_formKey.currentState!.validate()) return;

    setState(() => _isSaving = true);
    try {
      final service = context.read<HouseholdService>();
      final membersCount = int.parse(_membersController.text.trim());

      final HouseholdModel saved;
      if (widget.isEditing) {
        saved = await service.updateHousehold(
          widget.existingHousehold!,
          headName: _headNameController.text,
          contactNumber: _contactController.text,
          address: _addressController.text,
          ward: _wardController.text,
          localBody: _localBodyController.text,
          familyMembersCount: membersCount,
        );
      } else {
        saved = await service.addHousehold(
          headName: _headNameController.text,
          contactNumber: _contactController.text,
          address: _addressController.text,
          ward: _wardController.text,
          localBody: _localBodyController.text,
          familyMembersCount: membersCount,
          ashaWorkerId: widget.ashaWorkerId,
        );
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              widget.isEditing
                  ? 'Household updated locally • Pending sync'
                  : 'Household saved offline • Pending sync',
            ),
            backgroundColor: AppTheme.primaryTeal,
          ),
        );
      Navigator.of(context).pop<HouseholdModel>(saved);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Could not save household. Please try again.'),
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
        title: Text(widget.isEditing ? 'Edit Household' : 'Add Household'),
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
                    color: AppTheme.infoBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppTheme.infoBlue.withValues(alpha: 0.25),
                    ),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.offline_pin_outlined,
                          color: AppTheme.infoBlue, size: 20),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Works offline. This record will be saved on your phone immediately and queued for sync.',
                          style: TextStyle(
                            color: AppTheme.infoBlue,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                CustomTextField(
                  label: 'Head of household *',
                  controller: _headNameController,
                  prefixIcon: Icons.person_outline,
                  textInputAction: TextInputAction.next,
                  validator: (v) => Validators.validateRequired(
                    v,
                    label: 'Head of household',
                  ),
                ),
                const SizedBox(height: 14),
                CustomTextField(
                  label: 'Contact number (optional)',
                  controller: _contactController,
                  prefixIcon: Icons.phone_outlined,
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.next,
                  helperText: '10-digit mobile number if available',
                  validator: Validators.validateOptionalPhone,
                ),
                const SizedBox(height: 14),
                CustomTextField(
                  label: 'House name / Address *',
                  controller: _addressController,
                  prefixIcon: Icons.home_outlined,
                  maxLines: 3,
                  textInputAction: TextInputAction.next,
                  validator: (v) => Validators.validateRequired(
                    v,
                    label: 'Address',
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: CustomTextField(
                        label: 'Ward *',
                        controller: _wardController,
                        prefixIcon: Icons.map_outlined,
                        textInputAction: TextInputAction.next,
                        validator: (v) => Validators.validateRequired(
                          v,
                          label: 'Ward',
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: CustomTextField(
                        label: 'Members *',
                        controller: _membersController,
                        prefixIcon: Icons.groups_outlined,
                        keyboardType: TextInputType.number,
                        textInputAction: TextInputAction.next,
                        validator: (v) => Validators.validatePositiveInt(
                          v,
                          label: 'Members count',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                CustomTextField(
                  label: 'Local body / Panchayat / Municipality *',
                  controller: _localBodyController,
                  prefixIcon: Icons.location_city_outlined,
                  textInputAction: TextInputAction.done,
                  validator: (v) => Validators.validateRequired(
                    v,
                    label: 'Local body',
                  ),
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
                            : 'Save Household'),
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
