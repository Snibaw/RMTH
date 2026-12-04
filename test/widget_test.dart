import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raconte_moi_ton_histoire/ui/widgets/ornaments.dart';

void main() {
  testWidgets('le sceau de cire et le fil de progression s\'affichent', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              WaxSeal(size: 40),
              ProgressThread(value: 0.4, color: Colors.brown),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(WaxSeal), findsOneWidget);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
  });
}
