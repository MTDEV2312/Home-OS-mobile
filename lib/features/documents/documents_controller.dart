import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_os_mobile/core/database/app_database.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_gateway.dart';
import 'package:home_os_mobile/features/documents/document_gateway.dart';
import 'package:home_os_mobile/features/households/household_controller.dart';

/// State of cached and filtered household documents.
class DocumentsState {
  const DocumentsState({
    this.documents = const [],
    this.selectedCategory,
    this.isLoading = false,
    this.isOffline = false,
    this.pendingSyncCount = 0,
  });

  final List<DocumentModel> documents;
  final DocumentCategory? selectedCategory;
  final bool isLoading;
  final bool isOffline;
  final int pendingSyncCount;

  int get totalCount => documents.length;

  int get categoriesCount => documents.map((d) => d.category).toSet().length;

  List<DocumentModel> get filteredDocuments {
    final category = selectedCategory;
    if (category == null) return documents;
    return documents.where((d) => d.category == category).toList();
  }

  DocumentsState copyWith({
    List<DocumentModel>? documents,
    DocumentCategory? selectedCategory,
    bool clearSelectedCategory = false,
    bool? isLoading,
    bool? isOffline,
    int? pendingSyncCount,
  }) {
    return DocumentsState(
      documents: documents ?? this.documents,
      selectedCategory: clearSelectedCategory
          ? null
          : (selectedCategory ?? this.selectedCategory),
      isLoading: isLoading ?? this.isLoading,
      isOffline: isOffline ?? this.isOffline,
      pendingSyncCount: pendingSyncCount ?? this.pendingSyncCount,
    );
  }
}

/// Loads, caches, and filters household documents for the active household.
class DocumentsController extends Notifier<DocumentsState> {
  static const _syncEntityType = 'document';
  bool _disposed = false;
  bool _isSyncing = false;

  @override
  DocumentsState build() {
    final householdId = ref.watch(
      householdControllerProvider.select(
        (s) => s.activeHousehold?.household.id,
      ),
    );
    _disposed = false;

    StreamSubscription<bool>? connectivitySub;
    if (householdId != null) {
      connectivitySub = ref
          .read(connectivityMonitorProvider)
          .onStatusChange
          .listen((online) {
            if (online && !_disposed) {
              unawaited(syncPendingOperations(householdId));
            }
          });
    }

    ref.onDispose(() {
      _disposed = true;
      connectivitySub?.cancel();
    });

    if (householdId == null) {
      return const DocumentsState();
    }

    Future.microtask(() => _load(householdId));
    return const DocumentsState(isLoading: true);
  }

  /// Reloads household documents from backend or local SQLite cache.
  Future<void> refresh() async {
    final householdId = ref
        .read(householdControllerProvider)
        .activeHousehold
        ?.household
        .id;
    if (householdId == null) return;
    await _load(householdId);
  }

  /// Updates the active category filter (`null` shows all documents).
  void selectCategory(DocumentCategory? category) {
    state = state.copyWith(
      selectedCategory: category,
      clearSelectedCategory: category == null,
    );
  }

  /// Validates and uploads a new document, updating local SQLite cache.
  Future<void> uploadDocument(UploadDocumentInput input) async {
    final householdId = ref
        .read(householdControllerProvider)
        .activeHousehold
        ?.household
        .id;
    if (householdId == null) {
      throw const DocumentFailure('No hay un hogar activo');
    }

    final trimmedTitle = input.title.trim();
    if (trimmedTitle.isEmpty) {
      throw const DocumentFailure('El título del documento es obligatorio');
    }
    if (input.fileName.trim().isEmpty || input.fileBytes.isEmpty) {
      throw const DocumentFailure('Debes seleccionar un archivo');
    }

    // Validate filename and path safety before contacting remote storage.
    buildSafeDocumentStoragePath(
      householdId: householdId,
      fileName: input.fileName,
      timestampMs: 0,
      randomSuffix: 'check',
    );

    final online = await ref.read(connectivityMonitorProvider).isOnline();
    if (!online) {
      state = state.copyWith(isOffline: true);
      throw const DocumentFailure(
        'Se requiere conexión a internet para subir documentos',
      );
    }

    final created = await ref
        .read(documentGatewayProvider)
        .uploadDocument(
          householdId: householdId,
          input: UploadDocumentInput(
            title: trimmedTitle,
            category: input.category,
            fileName: input.fileName.trim(),
            fileBytes: input.fileBytes,
            contentType: input.contentType,
            relatedType: input.relatedType,
            relatedId: input.relatedId,
            createdBy: input.createdBy ?? ref.read(currentAuthUserProvider)?.id,
          ),
        );
    if (_disposed) return;

    final db = ref.read(appDatabaseProvider);
    if (db != null) {
      await db.upsertDocument(_toCompanion(created));
      if (_disposed) return;
      final cached = await db.getDocumentsForHousehold(householdId);
      if (_disposed) return;
      state = state.copyWith(
        documents: [for (final row in cached) _fromRow(row)],
        isOffline: false,
      );
      return;
    }

    final updated = [created, ...state.documents];
    state = state.copyWith(documents: updated, isOffline: false);
  }

