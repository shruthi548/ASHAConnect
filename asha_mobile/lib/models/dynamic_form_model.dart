import 'dart:convert';

import 'sync_status.dart';

/// Describes a single field inside an admin-published dynamic form.
/// Supported types: text, number, date, dropdown, radio, checkbox, yes_no, multiline.
class FormFieldDefinition {
  final String key;
  final String label;
  final String type;
  final bool required;
  final List<String> options;
  final String? placeholder;

  const FormFieldDefinition({
    required this.key,
    required this.label,
    required this.type,
    this.required = false,
    this.options = const [],
    this.placeholder,
  });

  factory FormFieldDefinition.fromJson(Map<String, dynamic> json) {
    final rawOptions = json['options'];
    final options = rawOptions is List
        ? rawOptions.map((item) => item.toString()).toList()
        : <String>[];

    return FormFieldDefinition(
      key: (json['key'] ?? json['name'] ?? '').toString(),
      label: (json['label'] ?? '').toString(),
      type: (json['type'] ?? 'text').toString(),
      required: json['required'] == true,
      options: options,
      placeholder: json['placeholder']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'key': key,
      'label': label,
      'type': type,
      'required': required,
      'options': options,
      'placeholder': placeholder,
    };
  }
}

/// Represents a downloaded dynamic form definition cached in SQLite.
class DynamicFormModel {
  final String id;
  final String title;
  final String description;
  final String version;
  final String category;
  final List<FormFieldDefinition> fields;
  final String? publishedAt;
  final String createdAt;
  final String updatedAt;
  final bool isSynced;
  final SyncStatus syncStatus;
  final String? deletedAt;

  const DynamicFormModel({
    required this.id,
    required this.title,
    this.description = '',
    this.version = '1.0',
    this.category = 'General',
    required this.fields,
    this.publishedAt,
    required this.createdAt,
    required this.updatedAt,
    this.isSynced = true,
    this.syncStatus = SyncStatus.synced,
    this.deletedAt,
  });

  factory DynamicFormModel.fromMap(Map<String, dynamic> map) {
    final rawSchema = map['schema_json'] as String? ?? '[]';
    final decoded = jsonDecode(rawSchema);
    final fieldList = decoded is List
        ? decoded
            .whereType<Map<String, dynamic>>()
            .map(FormFieldDefinition.fromJson)
            .toList()
        : <FormFieldDefinition>[];

    return DynamicFormModel(
      id: map['id'] as String,
      title: map['title'] as String? ?? '',
      description: map['description'] as String? ?? '',
      version: map['version'] as String? ?? '1.0',
      category: map['category'] as String? ?? 'General',
      fields: fieldList,
      publishedAt: map['published_at'] as String?,
      createdAt: map['created_at'] as String? ?? '',
      updatedAt: map['updated_at'] as String? ?? '',
      isSynced: (map['is_synced'] as int? ?? 1) == 1,
      syncStatus: SyncStatus.fromString(map['sync_status'] as String?),
      deletedAt: map['deleted_at'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'description': description,
      'version': version,
      'category': category,
      'schema_json': jsonEncode(fields.map((f) => f.toJson()).toList()),
      'published_at': publishedAt,
      'created_at': createdAt,
      'updated_at': updatedAt,
      'is_synced': isSynced ? 1 : 0,
      'sync_status': syncStatus.dbValue,
      'deleted_at': deletedAt,
    };
  }
}
