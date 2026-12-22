import 'dart:math';
import 'dart:typed_data';

import 'package:home_os_mobile/features/documents/document_gateway.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

/// Supabase-backed implementation of [DocumentGateway].
class SupabaseDocumentGateway implements DocumentGateway {
  const SupabaseDocumentGateway(this._client);

  static const _bucket = 'household-documents';
  static final _random = Random();

  final sb.SupabaseClient _client;

  @override
  Future<List<DocumentModel>> listDocuments(String householdId) async {
    final rows = await _client
        .from('household_documents')
        .select('*')
        .eq('household_id', householdId)
        .order('created_at', ascending: false);

    return [
      for (final raw in rows as List<dynamic>)
        _parseDocument(Map<String, dynamic>.from(raw as Map)),
    ];
  }

  @override
  Future<DocumentModel> uploadDocument({
    required String householdId,
    required UploadDocumentInput input,
  }) async {
    final filePath = buildSafeDocumentStoragePath(
      householdId: householdId,
      fileName: input.fileName,
      timestampMs: DateTime.now().millisecondsSinceEpoch,
      randomSuffix: _randomSuffix(),
    );

    await _client.storage
        .from(_bucket)
        .uploadBinary(
          filePath,
          input.fileBytes,
          fileOptions: sb.FileOptions(
            contentType: input.contentType ?? 'application/octet-stream',
            upsert: false,
          ),
        );

    final publicUrl = _client.storage.from(_bucket).getPublicUrl(filePath);

    final row = await _client
        .from('household_documents')
        .insert({
          'household_id': householdId,
          'title': input.title,
          'category': input.category.dbValue,
          'file_key': filePath,
          'file_url': publicUrl,
          'related_type': input.relatedType,
          'related_id': input.relatedId,
          'created_by': input.createdBy,
        })
        .select()
        .single();

    return _parseDocument(Map<String, dynamic>.from(row));
  }

  @override
  Future<Uint8List> downloadDocument(String fileKey) {
    validateSafeDocumentFileKey(fileKey);
    return _client.storage.from(_bucket).download(fileKey);
  }

  @override
  Future<DocumentModel> updateDocument({
    required String householdId,
    required String documentId,
    required UpdateDocumentInput input,
  }) async {
    final row = await _client
        .from('household_documents')
        .update({
          'title': input.title,
          'category': input.category.dbValue,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('household_id', householdId)
        .eq('id', documentId)
        .select()
        .single();

    return _parseDocument(Map<String, dynamic>.from(row));
  }

  @override
  Future<void> deleteDocument({
    required String householdId,
    required String documentId,
    required String fileKey,
  }) async {
    validateSafeDocumentFileKey(fileKey);
    await _client.storage.from(_bucket).remove([fileKey]);
    await _client
        .from('household_documents')
        .delete()
        .eq('household_id', householdId)
        .eq('id', documentId);
  }

  String _randomSuffix() {
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    return List.generate(
      6,
      (_) => chars[_random.nextInt(chars.length)],
    ).join();
  }

  DocumentModel _parseDocument(Map<String, dynamic> row) {
    return DocumentModel(
      id: row['id'] as String,
      householdId: row['household_id'] as String,
      title: row['title'] as String? ?? '',
      category: DocumentCategory.fromDb(row['category'] as String?),
      fileUrl: row['file_url'] as String? ?? '',
      fileKey: row['file_key'] as String? ?? '',
      relatedType: row['related_type'] as String?,
      relatedId: row['related_id'] as String?,
      createdBy: row['created_by'] as String?,
      createdAt: _parseDateTime(row['created_at']),
      updatedAt: _parseDateTime(row['updated_at']),
    );
  }

  DateTime? _parseDateTime(Object? raw) {
    if (raw is DateTime) return raw;
    if (raw is String && raw.isNotEmpty) return DateTime.tryParse(raw);
    return null;
  }
}
