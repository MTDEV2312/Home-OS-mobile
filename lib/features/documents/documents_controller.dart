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
  });

  final List<DocumentModel> documents;
  final DocumentCategory? selectedCategory;
  final bool isLoading;
  final bool isOffline;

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
  }) {
    return DocumentsState(
      documents: documents ?? this.documents,
      selectedCategory: clearSelectedCategory
          ? null
          : (selectedCategory ?? this.selectedCategory),
      isLoading: isLoading ?? this.isLoading,
      isOffline: isOffline ?? this.isOffline,
    );
  }
}

/// Loads, caches, and filters household documents for the active household.
class DocumentsController extends Notifier<DocumentsState> {
  bool _disposed = false;

  @override
  DocumentsState build() {
    final householdId = ref.watch(
      householdControllerProvider.select(
        (s) => s.activeHousehold?.household.id,
      ),
    );
    _disposed = false;
    ref.onDispose(() => _disposed = true);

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

  Future<void> _load(String householdId) async {
    final db = ref.read(appDatabaseProvider);
    final connectivity = ref.read(connectivityMonitorProvider);
    final online = await connectivity.isOnline();
    if (_disposed) return;

    if (online) {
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
          );
          return;
        }

        state = state.copyWith(
          documents: remoteDocs,
          isLoading: false,
          isOffline: false,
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
      isOffline: true,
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
