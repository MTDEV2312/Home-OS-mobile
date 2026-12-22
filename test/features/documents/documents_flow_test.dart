import 'dart:async';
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

class FakeDocumentGateway implements DocumentGateway {
  FakeDocumentGateway({
    Map<String, List<DocumentModel>> documentsByHousehold = const {},
  }) : _documentsByHousehold = {
         for (final e in documentsByHousehold.entries) e.key: List.of(e.value),
       };

  final Map<String, List<DocumentModel>> _documentsByHousehold;
  int uploadCalls = 0;
  UploadDocumentInput? lastUploadedInput;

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
}
