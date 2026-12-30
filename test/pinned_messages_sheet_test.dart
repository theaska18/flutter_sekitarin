import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:sekitar_app/ui/chat/pinned_messages_sheet.dart';

void main() {
  testWidgets('renders every pinned message type and allows unpinning', (
    tester,
  ) async {
    final messages = <Map<String, dynamic>>[
      {
        'message_id': 1,
        'conversation_id': 7,
        'sender_name': 'Aska',
        'sender_user_id': 1,
        'type': 'text',
        'body': 'Halo dari pesan biasa',
        'created_at': '2026-12-30T10:00:00Z',
      },
      {
        'message_id': 2,
        'conversation_id': 7,
        'sender_name': 'Aska',
        'type': 'image',
        'media_id': null,
        'body': '',
      },
      {
        'message_id': 3,
        'conversation_id': 7,
        'sender_name': 'Aska',
        'type': 'audio',
        'media_id': 44,
        'body': 'wv:1,2,3,4,5,6,7,8',
      },
      {
        'message_id': 4,
        'conversation_id': 7,
        'sender_name': 'Aska',
        'type': 'file',
        'media_id': 45,
        'body': 'laporan.pdf',
      },
      {
        'message_id': 5,
        'conversation_id': 7,
        'sender_name': 'Aska',
        'type': 'location',
        'location': {'lat': -6.2, 'lng': 106.8, 'label': 'Jakarta'},
      },
      {
        'message_id': 6,
        'conversation_id': 7,
        'sender_name': 'Aska',
        'type': 'poll',
        'body': '{}',
        'poll': {
          'question': 'Makan apa?',
          'options': ['Bakso', 'Sate', 'Soto', 'Nasi'],
          'counts': [3, 1, 0, 0],
          'total_votes': 4,
          'multiple': false,
        },
      },
      {
        'message_id': 7,
        'conversation_id': 7,
        'sender_name': 'Aska',
        'type': 'call',
        'body': '{"call_kind":"video","status":"ended","duration_seconds":65}',
      },
      {
        'message_id': 8,
        'conversation_id': 7,
        'sender_name': 'Aska',
        'type': 'text',
        'body': '```dart\nvoid main() {\n  print(1);\n}\n```',
      },
      {
        'message_id': 9,
        'conversation_id': 7,
        'sender_name': 'Aska',
        'type': 'text',
        'body': '👤 Budi\n@budi',
      },
      {
        'message_id': 10,
        'conversation_id': 7,
        'sender_name': 'Aska',
        'type': 'text',
        'body': 'sticker:😀',
      },
    ];
    tester.view.physicalSize = const Size(430, 2200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var unpinned = <int>[];
    final votes = <(int, List<int>)>[];
    Map<String, dynamic>? openedLocation;
    await tester.pumpWidget(
      FluentApp(
        home: ScaffoldPage(
          content: PinnedMessagesSheet(
            messages: messages,
            currentUserId: 1,
            onUnpin: (id) async {
              unpinned.add(id);
              return true;
            },
            onUnpinAll: () async => true,
            onOpenLocation: (location) => openedLocation = location,
            onVotePoll: (id, options) async {
              votes.add((id, options));
              return {
                'question': 'Makan apa?',
                'options': ['Bakso', 'Sate', 'Soto', 'Nasi'],
                'counts': [4, 1, 0, 0],
                'total_votes': 5,
                'multiple': false,
                'my_votes': [0],
              };
            },
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byIcon(FluentIcons.pinned), findsOneWidget);
    expect(find.text('You'), findsOneWidget);
    expect(find.text('Halo dari pesan biasa'), findsOneWidget);
    expect(find.text('Makan apa?'), findsOneWidget);
    expect(find.text('Bakso'), findsOneWidget);
    expect(find.text('Jakarta'), findsOneWidget);
    expect(find.text('laporan.pdf'), findsOneWidget);
    expect(find.text('DART'), findsOneWidget);
    expect(find.text('Budi'), findsOneWidget);
    expect(find.text('😀'), findsOneWidget);

    await tester.tap(find.text('Bakso'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(votes, hasLength(1));
    expect(votes.first.$1, 6);
    expect(votes.first.$2, [0]);

    await tester.tap(find.text('Jakarta'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(openedLocation?['label'], 'Jakarta');

    await tester.tap(find.byIcon(FluentIcons.unpin).at(1));
    await tester.pump(const Duration(milliseconds: 400));
    expect(unpinned, isNotEmpty);
  });
}