  /// Downloads raw bytes for [document] after validating path and connectivity.
  Future<Uint8List> downloadDocumentBytes(DocumentModel document) async {
    validateSafeDocumentFileKey(document.fileKey);

    final online = await ref.read(connectivityMonitorProvider).isOnline();
    if (!online) {
      state = state.copyWith(isOffline: true);
      throw const DocumentFailure(
        'Se requiere conexión a internet para descargar documentos',
      );
    }

    final bytes = await ref
        .read(documentGatewayProvider)
        .downloadDocument(document.fileKey);
    if (bytes.isEmpty) {
      throw const DocumentFailure('El archivo descargado está vacío');
    }
    return bytes;
  }

  /// Downloads (or reuses [preloadedBytes]) and saves [document] via exporter.
  Future<bool> exportDocument(
    DocumentModel document, {
    Uint8List? preloadedBytes,
  }) async {
    final bytes = preloadedBytes ?? await downloadDocumentBytes(document);
    return ref
        .read(documentFileExporterProvider)
        .saveDocument(
          fileName: document.suggestedDownloadFileName,
          bytes: bytes,
          mimeType: document.mimeType,
        );
  }

  /// Validates and updates [documentId]'s title and category.
  Future<void> updateDocument({
    required String documentId,
    required UpdateDocumentInput input,
  }) async {
    final householdId = ref
        .read(householdControllerProvider)
        .activeHousehold
        ?.household
        .id;
    if (householdId == null) {
      throw const DocumentFailure('No hay un hogar activo');
    }

    final trimmedTitle = input.title.trim();
    if (trimmedTitle.isEmpty) {
      throw const DocumentFailure('El título del documento es obligatorio');
    }

    final online = await ref.read(connectivityMonitorProvider).isOnline();
    if (!online) {
      final db = ref.read(appDatabaseProvider);
      DocumentModel? existing;
      for (final doc in state.documents) {
        if (doc.id == documentId) {
          existing = doc;
          break;
        }
      }
      if (existing == null && db != null) {
        final rows = await db.getDocumentsForHousehold(householdId);
        for (final row in rows) {
          if (row.id == documentId) {
            existing = _fromRow(row);
            break;
          }
        }
      }
      if (existing == null) {
        throw const DocumentFailure('Documento no encontrado');
      }

      final updatedLocal = DocumentModel(
        id: existing.id,
        householdId: existing.householdId,
        title: trimmedTitle,
        category: input.category,
        fileUrl: existing.fileUrl,
        fileKey: existing.fileKey,
        relatedType: existing.relatedType,
        relatedId: existing.relatedId,
        createdBy: existing.createdBy,
        createdAt: existing.createdAt,
        updatedAt: DateTime.now().toUtc(),
      );

      if (db != null) {
        await db.upsertDocument(_toCompanion(updatedLocal));
        await db.enqueueSyncOperation(
          PendingSyncOperationsCompanion.insert(
            householdId: householdId,
            entityType: _syncEntityType,
            entityId: documentId,
            operation: 'UPDATE',
            payload: jsonEncode({
              'title': trimmedTitle,
              'category': input.category.dbValue,
            }),
          ),
        );
        if (_disposed) return;
        final cached = await db.getDocumentsForHousehold(householdId);
        final pendingCount = (await db.getPendingSyncOperations(
          householdId,
          entityType: _syncEntityType,
        )).length;
        if (_disposed) return;
        state = state.copyWith(
          documents: [for (final row in cached) _fromRow(row)],
          isOffline: true,
          pendingSyncCount: pendingCount,
        );
        return;
      }

      state = state.copyWith(
        documents: [
          for (final doc in state.documents)
            if (doc.id == documentId) updatedLocal else doc,
        ],
        isOffline: true,
        pendingSyncCount: state.pendingSyncCount + 1,
      );
      return;
    }

    final updated = await ref
        .read(documentGatewayProvider)
        .updateDocument(
          householdId: householdId,
          documentId: documentId,
          input: UpdateDocumentInput(
            title: trimmedTitle,
            category: input.category,
          ),
        );
    if (_disposed) return;

    final db = ref.read(appDatabaseProvider);
    if (db != null) {
      await db.upsertDocument(_toCompanion(updated));
      if (_disposed) return;
      final cached = await db.getDocumentsForHousehold(householdId);
      if (_disposed) return;
      state = state.copyWith(
        documents: [for (final row in cached) _fromRow(row)],
        isOffline: false,
      );
      return;
    }

    state = state.copyWith(
      documents: [
        for (final doc in state.documents)
          if (doc.id == documentId) updated else doc,
      ],
      isOffline: false,
    );
  }

