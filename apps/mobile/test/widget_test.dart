import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_green_power/main.dart';
void main(){testWidgets('login screen renders in Arabic', (tester) async {await tester.pumpWidget(const ProviderScope(child:GoGreenApp()));expect(find.text('Go Green Power'),findsOneWidget);expect(find.text('تسجيل الدخول'),findsOneWidget);});}
