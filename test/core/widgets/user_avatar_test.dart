import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:home_os_mobile/core/widgets/user_avatar.dart';
import 'package:material_ui/material_ui.dart';

final _samplePngBytes = Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

class _FakeHttpOverrides extends HttpOverrides {
  _FakeHttpOverrides(this.handler);

  final ({int statusCode, List<int> bytes}) Function(Uri url) handler;

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    return _FakeHttpClient(handler);
  }
}

class _FakeHttpClient implements HttpClient {
  _FakeHttpClient(this.handler);

  final ({int statusCode, List<int> bytes}) Function(Uri url) handler;

  @override
  bool autoUncompress = true;

  @override
  Future<HttpClientRequest> getUrl(Uri url) async {
    final response = handler(url);
    return _FakeHttpClientRequest(
      statusCode: response.statusCode,
      bytes: response.bytes,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeHttpClientRequest implements HttpClientRequest {
  _FakeHttpClientRequest({required this.statusCode, required this.bytes});

  final int statusCode;
  final List<int> bytes;

  @override
  final HttpHeaders headers = _FakeHttpHeaders();

  @override
  Future<HttpClientResponse> close() async {
    return _FakeHttpClientResponse(statusCode: statusCode, bytes: bytes);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeHttpHeaders implements HttpHeaders {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakeHttpClientResponse extends Stream<List<int>>
    implements HttpClientResponse {
  _FakeHttpClientResponse({required this.statusCode, required this.bytes});

  @override
  final int statusCode;
  final List<int> bytes;

  @override
  int get contentLength => bytes.length;

  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    return Stream<List<int>>.value(bytes).listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets(
    'renders preview bytes, network avatar image, and falls back to normalized initials when avatar url is missing, invalid, or fails to load',
    (tester) async {
      expect(userInitials(name: 'Ana Terán'), 'AT');
      expect(userInitials(name: '  ', email: 'luis@test.invalid'), 'L');
      expect(userInitials(name: '', email: ''), 'U');

      expect(
        normalizeAvatarUrl(' https://cdn.example.invalid/a.png '),
        'https://cdn.example.invalid/a.png',
      );
      expect(normalizeAvatarUrl('not-a-url'), isNull);
      expect(normalizeAvatarUrl('ftp://example.invalid/a.png'), isNull);
      expect(normalizeAvatarUrl(''), isNull);
      expect(normalizeAvatarUrl(null), isNull);

      const imageKey = Key('avatar_memory');
      const networkKey = Key('avatar_network');
      const initialsKey = Key('avatar_initials');

      // Preview bytes take precedence
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: UserAvatar(
              name: 'Ana Terán',
              avatarUrl: 'https://cdn.example.invalid/a.png',
              previewBytes: _samplePngBytes,
              imageKey: imageKey,
              networkImageKey: networkKey,
              initialsKey: initialsKey,
            ),
          ),
        ),
      );
      expect(find.byKey(imageKey), findsOneWidget);
      expect(find.byKey(networkKey), findsNothing);
      expect(find.byKey(initialsKey), findsNothing);

      // Wrap the whole widget test in a single HttpOverrides because NetworkImage
      // caches its shared HttpClient across requests within the same test process.
      await HttpOverrides.runWithHttpOverrides(
        () async {
          // Valid network image loads and hides initials
          await tester.pumpWidget(
            const MaterialApp(
              home: Scaffold(
                body: UserAvatar(
                  key: ValueKey('ok-avatar'),
                  name: 'Ana Terán',
                  avatarUrl: 'https://cdn.example.invalid/ok.png',
                  networkImageKey: networkKey,
                  initialsKey: initialsKey,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          final image = tester.widget<Image>(find.byKey(networkKey));
          expect(
            (image.image as NetworkImage).url,
            'https://cdn.example.invalid/ok.png',
          );
          expect(find.byKey(initialsKey), findsNothing);

          // Missing URL -> initials fallback
          await tester.pumpWidget(
            const MaterialApp(
              home: Scaffold(
                body: UserAvatar(
                  key: ValueKey('missing-avatar'),
                  name: 'Ana Terán',
                  avatarUrl: null,
                  networkImageKey: networkKey,
                  initialsKey: initialsKey,
                ),
              ),
            ),
          );
          expect(find.byKey(networkKey), findsNothing);
          expect(find.byKey(initialsKey), findsOneWidget);
          expect(find.text('AT'), findsOneWidget);

          // Invalid URL -> initials fallback
          await tester.pumpWidget(
            const MaterialApp(
              home: Scaffold(
                body: UserAvatar(
                  key: ValueKey('invalid-avatar'),
                  name: 'Ana Terán',
                  avatarUrl: 'bad-url',
                  networkImageKey: networkKey,
                  initialsKey: initialsKey,
                ),
              ),
            ),
          );
          expect(find.byKey(networkKey), findsNothing);
          expect(find.byKey(initialsKey), findsOneWidget);
          expect(find.text('AT'), findsOneWidget);

          // Failing HTTP 404 URL -> errorBuilder falls back to initials
          await tester.pumpWidget(
            const MaterialApp(
              home: Scaffold(
                body: UserAvatar(
                  key: ValueKey('error-avatar'),
                  name: 'Ana Terán',
                  avatarUrl: 'https://cdn.example.invalid/missing.png',
                  networkImageKey: networkKey,
                  initialsKey: initialsKey,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.byKey(initialsKey), findsOneWidget);
          expect(find.text('AT'), findsOneWidget);
        },
        _FakeHttpOverrides((url) {
          if (url.path.endsWith('/missing.png')) {
            return (statusCode: 404, bytes: const <int>[]);
          }
          return (statusCode: 200, bytes: _samplePngBytes);
        }),
      );
    },
  );
}
