import 'package:dialectassistant/app.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('隐私提示明确说明普通翻译不上传', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: PrivacyHint())),
    );

    expect(find.textContaining('默认只在本机保留历史'), findsOneWidget);
    expect(find.textContaining('主动勾选并确认贡献'), findsOneWidget);
  });
}