  /// Deletes [document] from storage, backend DB, and local cache.
  Future<void> deleteDocument(DocumentModel document) async {
    final householdId = ref
        .read(householdControllerProvider)
        .activeHousehold
        ?.household
        .id;
    if (householdId == null) {
      throw const DocumentFailure('No hay un hogar activo');
    }

    validateSafeDocumentFileKey(document.fileKey);

    final online = await ref.read(connectivityMonitorProvider).isOnline();
    if (!online) {
      final db = ref.read(appDatabaseProvider);
      if (db != null) {
        await db.deleteDocument(
          householdId: householdId,
          documentId: document.id,
        );
        await db.deletePendingSyncOperationsForEntity(
          householdId: householdId,
          entityType: _syncEntityType,
          entityId: document.id,
        );
        await db.enqueueSyncOperation(
          PendingSyncOperationsCompanion.insert(
            householdId: householdId,
            entityType: _syncEntityType,
            entityId: document.id,
            operation: 'DELETE',
            payload: jsonEncode({'file_key': document.fileKey}),
          ),
        );
        if (_disposed) return;
        final pendingCount = (await db.getPendingSyncOperations(
          householdId,
          entityType: _syncEntityType,
        )).length;
        if (_disposed) return;
        state = state.copyWith(
          documents: state.documents.where((d) => d.id != document.id).toList(),
          isOffline: true,
          pendingSyncCount: pendingCount,
        );
        return;
      }

      state = state.copyWith(
        documents: state.documents.where((d) => d.id != document.id).toList(),
        isOffline: true,
        pendingSyncCount: state.pendingSyncCount + 1,
      );
      return;
    }

    await ref
        .read(documentGatewayProvider)
        .deleteDocument(
          householdId: householdId,
          documentId: document.id,
          fileKey: document.fileKey,
        );
    if (_disposed) return;

    final db = ref.read(appDatabaseProvider);
    if (db != null) {
      await db.deleteDocument(
        householdId: householdId,
        documentId: document.id,
      );
      if (_disposed) return;
    }

    state = state.copyWith(
      documents: state.documents.where((d) => d.id != document.id).toList(),
      isOffline: false,
    );
  }

