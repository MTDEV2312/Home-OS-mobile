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

  /// Whether this document can be previewed inline as an image.
  bool get isImage =>
      const {'JPG', 'JPEG', 'PNG', 'WEBP', 'GIF'}.contains(fileExtensionLabel);

  /// MIME type derived from the document file extension.
  String get mimeType =>
      _mimeTypeFromExtension(fileExtensionLabel.toLowerCase());

  /// Sanitized download filename preserving the source extension when known.
  String get suggestedDownloadFileName {
    final cleanedTitle = title
        .trim()
        .replaceAll(RegExp(r'[/\\:*?"<>|]'), '_')
        .trim();
    final stem = cleanedTitle.isEmpty ? 'documento' : cleanedTitle;
    final raw = fileKey.isNotEmpty ? fileKey : fileUrl;
    final withoutQuery = raw.split('?').first;
    final dotIndex = withoutQuery.lastIndexOf('.');
    String ext;
    if (dotIndex >= 0 && dotIndex < withoutQuery.length - 1) {
      final candidate = withoutQuery.substring(dotIndex + 1).trim().toLowerCase();
      ext = (candidate.isNotEmpty &&
              candidate.length <= 5 &&
              RegExp(r'^[a-z0-9]+$').hasMatch(candidate))
          ? candidate
          : fileExtensionLabel.toLowerCase();
    } else {
      ext = fileExtensionLabel.toLowerCase();
    }
    if (stem.toLowerCase().endsWith('.$ext')) return stem;
    return '$stem.$ext';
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
    return _mimeTypeFromExtension(fileName.substring(dotIndex + 1).toLowerCase());
  }
}

String _mimeTypeFromExtension(String ext) {
  return switch (ext) {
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

/// Injectable port for saving downloaded document bytes to the device.
abstract interface class DocumentFileExporter {
  Future<bool> saveDocument({
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
  });
}

/// Default [DocumentFileExporter] backed by `FilePicker.saveFile`.
class FilePickerDocumentFileExporter implements DocumentFileExporter {
  const FilePickerDocumentFileExporter();

  @override
  Future<bool> saveDocument({
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
  }) async {
    final uri = await FilePicker.saveFile(
      fileName: fileName,
      bytes: bytes,
      mimeType: mimeType,
      dialogTitle: 'Guardar documento',
    );
    return uri != null;
  }
}

/// Validates that a Supabase Storage [fileKey] cannot traverse paths.
void validateSafeDocumentFileKey(String fileKey) {
  final trimmed = fileKey.trim();
  if (trimmed.isEmpty ||
      trimmed.contains('..') ||
      trimmed.contains('\\') ||
      trimmed.startsWith('/')) {
    throw const DocumentFailure('Ruta de archivo inválida');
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

/// Input payload for editing a document's editable metadata.
class UpdateDocumentInput {
  const UpdateDocumentInput({required this.title, required this.category});

  final String title;
  final DocumentCategory category;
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

  Future<Uint8List> downloadDocument(String fileKey);

  Future<DocumentModel> updateDocument({
    required String householdId,
    required String documentId,
    required UpdateDocumentInput input,
  });

  Future<void> deleteDocument({
    required String householdId,
    required String documentId,
    required String fileKey,
  });
}

final documentGatewayProvider = Provider<DocumentGateway>(
  (ref) => throw UnimplementedError('documentGatewayProvider must be overridden'),
);

final documentFilePickerProvider = Provider<DocumentFilePicker>(
  (ref) => const FilePickerDocumentFilePicker(),
);

final documentFileExporterProvider = Provider<DocumentFileExporter>(
  (ref) => const FilePickerDocumentFileExporter(),
);
