import 'package:flutter_test/flutter_test.dart';
import 'package:xnox_app/features/empresa/presentacion/screen/codigo_empresa_screen.dart';
import 'package:xnox_app/main.dart';

void main() {
  testWidgets('sin gimnasio elegido, la app arranca pidiendo su código', (
    tester,
  ) async {
    await tester.pumpWidget(const MyApp());
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.byType(CodigoEmpresaScreen), findsOneWidget);
  });
}
