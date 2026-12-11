import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stormbound_client/data/datasources/net_session.dart';
import 'package:stormbound_client/presentation/ui/chat_panel.dart';

void main() {
  testWidgets('the lobby chat works before the match has started', (tester) async {
    // A session that has not received a match yet, as in the online lobby.
    final session = NetSession(Uri.parse('ws://localhost:1/ws'));
    addTearDown(session.dispose);
    expect(session.hasView, isFalse);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(height: 260, child: ChatPanel(session: session, me: 0)),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Anyone trading?'), findsOneWidget);
  });
}
