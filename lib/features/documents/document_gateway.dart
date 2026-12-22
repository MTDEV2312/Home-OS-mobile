import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// User-facing error raised by document operations.
class DocumentFailure implements Exception {
  const DocumentFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Persisted document categories matching HomeOS web (`household_documents`).
enum DocumentCategory {
  receipt('RECEIPT', 'Financieros'),
  warranty('WARRANTY', 'Garantías'),
  contract('CONTRACT', 'Legales'),
  identity('IDENTITY', 'Identificación'),
  other('OTHER', 'Otros');

  const DocumentCategory(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static DocumentCategory fromDb(String? raw) {
    final normalized = raw?.trim().toUpperCase();
    for (final value in DocumentCategory.values) {
      if (value.dbValue == normalized) return value;
    }
    return DocumentCategory.other;
  }
}

/// Domain model for a row in `household_documents`.
class DocumentModel {
  const DocumentModel({
    required this.id,
    required this.householdId,
    required this.title,
    required this.category,
    required this.fileUrl,
    required this.fileKey,
    this.relatedType,
    this.relatedId,
    this.createdBy,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String householdId;
  final String title;
  final DocumentCategory category;
  final String fileUrl;
  final String fileKey;
  final String? relatedType;
  final String? relatedId;
  final String? createdBy;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  /// Uppercase file extension label derived from [fileKey] or [fileUrl].
  String get fileExtensionLabel {
    final raw = fileKey.isNotEmpty ? fileKey : fileUrl;
    final withoutQuery = raw.split('?').first;
    final dotIndex = withoutQuery.lastIndexOf('.');
    if (dotIndex < 0 || dotIndex == withoutQuery.length - 1) return 'DOC';
    final ext = withoutQuery.substring(dotIndex + 1).trim();
    if (ext.isEmpty || ext.length > 5) return 'DOC';
    if (!RegExp(r'^[a-zA-Z0-9]+$').hasMatch(ext)) return 'DOC';
    return ext.toUpperCase();
  }
}

/// File payload returned by [DocumentFilePicker].
class PickedDocumentFile {
  const PickedDocumentFile({
    required this.name,
    required this.bytes,
    this.contentType,
  });

  final String name;
  final Uint8List bytes;
  final String? contentType;

  /// Filename stem without directory prefixes or trailing extension.
  String get baseNameWithoutExtension {
    final trimmed = name.trim();
    final slashIndex = trimmed.lastIndexOf(RegExp(r'[/\\]'));
    final base = slashIndex >= 0 ? trimmed.substring(slashIndex + 1) : trimmed;
    final dotIndex = base.lastIndexOf('.');
    if (dotIndex > 0) {
      return base.substring(0, dotIndex);
    }
    return base;
  }
}

/// Injectable port for selecting a local document file.
abstract interface class DocumentFilePicker {
  Future<PickedDocumentFile?> pickDocument();
}

/// Default [DocumentFilePicker] backed by `package:file_picker`.
class FilePickerDocumentFilePicker implements DocumentFilePicker {
  const FilePickerDocumentFilePicker();

  @override
  Future<PickedDocumentFile?> pickDocument() async {
    final files = await FilePicker.pickFiles();
    if (files.isEmpty) return null;

    final file = files.first;
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) {
      throw const DocumentFailure('No se pudo leer el archivo seleccionado');
    }

    return PickedDocumentFile(
      name: file.name,
      bytes: bytes,
      contentType: _mimeTypeForFileName(file.name),
    );
  }

  String _mimeTypeForFileName(String fileName) {
    final dotIndex = fileName.lastIndexOf('.');
    if (dotIndex < 0 || dotIndex == fileName.length - 1) {
      return 'application/octet-stream';
    }
    return switch (fileName.substring(dotIndex + 1).toLowerCase()) {
      'pdf' => 'application/pdf',
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'webp' => 'image/webp',
      'gif' => 'image/gif',
      'txt' => 'text/plain',
      'csv' => 'text/csv',
      'doc' => 'application/msword',
      'docx' =>
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      'xls' => 'application/vnd.ms-excel',
      'xlsx' =>
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      _ => 'application/octet-stream',
    };
  }
}

/// Input payload for uploading a new household document.
class UploadDocumentInput {
  const UploadDocumentInput({
    required this.title,
    required this.category,
    required this.fileName,
    required this.fileBytes,
    this.contentType,
    this.relatedType,
    this.relatedId,
    this.createdBy,
  });

  final String title;
  final DocumentCategory category;
  final String fileName;
  final Uint8List fileBytes;
  final String? contentType;
  final String? relatedType;
  final String? relatedId;
  final String? createdBy;
}

/// Builds a traversal-safe Supabase Storage key for a household document.
String buildSafeDocumentStoragePath({
  required String householdId,
  required String fileName,
  required int timestampMs,
  required String randomSuffix,
}) {
  final safeHousehold = householdId.trim();
  if (safeHousehold.isEmpty ||
      safeHousehold.contains('..') ||
      safeHousehold.contains('/') ||
      safeHousehold.contains('\\')) {
    throw const DocumentFailure('Nombre de archivo inválido');
  }

  final safeName = fileName.trim();
  if (safeName.isEmpty ||
      safeName.contains('..') ||
      safeName.contains('/') ||
      safeName.contains('\\')) {
    throw const DocumentFailure('Nombre de archivo inválido');
  }

  final dotIndex = safeName.lastIndexOf('.');
  var ext = 'bin';
  if (dotIndex >= 0 && dotIndex < safeName.length - 1) {
    final candidate = safeName.substring(dotIndex + 1).toLowerCase();
    if (candidate.length <= 10 && RegExp(r'^[a-z0-9]+$').hasMatch(candidate)) {
      ext = candidate;
    }
  }

  final path = '$safeHousehold/${timestampMs}_$randomSuffix.$ext';
  if (path.contains('..')) {
    throw const DocumentFailure('Nombre de archivo inválido');
  }
  return path;
}

/// Data-access contract for household documents.
abstract interface class DocumentGateway {
  Future<List<DocumentModel>> listDocuments(String householdId);

  Future<DocumentModel> uploadDocument({
    required String householdId,
    required UploadDocumentInput input,
  });
}

final documentGatewayProvider = Provider<DocumentGateway>(
  (ref) => throw UnimplementedError('documentGatewayProvider must be overridden'),
);

final documentFilePickerProvider = Provider<DocumentFilePicker>(
  (ref) => const FilePickerDocumentFilePicker(),
);
