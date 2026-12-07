import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hdashboard/core/network/api_client.dart';
import 'package:hdashboard/core/network/api_failure.dart';
import 'package:hdashboard/core/network/providers.dart';
import 'package:hdashboard/features/tickets/attachment_service.dart';
import 'package:hdashboard/features/tickets/attachment_tile.dart';
import 'package:hdashboard/features/tickets/ticket_models.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_api.dart';

Attachment _att(int id, String name) =>
    Attachment(id: id, fileName: name, fileSize: 2048, url: 'u');

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('att'));
  tearDown(() => tmp.deleteSync(recursive: true));

  test('file type helpers', () {
    expect(isImageAttachment('a.PNG'), isTrue);
    expect(isImageAttachment('a.jpeg'), isTrue);
    expect(isImageAttachment('a.pdf'), isFalse);
    expect(isPdfAttachment('x.PDF'), isTrue);
    expect(isPdfAttachment('noext'), isFalse);
    expect(safeFileName('../a:b.txt'), '.._a_b.txt');
    expect(safeFileName('  '), 'file');
  });

  test('download saves to temp and discard/clear remove it', () async {
    final f = makeFakeClient();
    f.api.on('GET', '/api/tickets/11/attachments/5', body: {'x': 1});
    final s = AttachmentService(f.client, tempDir: () async => tmp);
    final file = await s.download(11, _att(5, 'a/b.png'));
    expect(file.existsSync(), isTrue);
    expect(file.path, contains('attachments'));
    expect(file.path.endsWith('5-a_b.png'), isTrue);
    await s.discard(file);
    expect(file.existsSync(), isFalse);
    final again = await s.download(11, _att(5, 'a.png'));
    await s.clear();
    expect(again.existsSync(), isFalse);
  });

  test('download maps 403 to a failure', () async {
    final f = makeFakeClient();
    f.api.on('GET', '/api/tickets/11/attachments/5', status: 403);
    final s = AttachmentService(f.client, tempDir: () async => tmp);
    expect(
      s.download(11, _att(5, 'a.png')),
      throwsA(
        isA<ApiFailure>().having(
          (e) => e.kind,
          'kind',
          ApiFailureKind.forbidden,
        ),
      ),
    );
  });

  testWidgets('tapping a pdf downloads and opens it externally', (
    tester,
  ) async {
    final f = makeFakeClient();
    final opened = <String>[];
    final shared = <String>[];
    final service = _StubService(f.client, opened, shared);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          apiClientProvider.overrideWithValue(f.client),
          attachmentServiceProvider.overrideWithValue(service),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: AttachmentTile(ticketId: 11, attachment: _att(6, 'r.pdf')),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('attachment-6')));
    await tester.pumpAndSettle();
    expect(opened, hasLength(1));
    expect(opened.single, endsWith('6-r.pdf'));
    await tester.tap(find.byKey(const ValueKey('attachment-share-6')));
    await tester.pumpAndSettle();
    expect(shared, hasLength(1));
  });
}

/// No real IO: records what would be opened or shared.
class _StubService extends AttachmentService {
  // The base class takes a private positional parameter.
  // ignore: use_super_parameters
  _StubService(ApiClient client, this.opened, this.shared) : super(client);

  final List<String> opened;
  final List<String> shared;

  @override
  Future<File> download(int ticketId, Attachment a) async =>
      File('/tmp/${a.id}-${a.fileName}');

  @override
  Future<void> open(File file) async => opened.add(file.path);

  @override
  Future<void> share(File file) async => shared.add(file.path);
}
