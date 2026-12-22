import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_os_mobile/core/database/app_database.dart';
import 'package:home_os_mobile/features/auth/auth_gateway.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_gateway.dart';
import 'package:home_os_mobile/features/documents/document_gateway.dart';
import 'package:home_os_mobile/features/households/household_gateway.dart';
import 'package:home_os_mobile/main.dart';
import 'package:material_ui/material_ui.dart';

class FakeAuthGateway implements AuthGateway {
  FakeAuthGateway({AuthUser? initialUser}) : _currentUser = initialUser;

  AuthUser? _currentUser;
  final _controller = StreamController<AuthUser?>.broadcast();

  @override
  AuthUser? get currentUser => _currentUser;

  @override
  Stream<AuthUser?> get onAuthStateChange => _controller.stream;

  @override
  Future<void> signIn({
    required String email,
    required String password,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<SignUpResult> signUp({
    required String name,
    required String email,
    required String password,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<void> resendVerificationEmail({required String email}) async {}

  @override
  Future<void> signOut() async {
    _currentUser = null;
    _controller.add(null);
  }

  void dispose() {
    _controller.close();
  }
}

class FakeHouseholdGateway implements HouseholdGateway {
  FakeHouseholdGateway({List<UserHousehold> households = const []})
    : _households = List.of(households);

  final List<UserHousehold> _households;

  @override
  Future<List<UserHousehold>> getUserHouseholds(String userId) async {
    return List.of(_households);
  }

  @override
  Future<UserHousehold> createHousehold({
    required String name,
    required String userId,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<List<HouseholdMemberDetails>> getHouseholdMembers(
    String householdId,
  ) async {
    return const [];
  }

  @override
  Future<void> updateMemberRole({
    required String householdId,
    required String userId,
    required HouseholdRole newRole,
  }) async {}

  @override
  Future<void> removeMember({
    required String householdId,
    required String userId,
  }) async {}
}

class FakeDashboardGateway implements DashboardGateway {
  const FakeDashboardGateway();

  @override
  Future<DashboardSnapshot> fetchDashboard(String householdId) async {
    return const DashboardSnapshot();
  }
}

class FakeConnectivityMonitor implements ConnectivityMonitor {
  FakeConnectivityMonitor({this.online = true});

  bool online;
  final _controller = StreamController<bool>.broadcast();

  @override
  Future<bool> isOnline() async => online;

  @override
  Stream<bool> get onStatusChange => _controller.stream;

  void setOnline(bool value) {
    online = value;
    _controller.add(value);
  }

  void dispose() {
    _controller.close();
  }
}

class FakeDocumentFilePicker implements DocumentFilePicker {
  FakeDocumentFilePicker([List<PickedDocumentFile?> responses = const []])
    : _responses = List.of(responses);

  final List<PickedDocumentFile?> _responses;

  @override
  Future<PickedDocumentFile?> pickDocument() async {
    if (_responses.isEmpty) return null;
    return _responses.removeAt(0);
  }
}

final _samplePngBytes = Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

class FakeDocumentFileExporter implements DocumentFileExporter {
  FakeDocumentFileExporter({this.shouldSave = true});

  final bool shouldSave;
  final List<({String fileName, Uint8List bytes, String mimeType})> exports =
      [];

  @override
  Future<bool> saveDocument({
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
  }) async {
    exports.add((fileName: fileName, bytes: bytes, mimeType: mimeType));
    return shouldSave;
  }
}

class FakeDocumentGateway implements DocumentGateway {
  FakeDocumentGateway({
    Map<String, List<DocumentModel>> documentsByHousehold = const {},
    Map<String, Uint8List> fileBytesByKey = const {},
  }) : _documentsByHousehold = {
         for (final e in documentsByHousehold.entries) e.key: List.of(e.value),
       },
       _fileBytesByKey = Map.of(fileBytesByKey);

  final Map<String, List<DocumentModel>> _documentsByHousehold;
  final Map<String, Uint8List> _fileBytesByKey;
  int uploadCalls = 0;
  int downloadCalls = 0;
  int updateCalls = 0;
  int deleteCalls = 0;
  final List<String> deletedFileKeys = [];
  final List<String> mutationOrder = [];
  UploadDocumentInput? lastUploadedInput;

  bool hasStoredFile(String fileKey) => _fileBytesByKey.containsKey(fileKey);

  @override
  Future<List<DocumentModel>> listDocuments(String householdId) async {
    final docs = List<DocumentModel>.of(
      _documentsByHousehold[householdId] ?? const [],
    );
    docs.sort((a, b) {
      final aTime = a.createdAt;
      final bTime = b.createdAt;
      if (aTime == null && bTime == null) return a.title.compareTo(b.title);
      if (aTime == null) return 1;
      if (bTime == null) return -1;
      return bTime.compareTo(aTime);
    });
    return docs;
  }

  @override
  Future<DocumentModel> uploadDocument({
    required String householdId,
    required UploadDocumentInput input,
  }) async {
    uploadCalls++;
    lastUploadedInput = input;
    final ext = input.fileName.contains('.')
        ? input.fileName.split('.').last.toLowerCase()
        : 'bin';
    final created = DocumentModel(
      id: 'srv-doc-$uploadCalls',
      householdId: householdId,
      title: input.title,
      category: input.category,
      fileUrl: 'https://cdn.example/$householdId/${input.fileName}',
      fileKey: '$householdId/1700000000_abc.$ext',
      relatedType: input.relatedType,
      relatedId: input.relatedId,
      createdBy: input.createdBy,
      createdAt: DateTime.utc(2026, 12, 21, 12, 0),
      updatedAt: DateTime.utc(2026, 12, 21, 12, 0),
    );
    _documentsByHousehold.putIfAbsent(householdId, () => []).add(created);
    return created;
  }

  @override
  Future<Uint8List> downloadDocument(String fileKey) async {
    downloadCalls++;
    return _fileBytesByKey[fileKey] ?? Uint8List(0);
  }

  @override
  Future<DocumentModel> updateDocument({
    required String householdId,
    required String documentId,
    required UpdateDocumentInput input,
  }) async {
    updateCalls++;
    mutationOrder.add('UPDATE:$documentId:${input.title}');
    final docs = _documentsByHousehold[householdId] ?? [];
    final index = docs.indexWhere((d) => d.id == documentId);
    final existing = docs[index];
    final updated = DocumentModel(
      id: existing.id,
      householdId: existing.householdId,
      title: input.title,
      category: input.category,
      fileUrl: existing.fileUrl,
      fileKey: existing.fileKey,
      relatedType: existing.relatedType,
      relatedId: existing.relatedId,
      createdBy: existing.createdBy,
      createdAt: existing.createdAt,
      updatedAt: DateTime.utc(2026, 12, 22, 10, 0),
    );
    docs[index] = updated;
    return updated;
  }

  @override
  Future<void> deleteDocument({
    required String householdId,
    required String documentId,
    required String fileKey,
  }) async {
    deleteCalls++;
    mutationOrder.add('DELETE:$documentId:$fileKey');
    deletedFileKeys.add(fileKey);
    _fileBytesByKey.remove(fileKey);
    _documentsByHousehold[householdId]?.removeWhere((d) => d.id == documentId);
  }

  void removeDocumentExternally(String householdId, String documentId) {
    _documentsByHousehold[householdId]?.removeWhere((d) => d.id == documentId);
  }

  void addDocumentExternally(DocumentModel document) {
    _documentsByHousehold
        .putIfAbsent(document.householdId, () => [])
        .add(document);
  }
}

void main() {
  testWidgets(
    'navigates to documents screen, displays summary and items, filters by category, and refreshes external changes',
    (tester) async {
      final db = AppDatabase.inMemory();
      final authGateway = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-1',
          email: 'ana@test.invalid',
          name: 'Ana Terán',
        ),
      );
      final householdGateway = FakeHouseholdGateway(
        households: const [
          UserHousehold(
            household: Household(
              id: 'hh-1',
              name: 'Casa Norte',
              inviteCode: 'NORTE123',
              ownerId: 'user-1',
            ),
            role: HouseholdRole.owner,
          ),
        ],
      );
      final documentGateway = FakeDocumentGateway(
        documentsByHousehold: {
          'hh-1': [
            DocumentModel(
              id: 'doc-1',
              householdId: 'hh-1',
              title: 'Factura Electricidad',
              category: DocumentCategory.receipt,
              fileUrl: 'https://cdn.example/hh-1/factura.pdf',
              fileKey: 'hh-1/factura.pdf',
              createdAt: DateTime.utc(2026, 12, 18, 10, 0),
            ),
            DocumentModel(
              id: 'doc-2',
              householdId: 'hh-1',
              title: 'Garantía Lavarropas',
              category: DocumentCategory.warranty,
              fileUrl: 'https://cdn.example/hh-1/garantia.jpg',
              fileKey: 'hh-1/garantia.jpg',
              createdAt: DateTime.utc(2026, 12, 15, 10, 0),
            ),
            DocumentModel(
              id: 'doc-3',
              householdId: 'hh-1',
              title: 'Contrato Alquiler',
              category: DocumentCategory.contract,
              fileUrl: 'https://cdn.example/hh-1/contrato.pdf',
              fileKey: 'hh-1/contrato.pdf',
              createdAt: DateTime.utc(2026, 12, 10, 10, 0),
            ),
          ],
          'hh-2': const [
            DocumentModel(
              id: 'doc-other',
              householdId: 'hh-2',
              title: 'Documento Otro Hogar',
              category: DocumentCategory.other,
              fileUrl: 'https://cdn.example/hh-2/otro.pdf',
              fileKey: 'hh-2/otro.pdf',
            ),
          ],
        },
      );
      final connectivity = FakeConnectivityMonitor(online: true);

      addTearDown(db.close);
      addTearDown(authGateway.dispose);
      addTearDown(connectivity.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            dashboardGatewayProvider.overrideWithValue(
              const FakeDashboardGateway(),
            ),
            documentGatewayProvider.overrideWithValue(documentGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('open_documents_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('open_documents_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('documents_screen')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('documents_stat_total')),
          matching: find.text('3'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('documents_stat_categories')),
          matching: find.text('3'),
        ),
        findsOneWidget,
      );

      final doc1Card = find.byKey(const Key('document_item_doc-1'));
      expect(
        find.descendant(of: doc1Card, matching: find.text('Factura Electricidad')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: doc1Card, matching: find.text('Financieros')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: doc1Card, matching: find.text('PDF')),
        findsOneWidget,
      );

      final doc2Card = find.byKey(const Key('document_item_doc-2'));
      expect(
        find.descendant(of: doc2Card, matching: find.text('Garantía Lavarropas')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: doc2Card, matching: find.text('Garantías')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: doc2Card, matching: find.text('JPG')),
        findsOneWidget,
      );

      final doc3Card = find.byKey(const Key('document_item_doc-3'));
      expect(
        find.descendant(of: doc3Card, matching: find.text('Contrato Alquiler')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: doc3Card, matching: find.text('Legales')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: doc3Card, matching: find.text('PDF')),
        findsOneWidget,
      );

      expect(find.text('Documento Otro Hogar'), findsNothing);

      expect((await db.getDocumentsForHousehold('hh-1')).map((d) => d.id), [
        'doc-1',
        'doc-2',
        'doc-3',
      ]);

      await tester.tap(find.byKey(const Key('documents_filter_WARRANTY')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('document_item_doc-2')), findsOneWidget);
      expect(find.byKey(const Key('document_item_doc-1')), findsNothing);
      expect(find.byKey(const Key('document_item_doc-3')), findsNothing);

      await tester.ensureVisible(
        find.byKey(const Key('documents_filter_IDENTITY')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('documents_filter_IDENTITY')));
      await tester.pumpAndSettle();

      expect(
        find.text('No hay documentos en esta categoría.'),
        findsOneWidget,
      );

      await tester.ensureVisible(find.byKey(const Key('documents_filter_ALL')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('documents_filter_ALL')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('document_item_doc-1')), findsOneWidget);
      expect(find.byKey(const Key('document_item_doc-2')), findsOneWidget);
      expect(find.byKey(const Key('document_item_doc-3')), findsOneWidget);

      documentGateway.removeDocumentExternally('hh-1', 'doc-3');
      documentGateway.addDocumentExternally(
        DocumentModel(
          id: 'doc-4',
          householdId: 'hh-1',
          title: 'DNI Titular',
          category: DocumentCategory.identity,
          fileUrl: 'https://cdn.example/hh-1/dni.png',
          fileKey: 'hh-1/dni.png',
          createdAt: DateTime.utc(2026, 12, 20, 12, 0),
        ),
      );

      await tester.tap(find.byKey(const Key('documents_refresh_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('document_item_doc-3')), findsNothing);
      final doc4Card = find.byKey(const Key('document_item_doc-4'));
      expect(
        find.descendant(of: doc4Card, matching: find.text('DNI Titular')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: doc4Card, matching: find.text('Identificación')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: doc4Card, matching: find.text('PNG')),
        findsOneWidget,
      );
      expect((await db.getDocumentsForHousehold('hh-1')).map((d) => d.id), [
        'doc-4',
        'doc-1',
        'doc-2',
      ]);
    },
  );

  testWidgets(
    'uploads a new document online with file picker auto-title, validates required fields and safe path, and updates cache',
    (tester) async {
      final db = AppDatabase.inMemory();
      final authGateway = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-1',
          email: 'ana@test.invalid',
          name: 'Ana Terán',
        ),
      );
      final householdGateway = FakeHouseholdGateway(
        households: const [
          UserHousehold(
            household: Household(
              id: 'hh-1',
              name: 'Casa Norte',
              inviteCode: 'NORTE123',
              ownerId: 'user-1',
            ),
            role: HouseholdRole.owner,
          ),
        ],
      );
      final documentGateway = FakeDocumentGateway(
        documentsByHousehold: {
          'hh-1': [
            DocumentModel(
              id: 'doc-1',
              householdId: 'hh-1',
              title: 'Factura Agua',
              category: DocumentCategory.receipt,
              fileUrl: 'https://cdn.example/hh-1/agua.pdf',
              fileKey: 'hh-1/agua.pdf',
              createdAt: DateTime.utc(2026, 12, 10, 10, 0),
            ),
          ],
        },
      );
      final filePicker = FakeDocumentFilePicker([
        PickedDocumentFile(
          name: '../secreto.pdf',
          bytes: Uint8List.fromList([1, 2, 3]),
          contentType: 'application/pdf',
        ),
        PickedDocumentFile(
          name: 'poliza_seguro_2026.pdf',
          bytes: Uint8List.fromList([37, 80, 68, 70]),
          contentType: 'application/pdf',
        ),
      ]);
      final connectivity = FakeConnectivityMonitor(online: true);

      addTearDown(db.close);
      addTearDown(authGateway.dispose);
      addTearDown(connectivity.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            dashboardGatewayProvider.overrideWithValue(
              const FakeDashboardGateway(),
            ),
            documentGatewayProvider.overrideWithValue(documentGateway),
            documentFilePickerProvider.overrideWithValue(filePicker),
            connectivityMonitorProvider.overrideWithValue(connectivity),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('open_documents_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('open_documents_button')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('new_document_button')));
      await tester.pumpAndSettle();

      // Empty form validation
      await tester.tap(find.byKey(const Key('save_document_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('document_form_error')), findsOneWidget);
      expect(documentGateway.uploadCalls, 0);

      // Unsafe path rejection
      await tester.tap(find.byKey(const Key('document_pick_file_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('document_title_input')),
        'Intento inseguro',
      );
      await tester.ensureVisible(find.byKey(const Key('save_document_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_document_button')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(const Key('document_form_error'))).data,
        'Nombre de archivo inválido',
      );
      expect(documentGateway.uploadCalls, 0);

      // Clear title so selecting next file auto-fills it
      await tester.enterText(find.byKey(const Key('document_title_input')), '');
      await tester.ensureVisible(
        find.byKey(const Key('document_pick_file_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('document_pick_file_button')));
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<Text>(find.byKey(const Key('document_selected_file_name')))
            .data,
        contains('poliza_seguro_2026.pdf'),
      );
      final titleField = tester.widget<TextField>(
        find.byKey(const Key('document_title_input')),
      );
      expect(titleField.controller?.text, 'poliza_seguro_2026');

      await tester.ensureVisible(
        find.byKey(const Key('document_category_dropdown')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('document_category_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Legales').last);
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('save_document_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_document_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('save_document_button')), findsNothing);
      expect(documentGateway.uploadCalls, 1);
      expect(documentGateway.lastUploadedInput?.title, 'poliza_seguro_2026');
      expect(
        documentGateway.lastUploadedInput?.category,
        DocumentCategory.contract,
      );
      expect(
        documentGateway.lastUploadedInput?.fileName,
        'poliza_seguro_2026.pdf',
      );
      expect(documentGateway.lastUploadedInput?.createdBy, 'user-1');

      expect(
        find.descendant(
          of: find.byKey(const Key('documents_stat_total')),
          matching: find.text('2'),
        ),
        findsOneWidget,
      );
      final uploadedCard = find.byKey(const Key('document_item_srv-doc-1'));
      expect(
        find.descendant(
          of: uploadedCard,
          matching: find.text('poliza_seguro_2026'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: uploadedCard, matching: find.text('Legales')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: uploadedCard, matching: find.text('PDF')),
        findsOneWidget,
      );

      expect((await db.getDocumentsForHousehold('hh-1')).map((d) => d.id), [
        'srv-doc-1',
        'doc-1',
      ]);
    },
  );

  testWidgets(
    'views cached documents offline with offline banner and blocks file upload with clear connectivity message',
    (tester) async {
      final db = AppDatabase.inMemory();
      await db.replaceHouseholds('user-1', [
        CachedHouseholdsCompanion.insert(
          userId: 'user-1',
          householdId: 'hh-1',
          name: 'Casa Norte',
          inviteCode: 'NORTE123',
          ownerId: 'user-1',
          role: 'OWNER',
        ),
      ]);
      await db.replaceDocumentsForHousehold('hh-1', [
        CachedDocumentsCompanion.insert(
          id: 'cached-1',
          householdId: 'hh-1',
          title: 'Escritura Casa',
          category: 'CONTRACT',
          fileUrl: 'https://cdn.example/hh-1/escritura.pdf',
          fileKey: 'hh-1/escritura.pdf',
          createdAt: Value(DateTime.utc(2026, 12, 18, 9, 0)),
        ),
        CachedDocumentsCompanion.insert(
          id: 'cached-2',
          householdId: 'hh-1',
          title: 'Garantía Aire',
          category: 'WARRANTY',
          fileUrl: 'https://cdn.example/hh-1/aire.jpg',
          fileKey: 'hh-1/aire.jpg',
          createdAt: Value(DateTime.utc(2026, 12, 12, 9, 0)),
        ),
      ]);
      await db.replaceDocumentsForHousehold('hh-2', [
        CachedDocumentsCompanion.insert(
          id: 'cached-other',
          householdId: 'hh-2',
          title: 'Documento Ajeno',
          category: 'OTHER',
          fileUrl: 'https://cdn.example/hh-2/ajeno.pdf',
          fileKey: 'hh-2/ajeno.pdf',
        ),
      ]);

      final authGateway = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-1',
          email: 'ana@test.invalid',
          name: 'Ana Terán',
        ),
      );
      final householdGateway = FakeHouseholdGateway(
        households: const [
          UserHousehold(
            household: Household(
              id: 'hh-1',
              name: 'Casa Norte',
              inviteCode: 'NORTE123',
              ownerId: 'user-1',
            ),
            role: HouseholdRole.owner,
          ),
        ],
      );
      final documentGateway = FakeDocumentGateway();
      final filePicker = FakeDocumentFilePicker([
        PickedDocumentFile(
          name: 'recibo_marzo.pdf',
          bytes: Uint8List.fromList([1, 2, 3]),
          contentType: 'application/pdf',
        ),
      ]);
      final connectivity = FakeConnectivityMonitor(online: false);

      addTearDown(db.close);
      addTearDown(authGateway.dispose);
      addTearDown(connectivity.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            dashboardGatewayProvider.overrideWithValue(
              const FakeDashboardGateway(),
            ),
            documentGatewayProvider.overrideWithValue(documentGateway),
            documentFilePickerProvider.overrideWithValue(filePicker),
            connectivityMonitorProvider.overrideWithValue(connectivity),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('open_documents_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('open_documents_button')));
      await tester.pumpAndSettle();

      final offlineBanner = find.byKey(const Key('documents_offline_banner'));
      expect(offlineBanner, findsOneWidget);
      expect(
        find.descendant(
          of: offlineBanner,
          matching: find.text('Modo sin conexión · Mostrando datos guardados'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('documents_stat_total')),
          matching: find.text('2'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('documents_stat_categories')),
          matching: find.text('2'),
        ),
        findsOneWidget,
      );

      final cached1 = find.byKey(const Key('document_item_cached-1'));
      expect(
        find.descendant(of: cached1, matching: find.text('Escritura Casa')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: cached1, matching: find.text('Legales')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: cached1, matching: find.text('PDF')),
        findsOneWidget,
      );

      final cached2 = find.byKey(const Key('document_item_cached-2'));
      expect(
        find.descendant(of: cached2, matching: find.text('Garantía Aire')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: cached2, matching: find.text('Garantías')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: cached2, matching: find.text('JPG')),
        findsOneWidget,
      );
      expect(find.text('Documento Ajeno'), findsNothing);

      await tester.tap(find.byKey(const Key('documents_filter_WARRANTY')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('document_item_cached-2')), findsOneWidget);
      expect(find.byKey(const Key('document_item_cached-1')), findsNothing);

      await tester.ensureVisible(find.byKey(const Key('documents_filter_ALL')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('documents_filter_ALL')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('document_item_cached-1')), findsOneWidget);
      expect(find.byKey(const Key('document_item_cached-2')), findsOneWidget);

      await tester.tap(find.byKey(const Key('new_document_button')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('document_pick_file_button')));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('save_document_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_document_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('save_document_button')), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('document_form_error'))).data,
        'Se requiere conexión a internet para subir documentos',
      );
      expect(documentGateway.uploadCalls, 0);
      expect((await db.getDocumentsForHousehold('hh-1')).map((d) => d.id), [
        'cached-1',
        'cached-2',
      ]);
    },
  );

  testWidgets(
    'previews image and pdf documents online, downloads and exports files with safe path validation, and blocks download when offline',
    (tester) async {
      final db = AppDatabase.inMemory();
      final authGateway = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-1',
          email: 'ana@test.invalid',
          name: 'Ana Terán',
        ),
      );
      final householdGateway = FakeHouseholdGateway(
        households: const [
          UserHousehold(
            household: Household(
              id: 'hh-1',
              name: 'Casa Norte',
              inviteCode: 'NORTE123',
              ownerId: 'user-1',
            ),
            role: HouseholdRole.owner,
          ),
        ],
      );
      final documentGateway = FakeDocumentGateway(
        documentsByHousehold: {
          'hh-1': [
            DocumentModel(
              id: 'doc-img',
              householdId: 'hh-1',
              title: 'Foto Medidor',
              category: DocumentCategory.receipt,
              fileUrl: 'https://cdn.example/hh-1/medidor.png',
              fileKey: 'hh-1/medidor.png',
              createdAt: DateTime.utc(2026, 12, 20, 10, 0),
            ),
            DocumentModel(
              id: 'doc-pdf',
              householdId: 'hh-1',
              title: 'Contrato Alquiler',
              category: DocumentCategory.contract,
              fileUrl: 'https://cdn.example/hh-1/contrato.pdf',
              fileKey: 'hh-1/contrato.pdf',
              createdAt: DateTime.utc(2026, 12, 18, 10, 0),
            ),
            DocumentModel(
              id: 'doc-bad',
              householdId: 'hh-1',
              title: 'Ruta Maliciosa',
              category: DocumentCategory.other,
              fileUrl: 'https://cdn.example/escape.pdf',
              fileKey: '../escape.pdf',
              createdAt: DateTime.utc(2026, 12, 15, 10, 0),
            ),
          ],
        },
        fileBytesByKey: {
          'hh-1/medidor.png': _samplePngBytes,
          'hh-1/contrato.pdf': Uint8List.fromList([37, 80, 68, 70]),
        },
      );
      final fileExporter = FakeDocumentFileExporter();
      final connectivity = FakeConnectivityMonitor(online: true);

      addTearDown(db.close);
      addTearDown(authGateway.dispose);
      addTearDown(connectivity.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            dashboardGatewayProvider.overrideWithValue(
              const FakeDashboardGateway(),
            ),
            documentGatewayProvider.overrideWithValue(documentGateway),
            documentFileExporterProvider.overrideWithValue(fileExporter),
            connectivityMonitorProvider.overrideWithValue(connectivity),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('open_documents_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('open_documents_button')));
      await tester.pumpAndSettle();

      // Image preview and export reusing preloaded bytes
      await tester.tap(find.byKey(const Key('document_preview_doc-img')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('document_preview_image')), findsOneWidget);
      expect(documentGateway.downloadCalls, 1);

      await tester.tap(find.byKey(const Key('preview_download_button')));
      await tester.pumpAndSettle();

      expect(fileExporter.exports, hasLength(1));
      expect(fileExporter.exports.first.fileName, 'Foto Medidor.png');
      expect(fileExporter.exports.first.mimeType, 'image/png');
      expect(documentGateway.downloadCalls, 1);

      await tester.tap(find.byKey(const Key('close_preview_button')));
      await tester.pumpAndSettle();

      // PDF detail preview and export
      await tester.tap(find.byKey(const Key('document_preview_doc-pdf')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('document_preview_metadata')),
        findsOneWidget,
      );
      expect(find.text('Archivo PDF'), findsOneWidget);

      await tester.tap(find.byKey(const Key('preview_download_button')));
      await tester.pumpAndSettle();

      expect(documentGateway.downloadCalls, 2);
      expect(fileExporter.exports, hasLength(2));
      expect(fileExporter.exports.last.fileName, 'Contrato Alquiler.pdf');
      expect(fileExporter.exports.last.mimeType, 'application/pdf');

      await tester.tap(find.byKey(const Key('close_preview_button')));
      await tester.pumpAndSettle();

      // Unsafe fileKey rejection
      await tester.ensureVisible(
        find.byKey(const Key('document_download_doc-bad')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('document_download_doc-bad')));
      await tester.pumpAndSettle();

      expect(find.text('Ruta de archivo inválida'), findsOneWidget);
      expect(documentGateway.downloadCalls, 2);

      // Offline download guard
      connectivity.setOnline(false);
      await tester.ensureVisible(
        find.byKey(const Key('document_download_doc-pdf')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('document_download_doc-pdf')));
      await tester.pumpAndSettle();

      expect(
        find.text('Se requiere conexión a internet para descargar documentos'),
        findsOneWidget,
      );
      expect(documentGateway.downloadCalls, 2);
    },
  );

  testWidgets(
    'edits document title and category with validation and deletes document online with confirmation removing storage and cache',
    (tester) async {
      final db = AppDatabase.inMemory();
      final authGateway = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-1',
          email: 'ana@test.invalid',
          name: 'Ana Terán',
        ),
      );
      final householdGateway = FakeHouseholdGateway(
        households: const [
          UserHousehold(
            household: Household(
              id: 'hh-1',
              name: 'Casa Norte',
              inviteCode: 'NORTE123',
              ownerId: 'user-1',
            ),
            role: HouseholdRole.owner,
          ),
        ],
      );
      final documentGateway = FakeDocumentGateway(
        documentsByHousehold: {
          'hh-1': [
            DocumentModel(
              id: 'doc-1',
              householdId: 'hh-1',
              title: 'Factura Luz',
              category: DocumentCategory.receipt,
              fileUrl: 'https://cdn.example/hh-1/luz.pdf',
              fileKey: 'hh-1/luz.pdf',
              createdAt: DateTime.utc(2026, 12, 18, 10, 0),
            ),
            DocumentModel(
              id: 'doc-2',
              householdId: 'hh-1',
              title: 'Garantía TV',
              category: DocumentCategory.warranty,
              fileUrl: 'https://cdn.example/hh-1/tv.pdf',
              fileKey: 'hh-1/tv.pdf',
              createdAt: DateTime.utc(2026, 12, 15, 10, 0),
            ),
          ],
        },
        fileBytesByKey: {
          'hh-1/luz.pdf': Uint8List.fromList([1, 2, 3]),
          'hh-1/tv.pdf': Uint8List.fromList([4, 5, 6]),
        },
      );
      final connectivity = FakeConnectivityMonitor(online: true);

      addTearDown(db.close);
      addTearDown(authGateway.dispose);
      addTearDown(connectivity.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            dashboardGatewayProvider.overrideWithValue(
              const FakeDashboardGateway(),
            ),
            documentGatewayProvider.overrideWithValue(documentGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('open_documents_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('open_documents_button')));
      await tester.pumpAndSettle();

      // Edit validation
      await tester.ensureVisible(find.byKey(const Key('document_edit_doc-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('document_edit_doc-1')));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('document_title_input')), '');
      await tester.ensureVisible(find.byKey(const Key('save_document_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_document_button')));
      await tester.pumpAndSettle();

      expect(
        tester.widget<Text>(find.byKey(const Key('document_form_error'))).data,
        'El título del documento es obligatorio',
      );
      expect(documentGateway.updateCalls, 0);

      // Edit online
      await tester.enterText(
        find.byKey(const Key('document_title_input')),
        'Factura Luz Diciembre',
      );
      await tester.ensureVisible(
        find.byKey(const Key('document_category_dropdown')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('document_category_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Legales').last);
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('save_document_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_document_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('save_document_button')), findsNothing);
      expect(documentGateway.updateCalls, 1);

      final doc1Card = find.byKey(const Key('document_item_doc-1'));
      expect(
        find.descendant(
          of: doc1Card,
          matching: find.text('Factura Luz Diciembre'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: doc1Card, matching: find.text('Legales')),
        findsOneWidget,
      );

      final cachedAfterEdit = await db.getDocumentsForHousehold('hh-1');
      final cachedDoc1 = cachedAfterEdit.firstWhere((d) => d.id == 'doc-1');
      expect(cachedDoc1.title, 'Factura Luz Diciembre');
      expect(cachedDoc1.category, 'CONTRACT');

      // Cancel delete
      await tester.ensureVisible(
        find.byKey(const Key('document_delete_doc-2')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('document_delete_doc-2')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('cancel_delete_document_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('document_item_doc-2')), findsOneWidget);
      expect(documentGateway.deleteCalls, 0);

      // Confirm delete online
      await tester.ensureVisible(
        find.byKey(const Key('document_delete_doc-2')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('document_delete_doc-2')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('confirm_delete_document_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('document_item_doc-2')), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const Key('documents_stat_total')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('documents_stat_categories')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );
      expect(documentGateway.deleteCalls, 1);
      expect(documentGateway.deletedFileKeys, ['hh-1/tv.pdf']);
      expect(documentGateway.hasStoredFile('hh-1/tv.pdf'), isFalse);
      expect((await db.getDocumentsForHousehold('hh-1')).map((d) => d.id), [
        'doc-1',
      ]);
    },
  );

  testWidgets(
    'edits and deletes cached documents offline with local persistence and pending sync indicator',
    (tester) async {
      final db = AppDatabase.inMemory();
      await db.replaceHouseholds('user-1', [
        CachedHouseholdsCompanion.insert(
          userId: 'user-1',
          householdId: 'hh-1',
          name: 'Casa Norte',
          inviteCode: 'NORTE123',
          ownerId: 'user-1',
          role: 'OWNER',
        ),
      ]);
      await db.replaceDocumentsForHousehold('hh-1', [
        CachedDocumentsCompanion.insert(
          id: 'doc-1',
          householdId: 'hh-1',
          title: 'Factura Gas',
          category: 'RECEIPT',
          fileUrl: 'https://cdn.example/hh-1/gas.pdf',
          fileKey: 'hh-1/gas.pdf',
          createdAt: Value(DateTime.utc(2026, 12, 18, 10, 0)),
        ),
        CachedDocumentsCompanion.insert(
          id: 'doc-2',
          householdId: 'hh-1',
          title: 'Manual Horno',
          category: 'OTHER',
          fileUrl: 'https://cdn.example/hh-1/horno.pdf',
          fileKey: 'hh-1/horno.pdf',
          createdAt: Value(DateTime.utc(2026, 12, 15, 10, 0)),
        ),
      ]);

      final authGateway = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-1',
          email: 'ana@test.invalid',
          name: 'Ana Terán',
        ),
      );
      final householdGateway = FakeHouseholdGateway(
        households: const [
          UserHousehold(
            household: Household(
              id: 'hh-1',
              name: 'Casa Norte',
              inviteCode: 'NORTE123',
              ownerId: 'user-1',
            ),
            role: HouseholdRole.owner,
          ),
        ],
      );
      final documentGateway = FakeDocumentGateway();
      final connectivity = FakeConnectivityMonitor(online: false);

      addTearDown(db.close);
      addTearDown(authGateway.dispose);
      addTearDown(connectivity.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            dashboardGatewayProvider.overrideWithValue(
              const FakeDashboardGateway(),
            ),
            documentGatewayProvider.overrideWithValue(documentGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('open_documents_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('open_documents_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('documents_offline_banner')), findsOneWidget);
      expect(
        find.byKey(const Key('documents_pending_sync_banner')),
        findsNothing,
      );

      // Edit doc-1 offline
      await tester.ensureVisible(find.byKey(const Key('document_edit_doc-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('document_edit_doc-1')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('document_title_input')),
        'Factura Gas Revisada',
      );
      await tester.ensureVisible(
        find.byKey(const Key('document_category_dropdown')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('document_category_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Legales').last);
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('save_document_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_document_button')));
      await tester.pumpAndSettle();

      expect(documentGateway.updateCalls, 0);
      final doc1Card = find.byKey(const Key('document_item_doc-1'));
      expect(
        find.descendant(
          of: doc1Card,
          matching: find.text('Factura Gas Revisada'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: doc1Card, matching: find.text('Legales')),
        findsOneWidget,
      );

      await tester.drag(find.byType(ListView).first, const Offset(0, 600));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const Key('documents_pending_sync_banner')),
          matching: find.text('1 cambio pendiente de sincronizar'),
        ),
        findsOneWidget,
      );

      // Edit doc-2 offline, then delete doc-2 offline
      await tester.ensureVisible(find.byKey(const Key('document_edit_doc-2')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('document_edit_doc-2')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('document_title_input')),
        'Manual Horno Editado',
      );
      await tester.ensureVisible(find.byKey(const Key('save_document_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_document_button')));
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const Key('document_delete_doc-2')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('document_delete_doc-2')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_delete_document_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('document_item_doc-2')), findsNothing);
      expect(documentGateway.deleteCalls, 0);

      await tester.drag(find.byType(ListView).first, const Offset(0, 600));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const Key('documents_stat_total')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('documents_pending_sync_banner')),
          matching: find.text('2 cambios pendientes de sincronizar'),
        ),
        findsOneWidget,
      );

      final cachedDocs = await db.getDocumentsForHousehold('hh-1');
      expect(cachedDocs, hasLength(1));
      expect(cachedDocs.single.id, 'doc-1');
      expect(cachedDocs.single.title, 'Factura Gas Revisada');
      expect(cachedDocs.single.category, 'CONTRACT');

      final ops = await db.getPendingSyncOperations(
        'hh-1',
        entityType: 'document',
      );
      expect(ops, hasLength(2));
      expect(ops[0].entityId, 'doc-1');
      expect(ops[0].operation, 'UPDATE');
      expect(jsonDecode(ops[0].payload), {
        'title': 'Factura Gas Revisada',
        'category': 'CONTRACT',
      });
      expect(ops[1].entityId, 'doc-2');
      expect(ops[1].operation, 'DELETE');
      expect(jsonDecode(ops[1].payload), {'file_key': 'hh-1/horno.pdf'});
    },
  );

  testWidgets(
    'syncs queued offline document edits and deletions in order on reconnect without duplicating or resurrecting records',
    (tester) async {
      final db = AppDatabase.inMemory();
      await db.replaceHouseholds('user-1', [
        CachedHouseholdsCompanion.insert(
          userId: 'user-1',
          householdId: 'hh-1',
          name: 'Casa Norte',
          inviteCode: 'NORTE123',
          ownerId: 'user-1',
          role: 'OWNER',
        ),
      ]);
      await db.replaceDocumentsForHousehold('hh-1', [
        CachedDocumentsCompanion.insert(
          id: 'doc-1',
          householdId: 'hh-1',
          title: 'Factura Internet',
          category: 'RECEIPT',
          fileUrl: 'https://cdn.example/hh-1/internet.pdf',
          fileKey: 'hh-1/internet.pdf',
          createdAt: Value(DateTime.utc(2026, 12, 18, 10, 0)),
        ),
        CachedDocumentsCompanion.insert(
          id: 'doc-2',
          householdId: 'hh-1',
          title: 'Garantía Microondas',
          category: 'WARRANTY',
          fileUrl: 'https://cdn.example/hh-1/microondas.pdf',
          fileKey: 'hh-1/microondas.pdf',
          createdAt: Value(DateTime.utc(2026, 12, 15, 10, 0)),
        ),
      ]);

      final authGateway = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-1',
          email: 'ana@test.invalid',
          name: 'Ana Terán',
        ),
      );
      final householdGateway = FakeHouseholdGateway(
        households: const [
          UserHousehold(
            household: Household(
              id: 'hh-1',
              name: 'Casa Norte',
              inviteCode: 'NORTE123',
              ownerId: 'user-1',
            ),
            role: HouseholdRole.owner,
          ),
        ],
      );
      final documentGateway = FakeDocumentGateway(
        documentsByHousehold: {
          'hh-1': [
            DocumentModel(
              id: 'doc-1',
              householdId: 'hh-1',
              title: 'Factura Internet',
              category: DocumentCategory.receipt,
              fileUrl: 'https://cdn.example/hh-1/internet.pdf',
              fileKey: 'hh-1/internet.pdf',
              createdAt: DateTime.utc(2026, 12, 18, 10, 0),
            ),
            DocumentModel(
              id: 'doc-2',
              householdId: 'hh-1',
              title: 'Garantía Microondas',
              category: DocumentCategory.warranty,
              fileUrl: 'https://cdn.example/hh-1/microondas.pdf',
              fileKey: 'hh-1/microondas.pdf',
              createdAt: DateTime.utc(2026, 12, 15, 10, 0),
            ),
            DocumentModel(
              id: 'doc-3',
              householdId: 'hh-1',
              title: 'Seguro Auto',
              category: DocumentCategory.contract,
              fileUrl: 'https://cdn.example/hh-1/seguro.pdf',
              fileKey: 'hh-1/seguro.pdf',
              createdAt: DateTime.utc(2026, 12, 21, 10, 0),
            ),
          ],
        },
        fileBytesByKey: {
          'hh-1/internet.pdf': Uint8List.fromList([1, 2, 3]),
          'hh-1/microondas.pdf': Uint8List.fromList([4, 5, 6]),
        },
      );
      final connectivity = FakeConnectivityMonitor(online: false);

      addTearDown(db.close);
      addTearDown(authGateway.dispose);
      addTearDown(connectivity.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            dashboardGatewayProvider.overrideWithValue(
              const FakeDashboardGateway(),
            ),
            documentGatewayProvider.overrideWithValue(documentGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('open_documents_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('open_documents_button')));
      await tester.pumpAndSettle();

      // Offline edit doc-1
      await tester.ensureVisible(find.byKey(const Key('document_edit_doc-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('document_edit_doc-1')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('document_title_input')),
        'Factura Internet Dic',
      );
      await tester.ensureVisible(
        find.byKey(const Key('document_category_dropdown')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('document_category_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Legales').last);
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('save_document_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_document_button')));
      await tester.pumpAndSettle();

      // Offline edit then delete doc-2
      await tester.ensureVisible(find.byKey(const Key('document_edit_doc-2')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('document_edit_doc-2')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('document_title_input')),
        'Garantía Microondas Temporal',
      );
      await tester.ensureVisible(find.byKey(const Key('save_document_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_document_button')));
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const Key('document_delete_doc-2')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('document_delete_doc-2')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_delete_document_button')));
      await tester.pumpAndSettle();

      await tester.drag(find.byType(ListView).first, const Offset(0, 600));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const Key('documents_pending_sync_banner')),
          matching: find.text('2 cambios pendientes de sincronizar'),
        ),
        findsOneWidget,
      );
      expect(documentGateway.updateCalls, 0);
      expect(documentGateway.deleteCalls, 0);

      // Reconnect -> automatic FIFO sync
      connectivity.setOnline(true);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('documents_offline_banner')), findsNothing);
      expect(
        find.byKey(const Key('documents_pending_sync_banner')),
        findsNothing,
      );
      expect(documentGateway.updateCalls, 1);
      expect(documentGateway.deleteCalls, 1);
      expect(documentGateway.mutationOrder, [
        'UPDATE:doc-1:Factura Internet Dic',
        'DELETE:doc-2:hh-1/microondas.pdf',
      ]);
      expect(documentGateway.hasStoredFile('hh-1/microondas.pdf'), isFalse);

      expect(find.byKey(const Key('document_item_doc-2')), findsNothing);
      final doc1Card = find.byKey(const Key('document_item_doc-1'));
      expect(
        find.descendant(
          of: doc1Card,
          matching: find.text('Factura Internet Dic'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: doc1Card, matching: find.text('Legales')),
        findsOneWidget,
      );
      final doc3Card = find.byKey(const Key('document_item_doc-3'));
      expect(
        find.descendant(of: doc3Card, matching: find.text('Seguro Auto')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('documents_stat_total')),
          matching: find.text('2'),
        ),
        findsOneWidget,
      );
      expect(
        await db.getPendingSyncOperations('hh-1', entityType: 'document'),
        isEmpty,
      );
      expect((await db.getDocumentsForHousehold('hh-1')).map((d) => d.id), [
        'doc-3',
        'doc-1',
      ]);

      // Idempotency check
      connectivity.setOnline(true);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('documents_refresh_button')));
      await tester.pumpAndSettle();

      expect(documentGateway.updateCalls, 1);
      expect(documentGateway.deleteCalls, 1);
      expect((await db.getDocumentsForHousehold('hh-1')).map((d) => d.id), [
        'doc-3',
        'doc-1',
      ]);
    },
  );
}
