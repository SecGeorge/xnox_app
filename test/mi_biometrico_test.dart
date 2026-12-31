import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xnox_app/features/cliente/datos/repositorio_biometrico_socio.dart';
import 'package:xnox_app/features/cliente/presentacion/screen/mi_biometrico_screen.dart';

class _RepoFalso extends RepositorioBiometricoSocio {
  _RepoFalso(this.respuesta);

  final OpcionesBiometricoSocio respuesta;
  final List<String> pedidos = [];

  @override
  Future<OpcionesBiometricoSocio> opciones() async => respuesta;

  @override
  Future<String?> registrar({
    required EquipoSocio equipo,
    required bool rostro,
  }) async {
    pedidos.add('${equipo.id}:${rostro ? 'rostro' : 'huella'}');
    return null;
  }
}

const _equipo = EquipoSocio(
  id: 7,
  nombre: 'Torniquete',
  enLinea: true,
  aceptaRostro: true,
  conContrato: true,
  tieneHuella: false,
  tieneRostro: true,
);

Future<void> _abrir(WidgetTester tester, RepositorioBiometricoSocio repo) async {
  tester.view.physicalSize = const Size(720, 2400);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: MiBiometricoScreen(repo: repo)));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('sin permiso del gimnasio no ofrece registrar', (tester) async {
    await _abrir(tester, _RepoFalso(OpcionesBiometricoSocio.negado));
    expect(find.text('Tu gimnasio no tiene activada esta opción'), findsOneWidget);
    expect(find.text('Huella'), findsNothing);
  });

  testWidgets('con permiso pide la huella tras confirmar', (tester) async {
    final repo = _RepoFalso(
      const OpcionesBiometricoSocio(permitido: true, equipos: [_equipo]),
    );
    await _abrir(tester, repo);
    expect(find.text('Huella'), findsOneWidget);
    // Ya tiene rostro: se ofrece volver a registrarlo.
    expect(find.text('Volver a registrar'), findsOneWidget);

    await tester.tap(find.text('Huella'));
    await tester.pumpAndSettle();
    // Sin aceptar el uso del dato no se pide nada al equipo.
    expect(find.textContaining('dato sensible'), findsOneWidget);
    expect(repo.pedidos, isEmpty);
    await tester.tap(find.text('Acepto'));
    await tester.pumpAndSettle();

    expect(repo.pedidos, ['7:huella']);
    expect(find.text('Huella pedida'), findsOneWidget);
  });

  testWidgets('sin membresía en la sede no muestra botones', (tester) async {
    const sinContrato = EquipoSocio(
      id: 7,
      nombre: 'Torniquete',
      enLinea: true,
      aceptaRostro: false,
      conContrato: false,
      tieneHuella: false,
      tieneRostro: false,
    );
    await _abrir(
      tester,
      _RepoFalso(
        const OpcionesBiometricoSocio(permitido: true, equipos: [sinContrato]),
      ),
    );
    expect(find.textContaining('Necesitas una membresía'), findsOneWidget);
    expect(find.text('Huella'), findsNothing);
  });
}
