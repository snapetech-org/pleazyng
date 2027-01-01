import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/models/download_command.dart';
import 'package:plezy/utils/download_command_feedback.dart';

void main() {
  testWidgets('only actionable errors produce a single notice with separate counts', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Text('Downloads'))));
    final context = tester.element(find.text('Downloads'));
    showDownloadCommandFeedback(context, const DownloadCommandResult(retired: true, failed: 3));
    showDownloadCommandFeedback(context, const DownloadCommandResult(submitted: 2, skipped: 2));
    await tester.pump();
    expect(find.byType(SnackBar), findsNothing);
    showDownloadCommandFeedback(context, const DownloadCommandResult(submitted: 1, unavailable: 2, failed: 1));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.textContaining('${t.errors.connectionFailed} (2)'), findsOneWidget);
    expect(find.textContaining('${t.errors.reasonUnexpected} (1)'), findsOneWidget);
  });
}
