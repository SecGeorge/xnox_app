import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xnox_app/features/cliente/datos/repositorio_eliminar_cuenta.dart';
import 'package:xnox_app/features/cliente/presentacion/screen/eliminar_cuenta_screen.dart';

class _RepoFalso extends RepositorioEliminarCuenta {
  _RepoFalso(this.error);

  final String? error;
  final List<String> claves = [];

  @override
  Future<String?> eliminar(String password) async {
    claves.add(password);
    return error;
  }
}

void main() {
  late int salidas;

  Future<void> abrir(WidgetTester tester, _RepoFalso repo) async {
    salidas = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: EliminarCuentaScreen(
          repo: repo,
          alEliminar: () async => salidas++,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> confirmar(WidgetTester tester) async {
    await tester.enterText(find.byType(TextField), 'secreta');
    await tester.tap(find.text('Eliminar mi cuenta').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eliminar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  testWidgets('sin contraseña no se envía nada', (tester) async {
    final repo = _RepoFalso(null);
    await abrir(tester, repo);
    await tester.tap(find.text('Eliminar mi cuenta').last);
    await tester.pumpAndSettle();
    expect(find.text('Ingresa tu contraseña'), findsOneWidget);
    expect(repo.claves, isEmpty);
  });

  testWidgets('tras confirmar elimina y cierra la sesión', (tester) async {
    final repo = _RepoFalso(null);
    await abrir(tester, repo);
    await confirmar(tester);
    expect(repo.claves, ['secreta']);
    expect(salidas, 1);
  });

  testWidgets('si el servidor falla, avisa y no cierra la sesión', (
    tester,
  ) async {
    final repo = _RepoFalso('Contraseña incorrecta');
    await abrir(tester, repo);
    await confirmar(tester);
    expect(find.text('Contraseña incorrecta'), findsOneWidget);
    expect(salidas, 0);
  });
}