  /// Replays queued offline document mutations in FIFO order when online.
  Future<void> syncPendingOperations(String householdId) async {
    if (_isSyncing || _disposed) return;
    final db = ref.read(appDatabaseProvider);
    if (db == null) return;
    final online = await ref.read(connectivityMonitorProvider).isOnline();
    if (!online || _disposed) return;

    _isSyncing = true;
    try {
      final ops = await db.getPendingSyncOperations(
        householdId,
        entityType: _syncEntityType,
      );
      if (_disposed) return;
      final gateway = ref.read(documentGatewayProvider);

      for (final op in ops) {
        if (_disposed) return;
        final payload = jsonDecode(op.payload) as Map<String, dynamic>;
        try {
          if (op.operation == 'UPDATE') {
            final updated = await gateway.updateDocument(
              householdId: householdId,
              documentId: op.entityId,
              input: UpdateDocumentInput(
                title: payload['title'] as String? ?? '',
                category: DocumentCategory.fromDb(
                  payload['category'] as String?,
                ),
              ),
            );
            await db.upsertDocument(_toCompanion(updated));
            await db.deletePendingSyncOperation(op.id);
          } else if (op.operation == 'DELETE') {
            final fileKey = payload['file_key'] as String? ?? '';
            await gateway.deleteDocument(
              householdId: householdId,
              documentId: op.entityId,
              fileKey: fileKey,
            );
            await db.deleteDocument(
              householdId: householdId,
              documentId: op.entityId,
            );
            await db.deletePendingSyncOperation(op.id);
          } else {
            break;
          }
        } catch (_) {
          break;
        }
      }

      if (_disposed) return;
      final remaining = (await db.getPendingSyncOperations(
        householdId,
        entityType: _syncEntityType,
      )).length;
      if (_disposed) return;

      if (remaining == 0) {
        try {
          final remoteDocs = await gateway.listDocuments(householdId);
          if (_disposed) return;
          await db.replaceDocumentsForHousehold(
            householdId,
            [for (final doc in remoteDocs) _toCompanion(doc)],
          );
          if (_disposed) return;
          final cached = await db.getDocumentsForHousehold(householdId);
          if (_disposed) return;
          state = state.copyWith(
            documents: [for (final row in cached) _fromRow(row)],
            isLoading: false,
            isOffline: false,
            pendingSyncCount: 0,
          );
        } catch (_) {
          if (_disposed) return;
          final cached = await db.getDocumentsForHousehold(householdId);
          if (_disposed) return;
          state = state.copyWith(
            documents: [for (final row in cached) _fromRow(row)],
            isLoading: false,
            isOffline: true,
            pendingSyncCount: 0,
          );
        }
      } else {
        final cached = await db.getDocumentsForHousehold(householdId);
        if (_disposed) return;
        state = state.copyWith(
          documents: [for (final row in cached) _fromRow(row)],
          isLoading: false,
          isOffline: false,
          pendingSyncCount: remaining,
        );
      }
    } finally {
      _isSyncing = false;
    }
  }

  Future<void> _load(String householdId) async {
    final db = ref.read(appDatabaseProvider);
    final connectivity = ref.read(connectivityMonitorProvider);
    final online = await connectivity.isOnline();
    if (_disposed) return;

    final pendingCount = db == null
        ? 0
        : (await db.getPendingSyncOperations(
            householdId,
            entityType: _syncEntityType,
          )).length;
    if (_disposed) return;

    if (online && pendingCount > 0) {
      await syncPendingOperations(householdId);
      return;
    }

    if (online && pendingCount == 0) {
      try {
        final remoteDocs = await ref
            .read(documentGatewayProvider)
            .listDocuments(householdId);
        if (_disposed) return;

        if (db != null) {
          await db.replaceDocumentsForHousehold(
            householdId,
            [for (final doc in remoteDocs) _toCompanion(doc)],
          );
          if (_disposed) return;

          final cached = await db.getDocumentsForHousehold(householdId);
          if (_disposed) return;

          state = state.copyWith(
            documents: [for (final row in cached) _fromRow(row)],
            isLoading: false,
            isOffline: false,
            pendingSyncCount: 0,
          );
          return;
        }

        state = state.copyWith(
          documents: remoteDocs,
          isLoading: false,
          isOffline: false,
          pendingSyncCount: 0,
        );
        return;
      } catch (_) {
        if (_disposed) return;
      }
    }

    final cached = db == null
        ? const <CachedDocument>[]
        : await db.getDocumentsForHousehold(householdId);
    if (_disposed) return;

    state = state.copyWith(
      documents: [for (final row in cached) _fromRow(row)],
      isLoading: false,
      isOffline: !online || pendingCount == 0,
      pendingSyncCount: pendingCount,
    );
  }

  CachedDocumentsCompanion _toCompanion(DocumentModel doc) {
    return CachedDocumentsCompanion.insert(
      id: doc.id,
      householdId: doc.householdId,
      title: doc.title,
      category: doc.category.dbValue,
      fileUrl: doc.fileUrl,
      fileKey: doc.fileKey,
      relatedType: Value(doc.relatedType),
      relatedId: Value(doc.relatedId),
      createdBy: Value(doc.createdBy),
      createdAt: Value(doc.createdAt),
      updatedAt: Value(doc.updatedAt),
    );
  }

  DocumentModel _fromRow(CachedDocument row) {
    return DocumentModel(
      id: row.id,
      householdId: row.householdId,
      title: row.title,
      category: DocumentCategory.fromDb(row.category),
      fileUrl: row.fileUrl,
      fileKey: row.fileKey,
      relatedType: row.relatedType,
      relatedId: row.relatedId,
      createdBy: row.createdBy,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
    );
  }
}

final documentsControllerProvider =
    NotifierProvider<DocumentsController, DocumentsState>(
      DocumentsController.new,
    );
